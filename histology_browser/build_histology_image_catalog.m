function C = build_histology_image_catalog(rootPath, options)
% build_histology_image_catalog
%   C = build_histology_image_catalog(rootPath)
%   C = build_histology_image_catalog(rootPath, metadataTable = S.metadata.table)
%
% Build a one-row-per-section catalog of histology images found under a root
% folder. Each row collects every rendition of one acquisition (raw .czi,
% _proj, _mid, _composite), every Fiji line ROI sidecar, and any associated
% *values.csv profiles, then joins the section tracker metadata.
%
% A section may hold more than one line ROI. The .roi and values.csv files of
% one ROI share the label in their filenames, so they are paired on it and
% reported as three parallel columns: RoiKeys, RoiPaths, and RoiValues, one
% entry each per ROI. The section's first ROI is written without a label by
% MACRO_Batch_LineMeasure, and is filed under "A".
%
% The key belongs to the projection's files. A sidecar of another rendition
% that shares its key is left out, and so is a second file of the same
% rendition: whatever is left out, or could not be paired, is named in the
% PairingNote column, which is "" when there is nothing to say. NProfiles and
% ValuesPaths cover the values files listed in RoiValues and no others.
%
% Renditions are commonly written both beside the section folder and inside
% it. Both are discovered, and the copy stored in the section folder itself is
% preferred because that is where the ROI and values sidecars live. Crops
% written by CROP_ROI_IMAGE (names ending in _roiCropped) are left out: they are
% cut from a rendition, not sections of their own.
%
% The projections of MAKE_CZI_PROJECTIONS (_proj-max, _proj-sum, ...) are left
% out, with any sidecar measured from one: they are not a rendition the browser
% shows, and must neither add a section nor stand in for its _proj image.
%
% Parameters
%   rootPath: Root folder to scan recursively.
%   options.metadataTable: Section tracker table, e.g. S.metadata.table from
%     COMBINE_VALUES_CSV. Joined by image filename stem.
%   options.imageFilenameColumn: Tracker column holding image filenames.
%   options.includeMissing: Also emit a row for each tracker entry that has no
%     image on disk. Off by default because a shared tracker usually spans far
%     more subjects than any one root folder holds; turn it on to audit gaps.
%   options.filenamePattern: Named-capture regular expression PARSE_HISTOLOGY_
%     FILENAME uses in place of the built-in naming convention. Empty (the
%     default) keeps the convention, so an existing call is unchanged.
%
% Returns
%   C: Table with one row per image stem, sorted by subject and section.
%      Path columns are "" when that rendition is absent. A root folder with
%      nothing in it gives the same columns and no rows.
%      How the tracker was joined is in TrackerMatch ("exact", "prefix",
%      "ambiguous", or "" when no row matched; see MATCH_TRACKER_ROW),
%      TrackerShare (how many sections joined to the same tracker row, 0 when
%      none), TrackerFilename and TrackerUpdated (that row's Image Filename
%      and Last Updated text), and TrackerMeasuredText (its Measured cell as
%      typed). A section that several rows match gets no annotations and no
%      TrackerUid, and a warning names it.
%      AtlasPlateText is the plate as typed; AtlasPlate is NaN when that is
%      not a plain number.
%      NSurfaceMarks is how many of the section's ROIs have a brain surface
%      mark file beside their .roi (see SURFACE_MARK_PATH). The files are
%      counted by name and not read, so one that is damaged, or was made for
%      an earlier line, counts too.
%      The columns are the same whatever the pattern: tokens it names beyond
%      the known components are parsed but not added as columns, because the
%      browser's filters, sort order, and table view all name their columns,
%      and a catalog whose shape changed with the pattern would break them.
%
% See also PARSE_HISTOLOGY_FILENAME, COMBINE_VALUES_CSV,
% HISTOLOGYIMAGEBROWSER.

arguments
    rootPath (1,1) string
    options.metadataTable table = table()
    options.imageFilenameColumn (1,1) string = "Image Filename"
    options.includeMissing (1,1) logical = false
    options.filenamePattern (1,1) string = ""
end

if ~isfolder(rootPath)
    error("build_histology_image_catalog:InvalidRootPath", ...
        "rootPath is not a valid folder: %s", rootPath)
