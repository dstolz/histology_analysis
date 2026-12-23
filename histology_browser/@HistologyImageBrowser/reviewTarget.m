function target = reviewTarget(obj)
%REVIEWTARGET Work out which tracker rows a review write would reach.
% One function answers this for the write and for the warning given in its
% place, so what the status bar says is wrong and what a key press does cannot
% disagree.
%
% Returns
%   target: Struct with fields
%      - rows: Indices into obj.View of the selected sections.
%      - writableRows: Those of them a write would actually reach.
%      - uids: Tracker identifiers those sections have, each one once.
%      - writable: True when a write could be made right now.
%      - reason: Why not, when writable is false; what will be skipped, when
%        it is true but not every selected section can be written to.
%      - skipped: What to add to a report of the write about the sections it
%        leaves out, "" when there are none.
%      - shared: The same about sections joined to one tracker row, which a
%        write marks together, "" when there are none.
%
% Callers wanting to know the state of what they are about to change should
% read writableRows rather than rows. A section the tracker has no row for
% cannot be marked however often it is selected, so counting it would leave the
% keyboard toggle stuck trying to mark it.
%
% See also HISTOLOGYIMAGEBROWSER/ONSETMEASURED,
% HISTOLOGYIMAGEBROWSER/WRITEREVIEW.

target = struct( ...
    rows = zeros(0, 1), ...
    writableRows = zeros(0, 1), ...
    uids = strings(0, 1), ...
    writable = false, ...
    reason = "", ...
    skipped = "", ...
    shared = "");

if obj.SheetUrl == ""
    target.reason = "Reviewing writes to the tracker's Google Sheet. " + ...
        "Set one under Dataset > Google Sheet Tracker.";
    return
end

if obj.SheetCredentials == ""
    target.reason = "Writing to the sheet needs a service account key file; " + ...
        "name one under Dataset > Google Sheet Tracker > Configure.";
    return
end

target.rows = selected_indices(obj);

if isempty(target.rows)
    target.reason = "Select one or more sections to review.";
    return
end

if ~ismember("TrackerUid", string(obj.View.Properties.VariableNames))
    target.reason = "This dataset was loaded before the tracker was read " + ...
        "from the sheet. Load it again to review it.";
    return
end

uids = strtrim(string(obj.View.TrackerUid(target.rows)));

% A section that several tracker rows match has no one row to write to. The
% catalog shows the first of them, and which is right is for a person to say.
ambiguous = match_kind(obj.View, target.rows) == "ambiguous";
identified = uids ~= "" & ~ambiguous;

% A section with no identifier is one the tracker has no row for, or one whose
% row predates the identifier column. Neither can be written to, and the two
% have different fixes, so the count is reported rather than the write being
% attempted and refused row by row.
if ~any(identified) && any(ambiguous)
    target.reason = sprintf("%d selected section(s) match more than one tracker " + ...
        "row, so there is no telling which to write to: %s. Give each tracker " + ...
        "row its own Image Filename, then load again.", sum(ambiguous), ...
        name_some(obj.View.Stem(target.rows(ambiguous))));
    return
end

if ~any(identified)
    target.reason = describe_unidentified(obj, numel(uids));
    return
end

target.uids = unique(uids(identified), "stable");
target.writableRows = target.rows(identified);
target.writable = true;

target.shared = describe_shared(obj, target.uids);

nAmbiguous = sum(ambiguous);
isUnidentified = in_tracker(obj.View, target.rows) & ~identified & ~ambiguous;
nUnidentified = sum(isUnidentified);
nAbsent = sum(~identified & ~ambiguous & ~isUnidentified);
skipped = strings(1, 0);
reasons = strings(1, 0);

if nAbsent > 0
    skipped(end+1) = nAbsent + " skipped (no tracker row)";
    reasons(end+1) = sprintf("%d of %d selected section(s) have no tracker row " + ...
        "and will be skipped.", nAbsent, numel(identified));
end

