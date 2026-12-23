function grid = getCells(credentialsPath, spreadsheetId, range, options)
%GETCELLS Read a rectangle of cells as they were entered.
% GETVALUES returns what a cell shows. This returns what it holds: a number at
% full precision, a date as its serial number, a formula as its text. It is
% what a cell has to be put back from when a write has gone over it.
%
% Parameters
%   credentialsPath: Path to the service account JSON key file.
%   spreadsheetId: Spreadsheet ID, not a full URL.
%   range: A1 notation, or a quoted tab name for the whole tab.
%   options.rateWaits, options.notify: As GSHEET.REQUEST takes them.
%
% Returns
%   grid: Struct with fields
%      - values: Cell array of cell contents, rows by columns; blank is ''.
%      - firstRow: Sheet row number of values(1,:).
%      - firstColumn: Sheet column number of values(:,1).
%
% See also GSHEET.GETVALUES, GSHEET.CELLGRID.

arguments
    credentialsPath (1,1) string
    spreadsheetId (1,1) string
    range (1,1) string
    options.rateWaits (1,2) double = [1 2]
    options.notify = []
end

url = "https://sheets.googleapis.com/v4/spreadsheets/" + spreadsheetId ...
    + "/values/" + gsheet.encodeSegment(range) ...
    + "?majorDimension=ROWS&valueRenderOption=FORMULA" ...
    + "&dateTimeRenderOption=SERIAL_NUMBER";

payload = gsheet.authorizedRequest("GET", url, credentialsPath, ...
    rateWaits = options.rateWaits, notify = options.notify);

grid = struct(values = {cell(0, 0)}, firstRow = 1, firstColumn = 1);

if isfield(payload, "range")
    [grid.firstRow, grid.firstColumn] = gsheet.rangeOrigin(string(payload.range));
end

if isfield(payload, "values")
    grid.values = gsheet.cellGrid(payload.values);
end

end
