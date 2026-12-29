function P = readProfile(obj, row, key)
%READPROFILE Return the line profile of one of a section's ROIs.
%
% The already-loaded COMBINE_VALUES_CSV output is preferred, so the browser
% shows exactly the data the analysis pipeline sees. The CSV is read directly
% for rows that combiner skipped, for example when the filename did not match
% the tracker, and for a file that was rewritten since the load: the line, the
% surface mark and the other channels are read as they are now, and the samples
% have to be of the same line.
%
% While an ROI is being edited, the file is the profile of its line only as long
% as the line and its width are those of the .roi file. One that was moved or
% given another width has the profile measured under it as it is now, and none
% when that was not measured.
%
% The brain surface mark comes back on the same axis as the samples, so a
% caller plotting the trace can put a marker on it, or shift the axis so the
% surface sits at zero, without knowing that the mark is stored in pixels along
% the line. The conversion is the fraction of the line the mark sits at, mapped
% onto the span of the trace, which is exact because the trace spans the line
% by construction and holds whether or not the page carries a calibration.
%
% Parameters
%   row: One catalog row.
%   key: Which of the section's ROIs to read. Defaults to the one the edit
%       controls are pointed at.
%
% Returns
%   P: Struct with fields hasData, distance, unit, intensity, surface,
%      surfaceSource, surfaceMessage, roiKey, roiLabel, source, imageNote, and
%      message.
%      The label is what the ROI is called on screen, which is the key until
%      somebody names it. The surface is NaN when this ROI has no mark, and when
%      it has one that was not used, which the surface message then says. The
%      message says why there are no samples. The unit is what distance
%      and surface are in: the image's own unit, "pixel", or "unknown" when the
%      samples do not say, and "" when there are no samples. The image note says
%      that an unsaved line was measured on an image that is not the ROI's own.

arguments
    obj
    row table
    key (1,1) string = obj.activeRoiKey(row)
end

P = struct( ...
    "hasData", false, ...
    "distance", zeros(0, 1), ...
    "unit", "", ...
    "intensity", zeros(0, 1), ...
    "surface", NaN, ...
    "surfaceSource", "", ...
    "surfaceMessage", "", ...
    "roiKey", key, ...
    "roiLabel", obj.roiName(key), ...
    "source", "", ...
    "imageNote", "", ...
    "message", "");

% An unsaved edit is what the user is looking at, so the profile measured
% under that very line takes precedence over whatever is still on disk.
P = read_from_preview(P, obj, row, key);

if P.hasData
    P = attach_unit(P, obj, row, key);
    P = attach_surface(P, obj, row, key);
    return
end

entry = obj.roiEntry(row, key);
P.message = unmeasured_line(obj, row, key, entry.roiPath);

if P.message ~= ""
    return
end

valuesPath = entry.valuesPath;

if valuesPath == ""
    P.message = "No values file for ROI " + P.roiLabel + " of this section.";
    return
end

if obj.valuesFileIsAsRead(valuesPath)
    P = read_from_combined(P, obj.Data, valuesPath);
end

if ~P.hasData
    P = read_from_csv(P, valuesPath);
end

P = attach_unit(P, obj, row, key);
P = attach_surface(P, obj, row, key);

end

function message = unmeasured_line(obj, row, key, roiPath)
%UNMEASURED_LINE Why the values file is not the profile of the line on screen, or "".
% Asked when an open edit has no profile measured under its line. The line is
% compared as a save compares it. An edit that moved nothing is still not of its
% file when Fiji has rewritten the line since.

message = "";

if ~obj.isEditingRoi(row, key)
    return
end

if line_is_on_disk(obj.RoiEditGeom, roiPath)
    return
end

if obj.RoiEditDirty
    message = "The changed line of ROI " + obj.roiName(key) + " has not been measured.";
    return
end

F = read_imagej_roi(roiPath);

if F.isValid && F.isLine
    message = "The line of ROI " + obj.roiName(key) + " changed on disk since its edit was opened.";
end

end

function P = attach_unit(P, obj, row, key)
%ATTACH_UNIT Say which unit the trace's distance axis is in.
% A values file holds numbers and no unit, so the unit is only known when the
% spacing of the samples is the pixel size of the image they were measured on.
% One sample per pixel of an uncalibrated image is a distance in pixels. Any
% other spacing was written under a calibration the image no longer carries, and
% is reported as unknown rather than given the unit the image has now. When the
% image of the ROI's own rendition is gone, the spacing is held against the one
% the section's ROIs are placed on: the renditions of a section share a scale.
%
% An unsaved profile is held to the same rule: on an uncalibrated image it takes
% the spacing of the file it will replace, which has no known unit either.