if nUnidentified > 0
    skipped(end+1) = nUnidentified + " skipped (tracker row has no identifier; " ...
        + "run Prepare Sheet for Writing, then load again)";
    reasons(end+1) = sprintf("%d of %d selected section(s) have a tracker row with " + ...
        "no identifier and will be skipped. Run Dataset > Google Sheet Tracker > " + ...
        "Prepare Sheet for Writing, then load again.", nUnidentified, numel(identified));
end

if nAmbiguous > 0
    skipped(end+1) = nAmbiguous + " skipped (more than one tracker row matches)";
    reasons(end+1) = sprintf("%d of %d selected section(s) match more than one " + ...
        "tracker row and will be skipped.", nAmbiguous, numel(identified));
end

if ~isempty(skipped)
    target.skipped = strjoin(skipped, "; ");
    target.reason = strjoin(reasons, " ");
end

end

function tf = in_tracker(view, rows)
%IN_TRACKER Whether each section has a tracker row, false when not recorded.

tf = false(numel(rows), 1);

if ismember("InTracker", string(view.Properties.VariableNames))
    tf = reshape(logical(view.InTracker(rows)), [], 1);
end

end

function kind = match_kind(view, rows)
%MATCH_KIND How each section was matched to the tracker, "" when not recorded.

kind = strings(numel(rows), 1);

if ismember("TrackerMatch", string(view.Properties.VariableNames))
    kind = reshape(string(view.TrackerMatch(rows)), [], 1);
end

end

function text = describe_shared(obj, uids)
%DESCRIBE_SHARED Name the sections that share a tracker row being written.
% A tracker entry may be a prefix of several image names. They then have one
% row between them, and marking one of them marks the row for all.

text = "";
owners = strtrim(string(obj.Catalog.TrackerUid));
isShared = false(numel(uids), 1);

for iUid = 1:numel(uids)
    isShared(iUid) = sum(owners == uids(iUid)) > 1;
end

if ismember("TrackerShare", string(obj.Catalog.Properties.VariableNames))
    counted = owners(obj.Catalog.TrackerShare > 1);
    isShared = isShared | ismember(uids, counted);
end

if ~any(isShared)
    return
end

sections = obj.Catalog.Stem(ismember(owners, uids(isShared)));

text = sprintf("%d tracker row(s) are shared by several sections, and what is " + ...
    "written applies to all of them: %s", sum(isShared), name_some(sections));

end

function text = name_some(names)
%NAME_SOME List a few names and count the rest, to fit on the status bar.

names = string(names(:));
nShown = min(3, numel(names));
text = strjoin(names(1:nShown), ", ");

if numel(names) > nShown
    text = text + " and " + (numel(names) - nShown) + " more";
end

end

function rows = selected_indices(obj)
%SELECTED_INDICES Rows of obj.View the table has selected.
% SELECTEDROWS hands back the rows themselves, which is what every other caller
% wants; a write needs the indices, because it also has to put results back
% into the same positions afterwards.

rows = zeros(0, 1);

if height(obj.View) == 0 || isempty(obj.Selection)
    return
end

rows = obj.Selection(obj.Selection >= 1 & obj.Selection <= height(obj.View));
rows = rows(:);

end

function reason = describe_unidentified(obj, nSelected)
%DESCRIBE_UNIDENTIFIED Say why the selection cannot be written to.
% The two causes look identical from the browser but are fixed differently, so
% the tracker's own state is what decides which is named.

nInTracker = sum(in_tracker(obj.View, selected_indices(obj)));

if nInTracker > 0
    reason = sprintf("The tracker rows of %d of the %d selected section(s) have no " + ...
        "identifier yet. Run Dataset > Google Sheet Tracker > Prepare Sheet for " + ...
        "Writing, then load again (Ctrl+L).", nInTracker, nSelected);
    return
end

if nSelected == 1
    reason = "This section has no row in the tracker, so there is nothing to write to.";
    return
end

reason = "None of the selected sections have a row in the tracker.";

end
