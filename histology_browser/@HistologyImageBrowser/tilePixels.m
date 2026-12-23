function [img, imageSize, reason, centers] = tilePixels(obj, imagePath, channel)
%TILEPIXELS The pixels one tile shows: read, stretched, and ready to draw.
% DRAWIMAGETILE draws a tile from these and REFRESHTILEIMAGES restretches one
% in place from them, so a tile drawn fresh and a tile redrawn after a contrast
% change are the same picture by construction rather than by two copies of the
% arithmetic agreeing.
%
% Every page goes through the same two steps whatever it is: CONTRASTLIMITS
% (by way of PAGECONTRASTLIMITS, which settles the scope) picks its black and
% white points, and APPLYCONTRAST maps it through them and the gamma. That
% includes an RGB composite, which used to be handed straight through on the
% grounds that Fiji had already set its contrast when it wrote it -- and which
% therefore ignored every contrast setting the browser offered.
%
% Parameters
%   channel: Page to read, or "merge". The Channel list's choice by default; a
%       side by side tile passes the page it is fixed to.
%
% Returns
%   img: H-by-W in [0 1] for one channel, which the tile puts through its
%       colormap, or H-by-W-by-3 in [0 1] for the merge and for an RGB file.
%       Empty when nothing could be read.
%   imageSize: Size of the full resolution image, which is what the ROIs are
%       drawn in, whatever the pixels were downsampled to.
%   reason: Why nothing could be read, for the tile to say.
%   centers: Where the first and last pixel of img sit in the full resolution
%       image, [x1 x2; y1 y2], as LOADDISPLAYIMAGE gives them.
%
% See also DRAWIMAGETILE, REFRESHTILEIMAGES, PAGECONTRASTLIMITS, APPLYCONTRAST.

arguments
    obj
    imagePath (1,1) string
    channel = obj.ChannelDropDown.Value
end

settings = obj.contrastSettings();

if isequal(channel, "merge")
    [img, imageSize, reason, centers] = merged_pixels(obj, imagePath, settings);
    return
end

[raw, imageSize, reason, centers] = obj.loadDisplayImage(imagePath, channel);
img = stretch(obj, raw, channel, settings);

end

function [img, imageSize, reason, centers] = merged_pixels(obj, imagePath, settings)
%MERGED_PIXELS Combine the first channels into one RGB composite.
% Each page is stretched on its own before the colors are added, because the
% channels of one section are different stains with unrelated brightness, and
% one pair of points for all of them would leave the dimmer one black.

img = [];
imageSize = [0 0];
reason = "";
centers = [1 1; 1 1];

% Green then magenta matches the usual two-marker fluorescence convention and
% stays readable for the most common forms of color vision deficiency.
channelColors = HistologyImageBrowser.MergeColors;

for page = obj.displayPages(imagePath)
    [raw, thisSize, pageReason, thisCenters] = obj.loadDisplayImage(imagePath, page);

    if isempty(raw)
        if reason == ""
            reason = pageReason;
        end

        continue
    end

    % A file that is already RGB has nothing left to merge.
    if size(raw, 3) == 3
        img = stretch(obj, raw, page, settings);
        imageSize = thisSize;
        centers = thisCenters;
        return
    end

    scaled = stretch(obj, raw, page, settings);

    if isempty(img)
        img = zeros([size(scaled, 1), size(scaled, 2), 3]);
        imageSize = thisSize;
        centers = thisCenters;
    end

    img = img + scaled .* reshape(channelColors(page, :), 1, 1, 3);
end

img = min(max(img, 0), 1);

end

function img = stretch(obj, raw, page, settings)
%STRETCH Map one page through the contrast settings in force.

img = [];

if isempty(raw)
    return
end

limits = obj.pageContrastLimits(page, raw, settings);
keys = HistologyImageBrowser.channelKeys(page, size(raw, 3), settings.Rgb);
own = HistologyImageBrowser.channelSettings(settings, keys(1));
img = HistologyImageBrowser.applyContrast(raw, limits, own.Gamma);

end
