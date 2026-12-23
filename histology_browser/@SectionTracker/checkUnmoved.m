function checkUnmoved(obj, originals, sheetRows, uids, keys, headers, sheetColumns)
%CHECKUNMOVED Refuse a write whose cells changed while it was being prepared.
% Internal. The tab is read twice before a write, once to find the rows and once
% to copy the cells as entered. The cells about to be written have to be the
% same in both. When they are not, somebody is editing them, and not sending
% anything is better than putting it right afterwards.
%
% Parameters
%   originals: Struct from READORIGINALS.
%   sheetRows, uids, keys: Sheet row, identifier and Image Filename of each row
%     to be written.
%   headers, sheetColumns: Header and sheet column of each column to be written.
%
% See also SECTIONTRACKER/APPLYUPDATES, SECTIONTRACKER/ENSURESCHEMA.

before = originals.before;
uidColumn = find(originals.headers == obj.UidColumn, 1);
keyColumn = find(originals.headers == obj.KeyColumn, 1);

edited = strings(0, 1);

for iRow = 1:numel(sheetRows)
    row = sheetRows(iRow) - originals.firstRow + 1;
    rowBefore = sheetRows(iRow) - before.firstRow + 1;

    same = SectionTracker.sameEntry(uids(iRow), ...
            SectionTracker.valueAt(originals.cells, row, uidColumn)) ...
        && SectionTracker.sameEntry(keys(iRow), ...
            SectionTracker.valueAt(originals.cells, row, keyColumn));

    for iColumn = 1:numel(sheetColumns)
        column = sheetColumns(iColumn) - originals.firstColumn + 1;
        columnBefore = sheetColumns(iColumn) - before.firstColumn + 1;

        header = SectionTracker.textAt(originals.headers, 1, column);
        same = same && (header == headers(iColumn) || startsWith(header, "="));
        same = same && SectionTracker.sameEntry( ...
            SectionTracker.textAt(before.text, rowBefore, columnBefore), ...
            SectionTracker.valueAt(originals.cells, row, column));
    end

    if ~same
        edited(end+1, 1) = keys(iRow); %#ok<AGROW>
    end
end

if isempty(edited)
    return
end

error("SectionTracker:ChangedBeforeWrite", ...
    "The '%s' tab was edited while the change was being prepared, so it was " + ...
    "not sent. Try again. %d row(s) affected: %s", ...
    obj.SheetName, numel(edited), SectionTracker.listSome(edited, ", "))

end
