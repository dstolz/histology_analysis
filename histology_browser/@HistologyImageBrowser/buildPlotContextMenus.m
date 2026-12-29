function buildPlotContextMenus(obj)
%BUILDPLOTCONTEXTMENUS Build the right-click menus the image tiles and the
%profile axes hand out.
%
% Two menus are built once and shared by every object drawn in a plot, rather
% than one menu per tile: a twelve tile view would otherwise build and throw
% away twelve copies of the same twenty items on every redraw, which is the
% exact cost REFRESHOVERLAYS exists to avoid. Sharing them means the items
% cannot capture which tile they belong to, so the tile under the pointer is
% recorded when the menu opens and the per-tile items read it back.
%
% Nothing here decides what an option means. Every item either writes the panel
% control it mirrors and runs that control's own callback through
% CHOOSEFROMMENU, or calls RUNSHORTCUT, so a right-click, a click on the panel,
% a pick from the Display menu, and a key press are one code path. The item
% builders below repeat the shape of the ones in BUILDDISPLAYMENU because local
% functions cannot be shared between files; what they must not repeat, and do
% not, is any knowledge of what the options do.
%
% Check marks and enable states are not maintained here either. Each mirrored
% item is recorded in DISPLAYMIRRORS, which is the list SYNCDISPLAYMENU already
% walks after every display change, so these menus follow the panel for free.
%
% Called lazily from ATTACHCONTEXTMENU rather than from BUILDUI, because
% BUILDDISPLAYMENU empties DISPLAYMIRRORS when it runs and it runs after the
% view panel is built; waiting until the first tile is drawn puts these
% registrations safely after it.
%
% See also ATTACHCONTEXTMENU, SYNCDISPLAYMENU, CHOOSEFROMMENU, RUNSHORTCUT.

obj.TileContextMenu = uicontextmenu(obj.Fig);
obj.TileContextMenu.ContextMenuOpeningFcn = @(src, evt) note_clicked_object(obj, src, evt);

% The section the items below will act on is not the one the panel is showing,
% so it is named at the top of the menu. Disabled, because it is a heading
% rather than something to pick.
uimenu(obj.TileContextMenu, ...
    Text = "Section", ...
    Enable = "off", ...
    Tag = "contextTileLabel");

% -- What this tile shows -------------------------------------------------
choice(obj, obj.TileContextMenu, obj.VariantDropDown, "Image", Separator = true);
choice(obj, obj.TileContextMenu, obj.ChannelDropDown, "Channel");
item(obj, obj.TileContextMenu, "Next Channel", "nextChannel", ...
    @() obj.runShortcut("nextChannel"));

% Of the channel under the pointer, or of each one in a merge.
obj.buildColormapMenu(obj.TileContextMenu, @() obj.clickedPages());
choice(obj, obj.TileContextMenu, obj.BackgroundDropDown, "Background");

% The window shows the histogram of the marked tile, so the item marks the tile
% that was right-clicked first -- the same thing a left-click on it does.
item(obj, obj.TileContextMenu, "Adjust Contrast...", "adjustContrast", ...
    @() adjust_clicked_contrast(obj));

% -- Overlays -------------------------------------------------------------
toggle(obj, obj.TileContextMenu, obj.ShowRoiCheck, "Line ROI", "toggleRoiOverlay", ...
    Separator = true);
toggle(obj, obj.TileContextMenu, obj.ShowBandCheck, "Sampling Band", "toggleBandOverlay");
toggle(obj, obj.TileContextMenu, obj.ColorByIntensityCheck, "Shade ROI by Intensity", ...
    "toggleIntensityShading");
toggle(obj, obj.TileContextMenu, obj.ShowBandGridCheck, "Band Grid");
toggle(obj, obj.TileContextMenu, obj.ShowSurfaceCheck, "Brain Surface Marks", ...
    "toggleSurfaceOverlay");
toggle(obj, obj.TileContextMenu, obj.ShowScaleBarCheck, "Scale Bar");

% -- This tile's ROI ------------------------------------------------------
% These three are the reason the clicked tile is recorded at all: they are the
% items whose subject is the section under the pointer rather than the view.
tileToggle = toggle(obj, obj.TileContextMenu, obj.EditRoiButton, "Edit ROI", ...
    "toggleEditRoi", Separator = true);
tileToggle.MenuSelectedFcn = @(~,~) edit_clicked_roi(obj);

item(obj, obj.TileContextMenu, "Draw Line", "drawRoi", @() draw_clicked_roi(obj));
item(obj, obj.TileContextMenu, "Open Containing Folder", "openFolder", ...
    @() open_clicked_folder(obj));
