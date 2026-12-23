function runShortcut(obj, action)
%RUNSHORTCUT Carry out one named keyboard shortcut.
% Every arm goes through the same callback the button or menu uses, so a
% shortcut and a click cannot drift apart, and the guards those callbacks
% already carry -- nothing selected, nothing loaded, no toolbox -- report
% through the status bar as usual.
%
% Parameters
%   action: Action name from KEYBINDINGS.
%
% See also KEYBINDINGS, ONFIGUREKEYPRESS.

switch action
    case "nextSection"
        obj.onStepSelection(1);

    case "previousSection"
        obj.onStepSelection(-1);

    case "firstSection"
        select_row(obj, 1);

    case "lastSection"
        select_row(obj, height(obj.View));

    case "selectAll"
        obj.onSelectAll();

    case "focusSearch"
        focus_search(obj);

    case "resetFilters"
        obj.onResetFilters();

    case "loadDataset"
        obj.onLoadData();

    case "exportWorkspace"
        % No name is passed, so the key asks for one exactly as the menu does.
        obj.onExportWorkspace();

    case "exportProfiles"
        obj.onExportProfiles();

    case "toggleMeasured"
        toggle_measured(obj);

    case "addRoi"
        obj.onAddRoi();

    case "nextRoi"
        step_roi(obj);

    case "editRoiNames"
        obj.onEditRoiNames();

    case "adjustContrast"
        obj.onAdjustContrast();

    case "toggleEditRoi"
        % The state button carries the mode, so it is flipped first and the
        % callback then reads it exactly as it would after a click.
        obj.EditRoiButton.Value = ~obj.EditRoiButton.Value;
        obj.onToggleEditRoi();

    case "drawRoi"
        obj.onDrawRoi();

    case "saveRoi"
        press(obj, obj.SaveRoiButton, @obj.onSaveRoiEdits, ...
            "No ROI is open for editing. Press Edit ROI (Ctrl+E) first.");

    case "revertRoi"
        press(obj, obj.RevertRoiButton, @obj.onRevertRoiEdits, ...
            "The ROI has no unsaved changes to discard.");

    case "detectSurface"
        press(obj, obj.DetectSurfaceButton, @obj.onDetectSurface, ...
            "Open the line first with Edit ROI (Ctrl+E), then Detect.");

    case "markSurface"
        press(obj, obj.MarkSurfaceButton, @obj.onMarkSurface, ...
            "Open the line first with Edit ROI (Ctrl+E), then Mark Surface.");

    case "saveAndNext"
        obj.onSaveAndNext();

    case "undoLastSave"
        obj.onUndoLastSave();

    case "removeRoi"
        obj.onRemoveRoi();

    case "cancelRoiEdit"
        cancel_roi_edit(obj);

    case "nextChannel"
        obj.onStepChannel(1);

    case "previousChannel"
        obj.onStepChannel(-1);

    case "toggleChannelSplit"
        obj.onToggleChannelSplit();

    case "toggleRoiOverlay"
        toggle_check(obj, obj.ShowRoiCheck, "Line ROI overlay");

    case "toggleBandOverlay"
        toggle_check(obj, obj.ShowBandCheck, "Sampling band");

    case "toggleIntensityShading"
        toggle_check(obj, obj.ColorByIntensityCheck, "Intensity shading");

    case "toggleSurfaceOverlay"
        toggle_check(obj, obj.ShowSurfaceCheck, "Brain surface marks");

    case "toggleDataColumn"
        obj.onToggleDataColumn();

    case "toggleDisplayRow"
        obj.onToggleDisplayRow();

    case "toggleAllPanels"
        obj.onToggleAllPanels();

    case "openInFigure"
        obj.onOpenInFigure();

    case "openInFiji"
        obj.onOpenInFiji();

    case "exportView"
        obj.onExportView();

    case "openFolder"
        obj.onOpenFolder();

    case "showShortcuts"
        obj.onShowShortcuts();

    case "labDatabase"
        histdb.openWindow(Parent = obj.Fig);

    otherwise
        % A binding naming an action with no arm here is a coding slip rather
        % than something the user did, so it is reported as one.
        obj.setError("No handler for the ""%s"" shortcut.", action);
