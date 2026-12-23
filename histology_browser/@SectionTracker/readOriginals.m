function originals = readOriginals(obj)
%READORIGINALS Take a copy of the tab from which cells could be put back.
% Internal. Read before a write, because a cell the write goes over by mistake
% holds nothing of what it held before. The cells are read as entered, so that
% a number is put back as a number, and are looked up later by row identity and
% header rather than by position.
%
% Returns
%   originals: Struct with fields
%      - cells: Cell array of the entries' contents, rows by columns.
%      - text: The same as trimmed text.
%      - headers: Header of each column, in canonical spelling.
%
% See also SECTIONTRACKER/RECOVERCELLS, GSHEET.GETCELLS.

grid = obj.Transport.getCells(gsheet.quoteSheetName(obj.SheetName));
text = strings(size(grid.values));

for iCell = 1:numel(text)
    text(iCell) = strtrim(cell_text(grid.values{iCell}));
end

headerIndex = [];

if ~isempty(text)
    headerIndex = find(any( ...
        SectionTracker.canonicalHeader(text) == obj.KeyColumn, 2), 1, "first");
end

if isempty(headerIndex)
    error("SectionTracker:NoHeaderRow", ...
        "No row of the '%s' tab contains a '%s' column.", ...
        obj.SheetName, obj.KeyColumn)
end

originals = struct();
originals.cells = grid.values(headerIndex + 1:end, :);
originals.text = text(headerIndex + 1:end, :);
originals.headers = SectionTracker.canonicalHeader(text(headerIndex, :));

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
