function e = earlierOutput(path, sha256, snapshot, listed)
%EARLIEROUTPUT The artifact and run an earlier provenance record names for the file PATH as it is.
%   e = earlierOutput(path, sha256)             % the file holding bytes SHA256
%   e = earlierOutput(path, "", snapshot)       % not hashed: the file with this size and time
%   e = earlierOutput(path, sha256, snapshot, listed)   % within one run (see recordIndex)
%
% Looks in the .provenance folder beside PATH. Of the records that list an
% output of the same file NAME (case-insensitive: the folder is the same, but
% another computer may reach it by another drive letter or share name) with
% these bytes -- the same SHA-256, or, when SHA256 is "", the same size and
% modification time (SNAPSHOT: bytes, mtime), as the lab database client
% matches a file it knows -- the EARLIEST (by finished_at, as an instant:
% records written in other time zones, or on either side of a clock change,
% are in their true order) wins: the database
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
if nargin < 4
    listed = [];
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
t = recordIndex(string(fullfile(fileparts(path), ".provenance")), listed);
same = t.name == lower(n + x);
if bySha
    same = same & t.sha256 == sha256;
else
    same = same & t.bytes == double(snapshot.bytes) & t.mtime == string(snapshot.mtime);
end
k = find(same);
if isempty(k)
    return
end
[~, first] = min(t.when(k));
k = k(first);
e = struct("artifact_id", t.artifact_id(k), "run_id", t.run_id(k), "sha256", t.sha256(k));
end
