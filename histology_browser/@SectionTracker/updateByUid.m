function report = updateByUid(obj, uids, updates, options)
%UPDATEBYUID Write values into the tracker rows carrying these identifiers.
% Use this when the rows were chosen earlier and the choice has to survive
% whatever happened to the tab since: a UID stays with its row through any sort
% of the whole tab and any edit to its other columns. UPDATEROWS is the better
% entry point when the rows can be described by their contents instead.
%
% A sort or a filter that covers only some of the columns does separate the
% identifiers from the rows they were given to. Pass what the rows held when
% they were chosen as EXPECTED and such a write is refused.
%
% Parameters
%   uids: Row identifiers, from the Row UID column.
%   updates: Cell array of column name and text value pairs to write.
%   options.verify: Read the tab again afterwards and confirm that each row
%     holds the values meant for it.
%   options.expected: Table of what the rows held when they were chosen. Uid is
%     required; the others are compared when present.
%      - Uid: Row identifier.
%      - ImageFilename: A different one now raises
%        SectionTracker:RowIdentityChanged.
%      - Measured: Logical. A different one now raises
%        SectionTracker:ChangedSinceLoad.
%      - LastUpdated: Text. As for Measured.
%
% Returns
%   report: Table of what was written, one row per tracker row touched.
%
% See also SECTIONTRACKER/UPDATEROWS.

arguments
    obj (1,1) SectionTracker
    uids (:,1) string
    updates cell
    options.verify (1,1) logical = true
    options.expected table = table()
end

originals = struct();

if options.verify
    originals = obj.readOriginals();
end

obj.read();

if height(options.expected) > 0
    check_expected(obj, uids, options.expected);
end

report = obj.applyUpdates(uids, updates, ...
    verify = options.verify, originals = originals);

end

function check_expected(obj, uids, expected)
%CHECK_EXPECTED Refuse a write to a row that is not what the caller saw.

rows = obj.rowsForUids(uids);
fields = string(expected.Properties.VariableNames);

names = obj.column(obj.KeyColumn);
measured = obj.column(obj.MeasuredColumn);
stamps = obj.column(obj.UpdatedColumn);

moved = strings(0, 1);
changed = strings(0, 1);

for iUid = 1:numel(uids)
    row = rows(iUid);
    was = find(string(expected.Uid) == uids(iUid), 1);

    if isempty(was)
        continue
    end

    if ismember("ImageFilename", fields)
        loaded = strtrim(string(expected.ImageFilename(was)));

        if ~strcmp(names(row), loaded)
            moved(end+1) = "the row for '" + loaded + "' now belongs to '" ...
                + names(row) + "'"; %#ok<AGROW>
            continue
        end
    end

    isMeasured = SectionTracker.isMeasured(measured(row));
    differs = false;

    if ismember("Measured", fields)
        differs = isMeasured ~= logical(expected.Measured(was));
    end

    if ismember("LastUpdated", fields)
        differs = differs || ~strcmp(stamps(row), ...
            strtrim(string(expected.LastUpdated(was))));
    end

    if differs
        state = "not measured";

        if isMeasured
            state = "measured";
        end

        stamp = stamps(row);

        if stamp == ""
            stamp = "never";
        end

        changed(end+1) = names(row) + ": now " + state ...
            + ", last updated " + stamp; %#ok<AGROW>
    end
end

if ~isempty(moved)
    error("SectionTracker:RowIdentityChanged", ...
        "The identifiers in the '%s' tab are no longer beside the sections " + ...
        "they were loaded with: %s. The tracker columns were sorted " + ...
        "separately, or the file name was edited. Check the sheet, then " + ...
        "load again.", obj.SheetName, strjoin(moved, "; "))
end

if ~isempty(changed)
    error("SectionTracker:ChangedSinceLoad", "%s", strjoin(changed, newline))
end

end
