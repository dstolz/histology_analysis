function payload = request(method, url, options)
%REQUEST Issue one Google API call and decode the JSON reply.
% Every call in this package goes through here so the JSON round trip, retries,
% and Google's error format are handled in exactly one place.
%
% MATLAB.NET.HTTP is used rather than WEBREAD/WEBWRITE because the Sheets API
% reports refusals in the response body, not just the status line: a bad range,
% or a sheet the service account cannot reach, comes back as JSON naming the
% problem. WEBWRITE would raise a bare "400 Bad Request" and discard it.
%
% A GET that Google turns away because it is busy (429, 500, 502, 503, 504) is
% tried up to three times in all, waiting as long as Google asks or 1 and then
% 2 seconds. Google's limit is counted by the minute, so a read that matters
% more than a quick answer can ask for longer waits after a 429. Nothing else is
% tried again: a POST that came back 503 may still have been carried out.
%
% The error identifier says whether the request can have taken effect.
% gsheet:Unauthorized (401), gsheet:Forbidden (403), gsheet:NotFound (404),
% gsheet:RateLimited (429) and gsheet:HttpError (any other refusal) mean Google
% did not act on it. After gsheet:RequestFailed (no answer) and
% gsheet:ServerError it may have.
%
% Parameters
%   method: HTTP verb, e.g. "GET" or "POST".
%   url: Fully qualified request URL, already percent-encoded.
%   options.token: OAuth bearer token. Omitted for the token request itself.
%   options.account: The service account's address, named when access is refused.
%   options.body: Request body text. Empty sends no body.
%   options.contentType: Media type of the body.
%   options.timeout: Connect and response timeout, in seconds.
%   options.send: Function that sends the request, for tests. Called with a
%     struct (method, url, token, body, contentType, timeout); returns a struct
%     (status, data, reason, retryAfter).
%   options.wait: Called with the seconds to wait before another try.
%   options.rateWaits: Seconds to wait after the first and the second 429 that
%     do not say how long to wait.
%   options.notify: Called with the seconds just before each wait, so that a
%     person can be told of it.
%
% Returns
%   payload: Decoded JSON reply, as a struct.

arguments
    method (1,1) string
    url (1,1) string
    options.token (1,1) string = ""
    options.account (1,1) string = ""
    options.body (1,1) string = ""
    options.contentType (1,1) string = "application/json"
    options.timeout (1,1) double = 30
    options.send = []
    options.wait = []
    options.rateWaits (1,2) double = [1 2]
    options.notify = []
end

send = options.send;

if isempty(send)
    send = @send_over_http;
end

wait = options.wait;

if isempty(wait)
    wait = @(seconds) pause(seconds);
end

outgoing = struct( ...
    method = method, ...
    url = url, ...
    token = options.token, ...
    body = options.body, ...
    contentType = options.contentType, ...
    timeout = options.timeout);

maxTries = 1;

if method == "GET"
    maxTries = 3;
end

% A wait longer than this would look like a browser that has stopped working,
% so the refusal is reported instead.
longestWait = 30;

for iTry = 1:maxTries
    try
        reply = send(outgoing);
    catch ME
        error("gsheet:RequestFailed", ...
            "Could not reach Google; check the network connection. (%s)", ...
            withhold(ME.message, outgoing))
    end

    if ~ismember(reply.status, [429 500 502 503 504]) || iTry == maxTries
        break
    end

    delay = 2 ^ (iTry - 1);

    if reply.status == 429
        delay = options.rateWaits(iTry);
    end

    if ~isnan(reply.retryAfter)
        delay = max(0, reply.retryAfter);
    end

    if delay > longestWait
        break
    end

    if ~isempty(options.notify)
        options.notify(delay);
    end

    wait(delay);
end

if reply.status < 200 || reply.status > 299
    raise_refusal(reply, outgoing, options.account);
end

payload = reply.data;

if ischar(payload) || isstring(payload)
    payload = jsondecode(char(payload));
end

if isempty(payload)
    payload = struct();
end

end

function reply = send_over_http(outgoing)
%SEND_OVER_HTTP Send one request and reduce the response to what is used of it.

headers = matlab.net.http.HeaderField.empty;

