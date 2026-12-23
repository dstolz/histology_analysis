function tf = line_is_on_disk(geometry, roiPath)
%LINE_IS_ON_DISK True when the .roi file holds this line at this width.
% The width is compared as an edit opens it: whole, and at least one pixel.

tf = false;

if geometry.isNew || roiPath == "" || ~isfile(roiPath)
    return
end

F = read_imagej_roi(roiPath);

tf = F.isValid && F.isLine ...
    && isequal([F.x1, F.y1, F.x2, F.y2], ...
        [geometry.x1, geometry.y1, geometry.x2, geometry.y2]) ...
    && geometry.strokeWidth == max(1, round(F.strokeWidth));

end
