function drawScaleBar(obj, ax)
%DRAWSCALEBAR Put a scale bar at the bottom right of one tile, or take it off.
% Whether there is one follows the Scale bar checkbox. A tile whose image is not
% calibrated never has one, because a bar in pixels would be mistaken for a
% length.
%
% PLACESCALEBAR gives it its length and its place, here and again every time the
% tile is zoomed or panned, so it stays in the corner and stays a round number.
% That callback needs nothing from the app, so the bar goes on working in a
% window ONOPENINFIGURE made after the browser is closed.
%
% Parameters
%   ax: Tile axes DRAWIMAGETILE stamped. Any bar already on it is replaced.
%
% See also PLACESCALEBAR, TILEPIXELSIZE, DRAWIMAGETILE, REFRESHTILEOVERLAY.

delete(findobj(ax, Tag = "scaleBar"));

pixelSize = HistologyImageBrowser.tileStamp(ax, "PixelSize", NaN);

if ~obj.ShowScaleBarCheck.Value || ~isfinite(pixelSize) || pixelSize <= 0
    return
end

% White with a dark edge, and the label on the title's dark plate, so both read
% on a dark fluorescence section and on a bright brightfield one.
dark = [0.09 0.09 0.09];

patch(ax, NaN(1, 4), NaN(1, 4), "w", ...
    EdgeColor = dark, ...
    LineWidth = 0.75, ...
    PickableParts = "none", ...
    Tag = "scaleBar");

% Right aligned with the bar, so a label longer than its bar stays on the tile.
text(ax, NaN, NaN, "", ...
    HorizontalAlignment = "right", ...
    VerticalAlignment = "bottom", ...
    Interpreter = "none", ...
    FontSize = 9, ...
    Color = "w", ...
    BackgroundColor = dark, ...
    Margin = 1, ...
    PickableParts = "none", ...
    Tag = "scaleBar");

HistologyImageBrowser.placeScaleBar(ax);

ax.XAxis.LimitsChangedFcn = @(~,~) HistologyImageBrowser.placeScaleBar(ax);
ax.YAxis.LimitsChangedFcn = @(~,~) HistologyImageBrowser.placeScaleBar(ax);

end
