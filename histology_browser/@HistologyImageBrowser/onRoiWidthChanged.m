function onRoiWidthChanged(obj)
%ONROIWIDTHCHANGED Apply a new sampling band width.
% The width is what the profile averages over, so changing it changes the
% measurement as much as moving the line does. With an ROI being edited it is
% that ROI's width. With none it is the width the next new line gets, which is
% kept between sessions. The one never changes the other.

width = max(1, round(obj.RoiWidthField.Value));
obj.RoiWidthField.Value = width;

if obj.RoiEditStem == ""
    obj.NewLineWidth = width;
    obj.savePreferences();
    obj.updateRoiEditControls();
    obj.setStatus("New lines will be drawn %s wide.", obj.describeRoiWidth(width));

    return
end

geometry = obj.RoiEditGeom;

if geometry.strokeWidth == width
    obj.updateRoiEditControls();
    return
end

geometry.strokeWidth = width;
obj.RoiEditGeom = geometry;
obj.RoiEditDirty = true;

obj.updateRoiPreview();
obj.refreshRoiOverlay();
obj.renderProfilePlot();
obj.updateRoiEditControls();

message = sprintf("Sampling band of ROI %s is now %s wide. New lines stay at %g px.", ...
    obj.roiName(obj.RoiEditKey), obj.describeRoiWidth(width), obj.NewLineWidth);
note = other_image_note(obj);

if note == ""
    obj.setStatus(message);
else
    obj.setWarning(message + " " + note);
end

end
