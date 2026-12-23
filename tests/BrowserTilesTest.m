classdef BrowserTilesTest < BrowserTestCase
    %BROWSERTILESTEST What the image tiles show, say, and export.
    %   A tile never shows one channel or rendition under another's name, an ROI
    %   lies over the pixels it is measured on whatever rendition is on screen,
    %   the draggable handles stay in the browser, and Export View writes the
    %   view as it stands.
    %
    %   The fixture's images are 128 px wide and 96 px high. One section has a
    %   mid plane of a single page and a composite beside its two-page projection.
    %
    %   See also BROWSERTESTCASE, MAKE_TEST_DATASET.

    methods (Test)
        function aMissingChannelIsNotShownAsAnother(testCase)
            app = testCase.openBrowser();
            [mid, other] = BrowserTilesTest.midAndOther(app);
            testCase.show(app, [mid, other]);
            app.chooseFromMenu(app.VariantDropDown, "mid");

            % The tile that has channel 2 is zoomed, to see it stay so.
            tile = app.tileAxes(other);
            tile.XLim = [20 60];
            tile.YLim = [10 40];
            app.chooseFromMenu(app.ChannelDropDown, 2);

            tile = app.tileAxes(mid);
            message = findobj(tile, Tag = "tileMessage");
            testCase.verifyEmpty(findobj(tile, Tag = "tilePicture"), ...
                "A one-page file still showed a picture for channel 2");
            testCase.assertNumElements(message, 1, "The blank tile says nothing");
            testCase.verifySubstring(char(BrowserTilesTest.words(message)), ...
                'this file has 1 channel; channel 2 was asked for');

            tile = app.tileAxes(other);
            title = findobj(tile, Tag = "tileTitle");
            picture = findobj(tile, Tag = "tilePicture");
            testCase.assertNumElements(picture, 1, "The two-channel section lost its picture");
            testCase.verifyEqual({tile.XLim, tile.YLim}, {[20 60], [10 40]}, ...
                "The other tile lost its zoom");
            testCase.verifySubstring(char(title.UserData), 'projection (no mid plane)', ...
                "The tile does not say it fell back to the projection");
            testCase.verifyTrue(endsWith(title.UserData, "Ch 2 (PV)"), ...
                "The tile does not name its channel");

            % Only one tile has a channel 2, so pooling must change nothing.
            before = picture.CData;
            app.setContrast(Scope = "all");
            testCase.assertEqual(app.ContrastScope, "all");
            testCase.assertEqual(string(app.SharedContrastLimits.keys()), "2|1", ...
                "The contrast of channel 2, and of nothing else, was not pooled");
            picture = findobj(app.tileAxes(other), Tag = "tilePicture");
            testCase.verifyEqual(picture.CData, before, ...
                "The one-page file was pooled into channel 2's contrast");

            % With a channel 2 in both, pooling does change the pixels.
            app.chooseFromMenu(app.VariantDropDown, "proj");
            path = app.rowForStem(mid).ProjPath;
            bright = imread(path, 1);
            imwrite(bright, path, "tif", Compression = "none");
            imwrite(repmat(uint16(65535), size(bright)), path, "tif", ...
                WriteMode = "append", Compression = "none");
            app.renderSelection();
            picture = findobj(app.tileAxes(other), Tag = "tilePicture");
            testCase.verifyNotEqual(picture.CData, before, ...
                "The other section's channel 2 was not pooled");
        end

        function aProjectionExportedAgainIsDrawnAgain(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            testCase.show(app, stem);
            app.setContrast(Scope = "all");
            path = app.rowForStem(stem).ProjPath;
            picture = findobj(app.tileAxes(stem), Tag = "tilePicture");
            testCase.assertGreaterThan(max(picture.CData(:, 1:60), [], "all"), 0.5, ...
                "The left half is dark already, so the test shows nothing");

            % Dimmer than the old picture's white by far: the contrast has to be
            % of the new pixels as well.
            pixels = zeros(96, 128, "uint16");
            pixels(:, 65:end) = 2000;
            imwrite(pixels, path, "tif", Compression = "none");
            app.refreshTileImages();

            picture = findobj(app.tileAxes(stem), Tag = "tilePicture");
            testCase.verifyEqual(picture.CData(:, 1:60), zeros(96, 60), "AbsTol", 1e-9, ...
                "The tile still shows the old projection");
            testCase.verifyEqual(picture.CData(:, 70:end), ones(96, 59), "AbsTol", 1e-9, ...
                "The tile is stretched by the old projection's contrast");

            % Another size: the tile is drawn anew in the new pixels.
            imwrite(pixels(1:48, 33:96), path, "tif", Compression = "none");
            app.refreshTileImages();
            ax = app.tileAxes(stem);
            picture = findobj(ax, Tag = "tilePicture");
            testCase.verifySize(picture.CData, [48 64]);
            testCase.verifyEqual(ax.UserData.ImageSize, [48 64]);
        end

        function aColorPictureAnswersForEveryChannel(testCase)
            app = testCase.openBrowser();
            row = app.View(find(app.View.CompositePath ~= "", 1), :);

            testCase.verifyEqual(size(app.loadDisplayImage(row.CompositePath, 2)), [96 128 3], ...
                "A composite PNG was refused for channel 2");

            gray = string(tempname) + ".png";
            testCase.addTeardown(@() delete(gray));
            imwrite(uint8(magic(8)), gray);
            [img, ~, reason] = app.loadDisplayImage(gray, 2);
            testCase.verifyEmpty(img, "A gray PNG was shown as channel 2");
            testCase.verifyEqual(reason, "this file has 1 channel; channel 2 was asked for");
        end

        function theTitleFollowsTheChannel(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            testCase.show(app, stem);

            title = findobj(app.tileAxes(stem), Tag = "tileTitle");
            testCase.verifyTrue(endsWith(title.UserData, " | Ch 1 (WFA)"), title.UserData);

            app.onStepChannel(1);
            testCase.assertTrue(isvalid(title), "Stepping a channel rebuilt the tile");
            testCase.verifyTrue(endsWith(title.UserData, " | Ch 2 (PV)"), title.UserData);
            testCase.verifyEqual(BrowserTilesTest.words(title), title.UserData, ...
                "The title on screen is not the one recorded");
        end

        function aHalfSizeCompositeKeepsTheBandInPlace(testCase)
            app = testCase.openBrowser();
            row = BrowserTilesTest.compositeRow(app);
            rgb = imread(row.CompositePath);
            imwrite(rgb(1:2:end, 1:2:end, :), row.CompositePath);

            testCase.show(app, row.Stem);
            ax = app.tileAxes(row.Stem);
            band = BrowserTilesTest.bandOutline(ax);
            testCase.assertNotEmpty(band, "The projection tile has no band");
            ax.XLim = [20 60];
            ax.YLim = [10 40];

            app.chooseFromMenu(app.VariantDropDown, "composite");
            ax = app.tileAxes(row.Stem);
            picture = findobj(ax, Tag = "tilePicture");

            testCase.assertSize(picture.CData, [48 64 3], "The half-size composite is not on screen");
            testCase.verifyEqual(BrowserTilesTest.bandOutline(ax), band, ...
                "The band moved with the size of the rendition");
            testCase.verifyEqual({ax.XLim, ax.YLim}, {[20 60], [10 40]}, ...
                "The zoom did not carry over to the composite");
            testCase.verifyEqual(ax.UserData.ImageSize, [96 128], ...
                "The tile is not in the projection's pixels");

            % Each of its pixels covers two of the projection's, 1 and 2 first.
            testCase.verifyEqual(double(picture.XData([1 end])), [1.5 127.5], "AbsTol", 1e-9);
            testCase.verifyEqual(double(picture.YData([1 end])), [1.5 95.5], "AbsTol", 1e-9);
        end

        function theScaleBarIsTrueForEveryRendition(testCase)
            app = testCase.openBrowser();
            row = BrowserTilesTest.compositeRow(app);

            % 994 um in 24 px, as the fixture's projections are calibrated.
            pixelSize = 994 / 24;

            % A composite of half the size says nothing of its scale. A mid plane
            % of half the size says its pixels are twice as wide.
            rgb = imread(row.CompositePath);
            imwrite(rgb(1:2:end, 1:2:end, :), row.CompositePath);
            mid = imread(row.MidPath);
            imwrite(mid(1:2:end, 1:2:end), row.MidPath, "tif", Resolution = 1 / (2 * pixelSize), ...
                Description = sprintf("ImageJ=1.53t\nunit=um\n"));

            testCase.show(app, row.Stem);
            bars = cell(1, 3);
            variants = ["proj", "composite", "mid"];

            for iVariant = 1:3
                app.chooseFromMenu(app.VariantDropDown, variants(iVariant));
                ax = app.tileAxes(row.Stem);
                bar = findobj(ax, Type = "patch", Tag = "scaleBar");
                testCase.assertNumElements(bar, 1, variants(iVariant) + " has no scale bar");
                bars{iVariant} = [bar.XData(:), bar.YData(:)];

                testCase.verifyEqual(ax.UserData.PixelSize, pixelSize, "RelTol", 1e-4, variants(iVariant));

                % 127 px in view are 5.26 mm, so the bar is 1 mm: 24.1 px.
                label = findobj(ax, Type = "text", Tag = "scaleBar");
                testCase.verifyEqual(BrowserTilesTest.words(label), "1 mm", variants(iVariant));
                testCase.verifyEqual(max(bar.XData) - min(bar.XData), 24.1449, "AbsTol", 0.01, ...
                    variants(iVariant) + " has a bar of another length");
            end

            testCase.verifyEqual(bars{2}, bars{1}, "AbsTol", 0.01, "The composite's bar is elsewhere");
            testCase.verifyEqual(bars{3}, bars{1}, "AbsTol", 0.01, "The mid plane's bar is elsewhere");
        end

        function anImageOfAnotherShapeHasNoBorrowedScale(testCase)
            app = testCase.openBrowser();
            row = BrowserTilesTest.squareComposite(app);
            testCase.show(app, row.Stem);
            app.chooseFromMenu(app.VariantDropDown, "composite");

            ax = app.tileAxes(row.Stem);
            testCase.assertNotEmpty(findobj(ax, Tag = "tileMismatch"), "The shapes were taken for the same");
            testCase.verifyEmpty(findobj(ax, Tag = "scaleBar"), ...
                "An image that says nothing of its scale was given the projection's");
        end

        function theScaleFollowsAProjectionExportedAgain(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            testCase.show(app, stem);
            path = app.rowForStem(stem).ProjPath;
            imwrite(imread(path, 1), path, "tif", Resolution = 1 / 10, ...
                Description = sprintf("ImageJ=1.53t\nunit=um\n"));
            app.renderSelection();

            testCase.verifyEqual(app.tileAxes(stem).UserData.PixelSize, 10, "RelTol", 1e-4, ...
                "The scale bar is of the calibration the file had before");
        end

        function anotherShapeHasNoOverlay(testCase)
            app = testCase.openBrowser();
            row = BrowserTilesTest.squareComposite(app);
            testCase.show(app, row.Stem);
            app.chooseFromMenu(app.VariantDropDown, "composite");

            ax = app.tileAxes(row.Stem);
            note = findobj(ax, Tag = "tileMismatch");
            testCase.verifyNotEmpty(findobj(ax, Tag = "tilePicture"), "The picture was withheld");
            testCase.verifyEmpty(findobj(ax, Tag = "roiOverlay"), ...
                "An ROI was drawn over an image of another shape");
            testCase.assertNumElements(note, 1, "The tile does not say why it has no ROI");
            testCase.verifySubstring(char(BrowserTilesTest.words(note)), '96 x 96 px');
            testCase.verifySubstring(char(BrowserTilesTest.words(note)), '128 x 96 px');

            % An overlay switch redraws overlays by a path of its own.
            app.ShowBandCheck.Value = ~app.ShowBandCheck.Value;
            app.onDisplayOptionChanged();
            testCase.verifyEmpty(findobj(ax, Tag = "roiOverlay"), ...
                "Switching the band drew an ROI over an image of another shape");
        end

        function anotherShapeHasNoHandles(testCase)
            testCase.requireRoiEditing();
            app = testCase.openBrowser();
            row = BrowserTilesTest.squareComposite(app);
            testCase.show(app, row.Stem);
            BrowserTilesTest.startEdit(app);
            testCase.assertTrue(BrowserTilesTest.isLive(app.RoiEditor), "The edit did not open");

            app.chooseFromMenu(app.VariantDropDown, "composite");
            testCase.verifyFalse(BrowserTilesTest.isLive(app.RoiEditor), ...
                "The line can be dragged on an image of another shape");

            app.chooseFromMenu(app.VariantDropDown, "proj");
            testCase.verifyTrue(BrowserTilesTest.isLive(app.RoiEditor), ...
                "The handles did not come back with the projection");
        end

        function aShrunkenPictureSitsOverItsPixels(testCase)
            app = testCase.openBrowser();
            wide = string(tempname) + ".tif";
            testCase.addTeardown(@() delete(wide));

            % Twice the display limit, so two columns become one. Columns 9 and
            % 10 are bright: the fifth shrunken column, centered on 9.5.
            pixels = zeros(40, 2800, "uint16");
            pixels(:, 9:10) = 60000;
            imwrite(pixels, wide);

            [img, imageSize, ~, centers] = app.loadDisplayImage(wide, 1);
            testCase.assertEqual(imageSize, [40 2800]);
            testCase.assertSize(img, [20 1400]);

            at = linspace(centers(1, 1), centers(1, 2), size(img, 2));
            [~, brightest] = max(mean(img, 1));

            % Taking every other column, for want of imresize, keeps the ninth.
            expected = 9;

            if exist("imresize", "file") == 2
                expected = 9.5;
            end

            testCase.verifyEqual(at(brightest), expected, "AbsTol", 1e-6, ...
                "The bright columns are drawn away from where they are");

            if exist("imresize", "file") == 2
                testCase.verifyEqual(centers, [1.5 2799.5; 1.5 39.5], "AbsTol", 1e-9);
            end
        end

        function eachChannelIsShadedByItsOwnProfile(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            testCase.show(app, stem);
            app.ColorByIntensityCheck.Value = true;
            app.chooseFromMenu(app.ChannelDropDown, "split");

            tiles = app.sectionTiles(stem);
            testCase.assertNumElements(tiles, 2);
            row = app.rowForStem(stem);
            colors = cell(1, 2);
            scale = turbo(256);

            for page = 1:2
                colors{page} = BrowserTilesTest.shading(tiles(page));
                M = measure_line_profile(app.measureImagePath(row), app.roiForRow(row), page = page);
                between = (M.intensity(1:end-1) + M.intensity(2:end)) / 2;
                testCase.assertSize(colors{page}, [numel(between) 3], "The strip has another length");

                [~, low] = min(between);
                [~, high] = max(between);
                testCase.verifyEqual(colors{page}(low, :), scale(1, :), "AbsTol", 1e-6, ...
                    sprintf("Tile %d is not darkest where channel %d is", page, page));
                testCase.verifyEqual(colors{page}(high, :), scale(end, :), "AbsTol", 1e-6, ...
                    sprintf("Tile %d is not brightest where channel %d is", page, page));
            end

            testCase.verifyNotEqual(colors{1}, colors{2}, "Both channels are shaded alike");
            testCase.verifyNotEqual(app.StatusLevel, "busy", "The status bar was left busy");

            % A merge shows both, so it says whose profile the shading is.
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            captions = findobj(app.tileAxes(stem), Type = "text", Tag = "roiOverlay");
            captions = arrayfun(@(h) BrowserTilesTest.words(h), captions);
            testCase.verifyTrue(any(captions == "ROI shaded by Ch 1 (WFA)"), ...
                "The merge does not say its shading is channel 1");
        end

        function openInFigureLeavesTheHandles(testCase)
            testCase.requireRoiEditing();
            app = testCase.openBrowser();
            testCase.show(app, BrowserTilesTest.pairStem(app));
            BrowserTilesTest.startEdit(app);
            editor = app.RoiEditor;
            testCase.assertTrue(BrowserTilesTest.isLive(editor), "The edit did not open");

            fig = app.onOpenInFigure();
            testCase.addTeardown(@() delete(fig));

            testCase.verifyTrue(BrowserTilesTest.isLive(editor) && isequal(app.RoiEditor, editor), ...
                "Open in Figure replaced the browser's handles");
            testCase.verifyTrue(isequal(ancestor(app.RoiEditor, "figure"), app.Fig), ...
                "The handles are in the other figure");
            testCase.verifyEmpty(findall(fig, Tag = "roiEditor"), "The figure has handles");

            G = app.RoiEditGeom;
            lines = findobj(fig, Type = "line", Tag = "roiOverlay");
            drawn = arrayfun(@(h) isequal(h.XData, [G.x1 G.x2]) && isequal(h.YData, [G.y1 G.y2]), lines);
            testCase.verifyTrue(any(drawn), "The figure does not show the line being edited");
        end

        function aRedrawKeepsTheSurfaceHandle(testCase)
            testCase.requireRoiEditing();
            app = testCase.openBrowser();

            % A second section, whose tile is drawn after the edited one.
            stems = app.View.Stem(app.View.NProfiles > 0);
            testCase.show(app, stems(1:2));
            BrowserTilesTest.startEdit(app);

            app.RoiEditGeom.surface = 10;
            app.RoiEditGeom.surfaceSource = "manual";
            app.refreshRoiEdit();
            testCase.assertTrue(BrowserTilesTest.isLive(app.SurfaceEditor), "The mark has no handle");
            before = app.SurfaceEditor;

            maps = string(app.ColormapDropDown.Items);
            app.ColormapDropDown.Value = maps(find(maps ~= string(app.ColormapDropDown.Value), 1));
            app.onColormapChanged();

            testCase.assertFalse(isvalid(before), "The colormap did not redraw the tiles");
            testCase.verifyTrue(BrowserTilesTest.isLive(app.RoiEditor), "The line lost its handles");
            testCase.assertTrue(BrowserTilesTest.isLive(app.SurfaceEditor), "The mark lost its handle");

            G = app.RoiEditGeom;
            along = hypot(app.SurfaceEditor.Position(1) - G.x1, app.SurfaceEditor.Position(2) - G.y1);
            testCase.verifyEqual(along, 10, "AbsTol", 1e-6, "The mark came back somewhere else");
        end

        function exportViewWritesTheTilesAndThePlot(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            app.Fig.Position(3:4) = [1500 880];
            app.ProfileLayoutDropDown.Value = "bottom";
            app.onLayoutOptionChanged();
            testCase.show(app, stem);
            drawnow

            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() BrowserTestCase.dropFolder(folder));
            alone = fullfile(folder, "alone.png");
            both = fullfile(folder, "both.png");
            zoomed = fullfile(folder, "zoomed.png");

            exportgraphics(app.ImageLayout, alone, Resolution = 300);
            app.onExportView(both);
            testCase.assertTrue(isfile(both), "Export View wrote nothing: " + app.StatusLabel.Text);
            testCase.verifyEqual(app.StatusLevel, "success");
            testCase.verifyGreaterThan(imfinfo(both).Height, imfinfo(alone).Height, ...
                "The export is no taller than the tiles without the plot");

            ax = app.tileAxes(stem);
            ax.XLim = [40 70];
            ax.YLim = [30 52];
            app.ProfileAxes.XLim = [100 700];
            app.ProfileAxes.YLim = [5 5000];
            [drawn, figures] = BrowserTilesTest.exportWatched(app, zoomed);
            testCase.assertTrue(isfile(zoomed), "Export View wrote nothing: " + app.StatusLabel.Text);
            testCase.verifyFalse(isequal(imread(zoomed), imread(both)), ...
                "The export ignored the zoom on screen");

            tile = drawn([drawn.Stem] == stem);
            testCase.assertNumElements(tile, 1);
            testCase.verifyEqual({tile.XLim, tile.YLim}, {[40 70], [30 52]}, ...
                "The exported tile is zoomed elsewhere");
            plot = drawn([drawn.Tag] == "profilePlot");
            testCase.assertNumElements(plot, 1);
            testCase.verifyEqual({plot.XLim, plot.YLim}, {[100 700], [5 5000]}, ...
                "The exported plot has other limits than the one on screen");

            testCase.assertNumElements(figures, 1, "The view was not drawn in one figure");
            testCase.verifyFalse(isvalid(figures), "Export View left its figure behind");
        end

        function eachChannelsPlotIsExportedWithItsOwnLimits(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            app.ProfileLayoutDropDown.Value = "bottom";
            app.onLayoutOptionChanged();
            testCase.show(app, stem);
            app.ProfileChannelsDropDown.Value = "separate";
            app.onProfileOptionChanged();

            plots = findobj(app.ProfileLayout, Type = "axes");
            testCase.assertNumElements(plots, 2, "The channels do not have an axes each");
            titles = arrayfun(@(ax) string(ax.Title.String), plots);
            plots(titles == "Ch 1 (WFA)").YLim = [1 1000];
            plots(titles == "Ch 2 (PV)").YLim = [2 2000];

            target = string(tempname) + ".png";
            testCase.addTeardown(@() delete(target));
            drawn = BrowserTilesTest.exportWatched(app, target);
            testCase.assertTrue(isfile(target), "Export View wrote nothing: " + app.StatusLabel.Text);

            for expected = {{"Ch 1 (WFA)", [1 1000]}, {"Ch 2 (PV)", [2 2000]}}
                [name, limits] = expected{1}{:};
                copy = drawn([drawn.Title] == name);
                testCase.assertNumElements(copy, 1, name + " is not in the export");
                testCase.verifyEqual(copy.YLim, limits, name + " has another channel's limits");
            end
        end

        function aDarkBackgroundIsExported(testCase)
            app = testCase.openBrowser();
            app.ProfileLayoutDropDown.Value = "bottom";
            app.onLayoutOptionChanged();
            testCase.show(app, BrowserTilesTest.pairStem(app));
            target = string(tempname) + ".png";
            testCase.addTeardown(@() delete(target));

            for level = [0.96, 0.05]
                app.ImageBackground = [level level level];
                app.onExportView(target);
                testCase.assertEqual(app.StatusLevel, "success", string(app.StatusLabel.Text));
                written = imread(target);
                isDark = double(max(written(1, 1, :))) < 128;
                testCase.verifyEqual(isDark, level < 0.5, ...
                    sprintf("The edge of the export is the wrong color for a background of %g", level));
            end
        end

        function theExportIsNamedForWhatItShows(testCase)
            app = testCase.openBrowser();
            stem = BrowserTilesTest.pairStem(app);
            V = app.View;
            one = V(V.Stem == stem, :);
            name = one.SubjectID + "_" + one.SectionID + "_" + one.Hemisphere + "_WFA-PV";

            testCase.show(app, stem);
            testCase.verifyEqual(app.exportViewName(), name + "_ch1");
            app.chooseFromMenu(app.ChannelDropDown, "merge");
            testCase.verifyEqual(app.exportViewName(), name + "_merge");
            app.chooseFromMenu(app.ChannelDropDown, "split");
            testCase.verifyEqual(app.exportViewName(), name + "_channels");

            % Two sections: what they share is named once, and what differs is
            % named for both.
            app.chooseFromMenu(app.ChannelDropDown, 2);
            other = V.Stem(find(V.Stain == "WFA-PV" & V.NProfiles > 0 & V.Stem ~= stem, 1));
            testCase.show(app, [stem, other]);
            name = app.exportViewName();
            sections = app.selectedRows().SectionID;
            testCase.verifyTrue(endsWith(name, "_WFA-PV_ch2"), name);
            testCase.verifyTrue(all(arrayfun(@(id) contains(name, id), sections)), name);

            app.ProfileLayoutDropDown.Value = "only";
            app.onLayoutOptionChanged();
            testCase.verifyTrue(endsWith(app.exportViewName(), "_WFA-PV_profiles"), app.exportViewName());
        end

        function aChannelWithoutAFixedRangeIsNamed(testCase)
            app = testCase.openBrowser();
            testCase.show(app, BrowserTilesTest.pairStem(app));

            % For all channels, of which only the one on screen can be given it.
            app.setContrast(Mode = "fixed", Range = [100 2000]);
            testCase.verifyEqual(app.describeContrast(), "fixed range 100 to 2000");

            app.chooseFromMenu(app.ChannelDropDown, 2);
            expected = 'channel 2 has no fixed range and is auto-stretched';
            testCase.verifySubstring(char(app.describeContrast()), expected);
            testCase.verifySubstring(char(app.describeContrast()), 'channel 1 100 to 2000');
            testCase.verifySubstring(char(string(app.ContrastButton.Tooltip)), expected);
            testCase.verifyTrue(startsWith(app.contrastStainNote(), "Channel 2 has no fixed range"), ...
                "The Adjust Contrast window does not say so");
            testCase.verifyFalse(isfield(app.ContrastRanges, "ch2"), "A range was invented");
        end

        function aFixedRangeForOneChannelLeavesTheOthersAuto(testCase)
            app = testCase.openBrowser();
            testCase.show(app, BrowserTilesTest.pairStem(app));
            app.chooseFromMenu(app.ChannelDropDown, "split");
            app.setContrast(Mode = "fixed", Range = [100 2000], Channel = "ch1");
            app.setContrast(Percentiles = [5 95], Channel = "ch2");

            testCase.verifyEqual(app.describeContrast(), "channel 1: fixed range 100 to 2000; " + ...
                "channel 2: auto, 5 to 95 percentile of each tile");
            testCase.verifyFalse(contains(app.contrastStainNote(), "no fixed range"), ...
                "A channel that is on auto was said to lack a range");

            % Fixed without a range: said, with that channel's own percentiles.
            app.ContrastChannels.ch2.Mode = "fixed";
            testCase.verifyTrue(startsWith(app.contrastStainNote(), "Channel 2 has no fixed range " + ...
                "and is auto-stretched, 5 to 95 percentile of each tile"), app.contrastStainNote());
        end
    end

    methods (Access = private)
        function show(testCase, app, stems)
            % Select these sections, each with a tile.
            app.MaxTilesField.Value = 4;
            [found, index] = ismember(string(stems), string(app.View.Stem));
            testCase.assertTrue(all(found), "A section is not in the view");
            app.CatalogTable.Selection = sort(index(:))';
            app.onSelectionChanged();
        end
    end

    methods (Static, Access = private)
        function [mid, other] = midAndOther(app)
            % A section with a one-page mid plane, and one with two-page
            % projection alone.
            V = app.View;
            pair = V.Stain == "WFA-PV" & V.NProfiles > 0;
            mid = V.Stem(find(pair & V.MidPath ~= "", 1));
            other = V.Stem(find(pair & V.MidPath == "", 1));
        end

        function stem = pairStem(app)
            % A measured section of two channels, WFA and PV.
            V = app.View;
            stem = V.Stem(find(V.Stain == "WFA-PV" & V.NProfiles > 0, 1));
        end

        function row = compositeRow(app)
            % A measured section with a composite.
            row = app.View(find(app.View.CompositePath ~= "" & app.View.NProfiles > 0, 1), :);
        end

        function row = squareComposite(app)
            % The same, its composite cut to a square before anything reads it.
            row = BrowserTilesTest.compositeRow(app);
            rgb = imread(row.CompositePath);
            imwrite(rgb(:, 1:96, :), row.CompositePath);
        end

        function startEdit(app)
            app.EditRoiButton.Value = true;
            app.onToggleEditRoi();
        end

        function tf = isLive(handle)
            tf = ~isempty(handle) && isvalid(handle);
        end

        function [drawn, figures] = exportWatched(app, target)
            % Export the view, and say what was in its figure as it was deleted:
            % the tag, title, section and limits of each axes.
            name = "BrowserTilesTestExport";
            setappdata(groot, name, {});
            restore = onCleanup(@() BrowserTilesTest.stopWatching(name));
            set(groot, "DefaultFigureDeleteFcn", @(fig, ~) BrowserTilesTest.keepAxes(name, fig));

            app.onExportView(target);

            seen = getappdata(groot, name);
            assert(isscalar(seen), "%d figures were deleted during the export", numel(seen));
            drawn = seen{1}.axes;
            figures = seen{1}.figure;
        end

        function keepAxes(name, fig)
            if string(fig.Name) ~= "Histology View"
                return
            end

            drawn = struct(Tag = {}, Title = {}, Stem = {}, XLim = {}, YLim = {});

            for ax = reshape(findobj(fig, Type = "axes"), 1, [])
                stem = "";

                if isstruct(ax.UserData) && isfield(ax.UserData, "Stem")
                    stem = string(ax.UserData.Stem);
                end

                drawn(end + 1) = struct(Tag = string(ax.Tag), ...
                    Title = join(string(ax.Title.String), " "), Stem = stem, ...
                    XLim = ax.XLim, YLim = ax.YLim); %#ok<AGROW>
            end

            setappdata(groot, name, [getappdata(groot, name), {struct(axes = drawn, figure = fig)}]);
        end

        function stopWatching(name)
            set(groot, "DefaultFigureDeleteFcn", "remove");
            rmappdata(groot, name);
        end

        function text = words(handle)
            % A text object's lines as one string.
            text = join(reshape(string(handle.String), 1, []), " ");
        end

        function outline = bandOutline(ax)
            % Corners of the sampling band, the one closed five-point line.
            outline = [];
            lines = findobj(ax, Type = "line", Tag = "roiOverlay");

            for iLine = 1:numel(lines)
                if numel(lines(iLine).XData) == 5
                    outline = [lines(iLine).XData; lines(iLine).YData];
                end
            end
        end

        function colors = shading(ax)
            % Face colors of the intensity strip along the band.
            strip = findobj(ax, Type = "patch", Tag = "roiOverlay", FaceColor = "flat");
            assert(isscalar(strip), "The tile has %d intensity strips", numel(strip));
            colors = double(strip.FaceVertexCData);
        end
    end
end
