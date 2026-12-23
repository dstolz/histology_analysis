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
% moved into place only once all of it is complete. REPLACE_ROI_FILES does the
% moving: it keeps a copy of every version it replaces or removes in .roi_backup
% beside the files, as <file name>.<yyyymmddTHHMMSS>.bak, and when a step fails
% it puts the files already changed back and raises the error.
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
%   options.surfaceOnly: Write or remove the sidecar alone. The .roi and values
%       files are not touched and profile is not used.
%   options.moveFcn: Moves a finished file into place, called like MOVEFILE
%       with (source, destination, "f"). For tests.
%
% Returns
%   info: Struct with fields surfacePath, surfaceWritten, surfaceOffset,
%      surfaceRemoved, surfaceKept (a sidecar was there and was left alone),
%      backups, the copies made, and files, one element for each of the .roi,
%      the values file and the sidecar with fields path, changed (by this
%      save), backup (the version before, "" when there was none), there, and
%      bytes (what it holds now).
%
% Errors
%   write_roi_set:NotRestored when a failed save could not put every file
%   back; the message names the copies. After any other error the files are as
%   they were.
%
% See also REPLACE_ROI_FILES, WRITE_IMAGEJ_ROI, WRITE_VALUES_CSV,
% WRITE_SURFACE_MARK.

arguments
    paths (1,1) struct
    geometry (1,1) struct
    profile (1,1) struct
    options.name (1,1) string = ""
    options.removeSurface (1,1) logical = false
    options.surfaceOnly (1,1) logical = false
    options.moveFcn (1,1) function_handle = @movefile
end

surfacePath = string(surface_mark_path(paths.roiPath));
targets = [string(paths.roiPath); string(paths.valuesPath); surfacePath];
partial = targets + ".partial";

existed = isfile(targets);

dropPartial = onCleanup(@() remove_files(partial));

if ~options.surfaceOnly
    write_imagej_roi(partial(1), geometry, template = paths.template, name = options.name);
    write_values_csv(partial(2), profile.distance, profile.intensity);
end

mark = write_surface_mark(partial(3), geometry);

writes = [~options.surfaceOnly; ~options.surfaceOnly; mark.written];
removes = [false; false; existed(3) && ~mark.written && options.removeSurface];
changes = writes | removes;

finished = partial;
finished(removes) = "";

backups = strings(3, 1);

if any(changes)
    backups(changes) = replace_roi_files(targets(changes), finished(changes), ...
        moveFcn = options.moveFcn);
end

info = struct( ...
    "surfacePath", surfacePath, ...
    "surfaceWritten", mark.written, ...
    "surfaceOffset", mark.offset, ...
    "surfaceRemoved", removes(3), ...
    "surfaceKept", existed(3) && ~changes(3), ...
    "backups", backups(backups ~= ""), ...
    "files", file_states(targets, changes, backups));

end

function files = file_states(targets, changes, backups)
%FILE_STATES What each file of the set holds now, and where its version before is.

files = struct("path", {}, "changed", {}, "backup", {}, "there", {}, "bytes", {});

for iFile = 1:numel(targets)
    files(iFile).path = targets(iFile);
    files(iFile).changed = changes(iFile);
    files(iFile).backup = backups(iFile);
    files(iFile).there = isfile(targets(iFile));
    files(iFile).bytes = read_file_bytes(targets(iFile));
end

end

function remove_files(files)
%REMOVE_FILES Delete those of these files that are there.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end
