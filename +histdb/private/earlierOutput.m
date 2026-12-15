function e = earlierOutput(path, sha256)
%EARLIEROUTPUT The artifact and run an earlier provenance record names for the file PATH holding bytes SHA256.
%   e = earlierOutput(path, sha256)
%
% Looks in the .provenance folder beside PATH. Of the records that list an
% output of the same file NAME (case-insensitive: the folder is the same, but
% another computer may reach it by another drive letter or share name) with
% these bytes, the EARLIEST (by finished_at) wins: the database registers a
% file's bytes once, under the artifact of the first run that wrote them, and
% a later run that wrote the same bytes again is given that artifact, not one
% of its own. So the first record is the one whose artifact the database
% holds, whatever a later record of the same bytes calls it. [] when there is
% none: never a guess. Records that cannot be read are skipped.

e = [];
path = string(path);
[~, n, x] = fileparts(path);
name = n + x;
folder = fullfile(fileparts(path), ".provenance");
if ~isfolder(folder) || strlength(sha256) == 0
    return
end
best = "";
for d = reshape(dir(fullfile(folder, "*.json")), 1, [])
    try
        rec = jsondecode(fileread(fullfile(d.folder, d.name)));
        if ~isstruct(rec) || ~isfield(rec, "outputs") || isempty(rec.outputs)
            continue
        end
        outs = rec.outputs;
        if iscell(outs); outs = [outs{:}]; end
        for f = reshape(outs, 1, [])
            [~, fn, fx] = fileparts(string(f.path));
            if strcmpi(fn + fx, name) && string(f.sha256) == string(sha256) ...
                    && strlength(string(f.artifact_id)) > 0 ...
                    && (isempty(e) || string(rec.finished_at) < best)
                best = string(rec.finished_at);
                e = struct("artifact_id", string(f.artifact_id), "run_id", string(rec.run_id));
            end
        end
    catch
        % not a record of ours: skipped
    end
end
end
