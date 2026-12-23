function outcome = recoverCells(obj, written, originals)
%RECOVERCELLS Find where a failed write landed, and put back what it went over.
% Internal. Called when a read after a write shows that some row does not hold
% what was meant for it. The tab as it now stands is in obj.Grid.
%
% Somebody inserting, deleting or sorting between the read and the write shifts
% the cells the ranges name. The values are then at the sheet positions they
% were sent to, under another header or beside another section. Each row of a
% write carries one value nothing else in the tab holds, its time stamp or its
% new identifier. Where that value is still at the position it was sent to,
% nothing has moved since, and the other cells sent with it can be judged too.
%
% A cell is put back only when it still holds exactly what this write put
% there, and only when its row and its column can both be recognized in
% ORIGINALS. Everything else is named, for a person to look at.
%
% Parameters
%   written: Struct array, one element per cell sent, with fields sheetRow,
%     sheetColumn, header, value, uid, key (the row's Image Filename), and
%     anchorColumn, anchorHeader, anchorValue for the value that marks the row.
%   originals: Struct from READORIGINALS, read before the write.
%
% Returns
%   outcome: Struct with fields
%      - nStray: Number of cells found where they were not meant to be.
%      - restored: Description of each cell that was put back.
%      - unrestored: Description of each cell that was not.
%      - text: Both, as sentences for an error message.
%
% See also SECTIONTRACKER/APPLYUPDATES, SECTIONTRACKER/ENSURESCHEMA.

after = obj.Grid.values;
firstRow = obj.Grid.firstRow;
firstColumn = obj.Grid.firstColumn;

tab = struct();
tab.text = after;
tab.headerIndex = obj.HeaderRow - firstRow + 1;
tab.headers = SectionTracker.canonicalHeader(after(tab.headerIndex, :));
tab.uidColumn = find(tab.headers == obj.UidColumn, 1);
tab.keyColumn = find(tab.headers == obj.KeyColumn, 1);

nStray = 0;
restored = strings(0, 1);
unrestored = strings(0, 1);

handled = false(size(after));
labels = strings(0, 1);
rows = [];
columns = [];
values = {};

for iCell = 1:numel(written)
    this = written(iCell);
    row = this.sheetRow - firstRow + 1;
    column = this.sheetColumn - firstColumn + 1;

    if text_at(after, row, this.anchorColumn - firstColumn + 1) ~= this.anchorValue ...
            || text_at(after, row, column) ~= strtrim(this.value)
        continue
    end

    if row <= size(after, 1) && column <= size(after, 2)
        handled(row, column) = true;
    end

    if text_at(tab.headers, 1, column) == this.header && is_meant_row(tab, row, this)
        continue
    end

    nStray = nStray + 1;
    label = describe_cell(tab, row, column, this.sheetRow, this.sheetColumn);
    [found, original] = original_value(tab, originals, row, column);

    if ~found || ~can_put_back(tab, original, column)
        unrestored(end+1, 1) = label; %#ok<AGROW>
        continue
    end

    labels(end+1, 1) = label; %#ok<AGROW>
    rows(end+1) = this.sheetRow; %#ok<AGROW>
    columns(end+1) = this.sheetColumn; %#ok<AGROW>
    values{end+1} = original; %#ok<AGROW>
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
    unrestored(end+1, 1) = describe_cell(tab, row, column, ...
        row + firstRow - 1, column + firstColumn - 1); %#ok<AGROW>
end

if ~isempty(rows)
    putBack = put_back(obj, rows, columns, values);
    restored = labels(putBack);
    unrestored = [unrestored; labels(~putBack)];
end

outcome = struct();
outcome.nStray = nStray;
outcome.restored = restored;
outcome.unrestored = unrestored;
outcome.text = describe(restored, unrestored);

end

function text = text_at(texts, row, column)
%TEXT_AT One cell of the tab. Google leaves trailing blanks out of a read.

text = "";

if row >= 1 && column >= 1 && row <= size(texts, 1) && column <= size(texts, 2)
    text = texts(row, column);
end

end

function text = row_text(tab, row, column)
%ROW_TEXT One named column of a row, blank when the tab has no such column.

text = "";

if ~isempty(column)
    text = text_at(tab.text, row, column);
end

end

function tf = is_meant_row(tab, row, this)
%IS_MEANT_ROW True when a row is the one a value was written for.

tf = row > tab.headerIndex ...
    && row_text(tab, row, tab.uidColumn) == this.uid ...
    && row_text(tab, row, tab.keyColumn) == this.key;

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

function [found, original] = original_value(tab, originals, row, column)
%ORIGINAL_VALUE What a cell held before, looked up by its row and its header.

found = false;
original = '';

header = text_at(tab.headers, 1, column);
originalColumn = find(originals.headers == header);

if header == "" || row <= tab.headerIndex ...
        || numel(originalColumn) ~= 1 || sum(tab.headers == header) ~= 1
    return
end

originalUids = column_text(originals, SectionTracker.UidColumn);
originalKeys = column_text(originals, SectionTracker.KeyColumn);

uid = row_text(tab, row, tab.uidColumn);
key = row_text(tab, row, tab.keyColumn);

originalRow = [];

if uid ~= ""
    originalRow = find(originalUids == uid);
end

% The identifier may be the very thing that was written over. The file name
% then finds the row, as long as only one row has it.
if isempty(originalRow) && key ~= "" && sum(tab.text(:, tab.keyColumn) == key) == 1
    originalRow = find(originalKeys == key);
end

if numel(originalRow) == 1
    original = originals.cells{originalRow, originalColumn};
    found = true;
    return
end

% A row with no file name is a spacer or a new row. When no such row held
% anything in this column, this one did not either.
if isempty(originalRow) && key == ""
    found = all(originals.text(originalKeys == "", originalColumn) == "");
end

end

function text = column_text(originals, header)
%COLUMN_TEXT One column of the originals as text, blank when it is absent.

column = find(originals.headers == header, 1);

if isempty(column)
    text = strings(size(originals.text, 1), 1);
else
    text = originals.text(:, column);
end

end

function tf = can_put_back(tab, original, column)
%CAN_PUT_BACK True when writing a value RAW leaves the cell as it was.
% A formula would come back as text. A number has to survive being written as
% JSON. An identifier that another row now holds must not be given out twice.

if ischar(original) || isstring(original)
    tf = ~startsWith(string(original), "=");

    if tf && ~isempty(tab.uidColumn) && column == tab.uidColumn
        uid = strtrim(string(original));
        tf = uid == "" || ~any(tab.text(:, column) == uid);
    end
elseif islogical(original)
    tf = true;
else
    tf = isequal(jsondecode(jsonencode(original)), original);
end

end

function putBack = put_back(obj, rows, columns, values)
%PUT_BACK Write the original values, then read them to see that they are there.
% Failing here leaves the sheet no worse than it was found, so nothing is
% raised: the cells are reported as not put back.

putBack = false(numel(rows), 1);
updates = struct(range = {}, values = {});

for iCell = 1:numel(rows)
    updates(end+1) = struct( ...
        range = gsheet.a1Range(obj.SheetName, rows(iCell), columns(iCell)), ...
        values = {values(iCell)}); %#ok<AGROW>
end

try
    obj.Transport.updateValues(updates);
    grid = obj.Transport.getCells(gsheet.quoteSheetName(obj.SheetName));
catch
    return
end

for iCell = 1:numel(rows)
    row = rows(iCell) - grid.firstRow + 1;
    column = columns(iCell) - grid.firstColumn + 1;
    now = '';

    if row >= 1 && column >= 1 && row <= size(grid.values, 1) ...
            && column <= size(grid.values, 2)
        now = grid.values{row, column};
    end

    putBack(iCell) = (isempty(now) && isempty(values{iCell})) ...
        || isequal(now, values{iCell});
end

end

function label = describe_cell(tab, row, column, sheetRow, sheetColumn)
%DESCRIBE_CELL Name a cell by section, header, and position.

label = row_text(tab, row, tab.keyColumn);

if label == "" || row <= tab.headerIndex
    label = "a row with no file name";
end

header = text_at(tab.headers, 1, column);

if header == ""
    header = "unnamed column";
end

label = label + " (" + header + ", cell " + gsheet.columnLetter(sheetColumn) ...
    + sheetRow + ")";

end

function text = describe(restored, unrestored)
%DESCRIBE Say what was put back and what still needs looking at.

parts = strings(1, 0);

if ~isempty(restored)
    parts(end+1) = "Written over by mistake and put back: " ...
        + strjoin(restored, "; ") + ".";
end

if ~isempty(unrestored)
    parts(end+1) = "Not put back: " + strjoin(unrestored, "; ") ...
        + ". Check these in the sheet's version history.";
end

text = "";

if ~isempty(parts)
    text = strjoin(parts, " ");
end

end
