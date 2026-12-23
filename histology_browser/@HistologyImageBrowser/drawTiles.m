function drawTiles(obj, layout, rows, activeStem, options)
%DRAWTILES Draw a tile per section, or one per channel of each section.
% The channels of one section are linked: they are the same field of view, so
% zooming or panning one of them moves the others with it. Sections are not
% linked to each other, because the same pixel is a different place in each.
%
% Parameters
%   layout: Layout TILELAYOUT made for the same rows.
%   rows: Catalog rows to draw, in tile order.
%   activeStem: Section to mark as the ROI target, or "" to mark none.
%   options.Editable: False for tiles drawn outside the browser. They get no
%       draggable handles, of which there is one set and it stays in the
%       browser; a line being edited is drawn on them as a plain one.
%
% See also TILELAYOUT, DRAWIMAGETILE, RENDERSELECTION, ONOPENINFIGURE.

arguments
    obj
    layout
    rows table
    activeStem (1,1) string = ""
    options.Editable (1,1) logical = true
end

% The Contrast button's tooltip names the channels on screen that have no fixed
% range, and the tiles about to be drawn decide which those are.
if options.Editable
    obj.updateContrastControls();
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

pages = cell(1, height(rows));

for iRow = 1:height(rows)
    pages{iRow} = obj.displayPages(obj.resolveImagePath(rows(iRow, :)));
end

% Each section takes the same number of cells, so one with fewer channels
% leaves its last cells empty rather than shifting every section after it.
nChannels = max(cellfun(@numel, pages));

for iRow = 1:height(rows)
    row = rows(iRow, :);
    names = strings(1, numel(pages{iRow}));

    if numel(names) > 1
        names = HistologyImageBrowser.channelNames(row.Stain, numel(names));
    end

    drawn = gobjects(1, 0);

    for iPage = 1:numel(pages{iRow})
        page = pages{iRow}(iPage);
        ax = nexttile(layout, (iRow - 1) * nChannels + iPage);

        obj.drawImageTile(ax, row, colors(iRow, :), string(row.Stem) == activeStem, ...
            Page = page, ChannelName = names(iPage), ...
            Handles = options.Editable && page == obj.handlePage(pages{iRow}));

        % A tile with no picture on it is not in image coordinates.
        if ~isempty(HistologyImageBrowser.tileStamp(ax, "ImageSize", []))
            drawn(end + 1) = ax; %#ok<AGROW>
        end
    end

    if numel(drawn) > 1
        linkaxes(drawn, "xy");
    end
end

end
