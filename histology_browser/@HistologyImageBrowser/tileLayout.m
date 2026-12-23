function layout = tileLayout(obj, parent, rows)
%TILELAYOUT Make the tiled layout the image tiles are drawn into.
% One tile to a section flows, so the grid follows the shape of the panel. With
% the channels side by side the grid is fixed instead, because a flowing one
% would put a section's channels one above the other, or break them across two
% rows. As many sections share a row as makes the pictures largest, and each has
% BLOCKCOLUMNS columns to itself, of which FITCHANNELBLOCKS gives its channels
% as many as they fill.
%
% Parameters
%   parent: Panel, figure or layout to put it in.
%   rows: Catalog rows about to be drawn, for DRAWTILES to be given too.
%
% See also DRAWTILES, FITCHANNELBLOCKS, RENDERSELECTION, ONOPENINFIGURE.

if ~obj.channelsSplit()
    layout = tiledlayout(parent, "flow", Padding = "tight", TileSpacing = "tight");
    return
end

paths = strings(1, height(rows));

for iRow = 1:height(rows)
    paths(iRow) = obj.resolveImagePath(rows(iRow, :));
end

nChannels = max(arrayfun(@(p) HistologyImageBrowser.countPages(p), paths));
nPerRow = sections_per_row(obj, paths, nChannels);

layout = tiledlayout(parent, ceil(height(rows) / nPerRow), ...
    nPerRow * HistologyImageBrowser.BlockColumns, Padding = "tight", TileSpacing = "none");

end

function best = sections_per_row(obj, paths, nChannels)
%SECTIONS_PER_ROW The number of sections to a row that draws them largest.
% The first section stands for the shape of them all. Reading it here costs
% nothing, since the tile about to be drawn takes it from the cache.

[~, imageSize] = obj.loadDisplayImage(paths(1), 1);

if any(imageSize == 0)
    imageSize = [3 4];
end

panel = getpixelposition(obj.ImagePanel);
best = 1;
bestScale = 0;

for nPerRow = 1:numel(paths)
    nRows = ceil(numel(paths) / nPerRow);
    scale = min(panel(3) / (nPerRow * nChannels * imageSize(2)), ...
        panel(4) / (nRows * imageSize(1)));

    if scale > bestScale
        best = nPerRow;
        bestScale = scale;
    end
end

end
