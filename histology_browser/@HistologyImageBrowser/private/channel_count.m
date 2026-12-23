function n = channel_count(imagePath)
%CHANNEL_COUNT How many channels an image has, kept per file.
% The profile plot asks on every redraw, and one redraw a mouse move is what
% dragging a line makes. The count is kept under MEASUREKEY, so an image
% exported again is read again. A count of one is not kept, because COUNTPAGES
% also gives it for a file it could not read, and the next call should try again.
%
% See also IMAGE_CALIBRATION, CHANNELNAMES, RENDERPROFILEPLOT.

arguments
    imagePath (1,1) string
end

persistent known

if isempty(known)
    known = containers.Map("KeyType", "char", "ValueType", "double");
end

n = 1;

if imagePath == ""
    return
end

key = char(HistologyImageBrowser.measureKey(imagePath));

if isKey(known, key)
    n = known(key);
    return
end

n = HistologyImageBrowser.countPages(imagePath);

if n > 1
    known(key) = n;
end

end
