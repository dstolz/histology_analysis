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
% A table that carries what its files were when it was exported
% (T.Properties.UserData.InputSnapshot, histdb.fingerprint) is answered from
% that, in its order, and the disk is not asked: a file that has gone since is
% still named, and one that appeared since (a surface marked later) is not.
% Files that only rows since taken out of the table name are left out. Rows
% that name no file of the snapshot are of another table, joined to this one:
% their files are found as above.
%
% KINDS says of each path what a run records it as (histdb.Run's Kind):
% "projection_image" for a measured image, "histology_section_files" for the
% others. An image is large: record it with Hash = false.
%
% See also HISTDB.SAVETRACKED, HISTDB.FINGERPRINT, ONEXPORTWORKSPACE.

arguments
    T table
end

F = carriedSnapshot(T);
if isstruct(F)
    [paths, kinds] = asExported(T, F);
    return
end

[files, images] = namedFiles(T);
files = thereOnce(files);
images = thereOnce(images);
images = images(~ismember(images, files));
kinds = [repmat("histology_section_files", numel(files), 1); repmat("projection_image", numel(images), 1)];
paths = [files; images];

end

function F = carriedSnapshot(T)
%CARRIEDSNAPSHOT The fingerprints the table T carries, [] when it has none.
F = [];
carried = T.Properties.UserData;
if ~(isstruct(carried) && isscalar(carried) && isfield(carried, "InputSnapshot")); return; end
if isstruct(carried.InputSnapshot) && all(isfield(carried.InputSnapshot, ["path", "bytes", "mtime", "sha256"]))
    F = carried.InputSnapshot;
end
end

function [paths, kinds] = asExported(T, F)
%ASEXPORTED The files of the fingerprints F that the rows of T were read from, and those of rows F knows nothing of.
paths = reshape(string({F.path}), [], 1);
kinds = strings(numel(paths), 1);
if isfield(F, "kind"); kinds = reshape(string({F.kind}), [], 1); end
if isempty(paths)
    paths = strings(0, 1);
    kinds = strings(0, 1);
    return
end

[~, images] = namedFiles(T);
unsaid = kinds == "";
isImage = ismember(paths, absoluteOnce(images));
kinds(unsaid & isImage) = "projection_image";
kinds(unsaid & ~isImage) = "histology_section_files";

columns = ["ValuesPaths", "RoiPath", "MeasuredImagePath"];
if ~all(ismember(columns, string(T.Properties.VariableNames)))
    return   % the rows no longer say what they were read from: every file is kept
end

used = false(numel(paths), 1);
unknown = false(height(T), 1);
N = T(:, columns);
N.Properties.UserData = [];
for k = 1:height(N)
    [files, images] = namedFiles(N(k, :));
    named = absoluteOnce([files; images]);
    mine = ismember(paths, named);
    used = used | mine;
    unknown(k) = ~isempty(named) && ~any(mine);
end
paths = paths(used);
kinds = kinds(used);

if any(unknown)
    [others, otherKinds] = histdb.tableInputs(N(unknown, :));
    added = ~ismember(others, paths);
    paths = [paths; others(added)];
    kinds = [kinds; otherKinds(added)];
end
end

function [paths, images] = namedFiles(T)
%NAMEDFILES The paths the rows of T name, there or not: values, ROI and surface files, and measured images.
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
end

function p = absoluteOnce(p)
%ABSOLUTEONCE The paths P that are not empty, absolute as a fingerprint has them, each once.
p = p(~ismissing(p) & strlength(p) > 0);
for k = 1:numel(p)
    p(k) = absolutePath(p(k));
end
p = unique(p, "stable");
end

function p = thereOnce(p)
%THEREONCE The paths P that name a file, each once.
p = p(~ismissing(p) & strlength(p) > 0);
p = unique(p, "stable");
p = p(arrayfun(@isfile, p));
end
