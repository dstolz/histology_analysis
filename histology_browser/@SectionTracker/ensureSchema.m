function report = ensureSchema(obj, options)
%ENSURESCHEMA Give the tracker tab the columns this class needs.
% Adds Row UID, Last Updated, and Measured if they are missing, then gives an
% identifier to every entry that lacks one. Both steps are idempotent: running
% this on a tab that already has them, and whose rows are all identified,
% writes nothing.
%
% This is the one place the class changes the shape of the tab rather than the
% contents of a row, so it is deliberately a separate call. It is also the only
% write that has to happen before any other can, since a row with no identifier
% cannot be addressed.
%
% Identifiers are handed out in one batch against a single read. The write only
% ever fills cells that were empty when they were read, and the whole column is
% checked afterwards, because a row inserted in between moves every row below it
% under an identifier meant for another.
%
% A row with no Image Filename names no section, so it is left alone. Rows that
% share an identifier, which is what copying a row does, are reported and not
% changed: only a person can tell the copy from the original.
%
% Parameters
%   options.dryRun: Report what would change without writing anything.
%
% Returns
%   report: Struct with fields
%      - columnsAdded: Names of columns created on the tab.
%      - uidsAssigned: Number of rows given an identifier.
%      - rows: Table of the rows that were identified, empty when none were.
%      - rowsWithoutFilename: Number of rows left alone because they have no
%        Image Filename.
%      - sharedUids: Image Filename of every row whose identifier another row
%        also has.
%
% See also SECTIONTRACKER/UPDATEROWS.

arguments
    obj (1,1) SectionTracker
    options.dryRun (1,1) logical = false
end

if ~options.dryRun
    writing = obj.beginWrite(); %#ok<NASGU>
end

obj.read();

report = struct( ...
    columnsAdded = strings(0, 1), ...
    uidsAssigned = 0, ...
    rows = table(), ...
    rowsWithoutFilename = 0, ...
    sharedUids = strings(0, 1));

missing = string.empty(1, 0);

for name = SectionTracker.provisionedColumns()
    if ~obj.hasColumn(name)
        missing(end+1) = name; %#ok<AGROW>
    end
end

if ~isempty(missing)
    if options.dryRun
        report.columnsAdded = missing(:);
    else
        add_columns(obj, missing);
        report.columnsAdded = missing(:);
    end
end

names = obj.column(obj.KeyColumn);
report.rowsWithoutFilename = sum(names == "");
report.sharedUids = names(shared_uids(obj.column(obj.UidColumn)));

% COLUMN reads as blank when the tab has no such column, so a dry run before the
% identifier column exists counts every entry that would be given one.
if options.dryRun
    report.uidsAssigned = numel(rows_to_identify(obj));
    return
end

report.uidsAssigned = assign_uids(obj);

end

function rows = rows_to_identify(obj)
%ROWS_TO_IDENTIFY Entries that name a section and have no identifier.

rows = find(obj.column(obj.UidColumn) == "" & obj.column(obj.KeyColumn) ~= "");

end

function tf = shared_uids(uids)
%SHARED_UIDS Which rows carry an identifier that another row also carries.

tf = false(numel(uids), 1);

for iRow = 1:numel(uids)
    tf(iRow) = uids(iRow) ~= "" && sum(uids == uids(iRow)) > 1;
end

end

function add_columns(obj, names)
%ADD_COLUMNS Write new headers to the right of the existing ones.
% A tab trimmed to exactly the columns it uses has no room on its right, and
% writing past the edge of the grid is refused rather than growing it, so the
% width is checked and the tab widened first when it has to be.

info = obj.Transport.sheetInfo();

% Past everything the tab uses, not merely past the last named column. A
% column with a blank header is dropped from the table because nothing can
% refer to it, but it may still hold data that must not be written over.
firstNewColumn = max([obj.ColumnIndex(:); obj.LastColumn]) + 1;
lastNewColumn = firstNewColumn + numel(names) - 1;

if ~isnan(info.columnCount) && lastNewColumn > info.columnCount
    obj.Transport.appendColumns(info.sheetId, lastNewColumn - info.columnCount);
end

headerRow = obj.HeaderRow;

