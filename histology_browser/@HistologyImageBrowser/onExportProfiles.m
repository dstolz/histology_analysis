function onExportProfiles(obj, target, scope)
%ONEXPORTPROFILES Write the selected sections and their profiles to CSV files.
% The table is the one ONEXPORTWORKSPACE hands over, taken apart by
% PROFILES_LONG_TABLE so that R, Python or a spreadsheet can read it:
%
%   <name>_rois.csv       one row per ROI, every column that is one value
%   <name>_profiles.csv   one row per sample of every channel
%   <name>_columns.csv    what each column of those two is, and its unit
%
% The units are in a file of their own because the unit of a column can depend
% on the images exported. In a column's name it would change that name from one
% export to the next, and a second header row is one that most readers take for
% data. The distances of the profiles file have their unit beside them as well,
% row by row.
%
% Numbers are written with as many digits as it takes to read the same double
% back, up to 17. NaN is written as NaN, true and false as 1 and 0, and text in
% UTF-8.
%
% The files are written under temporary names and take the place of an earlier
% export's once all of them are whole, all three or none (REPLACE_EXPORT_FILES),
% so an export that fails leaves the earlier one as it was. The
% export keeps its provenance beside them (histdb.Run,
% "histology_analysis/browser_export_csv"), naming the files the rows were read
% from as they were when they were read.
%
% A line that has been dragged but not saved is exported as it is on screen,
% marked by RoiState, and the finishing message says so.
%
% Parameters
%   target: File to name the three after, "<folder>/<name>.csv". The ending
%       _rois, _profiles or _columns is not part of the name, so naming one
%       file of an earlier export replaces that export. Asked for when omitted.
%       A target passed in is taken as already decided and replaces what is
%       there without a question, as a variable name does in ONEXPORTWORKSPACE.
%   scope: "selection" for the selected sections (the default), or "all" for
%       every section in the catalog regardless of filters and selection.
%
% See also ONEXPORTWORKSPACE, EXPORTTABLE, PROFILES_LONG_TABLE.

arguments
    obj
    target (1,1) string = ""
    scope (1,1) string {mustBeMember(scope, ["selection", "all"])} = "selection"
end

everything = scope == "all";

if everything
    rows = obj.Catalog;
else
    rows = obj.selectedRows();
end

if isempty(rows) || height(rows) == 0
    if everything
        obj.setWarning("No dataset is loaded, so there is nothing to export.");
    else
        obj.setWarning("Select at least one section to export.");
    end

    return
end

asked = target == "";

if asked
    target = ask_for_target(everything);

    if target == ""
        obj.setStatus("Export to file was cancelled.");
        return
    end
end

files = export_files(target);
replacing = any(isfile(files));

if replacing && asked && ~confirm_replace(obj, files(isfile(files)))
    obj.setStatus("Export to file was cancelled.");
    return
end

obj.setBusy("Exporting %d section(s) with their profiles ...", height(rows));

try
    [T, counts] = obj.exportTable(rows);
    [rois, profiles, columns] = profiles_long_table(T);
    isUnsaved = ismember(T.RoiState, ["new", "dirty"]);

    write_recorded(files, {rois, profiles, columns}, T, ...
        struct("Scope", scope, "NRois", height(rois), "NSamples", height(profiles), ...
        "UnsavedRois", T.Stem(isUnsaved) + " " + T.ROIKey(isUnsaved)));
catch ME
    message = string(ME.message);

    if replacing && string(ME.identifier) ~= "replace_export_files:NotRestored"
        message = message + " The earlier export of that name is as it was.";
    end

    obj.setError("Export to file failed: %s", message);
    uialert(obj.Fig, message, "Export Failed");
    return
end

[folder, name, ext] = fileparts(files);
names = name + ext;

message = sprintf("Exported %d row(s) from %d section(s) to %s, and %d sample(s) to %s", ...
    height(rois), height(rows), names(1), height(profiles), names(2)) ...
    + ", in " + folder(1) + ": " + counts.summary + "." + counts.caution;

if any(isUnsaved)
    message = message + sprintf(" %d ROI(s) are not saved yet and were exported as on screen; see RoiState.", ...
        sum(isUnsaved));
end

if replacing
    message = message + " An earlier export of that name was replaced.";
end

if replacing || counts.caution ~= "" || any(isUnsaved)
    obj.setWarning(message);
    return
end

obj.setSuccess(message);

end

function target = ask_for_target(everything)
%ASK_FOR_TARGET Ask what the files should be called, or "" when that is cancelled.
% The whole dataset is offered under another name than the selection, as the
% workspace export does.

suggestion = 'histology.csv';

if everything
    suggestion = 'histologyAll.csv';
end

target = "";

[fileName, folderName] = uiputfile({'*.csv', 'CSV files (*.csv)'}, ...
    'Name the exported files (_rois, _profiles and _columns are added)', suggestion);

if ~isequal(fileName, 0)
    target = string(fullfile(folderName, fileName));
end

end

function files = export_files(target)
%EXPORT_FILES The three files an export writes: rois, profiles, columns.

[folder, name, ext] = fileparts(target);

% Only .csv is an ending here: the rest of "plate 3.5" belongs to the name.
if lower(ext) ~= ".csv"
    name = name + ext;