end

F = scan_files(rootPath, options.filenamePattern);

if isempty(F)
    stems = strings(0, 1);
else
    stems = unique(F.Stem);
end

rows = build_rows(F, stems, options.filenamePattern, find_surface_marks(rootPath));
rows = attach_metadata(rows, options.metadataTable, options.imageFilenameColumn, ...
    options.includeMissing, options.filenamePattern);

if isempty(rows)
    C = struct2table(empty_row_struct(), "AsArray", true);
    C(1, :) = [];
    return
end

C = struct2table(rows, "AsArray", true);
C = sortrows(C, ["SubjectID", "SampleID", "SectionID", "Hemisphere", "Stain"]);

end

function F = scan_files(rootPath, filenamePattern)
%SCAN_FILES Discover images and sidecars, and parse each filename.

patterns = ["*.tif", "*.tiff", "*.png", "*.czi", "*.roi", "*values.csv"];
listing = [];

for iPattern = 1:numel(patterns)
    thisListing = dir(fullfile(rootPath, "**", patterns(iPattern)));

    if ~isempty(thisListing)
        listing = [listing; thisListing]; %#ok<AGROW>
    end
end

if isempty(listing)
    F = table();
    return
end

listing = listing(~[listing.isdir]);

nFiles = numel(listing);
folder = strings(nFiles, 1);
name = strings(nFiles, 1);
stem = strings(nFiles, 1);
variant = strings(nFiles, 1);
roiLabel = strings(nFiles, 1);
kind = strings(nFiles, 1);
nameParsed = false(nFiles, 1);

for iFile = 1:nFiles
    folder(iFile) = string(listing(iFile).folder);
    name(iFile) = string(listing(iFile).name);

    info = parse_histology_filename(name(iFile), pattern = filenamePattern);

    stem(iFile) = info.stem;
    variant(iFile) = info.variant;
    roiLabel(iFile) = info.roi;
    nameParsed(iFile) = info.isValid;
    kind(iFile) = classify_kind(name(iFile));
end

F = table(folder, name, stem, variant, roiLabel, kind, nameParsed, ...
    VariableNames = ["Folder", "Name", "Stem", "Variant", "RoiLabel", "Kind", "NameParsed"]);

F = F(~startsWith(F.Variant, "proj-"), :);

% Overlapping scan patterns (*.tif and *.tiff on a case-insensitive
% filesystem) would otherwise double-count renditions.
[~, uniqueIdx] = unique(fullfile(F.Folder, F.Name));
F = F(sort(uniqueIdx), :);

F = F(F.Variant ~= "crop", :);

end

function markPaths = find_surface_marks(rootPath)
%FIND_SURFACE_MARKS List the brain surface mark files under the root.
% Kept out of the scan above, because a mark belongs to a .roi file rather than
% to a section and its name is not one the parser reads.

listing = dir(fullfile(rootPath, "**", "*_surface.json"));
markPaths = strings(numel(listing), 1);

for iFile = 1:numel(listing)
    markPaths(iFile) = fullfile(string(listing(iFile).folder), string(listing(iFile).name));
end

end

function nMarks = count_surface_marks(roiPaths, markPaths)
%COUNT_SURFACE_MARKS Count the ROIs that have a mark file beside their .roi.

nMarks = 0;

for iRoi = 1:numel(roiPaths)
    if roiPaths(iRoi) ~= "" && ismember(surface_mark_path(roiPaths(iRoi)), markPaths)
        nMarks = nMarks + 1;
    end
end

end

function kind = classify_kind(name)
%CLASSIFY_KIND Sort a discovered file into image, roi, or values.

[~, ~, ext] = fileparts(name);
ext = lower(string(ext));

if ext == ".roi"
    kind = "roi";
elseif ext == ".csv"
    kind = "values";
else
    kind = "image";
end

end

function rows = build_rows(F, stems, filenamePattern, markPaths)
%BUILD_ROWS Collapse discovered files into one row per stem.

rows = empty_row_struct();
rows(:) = [];

if isempty(stems)
    return
end

rows = repmat(empty_row_struct(), numel(stems), 1);

