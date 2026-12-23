function outcome = recoverCells(obj, written, originals)
%RECOVERCELLS Find where a failed write landed, and put back what it went over.
% Internal. Called when a read after a write shows that some row does not hold
% what was meant for it, or that a column is not where its values were sent. The
% tab as it now stands is in obj.Grid.
%
% Somebody inserting, deleting or sorting between the read and the write shifts
% the cells the ranges name. The values are then at the sheet positions they
% were sent to, under another header or beside another section. Each row of a
% write carries a value that marks it, its time stamp or its new identifier.
% Where that value is still at the position it was sent to, nothing has moved
% since, and the other cells sent with it can be judged too.
%
% A cell is put back only when it still holds exactly what this write put
% there, when its row and its column can both be recognized in ORIGINALS, and
% when it was not being edited as ORIGINALS was read. Everything else is named,
% for a person to look at.
%
% A cell can only be written to by its position, and the tab may move once more
% before that write arrives. So the tab is read again afterwards, and what was
% put back is judged by the row's own identifier, file name and header. When it
% did not arrive, nothing more is sent: the message names the cell it was meant
% for and what is now at the position it was sent to.
%
% Parameters
%   written: Struct array, one element per cell sent, with fields sheetRow,
%     sheetColumn, header, value, uid, key (the row's Image Filename), and
%     anchorColumn, anchorHeader, anchorValue for the value that marks the row.
%   originals: Struct from READORIGINALS, read before the write.
%
% Returns
%   outcome: Struct with fields
%      - nStray: Number of cells written over that were not meant to be.
%      - nUnplaced: Number of cells sent whose row has moved since, so that
%        what is at the position they were sent to says nothing about them.
%      - restored: Description of each cell that was put back.
%      - unrestored: Description of each cell that was not.
%      - text: Both, as sentences for an error message.
%
% See also SECTIONTRACKER/APPLYUPDATES, SECTIONTRACKER/ENSURESCHEMA.

tab = SectionTracker.viewOf( ...
    obj.Grid.values, obj.Grid.firstRow, obj.Grid.firstColumn);

after = tab.text;
firstRow = tab.firstRow;
firstColumn = tab.firstColumn;

nStray = 0;
nUnplaced = 0;
restored = strings(0, 1);
unrestored = strings(0, 1);

handled = false(size(after));
labels = strings(0, 1);
rows = [];
columns = [];
entries = {};

for iCell = 1:numel(written)
    this = written(iCell);
    row = this.sheetRow - firstRow + 1;
    column = this.sheetColumn - firstColumn + 1;
    anchorColumn = this.anchorColumn - firstColumn + 1;

    if SectionTracker.textAt(after, row, anchorColumn) ~= this.anchorValue
        nUnplaced = nUnplaced + 1;
        continue
    end

    if SectionTracker.textAt(after, row, column) ~= strtrim(this.value)
        continue
    end

    if row <= size(after, 1) && column <= size(after, 2)
        handled(row, column) = true;
    end

    if SectionTracker.textAt(tab.headers, 1, column) == this.header ...
            && is_meant_row(tab, row, this)
        continue
    end

    entry = original_entry(tab, originals, row, column);

    % A cell that already held the value sent to it has lost nothing.
    if entry.found && entry.settled && ~isnumeric(entry.value) ...
            && ~islogical(entry.value) && string(entry.value) == this.value
        continue
    end

    nStray = nStray + 1;
    label = describe_cell(tab, row, column);
    reason = why_not_put_back(tab, entry, column);

    if reason ~= ""
        unrestored(end+1, 1) = label + ", " + reason; %#ok<AGROW>
        continue
    end

    labels(end+1, 1) = label; %#ok<AGROW>
    rows(end+1) = this.sheetRow; %#ok<AGROW>
    columns(end+1) = this.sheetColumn; %#ok<AGROW>
    entries{end+1} = entry; %#ok<AGROW>
end

% A marking value found anywhere else was moved there after it was written. What
% it went over cannot be told, so it is only named.
[strayRows, strayColumns] = find(ismember(after, [written.anchorValue]));

for iStray = 1:numel(strayRows)
    row = strayRows(iStray);
    column = strayColumns(iStray);

    if handled(row, column) || is_meant_anchor(tab, row, column, written)
        continue
    end

    nStray = nStray + 1;
    unrestored(end+1, 1) = describe_cell(tab, row, column) ...
        + ", moved since it was written"; %#ok<AGROW>
end

if ~isempty(rows)
    problems = put_back(obj, rows, columns, entries);
    isBack = problems == "";
    restored = labels(isBack);
    unrestored = [unrestored; labels(~isBack) + ", " + problems(~isBack)];
end

outcome = struct();
outcome.nStray = nStray;
outcome.nUnplaced = nUnplaced;
outcome.restored = restored;
outcome.unrestored = unrestored;
outcome.text = describe(restored, unrestored, originals.readAt);

end

function text = named_text(view, row, header)
%NAMED_TEXT One named column of a row, blank when the tab has no such column.

text = SectionTracker.textAt(view.text, row, find(view.headers == header, 1));

end

function tf = is_meant_row(tab, row, this)
%IS_MEANT_ROW True when a row is the one a value was written for.

tf = row > tab.headerIndex ...
    && named_text(tab, row, SectionTracker.UidColumn) == this.uid ...
    && named_text(tab, row, SectionTracker.KeyColumn) == this.key;

end

function tf = is_meant_anchor(tab, row, column, written)
%IS_MEANT_ANCHOR True when a marking value sits in the cell it belongs in.

tf = false;
value = tab.text(row, column);

for iCell = 1:numel(written)
    this = written(iCell);

    if this.anchorValue == value && tab.headers(column) == this.anchorHeader ...
            && is_meant_row(tab, row, this)
        tf = true;
        return
    end
end

end

function rows = find_entry(view, uid, key)
%FIND_ENTRY Rows of a read that carry an identifier or, failing that, a file name.

rows = zeros(0, 1);
isEntry = (1:size(view.text, 1))' > view.headerIndex;

if uid ~= ""
    rows = find(isEntry & column_text(view, SectionTracker.UidColumn) == uid);
end

if isempty(rows) && key ~= ""
    rows = find(isEntry & column_text(view, SectionTracker.KeyColumn) == key);
end

end

function text = column_text(view, header)
%COLUMN_TEXT One named column of a read, blank when it is absent.

column = find(view.headers == header, 1);

if isempty(column)
    text = strings(size(view.text, 1), 1);
else
    text = view.text(:, column);
end

end

function tf = is_blank_in_nameless_rows(view, header)
%IS_BLANK_IN_NAMELESS_ROWS True when no row without a file name holds anything here.

isEntry = (1:size(view.text, 1))' > view.headerIndex;
isNameless = isEntry & column_text(view, SectionTracker.KeyColumn) == "";
values = column_text(view, header);
tf = all(values(isNameless) == "");

end

function entry = original_entry(tab, originals, row, column)
%ORIGINAL_ENTRY What a cell held before, looked up by its row and its header.
%
% Returns
%   entry: Struct with fields
%      - found: True when the cell was recognized in the originals.
%      - settled: True when the read just before the originals agrees with them.
%      - value: What the cell held, as it was entered.
%      - header, uid, key: What the cell is recognized by. A row with no file
%        name has no identity: uid and key are then both blank.

header = SectionTracker.textAt(tab.headers, 1, column);
entry = struct(found = false, settled = false, value = '', ...
    header = header, uid = "", key = "");

originalColumn = find(originals.headers == header);

if header == "" || row <= tab.headerIndex ...
        || numel(originalColumn) ~= 1 || sum(tab.headers == header) ~= 1
    return
end

uid = named_text(tab, row, SectionTracker.UidColumn);
key = named_text(tab, row, SectionTracker.KeyColumn);

% The identifier may be the very thing that was written over. The file name
% then finds the row, as long as only one row has it.
originalRow = find_entry(originals, uid, "");

if isempty(originalRow) && key ~= "" && isscalar(find_entry(tab, "", key))
    originalRow = find_entry(originals, "", key);
end

before = originals.before;

if isscalar(originalRow)
    entry.found = true;
    entry.value = originals.cells{originalRow, originalColumn};
    entry.uid = named_text(originals, originalRow, SectionTracker.UidColumn);
    entry.key = named_text(originals, originalRow, SectionTracker.KeyColumn);

    rowBefore = find_entry(before, entry.uid, entry.key);

    if isscalar(rowBefore) && sum(before.headers == header) == 1
        entry.settled = SectionTracker.sameEntry( ...
            named_text(before, rowBefore, header), entry.value);
    end

    return
end

% A row with no file name is a spacer or a new row. When no such row held
% anything in this column, this one did not either.
if isempty(originalRow) && key == ""
    entry.found = is_blank_in_nameless_rows(originals, header);
    entry.settled = is_blank_in_nameless_rows(before, header);
end

end

function reason = why_not_put_back(tab, entry, column)
%WHY_NOT_PUT_BACK Why a cell cannot be written back as it was, "" when it can.
% A formula would come back as text. A number has to survive being written as
% JSON. An identifier that another row now holds must not be given out twice.

reason = "";

if ~entry.found
    reason = "whose earlier content is not known";
    return
end

if ~entry.settled
    reason = "which was being edited at the same time";
    return
end

value = entry.value;

if ischar(value) || isstring(value)
    if startsWith(string(value), "=")
        reason = "which held a formula";
    elseif entry.header == SectionTracker.UidColumn
        uid = strtrim(string(value));

        if uid ~= "" && any(tab.text(:, column) == uid)
            reason = "whose identifier another row now has";
        end
    end
elseif ~islogical(value) && ~isequal(jsondecode(jsonencode(value)), value)
    reason = "whose number could not be sent back exactly";
end

end

function problems = put_back(obj, rows, columns, entries)
%PUT_BACK Write the original values, then read the tab to see where they are.
% Nothing is raised, because the caller has an error of its own to report. This
% is the only attempt: a value that did not arrive is somewhere it was not meant
% to be, and sending more by position could repeat that.
%
% Returns
%   problems: One entry per cell, "" when its row now holds its original.

problems = strings(numel(rows), 1);
updates = struct(range = {}, values = {});

for iCell = 1:numel(rows)
    updates(end+1) = struct( ...
        range = gsheet.a1Range(obj.SheetName, rows(iCell), columns(iCell)), ...
        values = {{entries{iCell}.value}}); %#ok<AGROW>
end

try
    obj.Transport.updateValues(updates);
catch ME
    % An answer that never came does not say that nothing was written, so that
    % case is settled by reading like any other.
    if ~strcmp(ME.identifier, "gsheet:WriteUnconfirmed")
        problems(:) = "because Google did not accept the change";
        return
    end
end

try
    now = obj.readEntered(afterWrite = true);
catch
    problems(:) = "or at least not confirmed: the original was sent, but the " + ...
        "sheet could not be read afterwards";
    return
end

for iCell = 1:numel(rows)
    if ~is_back(now, entries{iCell})
        problems(iCell) = "because the tab moved again; " ...
            + describe_position(now, rows(iCell), columns(iCell));
    end
end

end

function tf = is_back(now, entry)
%IS_BACK Whether the row a value came from holds it again, under its own header.

tf = false;

if sum(now.headers == entry.header) ~= 1
    return
end

if entry.uid == "" && entry.key == ""
    tf = is_blank_in_nameless_rows(now, entry.header);
    return
end

row = find_entry(now, entry.uid, entry.key);

if ~isscalar(row) ...
        || named_text(now, row, SectionTracker.UidColumn) ~= entry.uid ...
        || named_text(now, row, SectionTracker.KeyColumn) ~= entry.key
    return
end

value = SectionTracker.valueAt(now.cells, row, find(now.headers == entry.header, 1));
tf = (isempty(value) && isempty(entry.value)) || isequal(value, entry.value);

end

function text = describe_position(view, sheetRow, sheetColumn)
%DESCRIBE_POSITION Say what is now at a position that was written to.

row = sheetRow - view.firstRow + 1;
column = sheetColumn - view.firstColumn + 1;

text = "the original was sent to a cell that is now " ...
    + describe_cell(view, row, column) + " and holds '" ...
    + SectionTracker.textAt(view.text, row, column) + "'";

end

function label = describe_cell(view, row, column)
%DESCRIBE_CELL Name a cell by section, header, and position.

label = named_text(view, row, SectionTracker.KeyColumn);

if label == "" || row <= view.headerIndex
    label = "a row with no file name";
end

header = SectionTracker.textAt(view.headers, 1, column);

if header == ""
    header = "unnamed column";
end

label = label + " (" + header + ", cell " ...
    + gsheet.columnLetter(column + view.firstColumn - 1) ...
    + (row + view.firstRow - 1) + ")";

end

function text = describe(restored, unrestored, readAt)
%DESCRIBE Say what was put back and what still needs looking at.

parts = strings(1, 0);

if ~isempty(unrestored)
    heading = "Not put back: ";
    parts(end+1) = heading + SectionTracker.listSome(unrestored, "; ", heading) ...
        + ". Check " + numel(unrestored) + " cell(s) in the sheet's version history.";
end

if ~isempty(restored)
    heading = "Written over by mistake and put back to what it held at " ...
        + readAt + ": ";
    parts(end+1) = heading + SectionTracker.listSome(restored, "; ", heading) ...
        + ". Only values are put back, not formatting, links or formulas. " ...
        + "Check these too if somebody was editing them then.";
end

text = strjoin(parts, " ");

end
