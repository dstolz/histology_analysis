function draw(obj, parent)
    %DRAW Build one tiled layout of the sections now in view.

    [idx, Y, x] = obj.currentView();

    % The right-click menus hang off the figure rather than off the
    % panel the plot goes into, so the ones the last draw built outlive
    % the redraw that replaced their plot and are cleared here instead.
    fig = ancestor(parent, 'figure');
    delete(findall(fig, 'Type', 'uicontextmenu', 'Tag', char(obj.MenuTag)))

    if isprop(parent, 'ContextMenu')
        parent.ContextMenu = [];
    end

    show = string(obj.ShowDropDown.Value);
    nothing = obj.emptyReason(idx, x, show ~= "peak summary");

    if nothing ~= ""
        obj.GroupCounts = strings(1, 0);
        obj.setStatus(nothing + obj.pickNote() + obj.unitNote() + obj.skippedNote());

        middle = uigridlayout(parent, [1 1]);
        uilabel(middle, Text = nothing, WordWrap = "on", ...
            HorizontalAlignment = "center");
        return
    end

    tileBy = obj.tileFields();
    groupField = string(obj.GroupDropDown.Value);

    % The metric summary plots one point per section against the group it
    % belongs to, so its axes are dressed differently from the ones every
    % other mode draws a depth along.
    onMetric = show == "metric summary";

    [tiles, tileOf, nCols] = obj.tiling(tileBy, idx);

    % Which group each column is colored as, and the marker and line
    % style it is drawn with inside that group.
    split = obj.splitView(groupField, obj.aestheticFields(), idx);
    groups = split.Groups;

    % The columns that draw something, and the tile each is in, are what
    % the sections behind a mean are counted over.
    split.TileOf = reshape(tileOf, [], 1);
    split.HasData = obj.drawnColumns(idx, Y, x);

    % Several fields tiled together can call for more axes than there is
    % screen to draw them in, so the ones past the cap are left off and
    % reported rather than spending a minute on a wall of empty boxes.
    nWanted = numel(tiles);
    tiles = tiles(1:min(nWanted, obj.MaxTiles));
    nRows = ceil(tiles(end).Index / nCols);

    % One menu per group for the artists that draw it, and one listing
    % every group for the axes behind them, which is what a right-click
    % that misses a curve finds.
    [axesMenu, groupMenus] = obj.buildStyleMenus(fig, split);

    if isprop(parent, 'ContextMenu')
        parent.ContextMenu = axesMenu;
    end

    % A single split wraps into a flow the way it always has; a split of
    % two or more fields is placed on the grid its combinations came out
    % on, empty cells and all, which is what makes one column comparable
    % from row to row. Two fields that happen to fill one row are gridded
    % too rather than flowed, because a flow is free to wrap and the
    % edge labels below can only be trusted on a grid.
    onGrid = nRows > 1 || numel(tileBy) > 1;
    tickMode = string(obj.TickLabelDropDown.Value);

    % Tiles that are not linked are each on limits of their own, and one
    % without numbers would be read off its neighbor's.
    if ~obj.LinkCheckBox.Value
        tickMode = "every axis";
    end

    % A flow picks its own wrap, and picks it again whenever the room
    % it has to fill changes -- taking the numbers off an axis is
    % enough to change it, which would leave the numbers on a diagonal
    % of tiles that were at the edges before they were thinned. So a
    % plot that has to know which tile sits at an edge is wrapped onto
    % a grid of its own, at the squarest shape the tiles fit into.
    if ~onGrid && tickMode ~= "every axis"
        nCols = ceil(sqrt(numel(tiles)));
        nRows = ceil(numel(tiles) / nCols);
        onGrid = true;

        for iTile = 1:numel(tiles)
            tiles(iTile).Col = mod(tiles(iTile).Index - 1, nCols) + 1;
            tiles(iTile).Row = (tiles(iTile).Index - tiles(iTile).Col) / nCols + 1;
        end
    end

    spacing = string(obj.SpacingDropDown.Value);
    padding = string(obj.PaddingDropDown.Value);

    if onGrid
        t = tiledlayout(parent, nRows, nCols, ...
            TileSpacing = spacing, Padding = padding);
    else
        t = tiledlayout(parent, "flow", TileSpacing = spacing, Padding = padding);
    end

    % One field says which value a tile holds in the tile's own title.
    % Two or more put the row's value down the left edge of the grid
    % and the column's along the bottom, said once each instead of
    % repeated in every title, so a row reads as one level of the first
    % field and a column as one level of the last.
    edgeLabels = onGrid && numel(tileBy) > 1;

    placement = string(obj.LegendDropDown.Value);
    firstAx = matlab.graphics.axis.Axes.empty;

    % A key is worth drawing where there is more than one group to tell
    % apart, or a marker or line style field whose values need naming.
    keyed = numel(groups) > 1 || ...
        split.MarkerField ~= obj.NoField || split.LineField ~= obj.NoField;

    % The axes each tile was drawn into, kept so that the pass over the
    % grid below can find them again by the cell they sit in.
    tileAx = gobjects(1, numel(tiles));

    for iTile = 1:numel(tiles)
        if onGrid
            ax = nexttile(t, tiles(iTile).Index);
        else
            ax = nexttile(t);
        end

        tileAx(iTile) = ax;

        if iTile == 1
            firstAx = ax;
        end

        hold(ax, "on")
        ax.ContextMenu = axesMenu;

        inTile = find(tileOf == tiles(iTile).Index);

        for iGroup = 1:numel(groups)
            inGroup = inTile(split.GroupOf(inTile) == groups(iGroup));

            if isempty(inGroup)
                continue
            end

            % One pass per sub-group the group holds anywhere in the
            % layout, in the order the legend lists them, so that a
            % sub-group missing from this tile leaves its place empty
            % rather than shifting its neighbors into it.
            subs = split.SubsOf{iGroup};

            for iSub = 1:numel(subs)
                cols = inGroup(split.SubOf(inGroup) == subs(iSub));

                if isempty(cols)
                    continue
                end

                series = obj.seriesOf(split, iGroup, subs(iSub), iSub, numel(subs));
                artists = obj.drawGroup(ax, x, Y, idx, cols, series);

                set(artists, 'ContextMenu', groupMenus(char(groups(iGroup))))
            end
        end

        % Two or more fields name themselves on the edges of the
        % grid instead, once the whole grid has been drawn.
        if ~edgeLabels && tiles(iTile).Label ~= ""
            title(ax, tiles(iTile).Label, Interpreter = "none")
        end

        grid(ax, "on")
        box(ax, "on")

        if onMetric
            % The x axis carries groups rather than depths, so it is
            % given one tick per group of the whole layout -- the same
            % ticks in every tile, whether or not this one held every
            % group -- and a slot's width of air at either end. Padded
            % rather than tight because a tight fit cuts the highest and
            % lowest markers in half against the box.
            axis(ax, "padded")
            xlim(ax, [0.5, numel(groups) + 0.5])
            xticks(ax, 1:numel(groups))
            xticklabels(ax, groups)
            ax.TickLabelInterpreter = "none";
        else
            axis(ax, "tight")
        end

        if placement == "per tile" && keyed
            inScope = false(numel(idx), 1);
            inScope(inTile) = true;
            obj.legendFor(ax, split, inScope, placement);
        end
    end

    % One legend for the layout is built after the tiles rather than
    % inside the loop, because it stands for every group in view rather
    % than for the ones one tile happens to hold.
    drawn = reshape(ismember(tileOf, [tiles.Index]), [], 1);

    if ismember(placement, ["one at top", "one at right"]) && keyed
        obj.legendFor(firstAx, split, drawn, placement);
    end

    if obj.LinkCheckBox.Value
        axesHandles = findobj(t, "Type", "axes");

        if numel(axesHandles) > 1
            linkaxes(axesHandles)
        end
    end

    % Last of all, once every tile holds what it is going to hold and
    % the linking has settled the limits they share: the numbers are
    % thinned to the edges of the grid if that is what was asked for,
    % and the row and column names are hung off those same edges.
    [yLabels, xLabels] = obj.dressGrid(t, tiles, tileAx, nCols, tickMode, edgeLabels);

    % The quantities go on after the edges have been named, not before.
    % The layout places its own names clear of whatever the axes inside
    % it are already wearing, so it has to be told them once the edges
    % are wearing theirs or it puts "intensity" straight through a
    % row's name.
    count = obj.countNote(idx);
    obj.labelLayout(t, groupField, tileBy, numel(tiles), edgeLabels, count);

    % And the names are lined up last of all. Every step above moves
    % the axes about -- a name added to the layout takes room from
    % them -- and an offset measured before the layout has settled is
    % measured against a tile that is about to change size.
    obj.alignLabels(yLabels, 1)
    obj.alignLabels(xLabels, 2)

    obj.GroupCounts = strings(1, numel(groups));

    for iGroup = 1:numel(groups)
        obj.GroupCounts(iGroup) = groups(iGroup) + " " + ...
            obj.countText(split, drawn & split.GroupOf == groups(iGroup));
    end

    % With no legend to carry it, the number of sections behind the means
    % goes here.
    behind = "";

    if ismember(show, ["group mean", "metric summary"]) && ...
            (placement == "none" || ~keyed)
        behind = " | " + obj.countText(split, drawn);
    end

    obj.setStatus(count + " | " + tile_note(numel(tiles), nWanted) + ...
        " | " + numel(groups) + " group(s)" + behind + ...
        obj.pickNote() + obj.metricNote(split.HasData) + obj.matchNote() + ...
        obj.normNote() + obj.compareNote() + obj.includeNote() + ...
        obj.unitNote() + obj.skippedNote());

end
