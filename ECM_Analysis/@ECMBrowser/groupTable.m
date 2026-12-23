function T = groupTable(obj, idx, Y, x)
    %GROUPTABLE The group means of the view, with their bands and counts.
    % IDX, Y, and X are what CURRENTVIEW returned. One row per depth for each
    % mean: the tile and the group it is drawn in, the depth, the mean, the
    % edges of the error band, how many sections have a value there, and
    % which band the Error band control names. In the metric summary there
    % is one row per mean, and the metric's name stands in the place of the
    % depth.
    %
    % LO and HI are NaN where no band is drawn, and MEAN where N is 0. A
    % marker or line style field divides a group into several means, and
    % then has a column of its own saying which is which. Tiles past the
    % ones there is room to draw are left out, as they are from the plot.
    %
    % Where the plot shows the sections or their peaks there is no mean on
    % it, and these are the ones Show = "group mean" would draw: from a peak
    % summary too they are divided by the Line style by field, and under a
    % comparison they are of the comparisons matched on it.

    show = obj.meansShow();
    onMetric = show == "metric summary";
    band = string(obj.ErrorDropDown.Value);

    if onMetric
        where = "Metric";
        at = string(obj.MetricDropDown.Value);
        none = strings(0, 1);
    else
        where = "Depth";
        at = x;
        none = zeros(0, 1);
    end

    % The comparisons a peak summary draws are not the ones a group mean is
    % taken over where the line style divides them. The view on screen is
    % put back once the table is made.
    if obj.comparing() && ~isequal(obj.matchFields(show), obj.matchFields())
        shown = {obj.View, obj.Norm, obj.Shortfall};
        putBack = onCleanup(@() obj.restoreView(shown));
        [idx, Y, x] = obj.currentView(show);
    end

    % Nothing in view is a table with the same columns and no rows.
    if isempty(idx) || isempty(x)
        blank = zeros(0, 1);
        T = table(strings(0, 1), strings(0, 1), none, blank, blank, blank, blank, ...
            strings(0, 1), VariableNames = ...
            ["Tile", "Group", where, "Mean", "Lo", "Hi", "N", "ErrorBand"]);
        return
    end

    [tiles, tileOf] = obj.tiling(obj.tileFields(), idx);
    tiles = tiles(1:min(numel(tiles), obj.MaxTiles));
    split = obj.splitView(string(obj.GroupDropDown.Value), obj.aestheticFields(show), idx);
    cells = obj.drawnGroups(tiles, tileOf, split);

    blocks = cell(numel(cells), 1);

    for k = 1:numel(cells)
        s = obj.groupSummary(x, Y(:, cells(k).Cols));
        series = obj.seriesOf(split, cells(k).Group, cells(k).Sub, ...
            cells(k).Position, cells(k).NPositions);

        n = numel(s.Mean);
        tile = tiles(cells(k).Tile).Label;

        % An untiled plot has no name for its one tile, and is given the
        % one the group of an uncolored plot has.
        if tile == ""
            tile = "all";
        end

        block = table(repmat(tile, n, 1), repmat(series.Group, n, 1), ...
            VariableNames = ["Tile", "Group"]);

        if split.MarkerField ~= obj.NoField
            block.("Marker_" + split.MarkerField) = repmat(series.MarkerLevel, n, 1);
        end

        if split.LineField ~= obj.NoField
            block.("LineStyle_" + split.LineField) = repmat(series.LineLevel, n, 1);
        end

        block.(where) = at;
        block.Mean = s.Mean;
        block.Lo = s.Lo;
        block.Hi = s.Hi;
        block.N = s.N;
        block.ErrorBand = repmat(band, n, 1);

        blocks{k} = block;
    end

    T = vertcat(blocks{:});

end
