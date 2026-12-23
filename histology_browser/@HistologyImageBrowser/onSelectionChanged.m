function onSelectionChanged(obj)
%ONSELECTIONCHANGED Record the selected rows, refresh channels, and redraw.

selection = obj.CatalogTable.Selection;
previous = obj.Selection;

% Taken as indices into obj.View, which is safe with column sorting on because
% ONCATALOGDISPLAYCHANGED reorders obj.View to whatever the user sorted the
% table into. Data and DisplayData therefore hold the same rows in the same
% order, and whether the widget is counting rows of one or of the other makes
% no difference to what this index names.
%
% With SelectionType "row" the table reports a plain vector of row indices,
% so flatten rather than indexing a column that does not exist.
if isempty(selection)
    obj.Selection = [];
else
    obj.Selection = unique(selection(:));
end

% An ROI edit belongs to one section, so moving off it ends the edit. The
% prompt comes before anything else reacts to the move, so when the user stays
% with the edit, or its save failed, the selection goes back to the edited
% section and the tiles already on screen are still the right ones.
if obj.RoiEditStem ~= "" && ~obj.isEditedStemSelected() && ~obj.exitRoiEdit(true)
    if select_edited_again(obj, previous)
        obj.updateRoiEditControls();
        return
    end
end

% The green "saved" mark is a confirmation of the write just made, not a
% property of the file, so it lasts only as long as the section it was made on
% is still on screen.
selectedStems = obj.selectedRows();

if obj.RoiSavedStem ~= "" && ~(height(selectedStems) > 0 ...
        && any(string(selectedStems.Stem) == obj.RoiSavedStem))
    obj.RoiSavedStem = "";
    obj.RoiSavedKey = "";
end

% The tile the user picked for the ROI controls is a mark they put on something
% now off screen, not a property of the section, so it is dropped rather than
% left to reappear if the same run of sections is selected again later.
% ACTIVEROISTEM would ignore it either way; this is so it cannot come back.
if obj.RoiTargetStem ~= "" && ~any(obj.drawnStems() == obj.RoiTargetStem)
    obj.RoiTargetStem = "";
end

refresh_channel_choices(obj);

% The ROI the controls point at is settled before the redraw, so the dropdown
% and the tile agree from the first frame. ACTIVEROIKEY keeps the region last
% chosen when the new section also has it, so stepping down a series stays on
% one region rather than jumping to whichever ROI each section lists first.
if height(selectedStems) == 1
    obj.ActiveRoiKey = obj.activeRoiKey(selectedStems(1, :));
end

obj.updateRoiEditControls();

% The colormap that reads well for one stain rarely reads well for another,
% so the section now selected comes back in the maps its stain's channels were
% last shown in, and with the contrast it was last shown with. Set before the
% redraw, so the tiles are drawn once.
obj.applyStainColormap();
obj.applyStainContrast();

obj.renderSelection();

% The hint names the section the ROI buttons will act on, and the selection
% just moved it.
obj.updateRoiEditControls();

warn_if_edit_off_screen(obj);

end

function unchanged = select_edited_again(obj, previous)
%SELECT_EDITED_AGAIN Put the selection back on the section still being edited.
% The rows selected before are used when the edited section is among them, which
% it is unless the view has been replaced since. Otherwise that section is
% selected alone, and when the view does not hold it the selection is left where
% it went: the edit stays open either way, and Save still finds its section.
%
% Returns
%   unchanged: True when the selection is the one the tiles were drawn from.

unchanged = false;

edited = find(string(obj.View.Stem) == obj.RoiEditStem, 1);

if isempty(edited)
    return
end

previous = previous(previous >= 1 & previous <= height(obj.View));
unchanged = any(previous == edited);

if ~unchanged
    previous = edited;
end

% Row selections must be given as a row vector.
obj.CatalogTable.Selection = previous(:)';
obj.Selection = previous(:);

end

function warn_if_edit_off_screen(obj)
%WARN_IF_EDIT_OFF_SCREEN Say when the edited section is selected but not drawn.
% The geometry lives in the browser rather than in the graphics object, so an
% edit survives its tile falling outside the Max tiles cap and Save still
% writes it. Only the draggable handle is gone, and losing the handle without a
% word would read as the edit itself having been dropped.

if obj.RoiEditStem == ""
    return
end

if ~isempty(obj.RoiEditor) && isvalid(obj.RoiEditor)
    return
end

if ~obj.showImages()
    obj.setWarning("%s is still being edited, but this layout draws no tiles. Set Profiles to one that shows them to drag it again.", ...
        obj.RoiEditStem);

    return
end

ax = obj.tileAxes(obj.RoiEditStem);

if ~isempty(ax) && ~HistologyImageBrowser.tileStamp(ax, "Measured", true)
    obj.setWarning("%s is still being edited, but the image on screen is not the shape of the one it is measured on. Set Image to Projection to drag it again.", ...
        obj.RoiEditStem);

    return
end

obj.setWarning("%s is still being edited, but its tile is not on screen. Raise Max tiles to drag it again.", ...
    obj.RoiEditStem);

end

function refresh_channel_choices(obj)
%REFRESH_CHANNEL_CHOICES Offer only the channels the selected images contain.

rows = obj.selectedRows();

if isempty(rows) || height(rows) == 0
    return
end

nPages = 1;
names = strings(1, 0);

for iRow = 1:height(rows)
    imagePath = obj.resolveImagePath(rows(iRow, :));

    if imagePath == "" || ~isfile(imagePath)
        continue
    end

    thisPages = HistologyImageBrowser.countPages(imagePath);
    nPages = max(nPages, thisPages);

    % Named after the first section whose stain says what its channels are.
    if ~any(startsWith(names, "Ch "))
        names = HistologyImageBrowser.channelNames(rows.Stain(iRow), thisPages);
    end
end

items = strings(1, nPages);
itemsData = cell(1, nPages);

for iPage = 1:nPages
    if iPage <= numel(names)
        items(iPage) = names(iPage);
    else
        items(iPage) = sprintf("Channel %d", iPage);
    end

    itemsData{iPage} = iPage;
end

if nPages > 1
    items(end + 1) = "Merge (RGB)";
    itemsData{end + 1} = "merge";
    items(end + 1) = "Side by side";
    itemsData{end + 1} = "split";
end

previous = obj.ChannelDropDown.Value;

obj.ChannelDropDown.Items = items;
obj.ChannelDropDown.ItemsData = itemsData;

if is_selectable(previous, itemsData)
    obj.ChannelDropDown.Value = previous;
else
    obj.ChannelDropDown.Value = itemsData{1};
end

steppable = matlab.lang.OnOffSwitchState(nPages > 1);
obj.PreviousChannelButton.Enable = steppable;
obj.NextChannelButton.Enable = steppable;
obj.syncColormapControls();

% The channel list is rebuilt for every selection, so the menu mirroring it has
% to be rebuilt with it.
obj.syncDisplayMenu();

end

function tf = is_selectable(value, itemsData)
%IS_SELECTABLE Test whether a previous channel choice still exists.

tf = false;

for iItem = 1:numel(itemsData)
    if isequal(itemsData{iItem}, value)
        tf = true;
        return
    end
end

end
