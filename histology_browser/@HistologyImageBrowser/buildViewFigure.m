function fig = buildViewFigure(obj, rows, options)
%BUILDVIEWFIGURE Draw the current view, tiles and profile plot, in one figure.
% ONOPENINFIGURE shows the figure to the user, and ONEXPORTVIEW builds it out of
% sight, exports it and deletes it.
%
% Both halves go in one tiled layout: the tiles in a layout nested in it and
% the plot in an axes beside that, each spanning its share of a fine grid. Not
% two panels, which is how the browser itself splits them, because
% EXPORTGRAPHICS refuses a figure holding more than one panel, and exporting
% from this window is the reason it exists. Without a panel of its own the plot
% sits on the image background, so its axis text takes the color the tiles'
% own text does, and stays legible on a dark background.
%
% The tiles and the plot drawn here deliberately carry no right-click menu. A
% context menu belongs to one figure and cannot be shared with another, and
% this window already has the toolbar and menu bar that the browser's own menu
% stands in for; ATTACHCONTEXTMENU declines any axes outside the app figure
% for exactly that reason.
%
% Parameters
%   rows: Catalog rows to draw a tile for, in tile order.
%   options.Visible: "off" to build the figure without showing it.
%
% Returns
%   fig: The figure. The plot's axes carries the Tag "profilePlot", and with an
%       axes per channel the others carry "profileChannelPlot". With the
%       channels side by side, its SizeChangedFcn fits them to its size.
%
% See also DRAWTILES, FITCHANNELBLOCKS, RENDERPROFILEPLOT, APPLYVIEWLAYOUT, ONOPENINFIGURE,
% ONEXPORTVIEW.

arguments
    obj
    rows table
    options.Visible (1,1) string {mustBeMember(options.Visible, ["on", "off"])} = "on"
end

fig = figure( ...
    Name = "Histology View", ...
    NumberTitle = "off", ...
    Visible = options.Visible);

% A figure nobody can see must not be left behind by a drawing that failed.
try
    draw_view(obj, fig, rows);
catch ME
    delete(fig);
    rethrow(ME)
end

end

function draw_view(obj, fig, rows)
%DRAW_VIEW Fill the figure with what the layout shows.

% The figure takes the background chosen in the app whenever there are tiles
% in it, so what opens here, and anything exported from it, matches what was
% on screen.
if obj.showImages()
    fig.Color = obj.ImageBackground;
end

[imageLayout, profileAxes] = split_view(obj, fig, rows);

% No tile is marked active here. This figure is a picture to keep, not the
% surface an ROI is dragged on, and the ROI controls act on the browser's own
% tiles whatever this window is showing. For the same reason none of them is
% editable: the draggable handles of an ROI edit stay on the browser's tile.
if ~isempty(imageLayout)
    obj.drawTiles(imageLayout, rows, "", Editable = false);
end

% Drawn by the code that draws the browser's own plot, so the traces, their
% colors and strokes, the normalization, the surface rules and the notes are
% the ones on screen, and the colors still match the tiles beside them.
if ~isempty(profileAxes)
    obj.renderProfilePlot(profileAxes);
    frame_legend(obj, profileAxes);
end

% After the plot, whose labels take some of the room the pictures had.
if ~isempty(imageLayout) && obj.channelsSplit()
    fit_channels(fig, imageLayout);
    fig.SizeChangedFcn = @(~,~) fit_channels(fig, imageLayout);
end

end

function [imageLayout, profileAxes] = split_view(obj, fig, rows)
%SPLIT_VIEW Make the tile layout and the plot axes the layout calls for.
% Either comes back empty when the layout hides it. With only one of them shown
% it has the figure to itself; with both, they divide a grid of SLOTS cells
% along the edge APPLYVIEWLAYOUT splits the browser on, by the same share.

imageLayout = [];
profileAxes = [];

if ~obj.showProfile()
    imageLayout = obj.tileLayout(fig, rows);
    return
end

if ~obj.showImages()
    if obj.profileChannels() == "separate"
        profileAxes = nexttile(profile_layout(fig));
        profileAxes.Tag = "profilePlot";
    else
        profileAxes = axes(fig, Tag = "profilePlot");
    end

    return
end

slots = 20;
nProfile = min(max(round(obj.profileShare() * slots), 1), slots - 1);
nImage = slots - nProfile;

layout = obj.profileLayout();

% Stacked layouts split by row, side-by-side ones by column.
if ismember(layout, ["left", "right"])
    grid = [1 slots];
    imageSpan = [1 nImage];
    profileSpan = [1 nProfile];
else
    grid = [slots 1];
    imageSpan = [nImage 1];
    profileSpan = [nProfile 1];
end

% Whichever comes first along the split takes tile 1, the other the tile
% after it.
if ismember(layout, ["top", "left"])
    profileTile = 1;
    imageTile = nProfile + 1;
else
    imageTile = 1;
    profileTile = nImage + 1;
end

outer = tiledlayout(fig, grid(1), grid(2), Padding = "compact", TileSpacing = "compact");

imageLayout = obj.tileLayout(outer, rows);
imageLayout.Layout.Tile = imageTile;
imageLayout.Layout.TileSpan = imageSpan;

% An axes per channel needs a layout of its own for RENDERPROFILEPLOT to add
% them to; a single one goes straight in its share of the grid.
if obj.profileChannels() == "separate"
    plots = profile_layout(outer);
    plots.Layout.Tile = profileTile;
    plots.Layout.TileSpan = profileSpan;
    profileAxes = nexttile(plots);
else
    profileAxes = nexttile(outer, profileTile, profileSpan);
end

profileAxes.Tag = "profilePlot";

% Its ticks and labels sit on the image background rather than on a panel of
% their own, so they take the tiles' text color. The plot area keeps its own
% white, which is what the traces were colored to read against.
textColor = obj.tileTextColor();
profileAxes.XColor = textColor;
profileAxes.YColor = textColor;

end

function fit_channels(fig, imageLayout)
%FIT_CHANNELS Close the gaps between channels side by side, at this figure size.
% A layout nested in another does not report its own size, so it is worked out
% from its share of the figure. The profile plot's labels take a strip of the
% height as well; allowing too much for them only draws the pictures a little
% smaller, while too little would open the gap.

if ~isvalid(imageLayout)
    return
end

area = fig.InnerPosition(3:4);
outer = imageLayout.Parent;

if isa(outer, "matlab.graphics.layout.TiledChartLayout")
    area = area .* flip(imageLayout.Layout.TileSpan ./ outer.GridSize);
    area(2) = area(2) - 70;
end

HistologyImageBrowser.fitChannelBlocks(imageLayout, area);

end

function frame_legend(obj, ax)
%FRAME_LEGEND Keep the legend legible on a dark background.
% RENDERPROFILEPLOT draws it without a box, dark text straight on the plot. A
% plot squeezed beside the tiles can push it partly past the axes onto the
% figure, and on a dark background that half vanishes, so there it is given a
% white box of its own. On a light background it is left exactly as the browser
% draws it.

if ~HistologyImageBrowser.isDarkColor(obj.ImageBackground)
    return
end

lgd = ax.Legend;

if isempty(lgd) || ~isvalid(lgd)
    return
end

lgd.Box = "on";
lgd.Color = [1 1 1];
lgd.EdgeColor = [0.75 0.75 0.75];
lgd.TextColor = [0.15 0.15 0.15];

end

function layout = profile_layout(parent)
%PROFILE_LAYOUT The flowing grid the channels' axes are drawn into, as in the
% browser.

layout = tiledlayout(parent, "flow", Padding = "compact", TileSpacing = "compact");

end
