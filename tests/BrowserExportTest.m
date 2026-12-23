classdef BrowserExportTest < BrowserTestCase
    %BROWSEREXPORTTEST The workspace export and the profile plot say what their numbers are.
    %   Which files a row came from, which unit a distance is in, which channel
    %   is drawn, and why a channel is missing. A test changes files of the
    %   synthetic dataset before the browser loads it, so every state is one a
    %   dataset on disk can be in. The export is handed a variable name, which is
    %   what keeps it from asking for one.
    %
    %   See also BROWSERTESTCASE, HISTOLOGYIMAGEBROWSER, MAKE_TEST_DATASET.

    properties (Constant)
        % Two-channel sections with one measured line each, and one with no line.
        Stem = "SUBJ-ID-2087IHC_ECM31C260702S2_3A_L_WFA-PV_Z3_260714_1"
        OtherStem = "SUBJ-ID-2087IHC_ECM31C260702S2_3A_R_WFA-PV_Z4_260714_2"
        BareStem = "SUBJ-ID-2087IHC_ECM31C260702S2_4C_R_NeuN-DAPI_Z2_260714_4"

        VarName = "browser_export_test"
        PixelSize = 994 / 24    % What make_test_dataset calibrates its images to.
    end

    methods (Test)
        function eachRowNamesItsOwnFiles(testCase)
            [root, files] = testCase.makeDataset();
            B = BrowserExportTest.addRoi(files, "B", 40);
            B.surface = 10;
            write_surface_mark(surface_mark_path(files.base + "_B_roi.roi"), B);

            app = testCase.openOn(root);
            T = testCase.exportStems(app, testCase.Stem);

            testCase.assertEqual(T.ROIKey, ["A"; "B"], "The section does not export its two ROIs");
            testCase.verifyEqual(BrowserExportTest.fileNames(T.RoiPath), ...
                testCase.Stem + ["_proj_roi.roi"; "_proj_B_roi.roi"], "RoiPath is not the row's own file");
            testCase.verifyEqual(BrowserExportTest.fileNames(T.ValuesPath), ...
                testCase.Stem + ["_proj_values.csv"; "_proj_B_values.csv"], ...
                "ValuesPath is not the row's own file");
            testCase.verifyEqual(numel(T.ValuesPaths{2}), 2, "ValuesPaths is no longer the section's list");
            testCase.verifyEqual(BrowserExportTest.fileNames(T.MeasuredImagePath), ...
                testCase.Stem + ["_proj.tif"; "_proj.tif"], "The measured image is not named");

            testCase.verifyEqual(T.RoiLength(2), 40, "Row B does not hold B's line");
            testCase.verifyEqual(T.SurfaceOffset(2), 10, "Row B does not hold B's surface mark");
            testCase.verifyEqual(T.SurfaceDistance(2), 10 * testCase.PixelSize, ...
                "The mark is not on the profile's own distance axis", AbsTol = 0.01);

            units = string(T.Properties.VariableUnits);
            names = string(T.Properties.VariableNames);
            testCase.verifyEqual(units(names == "RoiX1"), "pixel", "RoiX1 has no unit");
            testCase.verifyEqual(units(names == "SurfaceOffset"), "pixel", "SurfaceOffset has no unit");
            testCase.verifyEqual(units(names == "SurfaceDistance"), "um", "SurfaceDistance has no unit");
            testCase.verifyEqual(units(names == "PixelSize"), "um/pixel", "PixelSize has no unit");
        end

        function variantIsTheRenditionUsed(testCase)
            root = testCase.makeDataset();
            app = testCase.openOn(root);
            app.VariantDropDown.Value = "mid";

            % Only the first of the two has a mid-plane image.
            T = testCase.exportStems(app, [testCase.Stem, testCase.OtherStem]);
            first = T(T.Stem == testCase.Stem, :);
            second = T(T.Stem == testCase.OtherStem, :);

            testCase.verifyEqual(first.Variant, "mid", "The mid-plane image was not reported");
            testCase.verifyEqual(BrowserExportTest.fileNames(first.ImagePath), testCase.Stem + "_mid.tif");
            testCase.verifyEqual(BrowserExportTest.fileNames(first.MeasuredImagePath), ...
                testCase.Stem + "_proj.tif", "The measured image followed the one on screen");
            testCase.verifyEqual(second.Variant, "proj", ...
                "A section shown by its projection was reported as mid plane");
        end

        function missingLineIsNoted(testCase)
            [root, files] = testCase.makeDataset();
            delete(files.base + "_roi.roi");

            app = testCase.openOn(root);
            T = testCase.exportStems(app, [testCase.Stem, testCase.OtherStem]);
            alone = T(T.Stem == testCase.Stem, :);
            whole = T(T.Stem == testCase.OtherStem, :);

            testCase.verifyEqual(alone.RoiPath, "", "A path was given for a .roi that does not exist");
            testCase.verifyEqual(alone.NChannels, 1);
            testCase.verifyNotEqual(alone.ChannelNote, "", "The missing channel has no reason");
            testCase.verifyEqual(whole.NChannels, 2);
            testCase.verifyEqual(whole.ChannelNote, "", "A complete row has a note");
            testCase.verifyEqual(string(app.StatusLevel), "warning", "The export finished without a warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), '1 ROI(s) have channel 1 only');
        end

        function lineOfAnotherLengthWithholdsChannels(testCase)
            [root, files] = testCase.makeDataset();
            R = read_imagej_roi(files.base + "_roi.roi");
            testCase.assertGreaterThan(hypot(R.x2 - R.x1, R.y2 - R.y1), 20, "The fixture's line is short");
            write_imagej_roi(files.base + "_roi.roi", ...
                struct(x1 = R.x1, y1 = R.y1, x2 = R.x1 + 10, y2 = R.y1, strokeWidth = R.strokeWidth));

            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);
            [channels, note] = app.readChannelProfiles(app.selectedRows());

            testCase.verifyEqual([channels.page], 1, "A channel was measured under another line");
            testCase.verifySubstring(char(note), 're-save the ROI');

            BrowserExportTest.setPlot(app, "overlay", "none", "each");
            testCase.verifyNumElements(findobj(app.ProfileAxes, Type = "line"), 1);
            testCase.verifySubstring(char(BrowserExportTest.plotNotes(app)), 're-save the ROI');
        end

        function newerLineIsNotedAndMeasured(testCase)
            testCase.assumeTrue(usejava("jvm"), "Setting a file's date needs Java");

            [root, files] = testCase.makeDataset();
            hourAgo = java.lang.System.currentTimeMillis() - 3600000;
            values = java.io.File(char(files.base + "_values.csv"));
            testCase.assumeTrue(values.setLastModified(hourAgo), "The file's date could not be set");

            app = testCase.openOn(root);
            T = testCase.exportStems(app, testCase.Stem);

            testCase.verifyEqual(T.NChannels, 2, "A newer .roi file alone withheld a channel");
            testCase.verifySubstring(char(T.ChannelNote), 'newer than the values file');
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), '1 ROI(s) have a line newer');
        end

        function anRoiOfTheMidPlaneIsNotOfTheProjection(testCase)
            [root, files] = testCase.makeDataset();
            mid = BrowserExportTest.renameToMid(files);
            testCase.assertTrue(isfile(mid + ".tif") && isfile(files.base + ".tif"), ...
                "The section does not have both renditions");

            app = testCase.openOn(root);
            T = testCase.exportStems(app, testCase.Stem);

            testCase.assertEqual(height(T), 1);
            testCase.verifyEqual(BrowserExportTest.fileNames(T.ValuesPath), testCase.Stem + "_mid_values.csv");
            testCase.verifyEqual(BrowserExportTest.fileNames(T.MeasuredImagePath), ...
                testCase.Stem + "_mid.tif", "The profile was said to be of another image");
            testCase.verifyEqual(T.NChannels, 1, "A channel of the projection was put beside it");
            testCase.verifySubstring(char(T.ChannelNote), '_mid.tif, not of the projection');
            testCase.verifySubstring(char(T.PairingNote), 'mid rendition');
            testCase.verifyEqual(T.PixelSize, testCase.PixelSize, "AbsTol", 0.01);
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), '1 ROI(s) have channel 1 only');

            BrowserExportTest.setPlot(app, "overlay", "none", "each");
            testCase.verifySubstring(char(BrowserExportTest.plotNotes(app)), 'not of the projection');

            % Without its image, no other one is named.
            delete(mid + ".tif");
            row = app.selectedRows();
            testCase.verifyEqual(app.measureImagePath(row, "A"), "");
            testCase.verifyEqual(app.measureImagePath(row), string(row.ProjPath), ...
                "The section is no longer placed on its projection");
        end

        function withoutAProjectionTheFilesNameTheImage(testCase)
            [root, files] = testCase.makeDataset();
            mid = BrowserExportTest.renameToMid(files);

            % The mid plane takes the projection's two pages, and a composite of
            % half the size is what the Images dropdown shows.
            movefile(files.base + ".tif", mid + ".tif", "f");
            first = imread(mid + ".tif", 1);
            half = uint8(double(first(1:2:end, 1:2:end)) / 257);
            composite = replace(files.base, "_proj", "_composite") + ".png";
            imwrite(cat(3, half, half, half), composite);

            app = testCase.openOn(root);
            app.VariantDropDown.Value = "composite";
            T = testCase.exportStems(app, testCase.Stem);
            row = app.selectedRows();

            testCase.assertEqual(string(row.ProjPath), "");
            testCase.assertEqual(BrowserExportTest.fileNames(T.ImagePath), testCase.Stem + "_composite.png");
            testCase.verifyEqual(BrowserExportTest.fileNames(T.MeasuredImagePath), testCase.Stem + "_mid.tif", ...
                "The measured image followed the one on screen");
            units = string(T.Profile{1}.Properties.VariableUnits);
            testCase.verifyEqual(units(1), "um");
            testCase.verifyEqual(T.PixelSize, testCase.PixelSize, "AbsTol", 0.01);
            testCase.verifyEqual(T.NChannels, 2);
            testCase.verifyEqual(T.ChannelNote, "");

            % The line lies over the composite where it lies in the mid plane.
            ax = app.tileAxes(testCase.Stem);
            testCase.verifyEqual(ax.UserData.ImageSize, [96 128], "The tile is in the composite's pixels");

            % With no ROI files there is nothing else to go by.
            row.RoiKeys = {strings(0, 1)};
            row.RoiPaths = {strings(0, 1)};
            row.RoiValues = {strings(0, 1)};
            testCase.verifyEqual(app.measureImagePath(row), string(row.CompositePath));
            testCase.verifyEqual(app.measureImagePath(row, "A"), string(row.CompositePath));
        end

        function aMovedLineThatIsNotMeasuredHasNoProfile(testCase)
            testCase.requireRoiEditing();
            app = testCase.openOn(testCase.makeDataset());
            testCase.selectStem(app, testCase.Stem);
            row = app.selectedRows();
            onFile = app.readProfile(row);
            testCase.assertTrue(onFile.hasData);

            app.EditRoiButton.Value = true;
            app.onToggleEditRoi();
            G = app.RoiEditGeom;

            % A mark alone leaves the file's profile the line's own.
            app.RoiEditGeom.surface = 10;
            app.RoiEditGeom.surfaceSource = "manual";
            app.RoiEditDirty = true;
            marked = app.readProfile(row);
            testCase.verifyEqual(marked.intensity, onFile.intensity, "A mark took the profile away");
            testCase.verifyTrue(isfinite(marked.surface));

            % A line of no length cannot be measured.
            app.RoiEditGeom.x2 = G.x1;
            app.RoiEditGeom.y2 = G.y1;
            app.updateRoiPreview();
            app.renderProfilePlot();
            P = app.readProfile(row);
            testCase.verifyFalse(P.hasData, "The old line's profile was given for the moved one");
            testCase.verifySubstring(char(P.message), 'has not been measured');
            testCase.verifyEmpty(findobj(app.ProfileAxes, Type = "line"), "The old trace is still plotted");

            % Nor can one whose image could not be read, whatever its length.
            app.RoiEditGeom = G;
            app.RoiEditGeom.y1 = G.y1 + 5;
            app.RoiPreview = struct();
            T = app.exportTable(row);
            testCase.verifyEqual(T.RoiState, "dirty");
            testCase.verifyEqual(T.RoiY1, G.y1 + 5);
            testCase.verifyEqual([T.NSamples, T.NChannels], [0 0], "The old line's samples were exported");
            testCase.verifyEqual(height(T.ChannelProfiles{1}), 0);
            testCase.verifyFalse(app.detectSurface(Announce = false), ...
                "A surface was found in the old line's profile");

            % Looking for it measured the line where it is, and that is its profile.
            testCase.assertTrue(isfield(app.RoiPreview, "measuredLine"), "The moved line was not measured");
            testCase.verifyEqual(app.RoiPreview.measuredLine, [G.x1, G.y1 + 5, G.x2, G.y2, G.strokeWidth]);
            testCase.verifyEqual(app.readProfile(row).intensity, app.RoiPreview.intensity);

            % A band of another width is another measurement too: neither the profile
            % just measured nor the file's is of it.
            measured = app.RoiPreview;
            app.RoiEditGeom = G;
            app.RoiEditGeom.strokeWidth = G.strokeWidth + 4;

            for preview = {measured, struct()}
                app.RoiPreview = preview{1};
                P = app.readProfile(row);
                testCase.verifyFalse(P.hasData, "Another band's profile was given for the changed width");
                testCase.verifySubstring(char(P.message), 'has not been measured');

                T = app.exportTable(row);
                testCase.verifyEqual(T.RoiWidth, G.strokeWidth + 4);
                testCase.verifyEqual([T.NSamples, T.NChannels], [0 0], "Another band's samples were exported");
                testCase.verifyEqual(height(T.Profile{1}), 0);
                testCase.verifyEqual(height(T.ChannelProfiles{1}), 0);

                app.renderProfilePlot();
                testCase.verifyEmpty(findobj(app.ProfileAxes, Type = "line"), ...
                    "Another band's trace is plotted");
            end

            % Detection measures the new band before it reads anything.
            app.RoiPreview = measured;
            app.detectSurface(Announce = false);
            testCase.verifyEqual(app.RoiPreview.measuredLine, ...
                [G.x1, G.y1, G.x2, G.y2, G.strokeWidth + 4], "Detection read another band's profile");
            testCase.verifyTrue(app.readProfile(row).hasData, "The measured band has no profile");

            % Back on the line and width of the file, the file's profile is its own
            % again, whatever was measured meanwhile.
            app.RoiEditGeom = G;
            back = app.readProfile(row);
            testCase.verifyEqual(back.source, onFile.source);
            testCase.verifyEqual(back.intensity, onFile.intensity);
        end

        function aMarkOfAnEarlierLineIsSaidToNeedRedoing(testCase)
            [root, files] = testCase.makeDataset();
            B = BrowserExportTest.addRoi(files, "B", 40);
            B.surface = 10;
            write_surface_mark(surface_mark_path(files.base + "_B_roi.roi"), B);

            % The line is moved, and measured again, as Fiji does it.
            B.y1 = 50;
            B.y2 = 50;
            write_imagej_roi(files.base + "_B_roi.roi", B);
            P = measure_line_profile(files.base + ".tif", B);
            write_values_csv(files.base + "_B_values.csv", P.distance, P.intensity);

            app = testCase.openOn(root);
            T = testCase.exportStems(app, testCase.Stem);
            testCase.assertEqual(T.ROIKey, ["A"; "B"]);
            testCase.verifyEqual(T.SurfaceNote, ...
                [""; "The brain surface mark beside this ROI belongs to an earlier line."]);
            testCase.verifyEqual(T.SurfaceDistance, [NaN; NaN]);
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), ...
                '1 ROI(s) have a surface mark that was not used and needs redoing');

            BrowserExportTest.setPlot(app, "first", "none", "each");
            app.ProfileDistanceDropDown.Value = "surface";
            app.onProfileOptionChanged();
            words = char(BrowserExportTest.plotNotes(app));
            testCase.verifySubstring(words, 'Surface mark not used, needs redoing');
            testCase.verifySubstring(words, '1 line(s) not surface-marked', ...
                "The line with a mark was counted as unmarked");
        end

        function rawImageIsNoted(testCase)
            [root, files] = testCase.makeDataset();

            % Files without a rendition in their names are of the raw image.
            for suffix = ["_roi.roi", "_values.csv"]
                movefile(files.base + suffix, erase(files.base, "_proj") + suffix);
            end

            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);
            row = app.selectedRows();

            % Never opened: Bio-Formats is not here, and only the name matters.
            raw = string(fullfile(root, "section.czi"));
            fid = fopen(raw, "w");
            fclose(fid);
            row.ProjPath = "";
            row.MidPath = "";
            row.CompositePath = "";
            row.RawPath = raw;
            app.VariantDropDown.Value = "raw";

            [channels, note] = app.readChannelProfiles(row);
            testCase.verifyEqual([channels.page], 1);
            testCase.verifySubstring(char(note), '.czi');
        end

        function calibratedProfileIsInMicrons(testCase)
            root = testCase.makeDataset();
            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);
            BrowserExportTest.setPlot(app, "first", "none", "each");

            P = app.readProfile(app.selectedRows());
            testCase.verifyEqual(P.unit, "um");
            testCase.verifySubstring(app.ProfileAxes.XLabel.String, '\mum');
        end

        function uncalibratedProfileIsInPixels(testCase)
            [root, files] = testCase.makeDataset();
            img = imread(files.base + ".tif", 1);
            BrowserExportTest.writeUncalibrated(files.base + ".tif", img);
            testCase.assertFalse(imagej_pixel_size(files.base + ".tif").isCalibrated, ...
                "The test's image came out calibrated");
            P = measure_line_profile(img, read_imagej_roi(files.base + "_roi.roi"));
            write_values_csv(files.base + "_values.csv", P.distance, P.intensity);

            app = testCase.openOn(root);
            T = testCase.exportStems(app, testCase.Stem);
            BrowserExportTest.setPlot(app, "first", "none", "each");

            label = string(app.ProfileAxes.XLabel.String);
            testCase.verifyFalse(contains(label, "\mum"), "Pixels are labelled as micrometres: " + label);
            testCase.verifySubstring(char(label), 'pixels');

            units = string(T.Profile{1}.Properties.VariableUnits);
            testCase.verifyEqual(units(1), "pixel", "The export names another unit");
        end

        function otherSpacingIsUnknownAndMixingIsNoted(testCase)
            [root, files] = testCase.makeDataset();
            P = measure_line_profile(files.base + ".tif", read_imagej_roi(files.base + "_roi.roi"));
            write_values_csv(files.base + "_values.csv", 2 * (0:P.nSamples - 1)', P.intensity);

            app = testCase.openOn(root);
            T = testCase.exportStems(app, testCase.Stem);
            BrowserExportTest.setPlot(app, "first", "none", "each");

            units = string(T.Profile{1}.Properties.VariableUnits);
            testCase.verifyEqual(units(1), "unknown", ...
                "Distances that do not fit the image were given its unit");
            testCase.verifySubstring(app.ProfileAxes.XLabel.String, 'unit unknown');

            testCase.selectStems(app, [testCase.Stem, testCase.OtherStem]);
            testCase.verifySubstring(app.ProfileAxes.XLabel.String, 'mixed units');
            testCase.verifySubstring(char(BrowserExportTest.plotNotes(app)), 'different units');

            % A percentage of each line has no unit to mix.
            app.ProfileDistanceDropDown.Value = "percent";
            app.onProfileOptionChanged();
            testCase.verifyFalse(contains(BrowserExportTest.plotNotes(app), "different units"));
        end

        function crowdedPlotSaysTheLegendIsGone(testCase)
            [root, files] = testCase.makeDataset();
            keys = ["B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M"];

            for key = keys
                BrowserExportTest.addRoi(files, key, 40);
            end

            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);
            BrowserExportTest.setPlot(app, "first", "none", "each");

            traces = findobj(app.ProfileAxes, Type = "line");
            testCase.assertNumElements(traces, 13);
            testCase.verifyEmpty(app.ProfileAxes.Legend, "Thirteen names were put in a legend");
            testCase.verifySubstring(char(BrowserExportTest.plotNotes(app)), '13 names');

            for iTrace = 1:numel(traces)
                tip = traces(iTrace).DataTipTemplate.DataTipRows(end);
                testCase.verifyEqual(string(tip.Label), "Trace");
                testCase.verifySubstring(char(tip.Value(1)), traces(iTrace).DisplayName);
            end

            testCase.selectStem(app, testCase.OtherStem);
            testCase.verifyNotEmpty(app.ProfileAxes.Legend, "One trace has no legend");
            testCase.verifyFalse(contains(BrowserExportTest.plotNotes(app), "legend"));
        end

        function axesSayChannelAndScope(testCase)
            root = testCase.makeDataset();
            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);

            BrowserExportTest.setPlot(app, "first", "range", "each");
            testCase.verifyEqual(string(app.ProfileAxes.Title.String), "Ch 1 (WFA)");
            testCase.verifyEqual(string(app.ProfileAxes.YLabel.String), ...
                "normalized intensity (0-1, each trace)");

            BrowserExportTest.setPlot(app, "first", "baseline", "all");
            testCase.verifyEqual(string(app.ProfileAxes.YLabel.String), ...
                "intensity above baseline (all traces)");

            BrowserExportTest.setPlot(app, "first", "none", "all");
            testCase.verifyEqual(string(app.ProfileAxes.YLabel.String), "intensity");
        end

        function sectionsWithoutAnRoiAreCountedApart(testCase)
            root = testCase.makeDataset();
            app = testCase.openOn(root);
            T = testCase.exportStems(app, [testCase.Stem, testCase.BareStem]);

            testCase.assertEqual(height(T), 2);
            expected = "1 ROI(s) with a profile, 1 section(s) without an ROI";
            testCase.verifySubstring(char(app.StatusLabel.Text), char(expected));
            testCase.verifySubstring(char(T.Properties.Description), char(expected));
            testCase.verifyEqual(string(app.StatusLevel), "success");
        end
    end

    methods (Access = private)
        function [root, files] = makeDataset(testCase)
            %MAKEDATASET A dataset of this test's own, not loaded yet.
            % FILES has the folder of the section STEM and the path its files
            % start with, up to and including "_proj".
            root = make_test_dataset(string(tempname));
            testCase.addTeardown(@() BrowserTestCase.dropFolder(root));

            folder = string(fullfile(root, "SUBJ-ID-2087", testCase.Stem));
            files = struct(folder = folder, base = string(fullfile(folder, testCase.Stem + "_proj")));
        end

        function app = openOn(testCase, root)
            %OPENON A browser on a dataset the test has finished changing.
            app = HistologyImageBrowser(root, ...
                metadataCSV = string(fullfile(root, "Trackers - Sections.csv")));
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(app));
            app.onResetFilters();
            app.ProfileLayoutDropDown.Value = "bottom";
            app.onLayoutOptionChanged();
        end

        function selectStems(testCase, app, stems)
            %SELECTSTEMS Select several sections, as a multiple selection does.
            index = find(ismember(string(app.View.Stem), stems));
            testCase.assertNumElements(index, numel(stems), "The view lacks a section");
            app.MaxTilesField.Value = numel(stems);
            app.CatalogTable.Selection = index(:)';    % row selections are a row vector
            app.onSelectionChanged();
        end

        function T = exportStems(testCase, app, stems)
            %EXPORTSTEMS What the export assigns for a selection of sections.
            name = testCase.VarName;
            clearName = onCleanup(@() evalin("base", "clear " + name));
            testCase.selectStems(app, stems);
            app.onExportWorkspace(name);
            testCase.assertTrue(ismember(name, string(evalin("base", "who"))), ...
                "Nothing was exported: " + string(app.StatusLabel.Text));
            T = evalin("base", name);
        end
    end

    methods (Static, Access = private)
        function mid = renameToMid(files)
            %RENAMETOMID Make the section's ROI one of its mid plane. Returns what those files start with.
            mid = replace(files.base, "_proj", "_mid");

            for suffix = ["_roi.roi", "_values.csv"]
                movefile(files.base + suffix, mid + suffix);
            end
        end

        function G = addRoi(files, key, lineLength)
            %ADDROI Give the section one more level line, and the profile under it.
            G = struct(x1 = 20, y1 = 30, x2 = 20 + lineLength, y2 = 30, strokeWidth = 5);
            write_imagej_roi(files.base + "_" + key + "_roi.roi", G);
            P = measure_line_profile(files.base + ".tif", G);
            write_values_csv(files.base + "_" + key + "_values.csv", P.distance, P.intensity);
        end

        function writeUncalibrated(path, img)
            %WRITEUNCALIBRATED A one-page TIFF with no resolution tags, which IMWRITE always adds.
            t = Tiff(char(path), "w");
            closeFile = onCleanup(@() close(t));
            t.setTag(struct( ...
                "ImageLength", size(img, 1), ...
                "ImageWidth", size(img, 2), ...
                "Photometric", Tiff.Photometric.MinIsBlack, ...
                "BitsPerSample", 16, ...
                "SamplesPerPixel", 1, ...
                "PlanarConfiguration", Tiff.PlanarConfiguration.Chunky, ...
                "Compression", Tiff.Compression.None));
            t.write(img);
        end

        function setPlot(app, channels, norm, scope)
            %SETPLOT Choose the profile options the way the dropdowns do.
            app.ProfileChannelsDropDown.Value = channels;
            app.ProfileNormDropDown.Value = norm;
            app.ProfileDistanceDropDown.Value = "none";
            app.ProfileScopeDropDown.Value = scope;
            app.onProfileOptionChanged();
        end

        function text = plotNotes(app)
            %PLOTNOTES Everything written on the profile axes, as one string.
            text = "";

            for note = reshape(findobj(app.ProfileAxes, Type = "text"), 1, [])
                text = text + " " + join(reshape(string(note.String), 1, []), " ");
            end
        end

        function names = fileNames(paths)
            %FILENAMES The paths' last parts, so the temporary folder's spelling does not matter.
            [~, base, ext] = fileparts(paths);
            names = base + ext;
        end
    end
end
