function e = earlierOutput(path, sha256, snapshot)
%EARLIEROUTPUT The artifact and run an earlier provenance record names for the file PATH as it is.
%   e = earlierOutput(path, sha256)             % the file holding bytes SHA256
%   e = earlierOutput(path, "", snapshot)       % not hashed: the file with this size and time
%
% Looks in the .provenance folder beside PATH. Of the records that list an
% output of the same file NAME (case-insensitive: the folder is the same, but
% another computer may reach it by another drive letter or share name) with
% these bytes -- the same SHA-256, or, when SHA256 is "", the same size and
% modification time (SNAPSHOT: bytes, mtime), as the lab database client
% matches a file it knows -- the EARLIEST (by finished_at) wins: the database
% registers a file's bytes once, under the artifact of the first run that
% wrote them, and a later run that wrote the same bytes again is given that
% artifact, not one of its own. So the first record is the one whose artifact
% the database holds, whatever a later record of the same bytes calls it.
%
% E is struct(artifact_id, run_id, sha256) (sha256 as that record has it,
% "" when it was not hashed), or [] when there is none: never a guess.
% Records that cannot be read are skipped.

if nargin < 3
    snapshot = [];
end
e = [];
path = string(path);
sha256 = string(sha256);
bySha = strlength(sha256) == 64;
bySnapshot = ~bySha && isstruct(snapshot) && isfield(snapshot, "bytes") && isfield(snapshot, "mtime") ...
    && isfinite(double(snapshot.bytes)) && strlength(string(snapshot.mtime)) > 0;
if ~bySha && ~bySnapshot
    return
end
[~, n, x] = fileparts(path);
name = n + x;
folder = fullfile(fileparts(path), ".provenance");
if ~isfolder(folder)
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
            if ~strcmpi(fn + fx, name) || strlength(string(f.artifact_id)) == 0
                continue
            end
            if bySha
                same = memberText(f, "sha256") == sha256;
            else
                same = isfield(f, "bytes") && isequal(double(f.bytes), double(snapshot.bytes)) ...
                    && memberText(f, "mtime") == string(snapshot.mtime);
            end
            if same && (isempty(e) || string(rec.finished_at) < best)
                best = string(rec.finished_at);
                e = struct("artifact_id", string(f.artifact_id), "run_id", string(rec.run_id), ...
                    "sha256", memberText(f, "sha256"));
            end
        end
    catch
        % not a record of ours: skipped
    end
end
end

function t = memberText(f, name)
%MEMBERTEXT The member NAME of a decoded file description as one string; "" when it is missing or null.
t = "";
if isfield(f, name) && ~isempty(f.(name))
    t = string(f.(name));
end
end
