function cells = cellGrid(raw)
%CELLGRID Pad the ragged array Google returns into a rectangle of cells.
% The counterpart of VALUEGRID for a read whose values have to go back into the
% sheet as they were: a number stays a number and a checkbox stays true or
% false, where VALUEGRID makes both text.
%
% Parameters
%   raw: The decoded "values" field of a Sheets values.get reply.
%
% Returns
%   cells: Cell array of cell contents, rows by columns. A blank cell is ''.
%
% See also GSHEET.GETCELLS, GSHEET.VALUEGRID.

if isempty(raw)
    cells = cell(0, 0);
    return
end

if ~iscell(raw)
    if ischar(raw)
        raw = {raw};
    else
        raw = num2cell(raw);
    end
end

if size(raw, 2) > 1
    cells = raw;
else
    rows = cell(numel(raw), 1);
    nColumns = 0;

    for iRow = 1:numel(raw)
        rows{iRow} = row_cells(raw{iRow});
        nColumns = max(nColumns, numel(rows{iRow}));
    end

    cells = repmat({''}, numel(rows), nColumns);

    for iRow = 1:numel(rows)
        cells(iRow, 1:numel(rows{iRow})) = rows{iRow};
    end
end

for iCell = 1:numel(cells)
    if isempty(cells{iCell})
        cells{iCell} = '';
    end
end

end

function cells = row_cells(row)
%ROW_CELLS Present one decoded row as a 1-by-N cell array.

if isempty(row)
    cells = cell(1, 0);
elseif iscell(row)
    cells = reshape(row, 1, []);
elseif ischar(row)
    cells = {row};
else
    cells = num2cell(reshape(row, 1, []));
end

end
