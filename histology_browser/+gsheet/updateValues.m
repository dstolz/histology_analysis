function nUpdated = updateValues(credentialsPath, spreadsheetId, updates)
%UPDATEVALUES Write several disjoint rectangles of cells in one request.
% Batching matters for more than speed. A tracker row gets its data columns and
% its timestamp in the same call, so the sheet never shows a value that has
% been changed without the stamp that says when, and a row cannot be left half
% written by a connection that drops between two requests.
%
% Values are sent RAW: Google stores exactly the text given, without guessing
% at dates or numbers. A row identifier must survive the round trip character
% for character, and a timestamp written as an ISO string should not be
% reinterpreted according to whatever locale the spreadsheet happens to carry.
%
% The request is never repeated when no answer comes back, because it may have
% been carried out. That case raises gsheet:WriteUnconfirmed. Any other error
% means that nothing was written.
%
% Parameters
%   credentialsPath: Path to the service account JSON key file.
%   spreadsheetId: Spreadsheet ID, not a full URL.
%   updates: Struct array of ranges and values, as GSHEET.UPDATEBODY takes it.
%
% Returns
%   nUpdated: Number of cells Google reported as written.
%
% See also GSHEET.GETVALUES, GSHEET.A1RANGE, GSHEET.UPDATEBODY.

arguments
    credentialsPath (1,1) string
    spreadsheetId (1,1) string
    updates struct
end

if isempty(updates)
    nUpdated = 0;
    return
end

body = gsheet.updateBody(updates);

% The token is had before the write is attempted, so that failing to get one is
% never taken for a write that may have gone through.
gsheet.accessToken(credentialsPath);

url = "https://sheets.googleapis.com/v4/spreadsheets/" + spreadsheetId ...
    + "/values:batchUpdate";

refusals = ["gsheet:Unauthorized", "gsheet:Forbidden", "gsheet:NotFound", ...
    "gsheet:RateLimited", "gsheet:HttpError"];

try
    payload = gsheet.authorizedRequest("POST", url, credentialsPath, body = body);
catch ME
    if ismember(string(ME.identifier), refusals)
        rethrow(ME)
    end

    error("gsheet:WriteUnconfirmed", "%s", ME.message)
end

nUpdated = 0;

if isfield(payload, "totalUpdatedCells")
    nUpdated = double(payload.totalUpdatedCells);
end

end
