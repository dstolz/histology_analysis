function note = other_image_note(obj)
%OTHER_IMAGE_NOTE Say that the edited line was measured on an image that is not the ROI's own.
% With the image an ROI's files are named for missing, its line is measured on
% the one the section goes by (EDITED_ROI_IMAGE). A composite's gray levels are
% not a projection's, so whoever looks at that profile has to be told.
%
% Returns
%   note: One sentence for the status bar, "" when the line on screen has not
%       been measured or was measured on its own image.
%
% See also UPDATEROIPREVIEW, EDITED_ROI_IMAGE.

note = "";

if profile_fits_line(obj.RoiPreview, obj.RoiEditGeom) && obj.RoiPreview.imageNote ~= ""
    note = obj.RoiPreview.imageNote + ".";
end

end
