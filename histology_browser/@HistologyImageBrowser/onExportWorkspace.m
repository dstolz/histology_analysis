function onExportWorkspace(obj, variableName, scope)
%ONEXPORTWORKSPACE Copy the selected sections into a table in the base workspace.
% Finding the sections happens in this window, but the analysis that follows
% happens at the command line, and the only way across used to be rebuilding
% the catalog by hand and re-reading every ROI and values file. This hands over
% exactly what is on screen instead: one row per ROI of each selected section,
% carrying the tokenized name, the files it was read from, the tracker's
% annotations, the line ROI in pixel coordinates, and the profile measured
% through it. A section measured across several regions contributes one row per
% region, told apart by ROIKey, with its own columns repeated down them.
%
% The profile is packed into a single cell per row, each holding its own
% two-column table, rather than being unnested into one row per sample. A
% flattened export would repeat all forty section columns for each of the
% hundreds of samples in a profile, and the first thing any analysis does is
% group those samples back by ROI anyway.
%
% Profile is channel 1, as the values files hold it. ChannelProfiles is every
% channel under the same line, as the profile plot shows them, one row per
% channel and sample, with the channel's number and name on each. Where the
% other channels are missing, or may be of another line than channel 1,
% ChannelNote says why, and the finishing message says how many rows that is.
%
% Every row names the files of its own ROI: RoiPath and ValuesPath, "" for one
% that does not exist. ValuesPaths is every values file of the section.
% MeasuredImagePath is the image that the coordinates, the calibration and the
% profiles belong to; ImagePath is the rendition on screen, named by Variant,
% and may be another image of another size.
%
% The brain surface mark comes out beside the geometry, as an offset along the
% line and as the image point that offset lands on. It is what an alignment
% across sections is done on, and reading it back out of the sidecars at the
% command line would mean reimplementing here what ROIFORROW already resolves.
% SurfaceDistance is the same mark on the profile's own distance axis, so a
% trace can be aligned on it without converting.
%
% ROI coordinates are exported in pixels, as they are stored and as the overlay
% draws them, with the calibration beside them rather than applied to them.
% Converting here would have discarded the pixel geometry that the .roi files,
% Fiji, and this window all speak, and a section whose image carries no
% calibration would have come out with no coordinates at all.
%
% ROIFORROW and READPROFILE supply the geometry and the samples, so a line that
% has been dragged but not saved exports as the line the user can see rather
% than as the one still on disk.
%
% The whole catalog can be exported instead of the selection. That is the
% export for handing the entire dataset to an analysis, and it deliberately
% ignores the filters and the selection: a search left typed in, or a handful
% of rows left highlighted, would otherwise silently shrink a table that was
% meant to be everything. Every section comes out with its profiles, exactly as
% the selection export builds them.
%
% Parameters
%   variableName: Name to assign in the base workspace. Asked for when it is
%       omitted. A name passed in is taken as already decided and overwrites
%       without a prompt, which is what keeps this callable from a script or a
%       test where a modal dialog would stall.
%   scope: "selection" for the selected sections (the default), or "all" for
%       every section in the catalog regardless of filters and selection.
%
% See also ONEXPORTVIEW, SELECTEDROWS, ROIFORROW, READPROFILE, IMAGEJ_PIXEL_SIZE.

arguments
    obj
    variableName (1,1) string = ""
    scope (1,1) string {mustBeMember(scope, ["selection", "all"])} = "selection"
end

everything = scope == "all";

if everything
    rows = obj.Catalog;
else
    rows = obj.selectedRows();
end

if isempty(rows) || height(rows) == 0
    % The status bar rather than a dialog: the table the selection is missing
    % from is right beside it, and a modal would only stand between the user
    % and the fix.
    if everything
        obj.setWarning("No dataset is loaded, so there is nothing to export.");
    else
        obj.setWarning("Select at least one section to export.");
    end

    return
end

% Only a name the user typed here gets the prompts. One handed in came from a
% caller that has already decided, and stopping to ask would defeat the point.
asked = variableName == "";

if asked
    variableName = ask_for_name(everything);

    if variableName == ""
        obj.setStatus("Export to the workspace was cancelled.");
        return
    end
end

