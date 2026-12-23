function onLoadData(obj)
%ONLOADDATA Run COMBINE_VALUES_CSV and build the image catalog from its output.

% An open ROI edit is settled before anything else, while the catalog it
% belongs to is still loaded. Its tile is redrawn because the load can still
% stop short of replacing it.
if obj.RoiEditStem ~= ""
    editedStem = obj.RoiEditStem;

    if ~obj.exitRoiEdit(true)
        return
    end

    obj.refreshRoiEdit(editedStem);
end

rootPath = strtrim(obj.RootPath);
metadataPath = strtrim(obj.MetadataPath);

% The three tracker sources in the order they are preferred: the sheet read
% over the API is the most current and the only one a review can be written
% back to, the published copy is current and needs no credentials, and the CSV
% is whatever was last exported by hand. Only the first one that can be read
% is used, so the others stay configured as fallbacks rather than having to be
% cleared to get out of the way.
firstSource = obj.trackerInUse();

% The progress dialog of the load that is running is already on screen, so a
% second request has nothing to add to it.
if obj.Loading
    return
end

if rootPath == ""
    message = "Choose the folder that holds your sections first: Dataset > Root Folder.";

    obj.setWarning(message);
    uialert(obj.Fig, message, "No Root Folder");
    return
end

if ~isfolder(rootPath)
    obj.setError("Root folder does not exist: %s", rootPath);
    uialert(obj.Fig, "The root folder does not exist: " + rootPath + newline + ...
        "Choose it again under Dataset > Root Folder.", "Invalid Root Folder");
    return
end

% The CSV is only checked when it is the one that will be used. A stale path
% left over from before either sheet was configured is not worth refusing a
% load over, since nothing is going to read it.
if firstSource == "csv" && ~isfile(metadataPath)
    obj.setError("Tracker CSV does not exist: %s", metadataPath);
    uialert(obj.Fig, "The tracker CSV does not exist: " + metadataPath, "Invalid Tracker CSV");
    return
end

dlg = uiprogressdlg(obj.Fig, ...
    Title = "Loading Histology Dataset", ...
    Message = "Scanning for values files...", ...
    Cancelable = "on", ...
    Indeterminate = "off", ...
    Value = 0);

obj.Loading = true;
restoreMenu = onCleanup(@() restore_load_menu(obj, dlg));
obj.LoadMenu.Enable = "off";
obj.LoadButton.Enable = "off";

obj.setBusy("Loading %s ...", rootPath);

% What each values file is when it is read, for READPROFILE and EXPORTTABLE to
% tell whether the samples held here are still the file's.
valuesFiles = containers.Map("KeyType", "char", "ValueType", "any");

try
    combineArgs = { ...
        "continueOnError", true, ...
        "filenamePattern", obj.FilenamePattern, ...
        "progressFcn", @(i, n, f) note_values_file(dlg, valuesFiles, i, n, f), ...
        "cancelRequestedFcn", @() cancel_requested(obj, dlg, "values")};

    % The tracker is read before the values files are walked, so one that
    % cannot be reached is found out before the slow part of the load rather
    % than after it. The published copy arrives as a temporary CSV, which is
    % removed when this function returns, however it returns.
    tracker = read_tracker(obj, dlg);

    if tracker.download ~= ""
        downloadPath = tracker.download;
        removeDownload = onCleanup(@() delete(downloadPath)); %#ok<NASGU>
    end

    S = combine_values_csv(rootPath, tracker.args{:}, combineArgs{:});

    % Nothing on the browser has been replaced yet, so stopping here leaves
    % the dataset that was on screen exactly as it was.
    if S.summary.wasCancelled
        report_cancelled(obj);
        return
    end

    dlg.Indeterminate = "on";
    dlg.Message = "Cataloging images...";

    if isfield(S, "metadata") && isfield(S.metadata, "table")
        metadataTable = S.metadata.table;
    else
        metadataTable = table();
    end

    % The pattern is handed down rather than read from preferences inside the
    % catalog builder, so the same build can be run from a script against a
    % pattern the browser is not configured with.
    C = build_histology_image_catalog(rootPath, ...
        metadataTable = metadataTable, ...
        filenamePattern = obj.FilenamePattern);

    % The catalog is built without a break, so a press of Cancel during it is
    % only heard once the events waiting have been served.
    drawnow;

    if cancel_requested(obj, dlg, "images")
        report_cancelled(obj);
        return
    end

    S.valuesFiles = valuesFiles;

    obj.Data = S;
    obj.Catalog = C;
    clear_image_caches(obj);

    obj.refreshFilterChoices();
    obj.applyFilters();
    obj.savePreferences();

    [summary, level] = summarize_load(S, C, height(obj.View));

    summary = summary + " " + tracker.note;

    if tracker.degraded
        level = "warning";

        % Said twice on purpose. The status bar is where the load reports, but
        % a dataset that quietly comes up with half its columns blank is worth
        % interrupting for, and the columns are named where there is room to
        % name them.
        uialert(obj.Fig, tracker.note, "Tracker Not Read", Icon = "warning");
    end

    obj.pushStatus(level, "%s", summary);

