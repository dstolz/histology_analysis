function [token, account] = accessToken(credentialsPath, options)
%ACCESSTOKEN Exchange a service account key for an OAuth bearer token.
% Google grants tokens to a service account by way of a JWT that the account
% signs with its own private key. There is no browser step and no refresh
% token, which is the whole reason this is the auth route that suits a MATLAB
% app: the key file sits on disk, and nothing has to be re-authorized by hand.
%
% Tokens last an hour, so they are cached in memory per key file and reused
% until they are close to expiring. A key file that has been replaced since is a
% different key, so its modification time is part of what the cache goes by. A
% sitting with the browser therefore costs one token request, not one per read.
%
% Parameters
%   credentialsPath: Path to the service account JSON key file.
%   options.scope: OAuth scope to request. The default allows reads and writes.
%   options.forceRefresh: Request a new token even if a cached one is valid.
%   options.send: Handed to GSHEET.REQUEST, for tests.
%
% Returns
%   token: Bearer token string.
%   account: Address of the service account the token is for.
%
% See also GSHEET.JWTASSERTION, GSHEET.SERVICEACCOUNT, GSHEET.REQUEST.

arguments
    credentialsPath (1,1) string
    options.scope (1,1) string = "https://www.googleapis.com/auth/spreadsheets"
    options.forceRefresh (1,1) logical = false
    options.send = []
end

% Keyed by file, its modification time and scope, because a replaced key is a
% different account's or a different key, and a read-only scope and a read-write
% scope are different grants. None of them may be served from another's entry.
persistent cache

if isempty(cache)
    cache = containers.Map("KeyType", "char", "ValueType", "any");
end

credentialsPath = strtrim(credentialsPath);
modified = "";

if isfile(credentialsPath)
    keyFile = dir(credentialsPath);
    modified = compose("%.10f", keyFile(1).datenum);
end

cacheKey = char(credentialsPath + "|" + modified + "|" + options.scope);

if ~options.forceRefresh && isKey(cache, cacheKey)
    entry = cache(cacheKey);

    % A minute of headroom, so a token cannot expire between being handed out
    % and the request that uses it arriving at Google.
    if entry.expiresAt - datetime("now", TimeZone = "UTC") > minutes(1)
        token = entry.token;
        account = entry.account;
        return
    end
end

credentials = gsheet.serviceAccount(credentialsPath);
assertion = gsheet.jwtAssertion(credentials, options.scope);

payload = gsheet.request("POST", credentials.token_uri, ...
    body = "grant_type=" + urlencode("urn:ietf:params:oauth:grant-type:jwt-bearer") ...
        + "&assertion=" + assertion, ...
    contentType = "application/x-www-form-urlencoded", ...
    send = options.send);

if ~isfield(payload, "access_token")
    error("gsheet:NoAccessToken", ...
        "Google accepted the request but returned no access token for %s.", ...
        credentials.client_email)
end

token = string(payload.access_token);
account = credentials.client_email;

lifetime = 3600;

if isfield(payload, "expires_in")
    lifetime = double(payload.expires_in);
end

cache(cacheKey) = struct( ...
    token = token, ...
    account = account, ...
    expiresAt = datetime("now", TimeZone = "UTC") + seconds(lifetime));

end
