function setContrast(obj, options)
%SETCONTRAST Change how the tiles are stretched, and redraw them to match.
% The one writer of the contrast settings. The Adjust Contrast window and the
% Display panel's percentile fields call nothing else, and neither should
% anything that comes after them: each setting is checked here, the two
% percentiles are put in order, the result is remembered for the stain on
% screen, and the redraw goes through ONDISPLAYOPTIONCHANGED, which saves the
% settings, syncs the panel and the menu, and finds that only the contrast
% moved -- so the tiles are restretched in place rather than rebuilt.
%
% Name-value arguments, any of them, applied together as one change:
%   Channel: Which channel the change is for: a key from CHANNELKEYS, such as
%       "ch2", which leaves every other channel as it is drawn, or "all" (the
%       default). The colors of a composite share everything but RANGE, so
%       "green" changes the MODE of all three. "all" also drops what single
%       channels had of their own for each setting given.
%   Mode: "percentile" -- black and white come from the percentiles of each
%       page -- or "fixed", one range in image units per channel, the same in
%       every tile. Switching to "fixed" gives the channel, or every channel
%       of the marked tile, the points it is drawn with now when it has no
%       range yet, so the picture does not jump.
%   Range: [black white] in image units, or [NaN NaN] to clear it. For "all",
%       every channel of the marked tile is given it; clearing "all" clears
%       every range there is, and clearing "rgb" its colors' ranges too.
%   Percentiles: [low high], in percent.
%   Scope: "each" tile measured on its own, or "all" tiles pooled.
%   Rgb: "linked", one pair of points for the three colors of an RGB image, or
%       "separate", a pair for each. For composites, whatever CHANNEL says.
%   Gamma: Between GAMMALIMITS; 1 is a straight stretch.
%   Live: True while a slider is still being dragged. The tiles and the
%       window follow, but nothing is saved, remembered, synced or announced
%       until the drag ends and the same change arrives without it.
%
% See also CONTRASTSETTINGS, CHANNELSETTINGS, ONADJUSTCONTRAST,
% REFRESHTILEIMAGES, TILECHANNELS.

arguments
    obj
    options.Mode (1,1) string {mustBeMember(options.Mode, ["percentile", "fixed"])}
    options.Range (1,2) double
    options.Channel (1,1) string {mustBeChannel} = "all"
    options.Percentiles (1,2) double
    options.Scope (1,1) string {mustBeMember(options.Scope, ["each", "all"])}
    options.Rgb (1,1) string {mustBeMember(options.Rgb, ["linked", "separate"])}
    options.Gamma (1,1) double
    options.Live (1,1) logical = false
end

% The RGB handling first, because it decides which channels a composite has,
% and so which ones a range given in the same call is for.
if isfield(options, "Rgb")
    obj.ContrastRgb = options.Rgb;
end

if isfield(options, "Scope")
    put(obj, "Scope", options.Scope, options.Channel);
end

if isfield(options, "Percentiles")
    percentiles = sort(min(max(options.Percentiles, 0), 100));

    if all(isfinite(percentiles))
        put(obj, "Percentiles", percentiles, options.Channel);
    end
end

if isfield(options, "Gamma") && isfinite(options.Gamma) && options.Gamma > 0
    limits = HistologyImageBrowser.GammaLimits;
    put(obj, "Gamma", min(max(options.Gamma, limits(1)), limits(2)), options.Channel);
end

if isfield(options, "Range")
    set_range(obj, options.Range, options.Channel);
end

% Last, so a range given in the same call is kept rather than replaced by the
% points the channel is drawn with now. A composite switched between one range
% and one per color under a fixed range is seeded too, or its new channels
% would have no range and fall back to the percentiles.
if isfield(options, "Mode")
    if options.Mode == "fixed"
        seed_ranges(obj, options.Channel);
    end

    put(obj, "Mode", options.Mode, options.Channel);
elseif isfield(options, "Rgb") ...
        && HistologyImageBrowser.channelSettings(obj.contrastSettings(), "rgb").Mode == "fixed"
    seed_ranges(obj, "rgb");
end

if options.Live
    obj.refreshTileImages();
    obj.syncContrastDialog(Live = true);
    drawnow limitrate
    return
end

obj.rememberStainContrast();
obj.onDisplayOptionChanged();
obj.setStatus("Contrast: %s.", obj.describeContrast());

end

function put(obj, name, value, channel)
%PUT Store one setting for one channel, or for all of them.
% For all, what single channels had of their own goes, or the change would not
% reach them.

if channel ~= "all"
    obj.ContrastChannels.(HistologyImageBrowser.contrastKey(channel)).(name) = value;
    return
end