catch ME
    obj.setError("Load failed: %s", ME.message);
    uialert(obj.Fig, ME.message, "Load Failed");
end

clear restoreMenu

end

function tf = cancel_requested(obj, dlg, stage)
%CANCEL_REQUESTED True once the load in progress has been called off.

tf = isvalid(dlg) && logical(dlg.CancelRequested);

if ~tf && ~isempty(obj.LoadCancelFcn)
    tf = logical(obj.LoadCancelFcn(stage));
end

end

function report_cancelled(obj)
%REPORT_CANCELLED Say that a cancelled load changed nothing.

if height(obj.Catalog) == 0
    obj.setWarning("Load cancelled. No dataset is loaded.");
    return
end

obj.setWarning("Load cancelled. The dataset shown before is unchanged.");

end

function clear_image_caches(obj)
%CLEAR_IMAGE_CACHES Drop everything read or worked out from the image files.
% A load is how a user picks up images exported again under the same names, so
% nothing measured or drawn after it may come from pixels read before it.

obj.ImageCache = containers.Map("KeyType", "char", "ValueType", "any");
obj.CacheOrder = strings(0, 1);
obj.PixelSizes = containers.Map("KeyType", "char", "ValueType", "double");
obj.ChannelProfileCache = containers.Map("KeyType", "char", "ValueType", "any");
obj.ChannelPages = {};
obj.ChannelPagesPath = "";

obj.MeasureImage = [];
obj.MeasureKey = "";
obj.MeasurePixelSize = NaN;
obj.MeasurePixelSizeSource = "";

obj.SharedContrastLimits = [];
obj.SharedContrastKey = "";

% The open Adjust Contrast window counts its histogram again.
if isfield(obj.ContrastUi, "SourceKey")
    obj.ContrastUi.SourceKey = "";
end

end

function tracker = read_tracker(obj, dlg)
%READ_TRACKER Read the first tracker source that can be read.
% A source that fails costs what only it can give rather than the whole
% dataset: everything the browser draws comes off the local disk, and a
% section with no plate number is still a section worth looking at. So each is
% caught on its own and the next one set is tried: the sheet over the API, the
% published copy, the CSV, and then no tracker at all.
%
% Returns
%   tracker: Struct with fields
%      - args: Arguments that hand the tracker to COMBINE_VALUES_CSV.
%      - download: Temporary CSV to delete after the load, or "".
%      - degraded: True when a source that is set could not be read.
%      - note: Which source was read, and what was lost, on one line.

tracker = struct("args", {{}}, "download", "", "degraded", false, "note", "");
problems = strings(1, 0);
sheetFailed = false;

if obj.SheetUrl ~= ""
    dlg.Message = "Reading the tracker from Google Sheets...";
    drawnow;

    try
        trackerTable = read_sheet_tracker(obj);

        tracker.args = {"metadataTable", trackerTable};
        tracker.note = sprintf("Tracker read from the '%s' tab.", obj.SheetTab);
        return
    catch sheetError
        sheetFailed = true;
        problems(end + 1) = one_line("Loaded without the Google Sheet tracker. " + ...
            string(sheetError.message));
    end
end

if obj.PublishedUrl ~= ""
    dlg.Message = "Downloading the published tracker...";
    drawnow;

    try
        tracker.download = string(fetch_published_tracker(obj.PublishedUrl));

        tracker.args = {"metadataCSV", tracker.download};
        tracker.note = "Tracker downloaded from the published sheet.";
    catch downloadError
        problems(end + 1) = one_line("Loaded without the published tracker. " + ...
            string(downloadError.message));
    end
end

metadataPath = strtrim(obj.MetadataPath);

