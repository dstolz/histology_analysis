function setContrast(obj, options)
%SETCONTRAST Change how the tiles are stretched, and redraw them to match.
% The one writer of the contrast settings. The Adjust Contrast window and the
% Display panel's percentile fields call nothing else, and neither should
% anything that comes after them: each setting is checked here, the two
% percentiles are written into the Display panel's own fields (which stay where
% they are kept), the result is remembered for the stain on screen, and the
% redraw goes through ONDISPLAYOPTIONCHANGED, which saves the settings, syncs
% the menu, and finds that only the contrast moved -- so the tiles are
% restretched in place rather than rebuilt.
%
% Name-value arguments, any of them, applied together as one change:
%   Mode: "percentile" -- black and white come from the percentiles of each
%       page -- or "fixed", one range in image units per channel, the same in
%       every tile. Switching to "fixed" gives every channel of the marked
%       tile that has no range yet the points it is drawn with now, so the
%       picture does not jump.
%   Range: [black white] in image units, or [NaN NaN] to clear it.
%   Channel: Which channel RANGE is for: a key from CHANNELKEYS, such as
%       "ch2", or "all" (the default) for every channel of the marked tile.
%       Clearing "all" clears every range there is.
%   Percentiles: [low high], in percent.
%   Scope: "each" tile measured on its own, or "all" tiles pooled.
%   Rgb: "linked", one pair of points for the three colors of an RGB image, or
%       "separate", a pair for each.
%   Gamma: Between GAMMALIMITS; 1 is a straight stretch.
%   Live: True while a slider is still being dragged. The tiles and the
%       window follow, but nothing is saved, remembered, synced or announced
%       until the drag ends and the same change arrives without it.
%
% See also CONTRASTSETTINGS, ONADJUSTCONTRAST, REFRESHTILEIMAGES, TILECHANNELS.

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
    obj.ContrastScope = options.Scope;
end

if isfield(options, "Percentiles")
    set_percentiles(obj, options.Percentiles);
end

if isfield(options, "Gamma") && isfinite(options.Gamma) && options.Gamma > 0
    limits = HistologyImageBrowser.GammaLimits;
    obj.DisplayGamma = min(max(options.Gamma, limits(1)), limits(2));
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
        seed_ranges(obj);
    end

    obj.ContrastMode = options.Mode;
elseif isfield(options, "Rgb") && obj.ContrastMode == "fixed"
    seed_ranges(obj);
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

function set_range(obj, range, channel)
%SET_RANGE Take a black and white point, in either order, or clear them.

if all(isnan(range))
    if channel == "all"
        obj.ContrastRanges = struct();
    elseif isfield(obj.ContrastRanges, channel)
        obj.ContrastRanges = rmfield(obj.ContrastRanges, channel);
    end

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

function seed_ranges(obj)
%SEED_RANGES Fix every channel of the marked tile at the points it is drawn with.
% Taken from the percentiles, the way each channel is stretched before the
% switch, so moving to a fixed range starts from the picture already on screen,
% and moving one channel's range leaves the others looking as they did. A
% channel that already has a range keeps it. With nothing on screen to measure,
% nothing is seeded and CONTRASTLIMITS goes on using the percentiles until a
% range is given.

settings = obj.contrastSettings();
auto = settings;
auto.Mode = "percentile";

row = obj.rowForStem(obj.activeRoiStem());

if height(row) ~= 1
    return
end

imagePath = obj.resolveImagePath(row);

for channel = obj.tileChannels(imagePath, settings)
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

function set_percentiles(obj, percentiles)
%SET_PERCENTILES Write the percentiles into the Display panel's fields.

percentiles = sort(min(max(percentiles, 0), 100));

if any(~isfinite(percentiles))
    return
end

obj.LowPercentileField.Value = percentiles(1);
obj.HighPercentileField.Value = percentiles(2);

end

function mustBeChannel(channel)
%MUSTBECHANNEL Accept "all" or a name CHANNELKEYS gives.

if channel ~= "all" && ~HistologyImageBrowser.isChannelKey(channel)
    error("HistologyImageBrowser:BadChannel", ...
        "Channel must be ""all"" or a channel key such as ""ch1"", ""rgb"" or ""red""; got ""%s"".", ...
        channel);
end

end
