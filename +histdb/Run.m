classdef Run < handle
    %HISTDB.RUN What one analysis run read and wrote, with which code and settings: its provenance record.
    %
    %   run = histdb.Run("histology_analysis/ecm_export_for_r", Parameters = opts);
    %   run.input(matFile, Role = "derived", Kind = "ecm_sections");
    %   ... the analysis writes its files ...
    %   run.output([profFile; sectFile], Role = "derived", Kind = "ecm_csv");
    %   run.finish();            % or run.fail(ME) when it did not
    %
    % FINISH writes the record beside the run's first output, in a .provenance
    % folder (<output folder>\.provenance\<time>_<step>_<id>.json, format
    % histology-provenance/1), whether or not the lab database is set up,
    % reachable or even installed: the record on disk is the run's provenance,
    % and the database is told of it from there. When this computer keeps
    % records for the database (histdb.capturing), the same record goes to the
    % lab database client's outbox (histdb.recordAnalysis) and is sent when the server
    % answers; otherwise histdb.backfill sends it later.
    %
    % The record holds:
    %   run_id          a uuid, which becomes the event's id in the database
    %   pipeline_name   "histology_analysis/<step>"
    %   subject_id      the one subject the run is about ("" for several)
    %   code_version    the commit, "-dirty" with uncommitted changes
    %                   (histology_code_version); code_text, matlab_release
    %   host, os_user, started_at, finished_at, status, error (host and
    %                   os_user as Windows, macOS and Linux each give them)
    %   db_username, person_id, person_email   who the lab database client
    %                   is set up for on this computer (histdb.capturing or
    %                   not); "" without the client. It is who the run is
    %                   recorded for, whoever puts the record in an outbox
    %   parameters      the settings the run was made with (a JSON object)
    %   metadata_source where the sections' metadata came from (kind, as_of)
    %   record_artifact_id  the artifact id of this record's own file: it is
    %                   an output of its event in the lab database (role
    %                   report, kind run_record; histdb.recordAnalysis)
    %   inputs, outputs path, bytes, mtime, sha256, role, kind, format,
    %                   artifact_id. An input has the artifact_id an earlier
    %                   record beside it gave the same file (the same SHA-256,
    %                   or, when it is not hashed, the same size and time), so
    %                   the database links the input to the event that wrote it
    %                   whichever record reaches it first; "" when no record
    %                   names it. An output's artifact_id is minted here (so
    %                   the record is the same however often it is sent), or
    %                   is the one an earlier record beside it gave the same
    %                   bytes: the same file, not a second one. An output also
    %                   has replaces_sha256 (the bytes it overwrote,
    %                   willWrite); when the earlier run's record is beside
    %                   the output and names that file, also
    %                   replaces_artifact_id and replaces_run_id (that file's
    %                   artifact and the run that wrote it). A record without
    %                   these members means "not known", never "none".
    %
    % Hashing follows the lab database client's rule: a file up to its
    % HashInProcessMB (labclient.Hasher.limitBytes; 256 MB, DefaultHashMB,
    % without the client) is hashed here, in MATLAB; a larger output is
    % recorded without its SHA-256, and the client hashes it out of process
    % when the record is in its outbox. A larger output written again at its
    % place with the size it had is hashed here after all, when the SHA-256 of
    % the version before is known (an earlier record names it, or it is read
    % once before it is overwritten): only its bytes say whether it is that
    % file or one that replaces it. A larger input is recorded without its
    % SHA-256 unless an earlier record names it as it is.
    %
    % Nothing here may change what an analysis computes or writes, or stop it:
    % every method catches its own errors and warns (histdb:Provenance)
    % instead.
    %
    % See also HISTDB.RECORDANALYSIS, HISTDB.BACKFILL, HISTOLOGY_CODE_VERSION.

    properties (Constant)
        Format = "histology-provenance/1"
        App = "histology_analysis"
        DefaultHashMB = 256   % the client's default HashInProcessMB, used without the client
    end

    properties (SetAccess = private)
        RunId (1,1) string = ""
        PipelineName (1,1) string = ""
        SubjectId (1,1) string = ""
        Parameters = struct()
        MetadataSource = struct()
        StartedAt (1,1) datetime = NaT("TimeZone", "local")
        Inputs struct = histdb.Run.noFiles()
        Outputs struct = histdb.Run.noFiles()
        SidecarFile (1,1) string = ""
        Finished (1,1) logical = false
    end

    properties (Access = private)
        Previous = []   % containers.Map path -> struct(sha256, bytes) of the file before the write (made in the constructor)
        PreviousFile = []   % containers.Map path -> struct(artifact_id, run_id, sha256) of the earlier record of that file
        HashLimit = Inf     % files up to this many bytes are hashed here (hashLimitBytes, once per run)
    end

    methods
        function obj = Run(pipelineName, opts)
            %RUN Start the record of a run of PIPELINENAME ("histology_analysis/<step>").
            arguments
                pipelineName (1,1) string
                opts.Parameters = struct()
                opts.SubjectId (1,1) string = ""
                opts.MetadataSource = struct()
            end
            obj.RunId = newId();
            obj.PipelineName = pipelineName;
            obj.SubjectId = strtrim(opts.SubjectId);
            obj.Parameters = opts.Parameters;
            obj.MetadataSource = opts.MetadataSource;
            obj.StartedAt = datetime("now", "TimeZone", "local");
            obj.Previous = containers.Map("KeyType", "char", "ValueType", "any");
            obj.PreviousFile = containers.Map("KeyType", "char", "ValueType", "any");
            obj.HashLimit = histdb.Run.hashLimitBytes();
        end

        function input(obj, paths, opts)
            %INPUT Note files the run read, as they are now (size, time, SHA-256, artifact id).
            %   Hash=false records only the size and time: for a large file
            %   read where a person is waiting (an image behind an ROI save).
            %   A file an earlier record beside it names as it is now takes
            %   that record's artifact_id (and its SHA-256, when not hashed).
            arguments
                obj
                paths string
                opts.Role (1,1) string = "derived"
                opts.Kind (1,1) string = ""
                opts.Hash (1,1) logical = true
            end
            try
                paths = unique(paths(strlength(paths) > 0 & ~ismissing(paths)), "stable");
                for p = reshape(paths, 1, [])
                    p = absolutePath(p); %#ok<FXSET>
                    if any(string({obj.Inputs.path}) == p); continue; end
                    f = histdb.Run.describe(p, opts.Role, opts.Kind, "", opts.Hash, obj.HashLimit);
                    known = earlierOutput(p, f.sha256, struct("bytes", f.bytes, "mtime", f.mtime));
                    if ~isempty(known)
                        f.artifact_id = known.artifact_id;
                        if strlength(f.sha256) == 0; f.sha256 = known.sha256; end
                    end
                    obj.Inputs(end + 1) = f;
                end
            catch ME
                histdb.Run.warn(ME);
            end
        end

        function willWrite(obj, paths)
            %WILLWRITE Before a file is overwritten in place, note the bytes it holds now (replaces_sha256).
            %   A file over the hash limit is hashed only when an earlier
            %   record names it as it is now (size and time): the record's
            %   SHA-256 when it has one, else one read of the file here.
            arguments
                obj
                paths string
            end
            try
                for p = reshape(paths, 1, [])
                    if strlength(p) == 0 || ismissing(p); continue; end
                    p = absolutePath(p); %#ok<FXSET>
                    if isKey(obj.Previous, char(p)) || ~isfile(p)
                        continue
                    end
                    snap = fileSnapshot(p);
                    before = struct("sha256", "", "bytes", snap.bytes);
                    if snap.bytes <= obj.HashLimit
                        before.sha256 = sha256File(p);
                        earlier = earlierOutput(p, before.sha256);
                    else
                        earlier = earlierOutput(p, "", snap);
                        if ~isempty(earlier)
                            before.sha256 = earlier.sha256;
                            if strlength(before.sha256) == 0
                                before.sha256 = sha256File(p);   % a recorded file about to be written again: its bytes decide
                            end
                        end
                    end
                    obj.Previous(char(p)) = before;
                    if ~isempty(earlier)
                        obj.PreviousFile(char(p)) = earlier;
                    end
                end
            catch ME
                histdb.Run.warn(ME);
            end
        end

        function output(obj, paths, opts)
            %OUTPUT Note files the run wrote (described when the run finishes).
            arguments
                obj
                paths string
                opts.Role (1,1) string = "derived"
                opts.Kind (1,1) string = ""
            end
            try
                paths = unique(paths(strlength(paths) > 0 & ~ismissing(paths)), "stable");
                for p = reshape(paths, 1, [])
                    p = absolutePath(p); %#ok<FXSET>
                    if any(string({obj.Outputs.path}) == p); continue; end
                    f = histdb.Run.blank(p);
                    f.role = opts.Role;
                    f.kind = opts.Kind;
                    obj.Outputs(end + 1) = f;
                end
            catch ME
                histdb.Run.warn(ME);
            end
        end

        function file = finish(obj, opts)
            %FINISH Write the record (and put it in the outbox when the database is on here); its file.
            arguments
                obj
                opts.Status (1,1) string {mustBeMember(opts.Status, ["succeeded", "failed"])} = "succeeded"
                opts.Error (1,1) string = ""
            end
            file = "";
            if obj.Finished
                file = obj.SidecarFile;
                return
            end
            obj.Finished = true;
            try
                rec = obj.record(opts.Status, opts.Error);
                file = obj.writeRecord(rec);
                obj.SidecarFile = file;
            catch ME
                histdb.Run.warn(ME);
                return
            end
            % Never an error: a record that could not be kept is one line in the
            % log, and stays on disk for histdb.backfill.
            if histdb.recordAnalysis(file)
                histdb.start();   % a MATLAB that recorded something sends it: a script has no window to start the sender
            end
        end

        function file = fail(obj, ME)
            %FAIL Write the record of a run that stopped with error ME.
            file = obj.finish(Status = "failed", Error = string(ME.message));
        end
    end

    methods (Access = private)
        function rec = record(obj, status, err)
            outs = obj.Outputs;
            for k = 1:numel(outs)
                f = histdb.Run.describe(outs(k).path, outs(k).role, outs(k).kind, "", true, obj.HashLimit);
                before = [];
                if isKey(obj.Previous, char(outs(k).path))
                    before = obj.Previous(char(outs(k).path));
                end
                if strlength(f.sha256) == 0 && ~isempty(before) && strlength(before.sha256) == 64 ...
                        && isequal(double(before.bytes), double(f.bytes))
                    % over the limit, written again at its place with the size it had: only the
                    % bytes say whether it is that file or a new one, so it is hashed here
                    f.sha256 = sha256File(f.path);
                end
                f.artifact_id = newId();
                if strlength(f.sha256) > 0
                    % the bytes an earlier run wrote here: that file, under its artifact
                    same = earlierOutput(f.path, f.sha256);
                    if ~isempty(same); f.artifact_id = same.artifact_id; end
                end
                if ~isempty(before) && strlength(before.sha256) > 0 && before.sha256 ~= f.sha256
                    f.replaces_sha256 = before.sha256;
                    if isKey(obj.PreviousFile, char(outs(k).path))
                        earlier = obj.PreviousFile(char(outs(k).path));
                        f.replaces_artifact_id = earlier.artifact_id;
                        f.replaces_run_id = earlier.run_id;
                    end
                end
                outs(k) = f;
            end
            code = histology_code_version();
            who = whoHere();
            rec = struct( ...
                "format", histdb.Run.Format, ...
                "run_id", obj.RunId, ...
                "app", histdb.Run.App, ...
                "pipeline_name", obj.PipelineName, ...
                "subject_id", obj.SubjectId, ...
                "code_version", code.Version, ...
                "code_text", code.Text, ...
                "matlab_release", code.MatlabRelease, ...
                "host", histdb.Run.host(), ...
                "os_user", osUser(), ...
                "db_username", who.db_username, ...
                "person_id", who.person_id, ...
                "person_email", who.person_email, ...
                "started_at", timeText(obj.StartedAt), ...
                "finished_at", timeText(datetime("now", "TimeZone", "local")), ...
                "status", status, ...
                "error", err, ...
                "parameters", histdb.Run.encodable(obj.Parameters), ...
                "metadata_source", histdb.Run.encodable(obj.MetadataSource), ...
                "record_artifact_id", newId(), ...
                "inputs", {num2cell(obj.Inputs)}, ...
                "outputs", {num2cell(outs)});
        end

        function file = writeRecord(obj, rec)
            step = extractAfter(obj.PipelineName, "/");
            if ismissing(step) || step == ""; step = obj.PipelineName; end
            step = regexprep(step, "[^A-Za-z0-9_-]", "_");
            name = string(datetime("now", "Format", "yyyyMMdd'T'HHmmss")) + "_" + step + "_" + ...
                extractBefore(obj.RunId, 9) + ".json";
            text = string(jsonencode(rec, PrettyPrint = true));
            folders = strings(0, 1);
            if ~isempty(obj.Outputs)
                folders(end + 1) = fullfile(fileparts(obj.Outputs(1).path), ".provenance");
            end
            folders(end + 1) = histdb.Run.fallbackFolder();
            for f = reshape(folders, 1, [])
                candidate = string(fullfile(f, name));
                try
                    writeTextAtomic(candidate, text);
                    file = candidate;
                    return
                catch
                    % not writable: the next folder
                end
            end
            error("histdb:CannotWrite", "The provenance record of %s could not be written anywhere.", obj.PipelineName);
        end
    end

    methods (Static, Hidden)
        function f = noFiles()
            %NOFILES An empty list of file descriptions.
            f = struct("path", {}, "bytes", {}, "mtime", {}, "sha256", {}, "role", {}, ...
                "kind", {}, "format", {}, "artifact_id", {}, "replaces_sha256", {}, ...
                "replaces_artifact_id", {}, "replaces_run_id", {});
        end
    end

    methods (Static)
        function d = fallbackFolder()
            %FALLBACKFOLDER Where a record goes when its outputs' folder cannot take it.
            %   This platform's folder for a user's application data:
            %     Windows  %LOCALAPPDATA%\histology_analysis\provenance
            %     macOS    ~/Library/Application Support/histology_analysis/provenance
            %     Linux    $XDG_DATA_HOME/histology_analysis/provenance, else
            %              ~/.local/share/histology_analysis/provenance
            %   and the temporary folder's histology_analysis/provenance
            %   (histdb.Run.temporaryFolder) only when none can be found.
            base = "";
            if ispc
                base = string(getenv("LOCALAPPDATA"));
            elseif ismac
                home = string(getenv("HOME"));
                if home ~= ""
                    base = string(fullfile(home, "Library", "Application Support"));
                end
            else
                base = string(getenv("XDG_DATA_HOME"));
                if ~startsWith(base, "/")
                    base = "";
                    home = string(getenv("HOME"));
                    if home ~= ""
                        base = string(fullfile(home, ".local", "share"));
                    end
                end
            end
            if base == ""
                d = histdb.Run.temporaryFolder();
                return
            end
            d = string(fullfile(base, "histology_analysis", "provenance"));
        end

        function d = temporaryFolder()
            %TEMPORARYFOLDER The fallback folder when this platform gives none (histdb.backfill looks there too).
            d = string(fullfile(tempdir, "histology_analysis", "provenance"));
        end

        function b = hashLimitBytes()
            %HASHLIMITBYTES Files up to this many bytes are hashed in MATLAB: the client's rule.
            %   labclient.Hasher.limitBytes (its setting HashInProcessMB) with
            %   the client here, else the client's default, DefaultHashMB.
            b = histdb.Run.DefaultHashMB * 2^20;
            try
                if histdb.available()
                    b = double(labclient.Hasher.limitBytes());
                end
            catch
            end
        end
    end

    methods (Static, Access = private)
        function f = blank(p)
            f = struct("path", string(p), "bytes", NaN, "mtime", "", "sha256", "", "role", "", ...
                "kind", "", "format", "", "artifact_id", "", "replaces_sha256", "", ...
                "replaces_artifact_id", "", "replaces_run_id", "");
        end

        function f = describe(p, role, kind, artifactId, hash, limit)
            f = histdb.Run.blank(p);
            f.role = role;
            f.kind = kind;
            f.artifact_id = artifactId;
            [~, ~, ext] = fileparts(p);
            f.format = lower(erase(string(ext), "."));
            s = fileSnapshot(p);
            f.bytes = s.bytes;
            f.mtime = s.mtime;
            if hash && isfinite(s.bytes) && s.bytes <= limit
                f.sha256 = sha256File(p);
            end
        end

        function v = encodable(v)
            %ENCODABLE V when jsonencode can write it; else a note saying what it was.
            try
                jsonencode(v);
            catch ME
                v = struct("not_recorded", "jsonencode could not write the " + class(v) + ...
                    ": " + string(ME.message));
            end
        end

        function h = host()
            h = hostName();
        end

        function warn(ME)
            warning("histdb:Provenance", "The provenance record was not kept: %s", ME.message);
        end
    end
end