for iStem = 1:numel(stems)
    thisStem = stems(iStem);
    Fs = F(F.Stem == thisStem, :);

    info = parse_histology_filename(thisStem, pattern = filenamePattern);

    rows(iStem).Stem = thisStem;
    rows(iStem).SubjectID = info.SubjectID;
    rows(iStem).SampleID = info.SampleID;
    rows(iStem).SectionID = info.SectionID;
    rows(iStem).Hemisphere = info.Hemisphere;
    rows(iStem).Stain = info.Stain;
    rows(iStem).ZPlane = info.ZPlane;
    rows(iStem).DateCode = info.DateCode;
    rows(iStem).ImageNumber = info.ImageNumber;
    rows(iStem).Protocol = info.Protocol;
    rows(iStem).Series = info.Series;
    rows(iStem).NameParsed = info.isValid;

    images = Fs(Fs.Kind == "image", :);

    rows(iStem).ProjPath = pick_preferred(images(images.Variant == "proj", :), thisStem);
    rows(iStem).MidPath = pick_preferred(images(images.Variant == "mid", :), thisStem);
    rows(iStem).CompositePath = pick_preferred(images(images.Variant == "composite", :), thisStem);
    rows(iStem).RawPath = pick_preferred(images(images.Variant == "raw", :), thisStem);

    variants = ["proj", "mid", "composite", "raw"];
    present = [rows(iStem).ProjPath, rows(iStem).MidPath, ...
        rows(iStem).CompositePath, rows(iStem).RawPath] ~= "";
    rows(iStem).Variants = join_or_empty(variants(present));
    rows(iStem).NVariants = sum(present);

    roiFiles = Fs(Fs.Kind == "roi", :);
    values = Fs(Fs.Kind == "values", :);

    [R, pairingNote] = collect_rois(roiFiles, values, thisStem, ...
        rows(iStem).ProjPath ~= "");

    % Kept as the section's primary ROI file, which is what settles the folder
    % a section belongs to. The full list is in RoiPaths.
    rows(iStem).RoiPath = pick_preferred(listed_files(roiFiles, R.roiPaths), thisStem);

    rows(iStem).RoiKeys = {R.keys};
    rows(iStem).RoiPaths = {R.roiPaths};
    rows(iStem).RoiValues = {R.valuesPaths};
    rows(iStem).NRois = numel(R.keys);
    rows(iStem).NSurfaceMarks = count_surface_marks(R.roiPaths, markPaths);

    hasValues = R.valuesPaths ~= "";
    rows(iStem).ValuesPaths = {reshape(R.valuesPaths(hasValues), [], 1)};
    rows(iStem).ROILabels = {reshape(R.keys(hasValues), [], 1)};
    rows(iStem).NProfiles = sum(hasValues);
    rows(iStem).ROI = join_or_empty(R.keys);
    rows(iStem).PairingNote = pairingNote;

    rows(iStem).Folder = resolve_folder(rows(iStem), Fs);
    rows(iStem).Status = resolve_status(rows(iStem));
end

end

function row = empty_row_struct()
%EMPTY_ROW_STRUCT Build one blank catalog row.

row = struct( ...
    "Stem", "", "SubjectID", "", "SampleID", "", "SectionID", "", ...
    "Hemisphere", "", "Stain", "", "ZPlane", "", "DateCode", "", ...
    "ImageNumber", "", "Protocol", "", "Series", "", "NameParsed", false, ...
    "ProjPath", "", "MidPath", "", "CompositePath", "", "RawPath", "", ...
    "Variants", "", "NVariants", 0, "RoiPath", "", ...
    "RoiKeys", {strings(0, 1)}, "RoiPaths", {strings(0, 1)}, ...
    "RoiValues", {strings(0, 1)}, "NRois", 0, "NSurfaceMarks", 0, ...
    "ValuesPaths", {strings(0, 1)}, "ROILabels", {strings(0, 1)}, ...
    "NProfiles", 0, "ROI", "", "PairingNote", "", "Folder", "", "Status", "no image", ...
    "InTracker", false, "AtlasPlate", NaN, "Content", "", "Slide", "", ...
    "SliceID", "", "ImageDate", "", "LaserPower", "", "Notes", "", ...
    "ProcessingID", "", "TrackerUid", "", "Measured", false, ...
    "AtlasPlateText", "", "TrackerMatch", "", "TrackerShare", 0, ...
    "TrackerFilename", "", "TrackerUpdated", "", "TrackerMeasuredText", "");

