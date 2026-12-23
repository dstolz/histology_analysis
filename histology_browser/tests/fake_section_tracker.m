function [tracker, state] = fake_section_tracker(options)
% fake_section_tracker
%   [tracker, state] = fake_section_tracker()
%   [tracker, state] = fake_section_tracker(columnCount = 8)
%
% A SECTIONTRACKER wired to a sheet held in memory, for tests. No credentials,
% no key file, and no network are involved, which is what makes the cases that
% matter testable at all: what a write does when somebody reorders the tab
% underneath it is not something to go and try against the real tracker.
%
% The fixture mirrors the real tab's shape rather than a tidy one: a title row
% and blank rows above the header, columns whose headers are blank but whose
% cells are not, and a blank row among the entries.
%
%   col 1  Subject ID        col 5  Hemisphere
%   col 2  (unnamed)         col 6  Notes
%   col 3  Content           col 7  Atlas Plate #
%   col 4  Image Filename    col 8  (unnamed)
%
% Row 4 is the header; rows 5, 6, 8 and 9 are entries and row 7 is blank.
%
% Parameters
%   options.columnCount: Width of the sheet's grid, as GRIDPROPERTIES reports
%     it. Set it to 8 to make the tab too narrow for the columns ENSURESCHEMA
%     adds, which is what a tab trimmed to the columns it uses looks like.
%
% What is written goes through GSHEET.UPDATEBODY and is read back out of the
% JSON, and a body the Sheets API would refuse is refused here. A read answers
% with the range asked for, and leaves out the blanks at the end of each row and
% the blank rows at the end, as the API does.
%
% Somebody else's edits are stood in for by hooks: function handles called with
% STATE, each used once and then cleared. Set one with state("beforeWrite") = f.
%   beforeOriginals: Runs before a read of the cells as entered, which is the
%     last read before a write.
%   beforeWrite: Runs after the tracker has read the tab and before its write
%     is applied, which is the race a write can lose.
%   afterWrite: Runs once the write has been applied.
%   beforeRestore: Runs before the write that follows the one BEFOREWRITE was
%     used on. That is the one putting cells back, after the tab was read to
%     check the first.
%   beforeRead: Runs before a read. One that raises an error is a failed read.
%   beforeAnswer: Runs after the write and AFTERWRITE. One that raises an error
%     is a write whose answer never came.
%
% Other entries of STATE a test may set:
%   busyReads: Number of times Google answers the reads that follow with 429. A
%     read that has been refused twice fails at the third. No time is spent
%     waiting; the seconds asked for are listed in state("waits").
%   shortfall: Cells to leave out of the count a write reports.
%   numberColumns: Headers of the columns that hold numbers.
%
% Returns
%   tracker: The SectionTracker, with its Transport replaced.
%   state: CONTAINERS.MAP holding the sheet. Keys: grid, writes, appended,
%     columnCount, bodies (JSON text of every write), numberColumns (headers of
%     columns whose cells hold numbers rather than text), shortfall (cells to
%     leave out of the count a write reports), and the hooks. It is a handle,
%     so the transport closures mutate the same sheet a test then inspects.
%
% See also SECTIONTRACKER, TEST_SECTION_TRACKER, TEST_HISTOLOGY_BROWSER.

arguments
    options.columnCount (1,1) double = 26
end

header = ["Subject ID", "", "Content", "Image Filename", "Hemisphere", "Notes", "Atlas Plate #", ""];

grid = [ ...
    "Section tracker", "",        "",            "",                                          "",   "", "",   ""; ...
    "",                "",        "",            "",                                          "",   "", "",   ""; ...
    "",                "",        "",            "",                                          "",   "", "",   ""; ...
    header; ...
    "SUBJ-ID-896",     "scratch", "DAPI",        "SUBJ-ID-896_2A_L_DAPI_Z1_250408_1",         "L",  "", "",   "keep"; ...
    "SUBJ-ID-896",     "scratch", "WFA-PV-DAPI", "SUBJ-ID-896_2A_R_WFA-PV-DAPI_Z3_250408_1",  "R",  "", "20", "keep"; ...
    "",                "",        "",            "",                                          "",   "", "",   ""; ...
    "SUBJ-ID-896",     "scratch", "dapi",        "SUBJ-ID-896_2B_LR_DAPI_Z1_250408_1",        "LR", "", "30", "keep"; ...
    "SUBJ-ID-896",     "scratch", "WFA-PV-DAPI", "SUBJ-ID-896_2C_R_WFA-PV-DAPI_Z3_250408_1",  "L",  "", "30", "keep"];

