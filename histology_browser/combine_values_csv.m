function S = combine_values_csv(rootPath, options)
% combine_values_csv
%   S = combine_values_csv()
%   S = combine_values_csv(rootPath)
%   S = combine_values_csv(rootPath, metadataCSV = metadataPath)
%   S = combine_values_csv(rootPath, metadataTable = trackerTable)
%   S = combine_values_csv(rootPath, outCSV = outPath)
%
% Build a structured dataset from all *_values.csv files under a root folder.
% The output includes a combined table, per-file tracking, and diagnostics for
% skipped/error files so higher-level tools can continue on partial failures.
%
% Filenames are read by PARSE_HISTOLOGY_FILENAME and tracker rows are found by
% MATCH_TRACKER_ROW, the same two BUILD_HISTOLOGY_IMAGE_CATALOG uses. A file
% that no tracker row matches, or more than one, is still combined, with
% missing values in the tracker columns and a row in diagnostics. A profile
% found twice, beside a section folder and inside it, is combined once, from
% the copy RANK_SIDECAR_COPIES puts first, which is the one the catalog lists.
% When that copy has no samples or cannot be read, the next one is combined and
% diagnostics names both. A file whose columns are not distance_pixel_index and
% intensity is an error for that file only.
%
% A tracker CSV is read as text, as SECTIONTRACKER reads the sheet, so slide
% "03" and dates come out as they were typed.
%
% Parameters
%   rootPath: Root folder containing values CSV files.
%   options.outCSV: Optional path to write the combined table (.txt is added
%     to a name with no extension, as WRITETABLE does). A file
%     written there keeps its provenance in a .provenance folder beside it
%     (histdb.Run, "histology_analysis/combine_values_csv"): the values files
%     combined and the tracker CSV, with their SHA-256 as they were when they
%     were read, the file written, how many files were combined and how many
%     were not (the counts in summary),
%     and the path and message of each that could not be read.
%     A combine that stopped before the last file (cancelled, or an error
%     with continueOnError = false) is recorded as failed, with how many
%     files the written table holds. Without outCSV nothing is recorded.
%   options.metadataCSV: Optional metadata tracker CSV path.
%   options.metadataTable: Optional tracker already in memory, as from
%     SECTIONTRACKER when the tracker is read from Google Sheets. Takes
%     precedence over metadataCSV when both are given.
%   options.filenamePattern: Named-capture regular expression for
%     PARSE_HISTOLOGY_FILENAME. Empty (the default) is the built-in convention.
%   options.continueOnError: Continue processing after file-level errors.
%   options.progressFcn: Optional callback progressFcn(iFile,nFiles,filePath),
%     where iFile counts the files in the order they are read.
%   options.cancelRequestedFcn: Optional callback that returns true to cancel.
%
% Returns
%   S: Struct with fields
%      - combined: Combined row-wise table across successfully processed files.
%      - files: Table describing each discovered file and processing result.
%        Status is "ok" (in combined), "error", "duplicate" (another copy of
%        the profile is in combined), "empty" (no samples), "cancelled", or
%        "pending" (not reached).
%      - diagnostics: Table of warnings/errors per file.
%      - metadata: Struct containing metadata load details.
%      - summary: Struct with aggregate counts and cancellation state.
%        nSucceeded counts every file in combined; nUntracked (no tracker
%        row) and nAmbiguous (more than one) are among those. nFailed,
%        nDuplicate, and nEmpty are not in combined.
%      - options: Resolved option values used for processing.

arguments
    rootPath (1,1) string = ""
    options.outCSV (1,1) string = ""
    options.metadataCSV (1,1) string = ""
    options.metadataTable table = table()
    options.filenamePattern (1,1) string = ""
    options.continueOnError (1,1) logical = true
    options.progressFcn = []
    options.cancelRequestedFcn = []
end

rootPath = resolve_root_path(rootPath);

if rootPath == ""
    S = initialize_output_struct(rootPath, options, load_metadata("", table(), ""));
    return
