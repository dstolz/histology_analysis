function info = write_roi_set(paths, geometry, profile, options)
% write_roi_set
%   info = write_roi_set(paths, geometry, profile)
%   info = write_roi_set(paths, geometry, profile, name = "ACx", removeSurface = true)
%
% Write the files of one line ROI as a unit: the .roi file, the values file
% measured under it, and the brain surface sidecar. The three describe one
% line, so either all of them change or none does.
%
% Everything is written to a temporary file beside its destination first, and
% moved into place only once all of it is complete. The versions about to be
% replaced or removed are copied to a .roi_backup folder beside them before
% that, as <file name>.<yyyymmddTHHMMSS>.bak, with one time for the files of
% one save. When a step fails, the files already changed are put back from
% those copies and the error is raised.
%
% BUILD_HISTOLOGY_IMAGE_CATALOG and COMBINE_VALUES_CSV look for names that end
% in .roi, values.csv or an image extension, so neither lists a .bak or a
% .partial file.
%
% Parameters
%   paths: Struct with fields roiPath, valuesPath, and template, the .roi file
%       to keep the unmanaged fields of ("" for none).
%   geometry: Struct with x1, y1, x2, y2, strokeWidth and surface, as the
%       browser's ROI edit carries it.
%   profile: Struct with distance and intensity, from MEASURE_LINE_PROFILE.
%   options.name: ROI name to store in the .roi file.
%   options.removeSurface: Remove the sidecar when the geometry has no surface.
%       Off by default, which leaves a sidecar there is as it is.
%   options.moveFcn: Moves a finished file into place, called like MOVEFILE
%       with (source, destination, "f"). For tests.
%
% Returns
%   info: Struct with fields surfacePath, surfaceWritten, surfaceOffset,
%      surfaceRemoved, surfaceKept (a sidecar was there and was left alone),
%      and backups, the copies made.
%
% Errors
%   write_roi_set:NotRestored when a failed save could not put every file
%   back; the message names the copies. After any other error the files are as
%   they were.
%
% See also WRITE_IMAGEJ_ROI, WRITE_VALUES_CSV, WRITE_SURFACE_MARK.

arguments
    paths (1,1) struct
    geometry (1,1) struct
    profile (1,1) struct
    options.name (1,1) string = ""
    options.removeSurface (1,1) logical = false
    options.moveFcn (1,1) function_handle = @movefile
end

surfacePath = string(surface_mark_path(paths.roiPath));
targets = [string(paths.roiPath); string(paths.valuesPath); surfacePath];
partial = targets + ".partial";

existed = isfile(targets);

% Asked before anything is written, so a file open in Excel stops the save
% while there is still nothing to undo.
check_writable(targets(existed));

dropPartial = onCleanup(@() remove_files(partial));

write_imagej_roi(partial(1), geometry, template = paths.template, name = options.name);
write_values_csv(partial(2), profile.distance, profile.intensity);
mark = write_surface_mark(partial(3), geometry);

writes = [true; true; mark.written];
removes = [false; false; existed(3) && ~mark.written && options.removeSurface];
moved = false(3, 1);

backups = back_up(targets, existed & (writes | removes));

try
    for iFile = 1:3
        if writes(iFile)
            [ok, message] = options.moveFcn(partial(iFile), targets(iFile), "f");

            if ~ok
                error("write_roi_set:CannotReplace", "Could not write %s: %s", ...
                    targets(iFile), string(message));
            end

            moved(iFile) = true;
        elseif removes(iFile)
            delete(targets(iFile));

            if isfile(targets(iFile))
                error("write_roi_set:CannotReplace", "Could not remove %s.", targets(iFile));
            end
        end
    end
catch ME
    put_back(targets, backups, moved, ME);
    rethrow(ME);
end

info = struct( ...
    "surfacePath", surfacePath, ...
    "surfaceWritten", mark.written, ...
    "surfaceOffset", mark.offset, ...
    "surfaceRemoved", removes(3), ...
    "surfaceKept", existed(3) && ~writes(3) && ~removes(3), ...
    "backups", backups(backups ~= ""));

end

function check_writable(files)
%CHECK_WRITABLE Raise an error for a file that cannot be written to.
% Opened for update, which changes nothing in it.

for iFile = 1:numel(files)
    fid = fopen(files(iFile), "r+");

    if fid < 0
        error("write_roi_set:NotWritable", ...
            "%s cannot be written to. It may be open in another program, or read-only.", ...
            files(iFile));
    end

    fclose(fid);
end

end

function backups = back_up(targets, wanted)
%BACK_UP Copy the marked files into .roi_backup; "" for the others.

backups = strings(size(targets));

if ~any(wanted)
    return
end

% A second save within the same second takes the next one, so it cannot
% replace the copies of the first.
moment = datetime("now", Format = "yyyyMMdd'T'HHmmss");
candidates = backup_paths(targets, moment);

while any(isfile(candidates))
    moment = moment + seconds(1);
    candidates = backup_paths(targets, moment);
end

for iFile = reshape(find(wanted), 1, [])
    folder = fileparts(candidates(iFile));

    if ~isfolder(folder)
        [~, ~] = mkdir(folder);
    end

    [ok, message] = copyfile(targets(iFile), candidates(iFile));

    if ~ok || ~same_bytes(targets(iFile), candidates(iFile))
        error("write_roi_set:NoBackup", ...
            "Could not back up %s, so nothing was changed. %s", ...
            targets(iFile), string(message));
    end

    backups(iFile) = candidates(iFile);
end

end

function candidates = backup_paths(targets, moment)
%BACKUP_PATHS Name the copy each file would get at one time.

candidates = strings(size(targets));

for iFile = 1:numel(targets)
    [folder, base, ext] = fileparts(targets(iFile));
    candidates(iFile) = fullfile(folder, ".roi_backup", ...
        base + ext + "." + string(moment) + ".bak");
end

end

function put_back(targets, backups, moved, cause)
%PUT_BACK Undo what a failed save had changed.
% A file that still holds its old bytes is not touched: it may be the one that
% could not be written.

lost = strings(0, 1);

for iFile = 1:numel(targets)
    if backups(iFile) == ""
        if moved(iFile)
            remove_files(targets(iFile));

            if isfile(targets(iFile))
                lost(end + 1, 1) = targets(iFile) + " (new; remove it)"; %#ok<AGROW>
            end
        end

        continue
    end

    if same_bytes(targets(iFile), backups(iFile))
        continue
    end

    [~, ~] = copyfile(backups(iFile), targets(iFile), "f");

    if ~same_bytes(targets(iFile), backups(iFile))
        lost(end + 1, 1) = targets(iFile) + " (its copy is " + backups(iFile) + ")"; %#ok<AGROW>
    end
end

if ~isempty(lost)
    error("write_roi_set:NotRestored", ...
        "%s The save was undone except for: %s.", string(cause.message), join(lost, "; "));
end

end

function tf = same_bytes(a, b)
%SAME_BYTES True when two files can both be read and hold the same bytes.

[bytesA, okA] = read_bytes(a);
[bytesB, okB] = read_bytes(b);
tf = okA && okB && isequal(bytesA, bytesB);

end

function [bytes, ok] = read_bytes(file)
%READ_BYTES A file's contents, and whether it could be read.

bytes = zeros(0, 1, "uint8");
ok = false;

fid = fopen(file, "r");

if fid < 0
    return
end

bytes = fread(fid, inf, "*uint8");
fclose(fid);
ok = true;

end

function remove_files(files)
%REMOVE_FILES Delete those of these files that are there.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end
