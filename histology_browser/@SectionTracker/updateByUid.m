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
%      - MeasuredText: Text of the Measured cell. A different one now raises
%        SectionTracker:ChangedSinceLoad.
%      - LastUpdated: Text. As for MeasuredText.
%      - AgreedText: Text in the Measured cell that a person has agreed to
%        replace, missing where nobody was asked.
%     When Measured is being written and its cell holds text that is neither
%     blank nor a way of saying yes, that text is somebody's note. It raises
%     SectionTracker:MeasuredHoldsText unless it is the AgreedText. The message
%     of this error and of ChangedSinceLoad quotes what the cells hold.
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

writing = obj.beginWrite(); %#ok<NASGU>

obj.read();

if height(options.expected) > 0
    check_expected(obj, uids, updates, options.expected);
end

report = obj.applyUpdates(uids, updates, verify = options.verify);

end

function check_expected(obj, uids, updates, expected)
%CHECK_EXPECTED Refuse a write to a row that is not what the caller saw.
% The cells are compared as text. Whether Measured reads as a yes would not tell
% a blank cell from one that somebody has written a note in.

rows = obj.rowsForUids(uids);
fields = string(expected.Properties.VariableNames);

names = obj.column(obj.KeyColumn);
measured = obj.column(obj.MeasuredColumn);
stamps = obj.column(obj.UpdatedColumn);

moved = strings(0, 1);
notes = strings(0, 1);
changed = strings(0, 1);
nChanged = 0;

writesMeasured = any(cellfun(@(name) isscalar(string(name)) ...
    && SectionTracker.canonicalHeader(name) == obj.MeasuredColumn, updates(1:2:end)));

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

    text = measured(row);
    differs = false;

    if ismember("MeasuredText", fields)
        differs = ~strcmp(text, strtrim(string(expected.MeasuredText(was))));
    end

    if ismember("LastUpdated", fields)
        differs = differs || ~strcmp(stamps(row), ...
            strtrim(string(expected.LastUpdated(was))));
    end

    isNote = writesMeasured && text ~= "" && ~SectionTracker.isMeasured(text);

    if isNote && ismember("AgreedText", fields)
        isNote = ~strcmp(text, string(expected.AgreedText(was)));
    end

    nChanged = nChanged + differs;

    if isNote
        notes(end+1) = describe_state(names(row), text, stamps(row)); %#ok<AGROW>
    elseif differs
        changed(end+1) = describe_state(names(row), text, stamps(row)); %#ok<AGROW>
    end
end

if ~isempty(moved)
    error("SectionTracker:RowIdentityChanged", ...
        "%d identifier(s) in the '%s' tab are no longer beside the sections " + ...
        "they were loaded with: %s. The tracker columns were sorted " + ...
        "separately, or the file name was edited. Check the sheet, then " + ...
        "load again.", numel(moved), obj.SheetName, ...
        SectionTracker.listSome(moved, "; "))
end

% A note is what would be lost, so the notes are listed first.
parts = strings(1, 0);

if ~isempty(notes)
    heading = numel(notes) + " row(s) hold a note in Measured, which would be lost:";
    parts(end+1) = heading + newline ...
        + SectionTracker.listSome(notes, newline, heading);
end

if ~isempty(changed)
    heading = numel(changed) + " row(s) changed since they were loaded:";
    parts(end+1) = heading + newline ...
        + SectionTracker.listSome(changed, newline, heading);
end

if isempty(parts)
    return
end

identifier = "SectionTracker:MeasuredHoldsText";

if nChanged > 0
    identifier = "SectionTracker:ChangedSinceLoad";
end

% NEWLINE is a character, and adding two of those gives a number.
blankLine = string(newline) + newline;
error(identifier, "%s", strjoin(parts, blankLine))

end

function text = describe_state(name, measured, stamp)
%DESCRIBE_STATE What a row holds now, with the Measured cell quoted.

longest = 300;
measured = regexprep(measured, "\s+", " ");

if measured == ""
    state = "Measured is blank";
elseif strlength(measured) > longest
    state = "Measured holds '" + extractBefore(measured, longest + 1) ...
        + "...' (" + strlength(measured) + " characters)";
else
    state = "Measured holds '" + measured + "'";
end

if stamp == ""
    stamp = "never";
end

text = name + ": " + state + ", last updated " + stamp;

end
