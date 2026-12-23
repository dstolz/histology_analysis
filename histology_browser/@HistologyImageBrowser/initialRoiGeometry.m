function geometry = initialRoiGeometry(obj, row, key)
%INITIALROIGEOMETRY Build the geometry an edit session starts from.
% An existing ROI is loaded as it stands. An ROI that does not exist yet gets a
% line across the image, wide enough to see, which is faster to drag into place
% than starting from a click.
%
% Parameters
%   row: One catalog row.
%   key: Which of the section's ROIs to open. Defaults to the active one.
%
% The brain surface mark comes along with the line, because it is a point on
% that line and reverting to the file has to put both back. A line that never
% had one starts unmarked, and AUTODETECTSURFACE is what offers a first guess
% once the profile under it has been measured.
%
% Returns
%   geometry: Struct, or an empty array when there is no image to place a line
%      over, with fields x1, y1, x2, y2, strokeWidth, name, key, surface,
%      surfaceSource, and
%      - isNew: True when no line could be read, so this one was made up.
%      - hasFiles: True when the ROI is listed with a .roi or a values file. A
%        made-up line for such an ROI must not be saved over them unasked.
%      - fileWidth: Width the .roi file stores, NaN for a made-up line. Below 1
%        the line is measured 1 px wide, here as everywhere else.
%      - surfaceOnDisk: True when the surface came from the sidecar, so a save
%        without a surface is one that takes it away.
%      - surfaceMessage: Why a sidecar that is there was not used, or "".

arguments
    obj
    row table
    key (1,1) string = obj.activeRoiKey(row)
end

geometry = [];

entry = obj.roiEntry(row, key);
hasFiles = entry.roiPath ~= "" || entry.valuesPath ~= "";

R = obj.roiForRow(row, key);

if R.isValid && R.isLine
    geometry = struct( ...
        "x1", R.x1, "y1", R.y1, "x2", R.x2, "y2", R.y2, ...
        "strokeWidth", max(1, round(R.strokeWidth)), ...
        "name", R.name, ...
        "key", key, ...
        "surface", R.surface, ...
        "surfaceSource", R.surfaceSource, ...
        "isNew", false, ...
        "hasFiles", hasFiles, ...
        "fileWidth", R.strokeWidth, ...
        "surfaceOnDisk", isfinite(R.surface), ...
        "surfaceMessage", R.surfaceMessage);

    return
end

% In the pixels of the image the line will be measured on, which is not always
% the one on screen.
imagePath = obj.measureImagePath(row);

if imagePath == "" || ~isfile(imagePath)
    return
end

[img, imageSize] = obj.loadDisplayImage(imagePath, 1);

if isempty(img) || any(imageSize < 2)
    return
end

nRows = imageSize(1);
nCols = imageSize(2);

y = round(placement(obj, row, key) * nRows);

geometry = struct( ...
    "x1", round(0.2 * nCols), "y1", y, ...
    "x2", round(0.8 * nCols), "y2", y, ...
    "strokeWidth", min(obj.NewLineWidth, max(1, round(0.5 * nRows))), ...
    "name", "", ...
    "key", key, ...
    "surface", NaN, ...
    "surfaceSource", "", ...
    "isNew", true, ...
    "hasFiles", hasFiles, ...
    "fileWidth", NaN, ...
    "surfaceOnDisk", false, ...
    "surfaceMessage", "");

end

function fraction = placement(obj, row, key)
%PLACEMENT Height to drop a brand new line at, down the image.
% The section's first ROI goes across the middle. Each one after it is offset,
% because a second line placed exactly over the first would read as the new
% line having failed to appear rather than as one waiting to be dragged.

keys = obj.roiKeysForRow(row);
slot = find(keys == string(key), 1);

if isempty(slot)
    % An ROI being added is not on the section's list yet, and it will sit
    % after everything that is.
    slot = numel(keys) + 1;
end

fraction = min(max(0.5 + 0.15 * (slot - 1), 0.15), 0.85);

end
