function onDrawRoi(obj)
%ONDRAWROI Redraw the active line ROI by dragging across the image.
% The line is created at the width in the Width field as it stood when this was
% called: the width for new lines, or the ROI's own when it is being edited. A
% line redrawn over an ROI already on disk is not written until Save ROI; one
% drawn for an ROI still being added is saved as it lands.
%
% Several sections can be selected while this runs. The line goes to the tile
% ACTIVEROISTEM names -- an edit already open owns it whichever tile it sits on,
% and otherwise it is the tile marked "(ROI target)", which the user moves by
% clicking one. Either way it is the same tile ONTOGGLEEDITROI would choose.
%
% This replaces the ROI the dropdown is on rather than adding one, so that a
% line dragged badly can simply be dragged again. ONADDROI is what gives a
% section another ROI.
%
% A new line takes a new brain surface. The old mark was a distance along the
% old line and means nothing on this one, so it is dropped rather than carried
% over, and DETECTSURFACE is asked for a fresh one off the profile the new line
% measures. It is asked quietly: a guess offered unbidden should not push the
% message about the line that was just drawn off the status bar.

% A second placement would take the mouse from the one that is waiting for it.
if obj.RoiPlacing
    obj.setWarning("Finish or cancel (Esc) the line or point being placed before drawing a line.");
    return
end

if exist("drawline", "file") == 0
    obj.setError("Drawing a line ROI needs the Image Processing Toolbox.");
    uialert(obj.Fig, ...
        "Drawing a line ROI needs the Image Processing Toolbox, which is not installed.", ...
        "Toolbox Required");

    return
end

row = obj.rowForStem(obj.activeRoiStem());

if height(row) ~= 1
    obj.setWarning("Select a section before drawing a line.");
    return
end

% Drawing is an edit like any other, so it goes through the same session:
% the same preview, the same Save, the same prompt when leaving.
% A section with no such ROI yet gets no line until one is dragged out, so if
% the drag comes to nothing the session is closed again rather than left
% holding a line that was never drawn.
startedBlank = false;

% Read before the session opens, because the field then shows the width of the
% ROI that is on disk.
width = max(1, round(obj.RoiWidthField.Value));

if ~obj.isEditingRow(row)
    obj.EditRoiButton.Value = true;
    obj.onToggleEditRoi(Deferred = true);

    if obj.RoiEditStem == ""
        return
    end

    startedBlank = obj.RoiEditGeom.isNew && ~obj.RoiEditDirty;
end

ax = drawing_axes(obj);

if isempty(ax)
    % The line this session would start from was never shown, so it is not left
    % open for a save to write.
    if startedBlank
        obj.exitRoiEdit(false);
    end

    obj.setError("No image is on screen to draw over.");
    return
end

% The image can be changed with the edit already open.
if ~HistologyImageBrowser.tileStamp(ax, "Measured", true)
    obj.setWarning("The image on screen is not the shape of the one %s is measured on. " ...
        + "Set Image to Projection to draw its ROI.", obj.RoiEditStem);
    return
end

% Whose line this is going to be. The controls stay live while the mouse is
% waited for, so it is checked again before the line is taken.
stem = obj.RoiEditStem;
key = obj.RoiEditKey;
openedWidth = obj.RoiEditGeom.strokeWidth;

% The existing handles would swallow the first click, so both go away for the
% duration of the drag and are rebuilt from the new geometry afterwards.
if ~isempty(obj.RoiEditor) && isvalid(obj.RoiEditor)
    delete(obj.RoiEditor);
    obj.RoiEditor = [];
end

if ~isempty(obj.SurfaceEditor) && isvalid(obj.SurfaceEditor)
    delete(obj.SurfaceEditor);
    obj.SurfaceEditor = [];
end

obj.RoiEditDragging = false;
obj.RoiDragFrom = [];
obj.SurfaceEditDragging = false;

when = "";

if obj.RoiEditCreated
    when = " It is saved when you release.";
end

obj.setStatus("Drag across the %s to draw ROI %s as a %d px wide line.%s", ...
    tile_words(obj, ax), obj.roiName(key), width, when);

