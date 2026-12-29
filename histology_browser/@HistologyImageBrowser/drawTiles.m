function drawTiles(obj, layout, rows, activeStem, options)
%DRAWTILES Draw a tile per section, or one per channel of each section.
% The channels of one section are linked: they are the same field of view, so
% zooming or panning one of them moves the others with it. Sections are not
% linked to each other, because the same pixel is a different place in each.
% They are drawn in a layout of the section's own, with nothing between them; the
% caller then has FITCHANNELBLOCKS give that layout the shape of the pictures.
%
% Parameters
%   layout: Layout TILELAYOUT made for the same rows.
%   rows: Catalog rows to draw, in tile order.
%   activeStem: Section to mark as the ROI target, or "" to mark none.
%   options.Editable: False for tiles drawn outside the browser. They get no
%       draggable handles, of which there is one set and it stays in the
%       browser; a line being edited is drawn on them as a plain one.
%
% See also TILELAYOUT, FITCHANNELBLOCKS, DRAWIMAGETILE, RENDERSELECTION, ONOPENINFIGURE.

arguments
    obj
    layout
    rows table
    activeStem (1,1) string = ""
    options.Editable (1,1) logical = true
end

colors = HistologyImageBrowser.tileColors(height(rows));

if ~obj.channelsSplit()
    for iRow = 1:height(rows)
        ax = nexttile(layout);
        obj.drawImageTile(ax, rows(iRow, :), colors(iRow, :), ...
            string(rows.Stem(iRow)) == activeStem, Handles = options.Editable);
    end

    return
end

nColumns = HistologyImageBrowser.BlockColumns;

for iRow = 1:height(rows)
    row = rows(iRow, :);
    pages = obj.displayPages(obj.resolveImagePath(row));
    names = strings(1, numel(pages));

    if numel(names) > 1
        names = HistologyImageBrowser.channelNames(row.Stain, numel(names));
    end

    block = tiledlayout(layout, 1, numel(pages), Padding = "tight", TileSpacing = "none");
    block.Layout.Tile = (iRow - 1) * nColumns + 1;
    block.Layout.TileSpan = [1 nColumns];

    if numel(pages) > 1
        backing = back_block(block);
    end

    drawn = gobjects(1, 0);

    for iPage = 1:numel(pages)
        page = pages(iPage);
        ax = axes(block);
        ax.Layout.Tile = iPage;

        obj.drawImageTile(ax, row, colors(iRow, :), string(row.Stem) == activeStem, ...
            Page = page, ChannelName = names(iPage), ...
            Handles = options.Editable && page == obj.handlePage(pages));

        % A tile with no picture on it is not in image coordinates.
        if ~isempty(HistologyImageBrowser.tileStamp(ax, "ImageSize", []))
            drawn(end + 1) = ax; %#ok<AGROW>
        end
    end

    if numel(drawn) > 1
        linkaxes(drawn, "xy");
        shape_backing(backing, drawn(1), numel(pages));
    end
end

end

function backing = back_block(block)
%BACK_BLOCK Put a black axes behind the channels a section is about to be drawn in.
% MATLAB moves a picture's edges inward to whole or half pixels, at the resolution
% of the screen or of the file exported to, so two that meet can still be a few
% pixels apart. The background showing through there reads as a white line down
% the middle of a dark section; black does not show.
%
% Its handle is hidden, so that nothing looking for tiles finds it.

backing = axes(block, HandleVisibility = "off", Visible = "off", ...
    XTick = [], YTick = [], HitTest = "off", PickableParts = "none", Tag = "channelBacking");
backing.Toolbar.Visible = "off";
backing.Layout.Tile = 1;
backing.Layout.TileSpan = [1 block.GridSize(2)];

end

function shape_backing(backing, ax, nChannels)
%SHAPE_BACKING Give the backing the shape of the pictures side by side.

width = nChannels * diff(ax.XLim);
height = diff(ax.YLim);

patch(backing, [0 width width 0], [0 0 height height], "k", EdgeColor = "none", ...
    HandleVisibility = "off", PickableParts = "none");
set(backing, DataAspectRatio = [1 1 1], XLim = [0 width], YLim = [0 height]);

end
