function [rois, profiles, columns] = profiles_long_table(T)
% profiles_long_table
%   [rois, profiles, columns] = profiles_long_table(T)
%
% Take the table the histology browser exports, with a profile nested in a cell
% of each row, apart into flat tables that a text file can hold.
%
% Nothing is measured, converted or left out here. Every value is the export's
% own, in the export's own type, and one column is new: DistanceFromSurface,
% which is Distance minus SurfaceDistance.
%
% Parameters
%   T: Table as HISTOLOGYIMAGEBROWSER/EXPORTTABLE builds it and
%       ONEXPORTWORKSPACE assigns it, one row per ROI.
%
% Returns
%   rois: The rows of T without its nested columns. An ROI without a profile is
%       still a row.
%   profiles: One row per sample of every channel, ROI by ROI and channel by
%       channel in the order of T: the section's and the ROI's names,
%       SampleIndex (from 1 in each channel), Distance, DistanceUnit,
%       SurfaceDistance and DistanceFromSurface in that same unit (NaN where no
%       surface is marked), Intensity, RoiState and ChannelNote. An ROI without
%       a profile has no row.
%   columns: What the columns of both are: File ("rois" or "profiles"), Column,
%       Unit and Meaning. Unit is "" for a column that has none, and for a
%       distance whose unit is not the same in every row; Meaning then says
%       where the unit of a row stands.
%
% See also HISTOLOGYIMAGEBROWSER/ONEXPORTPROFILES.

arguments
    T table
end

isNested = varfun(@iscell, T, OutputFormat = "uniform");
rois = T(:, ~isNested);
rois.Properties.UserData = [];

[profiles, distanceUnit] = stack_samples(T);

columns = [ ...
    describe("rois", rois, variable_units(rois)); ...
    describe("profiles", profiles, sample_units(profiles, distanceUnit))];

end

function [profiles, sharedUnit] = stack_samples(T)
%STACK_SAMPLES One row per sample, with what names it repeated down the samples.
% SHAREDUNIT is the unit of every distance, "" when they are not all in one.

names = string(T.Properties.VariableNames);
before = ["Stem", "SubjectID", "Hemisphere", "Stain", "AtlasPlate", "ROIKey", "ROIName"];
after = ["RoiState", "ChannelNote"];

% The tracker's columns are missing from a catalog built without them.
before = before(ismember(before, names));
after = after(ismember(after, names));

nRows = height(T);
nSamples = zeros(nRows, 1);
units = strings(nRows, 1);
parts = cell(nRows + 1, 1);

% Gives the stack its columns when no row has a sample.
parts{1} = table(zeros(0, 1), strings(0, 1), zeros(0, 1), zeros(0, 1), ...
    VariableNames = ["Channel", "ChannelName", "Distance", "Intensity"]);

for iRow = 1:nRows
    C = T.ChannelProfiles{iRow};
    nSamples(iRow) = height(C);
    units(iRow) = unit_of(C, "Distance");
    C.Properties.VariableUnits = {};
    parts{iRow + 1} = C(:, parts{1}.Properties.VariableNames);
end

S = vertcat(parts{:});