item(obj, obj.TileContextMenu, "Open in Fiji", "openInFiji", ...
    @() open_clicked_in_fiji(obj));

% -- Output ---------------------------------------------------------------
item(obj, obj.TileContextMenu, "Open in Figure", "openInFigure", ...
    @() obj.runShortcut("openInFigure"), Separator = true);
item(obj, obj.TileContextMenu, "Export View", "exportView", ...
    @() obj.runShortcut("exportView"));

build_profile_menu(obj);

% The panel already holds the state these items mirror, so one sync fills the
% choice submenus in and sets every check mark before the menu is first opened.
obj.syncDisplayMenu();

end

function build_profile_menu(obj)
%BUILD_PROFILE_MENU Build the menu the profile axes and its traces raise.
% The overlay toggles and the colormaps are left off it: they are about the
% tiles, and a menu offering settings that visibly do nothing to the thing
% clicked is worse than a short one. Where the plot sits, which channels it
% shows, how its axes are scaled, and how to get the view out of the window, are
% what is actually being asked here.

obj.ProfileContextMenu = uicontextmenu(obj.Fig);
obj.ProfileContextMenu.ContextMenuOpeningFcn = @(src, evt) note_clicked_object(obj, src, evt);

choice(obj, obj.ProfileContextMenu, obj.ProfileLayoutDropDown, "Profiles");
choice(obj, obj.ProfileContextMenu, obj.ProfileChannelsDropDown, "Profile Channels");

% The normalizations are the settings whose subject is this plot and nothing
% else, so unlike the overlay toggles and the colormaps they belong on the menu
% the plot itself raises.
choice(obj, obj.ProfileContextMenu, obj.ProfileNormDropDown, "Normalize", ...
    Separator = true);
choice(obj, obj.ProfileContextMenu, obj.ProfileScopeDropDown, "Normalize Over");
choice(obj, obj.ProfileContextMenu, obj.ProfileDistanceDropDown, "Distance Axis");

item(obj, obj.ProfileContextMenu, "Open in Figure", "openInFigure", ...
    @() obj.runShortcut("openInFigure"), Separator = true);
item(obj, obj.ProfileContextMenu, "Export View", "exportView", ...
    @() obj.runShortcut("exportView"));

end

function menu = choice(obj, parent, control, text, options)
%CHOICE Mirror a dropdown as a submenu with one checked item per choice.
% Left empty here on purpose: SYNCDISPLAYMENU fills the items in and rebuilds
% them whenever the dropdown's own list changes, which the channel list and the
% background list both do while the window is open.

arguments
    obj
    parent
    control
    text (1,1) string
    options.Separator (1,1) logical = false
end

menu = uimenu(parent, ...
    Text = text, ...
    Separator = matlab.lang.OnOffSwitchState(options.Separator));

record(obj, "choice", menu, control, text);

end

function menu = toggle(obj, parent, control, text, action, options)
%TOGGLE Mirror a checkbox or state button as a checked menu item.
% An option that has a key of its own runs through RUNSHORTCUT, which picks up
% the status message the key press produces as well as the toggle. One without
% a key writes the control and runs that control's own callback instead, since
% naming an action KEYBINDINGS does not carry would reach nothing but a "no
% handler" message.

arguments
    obj
    parent
    control
    text (1,1) string
    action (1,1) string = ""
    options.Separator (1,1) logical = false
end

if action == ""
    selected = @(~,~) obj.chooseFromMenu(control, ~control.Value);
else
    selected = @(~,~) obj.runShortcut(action);
end

menu = uimenu(parent, ...
    Text = text + obj.shortcutHint(action), ...
    Separator = matlab.lang.OnOffSwitchState(options.Separator), ...
    MenuSelectedFcn = selected);

record(obj, "toggle", menu, control, text);

end

function menu = item(obj, parent, text, action, selected, options)
%ITEM Add a plain menu item that carries out one named action.
% The action name is passed even when the callback is not RUNSHORTCUT itself,
% because it is what SHORTCUTHINT reads to advertise the key, and a per-tile
% item must still name the same key the panel button does.

arguments
    obj
    parent
    text (1,1) string
    action (1,1) string
    selected function_handle
    options.Separator (1,1) logical = false
end

menu = uimenu(parent, ...
    Text = text + obj.shortcutHint(action), ...
    Separator = matlab.lang.OnOffSwitchState(options.Separator), ...
    MenuSelectedFcn = @(~,~) selected());

end

