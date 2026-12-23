function fig = onOpenInFigure(obj)
%ONOPENINFIGURE Redraw the current view in a standard resizable figure.
% Useful for zooming, panning, and further editing before publication.
%
% The current view is the image tiles and the profile plot together, placed
% the way the Position and Size % controls place them in the browser: profiles
% below, above, or beside the tiles in the same proportions, the plot alone
% under "Profiles only", and the tiles alone when the profiles are hidden. This
% used to draw the tiles and nothing else, so asking for the plot -- from the
% plot's own right-click menu, even -- opened the pictures without it.
%
% BUILDVIEWFIGURE does the drawing, for this and for Export View.
%
% Returns
%   fig: The figure opened, or an empty graphics array when there was nothing
%       selected to open. The plot's axes carries the Tag "profilePlot", and
%       with an axes per channel the others carry "profileChannelPlot".
%
% See also BUILDVIEWFIGURE, ONEXPORTVIEW.

fig = gobjects(0);

rows = obj.selectedRows();

if isempty(rows) || height(rows) == 0
    obj.setWarning("Select at least one section first.");
    uialert(obj.Fig, "Select at least one section first.", "Nothing Selected");
    return
end

nDrawn = min(height(rows), max(1, round(obj.MaxTilesField.Value)));

fig = obj.buildViewFigure(rows(1:nDrawn, :));

if height(rows) > nDrawn
    obj.setWarning("Opened %d of %d selected sections in a figure. Raise Max tiles for the rest.", ...
        nDrawn, height(rows));
else
    obj.setSuccess("Opened %d section(s) in a figure.", nDrawn);
end

end
