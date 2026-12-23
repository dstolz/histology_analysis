function [caution, wrote] = onSaveRoiEdits(obj, options)
%ONSAVEROIEDITS Write the edited ROI and its remeasured profile back to disk.
% The files are rewritten together, because a moved line and the profile
% beside it are only meaningful as a pair. The ROI goes out in Fiji's own
% format, so the next run of the line-measure macro, and anyone opening the
% section in Fiji, sees exactly the line that was dragged here.
%
% Only the ROI being edited is touched. A section's other ROIs live in their
% own pair of files, named for their own key, so writing one can neither
% overwrite nor invalidate another.
%
% The brain surface mark goes out with them, into a small sidecar named after
% the .roi file. Fiji has no field for a point along a line, so the mark
% travels beside the ROI rather than inside it -- which also means clearing a
% mark has to remove that sidecar rather than write an empty one, so that an
% ROI either has a surface beside it or does not. Being named after the .roi
% file, the sidecar is per ROI as well.
%
% All three files change as a unit or not at all, and the versions they replace
% are kept in .roi_backup beside them (WRITE_ROI_SET). A save with nothing
% changed and both files there writes nothing, so looking at a line never
% replaces Fiji's profile with a remeasurement of it. For the same reason a
% save that changed only the surface mark writes only the sidecar: the line and
% its width are what the .roi file holds already, and nothing is measured.
%
% The profile is measured on the image the ROI's files are named for, whatever
% other renditions the section has: *_mid_values.csv is written from the mid
% plane. When that image is not there, the line can only be measured on another
% one. The save then asks, writes files named for the image it measured, and moves
% the ones the ROI had to .roi_backup, all as one unit. It refuses when no such
% name can be given.
%
% It asks first when it would replace files the line on screen did not come
% from: those of an ROI whose own line could not be read, or ones that changed
% on disk since the edit opened. It also asks for a new ROI of a section without
% a projection, because the image measured is then a choice, and when the files
% have to be named for another rendition than the image measured.
%
% The two files of an ROI share one rendition and label, which is what
% BUILD_HISTOLOGY_IMAGE_CATALOG pairs them by. A file that is missing is named
% after the one that is there, and the files of a new ROI after the image they
% are measured from.
%
% The profile written is always the one of the line written. A preview measured
% under another position of the line, or on another image, is measured again, and
% nothing is saved while the mouse still holds the line or its surface mark.
%
% A sidecar is removed only when the mark on screen came from it and was taken
% off. One that could not be read, or belongs to an earlier line, is left.
%
% Files that do not exist yet are created without asking. A new line is saved
% the moment it is placed (see ONTOGGLEEDITROI and ONDRAWROI), so a prompt here
% would stand between every added ROI and its data. For the same reason a file
% that is there already, but is not listed as this ROI's, stops the save: it
% holds another line, or one Fiji wrote since the load.
%
% Each save keeps its provenance beside the files (histdb.Run,
% "histology_analysis/roi_edit", the section folder's .provenance): the image
% measured as it was when it was read, the files written or removed, the SHA-256
% of what each overwrote, the line and the code version. Keeping it never
% changes what is written or stops a save.
%
% What the save wrote and what was there before is kept for ONUNDOLASTSAVE,
% except by a save that gave the files new names, which cannot be undone there.
%
% Parameters
%   options.Automatic: The browser is saving a line it has just placed or taken
%       from DRAWLINE, rather than the user pressing Save ROI. A save by the
%       user ends the time in which a line drawn for a new ROI is saved at once.
%   options.MoveFcn: Moves a file, called like MOVEFILE with (source,
%       destination, "f"). For tests.
%
% Returns
%   caution: What the user should check about the files just written, or "".
%       It is in the message this leaves, and for a caller that replaces it.
%   wrote: True when a file was written or removed. False when nothing had
%       changed, and when the save was refused, declined or failed.
%
% See also WRITE_ROI_SET, ROIFILESTAMPS, ONUNDOLASTSAVE.

arguments
    obj
    options.Automatic (1,1) logical = false
    options.MoveFcn (1,1) function_handle = @movefile
end

caution = "";
wrote = false;

% The line on screen is about to be replaced by the one being placed.
if obj.RoiPlacing
    obj.setWarning("Finish or cancel (Esc) the line or point being placed before saving.");
    return
end

% During a drag the line on screen has no profile yet.
if drag_in_progress(obj)
    obj.setWarning("Release the mouse first.");
    return
end

row = obj.editedRow();

if height(row) ~= 1
    obj.setWarning("No ROI is open for editing. Press Edit ROI (Ctrl+E) first.");
    return
end

key = obj.RoiEditKey;
geometry = obj.RoiEditGeom;

if hypot(geometry.x2 - geometry.x1, geometry.y2 - geometry.y1) < 1
    obj.setError("The ROI line has no length. Drag one end before saving.");
    return
end

[imagePath, ownIsMissing] = edited_roi_image(obj, row);
paths = resolve_output_paths(obj, row, key, imagePath);

if paths.roiPath == ""
    obj.setError("No folder to save into for %s.", row.Stem);
    return
end

occupied = occupied_path(paths);

if occupied ~= ""
    obj.setError("%s already exists and is not listed as ROI %s, so nothing was saved.", ...
        filename(occupied), obj.roiName(key));
    uialert(obj.Fig, sprintf("%s already exists, but the browser does not have it as ROI %s of " ...
        + "this section. Nothing was written, so that file is unchanged. Load the data again " ...
        + "to pick it up.", filename(occupied), obj.roiName(key)), "Save Failed");

    return
end

surfacePath = string(surface_mark_path(paths.roiPath));
hasBoth = isfile(paths.roiPath) && isfile(paths.valuesPath);
surfaceOnly = hasBoth && line_is_on_disk(geometry, paths.roiPath);
changesMark = isfinite(geometry.surface) || (geometry.surfaceOnDisk && isfile(surfacePath));

if hasBoth && (~obj.RoiEditDirty || (surfaceOnly && ~changesMark))
    obj.RoiEditCreated = obj.RoiEditCreated && options.Automatic;

    % A mark placed and taken off again leaves nothing to write.
    if obj.RoiEditDirty
        obj.RoiEditDirty = false;
        obj.RoiPreview = struct();
        obj.updateRoiEditControls();
        obj.refreshRoiEdit();
    end

    obj.setStatus("Nothing changed on ROI %s, so its files were left as they are.", ...
        obj.roiName(key));
    return
end

P = struct();
writes = surfacePath;
own = paths;                    % the files the ROI has, or would have
retired = strings(0, 1);        % those that leave because they cannot name the image

if ~surfaceOnly
    % The image can have changed since the preview: one that was missing is back,
    % or the Images dropdown chose another.
    if ~is_profile_to_write(obj.RoiPreview, geometry, imagePath)
        obj.updateRoiPreview();
    end

    P = obj.RoiPreview;

    if ~is_profile_to_write(P, geometry, imagePath)
        obj.setError("Could not measure a profile for %s, so nothing was saved.", row.Stem);
        uialert(obj.Fig, could_not_measure(imagePath), "Save Failed");

        return
    end

    if ownIsMissing
        [paths, retired, refusal] = names_for_image(obj, row, key, own, imagePath);

        if refusal ~= ""
            obj.setError("ROI %s of %s was not saved: %s", obj.roiName(key), row.Stem, refusal);
            uialert(obj.Fig, refusal, "Save Failed");

            return
        end

        surfacePath = string(surface_mark_path(paths.roiPath));
    end

    writes = [paths.roiPath; paths.valuesPath; surfacePath; retired];
end

isRenamed = paths.roiPath ~= own.roiPath;
question = overwrite_question(obj, row, key, geometry, own, writes);

misnamed = strings(1, 0);
isChosen = false;

if ~surfaceOnly
    misnamed = named_for_another_image(obj, paths, imagePath);
    question = [rendition_question(obj, key, paths, imagePath, misnamed), ...
        rename_question(obj, key, own, paths, imagePath, retired, isRenamed), question];

    % Not said of an ROI that has files named for the image measured.
    isChosen = imagePath ~= string(row.ProjPath) ...
        && ((paths.isNewRoi && paths.isNewValues) || ~isempty(misnamed));
end

if ~isempty(question) && ~isRenamed && any(isfile(writes))
    question(end + 1) = "The versions on disk are copied to .roi_backup beside them first.";
end

if isChosen && ~isRenamed
    question(end + 1) = "This section has no projection (_proj) image, so the profile is " ...
        + "measured from " + filename(imagePath) + "." + new_names(paths, misnamed);
end

if ~isempty(question)
    choice = obj.confirm(join(question, string(newline) + newline), "Save ROI", ...
        ["Save", "Cancel"], "Cancel", "Cancel");

    if choice ~= "Save"
        obj.setWarning("ROI %s of %s was not saved; no file was changed.", ...
            obj.roiName(key), row.Stem);
        return
    end
end

obj.setBusy("Saving ROI %s of %s ...", obj.roiName(key), row.Stem);

run = histdb.Run("histology_analysis/roi_edit", ...
    SubjectId = section_subject(row), ...
    Parameters = run_parameters(key, geometry, P, surfaceOnly), ...
    CachedVersion = true);

if ~surfaceOnly
    run.input(imagePath, Kind = "projection_image", Hash = false, ...
        Snapshot = P.fingerprint);
elseif geometry.surfaceSource == "auto" && isfield(geometry, "surfaceReadFrom")
    record_detection(run, paths.roiPath, geometry.surfaceReadFrom);
end

% The name Fiji shows is the file's own unless somebody gave it another.
if isRenamed && names_the_section(obj, geometry.name, string(row.Stem))
    geometry.name = "";
end

run.willWrite(writes);

if ~surfaceOnly
    run.output([paths.roiPath; paths.valuesPath], Role = "derived", Kind = "roi_profile");
end

try
    if isRenamed
        written = write_under_new_names(paths, geometry, P, retired, ...
            roi_name(obj, geometry, paths), options.MoveFcn);
    else
        written = write_roi_set(paths, geometry, P, ...
            name = roi_name(obj, geometry, paths), ...
            removeSurface = geometry.surfaceOnDisk, ...
            surfaceOnly = surfaceOnly, ...
            moveFcn = options.MoveFcn);
    end
catch ME
    % A failed run names only those that are not what they were.
    run.output(surfacePath, Role = "derived", Kind = "surface_mark");
    run.removed(writes);
    run.fail(ME);

    % The files are back as they were, under new times.
    if string(ME.identifier) ~= "write_roi_set:NotRestored"
        obj.RoiEditFiles = obj.roiFileStamps(row, key);
    end

    obj.setError("Could not save %s: %s", row.Stem, ME.message);
    uialert(obj.Fig, ME.message, "Save Failed");

    return
end

wrote = true;

if written.surfaceWritten
    run.output(surfacePath, Role = "derived", Kind = "surface_mark");
elseif written.surfaceRemoved
    run.removed(surfacePath);

    % The copy is then the only file this run made, and the record goes beside
    % the run's first output.
    if surfaceOnly
        run.output(written.backups, Role = "derived", Kind = "roi_backup");
    end
end

run.removed(retired);
run.finish();

% In Data because a load replaces that, and with it what could be undone. An undo
% puts files back under the names the catalog has, so it cannot undo new names,
% and it must not reach past this save to an earlier one.
if ~isRenamed
    obj.Data.lastRoiSave = struct( ...
        "stem", string(row.Stem), ...
        "key", string(key), ...
        "files", written.files, ...
        "samples", samples_of(obj, paths.valuesPath));
elseif isfield(obj.Data, "lastRoiSave")
    obj.Data = rmfield(obj.Data, "lastRoiSave");
end

if ~surfaceOnly
    apply_saved_paths(obj, row, paths);

    if isRenamed
        forget_old_names(obj, string(row.Stem), string(key), own);
    end

    update_combined_profile(obj, paths.valuesPath, P);
    geometry.fileWidth = geometry.strokeWidth;
end

obj.refreshSurfaceCount(string(row.Stem));

obj.RoiEditDirty = false;
obj.RoiEditCreated = obj.RoiEditCreated && options.Automatic;

% The line now has a file behind it, so it is no longer a new one, and the ROI
% is flagged so the tile shows the write rather than only reporting it in a
% status message that the next action pushes off the bar.
geometry.isNew = false;
geometry.hasFiles = true;
geometry.surfaceOnDisk = written.surfaceWritten;

if ~written.surfaceKept
    geometry.surfaceMessage = "";
elseif geometry.surfaceMessage == ""
    geometry.surfaceMessage = "The brain surface mark beside this ROI belongs to an earlier line.";
end

obj.RoiEditGeom = geometry;
obj.RoiEditFiles = obj.roiFileStamps(obj.editedRow(), key);

obj.RoiSavedStem = string(row.Stem);
obj.RoiSavedKey = key;

% The files on disk are the truth from here on, so the preview is dropped and
% the redraw reads back what was just written.
obj.RoiPreview = struct();

obj.updateRoiEditControls();
obj.refreshRoiEdit();

if surfaceOnly
    obj.setSuccess("Saved ROI %s of %s:%s The line and its profile are as they were, so %s and %s " ...
        + "were not written.", obj.roiName(key), row.Stem, surface_note(written), ...
        filename(paths.roiPath), filename(paths.valuesPath));
    return
end

caution = save_caution(obj, P, geometry, written, imagePath, isChosen, misnamed, retired);

message = sprintf("Saved %s and %s for ROI %s: %d samples, %s, measured from %s, " ...
    + "channel 1, band %s.%s", ...
    filename(paths.roiPath), filename(paths.valuesPath), obj.roiName(key), ...
    P.nSamples, describe_calibration(P), filename(imagePath), ...
    obj.describeRoiWidth(geometry.strokeWidth), surface_note(written));

if caution == ""
    obj.setSuccess(message);
else
    obj.setWarning(message + caution);
end

end

function tf = is_profile_to_write(P, geometry, imagePath)
%IS_PROFILE_TO_WRITE True for a profile of this line, measured on this image.

tf = profile_fits_line(P, geometry) && imagePath ~= "" && P.imagePath == imagePath;

end

function text = could_not_measure(imagePath)
%COULD_NOT_MEASURE Say that there is no profile to write, and which image was tried.

if imagePath == ""
    text = "There is no image to measure the profile on, so neither file was written.";
    return
end

text = "The profile could not be measured on " + filename(imagePath) ...
    + ", so neither file was written.";

end

function [paths, retired, refusal] = names_for_image(obj, row, key, own, imagePath)
%NAMES_FOR_IMAGE Name an ROI's files for the image measured, when theirs is missing.
% The names are the ones a new ROI measured on that image would get, in the
% folder the ROI's files are in.
%
% Returns
%   paths: As RESOLVE_OUTPUT_PATHS gives them. OWN unchanged when the image can
%       be given no name of its own and the ROI already has the name used then.
%   retired: The ROI's files that are on disk, which leave with the save. Empty
%       when the names do not change.
%   refusal: Why the save cannot be made, "" when it can.

paths = own;
retired = strings(0, 1);
refusal = "";

existing = [own.roiPath, own.valuesPath];
existing = existing(~[own.isNewRoi, own.isNewValues]);
stem = string(row.Stem);
before = rendition_of(obj, existing(1));
measured = rendition_of(obj, imagePath);
base = sidecar_base(obj, stem, measured, key_label(key));

if rendition_of(obj, base + "_roi.roi") ~= measured
    % A second ROI measured on a raw image has the projection's name from the start.
    if before == "proj"
        return
    end

    refusal = "Its files are named for the " + before + " image, which is not there, and files " ...
        + "of this ROI cannot be named for " + filename(imagePath) + ", the only image to " ...
        + "measure. Put the " + before + " image back beside the files and save again.";
    return
end

folder = string(fileparts(existing(1)));
paths.roiPath = string(fullfile(folder, base + "_roi.roi"));
paths.valuesPath = string(fullfile(folder, base + "_values.csv"));
paths.isNewRoi = true;
paths.isNewValues = true;

% A mark left beside a .roi that is gone would be taken for the new line's.
created = [paths.roiPath; paths.valuesPath; string(surface_mark_path(paths.roiPath))];
occupied = created(isfile(created));

if ~isempty(occupied)
    refusal = "Its files are named for the " + before + " image, which is not there, and " ...
        + join(filename(occupied'), " and ") + ", the name for a line measured on " ...
        + filename(imagePath) + ", is taken. Put the " + before + " image back, or move that " ...
        + "file away, and save again.";
    return
end

retired = [own.roiPath; own.valuesPath; string(surface_mark_path(own.roiPath))];
retired = retired(isfile(retired));

end

function question = rename_question(obj, key, own, paths, imagePath, retired, isRenamed)
%RENAME_QUESTION What to ask before the ROI's files are replaced by ones of another name.

question = strings(1, 0);

if ~isRenamed
    return
end

existing = [own.roiPath, own.valuesPath];
existing = existing(~[own.isNewRoi, own.isNewValues]);

question = "The files of ROI " + obj.roiName(key) + " are named for the " ...
    + rendition_of(obj, existing(1)) + " image of this section, which is not there, so the line " ...
    + "cannot be measured on it. Save measures it on " + filename(imagePath) + " and writes " ...
    + join(filename([paths.roiPath, paths.valuesPath]), " and ") + ", named for that image. Undo " ...
    + "Last Save cannot take this back.";

if ~isempty(retired)
    question = question + " Moved to .roi_backup beside them: " ...
        + join(filename(retired'), ", ") + ".";
end

end

function tf = names_the_section(obj, name, stem)
%NAMES_THE_SECTION True when the name inside a .roi file is a file name of its section.
% Such a name says a rendition as well.

name = string(name);
tf = name ~= "";

if tf
    info = parse_histology_filename(name + ".roi", pattern = obj.FilenamePattern);
    tf = info.stem == stem;
end

end

function info = write_under_new_names(paths, geometry, profile, retired, name, moveFcn)
%WRITE_UNDER_NEW_NAMES Write an ROI's files and take its old ones away, as one unit.
% As WRITE_ROI_SET does: everything is written beside its destination first, and
% REPLACE_ROI_FILES then changes all of it or nothing. The old files are copied to
% .roi_backup before they go.
%
% Returns
%   info: The fields of WRITE_ROI_SET's a save reads, but for files.

targets = [paths.roiPath; paths.valuesPath; string(surface_mark_path(paths.roiPath))];
partial = targets + ".partial";
dropPartial = onCleanup(@() remove_files(partial));

write_imagej_roi(partial(1), geometry, template = paths.template, name = name);
write_values_csv(partial(2), profile.distance, profile.intensity);
mark = write_surface_mark(partial(3), geometry);

isWritten = [true; true; mark.written];
backups = replace_roi_files([targets(isWritten); retired], ...
    [partial(isWritten); strings(numel(retired), 1)], moveFcn = moveFcn);

info = struct( ...
    "surfaceWritten", mark.written, ...
    "surfaceOffset", mark.offset, ...
    "surfaceRemoved", ~mark.written && any(endsWith(retired, "_surface.json")), ...
    "surfaceKept", false, ...
    "backups", backups(backups ~= ""));

end

function remove_files(files)
%REMOVE_FILES Delete those of these files that are there.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end

function forget_old_names(obj, stem, key, own)
%FORGET_OLD_NAMES Take the files a save replaced under new names out of the dataset.
% The catalog has the new ones by now, so the ROI keeps its place in its section.

obj.Catalog = drop_rendition_note(obj.Catalog, stem, key);
obj.View = drop_rendition_note(obj.View, stem, key);
obj.forgetRoiFiles(stem, key, [own.roiPath; own.valuesPath]);

end

function T = drop_rendition_note(T, stem, key)
%DROP_RENDITION_NOTE Take off the remark on which rendition an ROI's old files were of.

if height(T) == 0
    return
end

index = find(string(T.Stem) == stem, 1);

if isempty(index)
    return
end

remarks = split(T.PairingNote(index), "; ");
remarks = remarks(~startsWith(remarks, "ROI " + key + ": its files are of"));
note = "";

if ~isempty(remarks)
    note = join(reshape(remarks, 1, []), "; ");
end

T.PairingNote(index) = note;

end

function misnamed = named_for_another_image(obj, paths, imagePath)
%NAMED_FOR_ANOTHER_IMAGE The ROI's files whose names say another rendition than the one measured.
% The rendition is in the file names, which is where the catalog reads it.

misnamed = strings(1, 0);
measured = rendition_of(obj, imagePath);
files = [paths.roiPath, paths.valuesPath];

for iFile = 1:numel(files)
    if rendition_of(obj, files(iFile)) ~= measured
        misnamed(end + 1) = files(iFile); %#ok<AGROW>
    end
end

end

function question = rendition_question(obj, key, paths, imagePath, misnamed)
%RENDITION_QUESTION What to ask before a measurement goes under another rendition's name.
% Only an image that no name of this ROI can say is left to this: a second ROI
% measured on a raw image.

question = strings(1, 0);

if isempty(misnamed)
    return
end

question = "The files of ROI " + obj.roiName(key) + " are named for another image than the " ...
    + "one measured, because no name of theirs can say which it is. Save writes this line and " ...
    + "a profile measured from " + filename(imagePath) ...
    + " to " + join(filename([paths.roiPath, paths.valuesPath]), " and ") + ".";

if paths.isNewRoi ~= paths.isNewValues
    question = question + " " + filename(new_files(paths)) + " is new and is named after the " ...
        + "file the ROI already has, so that the two stay together.";
end

end

function text = new_names(paths, misnamed)
%NEW_NAMES Say what the files this save creates are called, "" when that was said.

text = "";
created = new_files(paths);

if isempty(misnamed) && ~isempty(created)
    text = " New on disk: " + join(filename(created), " and ") + ".";
end

end

function files = new_files(paths)
%NEW_FILES The files the ROI does not have yet.

files = [paths.roiPath, paths.valuesPath];
files = files([paths.isNewRoi, paths.isNewValues]);

end

function record_detection(run, roiPath, readFrom)
%RECORD_DETECTION Name what a detected surface mark was read from.
% The .roi file holds the line of the mark, or this save would write it too. The
% others are recorded as they were when the detection read them.

run.input(roiPath, Kind = "roi");
run.input(readFrom.valuesPath, Kind = "roi_profile", Snapshot = readFrom.values);
run.input(readFrom.imagePath, Kind = "projection_image", Hash = false, ...
    Snapshot = readFrom.image);

end

function rendition = rendition_of(obj, file)
%RENDITION_OF The rendition a file's name says it belongs to.

info = parse_histology_filename(file, pattern = obj.FilenamePattern);
rendition = info.variant;

end

function parameters = run_parameters(key, geometry, P, surfaceOnly)
%RUN_PARAMETERS What the provenance record keeps of how the files were made.

parameters = struct("RoiKey", string(key), "Geometry", recorded_geometry(geometry));

if surfaceOnly
    parameters.SurfaceOnly = true;
    return
end

parameters.PixelSize = field_or(P, "pixelSize", NaN);
parameters.PixelSizeSource = string(field_or(P, "pixelSizeSource", ""));
parameters.FractionOutside = mean(P.fractionOutside);

end

function question = overwrite_question(obj, row, key, geometry, own, writes)
%OVERWRITE_QUESTION What to ask before replacing files this line is not from.
% One paragraph for each reason, none when the save replaces what was opened.
% OWN has the files the ROI has now. WRITES are the files the save writes or takes
% away; a change in another does not matter.

question = strings(1, 0);

if geometry.isNew
    existing = [own.roiPath, own.valuesPath];
    existing = existing(isfile(existing));

    if ~isempty(existing)
        question(end + 1) = "ROI " + obj.roiName(key) + " of " + string(row.Stem) ...
            + " has files on disk, but its line could not be read, so the line on screen " ...
            + "is a new one. Save replaces " + join(filename(existing), " and ") + ".";
    end
end

changed = changed_files(obj.RoiEditFiles, obj.roiFileStamps(row, key));
changed = changed(ismember(changed, writes));

if ~isempty(changed)
    question(end + 1) = "Changed on disk since this edit was opened: " ...
        + join(filename(changed), ", ") + ". Save replaces what is there now.";
end

end

function changed = changed_files(before, now)
%CHANGED_FILES Files whose size or time is not what it was when the edit opened.

changed = strings(1, 0);

for iNow = 1:numel(now)
    for iBefore = 1:numel(before)
        if before(iBefore).path == now(iNow).path && ~isequal(before(iBefore), now(iNow))
            changed(end + 1) = now(iNow).path; %#ok<AGROW>
        end
    end
end

end

function recorded = recorded_geometry(geometry)
%RECORDED_GEOMETRY The line as the provenance record keeps it.
% Without the fields that only say what the edit found on disk.

% What a detection read is among the record's inputs.

dropped = ["hasFiles", "fileWidth", "surfaceOnDisk", "surfaceMessage", "surfaceReadFrom"];
recorded = rmfield(geometry, dropped(isfield(geometry, dropped)));

end

function caution = save_caution(obj, P, geometry, written, imagePath, isChosen, misnamed, retired)
%SAVE_CAUTION What to check about the files just written, or "".

caution = "";

if ~isempty(misnamed)
    caution = caution + " The file names say " + rendition_of(obj, misnamed(1)) ...
        + ", but the profile is from " + filename(imagePath) + ".";
elseif isChosen
    caution = caution + " The profile is from " + filename(imagePath) + ", not a projection.";
end

if ~isempty(retired)
    caution = caution + " The image the ROI's files were named for is not there. " ...
        + "Moved to .roi_backup: " + join(filename(retired'), ", ") + ".";
end

if any(P.fractionOutside > 0)
    caution = caution + sprintf(" %.2g%% of the band is outside the image, where the edge " ...
        + "pixels are repeated; Fiji counts 0 for anything over a pixel out.", 100 * mean(P.fractionOutside));
end

if written.surfaceKept
    caution = caution + " " + geometry.surfaceMessage + " Its file was left as it was.";
end

end

function paths = resolve_output_paths(obj, row, key, imagePath)
%RESOLVE_OUTPUT_PATHS Decide which .roi and values file this edit rewrites.
% An ROI that already has either file keeps it where it already lives. One
% that has one gets the other under the same rendition and label, because the
% catalog pairs the two by both. One that has neither gets the names the
% line-measure macro would have written for it on the image it is measured
% from, so a file written here and a file written by Fiji are the same file.

paths = struct( ...
    "roiPath", "", ...
    "valuesPath", "", ...
    "template", "", ...
    "key", key, ...
    "isNewRoi", false, ...
    "isNewValues", false);

stem = string(row.Stem);
folder = resolve_folder(row);

if folder == ""
    return
end

entry = obj.roiEntry(row, key);
existing = [entry.roiPath, entry.valuesPath];
existing = existing(existing ~= "");

if ~isempty(existing)
    info = parse_histology_filename(existing(1), pattern = obj.FilenamePattern);
    base = sidecar_base(obj, stem, info.variant, info.roi);
elseif imagePath ~= ""
    base = sidecar_base(obj, stem, rendition_of(obj, imagePath), key_label(key));
else
    base = sidecar_base(obj, stem, "proj", key_label(key));
end

paths.roiPath = entry.roiPath;

if paths.roiPath == ""
    paths.roiPath = fullfile(folder, base + "_roi.roi");
    paths.isNewRoi = true;
end

% A file that holds something other than a line has display settings that mean
% something else on one, so nothing is taken over from it.
if isfile(paths.roiPath) && ~obj.RoiEditGeom.isNew
    paths.template = paths.roiPath;
end

paths.valuesPath = entry.valuesPath;

if paths.valuesPath == ""
    paths.valuesPath = fullfile(folder, base + "_values.csv");
    paths.isNewValues = true;
end

end

function occupied = occupied_path(paths)
%OCCUPIED_PATH The file a new ROI would overwrite, "" when there is none.
% Only a path this save made up is checked. One the catalog gave for the ROI is
% its own file, and rewriting that is what saving an edit means.

occupied = "";

if paths.isNewRoi && isfile(paths.roiPath)
    occupied = paths.roiPath;
elseif paths.isNewValues && isfile(paths.valuesPath)
    occupied = paths.valuesPath;
end

end

function v = field_or(S, name, fallback)
%FIELD_OR S.(NAME) when S has it, else FALLBACK.

v = fallback;

if isstruct(S) && isfield(S, name)
    v = S.(name);
end

end

function label = key_label(key)
%KEY_LABEL The part of a sidecar filename that names which ROI it holds.
% A section's first ROI carries no label, because that is what
% MACRO_Batch_LineMeasure writes and what every dataset measured before a
% section could hold more than one ROI already has on disk. Rewriting those
% files under a new name would leave the originals behind as a second copy of
% the same ROI, so A keeps the macro's name and the letters after it are
% spelled out.

label = string(key);

if label == "A"
    label = "";
end

end

function base = sidecar_base(obj, stem, rendition, label)
%SIDECAR_BASE What an ROI's two file names begin with, for one rendition and label.
% A raw image has no marker in its name, so only an unlabelled ROI can be named
% for one. Names that would not read back as this section, rendition and label
% are given as the projection's, which always do; the save then says so.

base = stem;

if rendition ~= "raw"
    base = base + "_" + rendition;
end

if label ~= ""
    base = base + "_" + label;
end

for ending = ["_roi.roi", "_values.csv"]
    info = parse_histology_filename(base + ending, pattern = obj.FilenamePattern);

    if info.stem == stem && info.variant == rendition && info.roi == label
        continue
    end

    base = stem + "_proj";

    if label ~= ""
        base = base + "_" + label;
    end

    return
end

end

function folder = resolve_folder(row)
%RESOLVE_FOLDER Find the folder the section's files belong in.

folder = string(row.Folder);

if folder ~= "" && isfolder(folder)
    return
end

candidates = [string(row.RoiPath), string(row.ProjPath), string(row.MidPath), ...
    string(row.CompositePath), string(row.RawPath)];
candidates = candidates(candidates ~= "");

folder = "";

for iCandidate = 1:numel(candidates)
    candidate = string(fileparts(candidates(iCandidate)));

    if candidate ~= "" && isfolder(candidate)
        folder = candidate;
        return
    end
end

end

function name = roi_name(obj, geometry, paths)
%ROI_NAME Settle the name stored inside the .roi file, which is what Fiji's
% ROI manager shows.
%
% A name already in the file is kept, because it may have been set in Fiji and
% overwriting it is not this save's business. Otherwise the ROI is given what
% the browser calls it, so a key that has been named after its region carries
% that name into Fiji rather than only appearing here.

name = string(geometry.name);

if name ~= ""
    return
end

name = obj.roiName(paths.key);

if name ~= paths.key
    return
end

[~, base] = fileparts(paths.roiPath);
name = string(base);

end

function apply_saved_paths(obj, row, paths)
%APPLY_SAVED_PATHS Point the catalog at files this save has just created.

if ~paths.isNewRoi && ~paths.isNewValues
    return
end

stem = string(row.Stem);

obj.Catalog = adopt_paths(obj.Catalog, stem, paths);
obj.View = adopt_paths(obj.View, stem, paths);

% Not REFRESHCATALOGTABLE, which would select the first row and end the edit.
obj.writeCatalogTable();

end

function T = adopt_paths(T, stem, paths)
%ADOPT_PATHS Record the new files on one catalog row.
% The ROI may be one the section did not have at all a moment ago, so it is
% added to the section's ROI list when it is not already on it, and the two
% path columns beside that list are filled in for it either way.

if height(T) == 0
    return
end

index = find(string(T.Stem) == stem, 1);

if isempty(index)
    return
end

keys = string(T.RoiKeys{index});
roiPaths = string(T.RoiPaths{index});
valuesPaths = string(T.RoiValues{index});

slot = find(keys == paths.key, 1);

if isempty(slot)
    keys(end + 1, 1) = paths.key;
    roiPaths(end + 1, 1) = "";
    valuesPaths(end + 1, 1) = "";
    slot = numel(keys);
end

roiPaths(slot) = paths.roiPath;
valuesPaths(slot) = paths.valuesPath;

T.RoiKeys{index} = keys;
T.RoiPaths{index} = roiPaths;
T.RoiValues{index} = valuesPaths;
T.NRois(index) = numel(keys);
T.ROI(index) = join(keys(:)', ", ");

% The primary ROI path settles which folder a section belongs to, so a section
% that had no .roi file at all now has one.
if T.RoiPath(index) == ""
    T.RoiPath(index) = paths.roiPath;
end

if paths.isNewValues
    allValues = T.ValuesPaths{index};
    allValues(end + 1, 1) = paths.valuesPath;
    T.ValuesPaths{index} = allValues;

    labels = T.ROILabels{index};
    labels(end + 1, 1) = paths.key;
    T.ROILabels{index} = labels;

    T.NProfiles(index) = numel(allValues);

    if T.Status(index) == "image only"
        T.Status(index) = "image + profile";
    end
end

end

function samples = samples_of(obj, valuesPath)
%SAMPLES_OF The loaded dataset's rows for one values file, for an undo to put back.

samples = table();

if isfield(obj.Data, "combined") && istable(obj.Data.combined) ...
        && ismember("SourceFilePath", string(obj.Data.combined.Properties.VariableNames))
    T = obj.Data.combined;
    samples = T(string(T.SourceFilePath) == valuesPath, :);
end

end

function update_combined_profile(obj, valuesPath, P)
%UPDATE_COMBINED_PROFILE Put the new samples into the loaded dataset.
% READPROFILE prefers the COMBINE_VALUES_CSV output, so leaving the old rows
% in place would show the previous profile until the dataset was reloaded. A
% file the combiner never read is left out, and falls back to the CSV.

if ~isfield(obj.Data, "combined") || ~istable(obj.Data.combined) || height(obj.Data.combined) == 0
    return
end

T = obj.Data.combined;
varNames = string(T.Properties.VariableNames);

if ~all(ismember(["SourceFilePath", "distance_pixel_index", "intensity"], varNames))
    return
end

isFile = string(T.SourceFilePath) == valuesPath;

if ~any(isFile)
    return
end

% Every column except the samples is constant per file, so one existing row
% supplies the annotations for the replacements.
template = T(find(isFile, 1), :);
replacement = repmat(template, numel(P.distance), 1);
replacement.distance_pixel_index = P.distance;
replacement.intensity = P.intensity;

T(isFile, :) = [];
obj.Data.combined = [T; replacement];

end

function note = surface_note(surface)
%SURFACE_NOTE Say what happened to the brain surface sidecar.
% Written and removed are both worth a word, because neither is visible in the
% two filenames the message already names and both change what the profile
% plot can align on.

if surface.surfaceWritten
    note = sprintf(" Brain surface at %.0f px written beside it.", surface.surfaceOffset);
elseif surface.surfaceRemoved
    note = " Its brain surface mark was removed.";
else
    note = " No brain surface marked.";
end

end

function text = describe_calibration(P)
%DESCRIBE_CALIBRATION State the distance units the profile was written with.

if isfield(P, "pixelSizeSource") && P.pixelSizeSource ~= ""
    text = sprintf("%.5g %s", P.pixelSize, P.pixelSizeSource);
    return
end

text = sprintf("%.5g per sample", P.pixelSize);

end

function name = filename(p)
%FILENAME Reduce a path to its filename for a status message.

[~, base, ext] = fileparts(p);
name = base + ext;

end