% An exported copy of the same tracker is worth more than nothing even when it
% is a few edits behind the sheet. Which one was read is said either way,
% because the two disagree.
if tracker.download == "" && metadataPath ~= "" && isfile(metadataPath)
    tracker.args = {"metadataCSV", metadataPath};

    if isempty(problems)
        tracker.note = "Tracker read from the CSV " + metadataPath + ".";
    else
        tracker.note = "Read the tracker CSV instead: " + metadataPath + ".";
    end
elseif tracker.download == ""
    if isempty(problems)
        tracker.note = "No section tracker is set.";
    else
        dlg.Message = "Loading without the tracker...";
        drawnow;

        if metadataPath ~= ""
            problems(end + 1) = "The tracker CSV does not exist: " + metadataPath + ".";
        end

        tracker.note = "No tracker was read, so " + ...
            join(tracker_column_names(), ", ") + " are blank.";
    end
end

if isempty(problems)
    return
end

% Led with what happened to the load rather than with the failure, because the
% sentence lands on a status bar under a line saying how much was read and the
% reader's question is what they are looking at.
tracker.degraded = true;
tracker.note = join([problems, tracker.note], " ");

if sheetFailed
    tracker.note = tracker.note + ...
        " Reviews cannot be written until the Google Sheet can be read.";
end

end

function text = one_line(text)
%ONE_LINE Flatten a message of several paragraphs for the status bar.
% The tracker errors read as paragraphs of advice, which is right in a dialog
% and wrong on one line, so they are shown the same way in both places.

lines = strtrim(splitlines(text));
text = join(lines(lines ~= ""), " ");

end

function trackerTable = read_sheet_tracker(obj)
%READ_SHEET_TRACKER Fetch the tracker, saying plainly when it cannot be reached.
% The Sheets errors are precise about what is wrong but say it in Google's
% terms, so the one thing they cannot say is added here: which of the browser's
% settings to go and look at.

try
    tracker = obj.sheetTracker();
    trackerTable = tracker.metadataTable(refresh = true);
catch ME
    error("HistologyImageBrowser:SheetUnreadable", ...
        "Could not read the '%s' tab: %s\n\nCheck Dataset > Google Sheet " + ...
        "Tracker > Configure, and that the sheet is shared with the " + ...
        "service account.", obj.SheetTab, ME.message)
end

for iWarning = 1:numel(tracker.Warnings)
    obj.pushStatus("warning", "%s", tracker.Warnings(iWarning));
end

end

function names = tracker_column_names()
%TRACKER_COLUMN_NAMES Name the Sections columns only the tracker fills.
% Given as the headings on screen rather than as the catalog's variable names,
% because the heading is what the user is looking at when a column is empty.

fields = HistologyImageBrowser.TrackerColumns;
[known, spec] = ismember(fields, HistologyImageBrowser.CatalogColumnFields);

names = fields;
names(known) = HistologyImageBrowser.CatalogColumnHeadings(spec(known));

end

function note_values_file(dlg, valuesFiles, iFile, nFiles, filePath)
%NOTE_VALUES_FILE Keep what a values file is just before it is read, and say it is.
% VALUESFILES is a handle, so what is put in it is there for the caller.

valuesFiles(char(filePath)) = values_file_state(filePath); %#ok<NASGU>
update_progress(dlg, iFile, nFiles, filePath);

end

function update_progress(dlg, iFile, nFiles, filePath)
%UPDATE_PROGRESS Advance the progress dialog while values files are read.

if ~isvalid(dlg)
    return
end

dlg.Value = min(1, iFile / max(nFiles, 1));

[~, name, ext] = fileparts(char(filePath));
dlg.Message = sprintf("%d/%d: %s", iFile, nFiles, [name ext]);

end

function restore_load_menu(obj, dlg)
%RESTORE_LOAD_MENU Allow another load, and close the dialog of this one.

obj.Loading = false;

if isvalid(obj.LoadMenu)
    obj.LoadMenu.Enable = "on";
end

if isvalid(obj.LoadButton)
    obj.LoadButton.Enable = "on";
end

if isvalid(dlg)
    close(dlg);
end

end

function [text, level] = summarize_load(S, C, nShown)
%SUMMARIZE_LOAD Describe what was loaded, including anything that failed.
% The severity follows the content: anything skipped or unparsed is a warning,
% because the browser still opens and the gap is easy to miss otherwise.
% NSHOWN is how many sections the filters left in the table.

