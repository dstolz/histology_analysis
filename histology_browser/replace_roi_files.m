function backups = replace_roi_files(targets, finished, options)
% replace_roi_files
%   backups = replace_roi_files(targets, finished)
%
% Replace or remove the files of a line ROI as a unit: either all of them
% change or none does. WRITE_ROI_SET, Remove ROI and Undo Last Save change
% files through here and no other way.
%
% The version of each file that is there is first copied to a .roi_backup
% folder beside it, as <file name>.<yyyymmddTHHMMSS>.bak, with one time for the
% files of one call. No file is replaced or removed before its copy has been
% read back and found the same. When a step fails, the files already changed
% are put back from those copies and the error is raised.
%
% BUILD_HISTOLOGY_IMAGE_CATALOG and COMBINE_VALUES_CSV look for names that end
% in .roi, values.csv or an image extension, so neither lists a .bak file.
%
% Parameters
%   targets: Files to change.
%   finished: For each target, the complete file to move into its place, or ""
%       to remove the target.
%   options.moveFcn: Moves a file, called like MOVEFILE with (source,
%       destination, "f"). A file being removed is moved aside with it and then
%       deleted. For tests.
%
% Returns
%   backups: For each target the copy made of it, "" when it was not there.
%
% Errors
%   write_roi_set:NotWritable, :NoBackup, and :CannotReplace, after which the
%   files are as they were, and write_roi_set:NotRestored when not every file
%   could be put back; that message names the copies.
%
% See also WRITE_ROI_SET, READ_FILE_BYTES.

arguments
    targets (:,1) string
    finished (:,1) string
    options.moveFcn (1,1) function_handle = @movefile
end

existed = isfile(targets);
removes = finished == "";
parked = targets + ".removed";
moved = false(size(targets));

check_writable(targets(existed));

backups = back_up(targets, existed);
dropParked = onCleanup(@() remove_files(parked(removes)));

try
    for iFile = 1:numel(targets)
        if removes(iFile)
            if ~existed(iFile)
                continue
            end

            [ok, message] = options.moveFcn(targets(iFile), parked(iFile), "f");

            if ~ok || isfile(targets(iFile))
                error("write_roi_set:CannotReplace", "Could not remove %s: %s", ...
                    targets(iFile), string(message));
            end
        else
            [ok, message] = options.moveFcn(finished(iFile), targets(iFile), "f");

            if ~ok
                error("write_roi_set:CannotReplace", "Could not write %s: %s", ...
                    targets(iFile), string(message));
            end
        end

        moved(iFile) = true;
    end
catch ME
    put_back(targets, backups, moved, ME);
    rethrow(ME);
end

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

% A second change within the same second takes the next one, so it cannot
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
%PUT_BACK Undo what had been changed when a step failed.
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
        "%s What had been changed was put back except for: %s.", string(cause.message), join(lost, "; "));
end

end

function tf = same_bytes(a, b)
%SAME_BYTES True when two files can both be read and hold the same bytes.

[bytesA, okA] = read_file_bytes(a);
[bytesB, okB] = read_file_bytes(b);
tf = okA && okB && isequal(bytesA, bytesB);

end

function remove_files(files)
%REMOVE_FILES Delete those of these files that are there.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end
