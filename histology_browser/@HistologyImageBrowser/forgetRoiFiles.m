function forgetRoiFiles(obj, stem, key, files)
%FORGETROIFILES Take ROI files that are no longer there out of the loaded dataset.
% The inverse of what a save does when it creates files: the catalog and the
% view stop listing them, an ROI with neither a .roi nor a values file left is
% dropped from its section, and the samples of a values file leave the combined
% data. The section's other ROIs keep everything they had.
%
% Parameters
%   stem: Section the files belonged to.
%   key: Its ROI they belonged to.
%   files: Paths that are gone.
%
% See also ONREMOVEROI, ONUNDOLASTSAVE, ONSAVEROIEDITS.

arguments
    obj
    stem (1,1) string
    key (1,1) string
    files (:,1) string
end

obj.Catalog = forget_paths(obj.Catalog, stem, key, files);
obj.View = forget_paths(obj.View, stem, key, files);

if isfield(obj.Data, "combined") && istable(obj.Data.combined) ...
        && ismember("SourceFilePath", string(obj.Data.combined.Properties.VariableNames))
    isGone = ismember(string(obj.Data.combined.SourceFilePath), files);
    obj.Data.combined(isGone, :) = [];
end

% A surface mark may have gone with the files.
obj.refreshSurfaceCount(string(stem));
obj.writeCatalogTable();

end

function T = forget_paths(T, stem, key, files)
%FORGET_PATHS Take the files off one catalog row.

if height(T) == 0
    return
end

index = find(string(T.Stem) == stem, 1);

if isempty(index)
    return
end

keys = string(T.RoiKeys{index});
roiPaths = string(T.RoiPaths{index});
valuesPaths = string(T.RoiValues{index});

slot = find(keys == key, 1);

if isempty(slot)
    return
end

if ismember(roiPaths(slot), files)
    roiPaths(slot) = "";
end

if ismember(valuesPaths(slot), files)
    valuesPaths(slot) = "";
end

if roiPaths(slot) == "" && valuesPaths(slot) == ""
    T.PairingNote(index) = drop_note(T.PairingNote(index), key);
    keys(slot) = [];
    roiPaths(slot) = [];
    valuesPaths(slot) = [];
end

T.RoiKeys{index} = reshape(keys, [], 1);
T.RoiPaths{index} = reshape(roiPaths, [], 1);
T.RoiValues{index} = reshape(valuesPaths, [], 1);
T.NRois(index) = numel(keys);

if isempty(keys)
    T.ROI(index) = "";
else
    T.ROI(index) = join(reshape(keys, 1, []), ", ");
end

if ismember(T.RoiPath(index), files)
    remaining = roiPaths(roiPaths ~= "");
    T.RoiPath(index) = "";

    if ~isempty(remaining)
        T.RoiPath(index) = remaining(1);
    end
end

allValues = string(T.ValuesPaths{index});
labels = string(T.ROILabels{index});
isGone = ismember(allValues, files);

T.ValuesPaths{index} = reshape(allValues(~isGone), [], 1);
T.ROILabels{index} = reshape(labels(~isGone), [], 1);
T.NProfiles(index) = sum(~isGone);

if T.NProfiles(index) == 0 && T.Status(index) == "image + profile"
    T.Status(index) = "image only";
end

end

function note = drop_note(note, key)
%DROP_NOTE Take out the remark on which rendition an ROI that is gone belonged to.
% A remark that a file was left out stays, because that file is still there.

remarks = split(note, "; ");
isAbout = startsWith(remarks, "ROI " + key + ": its files are of");
remarks = remarks(~isAbout);
note = "";

if ~isempty(remarks)
    note = join(reshape(remarks, 1, []), "; ");
end

end
