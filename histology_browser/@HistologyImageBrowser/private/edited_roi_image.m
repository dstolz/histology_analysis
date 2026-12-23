function [imagePath, ownIsMissing] = edited_roi_image(obj, row)
%EDITED_ROI_IMAGE The image the ROI being edited is measured on.
% That is the one its files are named for, because the names are all that says
% what a values file is a profile of. The preview of the unsaved line, the
% detection and the save all ask here, so they cannot measure different images.
%
% Without that image the line can only be measured on the one the section goes
% by, and OWNISMISSING is true: such a profile cannot be written under the names
% the ROI has. An ROI without files goes by the section too.
%
% Parameters
%   row: Catalog row of the section being edited.
%
% Returns
%   imagePath: The image, "" when there is none to measure.
%   ownIsMissing: True when the ROI has files and their image is not there.
%
% See also MEASUREIMAGEPATH, LOADMEASUREIMAGE, ONSAVEROIEDITS.

key = obj.RoiEditKey;
entry = obj.roiEntry(row, key);

% MEASUREIMAGEPATH goes by the section for an ROI that has a preview, and the
% image wanted here is the one a preview is to be taken from.
preview = obj.RoiPreview;
obj.RoiPreview = struct();
imagePath = obj.measureImagePath(row, key);
obj.RoiPreview = preview;

ownIsMissing = imagePath == "" && any([entry.roiPath, entry.valuesPath] ~= "");

if ownIsMissing
    imagePath = obj.measureImagePath(row);
end

end
