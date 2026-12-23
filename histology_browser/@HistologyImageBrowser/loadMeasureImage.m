function M = loadMeasureImage(obj, row)
%LOADMEASUREIMAGE Load the full resolution page a profile is measured from.
% Measurements come from the first channel of the image the edited ROI's files
% are named for (EDITED_ROI_IMAGE), the same pixels MACRO_Batch_LineMeasure
% profiled. The page is kept in memory because remeasuring on every drag would
% otherwise reread tens of megabytes. It is kept for the file as it was read: a
% projection exported again under the same name is read again (MEASUREKEY).
%
% Returns
%   M: Struct with fields hasImage, img, imagePath, fingerprint, pixelSize,
%      pixelSizeSource, and message. The fingerprint is the file as it was when
%      this page was read (HISTDB.FINGERPRINT).

M = struct( ...
    "hasImage", false, ...
    "img", [], ...
    "imagePath", "", ...
    "fingerprint", [], ...
    "pixelSize", NaN, ...
    "pixelSizeSource", "", ...
    "message", "");

imagePath = edited_roi_image(obj, row);

if imagePath == ""
    M.message = "no image file to measure from";
    return
end

M.imagePath = imagePath;

% Taken before the page is read, so a file that changes during the read is
% read again next time rather than kept under its new name.
key = HistologyImageBrowser.measureKey(imagePath);

if obj.MeasureKey == key && ~isempty(obj.MeasureImage)
    M.img = obj.MeasureImage;
    M.fingerprint = obj.MeasureFingerprint;
    M.pixelSize = obj.MeasurePixelSize;
    M.pixelSizeSource = obj.MeasurePixelSizeSource;
    M.hasImage = true;

    return
end

% What a provenance record says was measured.
fingerprint = histdb.fingerprint(imagePath, Hash = false);

[~, name, ext] = fileparts(imagePath);
obj.setBusy("Reading %s at full resolution ...", name + ext);

try
    img = read_first_page(imagePath);
catch ME
    M.message = string(ME.message);
    return
end

if isempty(img)
    M.message = "image contained no pixels";
    return
end

% The ROI's own profile first: one of another rendition may be spaced otherwise.
entry = obj.roiEntry(row, obj.RoiEditKey);
valuesPaths = [entry.valuesPath; reshape(string(row.ValuesPaths{1}), [], 1)];

[pixelSize, pixelSizeSource] = resolve_pixel_size(imagePath, valuesPaths);

obj.MeasureImage = img;
obj.MeasureKey = key;
obj.MeasureFingerprint = fingerprint;
obj.MeasurePixelSize = pixelSize;
obj.MeasurePixelSizeSource = pixelSizeSource;

M.img = img;
M.fingerprint = fingerprint;
M.pixelSize = pixelSize;
M.pixelSizeSource = pixelSizeSource;
M.hasImage = true;

end

function img = read_first_page(imagePath)
%READ_FIRST_PAGE Read channel 1, the channel the line-measure macro profiles.

[~, ~, ext] = fileparts(imagePath);

if ismember(lower(string(ext)), [".tif", ".tiff"])
    img = imread(imagePath, 1);
    return
end

img = imread(imagePath);

end

function [pixelSize, source] = resolve_pixel_size(imagePath, valuesPaths)
%RESOLVE_PIXEL_SIZE Settle the distance calibration of the rewritten profile.
% The image's own calibration comes first. An uncalibrated image falls back to
% the spacing of the profile already beside it, so a rewritten file keeps the
% distance axis its earlier version was published with.

C = imagej_pixel_size(imagePath);

if C.isCalibrated
    pixelSize = C.pixelSize;
    source = C.unit + "/px from the " + C.source;

    return
end

pixelSize = spacing_from_values(valuesPaths);

if isfinite(pixelSize)
    source = "spacing of the existing profile";
    return
end

pixelSize = NaN;
source = "uncalibrated, distance in pixels";

end

function pixelSize = spacing_from_values(valuesPaths)
%SPACING_FROM_VALUES Recover the pixel size from an existing values file.
% The renditions of a section share a scale, so any of its ROIs' profiles
% answers this. They are tried in turn rather than only the first, because the
% first may be the one that could not be read.

pixelSize = NaN;

for iPath = 1:numel(valuesPaths)
    pixelSize = spacing_of(valuesPaths(iPath));

    if isfinite(pixelSize)
        return
    end
end

end

function pixelSize = spacing_of(valuesPath)
%SPACING_OF Read the sample spacing out of one values file.

pixelSize = NaN;

if valuesPath == "" || ~isfile(valuesPath)
    return
end

try
    T = readtable(valuesPath);
catch
    return
end

if ~ismember("distance_pixel_index", string(T.Properties.VariableNames)) || height(T) < 2
    return
end

steps = diff(double(T.distance_pixel_index));
steps = steps(isfinite(steps) & steps > 0);

if isempty(steps)
    return
end

pixelSize = median(steps);

end