end

name = regexprep(name, "_(rois|profiles|columns)$", "");

if folder == ""
    folder = string(pwd);
end

files = fullfile(folder, name + ["_rois.csv"; "_profiles.csv"; "_columns.csv"]);

end

function tf = confirm_replace(obj, existing)
%CONFIRM_REPLACE Ask before writing over an earlier export.

[~, name, ext] = fileparts(existing);

choice = obj.confirm( ...
    join(name + ext, ", ") + " already in that folder. Replace?", ...
    "Replace Files", ["Replace", "Cancel"], "Cancel", "Cancel");

tf = choice == "Replace";

end

function write_recorded(files, tables, T, parameters)
%WRITE_RECORDED Write the files, and keep the provenance of having done so.

run = histdb.Run("histology_analysis/browser_export_csv", ...
    SubjectId = only_subject(T), Parameters = parameters);
record_inputs(run, T);
run.willWrite(files);
run.output(files, Role = "derived", Kind = "browser_export_csv");

try
    write_together(files, tables);
catch ME
    run.fail(ME);
    rethrow(ME);
end

run.finish();

end

function subject = only_subject(T)
%ONLY_SUBJECT The subject the export is of, "" when it is of several.

subject = "";
subjects = unique(T.SubjectID);

if isscalar(subjects) && ~ismissing(subjects)
    subject = subjects;
end

end

function record_inputs(run, T)
%RECORD_INPUTS Name the files the rows were read from, as they were then.

try
    snapshot = T.Properties.UserData.InputSnapshot;
    [paths, kinds] = histdb.tableInputs(T);
    isImage = kinds == "projection_image";

    run.input(paths(~isImage), Role = "derived", Kind = "histology_section_files", ...
        Snapshot = snapshot);
    run.input(paths(isImage), Role = "derived", Kind = "projection_image", ...
        Hash = false, Snapshot = snapshot);
catch ME
    warning("histdb:Provenance", "The files the export was read from could not be put in " + ...
        "its provenance record: %s", ME.message);
end

end

function write_together(files, tables)
%WRITE_TOGETHER Write every file whole before any takes its place.

folder = fileparts(files(1));
partial = strings(numel(files), 1);

for iFile = 1:numel(files)
    partial(iFile) = string(tempname(char(folder))) + ".csv";
end

dropPartial = onCleanup(@() delete_if_there(partial));

for iFile = 1:numel(files)
    write_csv(partial(iFile), tables{iFile});
end

replace_export_files(files, partial);

end

function delete_if_there(files)
%DELETE_IF_THERE Remove the temporary files that were not moved into place.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end

function write_csv(file, T)
%WRITE_CSV Write a flat table as text that reads back to the same values.
% WRITETABLE keeps 15 digits of a double, which is not enough for every one, so
% the text is made here. It is made a block of rows at a time, because a whole
% dataset is a million samples or more.

names = string(T.Properties.VariableNames);
blockRows = 20000;

fid = fopen(file, "w");

if fid < 0
    error("HistologyImageBrowser:cannotWrite", "Could not open a file for writing in %s.", ...
        fileparts(file));
end

try
    put_lines(fid, join(quoted(names), ","));

    for first = 1:blockRows:height(T)
        rows = first:min(first + blockRows - 1, height(T));
        block = strings(numel(rows), numel(names));

        for iColumn = 1:numel(names)
            values = T.(names(iColumn));
            block(:, iColumn) = as_text(values(rows));
        end

        put_lines(fid, join(quoted(block), ",", 2));
    end
catch ME
    fclose(fid);
    rethrow(ME);
end

% A full disk can show up only when the file is closed.
if fclose(fid) ~= 0
    error("HistologyImageBrowser:cannotWrite", "Could not write all of the export in %s.", ...
        fileparts(file));
end

end

function put_lines(fid, lines)
%PUT_LINES Write lines of text as UTF-8.

bytes = unicode2native(char(join(lines, newline) + newline), "UTF-8");

if fwrite(fid, bytes, "uint8") ~= numel(bytes)
    error("HistologyImageBrowser:cannotWrite", "Could not write all of the export.");
end

end

function text = quoted(text)
%QUOTED Quote the values that hold a comma, a quote or a line break.

breaks = contains(text, [",", """", string(newline), string(char(13))]);
text(breaks) = """" + replace(text(breaks), """", """""") + """";

end

function text = as_text(values)
%AS_TEXT One column of values as text, "" for one that is missing.

values = values(:);

if isdatetime(values)
    text = string(values, "yyyy-MM-dd HH:mm:ss");
elseif islogical(values) || isnumeric(values)
    text = exact_text(double(values));
else
    text = string(values);
end

text(ismissing(text)) = "";

end

function text = exact_text(x)
%EXACT_TEXT Each number in the fewest digits, from 15 up, that give it back.
% Seventeen always do. Trying fewer first writes 0.1 as 0.1.

text = compose("%.15g", x);

for digits = [16, 17]
    differs = isfinite(x) & double(text) ~= x;

    if ~any(differs)
        return
    end

    text(differs) = compose("%." + digits + "g", x(differs));
end

end