if ~isvarname(variableName)
    obj.setWarning("""%s"" is not a valid MATLAB variable name, so nothing was exported.", ...
        variableName);
    return
end

replacing = exists_in_base(variableName);

if replacing && asked && ~confirm_overwrite(obj, variableName)
    obj.setStatus("Export to the workspace was cancelled.");
    return
end

obj.setBusy("Building a table of %d section(s) with their profiles ...", height(rows));

try
    [T, counts] = build_export_table(obj, rows);
catch ME
    obj.setError("Export to the workspace failed: %s", ME.message);
    uialert(obj.Fig, ME.message, "Export Failed");
    return
end

assignin("base", char(variableName), T);

% HEAD is what makes the export visible, and it prints rows without naming the
% variable they went into, so the name is written above them.
fprintf("\n%s =\n\n", variableName);
head(T);

if replacing
    place = "replacing what was there";
else
    place = "in the base workspace";
end

message = sprintf("Exported %d row(s) from %d section(s) to ""%s"", %s: %s.", ...
    height(T), height(rows), variableName, place, describe_counts(counts));

% A row with channel 1 alone looks the same as one of a single-channel image,
% so the ones that are missing something are counted out loud.
if counts.nChannelOneOnly > 0
    message = message + sprintf(" %d ROI(s) have channel 1 only; see ChannelNote.", ...
        counts.nChannelOneOnly);
end

if counts.nDoubtfulLine > 0
    message = message + sprintf(" %d ROI(s) have a line newer than their values; see ChannelNote.", ...
        counts.nDoubtfulLine);
end

if replacing || counts.nChannelOneOnly > 0 || counts.nDoubtfulLine > 0
    obj.setWarning(message);
    return
end

obj.setSuccess(message);

end

function text = describe_counts(counts)
%DESCRIBE_COUNTS Say how many rows hold a profile, and what the others are.
% A section without an ROI has a row too, so the number of rows alone would
% read as that many measured lines.

text = sprintf("%d ROI(s) with a profile", counts.nMeasured);

if counts.nUnmeasured > 0
    text = text + sprintf(", %d ROI(s) without a profile", counts.nUnmeasured);
end

if counts.nBare > 0
    text = text + sprintf(", %d section(s) without an ROI", counts.nBare);
end

end

function name = ask_for_name(everything)
%ASK_FOR_NAME Ask which variable the table should land in.
% INPUTDLG rather than a hand-built modal, because it is already what
% PROMPTDISPLAYNUMBER uses for the one other typed value this window asks for.
% The whole-dataset export proposes a different name, so accepting both
% defaults in a row does not replace the selection with everything.
% Returns "" when the prompt was cancelled.

suggestion = {'histology'};

if everything
    suggestion = {'histologyAll'};
end

answer = inputdlg("Base workspace variable name:", "Export to Workspace", ...
    [1 50], suggestion);

if isempty(answer)
    name = "";
    return
end

name = strtrim(string(answer{1}));

end

function tf = exists_in_base(name)
%EXISTS_IN_BASE True when the base workspace already holds this name.
% WHO is asked rather than EXIST, which also answers for every function on the
% path and would warn about clobbering a variable that is not there.

tf = ismember(name, string(evalin("base", "who")));

end

function tf = confirm_overwrite(obj, name)
%CONFIRM_OVERWRITE Ask before replacing a variable that is already there.

choice = obj.confirm( ...
    """" + name + """ already exists in the base workspace. Replace it?", ...
    "Replace Variable", ["Replace", "Cancel"], "Cancel", "Cancel");

tf = choice == "Replace";

end

function [T, counts] = build_export_table(obj, rows)
%BUILD_EXPORT_TABLE Assemble one row per ROI of each selected section.
% Columns the catalog already carries are copied across rather than rebuilt, so
% an exported column cannot come out under a different name or a different type
% than the one the browser filters and sorts on.
%
% A section carrying several ROIs contributes one row each, identified by
% ROIKey. One row per section would have had to pick an ROI to export, and the
% only available answer -- the one the edit controls happen to be pointed at --
% would have made the same selection export different numbers depending on
% where a dropdown was left, and dropped the rest of the measurements without
% saying so. The section's own columns repeat down its ROIs, which is what
% makes the table joinable and groupable on either.
%
% COUNTS says what the rows are, for the message and the table's description.

tokens = ["Stem", "SubjectID", "SampleID", "SectionID", "Hemisphere", ...
    "Stain", "ZPlane", "DateCode", "ImageNumber", "Protocol", "Series", "NameParsed"];

% Everything the tracker contributes. It is provenance for the numbers sitting
% in the same row -- which plate, which slide, how hard it was lit -- so it
% travels with them instead of having to be joined on again downstream.
tracker = ["Status", "InTracker", "AtlasPlate", "Content", "Slide", ...
    "SliceID", "ImageDate", "LaserPower", "ProcessingID", "Notes"];

