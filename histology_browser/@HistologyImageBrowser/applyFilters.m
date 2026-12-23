function applyFilters(obj)
%APPLYFILTERS Reduce the catalog to the rows passing every active filter.
% An empty list box means "no constraint" rather than "match nothing".
%
% Also where the two ways of ordering the rows are reconciled. The Sort by
% preset and a click on a column heading both end as an order of obj.View, and
% the last one the user reached for wins: moving the preset clears the column
% sort, and a column sort otherwise leads with the preset left underneath it as
% the tie-break. That keeps a sort alive across a refilter, which is what a
% user who sorted by plate and then narrowed to one stain expects.
%
% The preset moving is noticed by comparing it against the one recorded when
% the column sort was made, rather than by giving the dropdown a callback of
% its own: BUILDFILTERPANEL owns that control and points it straight at this
% function, so this is the only place both orderings pass through.
%
% An ROI edit whose section the filters would hide is settled first, while the
% view still holds that section. When the user stays with the edit, or its save
% failed, the filters go back to what they were and the view is left alone. An
% edit whose section stays in the view is not touched.
%
% Subject, section, slide and image number are ordered by the size of the
% numbers in them, here as in CATALOGSORTORDER, so 2B comes before 10A.

if height(obj.Catalog) == 0
    obj.View = obj.Catalog;
    obj.refreshCatalogTable();
    return
end

keep = passing_rows(obj);

if obj.RoiEditStem ~= "" && ~any(string(obj.Catalog.Stem(keep)) == obj.RoiEditStem)
    if ~obj.exitRoiEdit(true)
        restore_filters(obj);
        obj.setWarning("Filters not applied: they would hide %s, whose ROI %s has unsaved changes.", ...
            obj.RoiEditStem, obj.roiName(obj.RoiEditKey));

        return
    end

    % A save can give the section its first profile, which the filters read.
    keep = passing_rows(obj);
end

preset = string(obj.SortDropDown.Value);

if preset ~= obj.CatalogSortPreset
    obj.CatalogSortColumn = "";
    obj.CatalogSortPreset = preset;
end

V = sort_view(obj.Catalog(keep, :), preset);

% Carried by stem, because the row numbers are about to mean something else.
selected = obj.selectedRows();
selectedStems = strings(0, 1);

if height(selected) > 0
    selectedStems = string(selected.Stem);
end

obj.View = sort_by_column(obj, V);
obj.AppliedFilters = cellfun(@(control) control.Value, filter_controls(obj), ...
    UniformOutput = false);
obj.refreshCatalogTable(selectedStems);

end

function keep = passing_rows(obj)
%PASSING_ROWS True for each catalog row that passes every active filter.

C = obj.Catalog;
keep = true(height(C), 1);

keep = keep & match_list(obj.SubjectList, C.SubjectID);
keep = keep & match_list(obj.HemisphereList, C.Hemisphere);
keep = keep & match_list(obj.StainList, C.Stain);
keep = keep & match_list(obj.PlateList, C.AtlasPlate);

if obj.ProfileOnlyCheck.Value
    keep = keep & C.NProfiles > 0;
end

keep = keep & match_show(obj.ShowDropDown.Value, C);
keep = keep & match_search(obj, obj.SearchField.Value, C);

end

function controls = filter_controls(obj)
%FILTER_CONTROLS The controls this function reads, in AppliedFilters' order.

controls = {obj.SearchField, obj.SubjectList, obj.HemisphereList, ...
    obj.StainList, obj.PlateList, obj.ProfileOnlyCheck, obj.ShowDropDown, obj.SortDropDown};

end

function restore_filters(obj)
%RESTORE_FILTERS Put the controls back to the values the view was made with.
% Writing a Value from code does not run the control's callback, so this does
% not filter again.

if isempty(obj.AppliedFilters)
    return
end

controls = filter_controls(obj);

for iControl = 1:numel(controls)
    controls{iControl}.Value = obj.AppliedFilters{iControl};
end

end

function V = sort_view(V, sortMode)
%SORT_VIEW Order the filtered rows for display.
% The presets are multi-key orderings with no heading to click, so they stay
% here rather than being expressed as column sorts.

if height(V) == 0
    return
end

