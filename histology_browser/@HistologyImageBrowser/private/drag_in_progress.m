function tf = drag_in_progress(obj)
%DRAG_IN_PROGRESS True while the mouse holds the line or the brain surface mark.
% A handle that was deleted during a drag never reports the end of it, so a
% drag without a handle is over and its bookkeeping is cleared here.

if obj.RoiEditDragging && (isempty(obj.RoiEditor) || ~isvalid(obj.RoiEditor))
    obj.RoiEditDragging = false;
    obj.RoiDragFrom = [];
end

if obj.SurfaceEditDragging && (isempty(obj.SurfaceEditor) || ~isvalid(obj.SurfaceEditor))
    obj.SurfaceEditDragging = false;
end

tf = obj.RoiEditDragging || obj.SurfaceEditDragging;

end
