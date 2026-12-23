function buildFilterPanel(obj, parent)
%BUILDFILTERPANEL Build the search box and the multi-select filter lists.

panel = uipanel(parent, Title = "Look Up");
panel.Layout.Row = 1;

grid = uigridlayout(panel, [7 4]);
grid.RowHeight = {"fit", "fit", "fit", 132, "fit", "fit", "fit"};

% Subject IDs are long enough to clip at an even split, while hemisphere and
% plate labels never need more than a few characters, so the columns are
% weighted to match the widest label each list has to show.
grid.ColumnWidth = {"1.7x", "0.9x", "1.2x", "0.9x"};
grid.Padding = [10 10 10 10];
grid.RowSpacing = 6;
grid.ColumnSpacing = 8;

obj.TrackerLinkLabel = uihyperlink(grid, ...
    Text = "", ...
    HyperlinkClickedFcn = @(~,~) obj.onOpenTrackerLink());
obj.TrackerLinkLabel.Layout.Row = 1;
obj.TrackerLinkLabel.Layout.Column = [1 4];
obj.TrackerLinkLabel.Visible = "off";

obj.SearchField = uieditfield(grid, "text", ...
    Placeholder = "Search subject, section, stain, ROI, notes, then Enter", ...
    ValueChangedFcn = @(~,~) obj.applyFilters());
obj.SearchField.Layout.Row = 2;
obj.SearchField.Layout.Column = [1 4];
obj.SearchField.Tooltip = "Type words and press Enter. A section must match every word. " ...
    + "ROI names, slide, slice and image date are searched too." ...
    + obj.shortcutHint("focusSearch");

headers = ["Subject", "Hemisphere", "Stain", "Atlas plate"];

for iHeader = 1:numel(headers)
    label = uilabel(grid, ...
        Text = headers(iHeader), ...
        FontWeight = "bold", ...
        HorizontalAlignment = "left");
    label.Layout.Row = 3;
    label.Layout.Column = iHeader;
end

obj.SubjectList = make_filter_list(obj, grid, 1);
obj.HemisphereList = make_filter_list(obj, grid, 2);
obj.StainList = make_filter_list(obj, grid, 3);
obj.PlateList = make_filter_list(obj, grid, 4);

showGrid = uigridlayout(grid, [1 2]);
showGrid.Layout.Row = 5;
showGrid.Layout.Column = [1 2];
showGrid.RowHeight = {"fit"};
showGrid.ColumnWidth = {"fit", "1x"};
showGrid.Padding = [0 0 0 0];
showGrid.ColumnSpacing = 6;

label = uilabel(showGrid, Text = "Show");
label.Layout.Column = 1;

obj.ShowDropDown = uidropdown(showGrid, ...
    Items = ["All sections", "No ROI yet", "No profile yet", "No surface mark", ...
        "Pairing or tracker notes"], ...
    ItemsData = {"all", "noRoi", "noProfile", "noSurface", "notes"}, ...
    Value = "all", ...
    ValueChangedFcn = @(~,~) obj.applyFilters());
obj.ShowDropDown.Layout.Column = 2;
obj.ShowDropDown.Tooltip = "List the sections with work left. No surface mark: at least one " ...
    + "of the section's ROIs has no brain surface mark file. Pairing or tracker notes: files " ...
    + "that were left out, or a tracker row that is not this section's alone.";

obj.ProfileOnlyCheck = uicheckbox(grid, ...
    Text = "Only with profiles", ...
    ValueChangedFcn = @(~,~) obj.applyFilters());
obj.ProfileOnlyCheck.Layout.Row = 6;
obj.ProfileOnlyCheck.Layout.Column = [1 2];

label = uilabel(grid, Text = "Sort by", HorizontalAlignment = "right");
label.Layout.Row = 5;
label.Layout.Column = 3;

obj.SortDropDown = uidropdown(grid, ...
    Items = ["Subject, section", "Atlas plate", "Stain", "Status"], ...
    ItemsData = {"section", "plate", "stain", "status"}, ...
    Value = "section", ...
    ValueChangedFcn = @(~,~) obj.applyFilters());
obj.SortDropDown.Layout.Row = 5;
obj.SortDropDown.Layout.Column = 4;

obj.CountLabel = uilabel(grid, ...
    Text = "No dataset loaded.", ...
    VerticalAlignment = "center");
obj.CountLabel.Layout.Row = 7;
obj.CountLabel.Layout.Column = [1 4];

% The dataset's own folder, above the count of what was found in it. The
% Sections panel's Open Folder opens one section's folder; this opens the root
% they were all scanned from. REFRESHDATASETMENU greys it while no root is set
% and names the root in its tooltip, as it names it on the Dataset menu.
obj.OpenRootButton = uibutton(grid, "push", ...
    Text = "Open Root", ...
    Icon = browser_icon("folder-root"), ...
    Enable = "off", ...
    ButtonPushedFcn = @(~,~) obj.onOpenRootFolder());
obj.OpenRootButton.Layout.Row = 6;
obj.OpenRootButton.Layout.Column = 3;
obj.OpenRootButton.Tooltip = "Open the dataset's root folder in the file browser.";

obj.ResetFiltersButton = uibutton(grid, "push", ...
    Text = "Reset", ...
    Icon = browser_icon("filter-reset"), ...
    ButtonPushedFcn = @(~,~) obj.onResetFilters());
obj.ResetFiltersButton.Layout.Row = 6;
obj.ResetFiltersButton.Layout.Column = 4;
obj.ResetFiltersButton.Tooltip = "Clear every filter and show the whole catalog." ...
    + obj.shortcutHint("resetFilters");

end

function list = make_filter_list(obj, grid, column)
%MAKE_FILTER_LIST Create one multi-select filter list box.

list = uilistbox(grid, ...
    Items = {}, ...
    Multiselect = "on", ...
    ValueChangedFcn = @(~,~) obj.applyFilters());
list.Layout.Row = 4;
list.Layout.Column = column;
list.Tooltip = "Click to filter; Ctrl-click to add or remove one. With none selected, everything " ...
    + "is shown. " + HistologyImageBrowser.NoValueLabel + " lists the sections that have no value.";

end
