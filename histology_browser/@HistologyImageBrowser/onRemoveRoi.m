function onRemoveRoi(obj, options)
%ONREMOVEROI Take the active ROI of the selected section out of the dataset.
% Nothing is deleted: its .roi, values file and surface mark are moved into
% .roi_backup beside them under the names a save gives the versions it
% replaces, where neither the catalog nor the combine lists them. The files are
% the ones the catalog paired for this ROI, so an unlabelled .roi shown under a
% region's name is moved, and named in the question, by its own file name.
%
% The files move as a unit (REPLACE_ROI_FILES). When one cannot be moved, those
% that were are put back and the browser goes on showing the ROI.
%
% Each removal keeps its provenance (histdb.Run,
% "histology_analysis/roi_remove"): the files removed, with what they held, and
% the copies made. The record is in the .provenance folder of .roi_backup,
% beside those copies, which are the only files the run makes.
%
% Parameters
%   options.MoveFcn: Moves a file, called like MOVEFILE with (source,
%       destination, "f"). For tests.
%
% See also REPLACE_ROI_FILES, FORGETROIFILES, ONUNDOLASTSAVE.

arguments
    obj
    options.MoveFcn (1,1) function_handle = @movefile
end

if obj.RoiPlacing
    obj.setWarning("Finish or cancel (Esc) the line or point being placed before removing an ROI.");
    return
end

if obj.RoiEditStem ~= "" && obj.RoiEditDirty
    obj.setWarning("ROI %s of %s has unsaved changes. Save them (Ctrl+S) or revert them " ...
        + "(Ctrl+Z) before removing an ROI.", obj.roiName(obj.RoiEditKey), obj.RoiEditStem);
    return
end

rows = obj.selectedRows();

if height(rows) ~= 1
    obj.setWarning("Select exactly one section before removing an ROI from it.");
    return
end

row = rows(1, :);
stem = string(row.Stem);
key = obj.activeRoiKey(row);
name = obj.roiName(key);
entry = obj.roiEntry(row, key);

listed = [entry.roiPath; entry.valuesPath; string(surface_mark_path(entry.roiPath))];
listed = listed(listed ~= "");
files = listed(isfile(listed));

% The surface mark is not in the catalog, so one that is not there is no news.
missing = listed(~isfile(listed) & ~endsWith(listed, "_surface.json"));

if isempty(listed)
    obj.setWarning("%s has no ROI to remove.", stem);
    return
end

if isempty(files)
    obj.setWarning("The files of ROI %s of %s are no longer on disk. Load the data again.", ...
        name, stem);
    return
end

question = "Remove ROI " + name + " from " + stem + "?" + newline + newline ...
    + "These files are moved to .roi_backup beside them and leave the dataset:" + newline ...
    + join("  " + filename(files), newline) + newline + newline ...
    + "Nothing is deleted. To get the ROI back, move the files out of .roi_backup, take the " ...
    + "time and .bak off their names, and load again.";

if ~isempty(missing)
    question = question + newline + newline ...
        + "Listed for it, but no longer on disk: " + join(filename(missing), ", ") + ".";
end

others = left_out(row, key);

if others ~= ""
    question = question + newline + newline ...
        + "The next load may list a file that was left out until now: " + others + ".";
end

choice = obj.confirm(question, "Remove ROI", ["Remove", "Cancel"], "Cancel", "Cancel");

if choice ~= "Remove"
    obj.setStatus("ROI %s of %s was not removed.", name, stem);
    return
end

obj.setBusy("Removing ROI %s of %s ...", name, stem);

run = histdb.Run("histology_analysis/roi_remove", ...
    SubjectId = section_subject(row), ...
    Parameters = struct("Stem", stem, "RoiKey", string(key), "RoiName", string(name)), ...
    CachedVersion = true);
run.willWrite(files);

try
    backups = replace_roi_files(files, strings(size(files)), moveFcn = options.MoveFcn);
catch ME
    run.removed(files);
    run.fail(ME);

    % The files are back as they were, under new times.
    if obj.RoiEditStem == stem && string(ME.identifier) ~= "write_roi_set:NotRestored"
        obj.RoiEditFiles = obj.roiFileStamps(row, obj.RoiEditKey);
    end

    obj.setError("Could not remove ROI %s of %s: %s", name, stem, ME.message);
    uialert(obj.Fig, ME.message, "Remove Failed");

    return
end

run.removed(files);
run.output(backups, Role = "derived", Kind = "roi_backup");
run.finish();

% An open edit has nothing unsaved, and its line no longer has a file.
if obj.RoiEditStem ~= ""
    obj.exitRoiEdit(false);
end

% Those that had gone already as well, or the ROI would stay in the table.
obj.forgetRoiFiles(stem, key, listed);

if obj.RoiSavedStem == stem && obj.RoiSavedKey == key
    obj.RoiSavedStem = "";
    obj.RoiSavedKey = "";
end

if isfield(obj.Data, "lastRoiSave") && obj.Data.lastRoiSave.stem == stem ...
        && obj.Data.lastRoiSave.key == key
    obj.Data = rmfield(obj.Data, "lastRoiSave");
end

obj.ActiveRoiKey = obj.activeRoiKey(obj.rowForStem(stem));
obj.updateRoiEditControls();
obj.refreshRoiEdit(stem);

note = "";

if ~isempty(missing)
    note = " " + join(filename(missing), ", ") + " was no longer on disk.";
end

obj.setSuccess("Removed ROI %s of %s: %s moved to %s.%s", name, stem, ...
    join(filename(files), ", "), fileparts(backups(1)), note);

end

function text = left_out(row, key)
%LEFT_OUT The files the catalog passed over because this ROI has their key, "" for none.

text = "";

if ~ismember("PairingNote", string(row.Properties.VariableNames)) || row.PairingNote == ""
    return
end

notes = split(row.PairingNote, "; ");
notes = notes(startsWith(notes, "ROI " + key + ": ") & contains(notes, "not listed"));

if ~isempty(notes)
    text = join(reshape(extractAfter(notes, "ROI " + key + ": "), 1, []), "; ");
end

end

function name = filename(p)
%FILENAME Reduce a path to its filename.

[~, base, ext] = fileparts(p);
name = base + ext;

end