end

resolvedOptions = options;
resolvedOptions.outCSV = string(options.outCSV);
resolvedOptions.metadataCSV = string(options.metadataCSV);

% What each file is just before it is read, for the provenance record: a file
% rewritten while the combine goes on is then recorded as it was read.
readAs = histdb.fingerprint();

if resolvedOptions.outCSV ~= "" && resolvedOptions.metadataCSV ~= ""
    readAs = histdb.fingerprint(resolvedOptions.metadataCSV);
end

metadataInfo = load_metadata(resolvedOptions.metadataCSV, options.metadataTable, ...
    options.filenamePattern);
% Match both "<base>_values.csv" and "<base>_proj_<ROI>values.csv", since the
% Fiji line-measure macro's suffix prompt does not always include the "_".
files = dir(fullfile(rootPath, "**", "*values.csv"));

S = initialize_output_struct(rootPath, resolvedOptions, metadataInfo);

if isempty(files)
    S.summary.nDiscoveredFiles = 0;
    return
end

nFiles = numel(files);
S.summary.nDiscoveredFiles = nFiles;

% Only a combine that writes a file is a run with something to record.
run = [];

if resolvedOptions.outCSV ~= ""
    run = histdb.Run("histology_analysis/combine_values_csv", ...
        Parameters = struct("continueOnError", resolvedOptions.continueOnError, ...
        "filenamePattern", resolvedOptions.filenamePattern), ...
        MetadataSource = struct("kind", metadataInfo.source));
end

fileTables = cell(nFiles, 1);
fileRows = initialize_file_rows(nFiles);
diagRows = initialize_diag_rows(max(nFiles, 1));

[readOrder, profileOf] = find_preferred_copies(files, resolvedOptions.filenamePattern);
combinedCopy = zeros(nFiles, 1);

nSucceeded = 0;
nFailed = 0;
nCancelled = 0;
nDuplicate = 0;
nEmpty = 0;
nUntracked = 0;
nAmbiguous = 0;
diagCount = 0;

