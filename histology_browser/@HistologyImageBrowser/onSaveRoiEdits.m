function onSaveRoiEdits(obj)
%ONSAVEROIEDITS Write the edited ROI and its remeasured profile back to disk.
% The two files are rewritten together, because a moved line and the profile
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
% All three files are overwritten in place. Nothing is backed up, so a profile
% is only ever as recoverable as the images it was measured from.
%
% Files that do not exist yet are created without asking. A new line is saved
% the moment it is placed (see ONTOGGLEEDITROI and ONDRAWROI), so a prompt here
% would stand between every added ROI and its data. For the same reason a file
% that is there already, but is not listed as this ROI's, stops the save: it
% holds another line, or one Fiji wrote since the load.
%
% Each save keeps its provenance beside the files (histdb.Run,
% "histology_analysis/roi_edit", the section folder's .provenance): the image
% measured, the files written, the SHA-256 of what each overwrote, the line and
% the code version. Keeping it never changes what is written or stops a save.

row = obj.editedRow();

if height(row) ~= 1
    obj.setWarning("No ROI is being edited.");
    return
end

key = obj.RoiEditKey;
geometry = obj.RoiEditGeom;

if hypot(geometry.x2 - geometry.x1, geometry.y2 - geometry.y1) < 1
    obj.setError("The ROI line has no length. Drag one end before saving.");
    return
end

P = obj.RoiPreview;

if ~(isfield(P, "hasData") && P.hasData)
    obj.updateRoiPreview();
    P = obj.RoiPreview;
end

if ~(isfield(P, "hasData") && P.hasData)
    obj.setError("Could not measure a profile for %s, so nothing was saved.", row.Stem);
    uialert(obj.Fig, ...
        "The profile could not be measured, so neither file was written.", ...
        "Save Failed");

    return
end

paths = resolve_output_paths(obj, row, key);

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

obj.setBusy("Saving ROI %s of %s ...", obj.roiName(key), row.Stem);

surfacePath = string(surface_mark_path(paths.roiPath));
run = histdb.Run("histology_analysis/roi_edit", ...
    SubjectId = subject_of(row), ...
    Parameters = struct("RoiKey", string(key), "Geometry", geometry, ...
        "PixelSize", field_or(P, "pixelSize", NaN), ...
        "PixelSizeSource", string(field_or(P, "pixelSizeSource", ""))));
run.input(obj.measureImagePath(row), Kind = "projection_image", Hash = false);
run.willWrite([paths.roiPath; paths.valuesPath; surfacePath]);

try
    write_imagej_roi(paths.roiPath, geometry, ...
        template = paths.template, ...
        name = roi_name(obj, geometry, paths));

    write_values_csv(paths.valuesPath, P.distance, P.intensity);

    % Last of the three, and the only one that can remove a file: a geometry
    % whose surface is NaN takes the sidecar away rather than leaving one
    % behind that says nothing.
    surface = write_surface_mark(surface_mark_path(paths.roiPath), geometry);
catch ME
    run.fail(ME);
    remove_new_files(paths);
    obj.setError("Could not save %s: %s", row.Stem, ME.message);
    uialert(obj.Fig, ME.message, "Save Failed");

    return
end

run.output([paths.roiPath; paths.valuesPath], Role = "derived", Kind = "roi_profile");
if surface.written
    run.output(surfacePath, Role = "derived", Kind = "surface_mark");
end
run.finish();

apply_saved_paths(obj, row, paths);
update_combined_profile(obj, paths.valuesPath, P);

obj.RoiEditDirty = false;

% The line now has a file behind it, so it is no longer a new one, and the ROI
% is flagged so the tile shows the write rather than only reporting it in a
% status message that the next action pushes off the bar.
if isfield(geometry, "isNew")
    geometry.isNew = false;
    obj.RoiEditGeom = geometry;
end

obj.RoiSavedStem = string(row.Stem);
obj.RoiSavedKey = key;

% The files on disk are the truth from here on, so the preview is dropped and
% the redraw reads back what was just written.
obj.RoiPreview = struct();

obj.updateRoiEditControls();
obj.refreshRoiEdit();

obj.setSuccess("Saved %s and %s for ROI %s: %d samples, %s.%s", ...
    filename(paths.roiPath), filename(paths.valuesPath), obj.roiName(key), ...
    P.nSamples, describe_calibration(P), surface_note(surface));

end

function paths = resolve_output_paths(obj, row, key)
%RESOLVE_OUTPUT_PATHS Decide which .roi and values file this edit rewrites.
% An ROI that already has either file keeps it where it already lives. One
% that has neither gets the names the line-measure macro would have written
% for it, so a file written here and a file written by Fiji are the same file.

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
base = stem + "_proj" + key_suffix(key);

paths.roiPath = entry.roiPath;

if paths.roiPath == ""
    paths.roiPath = fullfile(folder, base + "_roi.roi");
    paths.isNewRoi = true;
end

if isfile(paths.roiPath)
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

function remove_new_files(paths)
%REMOVE_NEW_FILES Take away what a failed save had created.
% OCCUPIED_PATH found nothing at these paths, so whatever is there now came from
% the save that failed. Left behind, it would stop the next try.

if paths.isNewRoi && isfile(paths.roiPath)
    delete(paths.roiPath);
end

if paths.isNewValues && isfile(paths.valuesPath)
    delete(paths.valuesPath);
end

end

function id = subject_of(row)
%SUBJECT_OF The section's subject, for its provenance record ("" when unknown).

id = "";

if ismember("SubjectID", string(row.Properties.VariableNames))
    id = string(row.SubjectID(1));

    if ismissing(id)
        id = "";
    end
end

end

function v = field_or(S, name, fallback)
%FIELD_OR S.(NAME) when S has it, else FALLBACK.

v = fallback;

if isstruct(S) && isfield(S, name)
    v = S.(name);
end

end

function suffix = key_suffix(key)
%KEY_SUFFIX The part of a sidecar filename that names which ROI it holds.
% A section's first ROI carries no label, because that is what
% MACRO_Batch_LineMeasure writes and what every dataset measured before a
% section could hold more than one ROI already has on disk. Rewriting those
% files under a new name would leave the originals behind as a second copy of
% the same ROI, so A keeps the macro's name and the letters after it are
% spelled out.

if string(key) == "A"
    suffix = "";
    return
end

suffix = "_" + string(key);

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
[obj.View, viewIndex] = adopt_paths(obj.View, stem, paths);

refresh_table_row(obj, viewIndex);

end

function [T, index] = adopt_paths(T, stem, paths)
%ADOPT_PATHS Record the new files on one catalog row.
% The ROI may be one the section did not have at all a moment ago, so it is
% added to the section's ROI list when it is not already on it, and the two
% path columns beside that list are filled in for it either way.

index = [];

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

function refresh_table_row(obj, viewIndex)
%REFRESH_TABLE_ROW Update the results table without disturbing the selection.
% REFRESHCATALOGTABLE would reset the selection to the first row and end the
% edit, so the cells that can change here are written in place instead.

if isempty(viewIndex) || isempty(obj.CatalogTable) || ~isvalid(obj.CatalogTable)
    return
end

data = obj.CatalogTable.Data;

if ~istable(data) || height(data) < viewIndex
    return
end

data.ROIs(viewIndex) = obj.describeRoiList(obj.View(viewIndex, :));
data.Status(viewIndex) = obj.View.Status(viewIndex);

obj.CatalogTable.Data = data;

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

if surface.written
    note = sprintf(" Brain surface at %.0f px written beside it.", surface.offset);
    return
end

note = " No brain surface marked.";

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
