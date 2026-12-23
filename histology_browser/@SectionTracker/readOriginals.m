function originals = readOriginals(obj)
%READORIGINALS Take a copy of the tab from which cells could be put back.
% Internal. Called right after READ and right before a write, because a cell the
% write goes over by mistake holds nothing of what it held before, and an edit
% made after this copy was taken is not in it. The cells are looked up later by
% row identity and header rather than by position.
%
% Returns
%   originals: Struct as READENTERED returns it, with also
%      - before: What the preceding READ showed, as VIEWOF returns it. A cell
%        that differs between the two was being edited.
%      - readAt: When the copy was taken, as text in UTC.
%
% See also SECTIONTRACKER/RECOVERCELLS, SECTIONTRACKER/CHECKUNMOVED.

before = SectionTracker.viewOf( ...
    obj.Grid.values, obj.Grid.firstRow, obj.Grid.firstColumn);

originals = obj.readEntered();
originals.before = before;
originals.readAt = string(datetime("now", TimeZone = "UTC"), ...
    "uuuu-MM-dd HH:mm:ss") + " UTC";

end
