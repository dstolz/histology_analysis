function onCatalogDisplayChanged(obj, event)
%ONCATALOGDISPLAYCHANGED Reorder obj.View to match a sort the user just made.
% Column sorting used to be switched off here, because obj.Selection holds
% indices into obj.View and a widget that quietly showed the rows in some other
% order would have made every one of those indices point at the wrong section.
% It is on now, and the invariant is kept a different way: the new order is
% taken from the widget and applied to obj.View itself, then the table is
% rewritten from the reordered view, so Data and DisplayData go back to holding
% the same rows in the same order and an index into either still names the same
% section. The question of whether Selection counts rows of Data or of
% DisplayData never has to be answered, because after this runs there is no
% difference between them.
%
% The order is read out of the widget rather than recomputed from the Sort by
% code, so this cannot disagree with the widget about how it orders strings,
% numbers, or blanks -- whatever it decided, obj.View is made to match. The
% exception is the columns in NaturalSortColumns, which the widget orders as
% text, 10A before 2B: those rows are put in CATALOGSORTORDER's order instead.
%
% Which column was clicked is read from the event, because two columns can order
% the rows alike and only the event tells them apart. The direction is worked
% out by reproducing the order, and so is the column when the event does not
% name one. The reproduction is what makes the sort worth remembering: a column
% and direction are recorded only when sorting the previous order by that column
% gives the displayed one, blanks aside, which APPLYFILTERS puts last. A sort
% that cannot be reproduced is still applied; it is just not written down.
%
% Assigning Data drops the widget's own sort state, so the arrow leaves the
% header even though the rows stay in the order it put them in. That is
% accurate rather than unfortunate: the table is now showing Data in Data's own
% order, and the order is remembered here instead. It does mean the first
% repeat click on a header re-sorts ascending and changes nothing, with the
% click after it reaching descending.
%
% See also WRITECATALOGTABLE, CATALOGSORTORDER, APPLYFILTERS,
% BUILDCATALOGTABLE, SELECTEDROWS.

arguments
    obj
    event = []
end

if obj.CatalogTableSyncing || height(obj.View) == 0
    return
end

key = HistologyImageBrowser.CatalogKeyColumn;

before = obj.CatalogTable.Data;
displayed = obj.CatalogTable.DisplayData;

if ~istable(displayed) || ~ismember(key, string(displayed.Properties.VariableNames))
    return
end

order = string(displayed.(key));
current = string(obj.View.Stem);

% Nothing moved. A repeat click on a column already in that order lands here,
% and returning without rewriting Data leaves the widget holding the sort state
% it just set, so the click after it toggles the direction as usual.
if numel(order) ~= numel(current) || isequal(order, current)
    return
end

[found, position] = ismember(order, current);

if ~all(found)
    % The widget is showing rows this view cannot account for, which means the
    % two have come apart rather than that the user sorted. Reordering the view
    % from it would put the mismatch into obj.View, so it is left alone.
    return
end

% Carried by stem rather than by row number, because the row numbers are about
% to mean something else.
selectedStems = string(obj.selectedRows().Stem);

[field, direction, sorted] = infer_sort(before, order, clicked_heading(event, before));

% The widget starts again at ascending after every write of Data. A click that
% asks for the ascending order the rows are already in is therefore a repeat
% click, and turns the order round.
if field ~= "" && direction == "ascend" && isequal(sorted, current) ...
        && field == obj.CatalogSortColumn && obj.CatalogSortDirection == "ascend"
    direction = "descend";
    sorted = sorted_keys(before, field, direction);
end

[found, moved] = ismember(sorted, current);

if all(found)
    position = moved;
end

obj.View = obj.View(position, :);

obj.CatalogSortColumn = field;
obj.CatalogSortDirection = direction;
obj.CatalogSortPreset = string(obj.SortDropDown.Value);

obj.writeCatalogTable();

restore_selection(obj, selectedStems);

obj.savePreferences();

announce(obj);

end

function heading = clicked_heading(event, before)
%CLICKED_HEADING The heading the event says was clicked, "" when it names none.
% The column comes as a variable name or as its number in Data. Either is used
% only when it names a column that can be sorted on.

heading = "";
names = string(before.Properties.VariableNames);

