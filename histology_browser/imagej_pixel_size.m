function C = imagej_pixel_size(imagePath)
% imagej_pixel_size
%   C = imagej_pixel_size(imagePath)
%
% Read the spatial calibration of a TIFF written by ImageJ/Fiji. The pixel
% size is what turns a profile's sample index into the distance axis stored in
% a *values.csv file, so it has to come from the image rather than be assumed.
%
% ImageJ records the unit in its ImageDescription tag and the scale in the
% resolution tags, which is the combination read here. A file carrying only
% standard TIFF resolution tags is still honored, converting inches or
% centimeters to microns. Metric ImageJ units are converted to microns too.
%
% A tag of 72, 96, 150, or 300 per inch with no ImageJ unit beside it is what
% image writers put in when they know no scale, so it is reported as
% uncalibrated rather than as a pixel hundreds of microns wide.
%
% Parameters
%   imagePath: Path to an image file.
%
% Returns
%   C: Struct with fields
%      - isCalibrated: True when a real pixel size was found.
%      - pixelSize: Pixel width in C.unit, or 1 when uncalibrated.
%      - unit: Unit name, "pixel" when uncalibrated.
%      - source: Where the value came from, for reporting.
%      - message: Empty on success, otherwise why calibration was unavailable.
%
% See also MEASURE_LINE_PROFILE, READ_IMAGEJ_ROI.

arguments
    imagePath (1,1) string
end

C = struct( ...
    "isCalibrated", false, ...
    "pixelSize", 1, ...
    "unit", "pixel", ...
    "source", "", ...
    "message", "");

if ~isfile(imagePath)
    C.message = "Image file does not exist: " + imagePath;
    return
end

try
    info = imfinfo(imagePath);
catch ME
    C.message = "Could not read image metadata: " + string(ME.message);
    return
end

info = info(1);

if ~isfield(info, "XResolution") || isempty(info.XResolution) || ~isfinite(info.XResolution) ...
        || info.XResolution <= 0
    C.message = "Image carries no resolution tag.";
    return
end

% TIFF resolution is pixels per unit, so the pixel size is its reciprocal.
pixelSize = 1 / double(info.XResolution);

[unit, unitSource] = resolve_unit(info);

if unit == "inch" && unitSource == "TIFF ResolutionUnit" && is_default_resolution(info)
    C.message = sprintf("The resolution tag is the default %g per inch, not a calibration.", ...
        double(info.XResolution));
    return
end

switch unit
    case "cm"
        pixelSize = pixelSize * 1e4;
        unit = "um";
    case "inch"
        pixelSize = pixelSize * 25400;
        unit = "um";
    case "mm"
        pixelSize = pixelSize * 1e3;
        unit = "um";
    case "nm"
        pixelSize = pixelSize * 1e-3;
        unit = "um";
    case "m"
        pixelSize = pixelSize * 1e6;
        unit = "um";
end

C.isCalibrated = true;
C.pixelSize = pixelSize;
C.unit = unit;
C.source = "tiff resolution tag (" + unitSource + ")";

end

function [unit, unitSource] = resolve_unit(info)
%RESOLVE_UNIT Prefer ImageJ's own unit over the coarse TIFF resolution unit.

unit = imagej_unit(info);

if unit ~= ""
    unitSource = "ImageJ unit";
    return
end

unitSource = "TIFF ResolutionUnit";
unit = "pixel";

if ~isfield(info, "ResolutionUnit")
    return
end

switch lower(string(info.ResolutionUnit))
    case "centimeter"
        unit = "cm";
    case "inch"
        unit = "inch";
end

end

function tf = is_default_resolution(info)
%IS_DEFAULT_RESOLUTION True when both axes carry one of the usual made-up resolutions.

resolution = double(info.XResolution);

if isfield(info, "YResolution") && ~isempty(info.YResolution)
    resolution = [resolution, double(info.YResolution)];
end

defaults = [72, 96, 150, 300];
tf = any(all(abs(resolution(:) - defaults) < 1e-3, 1));

end

function unit = imagej_unit(info)
%IMAGEJ_UNIT Pull the unit out of the ImageJ ImageDescription tag.

unit = "";

if ~isfield(info, "ImageDescription") || isempty(info.ImageDescription)
    return
end

token = regexp(string(info.ImageDescription), "unit=([^\r\n]+)", "tokens", "once");

if isempty(token)
    return
end

raw = lower(strtrim(decode_escapes(string(token{1}))));

% Both characters that are drawn as the micron sign: U+00B5 and the Greek mu.
if ismember(raw, ["um", "micron", "microns", "micrometer", "micrometre", ...
        string(char(181)) + "m", string(char(956)) + "m"])
    unit = "um";
    return
end

if ismember(raw, ["cm", "centimeter", "centimetre"])
    unit = "cm";
    return
end

if ismember(raw, ["mm", "millimeter", "millimetre"])
    unit = "mm";
    return
end

if ismember(raw, ["nm", "nanometer", "nanometre"])
    unit = "nm";
    return
end

if ismember(raw, ["m", "meter", "metre"])
    unit = "m";
    return
end

if ismember(raw, ["inch", "in"])
    unit = "inch";
    return
end

if ismember(raw, ["pixel", "pixels", ""])
    return
end

unit = raw;

end

function text = decode_escapes(text)
%DECODE_ESCAPES Turn "\u00B5" back into the character it stands for.
% ImageJ writes any character outside ASCII that way in the ImageDescription.

codes = regexp(char(text), '\\u([0-9A-Fa-f]{4})', "tokens");

for iCode = 1:numel(codes)
    code = codes{iCode}{1};
    text = replace(text, "\u" + code, string(char(hex2dec(code))));
end

end
