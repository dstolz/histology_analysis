function [channels, note] = readChannelProfiles(obj, row, key, P)
%READCHANNELPROFILES Return the profile of every channel under one line ROI.
%
% The values files hold channel 1 alone: it is what the Fiji line-measure
% macro profiles and what the ECM analysis reads, so that profile is taken
% from READPROFILE exactly as it is on file. Every other channel is measured
% here, under the same line and band, from the same projection, which is what
% MEASURE_LINE_PROFILE does for channel 1 when a line is saved. Nothing is
% written to disk.
%
% An ROI whose files are of another rendition of a section that has a projection,
% the mid plane for example, has channel 1 alone: its profile is not one of the
% projection, so the projection's other channels do not belong beside it.
%
% The other channels are put on channel 1's own distance axis, by the fraction
% of the line each sample sits at. All of them cross the same line, so that is
% exact, and it holds whichever calibration the values file was written with.
% The brain surface mark of channel 1 is therefore theirs as well.
%
% That needs the values file to have been measured under the line now on disk,
% and a line moved in Fiji keeps its old values file. A values file with another
% number of samples than the line has pixels is of another line, so the other
% channels are left out. A .roi file that is only newer than its values file may
% have been copied rather than moved, so that is reported and nothing left out.
%
% An unsaved line is measured where it is on screen, because ROIFORROW and
% READPROFILE both give the unsaved geometry its due. Measurements are kept per
% image and line, so redrawing the plot reads nothing, and the pages of the
% last section read are kept too, so dragging its line does not reread them.
% An image is known by MEASUREKEY, so one exported again is measured again.
%
% Parameters
%   row: One catalog row.
%   key: Which of the section's ROIs to read.
%   P: READPROFILE of that ROI, when the caller already has it.
%
% Returns
%   channels: Struct array with fields page, name, distance, and intensity,
%       channel 1 first. Empty when the ROI has no profile.
%   note: Why the other channels are missing, or, when they are not, why they
%       may not be of the same line as channel 1. "" when there is nothing to
%       say. An image with a single channel is missing nothing.
%
% See also READPROFILE, MEASURE_LINE_PROFILE, MEASUREIMAGEPATH, CHANNELNAMES.

arguments
    obj
    row table
    key (1,1) string = obj.activeRoiKey(row)
    P (1,1) struct = obj.readProfile(row, key)
end

channels = struct(page = {}, name = {}, distance = {}, intensity = {});
note = "";

if ~P.hasData
    return
end

[others, note] = measure_others(obj, row, key, numel(P.intensity));

names = HistologyImageBrowser.channelNames(row.Stain, numel(others) + 1);

channels(1) = struct(page = 1, name = names(1), ...
    distance = double(P.distance(:)), intensity = double(P.intensity(:)));

for iOther = 1:numel(others)
    y = others{iOther};

    channels(end + 1) = struct(page = iOther + 1, name = names(iOther + 1), ...
        distance = linspace(P.distance(1), P.distance(end), numel(y))', ...
        intensity = y); %#ok<AGROW>
end

end

function [others, note] = measure_others(obj, row, key, nSamples)
%MEASURE_OTHERS Mean intensity along the line in channel 2 and up, one cell each.
% NSAMPLES is how many samples channel 1 has.

others = {};
note = "";

imagePath = obj.measureImagePath(row, key);

if imagePath == ""
    note = "no image to measure: the one this ROI's files are named for is not there";
    return
end

projPath = string(row.ProjPath);

if projPath ~= "" && imagePath ~= projPath && isfile(projPath)
    [~, name, ext] = fileparts(imagePath);
    note = "the profile is of " + name + ext + ", not of the projection, so the other channels " ...
        + "are not measured";
    return
end

R = obj.roiForRow(row, key);

if ~R.isValid || ~R.isLine
    note = "no line to measure along";
    return
end

% One sample per pixel of line, both ends included, as MEASURE_LINE_PROFILE
% takes them. Fiji's own count can differ by a sample or two.
nExpected = max(2, round(hypot(R.x2 - R.x1, R.y2 - R.y1)) + 1);

if abs(nSamples - nExpected) > 2
    note = "the line and the values file disagree; re-save the ROI to measure both under one line";
    return
end

lineNote = newer_line_note(obj, row, key);

imageKey = HistologyImageBrowser.measureKey(imagePath);
cacheKey = char(imageKey + sprintf("|%.8g", R.x1, R.y1, R.x2, R.y2, R.strokeWidth));

if isKey(obj.ChannelProfileCache, cacheKey)
    others = obj.ChannelProfileCache(cacheKey);
    note = channels_note(others, lineNote);
    return
end

try
    pages = other_pages(obj, imagePath, imageKey);
catch ME
    note = string(ME.message);
    return
end

measured = cell(1, numel(pages));

for iPage = 1:numel(pages)
    M = measure_line_profile(pages{iPage}, R);

    if ~M.hasData
        note = M.message;
        return
    end

    measured{iPage} = M.intensity;
end

others = measured;
obj.ChannelProfileCache(cacheKey) = others;
note = channels_note(others, lineNote);

end

function note = channels_note(others, lineNote)
%CHANNELS_NOTE The remark on the line, for an image that has other channels.
% With channel 1 alone there is nothing measured under the newer line.

note = "";

if ~isempty(others)
    note = lineNote;
end

end

function note = newer_line_note(obj, row, key)
%NEWER_LINE_NOTE Remark on a .roi file written well after its values file.
% The line-measure macro and a save in this browser write the two within
% seconds of each other, so a minute apart is two separate pieces of work. An
% unsaved profile was measured under the line on screen and has no file to be
% older than.

note = "";

if obj.isEditingRoi(row, key) && isfield(obj.RoiPreview, "hasData") && obj.RoiPreview.hasData
    return
end

entry = obj.roiEntry(row, key);

if entry.roiPath == "" || entry.valuesPath == ""
    return
end

roiFile = dir(entry.roiPath);
valuesFile = dir(entry.valuesPath);

if ~isscalar(roiFile) || ~isscalar(valuesFile)
    return
end

minutesLater = (roiFile.datenum - valuesFile.datenum) * 24 * 60;

if minutesLater > 1
    note = "the .roi file is newer than the values file; if the line was moved, " ...
        + "re-save the ROI to measure every channel under one line";
end

end

function pages = other_pages(obj, imagePath, imageKey)
%OTHER_PAGES Full resolution pixels of every page after the first.
% Only the last section's are kept: a page is tens of megabytes, and the one
% case that measures the same pages again is a line being moved over them. They
% are kept under IMAGEKEY, which names the file's size and time with its path.

if obj.ChannelPagesPath == imageKey
    pages = obj.ChannelPages;
    return
end

pages = {};
[~, name, ext] = fileparts(imagePath);

if lower(string(ext)) == ".czi"
    error("HistologyImageBrowser:rawChannels", ...
        "the other channels of a raw .czi are not measured; export its projection");
end

if ismember(lower(string(ext)), [".tif", ".tiff"])
    nPages = numel(imfinfo(imagePath));
    pages = cell(1, nPages - 1);

    if nPages > 1
        obj.setBusy("Measuring every channel of %s ...", name + ext);
    end

    for iPage = 2:nPages
        pages{iPage - 1} = imread(imagePath, iPage);
    end
end

obj.ChannelPages = pages;
obj.ChannelPagesPath = imageKey;

end
