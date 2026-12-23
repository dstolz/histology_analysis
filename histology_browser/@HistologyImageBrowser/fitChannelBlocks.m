function fitChannelBlocks(layout, area)
%FITCHANNELBLOCKS Close the gaps between channels that are side by side.
% A picture keeps its shape, so in a tile wider than it is, it sits in the middle
% with a gap either side, whatever the layout's spacing. Each section's channels
% are therefore given a block of just the width their pictures fill at the height
% there is, and the room left over goes either side of the block. The width is
% rounded down, because a block too narrow leaves its slack above and below the
% pictures, while one too wide would leave it between them.
%
% Does nothing to a layout with one tile to a section, which has no blocks.
%
% Parameters
%   layout: Layout TILELAYOUT made and DRAWTILES filled.
%   area: [width height] in pixels the layout has.
%
% See also TILELAYOUT, DRAWTILES.

arguments
    layout (1,1) matlab.graphics.layout.TiledChartLayout
    area (1,2) double
end

nColumns = HistologyImageBrowser.BlockColumns;
nPerRow = layout.GridSize(2) / nColumns;

% Two sections are kept apart: a column either side of each, and a few pixels
% between rows.
room = nColumns - 2 * (nPerRow > 1);
cellWidth = area(1) / nPerRow;
cellHeight = max(area(2) / layout.GridSize(1) - 6, 1);

for child = layout.Children'
    if ~isa(child, "matlab.graphics.layout.TiledChartLayout")
        continue
    end

    span = room;
    shape = block_shape(child);

    if ~isnan(shape)
        span = min(max(floor(nColumns * cellHeight * shape / cellWidth), 1), room);
    end

    % Sections are numbered along the rows, NCOLUMNS columns to each.
    section = ceil(child.Layout.Tile / nColumns);
    tile = (section - 1) * nColumns + 1 + floor((nColumns - span) / 2);

    if child.Layout.Tile == tile && child.Layout.TileSpan(2) == span
        continue
    end

    % Never wider than it was or will be while it moves, because a block that
    % ran past the last column would add columns to the layout.
    child.Layout.TileSpan = [1 min(span, child.Layout.TileSpan(2))];
    child.Layout.Tile = tile;
    child.Layout.TileSpan = [1 span];
end

end

function shape = block_shape(block)
%BLOCK_SHAPE Width over height of a section's pictures side by side, or NaN when
% none of them could be read.

shape = NaN;

for ax = findobj(block, Type = "axes")'
    imageSize = HistologyImageBrowser.tileStamp(ax, "ImageSize", []);

    if ~isempty(imageSize)
        shape = block.GridSize(2) * (imageSize(2) - 1) / (imageSize(1) - 1);
        return
    end
end

end