[nSections, rows, keys, hasRoi] = expand_by_roi(obj, rows);

% Resolved once, so the image a row names is the one its calibration is of.
measuredPaths = measured_images(obj, rows);
C = calibrations(measuredPaths);

T = [ ...
    pick_columns(rows, tokens), ...
    roi_identity(obj, keys), ...
    source_files(obj, rows, keys, measuredPaths), ...
    pick_columns(rows, tracker), ...
    roi_geometry(obj, rows, C, keys), ...
    profile_column(obj, rows, C, keys)];

T = with_units(T);

hasProfile = T.NSamples > 0;
hasNote = T.ChannelNote ~= "";

counts = struct( ...
    "nMeasured", sum(hasProfile), ...
    "nUnmeasured", sum(hasRoi & ~hasProfile), ...
    "nBare", sum(~hasRoi & ~hasProfile), ...
    "nChannelOneOnly", sum(hasNote & T.NChannels == 1), ...
    "nDoubtfulLine", sum(hasNote & T.NChannels > 1));

T.Properties.Description = sprintf( ...
    "%d row(s) for %d histology section(s), %s, exported from %s on %s.", ...
    height(T), nSections, describe_counts(counts), obj.RootPath, ...
    string(datetime("now", Format = "yyyy-MM-dd HH:mm:ss")));

end

function [nSections, rows, keys, hasRoi] = expand_by_roi(obj, rows)
%EXPAND_BY_ROI Repeat each selected section once per ROI it carries.
% A section with no ROI at all still gets exactly one row, under the key a new
% ROI on it would take, so that it appears in the export with its coordinates
% NaN and its state "none" rather than vanishing from it. That is the same
% treatment an unmeasured section has always had.
%
% Returns
%   nSections: How many sections went in, for the counts that are reported in
%       sections rather than in rows.
%   rows: The selected rows, repeated.
%   keys: The ROI key each repeated row stands for.
%   hasRoi: False for the one row of a section that carries no ROI.

nSections = height(rows);

index = zeros(0, 1);
keys = strings(0, 1);
hasRoi = false(0, 1);

for iRow = 1:nSections
    rowKeys = obj.roiKeysForRow(rows(iRow, :));

    found = ~isempty(rowKeys);

    if ~found
        rowKeys = obj.activeRoiKey(rows(iRow, :));
    end

    index = [index; repmat(iRow, numel(rowKeys), 1)];  %#ok<AGROW>
    keys = [keys; string(rowKeys(:))];                 %#ok<AGROW>
    hasRoi = [hasRoi; repmat(found, numel(rowKeys), 1)];  %#ok<AGROW>
end

rows = rows(index, :);

end

function R = roi_identity(obj, keys)
%ROI_IDENTITY Name the ROI each row stands for, by key and by display name.
% The key is what the filenames on disk are keyed by and is what an analysis
% should group on; the name is whatever it has been called in this browser,
% which is a label rather than an identifier and may not have been set at all.

R = table(keys, arrayfun(@(k) obj.roiName(k), keys), ...
    VariableNames = ["ROIKey", "ROIName"]);

end

function P = pick_columns(rows, names)
%PICK_COLUMNS Copy the named catalog columns, skipping any this catalog lacks.
% Every catalog carries all of them today, tracker loaded or not, but one built
% by an older or a newer scan might not, and losing a column is a far better
% outcome than refusing to export anything.

names = names(ismember(names, string(rows.Properties.VariableNames)));

P = rows(:, names);
P.Properties.RowNames = {};

end

function F = source_files(obj, rows, keys, measuredPaths)
%SOURCE_FILES Name the files each row was read from.
% The four rendition columns collapse to two paths. ImagePath is the rendition
% RESOLVEIMAGEPATH settled on, the picture on screen, and Variant says which one
% that is, which is not the one chosen in the Display panel for a section that
% lacks it. MeasuredImagePath is the image the exported coordinates, calibration
% and profiles belong to.
%
% RoiPath and ValuesPath are the row's own ROI's, not the section's: the catalog
% names one .roi file per section, which is of its first ROI alone.

n = height(rows);
variant = strings(n, 1);
imagePath = strings(n, 1);
roiPath = strings(n, 1);
valuesPath = strings(n, 1);

for iRow = 1:n
    imagePath(iRow) = obj.resolveImagePath(rows(iRow, :));
    variant(iRow) = rendition_of(rows(iRow, :), imagePath(iRow));

    entry = obj.roiEntry(rows(iRow, :), keys(iRow));
    roiPath(iRow) = entry.roiPath;
    valuesPath(iRow) = entry.valuesPath;
