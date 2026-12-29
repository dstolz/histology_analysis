function used = applyDrawnLine(obj, stem, key, position, width)
%APPLYDRAWNLINE Take the line ONDRAWROI waited for, if its ROI is still open.
% The controls and shortcuts stay live while the mouse is waited for, so the
% ROI being edited may not be the one the line was drawn for. Then the line is
% dropped. Otherwise only what the drawing sets is changed: the endpoints, the
% width, and the brain surface, which is dropped and looked for afresh.
%
% Parameters
%   stem: Section the drawing was started on.
%   key: Its ROI the drawing was started for.
%   position: 2x2 [x1 y1; x2 y2] of the drawn line.
%   width: Band width to give it, in pixels.
%
% Returns
%   used: True when the line was taken.
%
% See also ONDRAWROI, APPLYSURFACECLICK.

arguments
    obj
    stem (1,1) string
    key (1,1) string
    position (2,2) double
    width (1,1) double
end

used = false;

if stem == "" || obj.RoiEditStem ~= stem || obj.RoiEditKey ~= key
    obj.setWarning("The line was not used: ROI %s of %s is no longer being edited.", ...
        obj.roiName(key), stem);
    return
end

used = true;

geometry = obj.RoiEditGeom;
geometry.x1 = round(position(1, 1));
geometry.y1 = round(position(1, 2));
geometry.x2 = round(position(2, 1));
geometry.y2 = round(position(2, 2));
geometry.strokeWidth = width;

% Belonged to the line that has just been replaced, so it is dropped before the
% new one is measured rather than left pointing somewhere along it.
geometry.surface = NaN;
geometry.surfaceSource = "";

obj.RoiEditGeom = geometry;
obj.RoiEditDirty = true;
obj.RoiEditDragging = false;
obj.RoiDragFrom = [];
obj.SurfaceEditDragging = false;
obj.RoiSavedStem = "";
obj.RoiSavedKey = "";

obj.updateRoiPreview();

% After the preview, because the surface is read off the profile the line
% measures and there is nothing to read until it exists.
detected = obj.detectSurface(Announce = false);

drew = sprintf("Drew ROI %s as a %d px line over %.0f px.", ...
    obj.roiName(key), width, ...
    hypot(geometry.x2 - geometry.x1, geometry.y2 - geometry.y1));

% An ROI this session created is still being added, so the line drawn for it is
% saved as it lands, the same as the line ONTOGGLEEDITROI placed for it. An ROI
% that was already on disk keeps waiting for Save ROI, so that a line redrawn
% over one does not replace the file until it is meant to.
if obj.RoiEditCreated
    caution = obj.onSaveRoiEdits(Automatic = true);

    if ~obj.RoiEditDirty
        message = drew + surface_note(obj, detected) + " saved to disk." + caution;

        if caution == ""
            obj.setSuccess(message);
        else
            obj.setWarning(message);
        end

        return
    end
end

obj.updateRoiEditControls();
obj.refreshRoiEdit();

% A save that failed has already said why, and that is the message to leave up.
if obj.RoiEditCreated
    return
end

message = drew + surface_note(obj, detected) + " Save ROI writes it to disk.";
note = other_image_note(obj);

if note == ""
    obj.setStatus(message);
else
    obj.setWarning(message + " " + note);
end

end

function note = surface_note(obj, detected)
%SURFACE_NOTE Say whether a brain surface was found under the new line.
% Both outcomes are worth a few words: one says a mark appeared that nobody
% asked for and can be dragged, and the other says the line has no mark, which
% is the state the alignment on the profile plot falls back from.

if detected
    note = " Marked the brain surface " + obj.describeSurface(obj.RoiEditGeom) + ";";
    return
end

if ~profile_fits_line(obj.RoiPreview, obj.RoiEditGeom) ...
        && ~line_is_on_disk(obj.RoiEditGeom, obj.roiEntry(obj.editedRow(), obj.RoiEditKey).roiPath)
    note = " It could not be measured, so no brain surface was looked for;";
    return
end

note = " No brain surface found under it;";

end