if outgoing.token ~= ""
    headers(end+1) = matlab.net.http.HeaderField( ...
        "Authorization", "Bearer " + outgoing.token);
end

if outgoing.body == ""
    message = matlab.net.http.RequestMessage(outgoing.method, headers);
else
    headers(end+1) = matlab.net.http.HeaderField("Content-Type", outgoing.contentType);

    % The payload is set as raw bytes rather than as Data, because MATLAB
    % re-encodes Data according to the content type and would wrap already
    % serialized JSON in a second layer of quoting.
    body = matlab.net.http.MessageBody;
    body.Payload = unicode2native(outgoing.body, "UTF-8");

    message = matlab.net.http.RequestMessage(outgoing.method, headers, body);
end

httpOptions = matlab.net.http.HTTPOptions( ...
    ConnectTimeout = outgoing.timeout, ...
    ResponseTimeout = outgoing.timeout);

response = message.send(matlab.net.URI(outgoing.url), httpOptions);

reply = struct();
reply.status = double(response.StatusCode);
reply.data = response.Body.Data;
reply.reason = string(response.StatusLine.ReasonPhrase);
reply.retryAfter = NaN;

% Retry-After may also be a date. That form reads as NaN here, which leaves the
% ordinary wait in place.
field = response.getFields("Retry-After");

if ~isempty(field)
    reply.retryAfter = str2double(string(field(1).Value));
end

end

function raise_refusal(reply, outgoing, account)
%RAISE_REFUSAL Turn a refusal into an error that says what to do about it.
% The URL is left out: it says nothing a person can act on.

detail = withhold(describe_error(reply), outgoing);

switch reply.status
    case 401
        error("gsheet:Unauthorized", ...
            "Google did not accept the service account's credentials (401): %s", detail)

    case 403
        if account == ""
            account = "the service account's client_email";
        end

        error("gsheet:Forbidden", ...
            "Google refused access (403). Share the sheet with %s, as Editor " + ...
            "if the browser is to write to it. Google says: %s", account, detail)

    case 404
        error("gsheet:NotFound", ...
            "Google has no spreadsheet with that ID (404). Check the " + ...
            "spreadsheet URL. Google says: %s", detail)

    case 429
        error("gsheet:RateLimited", ...
            "Google is limiting how often the sheet can be used (429). Wait " + ...
            "a minute and try again. Google says: %s", detail)
end

if reply.status >= 400 && reply.status < 500 && reply.status ~= 408
    error("gsheet:HttpError", "Google refused the request (%d): %s", ...
        reply.status, detail)
end

error("gsheet:ServerError", "Google could not complete the request (%d): %s", ...
    reply.status, detail)

end

function text = withhold(text, outgoing)
%WITHHOLD Take the credentials of a request out of text about to be shown.

text = string(text);
secrets = outgoing.token;

if contains(outgoing.body, "assertion=")
    secrets(end+1) = extractAfter(outgoing.body, "assertion=");
end

for secret = secrets
    if secret ~= ""
        text = replace(text, secret, "<withheld>");
    end
end

end

function text = describe_error(reply)
%DESCRIBE_ERROR Pull the human-readable reason out of an error response.
% The Sheets API nests it under error.message. The token service gives a short
% code in error and the explanation in error_description. Anything else is
% passed through as-is so an unexpected shape still reaches the caller instead
% of being swallowed.

data = reply.data;

if (ischar(data) || isstring(data)) && isscalar(string(data)) && strlength(string(data)) > 0
    try
        data = jsondecode(char(data));
    catch
        text = strtrim(string(data));
        return
    end
end

if isstruct(data) && isfield(data, "error")
    detail = data.error;

    if isstruct(detail) && isfield(detail, "message")
        text = string(detail.message);
        return
    end

    if ischar(detail) || isstring(detail)
        text = string(detail);
        code = text;

        if isfield(data, "error_description") && ~isempty(data.error_description)
            text = text + ": " + string(data.error_description);
        end

        if code == "invalid_grant"
            text = text + " (Check that this computer's clock is right, and " ...
                + "that the key has not been deleted or replaced.)";
        end

        return
    end
end

text = string(reply.reason);

end