for property = ["InteractionVariable", "InteractionColumn"]
    try
        value = event.(property);
    catch
        continue
    end

    if isnumeric(value) && isscalar(value) && ismember(value, 1:numel(names))
        value = names(value);
    end

    if (ischar(value) || isstring(value)) && isscalar(string(value)) ...
            && ismember(string(value), HistologyImageBrowser.CatalogColumnHeadings) ...
            && ismember(string(value), names)
        heading = string(value);
        return
    end
end

end

function [field, direction, order] = infer_sort(before, order, clicked)
%INFER_SORT Name the column sort that produced a display order, if one did.
% Only the clicked column is tried when it is known. Otherwise every shown
% column is, both ways, and the first that reproduces the order wins. Columns
% whose text order is also the order CATALOGSORTORDER gives come first, so one
% that matches only as text, 10A before 2B, never takes the place of one that
% matches outright.
%
% The widget may put blanks at either end, so both are tried.
%
% ORDER comes back as the stems in the order the rows are to be in. That is the
% displayed order, except that blanks go last and a column the widget sorted as
% text is sorted by its numbers when CATALOGSORTORDER does that.

field = "";
direction = "ascend";

% One row is in every order at once, so nothing can be told from it.
if height(before) < 2
    return
end

keys = string(before.(HistologyImageBrowser.CatalogKeyColumn));

headings = string(before.Properties.VariableNames);
headings = headings(ismember(headings, HistologyImageBrowser.CatalogColumnHeadings));

if clicked ~= ""
    headings = clicked;
end

for outright = [true, false]
    for heading = headings
        for candidate = ["ascend", "descend"]
            rows = column_sort_order(before.(heading), candidate);

            if outright && ~isequal(rows, ...
                    HistologyImageBrowser.catalogSortOrder(before, heading, candidate))
                continue
            end

            blank = is_blank(before.(heading));
            blank = blank(rows);
            blanksFirst = [rows(blank); rows(~blank)];

            if isequal(keys(rows), order) || isequal(keys(blanksFirst), order)
                field = HistologyImageBrowser.CatalogColumnFields( ...
                    HistologyImageBrowser.CatalogColumnHeadings == heading);
                direction = candidate;
                order = sorted_keys(before, field, direction);

                return
            end
        end
    end
end

end

function tf = is_blank(values)
%IS_BLANK Which values of a column COLUMN_SORT_ORDER treats as missing.

tf = false(numel(values), 1);

if isstring(values)
    tf = ismissing(values) | values == "";
elseif isfloat(values)
    tf = isnan(values);
end

end

function keys = sorted_keys(before, field, direction)
%SORTED_KEYS The stems of a display table, sorted by one of its columns.

heading = HistologyImageBrowser.CatalogColumnHeadings( ...
    HistologyImageBrowser.CatalogColumnFields == field);

keys = string(before.(HistologyImageBrowser.CatalogKeyColumn));
keys = keys(HistologyImageBrowser.catalogSortOrder(before, heading, direction));

end

function restore_selection(obj, stems)
%RESTORE_SELECTION Put the selection back on the sections it was on.
% Nothing is redrawn. The same sections are still selected, and the tiles are
% drawn from the sections rather than from where they sit in the table, so
% running the selection callback would rebuild a layout identical to the one
% already on screen -- and would end an ROI edit that has not moved.

if isempty(stems)
    obj.CatalogTable.Selection = [];
    obj.Selection = [];

    return
end

rows = find(ismember(string(obj.View.Stem), stems));

if isempty(rows)
    obj.CatalogTable.Selection = [];
    obj.Selection = [];

    return
end

% Row selections must be given as a row vector.
obj.CatalogTable.Selection = rows(:)';
obj.Selection = rows(:);

end

function announce(obj)
%ANNOUNCE Say what the table was sorted by, or that the order is not kept.
% The header arrow is gone by the time this runs, so the status bar is the only
% place left that says which column the rows are in the order of.

if obj.CatalogSortColumn == ""
    obj.setStatus("Sections reordered. This order cannot be restored, so it is not remembered.");
    return
end

spec = find(HistologyImageBrowser.CatalogColumnFields == obj.CatalogSortColumn, 1);

if obj.CatalogSortDirection == "descend"
    sense = "descending";
else
    sense = "ascending";
end

obj.setStatus("Sections sorted by %s, %s.", ...
    HistologyImageBrowser.CatalogColumnHeadings(spec), sense);

end
