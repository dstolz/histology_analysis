function r = backfill(roots, opts)
%HISTDB.BACKFILL Put the provenance records that never reached the outbox into it.
%   r = histdb.backfill(roots)
%   r = histdb.backfill()          % only the records kept in the fallback folder
%   r = histdb.backfill(roots, Others = true)   % also other people's runs that name no login
%   histdb.backfill(roots)         % says what it did
%
% A run writes its provenance record beside its outputs whatever the state of
% the lab database (histdb.Run). It reaches the outbox at once only when this
% computer was keeping records for the database then (histdb.capturing): a
% run made with the database turned off, or before the client could be used,
% or on a computer without it, left its record on disk only. This finds those
% records, under the folders ROOTS (every .provenance folder at any depth)
% and in the fallback folder (histdb.Run.fallbackFolder, and the temporary
% folder's, histdb.Run.temporaryFolder, used when this platform gives no
% folder for application data), and puts each one
% the outbox does not hold yet, in any state, into it (histdb.recordAnalysis). A
% record sent before is not sent again; a record sent twice is written once by
% the database anyway (its id and digest).
%
% When it put records in the outbox it starts the sender (histdb.start), so they
% are sent while this MATLAB stays open; histdb.flush sends at once. What is not
% sent when MATLAB closes waits in the outbox for the next one.
%
% Whose runs. A record made with the client names the database login it was
% made under, and is recorded for that person whoever puts it in the outbox
% (the client holds a record of another login until that person, or you,
% says "send as me"). A record made without the client names only the
% operating-system user. When that is you, it is kept as yours. When it is
% someone else, it is left out and counted (others): kept from here it would
% be recorded as your work. Others = true keeps those too, as the login set
% up here; the record still says which user and computer made the run.
%
% Returns
%   r: struct with found (records seen), queued (put in the outbox now),
%      already (in the outbox before), others (left out: another user's runs
%      that name no login), failed (could not be read or kept),
%      problems (one line per failure) and message.
% Called with no output it prints the folders it looks in, the message and the
% first few problems instead.
%
% Never an error.
%
% See also HISTDB.RUN, HISTDB.RECORDANALYSIS.

arguments
    roots string = strings(0, 1)
    opts.Others (1,1) logical = false
end

talk = nargout == 0;
r = collect(roots, opts.Others, talk);
if talk
    fprintf("%s\n", r.message);
    shown = min(5, numel(r.problems));
    for k = 1:shown
        fprintf("  %s\n", r.problems(k));
    end
    if numel(r.problems) > shown
        fprintf("  ... and %d more (r = histdb.backfill(...); r.problems)\n", numel(r.problems) - shown);
    end
    clear r   % said already: no answer is left in ans
end

end

function r = collect(roots, others, talk)
%COLLECT Find the records and put those missing from the outbox into it; TALK says first where it looks.

r = struct("found", 0, "queued", 0, "already", 0, "others", 0, "failed", 0, ...
    "problems", strings(0, 1), "message", "");
me = lower(osUser());

if ~histdb.capturing()
    r.message = "This computer keeps no records for the lab database (the client cannot be used, " + ...
        "or the database is turned off here), so nothing was put in the outbox.";
    return
end

files = strings(0, 1);
trees = reshape(roots, [], 1);                    % every .provenance folder below each
flat = unique([histdb.Run.fallbackFolder(); histdb.Run.temporaryFolder()], "stable");   % the records in each
folders = [trees; flat];
for k = 1:numel(folders)
    f = folders(k);
    if ~isfolder(f); continue; end
    if talk
        fprintf("Looking for provenance records under %s ...\n", f);
    end
    if k > numel(trees)
        d = dir(fullfile(f, "*.json"));
    else
        d = dir(fullfile(f, "**", ".provenance", "*.json"));
    end
    files = [files; string(fullfile({d.folder}, {d.name}))']; %#ok<AGROW>
end
files = unique(files, "stable");
[~, names, exts] = fileparts(files);
[~, order] = sort(names + exts);
files = files(order);   % by file name, which starts with the time: an earlier run is kept first

for file = reshape(files, 1, [])
    try
        rec = jsondecode(fileread(file));
        if ~isstruct(rec) || ~isfield(rec, "format") || string(rec.format) ~= histdb.Run.Format
            continue
        end
        r.found = r.found + 1;
        if labclient.Outbox.stateOf(string(rec.run_id), Tool = "histology_analysis") ~= ""
            r.already = r.already + 1;
            continue
        end
        if ~others && anothersRun(rec, me)
            r.others = r.others + 1;
            continue
        end
        [kept, status, why] = histdb.recordAnalysis(file);
        if kept
            r.queued = r.queued + 1;
        else
            if status == "off"
                why = "this computer keeps no records for the lab database";
            end
            r.failed = r.failed + 1;
            r.problems(end + 1, 1) = file + ": " + why;
        end
    catch ME
        r.failed = r.failed + 1;
        r.problems(end + 1, 1) = file + ": " + string(ME.message);
    end
end

r.message = sprintf("%d provenance record(s) found: %d put in the outbox now, %d in it already, " + ...
    "%d could not be kept.", r.found, r.queued, r.already, r.failed);
if r.queued > 0
    histdb.start();   % a script or a plain MATLAB has no window that started the sender
    r.message = r.message + " They are sent while this MATLAB stays open (histdb.flush() sends now).";
end
if r.others > 0
    r.message = r.message + sprintf(" %d left out: runs of another user that name no database login " + ...
        "(keep them from that user's account, or with Others = true as yours).", r.others);
end

end

function tf = anothersRun(rec, me)
%ANOTHERSRUN True for a record that names no database login and another operating-system user than ME.
tf = false;
if isfield(rec, "db_username") && strlength(strtrim(string(rec.db_username))) > 0
    return   % it says whose it is: the client holds it for that login
end
if ~isfield(rec, "os_user") || isempty(rec.os_user); return; end
theirs = lower(strtrim(string(rec.os_user)));
tf = theirs ~= "" && me ~= "" && theirs ~= me;
end