switch name
    case "Mode"
        obj.ContrastMode = value;
    case "Percentiles"
        obj.ContrastPercentiles = value;
    case "Scope"
        obj.ContrastScope = value;
    case "Gamma"
        obj.DisplayGamma = value;
end

obj.ContrastChannels = without(obj.ContrastChannels, name);

end

function channels = without(channels, name)
%WITHOUT Drop one setting from every channel's own, and a channel left with none.

for key = string(fieldnames(channels))'
    if isfield(channels.(key), name)
        channels.(key) = rmfield(channels.(key), name);
    end

    if isempty(fieldnames(channels.(key)))
        channels = rmfield(channels, key);
    end
end

end

function set_range(obj, range, channel)
%SET_RANGE Take a black and white point, in either order, or clear them.

if all(isnan(range))
    if channel == "all"
        obj.ContrastRanges = struct();
        return
    end

    if channel == "rgb"
        channel = ["rgb", "red", "green", "blue"];
    end

    obj.ContrastRanges = rmfield(obj.ContrastRanges, ...
        channel(isfield(obj.ContrastRanges, channel)));

    return
end

range = sort(range);

if ~HistologyImageBrowser.isContrastRange(range)
    obj.setWarning("Black and white must be two different numbers; the range was not changed.");
    return
end

if channel ~= "all"
    obj.ContrastRanges.(channel) = range;
    return
end

channels = obj.markedChannels();

if isempty(channels)
    obj.setWarning("No section is on screen to set a range for; the range was not changed.");
    return
end

for iChannel = 1:numel(channels)
    obj.ContrastRanges.(channels(iChannel).Key) = range;
end

end

function seed_ranges(obj, target)
%SEED_RANGES Fix channels of the marked tile at the points they are drawn with:
% the one TARGET names, with a composite's other colors, or "all" of them.
% Taken from the percentiles, the way each channel is stretched before the
% switch, so moving to a fixed range starts from the picture already on screen.
% A channel that already has a range keeps it. With nothing on screen to measure,
% nothing is seeded and CONTRASTLIMITS goes on using the percentiles until a
% range is given.

settings = obj.contrastSettings();
auto = settings;
auto.Mode = "percentile";
auto.Channels = without(auto.Channels, "Mode");

row = obj.rowForStem(obj.activeRoiStem());

if height(row) ~= 1
    return
end

imagePath = obj.resolveImagePath(row);

for channel = obj.tileChannels(imagePath, settings)
    if target ~= "all" && HistologyImageBrowser.contrastKey(channel.Key) ...
            ~= HistologyImageBrowser.contrastKey(target)
        continue
    end

    if isfield(obj.ContrastRanges, channel.Key) ...
            && HistologyImageBrowser.isContrastRange(obj.ContrastRanges.(channel.Key))
        continue
    end

    % The same file's colors, held the other way: in the same units, and
    % drawing the same picture.
    range = rgb_counterpart(obj.ContrastRanges, channel.Key);

    if HistologyImageBrowser.isContrastRange(range)
        obj.ContrastRanges.(channel.Key) = range;
        continue
    end

    raw = obj.loadDisplayImage(imagePath, channel.Page);

    if isempty(raw)
        continue
    end

    limits = obj.pageContrastLimits(channel.Page, raw, auto);
    candidate = limits(min(max(channel.Plane, 1), size(limits, 1)), :);

    if HistologyImageBrowser.isContrastRange(candidate)
        obj.ContrastRanges.(channel.Key) = candidate;
    end
end

end

function range = rgb_counterpart(ranges, key)
%RGB_COUNTERPART An RGB channel's range, from the colors held the other way.
% One range for the three colors is the same picture as that range given to
% each, so a color takes it over as it stands. The other way, the three are
% spanned by one range from the lowest black to the highest white, which keeps
% every color's range inside it.

range = [NaN NaN];

if ismember(key, ["red", "green", "blue"]) && isfield(ranges, "rgb")
    range = ranges.rgb;
    return
end

if key ~= "rgb"
    return
end

colors = ["red", "green", "blue"];
colors = colors(isfield(ranges, colors));

if isempty(colors)
    return
end

blacks = arrayfun(@(c) ranges.(c)(1), colors);
whites = arrayfun(@(c) ranges.(c)(2), colors);

range = [min(blacks), max(whites)];

end

function mustBeChannel(channel)
%MUSTBECHANNEL Accept "all" or a name CHANNELKEYS gives.

if channel ~= "all" && ~HistologyImageBrowser.isChannelKey(channel)
    error("HistologyImageBrowser:BadChannel", ...
        "Channel must be ""all"" or a channel key such as ""ch1"", ""rgb"" or ""red""; got ""%s"".", ...
        channel);
end

end