row = repelem((1:nRows)', nSamples);
row = row(:);

surface = T.SurfaceDistance(row);
surface = surface(:);
unit = units(row);

profiles = [ ...
    T(row, before), ...
    S(:, ["Channel", "ChannelName"]), ...
    table(sample_index(row, S.Channel), S.Distance, unit(:), surface, S.Distance - surface, ...
        VariableNames = ["SampleIndex", "Distance", "DistanceUnit", ...
        "SurfaceDistance", "DistanceFromSurface"]), ...
    S(:, "Intensity"), ...
    T(row, after)];

profiles.Properties.UserData = [];
profiles.Properties.Description = '';

sharedUnit = "";
used = unique(units(nSamples > 0));

if isscalar(used)
    sharedUnit = used;
end

end

function index = sample_index(row, channel)
%SAMPLE_INDEX Number the samples from 1 within each channel of each ROI.

index = zeros(numel(row), 1);

if isempty(row)
    return
end

isFirst = [true; diff(row) ~= 0 | diff(channel) ~= 0];
position = (1:numel(row))';
starts = position(isFirst);
start = starts(cumsum(isFirst));

index = position - start(:) + 1;

end

function unit = unit_of(T, name)
%UNIT_OF The unit on one column of a table, "" when it has none.

units = variable_units(T);
unit = units(string(T.Properties.VariableNames) == name);

end

function units = variable_units(T)
%VARIABLE_UNITS The unit of every column, "" for one without.

units = string(T.Properties.VariableUnits);

if isempty(units)
    units = strings(1, width(T));
end

end

function units = sample_units(profiles, distanceUnit)
%SAMPLE_UNITS The units of the long table: every distance in it is in one unit.

names = string(profiles.Properties.VariableNames);
units = strings(1, numel(names));
units(ismember(names, ["Distance", "SurfaceDistance", "DistanceFromSurface"])) = distanceUnit;

end

function D = describe(file, T, units)
%DESCRIBE One row per column of a table: its name, its unit, and what it is.

names = string(T.Properties.VariableNames)';
known = meanings();
meaning = strings(numel(names), 1);

for iName = 1:numel(names)
    match = known(:, 1) == names(iName) | known(:, 1) == file + "." + names(iName);

    if any(match)
        meaning(iName) = known(find(match, 1), 2);
    end
end

D = table(repmat(file, numel(names), 1), names, reshape(units, [], 1), meaning, ...
    VariableNames = ["File", "Column", "Unit", "Meaning"]);

end

function M = meanings()
%MEANINGS What each exported column is. A column that is not the same thing in
% both files is listed under its file's name.

M = [ ...
    "Stem", "Section: the image filename without its rendition"; ...
    "SubjectID", "Subject, from the filename"; ...
    "SampleID", "Sample, from the filename"; ...
    "SectionID", "Section on the slide, from the filename"; ...
    "Hemisphere", "Hemisphere, from the filename"; ...
    "Stain", "Stain label, from the filename"; ...
    "ZPlane", "Z plane, from the filename"; ...
    "DateCode", "Imaging date code, from the filename"; ...
    "ImageNumber", "Image number, from the filename"; ...
    "Protocol", "Protocol, from the filename"; ...
    "Series", "Series, from the filename"; ...
    "NameParsed", "1 when the filename follows the naming convention"; ...
    "ROIKey", "ROI of the section, as its files are named; group on this"; ...
    "ROIName", "What the browser calls that ROI"; ...
    "Folder", "Folder of the section"; ...
    "Variant", "Rendition of ImagePath"; ...
    "ImagePath", "Image that was on screen"; ...
    "MeasuredImagePath", "Image the coordinates, calibration and profiles belong to"; ...
    "RoiPath", "Line file of this ROI"; ...
    "ValuesPath", "Values file of this ROI, which holds channel 1"; ...
    "NProfiles", "Values files of the whole section"; ...
    "Status", "What the section has: images, ROIs, profiles"; ...
    "InTracker", "1 when the section tracker has a row for the section"; ...
    "AtlasPlate", "Atlas plate, from the tracker"; ...
    "Content", "Content, from the tracker"; ...
    "Slide", "Slide, from the tracker"; ...
    "SliceID", "Slice, from the tracker"; ...
    "ImageDate", "Imaging date, from the tracker"; ...
    "LaserPower", "Laser power, from the tracker"; ...
    "ProcessingID", "Processing batch, from the tracker"; ...
    "Notes", "Notes, from the tracker"; ...
    "RoiState", "none: no line. file, clean or saved: the line on disk. new or dirty: a line not saved yet, exported as it was on screen"; ...
    "RoiX1", "Line start, column (1 is the first)"; ...
    "RoiY1", "Line start, row (1 is the first)"; ...
    "RoiX2", "Line end, column"; ...
    "RoiY2", "Line end, row"; ...
    "RoiWidth", "Width of the sampling band"; ...
    "RoiLength", "Length of the line"; ...
    "SurfaceOffset", "Brain surface mark, along the line from its start; NaN when not marked"; ...
    "SurfaceX", "Brain surface mark, column"; ...
    "SurfaceY", "Brain surface mark, row"; ...
    "SurfaceSource", "How the surface was marked"; ...
    "PixelSize", "Size of a pixel, in PixelUnit; NaN for an uncalibrated image"; ...
    "PixelUnit", "Unit of the image's calibration"; ...
    "ROILabel", "What the profile's ROI is called"; ...
    "ProfileSource", "Where channel 1 was read from"; ...
    "NSamples", "Samples in the profile of one channel; 0 when not measured"; ...
    "rois.SurfaceDistance", "Brain surface mark on the profile's distance axis, in the unit the profiles file gives as this ROI's DistanceUnit; NaN when not marked"; ...
    "NChannels", "Channels with a profile"; ...
    "ChannelNote", "Why other channels are missing, or may be of another line than channel 1; empty when nothing is"; ...
    "Channel", "Channel number in the image"; ...
    "ChannelName", "Channel, after its stain where that is known"; ...
    "SampleIndex", "Sample along the line, from 1 in each channel"; ...
    "Distance", "Distance from the line's start, in DistanceUnit"; ...
    "DistanceUnit", "Unit of the three distances of this row; unknown when the values file does not fit the image's calibration"; ...
    "profiles.SurfaceDistance", "Brain surface mark on the same axis, in DistanceUnit; NaN when not marked"; ...
    "DistanceFromSurface", "Distance minus SurfaceDistance, in DistanceUnit; NaN when not marked"; ...
    "Intensity", "Mean gray level across the band, as measured: not normalized"];

end
