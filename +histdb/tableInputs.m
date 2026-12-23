function [paths, kinds] = tableInputs(T)
%HISTDB.TABLEINPUTS The files a sections table's rows were read from: values, ROI and surface files, and measured images.
%   paths = histdb.tableInputs(T)
%   [paths, kinds] = histdb.tableInputs(T)
%
% A table the histology browser exported (onExportWorkspace) has one row per
% ROI and names, per row, the files the row was made from:
%   ValuesPaths        the values files of its section's profiles
%   RoiPath            the row's own .roi file; the brain surface marked on
%                      that ROI is in the file surface_mark_path names, beside it
%                      (a table exported before rows had their own names the
%                      section's first ROI on each of its rows)
%   MeasuredImagePath  the image the row's coordinates, calibration and
%                      channel profiles were measured in (a table exported
%                      before the browser had this column has none)
% Paths that are "" or do not exist are left out. The order is values, ROI,
% surface, images, each in the table's order, without repeats.
%
% KINDS says of each path what a run records it as (histdb.Run's Kind):
% "projection_image" for a measured image, "histology_section_files" for the
% others. An image is large: record it with Hash = false.
%
% See also HISTDB.SAVETRACKED, HISTDB.FINGERPRINT, ONEXPORTWORKSPACE.

arguments
    T table
end

paths = strings(0, 1);
names = string(T.Properties.VariableNames);

if ismember("ValuesPaths", names)
    v = T.ValuesPaths;
    if iscell(v)
        for k = 1:numel(v)
            paths = [paths; reshape(string(v{k}), [], 1)]; %#ok<AGROW>
        end
    else
        paths = [paths; reshape(string(v), [], 1)];
    end
end

if ismember("RoiPath", names)
    roi = reshape(string(T.RoiPath), [], 1);
    paths = [paths; roi];
    for k = 1:numel(roi)
        if strlength(roi(k)) == 0 || ismissing(roi(k)); continue; end
        try
            paths(end + 1, 1) = string(surface_mark_path(roi(k))); %#ok<AGROW>
        catch
        end
    end
end

images = strings(0, 1);
if ismember("MeasuredImagePath", names)
    images = reshape(string(T.MeasuredImagePath), [], 1);
end

paths = thereOnce(paths);
images = thereOnce(images);
images = images(~ismember(images, paths));
kinds = [repmat("histology_section_files", numel(paths), 1); repmat("projection_image", numel(images), 1)];
paths = [paths; images];

end

function p = thereOnce(p)
%THEREONCE The paths P that name a file, each once.
p = p(~ismissing(p) & strlength(p) > 0);
p = unique(p, "stable");
p = p(arrayfun(@isfile, p));
end
