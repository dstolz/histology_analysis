function limits = contrastLimits(raw, settings, page)
%CONTRASTLIMITS Black and white points for one image page, in its own units.
% The one place that decides which intensity a tile shows as black and which as
% white. TILEPIXELS asks it for every page it draws, the Adjust Contrast window
% asks it for the lines it draws over the histogram, and the "All tiles
% together" scope hands it every drawn tile's pixels pooled into one array, so
% all three mean the same thing by the same setting.
%
% A fixed range is kept for each channel (FIXEDLIMITS, CHANNELKEYS) and is
% returned as it was given, the same in every tile, which is what makes two
% sections comparable by eye. A channel with no range of its own falls back to
% its percentiles, rather than to some other channel's range in units that may
% not even be its own, or to a black tile.
%
% An RGB image -- a composite exported from Fiji -- was given its color balance
% when it was written. Kept in balance, its three colors share one pair of
% points, measured on the brightest of the three at each pixel: that is the
% value that saturates first, so the white point lands where the picture
% actually starts to clip, in whichever color that happens to be. Stretched
% separately, each color gets a pair of its own, which brings up a dim stain at
% the cost of the balance the export was written with.
%
% Parameters
%   raw: The page as read: H-by-W for one channel, H-by-W-by-3 for an RGB
%       image. Pooled pixels from several tiles may come as N-by-1 or
%       N-by-1-by-3. Any numeric class; values that are not finite are ignored.
%   settings: CONTRASTSETTINGS's struct. Mode, Percentiles, Ranges and Rgb are
%       read.
%   page: Page of the file RAW is, which names the channel whose fixed range
%       applies. Defaults to 1.
%
% Returns
%   limits: [black white] in the page's own units. An RGB image whose colors
%       are stretched separately gets one row per color, red, green, blue;
%       everything else gets one row.
%
% See also APPLYCONTRAST, CONTRASTSETTINGS, FIXEDLIMITS, PAGECONTRASTLIMITS.

arguments
    raw {mustBeNumeric}
    settings (1,1) struct
    page (1,1) double = 1
end

nPlanes = size(raw, 3);

limits = HistologyImageBrowser.fixedLimits(settings, page, nPlanes);
missing = any(~isfinite(limits), 2);

% Every channel fixed: nothing to measure, which is what keeps a slider drag
% under a fixed range from sorting every tile's pixels on every frame.
if ~any(missing)
    return
end

lowPct = min(settings.Percentiles);
highPct = max(settings.Percentiles);

if nPlanes ~= 3
    limits(1, :) = percentile_limits(raw, lowPct, highPct);
    return
end

if settings.Rgb == "separate"
    for iPlane = find(missing)'
        limits(iPlane, :) = percentile_limits(raw(:, :, iPlane), lowPct, highPct);
    end

    return
end

limits(1, :) = percentile_limits(max(raw, [], 3), lowPct, highPct);

end

function limits = percentile_limits(img, lowPct, highPct)
%PERCENTILE_LIMITS Compute display limits without needing extra toolboxes.

values = double(img(isfinite(img)));

if isempty(values)
    limits = [0 1];
    return
end

% Sorting every pixel of every tile on each redraw is the dominant cost here,
% and a subsample estimates display percentiles closely enough.
maxSamples = 200000;

if numel(values) > maxSamples
    values = values(1:ceil(numel(values) / maxSamples):end);
end

values = sort(values(:));
n = numel(values);

lowIdx = min(max(round(lowPct / 100 * n), 1), n);
highIdx = min(max(round(highPct / 100 * n), 1), n);

limits = [values(lowIdx), values(highIdx)];

end
