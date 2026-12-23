function [img, imageSize, reason] = loadDisplayImage(obj, imagePath, page)
%LOADDISPLAYIMAGE Read one image page, downsampled for display, with caching.
%
% Returns the image as double in [0 1] before contrast stretching, plus the
% size of the full resolution image. Keeping the original size lets callers
% draw ROI coordinates in full resolution units regardless of downsampling.
%
% Returns an empty img when the file cannot be read, and REASON saying why so
% the tile can name the problem instead of only reporting that one exists.

arguments
    obj
    imagePath (1,1) string
    page (1,1) double = 1
end

img = [];
imageSize = [0 0];
reason = "";

key = char(imagePath + "|" + page);

if isKey(obj.ImageCache, key)
    cached = obj.ImageCache(key);
    img = cached.img;
    imageSize = cached.imageSize;
    return
end

try
    [raw, imageSize, pixelSize] = read_image_page(imagePath, page);
catch ME
    reason = string(ME.message);
    return
end

if isempty(raw)
    reason = "the file holds no pixels for this channel";
    return
end

img = downsample_for_display(raw, obj.MaxDisplayEdge);
img = double(img);

% Kept while it is known: opening a .czi again only to ask costs seconds.
if isfinite(pixelSize)
    obj.PixelSizes(char(imagePath)) = pixelSize;
end

obj.ImageCache(key) = struct("img", img, "imageSize", imageSize);
obj.CacheOrder(end + 1) = string(key);

evict_stale_entries(obj);

end

function [raw, imageSize, pixelSize] = read_image_page(imagePath, page)
%READ_IMAGE_PAGE Read one page from a TIFF, PNG, or Bio-Formats file.
% The pixel size is in microns, and only read here for a .czi; TILEPIXELSIZE reads
% it from the header of anything else.

pixelSize = NaN;

[~, ~, ext] = fileparts(imagePath);
ext = lower(string(ext));

if ext == ".czi"
    [raw, pixelSize] = read_with_bioformats(imagePath, page);
    imageSize = [size(raw, 1), size(raw, 2)];
    return
end

if ismember(ext, [".tif", ".tiff"])
    info = imfinfo(imagePath);
    page = min(max(round(page), 1), numel(info));
    raw = imread(imagePath, page);
else
    raw = imread(imagePath);
end

imageSize = [size(raw, 1), size(raw, 2)];

end

function [raw, pixelSize] = read_with_bioformats(imagePath, page)
%READ_WITH_BIOFORMATS Read one channel of a .czi through Bio-Formats.
% Only the requested plane is read. A .czi carries every focal plane, every
% channel, and the slide overview images, so pulling the whole file in to show
% one tile costs seconds and hundreds of megabytes for pixels nothing draws.

ensure_bioformats();

reader = bfGetReader(char(imagePath));
closeReader = onCleanup(@() reader.close());

channel = min(max(round(page), 1), reader.getSizeC());
plane = reader.getIndex(0, channel - 1, 0) + 1;

raw = bfGetPlane(reader, plane);

pixelSize = NaN;

try
    width = reader.getMetadataStore().getPixelsPhysicalSizeX(0);
    pixelSize = double(width.value(ome.units.UNITS.MICROMETER));
catch
    % A file with no calibration still has a picture worth showing.
end

if isempty(pixelSize)
    pixelSize = NaN;
end

end

function img = downsample_for_display(raw, maxEdge)
%DOWNSAMPLE_FOR_DISPLAY Shrink large images so many tiles stay responsive.

scale = maxEdge / max(size(raw, 1), size(raw, 2));

if scale >= 1
    img = raw;
    return
end

if exist("imresize", "file") == 2
    img = imresize(raw, scale);
    return
end

% Without Image Processing Toolbox, fall back to strided subsampling.
step = max(1, floor(1 / scale));
img = raw(1:step:end, 1:step:end, :);

end

function evict_stale_entries(obj)
%EVICT_STALE_ENTRIES Bound the cache by discarding the oldest entries.

while numel(obj.CacheOrder) > obj.MaxCachedImages
    oldest = char(obj.CacheOrder(1));
    obj.CacheOrder(1) = [];

    if isKey(obj.ImageCache, oldest)
        remove(obj.ImageCache, oldest);
    end
end

end
