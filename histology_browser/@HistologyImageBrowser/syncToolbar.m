function syncToolbar(obj)
%SYNCTOOLBAR Make the toolbar agree with the controls it stands for.
% The panels hold the state and the toolbar only reflects it, as the Display
% menu does, so this runs wherever that menu is synced -- SYNCDISPLAYMENU calls
% it -- and wherever a panel is hidden or shown.
%
% A tool standing for a control takes the control's Enable, its tooltip under
% the control's name, and, for a switch, its value. The two panel switches show
% whether their panel is on screen, and the side by side switch whether the
% channels are.
%
% See also BUILDTOOLBAR, SYNCDISPLAYMENU, APPLYPANELVISIBILITY.

if isempty(obj.ToolbarMirrors)
    return
end

for iTool = 1:numel(obj.ToolbarMirrors)
    M = obj.ToolbarMirrors(iTool);

    if ~isvalid(M.Tool)
        continue
    end

    switch M.Kind
        case "button"
            if ~isvalid(M.Control)
                continue
            end

            M.Tool.Enable = M.Control.Enable;
            M.Tool.Tooltip = named_tooltip(M.Control);

        case "switch"
            if ~isvalid(M.Control)
                continue
            end

            M.Tool.Enable = M.Control.Enable;
            M.Tool.Tooltip = named_tooltip(M.Control);
            M.Tool.State = matlab.lang.OnOffSwitchState(logical(M.Control.Value));

        case "panel"
            M.Tool.State = matlab.lang.OnOffSwitchState(M.State());
    end
end

end

function tooltip = named_tooltip(control)
%NAMED_TOOLTIP The control's tooltip, led by the name it carries on the panel.
% A tool is only a picture, so the text that comes up over it has to say what it
% is before saying what it does; the panel's control says what it is with its
% label. A button that is an arrow alone already names itself in its tooltip.

name = strip(erase(string(control.Text), "..."));
tooltip = string(control.Tooltip);

if name == ""
    return
end

tooltip = name + ": " + tooltip;

end