end

named = table(variant, imagePath, measuredPaths, roiPath, valuesPath, ...
    VariableNames = ["Variant", "ImagePath", "MeasuredImagePath", "RoiPath", "ValuesPath"]);

F = [pick_columns(rows, "Folder"), named, ...
    pick_columns(rows, ["ValuesPaths", "NProfiles"])];

end

function variant = rendition_of(row, imagePath)
%RENDITION_OF Say which of a section's renditions a path is, "" when it is none.

variant = "";

if imagePath == ""
    return
end

codes = ["proj", "mid", "composite", "raw"];
paths = [string(row.ProjPath), string(row.MidPath), ...
    string(row.CompositePath), string(row.RawPath)];

index = find(paths == imagePath, 1);

if ~isempty(index)
    variant = codes(index);
end

end

function paths = measured_images(obj, rows)
%MEASURED_IMAGES The image each row's line is drawn on and measured from.

n = height(rows);
paths = strings(n, 1);

for iRow = 1:n
    paths(iRow) = obj.measureImagePath(rows(iRow, :));
end

end

function C = calibrations(measuredPaths)
%CALIBRATIONS Read the spatial calibration behind each selected section.
% The image profiles are measured from rather than the one on screen, because
% that is what both the ROI coordinates and the distance axis were measured in;
% a section being viewed as a downsized composite would otherwise report a
% scale that fits none of the numbers beside it.

n = numel(measuredPaths);
C = repmat(image_calibration(""), n, 1);

for iRow = 1:n
    C(iRow) = image_calibration(measuredPaths(iRow));
end

end

function G = roi_geometry(obj, rows, C, keys)
%ROI_GEOMETRY Export each line ROI in pixels, with its calibration beside it.
% One row per ROI, in the order EXPAND_BY_ROI put them in. An ROI with no line
% still gets a row: its coordinates are NaN and its state says "none", which
% keeps the columns numeric and lets an analysis filter on ISFINITE rather than
% on a column of mixed types.

n = height(rows);

state = strings(n, 1);
x1 = nan(n, 1);
y1 = nan(n, 1);
x2 = nan(n, 1);
y2 = nan(n, 1);
strokeWidth = nan(n, 1);
lineLength = nan(n, 1);
pixelSize = nan(n, 1);

% Where the brain surface was marked on each line: how far along it in pixels,
% the image point that lands on, and whether the mark was detected or placed by
% hand. This is what an alignment downstream is done on, so it travels with the
% geometry rather than having to be read back out of the sidecars.
surfaceOffset = nan(n, 1);
surfaceX = nan(n, 1);
surfaceY = nan(n, 1);
surfaceSource = strings(n, 1);

for iRow = 1:n
    R = obj.roiForRow(rows(iRow, :), keys(iRow));
    state(iRow) = R.state;

    if ~R.isValid || ~R.isLine
        continue
    end

    x1(iRow) = R.x1;
    y1(iRow) = R.y1;
    x2(iRow) = R.x2;
    y2(iRow) = R.y2;
    strokeWidth(iRow) = R.strokeWidth;

    % Measured off the endpoints rather than read from the file, because an
    % unsaved drag has no file to read it from and the two have to agree.
    lineLength(iRow) = hypot(R.x2 - R.x1, R.y2 - R.y1);

    surfaceOffset(iRow) = R.surface;
    surfaceSource(iRow) = R.surfaceSource;

    point = HistologyImageBrowser.surfacePoint(R);

    if ~isempty(point)
        surfaceX(iRow) = point(1);
        surfaceY(iRow) = point(2);
    end
end

% NaN wherever the image carries no calibration, so a distance in pixels can
% never be read as one in microns.
calibrated = [C.isCalibrated]';
pixelSize(calibrated) = [C(calibrated).pixelSize]';

G = table(state, x1, y1, x2, y2, strokeWidth, lineLength, ...
    surfaceOffset, surfaceX, surfaceY, surfaceSource, pixelSize, [C.unit]', ...
    VariableNames = ["RoiState", "RoiX1", "RoiY1", "RoiX2", "RoiY2", ...
    "RoiWidth", "RoiLength", "SurfaceOffset", "SurfaceX", "SurfaceY", ...
    "SurfaceSource", "PixelSize", "PixelUnit"]);

end

