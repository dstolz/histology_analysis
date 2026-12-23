function C = image_calibration(imagePath)
%IMAGE_CALIBRATION The calibration IMAGEJ_PIXEL_SIZE reads, kept per file.
% The profile plot asks for it on every redraw, and reading an image's header
% each time would make a redraw wait for the drive. It is kept under the file's
% size and date as well as its path, so an image exported again is read again.
% A header that could not be read is not kept, so the next call tries again.
%
% Parameters
%   imagePath: Path to an image file, possibly "".
%
% Returns
%   C: The struct IMAGEJ_PIXEL_SIZE returns.
%
% See also IMAGEJ_PIXEL_SIZE, READPROFILE, ONEXPORTWORKSPACE.

persistent known

if isempty(known)
    known = containers.Map("KeyType", "char", "ValueType", "any");
end

if imagePath == "" || ~isfile(imagePath)
    C = imagej_pixel_size(imagePath);
    return
end

file = dir(imagePath);

if ~isscalar(file)
    C = imagej_pixel_size(imagePath);
    return
end

key = char(sprintf("%s|%d|%.10f", imagePath, file.bytes, file.datenum));

if isKey(known, key)
    C = known(key);
    return
end

C = imagej_pixel_size(imagePath);

if ~startsWith(C.message, "Could not read")
    known(key) = C;
end

end