for iStep = 1:nFiles
    iFile = readOrder(iStep);
    thisFilePath = string(fullfile(files(iFile).folder, files(iFile).name));
    thisFileName = string(files(iFile).name);

    fileRows(iFile).FileIndex = iFile;
    fileRows(iFile).FilePath = thisFilePath;
    fileRows(iFile).Filename = thisFileName;

    if has_callback(resolvedOptions.progressFcn)
        resolvedOptions.progressFcn(iStep, nFiles, thisFilePath);
    end

    if should_cancel(resolvedOptions.cancelRequestedFcn)
        nCancelled = nCancelled + 1;
        fileRows(iFile).Status = "cancelled";
        fileRows(iFile).Message = "Cancelled by request.";

        diagCount = diagCount + 1;
        diagRows(diagCount) = make_diagnostic_row(iFile, thisFilePath, thisFileName, ...
            "combine_values_csv:Cancelled", "Cancelled by request.", "cancel");
        break
    end

    if combinedCopy(profileOf(iFile)) > 0
        kept = files(combinedCopy(profileOf(iFile)));
        message = describe_duplicate(thisFilePath, string(fullfile(kept.folder, kept.name)));

        nDuplicate = nDuplicate + 1;
        fileRows(iFile).Status = "duplicate";
        fileRows(iFile).Message = message;

        diagCount = diagCount + 1;
        diagRows(diagCount) = make_diagnostic_row(iFile, thisFilePath, thisFileName, ...
            "combine_values_csv:DuplicateFile", message, "duplicate");
        continue
    end

    try
        if ~isempty(run)
            readAs = [readAs, histdb.fingerprint(thisFilePath)]; %#ok<AGROW>
        end

        if has_no_samples(thisFilePath)
            message = "The file holds no samples.";

            nEmpty = nEmpty + 1;
            fileRows(iFile).Status = "empty";
            fileRows(iFile).Message = message;

            diagCount = diagCount + 1;
            diagRows(diagCount) = make_diagnostic_row(iFile, thisFilePath, thisFileName, ...
                "combine_values_csv:EmptyFile", message, "file");
            continue
        end

        [Ti, trackerState] = read_and_annotate_file(thisFilePath, thisFileName, iFile, ...
            metadataInfo, resolvedOptions.filenamePattern);
        fileTables{iFile} = Ti;

        nSucceeded = nSucceeded + 1;
        fileRows(iFile).Status = "ok";
        fileRows(iFile).NRows = height(Ti);
        combinedCopy(profileOf(iFile)) = iFile;

        passedOver = profileOf == profileOf(iFile) & ismember([fileRows.Status]', ["empty"; "error"]);

        if any(passedOver)
            message = "Combined in place of " + join([fileRows(passedOver).FilePath], " and ") ...
                + ", which comes first but has no samples or could not be read.";
            fileRows(iFile).Message = message;

            diagCount = diagCount + 1;
            diagRows(diagCount) = make_diagnostic_row(iFile, thisFilePath, thisFileName, ...
                "combine_values_csv:OtherCopyUsed", message, "duplicate");
        end

        % The profile is kept either way: only its tracker columns are blank.
        if trackerState == "none"
            nUntracked = nUntracked + 1;
            identifier = "combine_values_csv:NoMetadataMatch";
            message = "No tracker row matches this file, so its tracker columns are missing.";
        elseif trackerState == "ambiguous"
            nAmbiguous = nAmbiguous + 1;
            identifier = "combine_values_csv:MultipleMetadataMatches";
            message = "More than one tracker row matches this file, so its tracker columns are missing.";
        else
            continue
        end

        fileRows(iFile).Message = strtrim(fileRows(iFile).Message + " " + message);

        diagCount = diagCount + 1;
        diagRows(diagCount) = make_diagnostic_row(iFile, thisFilePath, thisFileName, ...
            identifier, message, "metadata");

    catch ME
        nFailed = nFailed + 1;
        fileRows(iFile).Status = "error";
        fileRows(iFile).Message = string(ME.message);

        diagCount = diagCount + 1;
        if diagCount > numel(diagRows)
            diagRows(diagCount) = make_diagnostic_row(NaN, "", "", "", "", "");
        end
        diagRows(diagCount) = make_diagnostic_row(iFile, thisFilePath, thisFileName, ...
            string(ME.identifier), string(ME.message), "file");

        if ~resolvedOptions.continueOnError
            break
        end
    end
end

validTables = fileTables(~cellfun(@isempty, fileTables));

if isempty(validTables)
    combined = table();
else
    combined = vertcat(validTables{:});
end

if resolvedOptions.outCSV ~= ""
    counts = struct( ...
        "nDiscovered", nFiles, ...
        "nCombined", nSucceeded, ...
        "nFailed", nFailed, ...
        "nCancelled", nCancelled, ...
        "nDuplicate", nDuplicate, ...
        "nEmpty", nEmpty, ...
        "nUntracked", nUntracked, ...
        "nAmbiguous", nAmbiguous);
    write_combined(run, combined, resolvedOptions, metadataInfo, fileRows, counts, readAs);
end

S.combined = combined;
S.files = struct2table(fileRows);

if diagCount == 0
    S.diagnostics = table();
else
    S.diagnostics = struct2table(diagRows(1:diagCount));
end

S.summary.nSucceeded = nSucceeded;
S.summary.nFailed = nFailed;
S.summary.nCancelled = nCancelled;
S.summary.nDuplicate = nDuplicate;
S.summary.nEmpty = nEmpty;
S.summary.nUntracked = nUntracked;
S.summary.nAmbiguous = nAmbiguous;
S.summary.wasCancelled = nCancelled > 0;
S.summary.nCombinedRows = height(combined);

end

function write_combined(run, combined, options, metadataInfo, fileRows, counts, readAs)
%WRITE_COMBINED Write the combined table to outCSV and keep the provenance of the run.
% The inputs are the values files that are in the table, as they were when they
% were read (readAs), and the tracker CSV when the metadata came from one.
% The files that could not be read are named with the reason, so the record
% alone says what the table lacks.

combinedFiles = string([fileRows([fileRows.Status] == "ok").FilePath]);
run.input(combinedFiles, Kind = "line_profile", Snapshot = readAs);

if metadataInfo.source == "csv"
    run.input(options.metadataCSV, Role = "other", Kind = "section_tracker", Snapshot = readAs);
end

for name = string(fieldnames(counts))'
    run.note(name, counts.(name));
end

unread = fileRows([fileRows.Status] == "error");

if ~isempty(unread)
    % A cell, so that one file is written as a list too.
    run.note("files_not_combined", num2cell(struct( ...
        "path", {unread.FilePath}, "message", {unread.Message})));
end

[~, ~, ext] = fileparts(options.outCSV);

if ext == ""
    options.outCSV = options.outCSV + ".txt";   % as writetable would, so that the record names the file written
end

run.willWrite(options.outCSV);
run.output(options.outCSV, Role = "derived", Kind = "combined_profiles");

try
    writetable(blank_missing_text(combined), options.outCSV);
catch ME
    run.fail(ME);
    rethrow(ME);
end

nTried = counts.nCombined + counts.nFailed + counts.nDuplicate + counts.nEmpty;

if counts.nCancelled > 0
    run.finish(Status = "failed", Error = sprintf( ...
        "Cancelled by request after %d of %d values files; the table written holds the %d combined.", ...
        nTried, counts.nDiscovered, counts.nCombined));
elseif counts.nFailed > 0 && ~options.continueOnError
    run.finish(Status = "failed", Error = sprintf( ...
        "Stopped at a values file that could not be read (continueOnError = false) after %d of %d " + ...
        "values files; the table written holds the %d combined.", nTried, counts.nDiscovered, counts.nCombined));
else
    run.finish();
end

end

function T = blank_missing_text(T)
%BLANK_MISSING_TEXT Make missing text an empty cell in the file written.

for iVar = 1:width(T)
    column = T.(iVar);

    if isstring(column)
        column(ismissing(column)) = "";
        T.(iVar) = column;
    end
end

end

function [readOrder, profileOf] = find_preferred_copies(files, filenamePattern)
%FIND_PREFERRED_COPIES Find the files that are copies of one profile, and rank them.
% Files are the same profile when their stem, rendition, and ROI key agree. A
% name that cannot be read is left to itself, and fails on its own later.
%
% Returns
%   readOrder: Every file once, in the order to read them. The copies of one
%     profile stand together, the preferred one first.
%   profileOf: A number for each file, the same for copies of one profile.

nFiles = numel(files);
folders = strings(nFiles, 1);
stems = strings(nFiles, 1);
labels = strings(nFiles, 1);
profileKeys = strings(nFiles, 1);

for iFile = 1:nFiles
    info = parse_histology_filename(string(files(iFile).name), pattern = filenamePattern);

    folders(iFile) = string(files(iFile).folder);
    stems(iFile) = info.stem;
    labels(iFile) = info.roi;

    if info.isValid
        profileKeys(iFile) = join([info.stem, info.variant, histology_roi_key(info.roi)], "|");
    end
end

readOrder = zeros(nFiles, 1);
profileOf = zeros(nFiles, 1);
nPlaced = 0;

for iFile = 1:nFiles
    if profileOf(iFile) > 0
        continue
    end

    copies = iFile;

    if profileKeys(iFile) ~= ""
        copies = find(profileKeys == profileKeys(iFile));
        copies = copies(rank_sidecar_copies(folders(copies), labels(copies), stems(iFile)));
    end

    profileOf(copies) = iFile;
    readOrder(nPlaced + (1:numel(copies))) = copies;
    nPlaced = nPlaced + numel(copies);
end

end

function message = describe_duplicate(filePath, keptPath)
%DESCRIBE_DUPLICATE Say which copy was used, and whether the two differ.

bytes = read_bytes(filePath);
keptBytes = read_bytes(keptPath);

if isempty(bytes) || isempty(keptBytes)
    comparison = "The two could not be compared.";
elseif isequal(bytes, keptBytes)
    comparison = "The two files are identical.";
else
    comparison = "The two files DIFFER.";
end

message = "Not combined: the same profile was read from " + keptPath + ". " + comparison;

end

function bytes = read_bytes(filePath)
%READ_BYTES A file's exact contents, empty when it cannot be opened.

bytes = zeros(0, 1, "uint8");
fid = fopen(filePath, "r");

if fid < 0
    return
end

closeFile = onCleanup(@() fclose(fid));
bytes = fread(fid, Inf, "*uint8");

end

function tf = has_no_samples(filePath)
%HAS_NO_SAMPLES True for a values file that is blank or holds only its header.

lines = strtrim(readlines(filePath));
lines = lines(lines ~= "");

tf = isempty(lines) || (isscalar(lines) ...
    && isequal(strtrim(split(erase(lines, """"), ",")), ["distance_pixel_index"; "intensity"]));

end

function rootPath = resolve_root_path(rootPath)
%RESOLVE_ROOT_PATH Resolve and validate rootPath input.

if rootPath == ""
    selectedFolder = uigetdir(pwd, "Select root folder containing *_values.csv files");

    if isequal(selectedFolder, 0)
        rootPath = "";
        return
    end

    rootPath = string(selectedFolder);
end

if rootPath == ""
    return
end

if ~isfolder(rootPath)
    error("combine_values_csv:InvalidRootPath", ...
        "rootPath is not a valid folder: %s", rootPath)
end

end

function S = initialize_output_struct(rootPath, options, metadataInfo)
%INITIALIZE_OUTPUT_STRUCT Build default output struct.

S = struct();
S.combined = table();
S.files = table();
S.diagnostics = table();
S.metadata = metadataInfo;
S.summary = struct( ...
    "rootPath", rootPath, ...
    "nDiscoveredFiles", 0, ...
    "nSucceeded", 0, ...
    "nFailed", 0, ...
    "nCancelled", 0, ...
    "nDuplicate", 0, ...
    "nEmpty", 0, ...
    "nUntracked", 0, ...
    "nAmbiguous", 0, ...
    "wasCancelled", false, ...
    "nCombinedRows", 0);
S.options = options;

end

function rows = initialize_file_rows(n)
%INITIALIZE_FILE_ROWS Preallocate file status rows.

rows = repmat(struct( ...
    "FileIndex", NaN, ...
    "FilePath", "", ...
    "Filename", "", ...
    "Status", "pending", ...
    "NRows", 0, ...
    "Message", ""), n, 1);

end

function rows = initialize_diag_rows(n)
%INITIALIZE_DIAG_ROWS Preallocate diagnostic rows.

rows = repmat(struct( ...
    "FileIndex", NaN, ...
    "FilePath", "", ...
    "Filename", "", ...
    "Identifier", "", ...
    "Message", "", ...
    "Stage", ""), n, 1);

end

function row = make_diagnostic_row(fileIndex, filePath, filename, identifier, message, stage)
%MAKE_DIAGNOSTIC_ROW Create one diagnostic row.

row = struct( ...
    "FileIndex", fileIndex, ...
    "FilePath", filePath, ...
    "Filename", filename, ...
    "Identifier", identifier, ...
    "Message", message, ...
    "Stage", stage);

end

function tf = has_callback(cb)
%HAS_CALLBACK Validate callback handle.

tf = isa(cb, "function_handle");

end

function tf = should_cancel(cancelRequestedFcn)
%SHOULD_CANCEL Safely evaluate cancellation callback.

tf = false;

if ~has_callback(cancelRequestedFcn)
    return
end

try
    tf = logical(cancelRequestedFcn());
catch
    tf = false;
end

end

function metadataInfo = load_metadata(metadataCSV, metadataTable, filenamePattern)
%LOAD_METADATA Load and normalize metadata inputs.
% The tracker reaches here either as a CSV on disk or as a table already in
% memory, which is how SECTIONTRACKER hands over a tracker read from Google
% Sheets. Only the first few lines differ between the two; everything past the
% point where a table exists is the same work, and is shared.

metadataInfo = struct();
metadataInfo.hasMetadata = false;
metadataInfo.metadataCSV = metadataCSV;
metadataInfo.source = "none";
metadataInfo.table = table();
metadataInfo.imageStems = strings(0, 1);
metadataInfo.imageFilenameColumn = "Image Filename";

if ~isempty(metadataTable)
    if ~ismember(metadataInfo.imageFilenameColumn, string(metadataTable.Properties.VariableNames))
        error("combine_values_csv:MissingImageFilenameColumn", ...
            "metadataTable must contain a column named ""%s"".", ...
            metadataInfo.imageFilenameColumn)
    end

    metadataInfo.source = "table";
elseif metadataCSV ~= ""
    if ~isfile(metadataCSV)
        error("combine_values_csv:InvalidMetadataCSV", ...
            "metadataCSV is not a valid file: %s", metadataCSV)
    end

    metadataTable = read_metadata_csv(metadataCSV, metadataInfo.imageFilenameColumn);
    metadataInfo.source = "csv";
else
    return
end

metadataTable = normalize_table_strings(metadataTable);
metadataImageStems = normalize_image_stems( ...
    metadataTable.(metadataInfo.imageFilenameColumn), filenamePattern);

validRows = ~ismissing(metadataImageStems) & metadataImageStems ~= "";
metadataTable = metadataTable(validRows, :);
metadataImageStems = metadataImageStems(validRows);

if isempty(metadataImageStems)
    error("combine_values_csv:NoMetadataFilenames", ...
        "No valid entries were found in the tracker's ""%s"" column.", ...
        metadataInfo.imageFilenameColumn)
end

metadataInfo.hasMetadata = true;
metadataInfo.table = metadataTable;
metadataInfo.imageStems = metadataImageStems;

end

function [Ti, trackerState] = read_and_annotate_file(filePath, filename, fileIndex, metadataInfo, filenamePattern)
%READ_AND_ANNOTATE_FILE Read one values file and append parsed metadata.
% trackerState is the state MATCH_TRACKER_ROW gives, or "" without a tracker.

fileInfo = parse_histology_filename(filename, pattern = filenamePattern);

if ~fileInfo.isValid
    error("combine_values_csv:InvalidFilename", ...
        "Filename does not match expected pattern: %s", filename)
end

Ti = readtable(filePath);
Ti = normalize_table_strings(Ti);
Ti = drop_annotation_columns(Ti);
check_values_columns(Ti);
nRows = height(Ti);

Ti.SourceFileIndex = repmat(fileIndex, nRows, 1);
Ti.SourceFilePath = repmat(filePath, nRows, 1);
Ti.Filename = repmat(filename, nRows, 1);
Ti.SubjectID = repmat(fileInfo.SubjectID, nRows, 1);
Ti.SampleID = repmat(fileInfo.SampleID, nRows, 1);
Ti.SectionID = repmat(fileInfo.SectionID, nRows, 1);
Ti.Hemisphere = repmat(fileInfo.Hemisphere, nRows, 1);
Ti.Stain = repmat(fileInfo.Stain, nRows, 1);
Ti.ZPlane = repmat(fileInfo.ZPlane, nRows, 1);
Ti.DateCode = repmat(fileInfo.DateCode, nRows, 1);
Ti.ImageNumber = repmat(fileInfo.ImageNumber, nRows, 1);
Ti.Protocol = repmat(fileInfo.Protocol, nRows, 1);
Ti.Series = repmat(fileInfo.Series, nRows, 1);
Ti.ROI = repmat(fileInfo.roi, nRows, 1);

trackerState = "";

if metadataInfo.hasMetadata
    [index, trackerState] = match_tracker_row(metadataInfo.imageStems, fileInfo.stem);

    if isempty(index)
        metadataRow = missing_metadata_row(metadataInfo.table);
    else
        metadataRow = metadataInfo.table(index, :);
    end

    Ti = append_metadata_columns(Ti, metadataRow, nRows, metadataInfo.imageFilenameColumn);
end

end

function check_values_columns(T)
%CHECK_VALUES_COLUMNS Refuse a values file that would not stack with the others.
% Checked per file, because one file with other columns would otherwise stop
% the whole combine when the tables are stacked.

names = string(T.Properties.VariableNames);
expected = ["distance_pixel_index", "intensity"];

if ~isequal(sort(names), sort(expected))
    error("combine_values_csv:UnexpectedColumns", ...
        "The columns are %s, not %s.", join(names, ","), join(expected, ","))
end

if ~isnumeric(T.distance_pixel_index) || ~isnumeric(T.intensity)
    error("combine_values_csv:NonNumericSamples", ...
        "The columns %s hold something other than numbers.", join(names, ","))
end

end

function row = missing_metadata_row(metadataTable)
%MISSING_METADATA_ROW A tracker row with every value missing, of the same types.

row = metadataTable(1, :);

for iVar = 1:width(row)
    value = row.(iVar);

    if iscell(value)
        value(:) = {''};
    elseif isstring(value) || isfloat(value) || isdatetime(value) ...
            || isduration(value) || iscategorical(value)
        value(:) = missing;
    else
        % Integers and logicals have no missing value. Text stacks with both
        % without changing what the other files hold.
        value = string(missing);
    end

    row.(iVar) = value;
end

end

function T = drop_annotation_columns(T)
%DROP_ANNOTATION_COLUMNS Remove columns that will be replaced by parsed annotations.
% Handles the case where a CSV already contains these columns and MATLAB has
% auto-renamed duplicates with _1, _2, ... suffixes (e.g. SubjectID_1).

annotationCols = ["SourceFileIndex", "SourceFilePath", "Filename", ...
    "SubjectID", "SampleID", "SectionID", "Hemisphere", "Stain", ...
    "ZPlane", "DateCode", "ImageNumber", "Protocol", "Series", "ROI"];

varNames = string(T.Properties.VariableNames);
toRemove = false(size(varNames));

for iCol = 1:numel(annotationCols)
    base = annotationCols(iCol);
    toRemove = toRemove | (varNames == base) | ~cellfun(@isempty, regexp(varNames, "^" + base + "_\d+$", "once"));
end

if any(toRemove)
    T = removevars(T, varNames(toRemove));
end

end

function T = normalize_table_strings(T)
%NORMALIZE_TABLE_STRINGS Convert text-like table variables to string arrays.

varNames = string(T.Properties.VariableNames);

for iVar = 1:numel(varNames)
    varName = varNames(iVar);
    column = T.(char(varName));

    if isstring(column)
        continue
    end

    if ischar(column) || iscellstr(column)
        T.(char(varName)) = string(column);
        continue
    end

    if iscell(column)
        isTextCell = cellfun(@(x) ischar(x) || (isstring(x) && isscalar(x)) || isempty(x), column);

        if all(isTextCell)
            T.(char(varName)) = string(column);
        end
    end
end

end

function metadataTable = read_metadata_csv(metadataCSV, imageFilenameColumn)
%READ_METADATA_CSV Read tracker CSV whose header may be preceded by blank rows.
% Every cell is read as text, trimmed, and "" when blank, which is what
% SECTIONTRACKER gives for the same sheet. Letting the types be guessed would
% drop the zero of slide "03" and re-render dates.
%
% The header line is read as data and named from here, so finding it does not
% depend on how DETECTIMPORTOPTIONS judges a file that is all text.

[headerLine, delimiter] = find_header_line(readlines(metadataCSV), imageFilenameColumn);

if isempty(headerLine)
    error("combine_values_csv:MissingImageFilenameColumn", ...
        "metadataCSV must contain a column named ""%s"".", imageFilenameColumn)
end

opts = detectImportOptions(metadataCSV, ...
    "FileType", "text", ...
    "NumHeaderLines", headerLine - 1, ...
    "Delimiter", delimiter, ...
    "VariableNamingRule", "preserve");
opts.VariableNamesLine = 0;
opts.DataLines = [headerLine, Inf];
opts = setvartype(opts, "string");

raw = readtable(metadataCSV, opts);
cells = strings(height(raw), width(raw));

for iVar = 1:width(raw)
    cells(:, iVar) = strtrim(string(raw.(iVar)));
end

cells(ismissing(cells)) = "";

headerRow = find(any(cells == imageFilenameColumn, 2), 1, "first");

if isempty(headerRow)
    error("combine_values_csv:MissingImageFilenameColumn", ...
        "metadataCSV must contain a column named ""%s"".", imageFilenameColumn)
end

names = cells(headerRow, :);
unnamed = find(names == "");
names(unnamed) = "Var" + unnamed;

% These names mean something else to a table.
reserved = ["Properties", "Row", "RowNames", "Variables", "VariableNames", ":"];
names = matlab.lang.makeUniqueStrings(names, reserved, namelengthmax);

metadataTable = array2table(cells(headerRow + 1:end, :), VariableNames = names);

end

function [headerLine, delimiter] = find_header_line(lines, imageFilenameColumn)
%FIND_HEADER_LINE Locate the header by one field that is exactly the key column.
% A title or notes line may mention the column's name without being the header.

headerLine = [];
delimiter = ",";
separators = [sprintf("\t"), ";"];

% A byte order mark is not part of the first field.
lines = erase(lines, string(char(65279)));

for iLine = find(contains(lines, imageFilenameColumn))'
    quoted = regexp(lines(iLine), '"([^"]*)"', "tokens");
    unquoted = regexprep(lines(iLine), '"[^"]*"', "");

    unquotedFields = split(replace(unquoted, separators, ","), ",");
    quotedFields = string([quoted{:}]);

    if ~any(strtrim([unquotedFields(:); quotedFields(:)]) == imageFilenameColumn)
        continue
    end

    headerLine = iLine;

    % The separator the header line uses most, a comma when it has none.
    counts = [count(unquoted, ","), count(unquoted, separators(1)), count(unquoted, ";")];
    [~, most] = max(counts);
    delimiters = [",", "\t", ";"];
    delimiter = delimiters(most);

    return
end

end

function stems = normalize_image_stems(names, filenamePattern)
%NORMALIZE_IMAGE_STEMS Reduce tracker filenames to the stems images are matched on.

names = strtrim(string(names));
stems = strings(size(names));

for iName = 1:numel(names)
    stems(iName) = tracker_image_stem(names(iName), filenamePattern);
end

end

function T = append_metadata_columns(T, metadataRow, nRows, imageFilenameColumn)
%APPEND_METADATA_COLUMNS Append non-key metadata columns to every row of T.

metadataVars = string(metadataRow.Properties.VariableNames);
metadataVars = metadataVars(metadataVars ~= imageFilenameColumn);
existingVars = string(T.Properties.VariableNames);

for iVar = 1:numel(metadataVars)
    sourceName = metadataVars(iVar);
    outputName = sourceName;

    if any(existingVars == outputName)
        outputName = sourceName + "_metadata";
    end

    suffixNumber = 2;
    while any(existingVars == outputName)
        outputName = sourceName + "_metadata" + suffixNumber;
        suffixNumber = suffixNumber + 1;
    end

    value = metadataRow.(char(sourceName));

    if ischar(value) || iscellstr(value) || isstring(value)
        value = string(value);
    end

    T.(char(outputName)) = repmat(value, nRows, 1);
    existingVars(end + 1) = outputName; %#ok<AGROW>
end

end
