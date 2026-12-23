function used = applySurfaceClick(obj, stem, key, position)
%APPLYSURFACECLICK Take the point ONMARKSURFACE waited for, if its ROI is open.
% The controls and shortcuts stay live while the click is waited for, so the
% ROI being edited may not be the one the click was meant for, and its width or
% its line may have changed. A click for another ROI is dropped, and otherwise
% only the surface is changed, on the line as it is now.
%
% Parameters
%   stem: Section the marking was started on.
%   key: Its ROI the marking was started for.
%   position: 1x2 [x y] of the click, in image pixels.
%
% Returns
%   used: True when the point was taken.
%
% See also ONMARKSURFACE, APPLYDRAWNLINE.

arguments
    obj
    stem (1,1) string
    key (1,1) string
    position (1,2) double
end

used = false;

if stem == "" || obj.RoiEditStem ~= stem || obj.RoiEditKey ~= key
    obj.setWarning("The point was not used: ROI %s of %s is no longer being edited.", ...
        obj.roiName(key), stem);
    return
end

geometry = obj.RoiEditGeom;
geometry.surface = HistologyImageBrowser.projectOntoLine(geometry, position);
geometry.surfaceSource = "manual";

obj.RoiEditGeom = geometry;
obj.RoiEditDirty = true;
obj.RoiSavedStem = "";
used = true;

obj.updateRoiEditControls();
obj.refreshRoiEdit();

obj.setStatus("Marked the brain surface for %s %s. Save ROI writes it beside the .roi file.", ...
    stem, obj.describeSurface(geometry));

end