update = struct( ...
    range = gsheet.a1Range(obj.SheetName, headerRow, firstNewColumn, ...
        headerRow, lastNewColumn), ...
    values = string(names(:)'));

namesBefore = obj.ColumnNames;

shortfall = obj.sendCells(update);
read_after_write(obj);

% A column or a row inserted in between puts the new headers over something
% else, over a column that already holds data, or somewhere they are not
% headers at all.
present = obj.ColumnNames;
lost = [setdiff(names(:), present, "stable"); setdiff(namesBefore(:), present, "stable")];

if ~isempty(lost)
    error("SectionTracker:WriteMisplaced", ...
        "The tab changed while columns were being added, and it now has no " + ...
        "column named %s. Check row %d of the '%s' tab in the sheet's " + ...
        "version history before running this again.", ...
        strjoin("'" + lost + "'", ", "), headerRow, obj.SheetName)
end

for name = reshape(names, 1, [])
    if any(obj.column(name) ~= "")
        error("SectionTracker:WriteMisplaced", ...
            "The tab changed while columns were being added, and the new " + ...
            "header '%s' is above cells that already hold something. Check " + ...
            "row %d of the '%s' tab in the sheet's version history before " + ...
            "running this again.", name, headerRow, obj.SheetName)
    end
end

if shortfall ~= ""
    error("SectionTracker:WriteUnconfirmed", "%s", shortfall)
end

end

function read_after_write(obj)
%READ_AFTER_WRITE Read the tab again, once something has been sent to it.

try
    obj.read(afterWrite = true);
catch ME
    error("SectionTracker:WriteUnconfirmed", ...
        "The change was sent, but the sheet could not be read afterwards to " + ...
        "confirm it: %s", ME.message)
end

end

function nAssigned = assign_uids(obj)
%ASSIGN_UIDS Fill the identifier of every entry that has none.

nAssigned = numel(rows_to_identify(obj));

if nAssigned == 0
    return
end

% Read again, so that the rows are the ones there now.
obj.read();

blank = rows_to_identify(obj);
nAssigned = numel(blank);

if nAssigned == 0
    return
end

existing = obj.column(obj.UidColumn);
names = obj.column(obj.KeyColumn);
sheetRows = obj.SheetRows(blank);
uidColumn = obj.columnNumber(obj.UidColumn);

uids = SectionTracker.newUid(nAssigned);

if numel(unique(uids)) ~= nAssigned || any(ismember(uids, existing))
    error("SectionTracker:UidCollision", ...
        "A generated identifier collided with one already in the tab. " + ...
        "Nothing was written. Run ENSURESCHEMA again.")
end

updates = struct(range = {}, values = {});
written = struct(sheetRow = {}, sheetColumn = {}, header = {}, value = {}, ...
    uid = {}, key = {}, anchorColumn = {}, anchorHeader = {}, anchorValue = {});

for iRow = 1:nAssigned
    updates(end+1) = struct( ...
        range = gsheet.a1Range(obj.SheetName, sheetRows(iRow), uidColumn), ...
        values = uids(iRow)); %#ok<AGROW>

    % A new identifier is found nowhere else, so it marks its own row.
    written(end+1) = struct( ...
        sheetRow = sheetRows(iRow), ...
        sheetColumn = uidColumn, ...
        header = obj.UidColumn, ...
        value = uids(iRow), ...
        uid = uids(iRow), ...
        key = names(blank(iRow)), ...
        anchorColumn = uidColumn, ...
        anchorHeader = obj.UidColumn, ...
        anchorValue = uids(iRow)); %#ok<AGROW>
end

% The copy is the last thing read before the write. A row that moved since, or
% was given an identifier, stops it.
originals = obj.readOriginals();
obj.checkUnmoved(originals, sheetRows, strings(nAssigned, 1), names(blank), ...
    obj.UidColumn, uidColumn);

before = struct();
before.uids = existing(existing ~= "");
before.names = names(existing ~= "");

shortfall = obj.sendCells(updates);
read_after_write(obj);
verify_uids(obj, uids, names(blank), before, written, originals);

if shortfall ~= ""
    error("SectionTracker:WriteUnconfirmed", "%s", shortfall)
end

end

function verify_uids(obj, uids, names, before, written, originals)
%VERIFY_UIDS Confirm that every identifier, new and old, is beside its own section.
% Looking only at the rows that were written would miss the worst case, which
% is an identifier written over one that another row already had.

now = obj.column(obj.UidColumn);
namesNow = obj.column(obj.KeyColumn);

wrong = strings(0, 1);

for iUid = 1:numel(uids)
    row = find(now == uids(iUid));

    if numel(row) ~= 1 || ~strcmp(namesNow(row), names(iUid))
        wrong(end+1, 1) = names(iUid); %#ok<AGROW>
    end
end

% An identifier two rows already shared is matched as often as it occurred.
for iUid = 1:numel(before.uids)
    isPair = before.uids == before.uids(iUid) & before.names == before.names(iUid);
    isPairNow = now == before.uids(iUid) & namesNow == before.names(iUid);

    if sum(isPair) ~= sum(isPairNow) ...
            || sum(before.uids == before.uids(iUid)) ~= sum(now == before.uids(iUid))
        wrong(end+1, 1) = before.names(iUid); %#ok<AGROW>
    end
end

if isempty(wrong)
    return
end

wrong(wrong == "") = "a row with no file name";
outcome = obj.recoverCells(written, originals);

if outcome.nStray > 0
    error("SectionTracker:WriteMisplaced", ...
        "The tab changed while identifiers were being written, and some " + ...
        "reached the wrong row. %s Run this again once the sheet is right.", ...
        outcome.text)
end

error("SectionTracker:UidWriteFailed", ...
    "Identifiers were written, but the tab was edited at the same time and " + ...
    "%d row(s) are not as they were: %s. Check them before running this again.", ...
    numel(unique(wrong)), SectionTracker.listSome(unique(wrong, "stable"), ", ", ...
    "Rows whose identifier is not as it was:"))

end
