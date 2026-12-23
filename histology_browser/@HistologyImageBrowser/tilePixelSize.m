function pixelSize = tilePixelSize(obj, row, imagePath, imageSize, frameSize, isMeasured)
%TILEPIXELSIZE Microns per unit of a tile's axes, or NaN when unknown.
% The axes are in the pixels of the image the section is measured on, which a
% rendition exported at another size is laid over (DRAWIMAGETILE). So the
% calibration of the image drawn comes first, times the number of its pixels
% that one unit of the axes takes up. A composite PNG carries none, so an image
% without one takes that of the image it is laid over, whose pixels the axes are
% in already. An image that could not be laid over it, being of another shape,
% is in its own pixels and has only its own calibration.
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
%   frameSize: Size of the image the axes are in the pixels of, [rows columns].
%   isMeasured: True when that is the image the section is measured on.
%
% Returns
%   pixelSize: Width in microns of one unit of the axes, NaN for an image that is
%       not calibrated.
%
% See also DRAWSCALEBAR, DRAWIMAGETILE, LOADDISPLAYIMAGE, MEASUREIMAGEPATH,
% IMAGEJ_PIXEL_SIZE.

pixelSize = file_pixel_size(obj, imagePath) * imageSize(2) / frameSize(2);

if isfinite(pixelSize) || ~isMeasured
    return
end

measurePath = obj.measureImagePath(row);

if measurePath ~= "" && measurePath ~= imagePath
    pixelSize = file_pixel_size(obj, measurePath);
end

end

function pixelSize = file_pixel_size(obj, imagePath)
%FILE_PIXEL_SIZE Read one file's calibration in microns, once for each state of it.

key = char(HistologyImageBrowser.measureKey(imagePath));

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
% IMAGEJ_PIXEL_SIZE has already turned the common spellings of the metric units,
% the ones with a micron sign included, and inches into "um", and the size with
% them. What is left is a unit it passes on as it was written.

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