state = containers.Map("KeyType", "char", "ValueType", "any");
state("grid") = grid;
state("writes") = 0;
state("appended") = 0;
state("columnCount") = options.columnCount;
state("bodies") = strings(0, 1);
state("numberColumns") = strings(0, 1);
state("shortfall") = 0;
state("beforeWrite") = false;
state("afterWrite") = false;
state("beforeRead") = false;
state("beforeAnswer") = false;
state("beforeOriginals") = false;
state("beforeRestore") = false;
state("busyReads") = 0;
state("waits") = zeros(1, 0);

tracker = SectionTracker("fake-spreadsheet", "fake-key.json", sheetName = "Sections");
tracker.Transport = fake_transport(state);

end

function transport = fake_transport(state)
%FAKE_TRANSPORT Sheets API entry points backed by a string grid in memory.

transport = struct( ...
    getValues = @(range, varargin) fake_get(state, range, varargin{:}), ...
    getCells = @(range, varargin) fake_get_cells(state, range, varargin{:}), ...
    updateValues = @(updates) fake_update(state, updates), ...
    sheetInfo = @() fake_info(state), ...
    appendColumns = @(~, n) fake_append(state, n));

end

function grid = fake_get(state, range, varargin)
%FAKE_GET Return what the cells of a range show, as the real read does.

run_hook(state, "beforeRead");
answer_busy(state, varargin{:});

[rows, echoed] = requested_rows(state, range, false);
[firstRow, firstColumn] = gsheet.rangeOrigin(echoed);

grid = struct( ...
    values = gsheet.valueGrid(jsondecode(jsonencode(rows))), ...
    firstRow = firstRow, ...
    firstColumn = firstColumn, ...
    range = echoed);

end

function grid = fake_get_cells(state, range, varargin)
%FAKE_GET_CELLS Return a range as entered: text, or numbers where they are.

run_hook(state, "beforeOriginals");
run_hook(state, "beforeRead");
answer_busy(state, varargin{:});

[rows, echoed] = requested_rows(state, range, true);
[firstRow, firstColumn] = gsheet.rangeOrigin(echoed);

grid = struct( ...
    values = {gsheet.cellGrid(jsondecode(jsonencode(rows)))}, ...
    firstRow = firstRow, ...
    firstColumn = firstColumn);

end

function answer_busy(state, options)
%ANSWER_BUSY Refuse a read as often as Google is set to, as GSHEET.REQUEST would see it.

arguments
    state
    options.rateWaits (1,2) double = [1 2]
    options.notify = []
end

for iTry = 1:3
    if state("busyReads") == 0
        return
    end

    state("busyReads") = state("busyReads") - 1;

    if iTry == 3
        error("gsheet:RateLimited", "Google is limiting how often the sheet can be used.")
    end

    state("waits") = [state("waits"), options.rateWaits(iTry)];

    if ~isempty(options.notify)
        options.notify(options.rateWaits(iTry));
    end
end

end

function [rows, echoed] = requested_rows(state, range, asEntered)
%REQUESTED_ROWS The rows a read answers with, each a cell array ending at its last value.

text = state("grid");
isNumber = false(1, size(text, 2));

if asEntered
    isNumber = any(ismember(strtrim(text), state("numberColumns")), 1);
end

firstRow = 1;
firstColumn = 1;
lastRow = size(text, 1);
lastColumn = size(text, 2);

% A quoted tab name on its own is the whole tab.
if contains(range, "!")
    [firstRow, firstColumn] = parse_range(range);
    [lastRow, lastColumn] = parse_range(extractBefore(range, "!") + "!" ...
        + extractAfter(":" + extractAfter(range, "!"), ...
        max(strfind(":" + extractAfter(range, "!"), ":"))));
    lastRow = min(lastRow, size(text, 1));
    lastColumn = min(lastColumn, size(text, 2));