if ~P.hasData
    return
end

P.unit = "unknown";
nSamples = numel(P.distance);
imagePath = obj.measureImagePath(row, key);

if imagePath == ""
    imagePath = obj.measureImagePath(row);
end

if nSamples < 2 || imagePath == ""
    return
end

C = image_calibration(imagePath);

% The mean spacing as well as the median, because distances are stored to four
% decimals and steps that small are mostly rounding.
spacing = [median(diff(P.distance)), ...
    (P.distance(end) - P.distance(1)) / (nSamples - 1)];

matches = any(abs(spacing - C.pixelSize) <= 0.01 * C.pixelSize);

% A header that could not be read does not make the image uncalibrated.
if matches && (C.isCalibrated || ~startsWith(C.message, "Could not read"))
    P.unit = string(C.unit);
end

end

function P = attach_surface(P, obj, row, key)
%ATTACH_SURFACE Put the brain surface mark onto the trace's own distance axis.
% ROIFORROW is what resolves the mark, so an unsaved one wins over the sidecar
% exactly as an unsaved line wins over the .roi file, and everything that draws
% the surface is reading the same number.
%
% Asked for this profile's own ROI rather than for the section's default one.
% Each line crosses the surface at its own depth and has its own length to
% scale that depth by, so reading the default would have put one ROI's mark on
% another ROI's trace whenever a section carries more than one.

if ~P.hasData
    return
end

R = obj.roiForRow(row, key);
P.surfaceMessage = R.surfaceMessage;

if ~R.isValid || ~R.isLine || ~isfinite(R.surface)
    return
end

lineLength = hypot(R.x2 - R.x1, R.y2 - R.y1);

if ~isfinite(lineLength) || lineLength <= 0
    return
end

span = P.distance(end) - P.distance(1);

if ~isfinite(span) || span <= 0
    return
end

fraction = min(max(R.surface / lineLength, 0), 1);

P.surface = P.distance(1) + fraction * span;
P.surfaceSource = R.surfaceSource;

end

function P = read_from_preview(P, obj, row, key)
%READ_FROM_PREVIEW Return the profile measured under an unsaved ROI edit.
% One measured before the line or its width last changed is of another line.

if ~obj.isEditingRoi(row, key) || ~profile_fits_line(obj.RoiPreview, obj.RoiEditGeom)
    return
end

preview = obj.RoiPreview;

P.distance = preview.distance;
P.intensity = preview.intensity;
P.source = "remeasured in MATLAB (unsaved)";
P.imageNote = preview.imageNote;
P.hasData = true;

end

function P = read_from_combined(P, S, valuesPath)
%READ_FROM_COMBINED Pull one file worth of rows out of the combined table.

if ~isfield(S, "combined") || ~istable(S.combined) || height(S.combined) == 0
    return
end

T = S.combined;
varNames = string(T.Properties.VariableNames);

if ~all(ismember(["SourceFilePath", "distance_pixel_index", "intensity"], varNames))
    return
end

isFile = string(T.SourceFilePath) == valuesPath;

if ~any(isFile)
    return
end

P.distance = double(T.distance_pixel_index(isFile));
P.intensity = double(T.intensity(isFile));
P.source = "combine_values_csv";

P = finalize(P);

end

function P = read_from_csv(P, valuesPath)
%READ_FROM_CSV Read a values CSV directly.

if ~isfile(valuesPath)
    P.message = "Values file is missing: " + valuesPath;
    return
end

try
    T = readtable(valuesPath);
catch ME
    P.message = "Could not read values file: " + string(ME.message);
    return
end

varNames = string(T.Properties.VariableNames);

if ~all(ismember(["distance_pixel_index", "intensity"], varNames))
    P.message = "Values file does not contain distance_pixel_index and intensity.";
    return
end

P.distance = double(T.distance_pixel_index);
P.intensity = double(T.intensity);
P.source = "values csv";

P = finalize(P);

end

function P = finalize(P)
%FINALIZE Drop non-finite samples and sort by distance.

valid = isfinite(P.distance) & isfinite(P.intensity);
P.distance = P.distance(valid);
P.intensity = P.intensity(valid);

if isempty(P.distance)
    P.message = "Values file contained no finite samples.";
    return
end

[P.distance, order] = sort(P.distance);
P.intensity = P.intensity(order);
P.hasData = true;

end
