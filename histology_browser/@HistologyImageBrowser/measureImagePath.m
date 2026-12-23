function imagePath = measureImagePath(obj, row, key)
%MEASUREIMAGEPATH Resolve the image a section, or one of its ROIs, is measured on.
% Without a key it is the image the section's ROIs are placed on and an edit is
% measured from: the projection, the rendition the Fiji line-measure macro
% profiled, whatever rendition is on screen. A section without a projection
% takes the rendition its ROI files are named for, the first one whose image is
% there. Only a section with no such ROI follows the Images dropdown, so
% ONSAVEROIEDITS names the image and asks before it writes a profile measured
% from anything but a projection.
%
% With a key it is the image the ROI's own line and profile belong to, which is
% the rendition its files are named for: a *_mid_values.csv is a profile of the
% mid plane whether or not the section has a projection too. "" when that image
% is not there, because no other one is what was measured. An ROI measured afresh
% under an unsaved line is of the image that measurement was taken from. An ROI
% without files goes by the section.
%
% Parameters
%   row: One catalog row.
%   key: One of its ROIs, or "" for the section as a whole.
%
% Returns
%   imagePath: The image, or "" when there is none.
%
% See also LOADMEASUREIMAGE, READPROFILE, READCHANNELPROFILES, RESOLVEIMAGEPATH.

arguments
    obj
    row
    key (1,1) string = ""
end

if key ~= "" && is_remeasured(obj, row, key) && isfield(obj.RoiPreview, "imagePath") ...
        && string(obj.RoiPreview.imagePath) ~= ""
    imagePath = string(obj.RoiPreview.imagePath);
    return
end

if key ~= "" && ~is_remeasured(obj, row, key)
    [imagePath, hasFiles] = own_image(obj, row, key);

    if hasFiles
        return
    end
end

imagePath = string(row.ProjPath);

if imagePath ~= "" && isfile(imagePath)
    return
end

keys = obj.roiKeysForRow(row);

for iKey = 1:numel(keys)
    imagePath = own_image(obj, row, keys(iKey));

    if imagePath ~= ""
        return
    end
end

imagePath = obj.resolveImagePath(row);

if imagePath == "" || ~isfile(imagePath)
    imagePath = "";
end

end

function tf = is_remeasured(obj, row, key)
%IS_REMEASURED True when the ROI's profile is the one of its unsaved line.
% READPROFILE takes the unsaved profile under the same condition.

tf = obj.isEditingRoi(row, key) && profile_fits_line(obj.RoiPreview, obj.RoiEditGeom);

end

function [imagePath, hasFiles] = own_image(obj, row, key)
%OWN_IMAGE The section's image of the rendition an ROI's files are named for.
% "" when the ROI has no files, or that image is not there.

imagePath = "";

entry = obj.roiEntry(row, key);
files = [entry.valuesPath, entry.roiPath];
files = files(files ~= "");
hasFiles = ~isempty(files);

if ~hasFiles
    return
end

info = parse_histology_filename(files(1), pattern = obj.FilenamePattern);

switch info.variant
    case "proj"
        imagePath = string(row.ProjPath);
    case "mid"
        imagePath = string(row.MidPath);
    case "composite"
        imagePath = string(row.CompositePath);
    case "raw"
        imagePath = string(row.RawPath);
end

if imagePath ~= "" && ~isfile(imagePath)
    imagePath = "";
end

end
