function [S, ok] = decodeContrast(value, fallback)
%DECODECONTRAST Contrast settings from their saved form, each one checked.
% The one reader of what ENCODECONTRAST writes: the contrast saved for the next
% session, and the contrast remembered for each stain. Both come back from a
% preference file, which can be stale, half-written or edited by hand, so each
% setting is taken on its own merits and one that does not hold up is taken
% from FALLBACK instead -- a code this release no longer offers, percentiles
% outside 0 to 100, a gamma the window does not allow, a range that encloses
% nothing or is kept under a name no channel has. One bad value costs that
% value alone rather than the lot.
%
% Fixed mode is kept only with a range to be fixed to. Without one every
% channel would fall back to its percentiles anyway, and the window would show
% a fixed range that fixes nothing.
%
% Parameters
%   value: ENCODECONTRAST's text, or a struct with the same fields.
%   fallback: CONTRASTSETTINGS's struct, for whatever VALUE does not supply.
%
% Returns
%   S: The settings, in CONTRASTSETTINGS's form.
%   ok: False when VALUE could not be read as settings at all, in which case
%       S is FALLBACK unchanged.
%
% See also ENCODECONTRAST, CONTRASTSETTINGS, USECONTRASTSETTINGS.

arguments
    value
    fallback (1,1) struct
end

S = fallback;
ok = false;

candidate = value;

if isstring(value) || ischar(value)
    if ~isscalar(string(value)) || strlength(string(value)) == 0
        return
    end

    try
        candidate = jsondecode(char(value));
    catch
        return
    end
end

if ~isstruct(candidate) || ~isscalar(candidate)
    return
end

ok = true;

mode = field(candidate, "Mode");

if is_code(mode, HistologyImageBrowser.ContrastModeCodes)
    S.Mode = string(mode);
end

percentiles = field(candidate, "Percentiles");

if isnumeric(percentiles) && numel(percentiles) == 2 && all(isfinite(percentiles)) ...
        && all(percentiles >= 0 & percentiles <= 100)
    S.Percentiles = sort(double(percentiles(:)'));
end

ranges = field(candidate, "Ranges");

if isstruct(ranges) && isscalar(ranges)
    S.Ranges = checked_ranges(ranges);
end

scope = field(candidate, "Scope");

if is_code(scope, HistologyImageBrowser.ContrastScopeCodes)
    S.Scope = string(scope);
end

rgb = field(candidate, "Rgb");

if is_code(rgb, HistologyImageBrowser.ContrastRgbCodes)
    S.Rgb = string(rgb);
end

gamma = field(candidate, "Gamma");
limits = HistologyImageBrowser.GammaLimits;

if isnumeric(gamma) && isscalar(gamma) && isfinite(gamma) ...
        && gamma >= limits(1) && gamma <= limits(2)
    S.Gamma = double(gamma);
end

if isequal(S.Mode, "fixed") && isempty(fieldnames(S.Ranges))
    S.Mode = "percentile";
end

channels = field(candidate, "Channels");

if isstruct(channels) && isscalar(channels)
    S.Channels = checked_channels(channels, S);
end

end

function channels = checked_channels(saved, S)
%CHECKED_CHANNELS What single channels have of their own, each setting checked as
% the ones for all channels are, by the same code. A bad one is dropped, and the
% channel takes that setting from the ones for all channels.

channels = struct();
names = ["Mode", "Percentiles", "Scope", "Gamma"];

for key = string(fieldnames(saved))'
    own = saved.(key);

    if ~HistologyImageBrowser.isChannelKey(key) || HistologyImageBrowser.contrastKey(key) ~= key ...
            || ~isstruct(own) || ~isscalar(own)
        continue
    end

    % The ranges this channel could be fixed to: with none, it is not fixed.
    ranges = string(fieldnames(S.Ranges));
    others = ranges(arrayfun(@(r) HistologyImageBrowser.contrastKey(r) ~= key, ranges));

    blank = S;
    blank.Ranges = rmfield(S.Ranges, others);

    for name = names
        blank.(name) = [];
    end

    checked = HistologyImageBrowser.decodeContrast( ...
        rmfield(own, setdiff(string(fieldnames(own)), names)), blank);

    for name = names
        if ~isempty(checked.(name))
            channels.(key).(name) = checked.(name);
        end
    end
end

end

function ranges = checked_ranges(saved)
%CHECKED_RANGES The ranges worth keeping: under a channel's name, and enclosing
% something. JSONDECODE gives a pair back as a column, so each is laid flat.

ranges = struct();

for name = string(fieldnames(saved))'
    range = saved.(name);

    if HistologyImageBrowser.isChannelKey(name) && HistologyImageBrowser.isContrastRange(range)
        ranges.(name) = double(range(:)');
    end
end

end

function value = field(candidate, name)
%FIELD One field of the candidate, or [] when it has none.

value = [];

if isfield(candidate, name)
    value = candidate.(name);
end

end

function tf = is_code(value, codes)
%IS_CODE True for one piece of text that is one of the codes offered.
% JSONDECODE returns text as char, so char is taken as well as string.

tf = (isstring(value) || ischar(value)) && isscalar(string(value)) ...
    && ismember(string(value), codes);

end
