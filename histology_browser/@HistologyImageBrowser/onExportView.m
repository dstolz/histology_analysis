function onExportView(obj, target)
%ONEXPORTVIEW Export the current view to an image or vector file.
% What is on screen is what gets exported. With the tiles and the profile plot
% both shown, that is the figure Open in Figure composes of the two, built out of
% sight at the size the view has on screen and zoomed where the view is. A layout
% that shows only one of them exports that one, so "Profiles only" writes the
% profile plot, every axes of it, rather than an empty tile layout.
%
% Parameters
%   target: File to write, its extension choosing the format. Asked for when
%       omitted.
%
% See also BUILDVIEWFIGURE, EXPORTVIEWNAME, ONOPENINFIGURE.

arguments
    obj
    target (1,1) string = ""
end

source = export_source(obj);

if isempty(source) || ~isvalid(source)
    obj.setWarning("Nothing to export: draw a selection first.");
    uialert(obj.Fig, "There is nothing to export yet.", "Nothing to Export");
    return
end

if target == ""
    target = ask_for_target(obj);

    if target == ""
        return
    end
end

obj.setBusy("Exporting view to %s ...", target);

try
    if obj.showImages() && obj.showProfile()
        rows = obj.selectedRows();
        nDrawn = min(height(rows), obj.maxTiles());

        fig = obj.buildViewFigure(rows(1:nDrawn, :), Visible = "off");
        closeFigure = onCleanup(@() delete(fig));

        match_screen(obj, fig);
        export_figure(obj, fig, target);
    else
        exportgraphics(source, target, Resolution = 300);
    end

    obj.setSuccess("Exported view to %s", target);
catch ME
    obj.setError("Export failed: %s", ME.message);
    uialert(obj.Fig, ME.message, "Export Failed");
end

end

function target = ask_for_target(obj)
%ASK_FOR_TARGET Ask where the file should go, or "" when that is cancelled.

% uiputfile needs char vectors in the filter cell; string scalars break its
% extension handling.
filters = { ...
    '*.png', 'PNG image (*.png)'; ...
    '*.tif', 'TIFF image (*.tif)'; ...
    '*.pdf', 'PDF document (*.pdf)'};

target = "";

[fileName, folderName] = uiputfile(filters, 'Export current view', ...
    char(obj.exportViewName() + ".png"));

if ~isequal(fileName, 0)
    target = string(fullfile(folderName, fileName));
end

end

function export_figure(obj, fig, target)
%EXPORT_FIGURE Write the composed figure to the file.
% EXPORTGRAPHICS puts white behind a figure unless told otherwise. On a dark
% image background the plot's labels are light, and would be lost on it.

if HistologyImageBrowser.isDarkColor(obj.ImageBackground)
    exportgraphics(fig, target, Resolution = 300, BackgroundColor = "current");
else
    exportgraphics(fig, target, Resolution = 300);
end

end

function match_screen(obj, fig)
%MATCH_SCREEN Give the composed figure the size and the zoom the view has.

images = getpixelposition(obj.ImagePanel, true);
profile = getpixelposition(obj.ProfilePanel, true);

viewSize = max(images(1:2) + images(3:4), profile(1:2) + profile(3:4)) ...
    - min(images(1:2), profile(1:2));

if all(isfinite(viewSize)) && all(viewSize > 200)
    fig.Position(3:4) = viewSize;
end

% Channels side by side are fitted to the size of the figure, which has just
% changed, and its callback may run only after the export.
if ~isempty(fig.SizeChangedFcn)
    fig.SizeChangedFcn(fig, []);
end

tiles = findobj(fig, Type = "axes");

for V = obj.zoomedViews()
    for iTile = 1:numel(tiles)
        ax = tiles(iTile);

        if HistologyImageBrowser.tileStem(ax) == V.Stem ...
                && isequal(HistologyImageBrowser.tileStamp(ax, "ImageSize", []), V.ImageSize)
            ax.XLim = V.XLim;
            ax.YLim = V.YLim;
            HistologyImageBrowser.placeScaleBar(ax);
        end
    end
end

% The same code drew both plots, so their axes come in the same order. If they
% somehow do not match in number, the copy keeps its own limits.
onScreen = findobj(obj.ProfileLayout, Type = "axes");
copies = [findobj(fig, Tag = "profileChannelPlot"); findobj(fig, Tag = "profilePlot")];

if numel(onScreen) ~= numel(copies)
    return
end

for iAxes = 1:numel(copies)
    copies(iAxes).XLim = onScreen(iAxes).XLim;
    copies(iAxes).YLim = onScreen(iAxes).YLim;
end

end

function source = export_source(obj)
%EXPORT_SOURCE Pick the graphics object the current layout is showing.

source = [];

if obj.showImages()
    source = obj.ImageLayout;
    return
end

if obj.showProfile()
    source = obj.ProfileLayout;
end

end