end

echoed = "Sections!" + gsheet.columnLetter(firstColumn) + firstRow ...
    + ":" + gsheet.columnLetter(max(firstColumn, lastColumn)) + max(firstRow, lastRow);

lastUsed = find(any(text(1:lastRow, firstColumn:lastColumn) ~= "", 2), 1, "last");
rows = cell(max(0, max([lastUsed, 0]) - firstRow + 1), 1);

for iRow = 1:numel(rows)
    sheetRow = firstRow + iRow - 1;
    nCells = find(text(sheetRow, firstColumn:lastColumn) ~= "", 1, "last");
    cells = cell(1, max([nCells, 0]));

    for iColumn = 1:numel(cells)
        column = firstColumn + iColumn - 1;
        cells{iColumn} = char(text(sheetRow, column));

        if isNumber(column) && ~isnan(str2double(text(sheetRow, column)))
            cells{iColumn} = str2double(text(sheetRow, column));
        end
    end

    rows{iRow} = cells;
end

end

function run_hook(state, name)
%RUN_HOOK Run a hook once, if there is one.

hook = state(name);
state(name) = false;

if isa(hook, "function_handle")
    hook(state);
end

end

function info = fake_info(state)
%FAKE_INFO Report the tab's identity and grid size.

info = struct( ...
    sheetId = 1, ...
    title = "Sections", ...
    rowCount = size(state("grid"), 1), ...
    columnCount = state("columnCount"));

end

function nUpdated = fake_update(state, updates)
%FAKE_UPDATE Apply a batch to the grid, refusing to write past its edge.

body = gsheet.updateBody(updates);
state("bodies") = [state("bodies"); body];

% The API takes values as a list of rows. A flat list decodes to much the same
% thing in MATLAB, so the text itself is what has to be looked at.
if count(body, """values"":[") ~= count(body, """values"":[[")
    error("fake:InvalidValues", ...
        "Invalid value at 'data[0].values[0]' (ListValue), which Google refuses.")
end

if isa(state("beforeWrite"), "function_handle")
    run_hook(state, "beforeWrite");
else
    run_hook(state, "beforeRestore");
end

decoded = jsondecode(char(body));
data = decoded.data;
grid = state("grid");
nUpdated = -state("shortfall");

for iUpdate = 1:numel(data)
    if iscell(data)
        block = data{iUpdate};
    else
        block = data(iUpdate);
    end

    [row, column] = parse_range(string(block.range));
    values = decoded_text(block.values);
    lastColumn = column + size(values, 2) - 1;
    lastRow = row + size(values, 1) - 1;

    if lastColumn > state("columnCount")
        error("fake:RangeExceedsGrid", ...
            "Wrote past the right edge of the tab, which Google refuses.")
    end

    if size(grid, 2) < lastColumn
        grid = [grid, strings(size(grid, 1), lastColumn - size(grid, 2))]; %#ok<AGROW>
    end

    if size(grid, 1) < lastRow
        grid = [grid; strings(lastRow - size(grid, 1), size(grid, 2))]; %#ok<AGROW>
    end

    grid(row:lastRow, column:lastColumn) = values;
    nUpdated = nUpdated + numel(values);
end

state("grid") = grid;
state("writes") = state("writes") + 1;

run_hook(state, "afterWrite");
run_hook(state, "beforeAnswer");

end

function values = decoded_text(raw)
%DECODED_TEXT The cells of one decoded block, as the grid holds them.

if isnumeric(raw)
    values = compose("%.15g", raw);
else
    values = gsheet.valueGrid(raw);
end

if isempty(values)
    values = "";
end

end

function fake_append(state, n)
%FAKE_APPEND Widen the grid, as APPENDDIMENSION does.

state("appended") = state("appended") + n;
state("columnCount") = state("columnCount") + n;

end

function [row, column] = parse_range(range)
%PARSE_RANGE Recover the first cell of an A1 range.

cellRef = extractAfter(range, "!");
cellRef = extractBefore(cellRef + ":", ":");

parts = regexp(cellRef, "^(?<column>[A-Za-z]+)(?<row>\d+)$", "names");

row = str2double(parts.row);
column = gsheet.columnNumber(parts.column);

end
