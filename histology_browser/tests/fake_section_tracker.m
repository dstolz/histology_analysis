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
% JSON, and a body the Sheets API would refuse is refused here.
%
% Somebody else's edits are stood in for by hooks: function handles called with
% STATE, each used once and then cleared. Set one with state("beforeWrite") = f.
%   beforeWrite: Runs after the tracker has read the tab and before its write
%     is applied, which is the race a write can lose.
%   afterWrite: Runs once the write has been applied.
%   beforeRead: Runs before a read. One that raises an error is a failed read.
%   beforeAnswer: Runs after the write and AFTERWRITE. One that raises an error
%     is a write whose answer never came.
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

tracker = SectionTracker("fake-spreadsheet", "fake-key.json", sheetName = "Sections");
tracker.Transport = fake_transport(state);

end

function transport = fake_transport(state)
%FAKE_TRANSPORT Sheets API entry points backed by a string grid in memory.

transport = struct( ...
    getValues = @(~) fake_get(state), ...
    getCells = @(~) fake_get_cells(state), ...
    updateValues = @(updates) fake_update(state, updates), ...
    sheetInfo = @() fake_info(state), ...
    appendColumns = @(~, n) fake_append(state, n));

end

function grid = fake_get(state)
%FAKE_GET Return the whole tab, as the real read does.

run_hook(state, "beforeRead");

grid = struct( ...
    values = state("grid"), ...
    firstRow = 1, ...
    firstColumn = 1, ...
    range = "Sections!A1");

end

function grid = fake_get_cells(state)
%FAKE_GET_CELLS Return the whole tab as entered: text, or numbers where they are.

run_hook(state, "beforeRead");

text = state("grid");
cells = cell(size(text));
isNumber = any(ismember(strtrim(text), state("numberColumns")), 1);

for iCell = 1:numel(text)
    cells{iCell} = char(text(iCell));
    [~, column] = ind2sub(size(text), iCell);

    if isNumber(column) && ~isnan(str2double(text(iCell)))
        cells{iCell} = str2double(text(iCell));
    end
end

grid = struct(values = {cells}, firstRow = 1, firstColumn = 1);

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

run_hook(state, "beforeWrite");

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