switch sortMode
    case "plate"
        keys = ["AtlasPlate", "SubjectID", "SectionID", "Hemisphere"];
    case "stain"
        keys = ["Stain", "SubjectID", "SectionID", "Hemisphere"];
    case "status"
        keys = ["Status", "SubjectID", "SectionID", "Hemisphere"];
    otherwise
        keys = ["SubjectID", "SampleID", "SectionID", "Hemisphere", "Stain"];
end

% Images of one section that differ in nothing else are in the order taken.
keys(end + 1) = "ImageNumber";
K = V(:, keys);

for iKey = 1:numel(keys)
    if ismember(keys(iKey), HistologyImageBrowser.NaturalSortColumns)
        K.(keys(iKey)) = natural_sort_key(K.(keys(iKey)));
    end
end

[~, order] = sortrows(K, keys);
V = V(order, :);

end

function V = sort_by_column(obj, V)
%SORT_BY_COLUMN Put back the column sort the user last made, if there is one.
% Applied to the values the table draws rather than to the catalog values
% behind them, by sorting a display table built for these rows and carrying the
% resulting order back. Those are not always the same ordering -- the Subject
% column drops a prefix on its way to the screen -- and the sort being restored
% is the one the user made on a heading, so it is the drawn values it has to be
% made from.
%
% A column that is no longer shown orders nothing: it would leave the rows in
% an order with nothing on screen to explain it. APPLYCATALOGCOLUMNS already
% drops the sort when its column is hidden, and this is the second half of that
% agreement, for a saved sort read back beside a saved arrangement.

if height(V) == 0 || obj.CatalogSortColumn == ""
    return
end

spec = find(HistologyImageBrowser.CatalogColumnFields == obj.CatalogSortColumn, 1);

if isempty(spec)
    return
end

heading = HistologyImageBrowser.CatalogColumnHeadings(spec);

display = HistologyImageBrowser.catalogDisplayTable(V, obj.CatalogColumns, ...
    roiText = obj.roiListText(V));

% Asked of the table that was actually built rather than of the arrangement,
% because CATALOGDISPLAYTABLE drops any column this catalog does not carry and
% falls back to the default when that leaves nothing.
if ~ismember(heading, string(display.Properties.VariableNames))
    return
end

V = V(HistologyImageBrowser.catalogSortOrder(display, heading, obj.CatalogSortDirection), :);

end

function keep = match_list(list, values)
%MATCH_LIST Keep rows whose value is among the selected list entries.
% A row with no value is listed under the entry for that. A plate that is not a
% number (NaN) has none.

selected = string(list.Value);

if isempty(selected)
    keep = true(numel(values), 1);
    return
end

labels = string(values);
labels(ismissing(labels) | labels == "") = HistologyImageBrowser.NoValueLabel;

keep = ismember(labels, selected);

end

function keep = match_show(choice, C)
%MATCH_SHOW Keep rows with the kind of work left that the Show choice names.
% Each ROI crosses the brain surface at its own depth, so a section with a mark
% on only some of its ROIs still has marks to place. One with no ROI has
% nothing to mark yet, and is listed as having no ROI.

switch string(choice)
    case "noRoi"
        keep = C.NRois == 0;
    case "noProfile"
        keep = C.NProfiles == 0;
    case "noSurface"
        keep = C.NSurfaceMarks < C.NRois;
    case "notes"
        [pairing, tracker] = catalog_notes(C);
        keep = pairing | tracker;
    otherwise
        keep = true(height(C), 1);
end

end

function keep = match_search(obj, searchText, C)
%MATCH_SEARCH Keep rows matching every whitespace-separated search term.
% ROIs are found by the names the table shows as well as by their keys.

searchText = strtrim(string(searchText));

if searchText == ""
    keep = true(height(C), 1);
    return
end

terms = split(searchText);
terms = terms(terms ~= "");

% A missing value would make the whole joined row missing, and a section with
% no plate (NaN) would then match no search at all.
fields = [ ...
    C.Stem, C.SubjectID, C.SectionID, C.Hemisphere, C.Stain, ...
    C.Content, C.ROI, C.Notes, C.ProcessingID, C.Status, ...
    C.Slide, C.SliceID, C.ImageDate, obj.roiListText(C), string(C.AtlasPlate)];
fields(ismissing(fields)) = "";

haystack = lower(join(fields, " ", 2));

keep = true(height(C), 1);

for iTerm = 1:numel(terms)
    keep = keep & contains(haystack, lower(terms(iTerm)));
end

end
