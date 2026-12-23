classdef Run < handle
    %HISTDB.RUN What one analysis run read and wrote, with which code and settings: its provenance record.
    %
    %   run = histdb.Run("histology_analysis/ecm_export_for_r", Parameters = opts);
    %   run.input(matFile, Role = "derived", Kind = "ecm_sections");
    %   run.willWrite([profFile; sectFile]);     % what is there now, before it is overwritten
    %   run.output([profFile; sectFile], Role = "derived", Kind = "ecm_csv");
    %   try
    %       ... the analysis writes its files ...
    %   catch ME
    %       run.fail(ME);        % names the files that were written, not the others
    %       rethrow(ME);
    %   end
    %   run.finish();
    %
    % Outputs may be named before or after they are written. Named before,
    % after willWrite, a run that fails half way still says which files it
    % changed. The other members: REMOVED (files the run deleted) and NOTE
    % (something learned on the way, kept with the parameters).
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
    % Nothing is sent to the lab database while a run is going: a Run holds
    % histdb.suspend from its start until it has finished or failed, or is
    % cleared unfinished.
    %
    % The record holds:
    %   run_id          a uuid, which becomes the event's id in the database
    %   pipeline_name   "histology_analysis/<step>"
    %   subject_id      the one subject the run is about ("" for several)
    %   code_version    the commit, "-dirty" with uncommitted changes, asked
    %                   of git when the run starts (histology_code_version);
    %                   code_text, matlab_release
    %   host, os_user, started_at, finished_at, status, error (host and
    %                   os_user as Windows, macOS and Linux each give them)
    %   db_username, person_id, person_email   who the lab database client
    %                   is set up for on this computer (histdb.capturing or
    %                   not); "" without the client. It is who the run is
    %                   recorded for, whoever puts the record in an outbox
    %   parameters      the settings the run was made with (a JSON object), and
    %                   what NOTE added. A number JSON has no form for is the
    %                   text "Inf", "-Inf" or "NaN" in its place; a value that
    %                   cannot be written is an object whose not_recorded says
    %                   why
    %   metadata_source where the sections' metadata came from (kind, as_of)
    %   record_artifact_id  the artifact id of this record's own file: it is
    %                   an output of its event in the lab database (role
    %                   report, kind run_record; histdb.recordAnalysis)
    %   record_file     where this record was put beside its outputs; "" when
    %                   it is in the fallback folder, and then it is no output
    %   removed         files the run deleted: path, bytes, mtime and sha256
    %                   before, and the artifact_id and run_id of the earlier
    %                   record of that file ("" each when not known)
    %   missing_outputs files the run named as outputs and ended well without,
    %                   although they are not there: path, role, kind. They are
    %                   warned of, and are no outputs. A failed run leaves such
    %                   files out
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
    %                   artifact and the run that wrote it). not_hashed says
    %                   why a file that should have a SHA-256 has none (it
    %                   could not be read). An input's changed_since_read is
    %                   true when the description is of the file as it was read
    %                   (Snapshot) and the file has other bytes now. A record
    %                   without these members means "not known", never "none".
    %                   A failed run names only the outputs that are there and
    %                   are not what willWrite found in their place.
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
    % instead. A Run that could not be started warns once, and its methods do
    % nothing. A file that cannot be read costs its own SHA-256 only: it and
    % the others are still in the record.
    %
    % See also HISTDB.RECORDANALYSIS, HISTDB.BACKFILL, HISTDB.FINGERPRINT,
    % HISTOLOGY_CODE_VERSION.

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
        Previous = []   % containers.Map path -> struct(there, sha256, bytes, mtime) of the file before the write (made in the constructor)
        PreviousFile = []   % containers.Map path -> struct(artifact_id, run_id, sha256) of the earlier record of that file
        HashLimit = Inf     % files up to this many bytes are hashed here (hashLimitBytes, once per run)
        Removed struct = struct("path", {}, "bytes", {}, "mtime", {}, "sha256", {}, ...
            "artifact_id", {}, "run_id", {})   % files the run deleted (removed)
        Notes struct = struct("name", {}, "value", {})   % what note added
        Code = struct()     % histology_code_version when the run started
        Quiet = []          % histdb.suspend's hold, from the start of the run to its end
        Listed = []         % containers.Map folder -> when this run last listed its records (recordIndex)
        Off (1,1) logical = false   % the run could not be started: every method does nothing
    end

    methods
        function obj = Run(pipelineName, opts)
            %RUN Start the record of a run of PIPELINENAME ("histology_analysis/<step>").
            %   CachedVersion = true takes a code version up to a minute old
            %   (histology_code_version) instead of asking git, which takes a
            %   few hundred milliseconds: for a save a person waits for. The
            %   record may then miss an edit made to the code in that minute.
            arguments
                pipelineName (1,1) string
                opts.Parameters = struct()
                opts.SubjectId = ""
                opts.MetadataSource = struct()
                opts.CachedVersion (1,1) logical = false
            end
            try
                obj.Quiet = histdb.suspend();
                obj.PipelineName = pipelineName;
                obj.RunId = newId();
                subject = strtrim(string(opts.SubjectId));
                if isempty(subject) || all(ismissing(subject)); subject = ""; end
                obj.SubjectId = subject;
                obj.Parameters = opts.Parameters;
                obj.MetadataSource = opts.MetadataSource;
                obj.StartedAt = datetime("now", "TimeZone", "local");
                obj.Previous = containers.Map("KeyType", "char", "ValueType", "any");
                obj.PreviousFile = containers.Map("KeyType", "char", "ValueType", "any");
                obj.Listed = containers.Map("KeyType", "char", "ValueType", "any");
                obj.HashLimit = histdb.Run.hashLimitBytes();
                obj.Code = codeHere(~opts.CachedVersion);
            catch ME
                obj.Off = true;
                obj.Finished = true;
                obj.Quiet = [];
                histdb.Run.warn("No provenance record is kept of this run", ME);
            end
        end

        function input(obj, paths, opts)
            %INPUT Note files the run read, as they are now (size, time, SHA-256, artifact id).
            %   Hash=false records only the size and time: for a large file
            %   read where a person is waiting (an image behind an ROI save).
            %   A file an earlier record beside it names as it is now takes
            %   that record's artifact_id (and its SHA-256, when not hashed).
            %
            %   Snapshot=F (histdb.fingerprint, taken when the files were
            %   read) records the files F names as F says they were, not as
            %   they are now: data can be in memory for hours, and the file it
            %   came from rewritten meanwhile. changed_since_read is then true
            %   for a file whose bytes are others now, or that is gone. A file
            %   F does not name is recorded as it is now.
            arguments
                obj
                paths string
                opts.Role (1,1) string = "derived"
                opts.Kind (1,1) string = ""
                opts.Hash (1,1) logical = true
                opts.Snapshot = []
            end
            if obj.Off; return; end
            troubled = strings(0, 1);
            try
                paths = unique(paths(strlength(paths) > 0 & ~ismissing(paths)), "stable");
                for p = reshape(paths, 1, [])
                    p = absolutePath(p); %#ok<FXSET>
                    if any(string({obj.Inputs.path}) == p); continue; end
                    try
                        then = histdb.Run.snapshotFor(opts.Snapshot, p);
                        if isempty(then)
                            f = histdb.Run.describe(p, opts.Role, opts.Kind, "", opts.Hash, obj.HashLimit);
                        else
                            f = histdb.Run.describeAsRead(p, opts.Role, opts.Kind, opts.Hash, obj.HashLimit, then);
                        end
                        known = earlierOutput(p, f.sha256, struct("bytes", f.bytes, "mtime", f.mtime), obj.Listed);
                        if ~isempty(known)
                            f.artifact_id = known.artifact_id;
                            if strlength(f.sha256) == 0 && strlength(known.sha256) > 0
                                f.sha256 = known.sha256;
                                f.not_hashed = "";
                            end
                        end
                    catch ME
                        f = histdb.Run.blank(p);
                        f.role = opts.Role;
                        f.kind = opts.Kind;
                        f.not_hashed = "it could not be described: " + string(ME.message);
                    end
                    obj.Inputs(end + 1) = f;
                    if strlength(f.not_hashed) > 0 && isfinite(f.bytes)
                        troubled(end + 1, 1) = p + ": " + f.not_hashed; %#ok<AGROW>
                    end
                end
            catch ME
                histdb.Run.warn("Some inputs could not be put in the provenance record", ME);
            end
            histdb.Run.tellUnhashed(troubled);
        end

        function willWrite(obj, paths)
            %WILLWRITE Before a file is written, note what is in its place now (replaces_sha256).
            %   Call it before the files are written, for every file the run
            %   writes or deletes: what a failed run changed, what an output
            %   replaced and what a removed file was are all known from here.
            %   A file over the hash limit is hashed only when an earlier
            %   record names it as it is now (size and time): the record's
            %   SHA-256 when it has one, else one read of the file here.
            arguments
                obj
                paths string
            end
            if obj.Off; return; end
            troubled = strings(0, 1);
            for p = reshape(paths, 1, [])
                try
                    if strlength(p) == 0 || ismissing(p); continue; end
                    p = absolutePath(p); %#ok<FXSET>
                    if isKey(obj.Previous, char(p))
                        continue
                    end
                    before = struct("there", isfile(p), "sha256", "", "bytes", NaN, "mtime", "");
                    obj.Previous(char(p)) = before;
                    if ~before.there
                        continue
                    end
                    snap = fileSnapshot(p);
                    before.bytes = snap.bytes;
                    before.mtime = snap.mtime;
                    obj.Previous(char(p)) = before;   % kept also when it cannot be hashed
                    if snap.bytes <= obj.HashLimit
                        before.sha256 = sha256File(p);
                        earlier = earlierOutput(p, before.sha256, [], obj.Listed);
                    else
                        earlier = earlierOutput(p, "", snap, obj.Listed);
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
                catch ME
                    troubled(end + 1, 1) = p + ": " + string(ME.message); %#ok<AGROW>
                end
            end
            if ~isempty(troubled)
                warning("histdb:Provenance", "%d file(s) about to be overwritten could not be read, so the " + ...
                    "provenance record will not say what they held. The first: %s", numel(troubled), troubled(1));
            end
        end

        function output(obj, paths, opts)
            %OUTPUT Note files the run writes or wrote (described when the run finishes).
            %   They may be named before they are written, after willWrite: a
            %   run that fails then names those it changed and no others.
            arguments
                obj
                paths string
                opts.Role (1,1) string = "derived"
                opts.Kind (1,1) string = ""
            end
            if obj.Off; return; end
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
                histdb.Run.warn("Some outputs could not be put in the provenance record", ME);
            end
        end

        function removed(obj, paths)
            %REMOVED Note files the run deleted: what each held, and the run that had written it.
            %   What a file held is what willWrite found, so willWrite is
            %   called for it before it is deleted. A file that was not there
            %   then, or that is there now, was not removed and is left out.
            arguments
                obj
                paths string
            end
            if obj.Off; return; end
            try
                paths = unique(paths(strlength(paths) > 0 & ~ismissing(paths)), "stable");
                for p = reshape(paths, 1, [])
                    p = absolutePath(p); %#ok<FXSET>
                    if isfile(p) || any(string({obj.Removed.path}) == p); continue; end
                    gone = struct("path", p, "bytes", NaN, "mtime", "", "sha256", "", "artifact_id", "", "run_id", "");
                    if isKey(obj.Previous, char(p))
                        before = obj.Previous(char(p));
                        if ~before.there; continue; end
                        gone.bytes = before.bytes;
                        gone.mtime = before.mtime;
                        gone.sha256 = before.sha256;
                    end
                    if isKey(obj.PreviousFile, char(p))
                        earlier = obj.PreviousFile(char(p));
                        gone.artifact_id = earlier.artifact_id;
                        gone.run_id = earlier.run_id;
                    end
                    obj.Removed(end + 1) = gone;
                end
            catch ME
                histdb.Run.warn("Some removed files could not be put in the provenance record", ME);
            end
        end

        function note(obj, name, value)
            %NOTE Keep VALUE in the record's parameters as the member NAME (something learned during the run).
            %   run.note("files_not_combined", struct("path", p, "message", m))
            %   A name noted before is given the new value. A setting the run
            %   was started with is never overwritten: a note of that name is
            %   kept as NAME_1.
            arguments
                obj
                name (1,1) string
                value
            end
            if obj.Off; return; end
            try
                name = string(matlab.lang.makeValidName(name));
                k = find(string({obj.Notes.name}) == name, 1);
                if isempty(k); k = numel(obj.Notes) + 1; end
                obj.Notes(k).name = name;
                obj.Notes(k).value = value;
            catch ME
                histdb.Run.warn("The note " + name + " could not be put in the provenance record", ME);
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
                [rec, outs] = obj.record(opts.Status, opts.Error);
                file = obj.writeRecord(rec, outs);
                obj.SidecarFile = file;
            catch ME
                obj.Quiet = [];
                histdb.Run.warn("The provenance record was not kept", ME);
                return
            end
            obj.Quiet = [];   % the run is over: what waits may be sent again
            % Never an error: a record that could not be kept is one line in the
            % log, and stays on disk for histdb.backfill.
            if histdb.recordAnalysis(file)
                histdb.start();   % a MATLAB that recorded something sends it: a script has no window to start the sender
            end
        end

        function file = fail(obj, ME)
            %FAIL Write the record of a run that stopped with error ME.
            %   Of the outputs named so far it keeps those the run changed: a
            %   file that is not there, or that still is what willWrite found,
            %   is left out.
            file = obj.finish(Status = "failed", Error = string(ME.message));
        end
    end

    methods (Access = private)
        function [rec, outs] = record(obj, status, err)
            outs = obj.Outputs;
            keep = true(1, numel(outs));
            absent = struct("path", {}, "role", {}, "kind", {});
            troubled = strings(0, 1);
            for k = 1:numel(outs)
                p = outs(k).path;
                if status == "succeeded" && ~isfile(p)
                    keep(k) = false;
                    absent(end + 1) = struct("path", p, "role", outs(k).role, "kind", outs(k).kind); %#ok<AGROW>
                    continue
                end
                try
                    f = histdb.Run.describe(p, outs(k).role, outs(k).kind, "", true, obj.HashLimit);
                catch ME
                    f = outs(k);
                    f.not_hashed = "it could not be described: " + string(ME.message);
                end
                before = [];
                if isKey(obj.Previous, char(p))
                    before = obj.Previous(char(p));
                end
                known = ~isempty(before) && before.there;
                if strlength(f.sha256) == 0 && strlength(f.not_hashed) == 0 && known && strlength(before.sha256) == 64 ...
                        && isequal(double(before.bytes), double(f.bytes))
                    % over the limit, written again at its place with the size it had: only the
                    % bytes say whether it is that file or a new one, so it is hashed here
                    try
                        f.sha256 = sha256File(p);
                    catch ME
                        f.not_hashed = string(ME.message);
                    end
                end
                if status == "failed" && ~histdb.Run.wasWritten(f, before)
                    keep(k) = false;
                    continue
                end
                if strlength(f.not_hashed) > 0 && isfinite(f.bytes)
                    troubled(end + 1, 1) = p + ": " + f.not_hashed; %#ok<AGROW>
                end
                f.artifact_id = newId();
                if strlength(f.sha256) > 0
                    % the bytes an earlier run wrote here: that file, under its artifact
                    try
                        same = earlierOutput(p, f.sha256, [], obj.Listed);
                        if ~isempty(same); f.artifact_id = same.artifact_id; end
                    catch ME
                        histdb.Run.warn("The earlier records beside " + p + " could not be looked through", ME);
                    end
                end
                % Other bytes than before: the SHA-256 says so, or the size does when there is none
                other = strlength(f.sha256) > 0 || (known && ~isequal(double(before.bytes), double(f.bytes)));
                if known && other && strlength(before.sha256) > 0 && before.sha256 ~= f.sha256
                    f.replaces_sha256 = before.sha256;
                    if isKey(obj.PreviousFile, char(p))
                        earlier = obj.PreviousFile(char(p));
                        f.replaces_artifact_id = earlier.artifact_id;
                        f.replaces_run_id = earlier.run_id;
                    end
                end
                outs(k) = f;
            end
            histdb.Run.tellUnhashed(troubled);
            if ~isempty(absent)
                warning("histdb:Provenance", "%d file(s) the run was to write are not there; the provenance " + ...
                    "record says so. The first: %s", numel(absent), absent(1).path);
            end
            outs = rmfield(outs(keep), "changed_since_read");   % said of an input only
            code = obj.Code;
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
                "parameters", "", ...
                "metadata_source", "", ...
                "record_artifact_id", newId(), ...
                "record_file", "", ...
                "inputs", {num2cell(obj.Inputs)}, ...
                "outputs", {num2cell(outs)}, ...
                "removed", {num2cell(obj.Removed)}, ...
                "missing_outputs", {num2cell(absent)});
            % set here and not in struct(), which makes a list of a cell
            rec.parameters = histdb.Run.encodable(obj.withNotes());
            rec.metadata_source = histdb.Run.encodable(obj.MetadataSource);
        end

        function v = withNotes(obj)
            %WITHNOTES The run's parameters with what note added.
            v = obj.Parameters;
            if isempty(obj.Notes); return; end
            if ~(isstruct(v) && isscalar(v))
                v = struct();
                v.parameters = obj.Parameters;
            end
            for k = 1:numel(obj.Notes)
                name = matlab.lang.makeUniqueStrings(char(obj.Notes(k).name), fieldnames(v));
                v.(name) = obj.Notes(k).value;
            end
        end

        function file = writeRecord(obj, rec, outs)
            step = extractAfter(obj.PipelineName, "/");
            if ismissing(step) || step == ""; step = obj.PipelineName; end
            step = regexprep(step, "[^A-Za-z0-9_-]", "_");
            name = string(datetime("now", "Format", "yyyyMMdd'T'HHmmss")) + "_" + step + "_" + ...
                extractBefore(obj.RunId, 9) + ".json";
            folders = strings(0, 1);
            if ~isempty(outs)
                folders(end + 1) = fullfile(fileparts(outs(1).path), ".provenance");
            end
            folders(end + 1) = histdb.Run.fallbackFolder();
            why = "";
            for k = 1:numel(folders)
                candidate = string(fullfile(folders(k), name));
                % The record says where it was put, so that whoever puts it in an
                % outbox later, from any computer, names the same file.
                rec.record_file = "";
                if k < numel(folders); rec.record_file = candidate; end
                text = string(jsonencode(rec, PrettyPrint = true));
                try
                    writeTextAtomic(candidate, text);
                    file = candidate;
                catch ME
                    why = string(ME.message);
                    continue   % not writable: the next folder
                end
                try
                    recordIndex(folders(k), [], true);   % another run going on here looks again
                catch
                end
                return
            end
            error("histdb:CannotWrite", "The record of %s could not be written anywhere: %s", obj.PipelineName, why);
        end
    end

    methods (Static, Hidden)
        function f = noFiles()
            %NOFILES An empty list of file descriptions.
            f = struct("path", {}, "bytes", {}, "mtime", {}, "sha256", {}, "role", {}, ...
                "kind", {}, "format", {}, "artifact_id", {}, "replaces_sha256", {}, ...
                "replaces_artifact_id", {}, "replaces_run_id", {}, "not_hashed", {}, "changed_since_read", {});
        end

        function id = idWithoutJava()
            %IDWITHOUTJAVA The uuid a MATLAB with no Java gives a run (for the tests).
            id = uuidWithoutJava();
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
                "replaces_artifact_id", "", "replaces_run_id", "", "not_hashed", "", ...
                "changed_since_read", false);
        end

        function f = describe(p, role, kind, artifactId, hash, limit)
            %DESCRIBE The file P as it is now. One that cannot be read has no SHA-256, and not_hashed says why.
            f = histdb.Run.blank(p);
            f.role = role;
            f.kind = kind;
            f.artifact_id = artifactId;
            [~, ~, ext] = fileparts(p);
            f.format = lower(erase(string(ext), "."));
            s = fileSnapshot(p);
            f.bytes = s.bytes;
            f.mtime = s.mtime;
            if hash && ~isfinite(s.bytes)
                f.not_hashed = "there is no such file";
            elseif hash && s.bytes <= limit
                try
                    f.sha256 = sha256File(p);
                catch ME
                    f.not_hashed = string(ME.message);
                end
            end
        end

        function f = describeAsRead(p, role, kind, hash, limit, then)
            %DESCRIBEASREAD The file P as THEN says it was (snapshotFor), and whether it has other bytes now.
            f = histdb.Run.blank(p);
            f.role = role;
            f.kind = kind;
            [~, ~, ext] = fileparts(p);
            f.format = lower(erase(string(ext), "."));
            f.bytes = then.bytes;
            f.mtime = then.mtime;
            f.sha256 = then.sha256;
            f.not_hashed = then.not_hashed;
            now = fileSnapshot(p);
            same = isequaln(now.bytes, f.bytes) && now.mtime == f.mtime;
            if hash && isfinite(now.bytes) && now.bytes <= limit && (strlength(f.sha256) == 64 || same)
                try
                    h = sha256File(p);
                    if strlength(f.sha256) == 64
                        same = h == f.sha256;   % the bytes decide: a file copied or touched is not a changed one
                    else
                        f.sha256 = h;           % still the file that was read, by its size and time
                        f.not_hashed = "";
                    end
                catch ME
                    if strlength(f.sha256) == 0; f.not_hashed = string(ME.message); end
                end
            end
            f.changed_since_read = ~same;
        end

        function s = snapshotFor(F, p)
            %SNAPSHOTFOR What the fingerprints F (histdb.fingerprint) say of the file P: bytes, mtime, sha256, not_hashed; [] when nothing.
            s = [];
            if ~isstruct(F) || ~all(isfield(F, ["path", "bytes", "mtime", "sha256"])); return; end
            k = find(string({F.path}) == p, 1);
            if isempty(k); return; end
            s = struct("bytes", NaN, "mtime", string(F(k).mtime), "sha256", string(F(k).sha256), "not_hashed", "");
            if ~isempty(F(k).bytes); s.bytes = double(F(k).bytes); end
            if isfield(F, "not_hashed"); s.not_hashed = string(F(k).not_hashed); end
        end

        function tf = wasWritten(f, before)
            %WASWRITTEN True when the output F of a failed run is a file the run made or changed.
            %   BEFORE is what willWrite found in its place, [] when it was not
            %   asked: a file that is there is then the caller's word.
            tf = isfile(f.path);
            if ~tf || isempty(before) || ~before.there
                return
            end
            if strlength(f.sha256) == 64 && strlength(before.sha256) == 64
                tf = f.sha256 ~= before.sha256;
            else
                tf = ~(isequal(double(f.bytes), double(before.bytes)) && string(f.mtime) == before.mtime);
            end
        end

        function v = encodable(v)
            %ENCODABLE V in a form jsonencode writes without losing anything silently.
            %   A finite value is as it was given. In a numeric array with
            %   Inf, -Inf or NaN, which jsonencode would all write as null,
            %   these are the texts "Inf", "-Inf" and "NaN", in the array's
            %   usual form. What jsonencode cannot write is replaced, in its
            %   place, by a note saying what it was.
            try
                if isstruct(v)
                    for k = 1:numel(v)
                        for name = reshape(string(fieldnames(v)), 1, [])
                            v(k).(name) = histdb.Run.encodable(v(k).(name));
                        end
                    end
                    return
                end
                if iscell(v)
                    for k = 1:numel(v)
                        v{k} = histdb.Run.encodable(v{k});
                    end
                    return
                end
                if istable(v)
                    rows = table2struct(v);
                    told = histdb.Run.encodable(rows);
                    if ~isequaln(told, rows); v = num2cell(told); end   % a list of rows, as jsonencode writes a table
                elseif isfloat(v) && isreal(v) && ~issparse(v) && ~all(isfinite(v), "all")
                    if isscalar(v)
                        v = histdb.Run.nested(v, []);
                    elseif isvector(v)
                        v = histdb.Run.nested(v, numel(v));
                    else
                        v = histdb.Run.nested(v, size(v));
                    end
                end
                jsonencode(v);
            catch ME
                v = struct("not_recorded", "jsonencode could not write the " + class(v) + ...
                    ": " + string(ME.message));
            end
        end

        function c = nested(v, sz)
            %NESTED The numbers V, of size SZ, as the nested lists jsonencode writes, with text for the ones that are not finite.
            if isempty(sz)
                c = v;
                if ~isfinite(v)
                    if isnan(v); c = "NaN"; elseif v > 0; c = "Inf"; else; c = "-Inf"; end
                end
                return
            end
            c = cell(1, sz(1));
            for k = 1:sz(1)
                c{k} = histdb.Run.nested(v(k:sz(1):end), sz(2:end));
            end
        end

        function h = host()
            h = hostName();
        end

        function warn(what, ME)
            warning("histdb:Provenance", "%s: %s", what, ME.message);
        end

        function tellUnhashed(troubled)
            %TELLUNHASHED One warning for the files that are in the record without their SHA-256.
            if isempty(troubled); return; end
            warning("histdb:Provenance", "The provenance record names %d file(s) without a SHA-256, because " + ...
                "they could not be read. The first: %s", numel(troubled), troubled(1));
        end
    end
end
