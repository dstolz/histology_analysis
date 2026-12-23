function refreshSurfaceCount(obj, stem)
%REFRESHSURFACECOUNT Count one section's brain surface marks again.
% For after its files were written or removed. The files are counted by name, as
% BUILD_HISTOLOGY_IMAGE_CATALOG counts them, so the number is the one the next
% load would give. The view is not filtered again: a section whose last mark was
% just saved stays on screen until the filters are next applied.
%
% Parameters
%   stem: The section, as the catalog's Stem.
%
% See also ONSAVEROIEDITS, SURFACE_MARK_PATH, APPLYFILTERS.

arguments
    obj
    stem (1,1) string
end

obj.Catalog = count_again(obj.Catalog, stem);
obj.View = count_again(obj.View, stem);

if ismember("NSurfaceMarks", obj.CatalogColumns)
    obj.writeCatalogTable();
end

end

function T = count_again(T, stem)
%COUNT_AGAIN Set NSurfaceMarks on the row of one section, when T holds it.

if height(T) == 0
    return
end

index = find(string(T.Stem) == stem, 1);

if isempty(index)
    return
end

roiPaths = string(T.RoiPaths{index});
nMarks = 0;

for iRoi = 1:numel(roiPaths)
    markPath = surface_mark_path(roiPaths(iRoi));

    if markPath ~= "" && isfile(markPath)
        nMarks = nMarks + 1;
    end
end

T.NSurfaceMarks(index) = nMarks;

end
