function [kept, status, why] = recordAnalysis(file)
%HISTDB.RECORDANALYSIS Keep a run's provenance record in the lab database client's outbox, as an analysis event.
%   kept = histdb.recordAnalysis(file)                  % the record file histdb.Run wrote
%   [kept, status, why] = histdb.recordAnalysis(file)
%
% The door's record<What> for this program's one kind of event (INTEGRATING.md,
% "One shape for every program"). histdb.Run calls it when a run finishes, and
% histdb.backfill for records kept while the database was off.
%
% The record becomes one analysis event (labclient.Bundles.event, tool
% "histology_analysis") whose id is the run's id, by the lab database's rules
% as the lab's other programs record theirs:
%   - parameters: the record itself, its file's JSON text as written;
%   - inputs: the files the run read, each by the artifact id an earlier
%     record gave it (the database links it to the event that wrote it
%     whichever record reaches it first), else by its SHA-256 (found when the
%     database has the file), else listed by the client as unresolved;
%   - outputs: the files the run wrote, with their SHA-256 (so the database
%     can tell copies and earlier versions apart; an output that overwrote an
%     earlier run's file names that file's artifact in Replaces, and the event
%     is sent after the earlier run's record when that is in the outbox), and
%     the record's own file beside them (role report, kind run_record, its
%     record_artifact_id), where the record says it was put (record_file), with
%     the size of its text and the time the run finished. An output too large
%     to hash in MATLAB is hashed by
%     the client out of process, started here;
%   - the subject is the run's one subject or none, and the code version and
%     environment are the record's. The event is always built from
% the record file as written, so a record kept now and one kept later by
% histdb.backfill, from this computer or another and whatever the folder is
% called there, has the same digest, and the database writes it once
% whichever arrives (it keeps the record's digest with the event).
%
% Who the run is recorded for is the record's too: the database login and
% person set up on the computer that made the run (db_username, person_id,
% person_email), with its host and os_user. A record kept under another
% login is held by the client until that person says "send as me". Only a
% record that names no login (made without the client) is recorded for the
% login set up here.
%
% Returns
%   kept: true when the record is in the outbox: put there now, there
%       already (the same record), or replacing one not sent yet. False when
%       this computer keeps no records for the lab database
%       (histdb.capturing), or when it could not be put there: that goes to
%       the log in one line, "Lab database: the run was not recorded
%       (<reason>)."
%   status: "off", "failed", or labclient.Outbox.put's answer: "added",
%       "unchanged" or "replaced".
%   why: the reason when status is "failed", else "".
%
% Never an error.
%
% See also HISTDB.RUN, HISTDB.BACKFILL, LABCLIENT.BUNDLES.

arguments
    file (1,1) string
end

kept = false;
status = "off";
why = "";
if ~histdb.capturing()
    return
end

try
    [status, kept] = keep(file);
catch ME
    status = "failed";
    why = string(ME.message);
    warning("histdb:NotRecorded", "Lab database: the run was not recorded (%s).", why);
end

end

function [status, kept] = keep(file)
%KEEP Build the analysis event from the record FILE and put it in the outbox; errors are the caller's.

% The file as written, never the struct the run still holds: the same text
% gives the same event, however often and from wherever it is kept.
recordText = readTextUtf8(file);
rec = jsondecode(recordText);

inputs = labclient.Bundles.noItems();
for f = asList(rec.inputs)
    inputs(end + 1) = labclient.Bundles.item(string(f.path), Role = string(f.role), ...
        Kind = string(f.kind), Format = string(f.format), Sha256 = string(f.sha256), ...
        ArtifactId = member(f, "artifact_id"), Snapshot = snapshotOf(f)); %#ok<AGROW>
end

outputs = labclient.Bundles.noItems();
after = strings(1, 0);
for f = asList(rec.outputs)
    attributes = struct();
    if isfield(f, "replaces_sha256") && strlength(string(f.replaces_sha256)) > 0
        attributes.replaces_sha256 = string(f.replaces_sha256);
    end
    replaces = "";
    if isfield(f, "replaces_artifact_id") && strlength(string(f.replaces_artifact_id)) > 0
        % What the record names, always: the same record file gives the same
        % bundle whatever the outbox holds. A file the database does not have
        % is skipped by the sender (a note, not a failure).
        replaces = string(f.replaces_artifact_id);
        if isfield(f, "replaces_run_id") && strlength(string(f.replaces_run_id)) > 0
            after(end + 1) = string(f.replaces_run_id); %#ok<AGROW>
        end
    end
    outputs(end + 1) = labclient.Bundles.item(string(f.path), Role = string(f.role), ...
        Kind = string(f.kind), Format = string(f.format), Sha256 = string(f.sha256), ...
        ArtifactId = string(f.artifact_id), Replaces = replaces, Attributes = attributes, ...
        Snapshot = snapshotOf(f)); %#ok<AGROW>
end
own = ownFile(rec, file);
if ~isempty(own)
    outputs(end + 1) = own;
end

environment = struct("app", string(rec.app), "code_text", string(rec.code_text), ...
    "matlab_release", string(rec.matlab_release), "host", string(rec.host), ...
    "os_user", string(rec.os_user), "metadata_source", rec.metadata_source);

detail = struct( ...
    "pipeline_name", string(rec.pipeline_name), ...
    "code_version", string(rec.code_version), ...
    "parameters_json", recordText, ...   % the whole record, as its file holds it
    "environment_json", string(jsonencode(environment)), ...
    "started_at", string(rec.started_at), ...
    "finished_at", string(rec.finished_at), ...
    "status", string(rec.status));

% The record file by its name, never its path: the path differs between
% computers, and the attributes are part of the digest.
[~, recName, recExt] = fileparts(file);
attributes = struct("app", string(rec.app), "provenance_file", recName + recExt);
if strlength(string(rec.error)) > 0
    attributes.error = string(rec.error);
end

by = labclient.Bundles.capturedBy();
if member(rec, "host") ~= ""; by.host = member(rec, "host"); end
if member(rec, "os_user") ~= ""; by.os_user = member(rec, "os_user"); end
performer = struct("person_id", "", "person_email", "");
if member(rec, "db_username") ~= ""
    by.db_username = member(rec, "db_username");
    by.person_id = member(rec, "person_id");
    by.person_email = member(rec, "person_email");
    performer = struct("person_id", by.person_id, "person_email", by.person_email);
end

b = labclient.Bundles.event( ...
    Tool = "histology_analysis", ...
    EventId = string(rec.run_id), ...
    EventType = "analysis", ...
    OccurredAt = string(rec.started_at), ...
    Detail = detail, ...
    Attributes = attributes, ...
    SubjectId = string(rec.subject_id), ...
    Performer = performer, ...
    CapturedBy = by, ...
    Inputs = inputs, ...
    Outputs = outputs, ...
    After = unique(after, "stable"), ...
    CapturedAt = string(rec.finished_at));   % the record's own time, so the bundle is the same bytes however often it is kept

b = labclient.Bundles.seal(b);
status = string(labclient.Outbox.put(b));
kept = true;
labclient.DB.outboxChanged();
startLarge(b);

end

function it = ownFile(rec, file)
%OWNFILE The record's own file as an output of its event, or [] when it is not beside the outputs.
%   The file the record names by its record_artifact_id is the one Run wrote
%   beside its first output (<folder>/.provenance/<name>), whichever copy of
%   it is read here, so the same record gives the same bundle. A record kept
%   in the fallback folder (no outputs, or a folder that could not take it)
%   is not under a storage root, and would hold its event: it is not named.
%   The record says which it is (record_file), and nothing of this computer is
%   asked: the folder may be reached by another path here, or have moved. The
%   size is that of the record's text and the time the one the run finished;
%   the client looks at neither on disk, because the SHA-256 is given.
it = [];
id = member(rec, "record_artifact_id");
if isfield(rec, "record_file")
    place = member(rec, "record_file");
    if id ~= "" && place ~= ""
        text = fileSnapshot(file);
        when = regexprep(string(rec.finished_at), "(\.\d{3})\d+", "$1");   % to the millisecond, as a file's time is written
        it = labclient.Bundles.item(place, Role = "report", Kind = "run_record", Format = "json", ...
            Sha256 = sha256File(file), ArtifactId = id, Snapshot = struct("bytes", text.bytes, "mtime", when));
    end
    return
end

% A record written before record_file was: what is on disk here decides, as it did then.
outs = asList(rec.outputs);
if id == "" || isempty(outs)
    return
end
[~, recName, recExt] = fileparts(file);
beside = string(fullfile(fileparts(string(outs(1).path)), ".provenance", recName + recExt));
if ~isfile(beside)
    return
end
h = sha256File(file);
if sha256File(beside) ~= h
    return
end
it = labclient.Bundles.item(beside, Role = "report", Kind = "run_record", Format = "json", ...
    Sha256 = h, ArtifactId = id);
end

function startLarge(b)
%STARTLARGE Start the client's out-of-process hashing of the outputs too large to hash in MATLAB.
%   The client's timer would start them too (labclient.Hasher.work); this
%   starts them at once, as the lab's other programs do. A job that cannot be
%   started is a warning: the record is in the outbox, and the timer tries again.
o = b.record.outputs;
if isempty(o); return; end
limit = labclient.Hasher.limitBytes();
for k = 1:numel(o)
    if strlength(string(o(k).sha256)) == 64 || ~(double(o(k).bytes) > limit)
        continue
    end
    try
        labclient.Hasher.start(o(k), b.bundle_id + "_" + k, "histology_analysis");
    catch ME
        warning("histdb:Hash", "The lab database client could not start hashing %s: %s", o(k).path, ME.message);
    end
end
end

function list = asList(x)
%ASLIST The decoded JSON list X as a row of structs (jsondecode gives a struct array or a cell).
if isempty(x)
    list = struct([]);
    list = reshape(list, 1, 0);
    return
end
if iscell(x)
    list = [x{:}];
else
    list = reshape(x, 1, []);
end
end

function t = member(rec, name)
%MEMBER The member NAME of the record as text; "" when it is not there or empty.
t = "";
if isfield(rec, name) && ~isempty(rec.(name))
    t = strtrim(string(rec.(name)));
end
end

function s = snapshotOf(f)
bytes = f.bytes;
if isempty(bytes); bytes = NaN; end
s = struct("bytes", double(bytes), "mtime", string(f.mtime));
end
