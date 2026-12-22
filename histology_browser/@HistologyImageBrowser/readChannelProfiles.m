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
% The other channels are put on channel 1's own distance axis, by the fraction
% of the line each sample sits at. All of them cross the same line, so that is
% exact, and it holds whichever calibration the values file was written with.
% The brain surface mark of channel 1 is therefore theirs as well.
%
% An unsaved line is measured where it is on screen, because ROIFORROW and
% READPROFILE both give the unsaved geometry its due. Measurements are kept per
% image and line, so redrawing the plot reads nothing, and the pages of the
% last section read are kept too, so dragging its line does not reread them.
%
% Parameters
%   row: One catalog row.
%   key: Which of the section's ROIs to read.
%   P: READPROFILE of that ROI, when the caller already has it.
%
% Returns
%   channels: Struct array with fields page, name, distance, and intensity,
%       channel 1 first. Empty when the ROI has no profile.
%   note: Why the other channels are missing, or "" when none are. An image
%       with a single channel is missing nothing.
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

[others, note] = measure_others(obj, row, key);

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

function [others, note] = measure_others(obj, row, key)
%MEASURE_OTHERS Mean intensity along the line in channel 2 and up, one cell each.

others = {};
note = "";

imagePath = obj.measureImagePath(row);

if imagePath == ""
    note = "no image to measure";
    return
end

R = obj.roiForRow(row, key);

if ~R.isValid || ~R.isLine
    note = "no line to measure along";
    return
end

cacheKey = char(imagePath + sprintf("|%.8g", R.x1, R.y1, R.x2, R.y2, R.strokeWidth));

if isKey(obj.ChannelProfileCache, cacheKey)
    others = obj.ChannelProfileCache(cacheKey);
    return
end

try
    pages = other_pages(obj, imagePath);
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

end

function pages = other_pages(obj, imagePath)
%OTHER_PAGES Full resolution pixels of every page after the first.
% Only the last section's are kept: a page is tens of megabytes, and the one
% case that measures the same pages again is a line being moved over them.

if obj.ChannelPagesPath == imagePath
    pages = obj.ChannelPages;
    return
end

pages = {};
[~, name, ext] = fileparts(imagePath);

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
obj.ChannelPagesPath = imagePath;

end
