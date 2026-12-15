function e = earlierOutput(path, sha256)
%EARLIEROUTPUT The artifact and run an earlier provenance record names for the file PATH holding bytes SHA256.
%   e = earlierOutput(path, sha256)
%
% Looks in the .provenance folder beside PATH. Of the records that list PATH
% as an output with these bytes, the latest (by finished_at) wins. [] when
% there is none: never a guess. Records that cannot be read are skipped.

e = [];
path = string(path);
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
            if strcmpi(string(f.path), path) && string(f.sha256) == string(sha256) ...
                    && strlength(string(f.artifact_id)) > 0 && string(rec.finished_at) >= best
                best = string(rec.finished_at);
                e = struct("artifact_id", string(f.artifact_id), "run_id", string(rec.run_id));
            end
        end
    catch
        % not a record of ours: skipped
    end
end
end
