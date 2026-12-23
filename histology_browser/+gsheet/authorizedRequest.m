function payload = authorizedRequest(method, url, credentialsPath, options)
%AUTHORIZEDREQUEST Issue one Sheets API call as the service account.
% A cached token can stop working before its hour is up, when the key is
% revoked or replaced. Google then answers 401 without acting on the request,
% so it is safe to ask for one new token and send the same request again,
% whether it reads or writes. A second 401 is reported.
%
% Parameters
%   method, url: As GSHEET.REQUEST takes them.
%   credentialsPath: Path to the service account JSON key file.
%   options.body: Request body text. Empty sends no body.
%   options.send, options.wait, options.rateWaits, options.notify: Handed to
%     GSHEET.REQUEST.
%   options.authorize: Called with (credentialsPath, forceRefresh) in place of
%     GSHEET.ACCESSTOKEN, for tests.
%
% Returns
%   payload: Decoded JSON reply, as a struct.
%
% See also GSHEET.REQUEST, GSHEET.ACCESSTOKEN.

arguments
    method (1,1) string
    url (1,1) string
    credentialsPath (1,1) string
    options.body (1,1) string = ""
    options.send = []
    options.wait = []
    options.rateWaits (1,2) double = [1 2]
    options.notify = []
    options.authorize = []
end

authorize = options.authorize;

if isempty(authorize)
    authorize = @(path, force) gsheet.accessToken(path, forceRefresh = force);
end

[token, account] = authorize(credentialsPath, false);

try
    payload = gsheet.request(method, url, token = token, account = account, ...
        body = options.body, send = options.send, wait = options.wait, ...
        rateWaits = options.rateWaits, notify = options.notify);
    return
catch ME
    if ~strcmp(ME.identifier, "gsheet:Unauthorized")
        rethrow(ME)
    end
end

try
    [token, account] = authorize(credentialsPath, true);
catch ME
    error("gsheet:Unauthorized", ...
        "Google no longer accepts the access token, and a new one could " + ...
        "not be obtained: %s", ME.message)
end

payload = gsheet.request(method, url, token = token, account = account, ...
    body = options.body, send = options.send, wait = options.wait, ...
    rateWaits = options.rateWaits, notify = options.notify);

end
