classdef BrowserChannelColorsTest < BrowserTestCase
    %BROWSERCHANNELCOLORSTEST A channel is one color, wherever it is told by color.
    %   The color a channel is given on the Colors row is the one it has in its
    %   tile, in the merge, in the Adjust Contrast window and in the profile plot,
    %   and every channel is given one without being chosen first: from its own
    %   list on the row, from the Display menu, or from its tile's right-click
    %   menu.
    %
    %   See also BROWSERTESTCASE, MAKE_TEST_DATASET, TEST_HISTOLOGY_BROWSER.

    properties (Constant, Access = private)
        Green = [0 1 0]
        Magenta = [1 0 1]
    end

    methods (Test)
        function theContrastWindowFollowsTheColors(testCase)
            % Swapping two channels' colors used to leave their histograms in
            % the old ones.
            [app, ~] = testCase.openPair();
            app.chooseFromMenu(app.ChannelDropDown, "split");
            app.runShortcut("adjustContrast");
            testCase.addTeardown(@() app.closeContrastWindow());

            testCase.verifyEqual(testCase.histogramColors(app), ...
                0.75 * [testCase.Green; testCase.Magenta], "Before any choice");
            counts = {app.ContrastUi.Series.Counts};

            app.chooseFromMenu(app.ColormapDropDowns(1), "magenta");
            app.chooseFromMenu(app.ColormapDropDowns(2), "green");
            testCase.verifyEqual(testCase.histogramColors(app), ...
                0.75 * [testCase.Magenta; testCase.Green], "Swapped, side by side");
            testCase.verifyEqual({app.ContrastUi.Series.Counts}, counts, ...
                "A color changed the counts");

            app.chooseFromMenu(app.ChannelDropDown, "merge");
            app.chooseFromMenu(app.ColormapDropDowns(1), "red");
            testCase.verifyEqual(testCase.histogramColors(app), ...
                0.75 * [1 0 0; testCase.Green], "Red and green, in the merge");

            % On its own a channel is in its solid color, or gray without one.
            app.chooseFromMenu(app.ChannelDropDown, 1);
            testCase.verifyEqual(testCase.histogramColors(app), 0.75 * [1 0 0], "Red, alone");
            app.chooseFromMenu(app.ColormapDropDowns(1), "bone");
            testCase.verifyEqual(testCase.histogramColors(app), [0.30 0.30 0.30], "Bone, alone");
        end

        function theStripShowsWhatIntensitiesAreDrawnIn(testCase)
            % Under the histogram, so a map of many colors is seen there too.
            [app, stem] = testCase.openPair();
            app.chooseFromMenu(app.ChannelDropDown, "split");
            app.runShortcut("adjustContrast");
            testCase.addTeardown(@() app.closeContrastWindow());
            app.chooseFromMenu(app.ColormapDropDowns(1), "hot");

            range = app.ContrastUi.ShownRange;
            app.setContrast(Mode = "fixed", Range = range, Gamma = 0.5, Channel = "ch1");

            [colors, x] = testCase.strip(app);
            testCase.assertSize(colors, [256 3], "The chosen channel alone has a strip");
            mapped = min(max((x - range(1)) / diff(range), 0), 1) .^ 0.5;
            map = hot(256);
            testCase.verifyEqual(colors, map(1 + round(255 * mapped), :), "AbsTol", 1e-12, ...
                "The strip is not the tile's colormap through its contrast");

            % The merge draws the same channel in one color, and the strip says so.
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            colors = testCase.strip(app);
            testCase.verifyEqual(colors(end, :), testCase.Green, "The merge's strip");

            % All channels have one each, and make room for them.
            ui = app.ContrastUi;
            ui.ChannelDropDown.Value = "all";
            ui.ChannelDropDown.ValueChangedFcn(ui.ChannelDropDown, []);
            strips = flip(findobj(ui.Axes, Tag = "contrastStrip"));
            testCase.assertNumElements(strips, 2, "Two channels, two strips");
            lowest = arrayfun(@(s) min(s.YData) - diff(s.YData) / 2, strips);
            testCase.verifyGreaterThan(lowest(1), lowest(2), "Channel 1's strip is not the first");
            testCase.verifyEqual(ui.Axes.YLim(1), lowest(2), "AbsTol", 1e-12, ...
                "The strips are not all in view");

            % A composite kept in balance is gray, and its colors apart are theirs.
            row = app.rowForStem(stem);
            testCase.assertNotEqual(row.CompositePath, "", "The section has no composite");
            app.chooseFromMenu(app.VariantDropDown, "composite");
            colors = testCase.strip(app);
            testCase.verifyEqual(colors(end, :), [1 1 1], "The composite's strip");
            app.setContrast(Rgb = "separate");
            colors = testCase.strip(app);
            testCase.verifyEqual(colors(end, :), [1 0 0], "Its first color is the one chosen");
            ui.ChannelDropDown.Value = "all";
            ui.ChannelDropDown.ValueChangedFcn(ui.ChannelDropDown, []);
            strips = flip(findobj(ui.Axes, Tag = "contrastStrip"));
            testCase.verifyEqual(arrayfun(@(s) find(s.CData(1, end, :)), strips)', 1:3, ...
                "The composite's colors are not on strips of their own");
        end

        function theMergeAddsTheChannelsColors(testCase)
            [app, stem] = testCase.openPair();
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            path = app.resolveImagePath(app.rowForStem(stem));
            first = app.tilePixels(path, 1);
            second = app.tilePixels(path, 2);

            testCase.verifyEqual(testCase.picture(app, stem), ...
                testCase.added(first, testCase.Green, second, testCase.Magenta), ...
                "AbsTol", 1e-12, "The merge no channel was colored for is not green and magenta");

            app.chooseFromMenu(app.ColormapDropDowns(2), "orange");
            testCase.verifyEqual(testCase.picture(app, stem), ...
                testCase.added(first, testCase.Green, second, [1 0.5 0]), ...
                "AbsTol", 1e-12, "Orange in channel 2");

            % The channel left alone steps aside, so the two never share a color.
            app.chooseFromMenu(app.ColormapDropDowns(2), "green");
            testCase.verifyEqual(testCase.picture(app, stem), ...
                testCase.added(first, testCase.Magenta, second, testCase.Green), ...
                "AbsTol", 1e-12, "Green in channel 2");
            testCase.verifyEqual(app.Colormaps, ["gray", "green"], "Channel 1 was set as well");
        end

        function theTracesAreInTheChannelsColors(testCase)
            [app, ~] = testCase.openPair();
            app.chooseFromMenu(app.ProfileChannelsDropDown, "overlay");
            testCase.verifyEqual(testCase.traceColors(app), ...
                0.75 * [testCase.Green; testCase.Magenta], "Before any choice");

            app.chooseFromMenu(app.ColormapDropDowns(1), "blue");
            app.chooseFromMenu(app.ColormapDropDowns(2), "yellow");
            testCase.verifyEqual(testCase.traceColors(app), 0.75 * [0 0 1; 1 1 0], ...
                "The traces kept the old colors");
        end

        function noTwoChannelsAreGivenOneColor(testCase)
            given = @(varargin) HistologyImageBrowser.assignColors([varargin{:}]);

            testCase.verifyEqual(given("gray", "gray", "gray", "gray"), ...
                ["green", "magenta", "cyan", "yellow"], "The colors the merge starts with");
            testCase.verifyEqual(given("hot", "green"), ["magenta", "green"]);
            testCase.verifyEqual(given("gray", "gray", "green"), ["cyan", "magenta", "green"], ...
                "A channel whose own color is free gave it up");
            testCase.verifyEqual(given("red", "red"), ["red", "red"], ...
                "A color the user chose was changed");

            many = HistologyImageBrowser.assignColors(repmat("gray", 1, 12));
            testCase.verifyEqual(sort(many(1:10)), sort(HistologyImageBrowser.SolidNames), ...
                "Ten channels do not have the ten colors");
            testCase.verifyTrue(all(HistologyImageBrowser.isSolidColor(many)), ...
                "A channel past the tenth has no color");
        end

        function everySolidColorRunsFromBlack(testCase)
            [app, stem] = testCase.openPair();
            solids = HistologyImageBrowser.SolidNames;
            testCase.verifyGreaterThanOrEqual(numel(solids), 8, "Few solid colors");
            testCase.verifySize(unique(HistologyImageBrowser.SolidColors, "rows"), ...
                [numel(solids) 3], "Two solid colors are the same");

            for name = solids
                color = HistologyImageBrowser.solidColor(name);
                app.Colormaps = name;
                map = app.tileColormap(1);
                testCase.verifyEqual(map([1 end], :), [0 0 0; color], name);
                testCase.verifyEqual(map, linspace(0, 1, 256)' * color, "AbsTol", 1e-12, name);
            end

            % And the tile is really drawn in one that has a space in its name.
            app.chooseFromMenu(app.ColormapDropDowns(1), "sky blue");
            ax = app.tileAxes(stem);
            testCase.verifyEqual(ax.Colormap(end, :), HistologyImageBrowser.solidColor("sky blue"));
        end

        function eachListShowsItsChannelsColor(testCase)
            [app, ~] = testCase.openPair();
            [first, second] = deal(app.ColormapDropDowns(1), app.ColormapDropDowns(2));
            plain = first.BackgroundColor;

            app.chooseFromMenu(second, "blue");
            testCase.verifyEqual(second.BackgroundColor, [0 0 1], "The list is not filled");
            testCase.verifyEqual(second.FontColor, [1 1 1], "Dark text on blue");
            testCase.verifyEqual(first.BackgroundColor, plain, "Gray was filled");

            % Open, it shows every solid color in itself, and the maps on no color.
            testCase.verifyEqual(testCase.itemFill(second, "red"), [1 0 0]);
            testCase.verifyEqual(testCase.itemFill(second, "blue"), [0 0 1]);
            testCase.verifyEqual(testCase.itemFill(second, "hot"), plain, ...
                "A map of many colors took the list's own color");

            app.chooseFromMenu(second, "yellow");
            testCase.verifyEqual(second.FontColor, [0 0 0], "Light text on yellow");

            % The merge says which color it gives a channel that has none.
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            testCase.verifyEqual(string(first.Items{1}), "auto (green)");
            testCase.verifyEqual(first.BackgroundColor, testCase.Green, "Auto is not shown");
            testCase.verifyEqual(testCase.itemFill(first, "gray"), testCase.Green, ...
                "The auto choice is not shown in the color it gives");
            testCase.verifyTrue(all([first.Enable, second.Enable]), "The merge has no choices");

            % Taking the color back from channel 2 gives it an automatic one.
            app.chooseFromMenu(second, "green");
            testCase.verifyEqual(string(first.Items{1}), "auto (magenta)");
            second.Value = second.ItemsData{1};
            app.onColormapChanged(2);
            testCase.verifyEqual(app.Colormaps, ["gray", "gray"]);
            testCase.verifyEqual(second.BackgroundColor, testCase.Magenta);

            app.chooseFromMenu(app.ChannelDropDown, 1);
            testCase.verifyEqual(first.BackgroundColor, plain, "The fill outlived the merge");
        end

        function theRowHasAListForEveryChannel(testCase)
            [app, stem] = testCase.openPair();
            app.Fig.Position(3:4) = [1500 880];
            path = app.rowForStem(stem).ProjPath;
            page = imread(path, 1);

            for count = [1 3 4 6 7]
                imwrite(page, path, "tif", Compression = "none");
                for extra = 2:count
                    imwrite(page, path, "tif", WriteMode = "append", Compression = "none");
                end
                app.onSelectionChanged();
                drawnow

                shown = app.ColormapDropDowns([app.ColormapDropDowns.Visible]);
                labels = app.ColormapLabels([app.ColormapLabels.Visible]);
                testCase.verifyNumElements(shown, min(count, 6), ...
                    sprintf("Lists for %d channels", count));
                testCase.verifyNumElements(labels, numel(shown));

                right = sum(shown(end).Position([1 3]));
                testCase.verifyLessThanOrEqual(right, app.ColorRow.InnerPosition(3), ...
                    sprintf("%d lists run off the panel", numel(shown)));

                % The menu has them all, and needs no room.
                menu = testCase.colormapMenu(app.DisplayMenu);
                expected = count;
                if count == 1
                    expected = numel(app.colormapChoices(1));
                end
                testCase.verifyNumElements(menu.Children, expected, ...
                    sprintf("The menu for %d channels", count));
            end

            % The merge adds up four of them, and the other lists say so.
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            testCase.verifySubstring(char(app.ColormapDropDowns(4).Tooltip), 'auto (yellow)');
            testCase.verifySubstring(char(app.ColormapDropDowns(5).Tooltip), 'not in it');
        end

        function aLongStainNameDoesNotPushTheListsOffThePanel(testCase)
            [app, ~] = testCase.openPair();
            app.Fig.Position(3:4) = [1500 880];
            items = app.ChannelDropDown.Items;
            items(1:2) = {'Ch 1 (Wisteria floribunda agglutinin, biotinylated, streptavidin 488)', ...
                'Ch 2 (Parvalbumin)'};
            app.ChannelDropDown.Items = items;
            app.syncColormapControls();
            drawnow

            testCase.verifyEqual(string({app.ColormapLabels.Text}), ["Ch 1", "Ch 2 (Parvalbumin)"]);
            testCase.verifySubstring(char(app.ColormapDropDowns(1).Tooltip), 'Wisteria', ...
                "The full name is nowhere on the row");
            testCase.verifyLessThanOrEqual(sum(app.ColormapDropDowns(2).Position([1 3])), ...
                app.ColorRow.InnerPosition(3));
        end

        function theMenusReachEveryChannel(testCase)
            [app, stem] = testCase.openPair();

            % The Display menu has a submenu for each, whichever is on screen.
            menu = testCase.colormapMenu(app.DisplayMenu);
            testCase.assertEqual(testCase.texts(menu), ["Ch 1 (WFA)", "Ch 2 (PV)"]);
            testCase.pick(menu, "Ch 2 (PV)", "purple");
            testCase.verifyEqual(app.Colormaps, ["gray", "purple"]);
            testCase.verifyEqual(app.ChannelDropDown.Value, 1, "The menu moved the channel shown");
            menu = testCase.colormapMenu(app.DisplayMenu);
            testCase.verifyEqual(testCase.checked(menu, "Ch 1 (WFA)"), "gray");
            testCase.verifyEqual(testCase.checked(menu, "Ch 2 (PV)"), "purple");

            % A merge tile's menu has the channels it adds up, in solid colors.
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            app.TileContextMenu.ContextMenuOpeningFcn(app.TileContextMenu, ...
                struct(ContextObject = app.tileAxes(stem)));
            menu = testCase.colormapMenu(app.TileContextMenu);
            testCase.assertEqual(testCase.texts(menu), ["Ch 1 (WFA)", "Ch 2 (PV)"]);
            testCase.verifyEqual(testCase.checked(menu, "Ch 1 (WFA)"), "auto (green)");
            testCase.pick(menu, "Ch 1 (WFA)", "cyan");
            testCase.verifyEqual(app.Colormaps, ["cyan", "purple"]);
        end

        function aSolidColorIsNotSharedByTheNextChannel(testCase)
            % Older sessions saved one colormap for every channel. A map can
            % still be that, but two channels in one solid color would be one
            % color in the merge.
            [app, stem] = testCase.openPair();
            app.Colormaps = "green";
            testCase.verifyEqual(app.pageColormap(2), "gray");
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            testCase.verifyEqual(app.channelColorNames(1:2), ["green", "magenta"]);
            picture = testCase.picture(app, stem);
            testCase.verifyGreaterThan(max(picture(:, :, 1), [], "all"), 0.5, ...
                "Channel 2 is not in the merge");

            app.Colormaps = "turbo";
            testCase.verifyEqual(app.pageColormap(2), "turbo");
        end

        function theColorsAreRememberedWithTheStain(testCase)
            [app, stem] = testCase.openPair();
            app.chooseFromMenu(app.ColormapDropDowns(1), "sky blue");
            app.chooseFromMenu(app.ColormapDropDowns(2), "red");

            other = app.View.Stem(find(app.View.Stain == "NeuN-DAPI" & app.View.NProfiles > 0, 1));
            testCase.selectStem(app, other);
            app.chooseFromMenu(app.ColormapDropDowns(1), "yellow");
            testCase.selectStem(app, stem);
            testCase.verifyEqual(app.Colormaps, ["sky blue", "red"], "The stain lost its colors");
            testCase.verifyEqual(string({app.ColormapDropDowns.Value}), ["sky blue", "red"], ...
                "The lists do not show them");

            % The next session has them, and drops a name it does not know.
            group = char(HistologyImageBrowser.PrefGroup);
            choices = getpref(group, "ColormapChoices");
            stains = getpref(group, "ColormapStains");
            setpref(group, "ColormapStains", [stains; "GFAP"]);
            setpref(group, "ColormapChoices", [choices; "chartreuse"]);
            app.loadPreferences();
            testCase.verifyEqual(app.stainColormap("WFA-PV"), ["sky blue", "red"]);
            testCase.verifyEmpty(app.stainColormap("GFAP"), "An unknown color was kept");
        end

        function thePercentilesNameTheirChannel(testCase)
            [app, stem] = testCase.openPair();
            testCase.verifyEqual(string(app.PercentileLabel.Text), "Ch 1");
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            testCase.verifyEqual(string(app.PercentileLabel.Text), "All");
            app.chooseFromMenu(app.ChannelDropDown, "split");
            app.setRoiTarget(stem, 2);
            testCase.verifyEqual(string(app.PercentileLabel.Text), "Ch 2");

            single = app.View.Stem(find(app.View.NProfiles == 0 & app.View.Stain == "WFA-PV", 1));
            testCase.selectStem(app, single);
            testCase.verifyEqual(string(app.PercentileLabel.Text), "", "One channel needs no name");
        end
    end

    methods (Access = private)
        function [app, stem] = openPair(testCase)
            % A browser on a measured section of two channels, WFA and PV, that
            % also has a composite.
            app = testCase.openBrowser();
            V = app.View;
            stem = V.Stem(find(V.Stain == "WFA-PV" & V.NProfiles > 0 & V.CompositePath ~= "", 1));
            testCase.selectStem(app, stem);
        end
    end

    methods (Static, Access = private)
        function colors = histogramColors(app)
            % Color of each channel's curve, in channel order: the area of the
            % channel in front as it is, and the others as they were counted.
            colors = vertcat(app.ContrastUi.Series.Color);

            % What is drawn is what was counted: one curve is in full color.
            areas = findobj(app.ContrastUi.Axes, Type = "area");
            drawn = vertcat(areas.FaceColor);
            front = [app.ContrastUi.Series.Key] == app.ContrastUi.Channel;
            assert(numel(areas) == size(colors, 1) && ismember(colors(front, :), drawn, "rows"), ...
                "The histogram is not drawn in the colors of its series");
        end

        function [colors, x] = strip(app)
            % Colors along the one strip under the histogram, and the intensity
            % each is at.
            drawn = findobj(app.ContrastUi.Axes, Tag = "contrastStrip");
            assert(isscalar(drawn), "%d strips are drawn", numel(drawn));
            colors = squeeze(drawn.CData(1, :, :));
            x = linspace(drawn.XData(1), drawn.XData(2), size(colors, 1));
        end

        function color = itemFill(list, name)
            % What one choice is written on when its list is open.
            styles = list.StyleConfigurations;
            index = find(string(list.ItemsData) == name);
            row = cellfun(@(target) isequal(target, index), styles.TargetIndex);
            assert(nnz(row) == 1, "%d styles for %s", nnz(row), name);
            color = styles.Style(row).BackgroundColor;
        end

        function img = picture(app, stem)
            img = findobj(app.tileAxes(stem), Tag = "tilePicture").CData;
        end

        function img = added(first, firstColor, second, secondColor)
            % Two channels in their colors, added up.
            img = min(first .* reshape(firstColor, 1, 1, 3) ...
                + second .* reshape(secondColor, 1, 1, 3), 1);
        end

        function colors = traceColors(app)
            traces = flip(findobj(app.ProfileAxes, Type = "line"));
            colors = vertcat(traces.Color);
        end

        function menu = colormapMenu(parent)
            items = parent.Children;
            menu = items(startsWith(string({items.Text}), "Colormap"));
        end

        function labels = texts(menu)
            labels = string(flip({menu.Children.Text}));
        end

        function pick(menu, channel, name)
            % Pick a colormap on one channel's submenu.
            submenu = findobj(menu.Children, "flat", Text = channel);
            item = findobj(submenu.Children, "flat", Text = name);
            item.MenuSelectedFcn(item, []);
        end

        function name = checked(menu, channel)
            submenu = findobj(menu.Children, "flat", Text = channel);
            item = findobj(submenu.Children, "flat", Checked = "on");
            name = string({item.Text});
        end
    end
end
