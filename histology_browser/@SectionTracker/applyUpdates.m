function report = applyUpdates(obj, uids, updates, options)
%APPLYUPDATES Write one batch of cells against the read now in hand.
% Internal. Callers reach this through UPDATEROWS or UPDATEBYUID, both of which
% read the tab immediately beforehand, because the sheet rows this resolves are
% only true for as long as nothing else has moved them.
%
% The whole batch, values and timestamps together, goes out as a single request
% so a row can never be left carrying a new value under an old stamp.
%
% With options.verify the cells are read once more, as entered, right before they
% are written. That copy is what a cell written over by mistake is put back
% from, and the write is not sent when it shows that the rows, or the cells to
% be written, changed since the first read.

arguments
    obj (1,1) SectionTracker
    uids (:,1) string
    updates cell
    options.verify (1,1) logical = true
end

pairs = validate_updates(obj, updates);

rows = obj.rowsForUids(uids);
sheetRows = obj.SheetRows(rows);
keys = obj.column(obj.KeyColumn);
keys = keys(rows);

writeColumns = [pairs.column, obj.canonicalColumn(obj.UpdatedColumn)];
writeSheetColumns = zeros(1, numel(writeColumns));

for iColumn = 1:numel(writeColumns)
    writeSheetColumns(iColumn) = obj.columnNumber(writeColumns(iColumn));
end

if options.verify
    originals = obj.readOriginals();
    obj.checkUnmoved(originals, sheetRows, uids, keys, writeColumns, writeSheetColumns);
end

stamp = SectionTracker.timestamp();
writeValues = [pairs.value, stamp];

batch = build_batch(obj.SheetName, sheetRows, writeSheetColumns, writeValues);

shortfall = obj.sendCells(batch);

if options.verify
    written = list_cells(uids, keys, sheetRows, writeColumns, ...
        writeSheetColumns, writeValues, obj.UpdatedColumn, stamp);

    % The write has been sent by now, so whatever goes wrong in checking it
    % must not read as though it had not been.
    try
        sheetRows = verify_write(obj, uids, keys, writeColumns, writeValues, ...
            writeSheetColumns, written, originals);
    catch ME
        if startsWith(ME.identifier, "SectionTracker:Write")
            rethrow(ME)
        end

        error("SectionTracker:WriteUnconfirmed", ...
            "The sheet could not be checked afterwards: %s", ME.message)
    end
end

if shortfall ~= ""
    error("SectionTracker:WriteUnconfirmed", "%s", shortfall)
end

report = table( ...
    uids(:), sheetRows(:), ...
    repmat(strjoin(writeColumns, ", "), numel(rows), 1), ...
    repmat(stamp, numel(rows), 1), ...
    keys(:), ...
    VariableNames = ["Uid", "SheetRow", "Columns", "UpdatedAt", "ImageFilename"]);

end

function pairs = validate_updates(obj, updates)
%VALIDATE_UPDATES Check the requested writes before any of them is sent.
% Everything that can be known to be wrong is caught here, so a batch is either
% sent whole or not at all rather than failing partway through the sheet.

if isempty(updates)
    error("SectionTracker:NoUpdates", ...
        "No columns to write were given.")
end

if mod(numel(updates), 2) ~= 0
    error("SectionTracker:UnpairedUpdates", ...
        "Updates must be column name and value pairs; %d values were given.", ...
        numel(updates))
end

pairs = struct(column = strings(1, 0), value = strings(1, 0));

