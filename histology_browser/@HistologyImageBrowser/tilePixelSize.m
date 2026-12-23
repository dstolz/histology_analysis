function pixelSize = tilePixelSize(obj, row, imagePath, imageSize)
%TILEPIXELSIZE Microns per pixel of the image on a tile, or NaN when unknown.
% The image's own calibration comes first. A composite PNG carries none, so an
% image without one takes the projection's, provided the two are the same size
% in pixels: they are then the same field of view at the same scale.
%
% Only a unit ImageJ wrote is believed. IMAGEJ_PIXEL_SIZE also accepts the bare
% TIFF resolution tag, which most programs fill with a print density: 72 dots
% per inch would read as 353 microns to a pixel, and a scale bar has to be right
% or not be there.
%
% Parameters
%   row: Catalog row the tile shows.
%   imagePath: Image file drawn on it, which LOADDISPLAYIMAGE has read.
%   imageSize: Full resolution size of that image, [rows columns].
%
% Returns
%   pixelSize: Pixel width in microns, NaN for an image that is not calibrated.
%
% See also DRAWSCALEBAR, DRAWIMAGETILE, LOADDISPLAYIMAGE, IMAGEJ_PIXEL_SIZE.

pixelSize = file_pixel_size(obj, imagePath);

if isfinite(pixelSize)
    return
end

projPath = string(row.ProjPath);

if projPath == "" || projPath == imagePath || ~isfile(projPath)
    return
end

try
    info = imfinfo(projPath);
catch
    return
end

if isequal([info(1).Height, info(1).Width], imageSize(1:2))
    pixelSize = file_pixel_size(obj, projPath);
end

end

function pixelSize = file_pixel_size(obj, imagePath)
%FILE_PIXEL_SIZE Read one file's calibration in microns, once.

key = char(imagePath);

if isKey(obj.PixelSizes, key)
    pixelSize = obj.PixelSizes(key);
    return
end

pixelSize = NaN;
[~, ~, ext] = fileparts(imagePath);

% LOADDISPLAYIMAGE has already recorded a .czi that says.
if ismember(lower(string(ext)), [".tif", ".tiff"])
    C = imagej_pixel_size(imagePath);

    if C.isCalibrated && contains(C.source, "ImageJ unit")
        pixelSize = C.pixelSize * microns_per(C.unit);
    end
end

obj.PixelSizes(key) = pixelSize;

end

function factor = microns_per(unit)
%MICRONS_PER Microns in one of a unit, NaN for a unit that is not a length.
% IMAGEJ_PIXEL_SIZE has already turned the common spellings, centimeters and
% inches into "um". ImageJ can also write the micron sign as a \u00B5 escape,
% and the Greek letter mu is a different character that looks the same.

switch lower(unit)
    case {"um", "\u00b5m", "\u03bcm", string(char(956)) + "m"}
        factor = 1;
    case {"nm", "nanometer", "nanometre", "nanometers", "nanometres"}
        factor = 1e-3;
    case {"mm", "millimeter", "millimetre", "millimeters", "millimetres"}
        factor = 1e3;
    otherwise
        factor = NaN;
end

end
