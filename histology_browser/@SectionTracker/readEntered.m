function view = readEntered(obj, options)
%READENTERED Read the whole tab as its cells were entered.
% Internal. READ takes what the cells show. This takes what they hold, so that a
% number can be put back as a number and compared as one.
%
% Parameters
%   options.afterWrite: As for READ.
%
% Returns
%   view: Struct with fields
%      - cells: Cell array of the cells' contents, rows by columns.
%      - text: The same as trimmed text.
%      - firstRow, firstColumn: Sheet position of the first cell.
%      - headerIndex: Row of TEXT that holds the headers.
%      - headers: Header of each column, in canonical spelling.
%
% See also SECTIONTRACKER/READORIGINALS, GSHEET.GETCELLS.

arguments
    obj (1,1) SectionTracker
    options.afterWrite (1,1) logical = false
end

waiting = {};

if options.afterWrite
    waiting = obj.patience();
end

grid = obj.Transport.getCells(gsheet.quoteSheetName(obj.SheetName), waiting{:});
text = strings(size(grid.values));

for iCell = 1:numel(text)
    text(iCell) = strtrim(cell_text(grid.values{iCell}));
end

view = SectionTracker.viewOf(text, grid.firstRow, grid.firstColumn);
view.cells = grid.values;

if isnan(view.headerIndex)
    error("SectionTracker:NoHeaderRow", ...
        "No row of the '%s' tab contains a '%s' column.", ...
        obj.SheetName, obj.KeyColumn)
end

end

function text = cell_text(value)
%CELL_TEXT Render one cell as text, to compare identifiers and names with.

if isempty(value)
    text = "";
elseif isnumeric(value)
    text = compose("%.15g", double(value(1)));
else
    text = string(value);
end

end
