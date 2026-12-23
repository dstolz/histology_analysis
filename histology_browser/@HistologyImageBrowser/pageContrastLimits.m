function limits = pageContrastLimits(obj, page, raw, settings)
%PAGECONTRASTLIMITS Black and white points for one page of one tile.
% CONTRASTLIMITS knows how to measure a page; this decides which pixels it is
% shown. Under "Each tile" that is the page itself, so every section fills the
% range on its own and a faint one reads as well as a bright one. Under "All
% tiles together" it is every drawn tile's page of the same number, pooled, so
% the sections share one pair of points and a section that really is dimmer
% than its neighbors looks it -- the same choice the profile plot's "over"
% setting makes between "Each trace" and "All traces". A fixed range is the same
% for every tile whatever the scope says, so it needs no pooling; a channel
% with no fixed range of its own is measured the way the scope says. Each
% channel can have a mode, percentiles and a scope of its own, which
% CHANNELSETTINGS picks out here, so callers pass the settings whole.
%
% The pooled points are worked out once for the tiles on screen and kept until
% something they depend on changes, an image exported again included, so a twelve
% tile view pools twelve images once rather than once per tile. The drawn tiles
% come from DRAWNSTEMS, the same list RENDERSELECTION and ONOPENINFIGURE draw, so
% a figure opened from the view is stretched by the same points as the view.
%
% Parameters
%   page: Page of the file the pixels came from: the channel, or one page of
%       the merge.
%   raw: The page's pixels as LOADDISPLAYIMAGE returned them.
%   settings: CONTRASTSETTINGS's struct, passed in by a caller stretching
%       several pages so it is built once.
%
% See also CONTRASTLIMITS, TILEPIXELS, CONTRASTSETTINGS.

arguments
    obj
    page (1,1) double
    raw {mustBeNumeric}
    settings (1,1) struct = obj.contrastSettings()
end

whole = settings;
settings = page_settings(whole, page, size(raw, 3));
limits = HistologyImageBrowser.fixedLimits(settings, page, size(raw, 3));
missing = any(~isfinite(limits), 2);

if ~any(missing)
    return
end

if settings.Scope == "all"
    shared = shared_limits(obj, whole);
    key = page_key(page, size(raw, 3));

    if isKey(shared, key)
        pooled = shared(key);

        if size(pooled, 1) == size(limits, 1)
            limits(missing, :) = pooled(missing, :);
            return
        end
    end
end

limits = HistologyImageBrowser.contrastLimits(raw, settings, page);

end

function settings = page_settings(settings, page, nPlanes)
%PAGE_SETTINGS The settings as they apply to one page.

keys = HistologyImageBrowser.channelKeys(page, nPlanes, settings.Rgb);
settings = HistologyImageBrowser.channelSettings(settings, keys(1));

end

function shared = shared_limits(obj, settings)
%SHARED_LIMITS Points pooled over every drawn tile, one pair per page.
% Keyed by page and by whether the page is RGB, because a selection can mix a
% composite with a section that has none and fell back to its projection, and
% pooling an RGB page with a gray one would be pooling two different scales.
%
% Always the percentiles, whatever the mode: the fixed ranges are laid over
% them by the caller, channel by channel, so moving one fixed range does not
% throw the pool away.

[imagePaths, imageKeys] = drawn_images(obj);

cacheKey = obj.channelRenderKey() + "|" + sprintf("%.10g,", settings.Percentiles) ...
    + "|" + settings.Rgb + "|" + join([imageKeys, ""], "|");

for name = sort(string(fieldnames(settings.Channels)))'
    if isfield(settings.Channels.(name), "Percentiles")
        cacheKey = cacheKey + "|" + name + "=" ...
            + sprintf("%.10g,", settings.Channels.(name).Percentiles);
    end
end

if ~isempty(obj.SharedContrastLimits) && obj.SharedContrastKey == cacheKey
    shared = obj.SharedContrastLimits;
    return
end

pooled = containers.Map(KeyType = "char", ValueType = "any");

% Each tile contributes the same number of samples, so a large section does not
% outvote a small one, and the pool stays about the size CONTRASTLIMITS would
% subsample a single page to anyway.
budget = ceil(200000 / max(numel(imagePaths), 1));

for iImage = 1:numel(imagePaths)
    imagePath = imagePaths(iImage);

    if imagePath == ""
        continue
    end

    for page = obj.displayPages(imagePath)
        raw = obj.loadDisplayImage(imagePath, page);

        if isempty(raw)
            continue
        end

        key = page_key(page, size(raw, 3));

        if isKey(pooled, key)
            pooled(key) = [pooled(key); {subsample(raw, budget)}];
        else
            pooled(key) = {subsample(raw, budget)};
        end
    end
end

shared = containers.Map(KeyType = "char", ValueType = "any");
keys = pooled.keys();

for iKey = 1:numel(keys)
    samples = pooled(keys{iKey});
    page = sscanf(keys{iKey}, "%d", 1);
    pool = cat(1, samples{:});
    own = page_settings(settings, page, size(pool, 3));
    own.Mode = "percentile";
    shared(keys{iKey}) = HistologyImageBrowser.contrastLimits(pool, own, page);
end

obj.SharedContrastLimits = shared;
obj.SharedContrastKey = cacheKey;

end

function [imagePaths, imageKeys] = drawn_images(obj)
%DRAWN_IMAGES The image in each drawn tile, "" for a tile without, and its MEASUREKEY.

stems = obj.drawnStems();
imagePaths = strings(1, numel(stems));
imageKeys = strings(1, numel(stems));

for iStem = 1:numel(stems)
    row = obj.rowForStem(stems(iStem));

    if height(row) ~= 1
        continue
    end

    imagePaths(iStem) = obj.resolveImagePath(row);

    if imagePaths(iStem) ~= ""
        imageKeys(iStem) = HistologyImageBrowser.measureKey(imagePaths(iStem));
    end
end

end

function sample = subsample(raw, budget)
%SUBSAMPLE Take an even stride through a page, as an N-by-1-by-planes column.
% The planes stay in the third dimension, so CONTRASTLIMITS can still take the
% brightest color of each pixel from a pool of RGB samples.

flat = reshape(raw, [], 1, size(raw, 3));
step = max(1, ceil(size(flat, 1) / budget));
sample = flat(1:step:end, :, :);

end

function key = page_key(page, nPlanes)
%PAGE_KEY Name one pool: a page number, and whether that page is RGB.

key = sprintf("%d|%d", page, nPlanes);
key = char(key);

end
