function text = updateBody(updates)
%UPDATEBODY Write a batch of cell updates as the JSON the Sheets API reads.
% The API takes the values of each rectangle as a list of rows, each row a list
% of cells, even when the rectangle is one cell. Building the text needs no
% network, so it is kept apart from the call that sends it.
%
% A string array is sent as text. A cell array is sent with each cell's own
% type, which is how a number goes out as a number. A bare numeric array is
% refused: turning it into text would round it, and the cell would hold text
% where a number was meant.
%
% Parameters
%   updates: Struct array with fields
%      - range: A1 notation for one rectangle, sheet name included.
%      - values: String array, or cell array of text, finite numbers and
%        logicals, of the rectangle's shape.
%
% Returns
%   text: Request body for values:batchUpdate.
%
% See also GSHEET.UPDATEVALUES.

arguments
    updates struct
end

data = cell(numel(updates), 1);

for iUpdate = 1:numel(updates)
    % STRUCT takes one layer of cell off the value it is given, so the list of
    % rows is wrapped once more to arrive whole.
    data{iUpdate} = struct( ...
        range = string(updates(iUpdate).range), ...
        majorDimension = "ROWS", ...
        values = {to_json_rows(updates(iUpdate).values)});
end

text = string(jsonencode(struct(valueInputOption = "RAW", data = {data})));

end

function rows = to_json_rows(values)
%TO_JSON_ROWS Shape a block so JSONENCODE writes it as an array of rows.
% A cell of cells is used rather than a string matrix because JSONENCODE
% flattens a 1-by-N string array into a bare array of strings, which the API
% does not accept as a list of rows.

if ischar(values)
    values = string(values);
end

if isstring(values)
    values = num2cell(values);
end

if ~iscell(values) || isempty(values)
    error("gsheet:BadCellValue", ...
        "Values to write must be text, or a cell array when a number is meant.")
end

for iCell = 1:numel(values)
    values{iCell} = checked_value(values{iCell});
end

rows = cell(size(values, 1), 1);

for iRow = 1:size(values, 1)
    rows{iRow} = values(iRow, :);
end

end

function value = checked_value(value)
%CHECKED_VALUE One cell's value, or an error when it has no faithful JSON form.

if ischar(value)
    value = string(value);
end

if isstring(value) && isscalar(value) && ~ismissing(value)
    return
end

if islogical(value) && isscalar(value)
    return
end

if isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value)
    return
end

error("gsheet:BadCellValue", ...
    "A cell can hold one piece of text, one finite number, or true or false.")

end