level = "success";

nSections = height(C);

if nSections == 0
    text = "No section images found under this folder. The browser looks for .czi files " + ...
        "and _proj, _mid or _composite exports; check Dataset > Root Folder.";
    level = "warning";
    return
end

nWithProfile = sum(C.NProfiles > 0);

text = sprintf("%d sections, %d with profile data. Values files: %d of %d read.", ...
    nSections, nWithProfile, S.summary.nSucceeded, S.summary.nDiscoveredFiles);

if S.summary.nFailed > 0
    text = text + " " + describe_failures(S);
    level = "warning";
end

[kept, ambiguous] = describe_kept(S);
text = text + kept;

if ambiguous
    level = "warning";
end

[notes, needsLook] = describe_notes(C);
text = text + notes;

if needsLook
    level = "warning";
end

nUnparsed = sum(~C.NameParsed);

if nUnparsed > 0
    text = text + sprintf(" %d filename(s) did not match the naming convention.", nUnparsed) + ...
        " Describe your naming under Dataset > Filename Pattern, then load again.";
    level = "warning";
end

if nShown < nSections
    text = text + sprintf(" Filters are hiding %d of %d sections; press Reset to show all.", ...
        nSections - nShown, nSections);
end

end

function [text, ambiguous] = describe_kept(S)
%DESCRIBE_KEPT Say which values files were read without a tracker row of their own, or passed over.
% A profile with no tracker row, or with several, is in the combined data with
% blank tracker columns. A second copy of a profile and a file with no samples
% are not in it. None of these is damaged, so they are told apart from failures.
%
% Returns
%   ambiguous: True when a file matched several tracker rows, which is the
%       tracker's to put right.

text = "";
ambiguous = false;
counts = S.summary;

if isfield(counts, "nUntracked") && counts.nUntracked > 0
    text = text + sprintf(" %d values file(s) have no tracker row; their tracker columns are blank.", ...
        counts.nUntracked);
end

if isfield(counts, "nAmbiguous") && counts.nAmbiguous > 0
    text = text + sprintf(" %d values file(s) match several tracker rows; their tracker columns are blank.", ...
        counts.nAmbiguous);
    ambiguous = true;
end

if isfield(counts, "nDuplicate") && counts.nDuplicate > 0
    text = text + sprintf(" %d second cop(ies) of a values file were passed over.", counts.nDuplicate);
end

if isfield(counts, "nEmpty") && counts.nEmpty > 0
    text = text + sprintf(" %d values file(s) hold no samples.", counts.nEmpty);
end

end

function [text, needsLook] = describe_notes(C)
%DESCRIBE_NOTES Count the sections the catalog has notes on, and name the column to read them in.
% Files left out of a section, and tracker rows that could not be told apart,
% need a look. A row matched by the start of its name may be meant that way.

text = "";
[pairing, tracker] = catalog_notes(C);
needsLook = any(pairing) || any(C.TrackerMatch == "ambiguous");

if any(pairing)
    text = text + sprintf(" %d section(s) have pairing notes; add the Pairing column to see them.", ...
        sum(pairing));
end

if any(tracker)
    text = text + sprintf(" %d section(s) have tracker notes; add the TrackerRow column to see them.", ...
        sum(tracker));
end

end

function text = describe_failures(S)
%DESCRIBE_FAILURES Say why values files were left out of the combined data.
% A file the tracker has no row for reads perfectly well, so it is counted
% apart from one that is damaged: the two are put right in different places.

nFailed = S.summary.nFailed;
identifiers = strings(0, 1);

if height(S.diagnostics) > 0
    failed = S.files.FileIndex(S.files.Status == "error");
    identifiers = string(S.diagnostics.Identifier(ismember(S.diagnostics.FileIndex, failed)));
end

counts = [ ...
    sum(identifiers == "combine_values_csv:NoMetadataMatch"), ...
    sum(identifiers == "combine_values_csv:MultipleMetadataMatches"), ...
    sum(identifiers == "combine_values_csv:InvalidFilename")];
counts(end + 1) = nFailed - sum(counts);

reasons = ["not in the tracker", "matching several tracker rows", ...
    "with a name that does not match the convention", "that could not be read"];

present = counts > 0;

text = sprintf("%d values file(s) left out of the combined data: ", nFailed) + ...
    join(string(counts(present)) + " " + reasons(present), ", ") + ".";

end