for iPair = 1:2:numel(updates)
    columnName = string(updates{iPair});
    value = updates{iPair + 1};

    % A number would be stored as rounded text, which sums and sorts in the
    % sheet then pass over. The caller says how it should read instead.
    if ~(isstring(value) || ischar(value)) || ~isscalar(string(value)) ...
            || ismissing(string(value))
        error("SectionTracker:BadUpdateValue", ...
            "The value for '%s' must be a single piece of text. A number is " + ...
            "not accepted, because it would be stored as rounded text; pass " + ...
            "the exact text the cell should hold. Pass """" to clear a cell.", ...
            columnName)
    end

    if strcmpi(columnName, obj.UidColumn)
        error("SectionTracker:ProtectedColumn", ...
            "'%s' identifies the row and is never rewritten. " + ...
            "Use ENSURESCHEMA to give a row an identifier it lacks.", obj.UidColumn)
    end

    if strcmpi(columnName, obj.UpdatedColumn)
        error("SectionTracker:ProtectedColumn", ...
            "'%s' is stamped automatically on every write and cannot be set.", ...
            obj.UpdatedColumn)
    end

    if ~obj.hasColumn(columnName)
        error("SectionTracker:NoSuchColumn", ...
            "The '%s' tab has no column named '%s'. It has: %s.", ...
            obj.SheetName, columnName, strjoin(obj.ColumnNames, ", "))
    end

    if any(strcmpi(pairs.column, columnName))
        error("SectionTracker:DuplicateUpdate", ...
            "Column '%s' was given a value twice.", columnName)
    end

    % Stored under the header's own spelling, because the table is indexed by
    % exact name later even though callers may name a column in any case.
    pairs.column(end+1) = obj.canonicalColumn(columnName);
    pairs.value(end+1) = string(value);
end

if ~obj.hasColumn(obj.UpdatedColumn)
    error("SectionTracker:NoTimestampColumn", ...
        "The '%s' tab has no '%s' column, so a write could not be dated. " + ...
        "Run ENSURESCHEMA first.", obj.SheetName, obj.UpdatedColumn)
end

end

function batch = build_batch(sheetName, sheetRows, sheetColumns, values)
%BUILD_BATCH Turn per-row cell writes into as few rectangles as possible.
% Columns that happen to sit next to each other go out as one range. That is
% worth doing because the two columns this class maintains are appended
% together and so are always adjacent, which halves the request for the common
% case of stamping a value and its timestamp.

[sheetColumns, order] = sort(sheetColumns);
values = values(order);

runStart = [1, find(diff(sheetColumns) ~= 1) + 1];
runEnd = [runStart(2:end) - 1, numel(sheetColumns)];

batch = struct(range = {}, values = {});

for iRow = 1:numel(sheetRows)
    for iRun = 1:numel(runStart)
        span = runStart(iRun):runEnd(iRun);

        batch(end+1) = struct( ...
            range = gsheet.a1Range(sheetName, sheetRows(iRow), sheetColumns(span(1)), ...
                sheetRows(iRow), sheetColumns(span(end))), ...
            values = values(span)); %#ok<AGROW>
    end
end

end

function written = list_cells(uids, keys, sheetRows, columns, sheetColumns, values, anchorHeader, anchorValue)
%LIST_CELLS Every cell of a write, as RECOVERCELLS takes them.
% The time stamp is what marks a row of this write.

anchorColumn = sheetColumns(columns == anchorHeader);
written = struct(sheetRow = {}, sheetColumn = {}, header = {}, value = {}, ...
    uid = {}, key = {}, anchorColumn = {}, anchorHeader = {}, anchorValue = {});

for iRow = 1:numel(sheetRows)
    for iColumn = 1:numel(columns)
        written(end+1) = struct( ...
            sheetRow = sheetRows(iRow), ...
            sheetColumn = sheetColumns(iColumn), ...
            header = columns(iColumn), ...
            value = values(iColumn), ...
            uid = uids(iRow), ...
            key = keys(iRow), ...
            anchorColumn = anchorColumn, ...
            anchorHeader = anchorHeader, ...
            anchorValue = anchorValue); %#ok<AGROW>
    end
end

end

function sheetRows = verify_write(obj, uids, keys, columns, values, sheetColumns, written, originals)
%VERIFY_WRITE Confirm that every row holds the values that were meant for it.
% This is the answer to the gap the Sheets API leaves open. It cannot prevent
% the tab changing between the read and the write, so what the rows hold
% afterwards is what decides. A row that has moved since is no failure as long
% as its values moved with it.
%
% A cell that already held the value sent to it reads correctly wherever that
% value went. So each column also has to be where its values were sent, and when
% one is not, the cells that were written are looked at one by one.
%
% Returns where each row sits now.

obj.read(afterWrite = true);

present = obj.column(obj.UidColumn);
names = obj.column(obj.KeyColumn);

sheetRows = zeros(numel(uids), 1);
lost = strings(0, 1);
different = strings(0, 1);

for iUid = 1:numel(uids)
    row = find(present == uids(iUid));

    if numel(row) ~= 1 || ~strcmp(names(row), keys(iUid))
        lost(end+1) = keys(iUid); %#ok<AGROW>
        continue
    end

    sheetRows(iUid) = obj.SheetRows(row);

    for iColumn = 1:numel(columns)
        actual = obj.column(columns(iColumn));

        if ~obj.hasColumn(columns(iColumn)) ...
                || ~strcmp(actual(row), strtrim(values(iColumn)))
            different(end+1) = keys(iUid) + " (" + columns(iColumn) ...
                + ": wrote '" + values(iColumn) + "', reads '" + actual(row) + "')"; %#ok<AGROW>
        end
    end
end

asExpected = isempty(lost) && isempty(different);
[inPlace, shifts] = compare_columns(obj, columns, sheetColumns);

if asExpected && inPlace
    return
end

outcome = obj.recoverCells(written, originals);

if asExpected && outcome.nStray == 0
    % Every written cell was found where it was sent, or all the columns moved
    % by the same amount: they moved together, after the write.
    if outcome.nUnplaced == 0 || all(shifts == shifts(1))
        return
    end

    error("SectionTracker:WriteUnconfirmed", ...
        "Columns were moved while the change was being written. The %d row(s) " + ...
        "hold what was meant for them, but another cell may have been written " + ...
        "over. Check the sheet's version history for: %s", ...
        numel(keys), SectionTracker.listSome(keys, ", "))
end

if isempty(lost) && outcome.nStray == 0
    error("SectionTracker:WriteUnconfirmed", ...
        "The sheet reads back differently in %d cell(s): %s", ...
        numel(different), SectionTracker.listSome(different, "; "))
end

error("SectionTracker:WriteMisplaced", ...
    "The tab changed while it was being written. Meant for %d row(s): %s. %s", ...
    numel(keys), SectionTracker.listSome(keys, ", "), outcome.text)

end

function [inPlace, shifts] = compare_columns(obj, columns, sheetColumns)
%COMPARE_COLUMNS Whether the values were sent to where their columns are now.
%
% Returns
%   inPlace: True when each sheet column written to carries the header meant.
%   shifts: How far each column now is from where its values were sent, NaN for
%     one that is gone.

headerIndex = obj.HeaderRow - obj.Grid.firstRow + 1;
headers = SectionTracker.canonicalHeader(obj.Grid.values(headerIndex, :));

inPlace = true;
shifts = nan(1, numel(columns));

for iColumn = 1:numel(columns)
    position = sheetColumns(iColumn) - obj.Grid.firstColumn + 1;
    inPlace = inPlace ...
        && SectionTracker.textAt(headers, 1, position) == columns(iColumn);

    if obj.hasColumn(columns(iColumn))
        shifts(iColumn) = obj.columnNumber(columns(iColumn)) - sheetColumns(iColumn);
    end
end

end
