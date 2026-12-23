function [img, imageSize, reason, centers] = loadDisplayImage(obj, imagePath, page)
%LOADDISPLAYIMAGE Read one image page, downsampled for display, with caching.
%
% Returns the image as double in [0 1] before contrast stretching, plus the
% size of the full resolution image. Keeping the original size lets callers
% draw ROI coordinates in full resolution units regardless of downsampling.
%
% Returns an empty img when the file cannot be read, and REASON saying why so
% the tile can name the problem instead of only reporting that one exists. A
% page the file does not have is one of those: it is never answered with another
% page, which would be another channel under the wrong name.
%
% The cache knows an image by MEASUREKEY, as the measurements do, so one that was
% exported again is read again and the picture is of the pixels being measured.
%
% CENTERS is where the first and last pixel of img sit in the full resolution
% image, [x1 x2; y1 y2], for drawing it over the pixels it was made from.

arguments
    obj
    imagePath (1,1) string
    page (1,1) double = 1
end

img = [];
imageSize = [0 0];
reason = "";
centers = [1 1; 1 1];

key = char(HistologyImageBrowser.measureKey(imagePath) + "|" + page);

if isKey(obj.ImageCache, key)
    cached = obj.ImageCache(key);
    img = cached.img;
    imageSize = cached.imageSize;
    centers = cached.centers;
    return
end

try
    [raw, imageSize] = read_image_page(imagePath, page);
catch ME
    reason = string(ME.message);
    return
end

if isempty(raw)
    reason = "the file holds no pixels for this channel";
    return
end

[img, centers] = downsample_for_display(raw, obj.MaxDisplayEdge);
img = double(img);

obj.ImageCache(key) = struct("img", img, "imageSize", imageSize, "centers", centers);
obj.CacheOrder(end + 1) = string(key);

evict_stale_entries(obj);

end

function [raw, imageSize] = read_image_page(imagePath, page)
%READ_IMAGE_PAGE Read one page from a TIFF, PNG, or Bio-Formats file.

[~, ~, ext] = fileparts(imagePath);
ext = lower(string(ext));
page = max(round(page), 1);

if ext == ".czi"
    raw = read_with_bioformats(imagePath, page);
    imageSize = [size(raw, 1), size(raw, 2)];
    return
end

if ismember(ext, [".tif", ".tiff"])
    info = imfinfo(imagePath);
    require_page(page, numel(info));
    raw = imread(imagePath, page);
else
    raw = imread(imagePath);

    % A picture already in color holds its channels in one page, so it answers
    % whichever is asked for. A gray one is channel 1 and nothing else.
    if size(raw, 3) == 1
        require_page(page, 1);
    end
end

imageSize = [size(raw, 1), size(raw, 2)];

end

function require_page(page, nPages)
%REQUIRE_PAGE Raise an error, in the words a tile shows, for a page past the end.

if page <= nPages
    return
end

if nPages == 1
    held = "1 channel";
else
    held = nPages + " channels";
end

error("HistologyImageBrowser:NoSuchChannel", ...
    "this file has %s; channel %d was asked for", held, page);

end

function raw = read_with_bioformats(imagePath, page)
%READ_WITH_BIOFORMATS Read one channel of a .czi through Bio-Formats.
% Only the requested plane is read. A .czi carries every focal plane, every
% channel, and the slide overview images, so pulling the whole file in to show
% one tile costs seconds and hundreds of megabytes for pixels nothing draws.

ensure_bioformats();

reader = bfGetReader(char(imagePath));
closeReader = onCleanup(@() reader.close());

require_page(page, double(reader.getSizeC()));
plane = reader.getIndex(0, page - 1, 0) + 1;

raw = bfGetPlane(reader, plane);

end

function ensure_bioformats()
%ENSURE_BIOFORMATS Put Bio-Formats on the path, looking in the usual places.
% The MATLAB path is easily lost — a startup.m calling RESTOREDEFAULTPATH is
% enough — and losing it turns every .czi that read yesterday into an
% unreadable file. So look beside this toolbox before giving up.
%
% The toolbox is a folder inside the histology_analysis checkout, so a bfmatlab
% checked out next to that repository sits two levels up rather than one.

if exist("bfGetReader", "file") == 2
    return
end

toolboxRoot = fileparts(fileparts(mfilename("fullpath")));
repositoryRoot = fileparts(toolboxRoot);

candidates = [ ...
    string(getenv("BFMATLAB_PATH")), ...
    string(fullfile(toolboxRoot, "bfmatlab")), ...
    string(fullfile(repositoryRoot, "bfmatlab")), ...
    string(fullfile(fileparts(repositoryRoot), "bfmatlab")), ...
    string(fullfile(userpath, "bfmatlab"))];

for iCandidate = 1:numel(candidates)
    candidate = candidates(iCandidate);

    if candidate ~= "" && isfile(fullfile(candidate, "bfGetReader.m"))
        addpath(char(candidate));
        return
    end
end

error("HistologyImageBrowser:BioFormatsMissing", ...
    "reading .czi needs the Bio-Formats bfmatlab folder on the MATLAB path. " + ...
    "Add it with addpath, put it beside this toolbox or the " + ...
    "histology_analysis checkout, or point the " + ...
    "BFMATLAB_PATH environment variable at it.")

end

function [img, centers] = downsample_for_display(raw, maxEdge)
%DOWNSAMPLE_FOR_DISPLAY Shrink large images so many tiles stay responsive.
% A shrunken pixel covers several of the original ones and sits at the middle of
% them, so the first is not centered on 1 nor the last on the image's width.

fullSize = [size(raw, 1), size(raw, 2)];
centers = [1 fullSize(2); 1 fullSize(1)];
scale = maxEdge / max(size(raw, 1), size(raw, 2));

if scale >= 1
    img = raw;
    return
end

if exist("imresize", "file") == 2
    % Given the size rather than the scale, so each side is shrunk by exactly
    % the ratio of the two sizes, which is what the centers are worked out from.
    img = imresize(raw, max(1, ceil(scale * fullSize - 1e-6)));

    step = [fullSize(2) / size(img, 2); fullSize(1) / size(img, 1)];
    centers = [(step + 1) / 2, [fullSize(2); fullSize(1)] - (step - 1) / 2];
    return
end

% Without Image Processing Toolbox, fall back to strided subsampling.
step = max(1, floor(1 / scale));
img = raw(1:step:end, 1:step:end, :);
centers = [1, 1 + (size(img, 2) - 1) * step; 1, 1 + (size(img, 1) - 1) * step];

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
