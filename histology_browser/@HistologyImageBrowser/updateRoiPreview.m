function updateRoiPreview(obj)
%UPDATEROIPREVIEW Remeasure the profile under the unsaved ROI position.
% The preview is what the profile plot and the ROI shading show while a line
% is being moved, and it is what gets written when the edit is saved, so the
% picture on screen and the file on disk cannot disagree.
%
% It is measured on the image the ROI's files are named for (EDITED_ROI_IMAGE),
% as the save is.
%
% It carries the line it was measured under (measuredLine: both endpoints and
% the width) and the image it was measured from (imagePath and fingerprint), so
% a save can tell whether it is the profile it would write, and
% record the image as it was when this was measured.
%
% When the image the ROI's files are named for is missing, the line is measured on
% another one, and imageNote says so for the plot and the status bar.

obj.RoiPreview = struct();

row = obj.editedRow();

if height(row) ~= 1
    return
end

M = obj.loadMeasureImage(row);

if ~M.hasImage
    obj.setWarning("Cannot remeasure %s: %s.", row.Stem, M.message);
    return
end

geometry = obj.RoiEditGeom;
P = measure_line_profile(M.img, geometry, pixelSize = M.pixelSize);

if ~P.hasData
    obj.setWarning("Cannot remeasure %s: %s", row.Stem, P.message);
    return
end

P.pixelSizeSource = M.pixelSizeSource;
P.measuredLine = [geometry.x1, geometry.y1, geometry.x2, geometry.y2, geometry.strokeWidth];
P.imagePath = M.imagePath;
P.fingerprint = M.fingerprint;
P.imageNote = image_note(obj, row, M.imagePath);
obj.RoiPreview = P;

end

function note = image_note(obj, row, imagePath)
%IMAGE_NOTE Name the image measured when it is not the ROI's own, "" when it is.

note = "";
[~, ownIsMissing] = edited_roi_image(obj, row);

if ownIsMissing
    info = parse_histology_filename(imagePath, pattern = obj.FilenamePattern);
    names = dictionary(["proj", "mid", "composite"], ["projection", "mid plane", "composite image"]);
    note = "Measured on the " + lookup(names, info.variant, FallbackValue = info.variant + " image") ...
        + ", because the image the ROI's files are named for is missing";
end

end