function P = profile_column(obj, rows, C, keys)
%PROFILE_COLUMN Pack each ROI's measured profile into a single cell.
% An ROI that was never measured gets an empty two-column table rather than an
% empty cell, so VERTCAT over the column works without testing every element
% first and a plotting loop draws nothing instead of erroring.
%
% The channels the values file does not hold are measured from the projection,
% so an export of many sections reads each of their images once.
%
% The distances are labelled with the unit READPROFILE found for the samples
% rather than with the image's, because a values file can have been written
% under another calibration. An empty profile takes the image's.

n = height(rows);

samples = cell(n, 1);
surfaceDistance = nan(n, 1);
channelNote = strings(n, 1);
channelSamples = cell(n, 1);
nChannels = zeros(n, 1);
roiLabel = strings(n, 1);
source = strings(n, 1);
nSamples = zeros(n, 1);

for iRow = 1:n
    D = obj.readProfile(rows(iRow, :), keys(iRow));

    roiLabel(iRow) = D.roiLabel;
    source(iRow) = D.source;

    unit = D.unit;

    if ~D.hasData
        unit = C(iRow).unit;
    end

    surfaceDistance(iRow) = D.surface;

    [channels, channelNote(iRow)] = obj.readChannelProfiles(rows(iRow, :), keys(iRow), D);
    channelSamples{iRow} = channel_table(channels, unit);
    nChannels(iRow) = numel(channels);

    if D.hasData
        samples{iRow} = profile_table(D.distance, D.intensity, unit);
        nSamples(iRow) = numel(D.distance);
        continue
    end

    samples{iRow} = profile_table(zeros(0, 1), zeros(0, 1), unit);
end

P = table(roiLabel, source, nSamples, surfaceDistance, samples, ...
    nChannels, channelNote, channelSamples, ...
    VariableNames = ["ROILabel", "ProfileSource", "NSamples", "SurfaceDistance", ...
    "Profile", "NChannels", "ChannelNote", "ChannelProfiles"]);

end

function T = with_units(T)
%WITH_UNITS Put the unit on every column that is a distance.
% The geometry is in pixels and the profile's distances usually are not, and the
% two stand side by side. PixelSize and SurfaceDistance can differ in unit from
% row to row, so they are given one only when every row that has a value agrees;
% PixelUnit and each profile's own Distance column have it in any case.

names = string(T.Properties.VariableNames);
units = strings(1, numel(names));

units(ismember(names, ["RoiX1", "RoiY1", "RoiX2", "RoiY2", "RoiWidth", "RoiLength", ...
    "SurfaceOffset", "SurfaceX", "SurfaceY"])) = "pixel";

pixelUnit = shared_unit(T.PixelUnit(isfinite(T.PixelSize)));

if pixelUnit ~= ""
    units(names == "PixelSize") = pixelUnit + "/pixel";
end

distanceUnits = strings(height(T), 1);

for iRow = 1:height(T)
    profileUnits = string(T.Profile{iRow}.Properties.VariableUnits);
    distanceUnits(iRow) = profileUnits(1);
end

units(names == "SurfaceDistance") = shared_unit(distanceUnits(isfinite(T.SurfaceDistance)));

T.Properties.VariableUnits = units;

end

function unit = shared_unit(units)
%SHARED_UNIT The one unit in a list, or "" when there are several or none.

unit = "";
units = unique(units);

if isscalar(units)
    unit = units;
end

end

function S = channel_table(channels, unit)
%CHANNEL_TABLE Stack every channel's samples, each row saying which it is of.

parts = cell(numel(channels) + 1, 1);
parts{1} = table(zeros(0, 1), strings(0, 1), zeros(0, 1), zeros(0, 1), ...
    VariableNames = ["Channel", "ChannelName", "Distance", "Intensity"]);

for iChannel = 1:numel(channels)
    T = channels(iChannel);
    n = numel(T.distance);

    parts{iChannel + 1} = table(repmat(T.page, n, 1), repmat(T.name, n, 1), ...
        T.distance, T.intensity, VariableNames = parts{1}.Properties.VariableNames);
end

S = vertcat(parts{:});
S.Properties.VariableUnits = ["", "", string(unit), ""];

end

function S = profile_table(distance, intensity, unit)
%PROFILE_TABLE Build the two-column table one section's profile is packed as.
% The distance axis is in whatever unit the profile was measured in, so the unit
% is recorded on the column instead of being left to be inferred from the
% numbers. It is "unknown" when nothing says what they were measured in.

S = table(double(distance(:)), double(intensity(:)), ...
    VariableNames = ["Distance", "Intensity"]);

S.Properties.VariableUnits = [string(unit), ""];

end
