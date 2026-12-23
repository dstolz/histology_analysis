function buildToolbar(obj)
%BUILDTOOLBAR Put the things done over and over along the top of the window.
% Nothing here is new. Every tool is a button, a switch, or a menu item the
% window already has, repeated where it can be reached whichever panels are
% hidden: Ctrl+H gives the tiles the whole window, and the toolbar is then what
% is left of the controls.
%
% A tool that stands for a control on the panels is that control seen from
% somewhere else. It shows the control's icon, is greyed when the control is,
% carries the control's tooltip under its name, and a click runs the control's
% own callback -- a switch is written and asked to run its callback, exactly as
% the Display menu does it -- so the toolbar cannot drift from the panel or
% reach anything the panel says is unavailable. SYNCTOOLBAR copies the state
% across whenever the panel settles.
%
% The tools are in the order the work goes: the dataset, moving through its
% sections, editing a line ROI, how the tiles are drawn -- their channel, their
% contrast and the overlays -- which panels are on screen, and getting the view out of the
% window.
%
% See also SYNCTOOLBAR, BUILDDISPLAYPANEL, KEYBINDINGS.

obj.Toolbar = uitoolbar(obj.Fig);

% Each row: the tool's kind, its icon, and either the control it stands for or
% the tooltip and action of one that stands for no single control. A panel
% switch also carries State, which says whether its panel is on screen; its
% action flips the panel. The side by side switch is one of these too. A gap row, whose kind is "", ends a group.
command = @(icon, tooltip, action) struct(Kind = "command", Icon = icon, ...
    Tooltip = tooltip, Action = action, Control = [], State = []);
button = @(control) struct(Kind = "button", Icon = "", Tooltip = "", ...
    Action = [], Control = control, State = []);
switcher = @(control, icon) struct(Kind = "switch", Icon = icon, Tooltip = "", ...
    Action = [], Control = control, State = []);
panel = @(icon, tooltip, state, action) struct(Kind = "panel", Icon = icon, ...
    Tooltip = tooltip, Action = action, Control = [], State = state);
gap = struct(Kind = "", Icon = "", Tooltip = "", Action = [], Control = [], State = []);

tools = [ ...
    command("folder-choose", "Choose the dataset's root folder.", ...
        @() obj.onBrowseRoot())
    command("reload", "Load Dataset: scan the root folder and build the catalog." ...
        + obj.shortcutHint("loadDataset"), @() obj.onLoadData())
    gap
    command("to-top", "First section." + obj.shortcutHint("firstSection"), ...
        @() obj.runShortcut("firstSection"))
    button(obj.PreviousButton)
    button(obj.NextButton)
    command("to-bottom", "Last section." + obj.shortcutHint("lastSection"), ...
        @() obj.runShortcut("lastSection"))
    button(obj.SelectAllButton)
    button(obj.ResetFiltersButton)
    command("measured", "Mark the selected sections measured, or clear the mark " + ...
        "when every one of them has it." + obj.shortcutHint("toggleMeasured"), ...
        @() obj.runShortcut("toggleMeasured"))
    gap
    switcher(obj.EditRoiButton, "pencil")
    button(obj.DrawRoiButton)
    button(obj.AddRoiButton)
    button(obj.SaveRoiButton)
    button(obj.RevertRoiButton)
    button(obj.DetectSurfaceButton)
    button(obj.MarkSurfaceButton)
    button(obj.ClearSurfaceButton)
    gap
    button(obj.PreviousChannelButton)
    button(obj.NextChannelButton)
    panel("side-by-side", "Channels side by side, zooming and panning together." ...
        + obj.shortcutHint("toggleChannelSplit"), ...
        @() obj.channelsSplit(), @() obj.onToggleChannelSplit())
    button(obj.ContrastButton)
    switcher(obj.ShowRoiCheck, "roi-line")
    switcher(obj.ShowBandCheck, "ov-band")
    switcher(obj.ColorByIntensityCheck, "ov-shade")
    switcher(obj.ShowBandGridCheck, "ov-grid")
    switcher(obj.ShowSurfaceCheck, "ov-surface")
    switcher(obj.ShowScaleBarCheck, "ov-scale")
    gap
    panel("panel-left", "Data column: the lookup and the catalog at the left." ...
        + obj.shortcutHint("toggleDataColumn"), ...
        @() ~obj.DataColumnHidden, @() obj.onToggleDataColumn())
    panel("panel-top", "Display row: the display controls above the tiles." ...
        + obj.shortcutHint("toggleDisplayRow"), ...
        @() ~obj.DisplayRowHidden, @() obj.onToggleDisplayRow())
    gap
    button(obj.NewFigureButton)
    button(obj.ExportButton)
    button(obj.ExportDataButton)
    button(obj.FijiButton)
    button(obj.OpenFolderButton)
    gap
    command("keyboard", "Keyboard shortcuts." + obj.shortcutHint("showShortcuts"), ...
        @() obj.onShowShortcuts())];

mirrors = struct(Tool = {}, Kind = {}, Name = {}, Control = {}, State = {});
separate = false;

for iTool = 1:numel(tools)
    T = tools(iTool);

    if T.Kind == ""
        separate = true;
        continue
    end

    if ismember(T.Kind, ["switch", "panel"])
        tool = uitoggletool(obj.Toolbar);
    else
        tool = uipushtool(obj.Toolbar);
    end

    tool.Separator = matlab.lang.OnOffSwitchState(separate);
    separate = false;

    % A tool standing for a button shows the button's own icon, so the two
    % cannot come to look different.
    if T.Icon ~= ""
        name = T.Icon;
        tool.Icon = browser_icon(name);
    else
        [~, name] = fileparts(string(T.Control.Icon));
        tool.Icon = T.Control.Icon;
    end

    tool.Tooltip = T.Tooltip;
    tool.ClickedCallback = @(source, ~) clicked(obj, source, T);

    mirrors(end + 1, 1) = struct(Tool = tool, Kind = T.Kind, Name = name, ...
        Control = T.Control, State = T.State); %#ok<AGROW>
end

obj.ToolbarMirrors = mirrors;
obj.syncToolbar();

end

function clicked(obj, tool, T)
%CLICKED Do what one tool stands for, then show the window as it now is.
% The sync afterwards matters for the switches: a toggle tool flips the moment
% it is clicked, and the action may have refused -- no section to edit, say --
% so what it shows is put back to what is true.

switch T.Kind
    case {"command", "panel"}
        T.Action();

    case "button"
        % The tool is greyed with its button, but a click can still arrive in
        % the moment between the two, so the button's own state decides.
        if T.Control.Enable == "on"
            T.Control.ButtonPushedFcn(T.Control, []);
        end

    case "switch"
        obj.chooseFromMenu(T.Control, tool.State == "on");
end

obj.syncToolbar();

end