function record(obj, kind, menu, control, label)
%RECORD Add one item to the mirror list SYNCDISPLAYMENU walks.
% The struct has to match the one BUILDDISPLAYMENU builds field for field,
% because the two lists are the same list.

obj.DisplayMirrors(end + 1, 1) = struct( ...
    Kind = kind, ...
    Menu = menu, ...
    Controls = {{control}}, ...
    Label = label, ...
    Format = "");

end

function note_clicked_object(obj, src, evt)
%NOTE_CLICKED_OBJECT Record the tile the right-click landed on, and name it.
% Called as the menu opens, which is the only moment the object under the
% pointer is knowable: the items themselves are shared by every tile.

obj.ContextAxes = clicked_axes(obj, evt);

heading = findobj(src, Tag = "contextTileLabel");

if isempty(heading)
    return
end

stem = HistologyImageBrowser.tileStem(obj.ContextAxes);

if stem == ""
    heading.Text = "No section under the pointer";
    return
end

heading.Text = "Section:  " + stem;

% The Colormap submenu is about the tile that was clicked: its channel, or on a
% merge each of its channels.
obj.syncDisplayMenu();

end

function ax = clicked_axes(obj, evt)
%CLICKED_AXES Resolve the axes holding whatever was right-clicked.
% The opening event names the object the menu came up on, which is the reliable
% answer and the one used when it is there. CurrentObject is the fallback for a
% release whose event data does not carry it; it is what the figure last
% recorded a click on, which is the same object in every case that matters
% here.

ax = [];

target = [];

try
    target = evt.ContextObject;
catch
    % Event data without that field, including the plain struct a test hands
    % in; the figure is asked instead.
end

if isempty(target) || ~all(isgraphics(target))
    try
        target = obj.Fig.CurrentObject;
    catch
        target = [];
    end
end

if isempty(target) || ~all(isgraphics(target))
    return
end

found = ancestor(target(1), "axes");

if isempty(found)
    return
end

ax = found;

end

function edit_clicked_roi(obj)
%EDIT_CLICKED_ROI Start or finish editing the ROI of the tile under the pointer.

if ~target_clicked_tile(obj)
    return
end

obj.runShortcut("toggleEditRoi");

end

function draw_clicked_roi(obj)
%DRAW_CLICKED_ROI Draw a new line on the tile under the pointer.

if ~target_clicked_tile(obj)
    return
end

obj.runShortcut("drawRoi");

end

function open_clicked_folder(obj)
%OPEN_CLICKED_FOLDER Reveal the folder of the section under the pointer.

if ~target_clicked_tile(obj)
    return
end

obj.runShortcut("openFolder");

end

function adjust_clicked_contrast(obj)
%ADJUST_CLICKED_CONTRAST Open the Adjust Contrast window on the tile under the
% pointer.
% Except while another section's ROI is being edited. Moving the mark then means
% leaving that edit, with a prompt about saving it, and looking at a histogram is
% no reason to ask; the window opens on the edited section instead.

if ismember(obj.RoiEditStem, ["", HistologyImageBrowser.tileStem(obj.ContextAxes)])
    target_clicked_tile(obj);
end

obj.runShortcut("adjustContrast");

end

function open_clicked_in_fiji(obj)
%OPEN_CLICKED_IN_FIJI Open the section under the pointer in Fiji.

if ~target_clicked_tile(obj)
    return
end

obj.runShortcut("openInFiji");

end

function ready = target_clicked_tile(obj)
%TARGET_CLICKED_TILE Make the right-clicked tile's section the one acted on.
% ONTOGGLEEDITROI, ONDRAWROI and ONOPENFOLDER all work on the section
% ACTIVEROISTEM names, so pointing that at the clicked tile is what makes
% "this tile" reach them without any of those files learning about the pointer.
%
% What this must not do is narrow the selection to the clicked section, which
% is how it used to work. Selecting one row redraws the view as a single tile,
% so right-clicking one section of a dozen threw the other eleven off screen --
% blowing the clicked one up to full screen in the act of asking to edit it,
% and undoing the comparison the run was selected for. The selection is left
% exactly as it was and only the target moves.
%
% Returns
%   ready: False when the tile could not be targeted, in which case the item
%       does nothing rather than acting on some other section. SETROITARGET
%       declines a tile that is not on screen, and a click on Cancel in the
%       unsaved-ROI prompt it may raise.

ready = false;

stem = HistologyImageBrowser.tileStem(obj.ContextAxes);

if stem == ""
    return
end

ready = obj.setRoiTarget(stem, HistologyImageBrowser.tilePage(obj.ContextAxes));

end
