function onRoiEditChanged(obj, position, isFinal)
%ONROIEDITCHANGED Take a new line position from the draggable ROI.
% Endpoints are snapped to whole pixels because Fiji's line tool works on
% integer endpoints, so an ROI saved from here remeasures in Fiji as the same
% line rather than one rounded a fraction of a pixel away.
%
% The brain surface is stored as a distance from the line's start, so what a
% drag does to it depends on what moved. The far end leaves it alone. The whole
% line takes it along. The start changes what the distance is counted from, so
% the mark is put back over the image point it was on. A mark that ends up off
% the line is cleared, and that is said.
%
% Parameters
%   position: 2x2 [x1 y1; x2 y2] from the ROI event.
%   isFinal: True at the end of a drag, when the profile is remeasured and
%       the shaded band is drawn again.

if obj.RoiEditStem == "" || ~isequal(size(position), [2 2])
    if isFinal
        obj.RoiEditDragging = false;
        obj.RoiDragFrom = [];
    end

    return
end

if ~obj.RoiEditDragging || isempty(obj.RoiDragFrom)
    obj.RoiDragFrom = obj.RoiEditGeom;
end

geometry = obj.RoiEditGeom;
geometry.x1 = round(position(1, 1));
geometry.y1 = round(position(1, 2));
geometry.x2 = round(position(2, 1));
geometry.y2 = round(position(2, 2));

[geometry, note] = carry_surface(obj.RoiDragFrom, geometry);

obj.RoiEditGeom = geometry;
obj.RoiEditDirty = true;

% Moving the line makes the last save no longer describe it, so the green
% confirmation goes as soon as the geometry does.
obj.RoiSavedStem = "";
obj.RoiSavedKey = "";

% While the line is moving, the shading still belongs to the old position, so
% the band is left empty and the measurement waits for the button to come up.
obj.RoiEditDragging = ~isFinal;

if ~isFinal
    obj.refreshRoiOverlay();
    return
end

obj.RoiDragFrom = [];

obj.updateRoiPreview();
obj.refreshRoiOverlay();

% The surface has a handle of its own, which the drag of the line left behind.
if ~isempty(obj.RoiEditor) && isvalid(obj.RoiEditor)
    obj.attachSurfaceEditor(obj.RoiEditor.Parent, obj.editedRow());
end

obj.renderProfilePlot();
obj.updateRoiEditControls();

% A line that could not be measured has said so, which matters more.
said = [note, other_image_note(obj)];
said = said(said ~= "");

if ~isempty(said) && isfield(obj.RoiPreview, "hasData")
    obj.setWarning(join(said, " "));
end

end

function [geometry, note] = carry_surface(from, geometry)
%CARRY_SURFACE Take the brain surface mark from the line as it was to where it is.
%
% Parameters
%   from: Geometry the drag started from.
%   geometry: The same line at its new endpoints.
%
% Returns
%   geometry: With surface and surfaceSource settled.
%   note: What to tell the user about the mark, or "".

note = "";

if ~isfield(from, "surface") || ~isscalar(from.surface) || ~isfinite(from.surface)
    return
end

delta = [geometry.x2 - geometry.x1, geometry.y2 - geometry.y1];
lineLength = hypot(delta(1), delta(2));

if lineLength <= 0
    return
end

startShift = [geometry.x1 - round(from.x1), geometry.y1 - round(from.y1)];
endShift = [geometry.x2 - round(from.x2), geometry.y2 - round(from.y2)];

% Endpoints between pixels can round apart by one as a line is moved whole. With
% the start where it was, only the far end moved, however little.
movedWhole = any(startShift ~= 0) && any(endShift ~= 0) && all(abs(startShift - endShift) <= 1);

offset = from.surface;

if any(startShift ~= 0) && ~movedWhole
    point = HistologyImageBrowser.surfacePoint(from);
    fromStart = point - [geometry.x1, geometry.y1];
    offset = dot(fromStart, delta) / lineLength;

    aside = abs(fromStart(1) * delta(2) - fromStart(2) * delta(1)) / lineLength;

    if aside > 3
        note = sprintf("The line turned away from its brain surface mark, " ...
            + "which is now %.0f px from where it was in the image. Check it.", aside);
    end
elseif movedWhole
    note = "The brain surface mark moved with the line. Check it.";
end

if offset < -1 || offset > lineLength + 1
    geometry.surface = NaN;
    geometry.surfaceSource = "";
    note = "The brain surface mark is no longer on the line, so it was cleared. " ...
        + "Detect or Mark Surface places a new one.";

    return
end

geometry.surface = min(max(offset, 0), lineLength);

if isfield(from, "surfaceSource")
    geometry.surfaceSource = from.surfaceSource;
end

end
