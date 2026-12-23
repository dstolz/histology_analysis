function onUndoLastSave(obj)
%ONUNDOLASTSAVE Put an ROI's files back as they were before the last save.
% One level: the last save made since the dataset was loaded. The .roi, the
% values file and the surface mark come back from the copies that save made in
% .roi_backup, and a file it created is taken out again. What the undo replaces
% or takes out is copied to .roi_backup first, like any overwrite.
%
% It refuses when any of the three files is not, byte for byte, what that save
% left. The line may have been redrawn in Fiji since, and an older version put
% over it would lose that work.
%
% Each undo keeps its provenance (histdb.Run, "histology_analysis/roi_undo"):
% the copies read, the files written back, and the files removed.
%
% See also ONSAVEROIEDITS, REPLACE_ROI_FILES, FORGETROIFILES.

if obj.RoiPlacing
    obj.setWarning("Finish or cancel (Esc) the line or point being placed before undoing a save.");
    return
end

if ~isfield(obj.Data, "lastRoiSave")
    obj.setWarning("There is no ROI save to undo. Only the last save since the data was loaded " ...
        + "can be undone; earlier versions are in .roi_backup beside the files.");
    return
end

if obj.RoiEditStem ~= "" && obj.RoiEditDirty
    obj.setWarning("ROI %s of %s has unsaved changes. Revert them (Ctrl+Z) before undoing " ...
        + "the last save.", obj.roiName(obj.RoiEditKey), obj.RoiEditStem);
    return
end

last = obj.Data.lastRoiSave;
stem = last.stem;
key = last.key;
name = obj.roiName(key);

different = changed_since(last.files);

if ~isempty(different)
    obj.setWarning("The last save of ROI %s of %s was not undone: %s changed on disk since. " ...
        + "The versions before it are in .roi_backup.", name, stem, ...
        join(filename(different), ", "));
    return
end

files = last.files([last.files.changed]);
targets = reshape([files.path], [], 1);
copies = reshape([files.backup], [], 1);
hasCopy = copies ~= "";

if ~all(isfile(copies(hasCopy)))
    obj.setWarning("The last save of ROI %s of %s was not undone: its copies are no longer in " ...
        + ".roi_backup.", name, stem);
    return
end

obj.setBusy("Undoing the last save of ROI %s of %s ...", name, stem);

run = histdb.Run("histology_analysis/roi_undo", ...
    SubjectId = section_subject(obj.Catalog(find(string(obj.Catalog.Stem) == stem, 1), :)), ...
    Parameters = struct("Stem", stem, "RoiKey", key, "RoiName", string(name)), ...
    CachedVersion = true);
run.input(copies(hasCopy), Role = "derived", Kind = "roi_backup");
run.willWrite(targets);

isMark = endsWith(targets, "_surface.json");
run.output(targets(hasCopy & ~isMark), Role = "derived", Kind = "roi_profile");
run.output(targets(hasCopy & isMark), Role = "derived", Kind = "surface_mark");

try
    backups = put_back(targets, copies);
catch ME
    run.removed(targets);
    run.fail(ME);

    % The files are back as they were, under new times.
    if obj.RoiEditStem == stem && string(ME.identifier) ~= "write_roi_set:NotRestored"
        obj.RoiEditFiles = obj.roiFileStamps(obj.editedRow(), obj.RoiEditKey);
    end

    obj.setError("Could not undo the last save of %s: %s", stem, ME.message);
    uialert(obj.Fig, ME.message, "Undo Failed");

    return
end

created = targets(~hasCopy);
run.removed(created);

% Without a file put back, the copies are what this run made, and the record
% goes beside the run's first output.
if ~any(hasCopy)
    run.output(backups(backups ~= ""), Role = "derived", Kind = "roi_backup");
end

run.finish();

obj.Data = rmfield(obj.Data, "lastRoiSave");

if ~isempty(created)
    obj.forgetRoiFiles(stem, key, created);
end

restore_samples(obj, last);

% The save may have added or removed the surface mark that is now back as it was.
obj.refreshSurfaceCount(string(stem));

if obj.RoiSavedStem == stem
    obj.RoiSavedStem = "";
    obj.RoiSavedKey = "";
end

show_restored(obj, stem, key, last.files(1).path);

message = "Undid the last save of ROI " + name + " of " + stem + ".";

if any(hasCopy)
    message = message + " Put back " + join(filename(targets(hasCopy)), ", ") + ".";
end

if ~isempty(created)
    message = message + " Took out " + join(filename(created), ", ") ...
        + ", which that save had created.";
end

if any(backups ~= "")
    message = message + " What it had written is in .roi_backup.";
end

obj.setSuccess(message);

end

function different = changed_since(files)
%CHANGED_SINCE The files that are not what the save left, byte for byte.

different = strings(0, 1);

for iFile = 1:numel(files)
    there = isfile(files(iFile).path);
    same = there == files(iFile).there;

    if same && there
        [bytes, ok] = read_file_bytes(files(iFile).path);
        same = ok && isequal(bytes, files(iFile).bytes);
    end

    if ~same
        different(end + 1, 1) = files(iFile).path; %#ok<AGROW>
    end
end

end

function backups = put_back(targets, copies)
%PUT_BACK Replace each target with its copy, or remove one that has none.
% The copy itself stays in .roi_backup, so what is moved into place is a copy
% of it, read back first.

finished = strings(size(targets));
finished(copies ~= "") = targets(copies ~= "") + ".partial";
dropPartial = onCleanup(@() remove_files(finished(finished ~= "")));

for iFile = reshape(find(copies ~= ""), 1, [])
    [ok, message] = copyfile(copies(iFile), finished(iFile), "f");

    [wanted, okCopy] = read_file_bytes(copies(iFile));
    [held, okHeld] = read_file_bytes(finished(iFile));

    if ~ok || ~okCopy || ~okHeld || ~isequal(wanted, held)
        error("write_roi_set:CannotReplace", "Could not read back %s, so nothing was changed. %s", ...
            copies(iFile), string(message));
    end
end

backups = replace_roi_files(targets, finished);

end

function remove_files(files)
%REMOVE_FILES Delete those of these files that are there.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end

function restore_samples(obj, last)
%RESTORE_SAMPLES Put the samples the save replaced back into the combined data.

if height(last.samples) == 0 || ~last.files(2).changed
    return
end

T = obj.Data.combined;
T(string(T.SourceFilePath) == last.files(2).path, :) = [];
obj.Data.combined = [T; last.samples];

end

function show_restored(obj, stem, key, roiPath)
%SHOW_RESTORED Read an open edit of this ROI again, and redraw the section.
% An edit whose line no longer has a file is closed, because going on with it
% would mean placing a new line.

if obj.RoiEditStem == stem && obj.RoiEditKey == key
    R = read_imagej_roi(roiPath);

    if R.isValid && R.isLine
        obj.onRevertRoiEdits();
        return
    end

    obj.exitRoiEdit(false);

    % While it was open the table listed its ROI whatever the catalog said.
    obj.writeCatalogTable();
end

rows = obj.selectedRows();
isShown = height(rows) > 0 && any(string(rows.Stem) == stem);

if isShown && height(rows) == 1
    obj.ActiveRoiKey = obj.activeRoiKey(rows);
end

obj.updateRoiEditControls();

if isShown
    obj.refreshRoiEdit(stem);
end

end

function name = filename(p)
%FILENAME Reduce a path to its filename.

[~, base, ext] = fileparts(p);
name = base + ext;

end
