function onFigureKeyPress(obj, evt)
%ONFIGUREKEYPRESS Run the shortcut a key press names, if it names one.
% uifigure menus ignore the Accelerator property, so every shortcut this window
% offers is bound here and the menus and tooltips only name them. KEYBINDINGS
% holds the table; this function does the matching and RUNSHORTCUT does the
% work.
%
% No shortcut runs while a line or a point is being placed on a tile, because
% any of them could change which ROI the placement ends up in. Escape is left
% alone as well: DRAWLINE and DRAWPOINT take it themselves to cancel the
% placement, and leaving the edit at the same time would close the session they
% are about to return to.
%
% While the mouse holds the line or its surface mark, only the two save keys run,
% and those refuse and say so. Most of the others redraw the tile, which would
% take the handle out from under the mouse.
%
% While a dataset is loading only Escape does anything: every other shortcut
% works on the catalog that is about to be replaced.
%
% Parameters
%   evt: The WindowKeyPress event, whose Key and Modifier settle the match.
%
% See also KEYBINDINGS, RUNSHORTCUT, ONSHOWSHORTCUTS.

if obj.RoiPlacing
    return
end

key = lower(string(evt.Key));

if obj.Loading && key ~= "escape"
    return
end

modifier = sort(lower(string(evt.Modifier(:)')));

if isempty(modifier)
    modifier = strings(1, 0);
end

bindings = HistologyImageBrowser.keyBindings();

% A text field was clicked into is a real possibility for every press, and
% asking once is cheaper than asking per candidate binding.
inTextEntry = obj.keyTargetIsTextEntry();

dragging = drag_in_progress(obj);

for iBind = 1:numel(bindings)
    B = bindings(iBind);

    if B.Key ~= key || ~isequal(B.Modifier, modifier)
        continue
    end

    if inTextEntry && B.SkipInTextEntry
        return
    end

    if dragging && ~ismember(B.Action, ["saveRoi", "saveAndNext"])
        return
    end

    obj.runShortcut(B.Action);

    if B.Action == "focusSearch"
        obj.noteTextEntry(obj.SearchField);
    end

    return
end

end