% Drawn in the unsaved color, because that is what the line is the instant the
% mouse comes up. Only a line for an ROI still being added is then saved.
drawStyle = HistologyImageBrowser.roiStateStyle("new");

% Set around the placement rather than only before it, so a click that lands on
% another tile while this is waiting cannot retarget the ROI controls out from
% under it. ONCLEANUP rather than a plain assignment after the call, because
% DRAWLINE can be cancelled with Escape or throw, and a flag left set would
% make every later click on a tile do nothing at all.
obj.RoiPlacing = true;
placing = onCleanup(@() set_placing(obj, false));

try
    drawn = drawline(ax, Color = drawStyle.Color, LineWidth = drawStyle.LineWidth);
catch ME
    if ~isvalid(obj) || isempty(obj.Fig) || ~isvalid(obj.Fig)
        return
    end

    obj.setError("Could not start drawing: %s", ME.message);

    if ~is_still_edited(obj, stem, key)
        return
    end

    % The handle was deleted a few lines up to keep it from swallowing the
    % first click, so it has to be put back whether or not a line was drawn.
    % A full redraw would also have overwritten the message just set with
    % "Showing N sections", which is not what happened here.
    abandon_or_refresh(obj, startedBlank);

    return
end

position = [];

if ~isempty(drawn) && isvalid(drawn)
    position = drawn.Position;
    delete(drawn);
end

clear placing

% The window can be closed while the mouse is waited for.
if ~isvalid(obj) || isempty(obj.Fig) || ~isvalid(obj.Fig)
    return
end

if ~is_still_edited(obj, stem, key)
    obj.setWarning("The line was not used: ROI %s of %s is no longer being edited.", ...
        obj.roiName(key), stem);
    return
end

if ~isequal(size(position), [2 2]) || hypot(diff(position(:, 1)), diff(position(:, 2))) < 1
    abandon_or_refresh(obj, startedBlank);
    obj.setWarning("No line was drawn; the ROI is unchanged.");

    return
end

% A width typed while the mouse was waited for is the later choice.
if obj.RoiEditGeom.strokeWidth ~= openedWidth
    width = obj.RoiEditGeom.strokeWidth;
end

obj.applyDrawnLine(stem, key, position, width);

end

function tf = is_still_edited(obj, stem, key)
%IS_STILL_EDITED True while the edit the placement was started for is open.

tf = obj.RoiEditStem == stem && obj.RoiEditKey == key;

end

function abandon_or_refresh(obj, startedBlank)
%ABANDON_OR_REFRESH Put the tile back after a drag that produced no line.
% An edit this call opened only to draw into is closed again, since it has no
% line to edit; otherwise the handles that were removed for the drag return.

if startedBlank
    stem = obj.RoiEditStem;
    obj.exitRoiEdit(false);
    obj.refreshRoiEdit(stem);

    return
end

obj.refreshRoiEdit();

end

function set_placing(obj, tf)
%SET_PLACING Clear the placement flag without minding a browser already closed.
% ONCLEANUP fires while the window is being torn down as readily as at the end
% of a normal draw, and a deleted handle object cannot be written to.

if isempty(obj) || ~isvalid(obj)
    return
end

obj.RoiPlacing = tf;

end

function words = tile_words(obj, ax)
%TILE_WORDS Say where to draw: with the channels side by side, on which tile.

page = HistologyImageBrowser.tilePage(ax);

if isnan(page)
    words = "image";
else
    words = obj.channelLabel(page) + " tile";
end

end

function ax = drawing_axes(obj)
%DRAWING_AXES Find the tile the new line is drawn on.
% The editor's own parent settles it whenever there is an editor. Otherwise it
% is the tile the editor would be put on.

if ~isempty(obj.RoiEditor) && isvalid(obj.RoiEditor) && isvalid(obj.RoiEditor.Parent)
    ax = obj.RoiEditor.Parent;
    return
end

ax = obj.tileAxes(obj.RoiEditStem);

end
