function cells = drawnGroups(~, tiles, tileOf, split)
    %DRAWNGROUPS Every sub-group with sections in one of TILES, in drawing order.
    % One entry per mean of the plot: the tile and the group it belongs to,
    % by their places in TILES and SPLIT.GROUPS, which sub-group of the
    % group it is -- see SPLITVIEW -- and where among the group's it stands,
    % and the columns in view behind it. DRAW and GROUPTABLE both go through
    % this list, so what is written out is what is drawn.
    %
    % A sub-group's place is its place in the whole layout, so that one
    % missing from a tile leaves its place empty rather than shifting its
    % neighbors into it.

    cells = struct("Tile", {}, "Group", {}, "Sub", {}, "Position", {}, ...
        "NPositions", {}, "Cols", {});

    for iTile = 1:numel(tiles)
        inTile = find(tileOf == tiles(iTile).Index);

        for iGroup = 1:numel(split.Groups)
            inGroup = inTile(split.GroupOf(inTile) == split.Groups(iGroup));
            subs = split.SubsOf{iGroup};

            for iSub = 1:numel(subs)
                cols = inGroup(split.SubOf(inGroup) == subs(iSub));

                if isempty(cols)
                    continue
                end

                cells(end+1) = struct("Tile", iTile, "Group", iGroup, ...
                    "Sub", subs(iSub), "Position", iSub, ...
                    "NPositions", numel(subs), "Cols", cols); %#ok<AGROW>
            end
        end
    end

end
