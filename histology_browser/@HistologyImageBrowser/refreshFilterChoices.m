function refreshFilterChoices(obj)
%REFRESHFILTERCHOICES Repopulate the filter lists from the loaded catalog.
% Selections that still exist after a reload are preserved. A list ends with an
% entry for the sections that have no value, when there are any.

if height(obj.Catalog) == 0
    obj.SubjectList.Items = {};
    obj.HemisphereList.Items = {};
    obj.StainList.Items = {};
    obj.PlateList.Items = {};
    return
end

set_items(obj.SubjectList, unique_labels(obj.Catalog.SubjectID));
set_items(obj.HemisphereList, unique_labels(obj.Catalog.Hemisphere));
set_items(obj.StainList, unique_labels(obj.Catalog.Stain));
set_items(obj.PlateList, unique_plate_labels(obj.Catalog.AtlasPlate));

end

function labels = unique_labels(values)
%UNIQUE_LABELS Sorted unique values as a cellstr, blanks as one last entry.

values = string(values);
isBlank = ismissing(values) | values == "";
labels = with_blank_entry(cellstr(unique(values(~isBlank))), any(isBlank));

end

function labels = unique_plate_labels(plates)
%UNIQUE_PLATE_LABELS Sorted atlas plate numbers as a cellstr, blanks as one last entry.

isBlank = isnan(plates);
labels = with_blank_entry(cellstr(string(unique(plates(~isBlank)))), any(isBlank));

end

function labels = with_blank_entry(labels, hasBlank)
%WITH_BLANK_ENTRY Add the entry for sections with no value to a list of labels.

if isempty(labels)
    labels = {};
end

if hasBlank
    labels{end + 1} = char(HistologyImageBrowser.NoValueLabel);
end

end

function set_items(list, labels)
%SET_ITEMS Replace list items while keeping any still-valid selection.

previous = string(list.Value);
list.Items = labels;

if isempty(labels)
    list.Value = {};
    return
end

kept = previous(ismember(previous, string(labels)));
list.Value = cellstr(kept);

end