end

end

function select_row(obj, rowIndex)
%SELECT_ROW Jump the selection to one row of the filtered view.

if height(obj.View) == 0
    return
end

rowIndex = min(max(rowIndex, 1), height(obj.View));

obj.CatalogTable.Selection = rowIndex;
obj.onSelectionChanged();

end

function focus_search(obj)
%FOCUS_SEARCH Put the caret in the search box, uncollapsing it if need be.
% FOCUS arrived in R2022a, and the shortcut is worth having on older releases
% too, so a release without it says where the box is instead of failing. It is
% a method of the component rather than a plain function, which EXIST cannot
% see, so the call itself is what reports whether the release has it.

if obj.DataColumnHidden
    obj.onToggleDataColumn();
end

try
    focus(obj.SearchField);
catch ME
    if ME.identifier == "MATLAB:UndefinedFunction"
        obj.setWarning("This MATLAB release cannot move focus; the search box is at the top left.");
        return
    end

    obj.setWarning("Could not move focus to the search box: %s", ME.message);
end

end

function press(obj, button, callback, disabledMessage)
%PRESS Run a button's callback only when the button itself would accept a click.
% Keeping the shortcut behind the same Enable state the button shows means the
% keyboard can never reach an action the window says is unavailable.

if isempty(button) || ~isvalid(button) || ~strcmp(string(button.Enable), "on")
    obj.setWarning("%s", disabledMessage);
    return
end

callback();

end

function step_roi(obj)
%STEP_ROI Move to the section's next ROI, wrapping at the end.
% The dropdown is what holds the choice, so it is written and then asked to
% run its own callback: a key and a click then take the same path, including
% the offer to save whatever the ROI being left has outstanding.

rows = obj.selectedRows();

if height(rows) ~= 1
    obj.setWarning("Select exactly one section before moving between its ROIs.");
    return
end

keys = obj.roiKeysForRow(rows(1, :));

if numel(keys) < 2
    obj.setStatus("This section has only one ROI.");
    return
end

next = mod(find(keys == obj.activeRoiKey(rows(1, :)), 1), numel(keys)) + 1;

obj.RoiSelectDropDown.Value = keys(next);
obj.onRoiSelectionChanged();

end

function cancel_roi_edit(obj)
%CANCEL_ROI_EDIT Leave ROI editing, or say there was nothing to leave.
% Unsaved work still gets its prompt: Escape asks to leave, it does not throw
% the edit away.

if obj.RoiEditStem == ""
    return
end

obj.EditRoiButton.Value = false;
obj.onToggleEditRoi();

end

function toggle_measured(obj)
%TOGGLE_MEASURED Flip the measured flag for whatever is selected.
% A selection can be part measured, so one key has to pick a direction for all
% of it. It clears only when there is nothing left to mark, which is what makes
% it safe to hold down through a stack of sections: it marks until everything
% selected is marked, and only then starts undoing.

target = obj.reviewTarget();

if ~target.writable
    obj.setWarning("%s", target.reason);
    return
end

obj.onSetMeasured(~all(obj.View.Measured(target.writableRows)));

end

function toggle_check(obj, check, name)
%TOGGLE_CHECK Flip an overlay checkbox and redraw, naming its new state.
% The checkbox is off screen whenever the configuration panels are hidden,
% which is exactly when these shortcuts matter most, so the status bar reports
% what the key did.

if isempty(check) || ~isvalid(check)
    return
end

% Through CHOOSEFROMMENU, which writes the control and runs that control's own
% callback, rather than through a redraw named here: the brain surface marks
% are drawn on the profile plot as well as on the tiles and ask for more redraw
% than the other four, and a key press has to get whatever a click on the same
% checkbox would.
obj.chooseFromMenu(check, ~check.Value);

if check.Value
    obj.setStatus("%s on.", name);
else
    obj.setStatus("%s off.", name);
end

end