end

function [R, note] = collect_rois(roiFiles, values, stem, hasProjection)
%COLLECT_ROIS Pair every .roi file of a section with its values file.
% A section may carry several line ROIs, and the two sidecars belonging to one
% of them are tied together only by the label in their filenames. Both lists
% are keyed on that label so an ROI is one entry however many of its two files
% happen to exist: a line drawn but never measured, and a profile whose .roi
% was lost, are both still ROIs the browser can name and show.
%
% A line and its profile come from one rendition, so each rendition's sidecars
% are paired among themselves. The projection goes first and keeps its keys. A
% sidecar of another rendition under a key already taken is not that ROI, and
% is left out with a note rather than shown in its place.
%
% Returns
%   R: Struct with parallel fields keys, roiPaths, and valuesPaths. A path is
%      "" when that half of the pair is absent.
%   note: What was left out or could not be paired, "" when nothing was.

R = struct( ...
    "keys", strings(0, 1), ...
    "roiPaths", strings(0, 1), ...
    "valuesPaths", strings(0, 1));
notes = strings(0, 1);

renditions = unique(["proj"; "mid"; "composite"; "raw"; ...
    roiFiles.Variant; values.Variant], "stable");

for iRendition = 1:numel(renditions)
    rendition = renditions(iRendition);

    [P, pairNotes] = pair_rendition(roiFiles(roiFiles.Variant == rendition, :), ...
        values(values.Variant == rendition, :), stem);
    notes = [notes; pairNotes]; %#ok<AGROW>

    for iKey = 1:numel(P.keys)
        key = P.keys(iKey);

        if ismember(key, R.keys)
            leftOut = [P.roiPaths(iKey); P.valuesPaths(iKey)];
            leftOut = leftOut(leftOut ~= "");

            notes(end + 1, 1) = "ROI " + key + ": " ...
                + join(short_names(leftOut, stem)', " and ") ...
                + " not listed, another rendition (" + rendition + ")"; %#ok<AGROW>
            continue
        end

        R.keys(end + 1, 1) = key;
        R.roiPaths(end + 1, 1) = P.roiPaths(iKey);
        R.valuesPaths(end + 1, 1) = P.valuesPaths(iKey);

        if rendition ~= "proj" && hasProjection
            notes(end + 1, 1) = "ROI " + key + ": its files are of the " + rendition ...
                + " rendition, not the projection"; %#ok<AGROW>
        end
    end
end

if ~isempty(R.keys)
    [~, order] = ismember(order_roi_keys(R.keys), R.keys);
    R.keys = R.keys(order);
    R.roiPaths = R.roiPaths(order);
    R.valuesPaths = R.valuesPaths(order);
end

note = "";

if ~isempty(notes)
    note = join(notes', "; ");
end

end

function [P, notes] = pair_rendition(roiFiles, values, stem)
%PAIR_RENDITION Pair the .roi and values files of one rendition by their key.

roiKeys = roi_keys_of(roiFiles.RoiLabel);
valuesKeys = roi_keys_of(values.RoiLabel);

[roiKeys, notes] = adopt_unlabelled_roi(roiKeys, string(roiFiles.RoiLabel(:)), ...
    valuesKeys, short_names(roiFiles.Name, stem));

keys = unique([roiKeys; valuesKeys]);

P = struct( ...
    "keys", keys, ...
    "roiPaths", strings(numel(keys), 1), ...
    "valuesPaths", strings(numel(keys), 1));

for iKey = 1:numel(keys)
    key = keys(iKey);

    % An ROI's own files are written without a label for A, so that name wins
    % over one that spells it out. The .roi then follows the profile, so the
    % two halves shown are the two that were written together.
    [P.valuesPaths(iKey), label, valuesNotes] = ...
        pick_sidecar(values(valuesKeys == key, :), stem, "", key);
    [P.roiPaths(iKey), ~, roiNotes] = ...
        pick_sidecar(roiFiles(roiKeys == key, :), stem, label, key);

    notes = [notes; valuesNotes; roiNotes]; %#ok<AGROW>
end

end

function [selected, label, notes] = pick_sidecar(candidates, stem, wantedLabel, key)
%PICK_SIDECAR Choose the one file an ROI shows, and name the ones it does not.
% Files are preferred by label first and by folder second, because a line
% beside the wrong profile is worse than a copy from the wrong folder.
% COMBINE_VALUES_CSV ranks the copies of a profile the same way.
%
% Returns
%   selected: The file's path, "" when there is none.
%   label: The label in its filename, WANTEDLABEL when there is no file.
%   notes: One line for each file left out.

selected = "";
label = wantedLabel;
notes = strings(0, 1);

if height(candidates) == 0
    return
end

order = rank_sidecar_copies(candidates.Folder, candidates.RoiLabel, stem, wantedLabel);
iSelected = order(1);

selected = string(fullfile(candidates.Folder(iSelected), candidates.Name(iSelected)));
label = candidates.RoiLabel(iSelected);
selectedName = candidates.Name(iSelected);

for iFile = setdiff(1:height(candidates), iSelected)
    name = candidates.Name(iFile);

    if name == selectedName
        notes(end + 1, 1) = "ROI " + key + ": another copy of " + short_names(name, stem) ...
            + " in " + candidates.Folder(iFile) + " not listed"; %#ok<AGROW>
    else
        notes(end + 1, 1) = "ROI " + key + ": " + short_names(name, stem) ...
            + " not listed, " + short_names(selectedName, stem) + " has the same key"; %#ok<AGROW>
    end
end

end

function names = short_names(names, stem)
%SHORT_NAMES Drop the folder and the stem, leaving the part that tells a section's files apart.

names = string(names(:));

for iName = 1:numel(names)
    [~, base, ext] = fileparts(names(iName));
    name = base + ext;

    if strlength(name) > strlength(stem) && startsWith(name, stem)
        name = extractAfter(name, strlength(stem));
    end

    names(iName) = name;
end

end

function files = listed_files(files, paths)
%LISTED_FILES Keep the files whose path is one of those a section lists.

if height(files) == 0
    return
end

files = files(ismember(string(fullfile(files.Folder, files.Name)), paths), :);

end

function [roiKeys, notes] = adopt_unlabelled_roi(roiKeys, rawLabels, valuesKeys, names)
%ADOPT_UNLABELLED_ROI Give an unlabelled .roi file to the profile it measured.
%
% MACRO_Batch_LineMeasure used to write the .roi as "<base>_roi.roi" whatever
% region it was run for, while the values file got the region's suffix. A
% section measured that way therefore has an unlabelled .roi and a values file
% called something like "_ACxvalues.csv", and taking the two labels at face
% value would split one line into two ROIs, one with no profile and one with
% no geometry.
%
% So an unlabelled .roi that has no profile under its own key is handed to the
% profile that has no .roi under its own -- they can only have come from the
% same line. With more than one such profile it could be the line of any of
% them, so it is given to none and that is noted. A .roi that was labelled is
% never reassigned, because its label says which ROI it belongs to.

notes = strings(0, 1);
unlabelled = rawLabels == "";

if ~any(unlabelled) || ismember("A", valuesKeys)
    return
end

orphans = order_roi_keys(unique(valuesKeys(~ismember(valuesKeys, roiKeys))));

if isempty(orphans)
    return
end

if numel(orphans) > 1
    notes = names(find(unlabelled, 1)) + " not paired, it could be the line of " ...
        + join(orphans', " or ");
    return
end

roiKeys(unlabelled) = orphans;

end

function keys = order_roi_keys(keys)
%ORDER_ROI_KEYS Put the lettered keys first, in order, then any named ones.
% The letters are what a section's ROIs are called when nobody has renamed
% them, so they lead; a label the macro was given by hand sorts after them
% rather than in among them.

keys = string(keys(:));

isLetter = strlength(keys) == 1;
keys = [sort(keys(isLetter)); sort(keys(~isLetter))];

end

function keys = roi_keys_of(labels)
%ROI_KEYS_OF Reduce a column of filename ROI labels to the keys they file under.

labels = string(labels(:));
keys = strings(numel(labels), 1);

for iLabel = 1:numel(labels)
    keys(iLabel) = histology_roi_key(labels(iLabel));
end

end

function selected = pick_preferred(candidates, stem)
%PICK_PREFERRED Choose one file, favoring the copy inside the section folder.

selected = "";

if isempty(candidates) || height(candidates) == 0
    return
end

order = rank_sidecar_copies(candidates.Folder, strings(height(candidates), 1), stem);
selected = string(fullfile(candidates.Folder(order(1)), candidates.Name(order(1))));

end

function folder = resolve_folder(row, Fs)
%RESOLVE_FOLDER Choose the canonical folder for a stem.

candidates = [row.ProjPath, row.RoiPath, row.MidPath, row.CompositePath, row.RawPath];
candidates = candidates(candidates ~= "");

if ~isempty(candidates)
    folder = string(fileparts(candidates(1)));
    return
end

if height(Fs) > 0
    folder = Fs.Folder(1);
    return
end

folder = "";

end

function status = resolve_status(row)
%RESOLVE_STATUS Summarize what is available for a stem.

if row.NVariants == 0
    status = "no image";
elseif ~row.NameParsed
    status = "unparsed name";
elseif row.NProfiles > 0
    status = "image + profile";
else
    status = "image only";
end

end

function s = join_or_empty(values)
%JOIN_OR_EMPTY Join string values with commas, tolerating an empty input.

values = string(values(:))';

if isempty(values)
    s = "";
    return
end

s = join(values, ", ");

end

function rows = attach_metadata(rows, metadataTable, imageFilenameColumn, includeMissing, filenamePattern)
%ATTACH_METADATA Join tracker rows onto the catalog by filename stem.

if isempty(metadataTable) || width(metadataTable) == 0
    return
end

varNames = string(metadataTable.Properties.VariableNames);

if ~ismember(imageFilenameColumn, varNames)
    return
end

trackerStems = normalize_stems(metadataTable.(char(imageFilenameColumn)), filenamePattern);
matched = false(numel(trackerStems), 1);
joinedRow = zeros(numel(rows), 1);
isAmbiguous = false(numel(rows), 1);

for iRow = 1:numel(rows)
    [idx, state, candidates] = match_tracker_row(trackerStems, rows(iRow).Stem);

    if state == "none"
        continue
    end

    matched(candidates) = true;
    rows(iRow).TrackerMatch = state;

    % Which of the rows is this section's cannot be told, so none is copied.
    if state == "ambiguous"
        isAmbiguous(iRow) = true;
        continue
    end

    joinedRow(iRow) = idx;
    rows(iRow) = copy_tracker_fields(rows(iRow), metadataTable, idx, imageFilenameColumn);
end

for iRow = find(joinedRow > 0)'
    rows(iRow).TrackerShare = sum(joinedRow == joinedRow(iRow));
end

if any(isAmbiguous)
    warn_ambiguous(string({rows(isAmbiguous).Stem}));
end

if ~includeMissing || all(matched)
    return
end

% Blank tracker rows carry no filename, so they describe no section at all.
missingIdx = find(~matched & trackerStems ~= "");

if isempty(missingIdx)
    return
end

extraRows = repmat(empty_row_struct(), numel(missingIdx), 1);

for iMissing = 1:numel(missingIdx)
    idx = missingIdx(iMissing);
    thisStem = trackerStems(idx);

    info = parse_histology_filename(thisStem, pattern = filenamePattern);

    extraRows(iMissing).Stem = thisStem;
    extraRows(iMissing).SubjectID = info.SubjectID;
    extraRows(iMissing).SampleID = info.SampleID;
    extraRows(iMissing).SectionID = info.SectionID;
    extraRows(iMissing).Hemisphere = info.Hemisphere;
    extraRows(iMissing).Stain = info.Stain;
    extraRows(iMissing).ZPlane = info.ZPlane;
    extraRows(iMissing).DateCode = info.DateCode;
    extraRows(iMissing).ImageNumber = info.ImageNumber;
    extraRows(iMissing).Protocol = info.Protocol;
    extraRows(iMissing).Series = info.Series;
    extraRows(iMissing).NameParsed = info.isValid;
    extraRows(iMissing).TrackerMatch = "exact";
    extraRows(iMissing).TrackerShare = 1;
    extraRows(iMissing) = copy_tracker_fields(extraRows(iMissing), metadataTable, idx, ...
        imageFilenameColumn);
end

rows = [rows; extraRows];

end

function warn_ambiguous(stems)
%WARN_AMBIGUOUS Name the sections that more than one tracker row matches.

maxNamed = 20;
listed = join(stems(1:min(numel(stems), maxNamed)), newline + "  ");

if numel(stems) > maxNamed
    listed = listed + newline + sprintf("  and %d more", numel(stems) - maxNamed);
end

warning("build_histology_image_catalog:AmbiguousTrackerMatch", ...
    "%d section(s) match more than one tracker row and were left without tracker " + ...
    "annotations. Give each image one row in the tracker:\n  %s", numel(stems), listed);

end

function row = copy_tracker_fields(row, metadataTable, idx, imageFilenameColumn)
%COPY_TRACKER_FIELDS Copy the known tracker columns onto a catalog row.

row.InTracker = true;

row.AtlasPlate = tracker_number(metadataTable, idx, "Atlas Plate #");
row.AtlasPlateText = tracker_text(metadataTable, idx, "Atlas Plate #");
row.Content = tracker_text(metadataTable, idx, "Content");
row.Slide = tracker_text(metadataTable, idx, "Slide #");
row.SliceID = tracker_text(metadataTable, idx, "Slice ID");
row.ImageDate = tracker_text(metadataTable, idx, "Image Date");
row.LaserPower = tracker_text(metadataTable, idx, "Laser power");
row.Notes = tracker_text(metadataTable, idx, "Notes");
row.ProcessingID = tracker_text(metadataTable, idx, "Processing ID");

% Carried so a write can be aimed back at the tracker row this came from. The
% join is by filename stem and tolerates a tracker entry being a prefix of the
% image name, which is fine for reading but too loose to write through: the
% identifier says exactly which row, with no matching to redo. The filename, the
% time stamp and the Measured cell's own text are what that row held when it was
% loaded.
row.TrackerUid = tracker_text(metadataTable, idx, SectionTracker.UidColumn);
row.TrackerFilename = tracker_text(metadataTable, idx, imageFilenameColumn);
row.TrackerUpdated = tracker_text(metadataTable, idx, SectionTracker.UpdatedColumn);
row.TrackerMeasuredText = tracker_text(metadataTable, idx, SectionTracker.MeasuredColumn);
row.Measured = SectionTracker.isMeasured( ...
    tracker_text(metadataTable, idx, SectionTracker.MeasuredColumn));

if row.Hemisphere == ""
    row.Hemisphere = tracker_text(metadataTable, idx, "Hemisphere");
end

end

function value = tracker_text(metadataTable, idx, columnName)
%TRACKER_TEXT Read one tracker cell as text, tolerating absent columns.

value = "";

if ~ismember(columnName, string(metadataTable.Properties.VariableNames))
    return
end

raw = metadataTable.(char(columnName))(idx);

if iscell(raw)
    raw = raw{1};
end

if isempty(raw)
    return
end

if isnumeric(raw)
    if isnan(raw(1))
        return
    end

    value = string(num2str(raw(1)));
    return
end

if ismissing(raw)
    return
end

value = strtrim(string(raw));

end

function value = tracker_number(metadataTable, idx, columnName)
%TRACKER_NUMBER Read one tracker cell as a number, tolerating absent columns.
% Text counts only when it is one plain number. STR2DOUBLE alone would read
% "20,21" as 2021.

value = NaN;

if ~ismember(columnName, string(metadataTable.Properties.VariableNames))
    return
end

raw = metadataTable.(char(columnName))(idx);

if iscell(raw)
    raw = raw{1};
end

if isempty(raw)
    return
end

if isnumeric(raw)
    value = double(raw(1));
    return
end

text = string(raw);

if ~ismissing(text) && ~isempty(regexp(text, "^\s*[-+]?\d+(\.\d+)?\s*$", "once"))
    value = str2double(text);
end

end

function stems = normalize_stems(names, filenamePattern)
%NORMALIZE_STEMS Reduce tracker filenames to comparable stems.

names = string(names(:));
stems = strings(size(names));

for iName = 1:numel(names)
    stems(iName) = tracker_image_stem(names(iName), filenamePattern);
end

end
