classdef BrowserExportFileTest < BrowserTestCase
    %BROWSEREXPORTFILETEST The profiles written to CSV files, and the menu items that reach them.
    %   The files are read back as text and turned into numbers one by one, so
    %   a digit lost on the way out shows. The export is handed a file name,
    %   which is what keeps it from asking for one. A menu item that would ask
    %   is run with nothing selected.
    %
    %   See also BROWSERTESTCASE, PROFILESLONGTABLETEST, BROWSEREXPORTTEST.

    properties (Constant)
        % Two-channel sections with one measured line each, and one with no line.
        Stem = "SUBJ-ID-2087IHC_ECM31C260702S2_3A_L_WFA-PV_Z3_260714_1"
        OtherStem = "SUBJ-ID-2087IHC_ECM31C260702S2_4C_L_NeuN-DAPI_Z2_260714_3"
        BareStem = "SUBJ-ID-2087IHC_ECM31C260702S2_4C_R_NeuN-DAPI_Z2_260714_4"
    end

    methods (Test)
        function theFilesReadBackToTheSameNumbers(testCase)
            [root, files] = testCase.makeDataset();
            testCase.addMarkedRoi(files, "B");
            write_imagej_roi(files.base + "_C_roi.roi", ...
                struct(x1 = 20, y1 = 40, x2 = 60, y2 = 40, strokeWidth = 5));   % never measured

            app = testCase.openOn(root);
            testCase.selectStems(app, [testCase.Stem, testCase.OtherStem, testCase.BareStem]);
            T = app.exportTable(app.selectedRows());
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "numbers.csv"));

            rois = BrowserExportFileTest.readText(fullfile(out, "numbers_rois.csv"));
            profiles = BrowserExportFileTest.readText(fullfile(out, "numbers_profiles.csv"));

            % -- One row per exported row, every column that is one value --
            isNested = varfun(@iscell, T, OutputFormat = "uniform");
            names = string(T.Properties.VariableNames(~isNested));
            testCase.assertEqual(string(rois.Properties.VariableNames), names);
            testCase.assertEqual(height(rois), height(T));

            for name = names
                values = T.(name);

                if isnumeric(values) || islogical(values)
                    testCase.verifyTrue(isequaln(double(rois.(name)), double(values)), ...
                        name + " does not read back to the exported numbers");
                else
                    testCase.verifyEqual(rois.(name), string(values), name + " changed");
                end
            end

            % -- One row per sample of every channel --
            testCase.assertEqual(height(profiles), sum(T.NSamples .* T.NChannels), ...
                "The file does not hold every sample once");
            S = vertcat(T.ChannelProfiles{:});
            testCase.assertTrue(any(double(compose("%.15g", S.Intensity)) ~= S.Intensity), ...
                "Fifteen digits hold every intensity here, so the test shows nothing");
            testCase.verifyTrue(isequal(double(profiles.Intensity), S.Intensity), ...
                "The intensities do not read back to the same doubles");
            testCase.verifyTrue(isequal(double(profiles.Distance), S.Distance), ...
                "The distances do not read back to the same doubles");
            testCase.verifyEqual(double(profiles.Channel), S.Channel);
            testCase.verifyEqual(unique(profiles.ChannelName(profiles.Stem == testCase.Stem)), ...
                ["Ch 1 (WFA)"; "Ch 2 (PV)"], "A channel is missing or not named");
            testCase.verifyEqual(unique(profiles.DistanceUnit), "um");

            isB = profiles.ROIKey == "B";
            mark = T.SurfaceDistance(T.ROIKey == "B");
            testCase.assertTrue(isfinite(mark) && any(isB), "The marked ROI is not in the export");
            testCase.verifyTrue(isequal(double(profiles.DistanceFromSurface(isB)), ...
                double(profiles.Distance(isB)) - mark), "The distance from the surface is another");
            testCase.verifyTrue(all(isnan(double(profiles.DistanceFromSurface(~isB)))), ...
                "An unmarked line was given a distance from the surface");

            % -- An ROI, and a section, with nothing measured --
            testCase.verifyEqual(sum(rois.ROIKey == "C"), 1, "The unmeasured ROI has no row");
            testCase.verifyFalse(any(profiles.ROIKey == "C"), "The unmeasured ROI has samples");
            testCase.verifyTrue(any(rois.Stem == testCase.BareStem));
            testCase.verifyFalse(any(profiles.Stem == testCase.BareStem));

            testCase.verifyEqual(string(app.StatusLevel), "success", string(app.StatusLabel.Text));
            testCase.verifySubstring(char(app.StatusLabel.Text), 'numbers_rois.csv');
            testCase.verifySubstring(char(app.StatusLabel.Text), 'numbers_profiles.csv');
        end

        function textWithACommaIsQuoted(testCase)
            app = testCase.openOn(testCase.makeDataset());
            app.View.Notes(app.View.Stem == testCase.Stem) = "torn, ""usable""";
            testCase.selectStems(app, testCase.Stem);
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "notes.csv"));

            text = fileread(fullfile(out, "notes_rois.csv"));
            testCase.verifySubstring(text, ',"torn, ""usable""",');
        end

        function namingAFileOfAnEarlierExportReplacesIt(testCase)
            app = testCase.openOn(testCase.makeDataset());
            testCase.selectStems(app, testCase.Stem);
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "again.csv"));
            app.onExportProfiles(fullfile(out, "again_profiles.csv"), "all");

            written = dir(fullfile(out, "*.csv"));
            testCase.verifyEqual(sort(string({written.name})), ...
                ["again_columns.csv", "again_profiles.csv", "again_rois.csv"]);
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'replaced');

            rois = BrowserExportFileTest.readText(fullfile(out, "again_rois.csv"));
            testCase.verifyEqual(sort(unique(rois.Stem)), sort(unique(app.Catalog.Stem)), ...
                "Exporting all did not cover the catalog");
        end

        function aMissingChannelEndsInAWarning(testCase)
            [root, files] = testCase.makeDataset();
            delete(files.base + "_roi.roi");
            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "alone.csv"));

            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), '1 ROI(s) have channel 1 only');
            profiles = BrowserExportFileTest.readText(fullfile(out, "alone_profiles.csv"));
            testCase.verifyTrue(all(profiles.ChannelNote ~= ""), "The samples do not say what is missing");
        end

        function anUnsavedLineIsExportedAndSaidToBe(testCase)
            testCase.requireRoiEditing();
            app = testCase.openOn(testCase.makeDataset());
            testCase.selectStems(app, testCase.Stem);
            app.EditRoiButton.Value = true;
            app.onToggleEditRoi();
            G = app.RoiEditGeom;
            app.onRoiEditChanged([G.x1, G.y1 + 5; G.x2, G.y2], true);
            testCase.assertTrue(app.RoiEditDirty, "Moving the line did not mark the edit unsaved");

            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "unsaved.csv"));

            rois = BrowserExportFileTest.readText(fullfile(out, "unsaved_rois.csv"));
            profiles = BrowserExportFileTest.readText(fullfile(out, "unsaved_profiles.csv"));
            testCase.verifyEqual(rois.RoiState, "dirty");
            testCase.verifyEqual(double(rois.RoiY1), G.y1 + 5, "The line on disk was exported");
            testCase.verifyEqual(unique(profiles.RoiState), "dirty");
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), '1 ROI(s) are not saved yet');

            rec = testCase.onlyRecord(out);
            testCase.verifyEqual(string(rec.parameters.UnsavedRois), testCase.Stem + " A");
        end

        function theRecordNamesTheFilesReadAndWritten(testCase)
            fallback = histdb_test_fallback();
            testCase.addTeardown(@() delete(fallback));
            [root, files] = testCase.makeDataset();
            testCase.addMarkedRoi(files, "B");
            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "kept.csv"));

            rec = testCase.onlyRecord(out);
            testCase.verifyEqual(string(rec.pipeline_name), "histology_analysis/browser_export_csv");
            testCase.verifyEqual(string(rec.status), "succeeded");
            testCase.verifyEqual(string(rec.subject_id), "SUBJ-ID-2087");
            testCase.verifyEqual(BrowserExportFileTest.fileNames({rec.outputs.path}), ...
                ["kept_columns.csv"; "kept_profiles.csv"; "kept_rois.csv"]);
            testCase.verifyEqual(BrowserExportFileTest.fileNames({rec.inputs.path}), ...
                sort(testCase.Stem + ["_proj_values.csv"; "_proj_B_values.csv"; "_proj_roi.roi"; ...
                "_proj_B_roi.roi"; "_proj_B_roi_surface.json"; "_proj.tif"]));

            isImage = string({rec.inputs.kind}) == "projection_image";
            hashes = string({rec.inputs.sha256});
            testCase.verifyEqual(sum(isImage), 1);
            testCase.verifyEqual(hashes(isImage), "", "The image was hashed");
            testCase.verifyTrue(all(strlength(hashes(~isImage)) == 64), "A file has no SHA-256");
        end

        function theExportGoesToTheOutboxOfTheLabDatabase(testCase)
            testCase.assumeTrue(histdb.available(), "The lab database client is not here");
            fallback = histdb_test_fallback();
            testCase.addTeardown(@() delete(fallback));
            [~, restore, top] = histdb_test_client();
            testCase.addTeardown(@() BrowserExportFileTest.releaseClient(restore, top));

            % The dataset is on the storage root too, as the lab's is.
            app = testCase.openOn(make_test_dataset(string(fullfile(top, "data"))));
            testCase.selectStems(app, testCase.Stem);
            app.onExportProfiles(fullfile(top, "sent.csv"));

            rec = testCase.onlyRecord(top);
            testCase.verifyEqual(string(rec.db_username), "jdoe");
            testCase.verifyNotEqual(labclient.Outbox.stateOf(string(rec.run_id)), "", ...
                "The export is not in the outbox");
        end

        function theTableRemembersItsFilesAsTheyWereRead(testCase)
            [root, files] = testCase.makeDataset();
            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            T = app.exportTable(app.selectedRows());

            % Rewritten between the export and the save.
            write_values_csv(files.base + "_values.csv", (0:9)', (1:10)');
            out = testCase.newFolder();
            histdb.saveTracked(fullfile(out, "t.mat"), "histology", T);

            rec = testCase.onlyRecord(out);
            [~, names, ext] = fileparts(string({rec.inputs.path}));
            changed = [rec.inputs.changed_since_read];
            testCase.verifyEqual(names(changed) + ext(changed), testCase.Stem + "_proj_values.csv", ...
                "The record does not say which file changed after it was read");
        end

        function theMenusReachTheActions(testCase)
            [root, files] = testCase.makeDataset();
            testCase.addMarkedRoi(files, "B");
            app = testCase.openOn(root);

            % -- Next ROI moves on, and round again --
            testCase.selectStems(app, testCase.Stem);
            testCase.assertEqual(string(app.RoiSelectDropDown.Value), "A");
            next = testCase.menuItem(app.DisplayMenu, "Next ROI", "nextRoi");
            next.MenuSelectedFcn(next, []);
            testCase.verifyEqual(string(app.RoiSelectDropDown.Value), "B");
            next.MenuSelectedFcn(next, []);
            testCase.verifyEqual(string(app.RoiSelectDropDown.Value), "A");

            % -- Marking needs the sheet, and says so --
            mark = testCase.menuItem(app.DatasetMenu, "Mark Selection Measured / Clear Mark", ...
                "toggleMeasured");
            mark.MenuSelectedFcn(mark, []);
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Google Sheet');

            % -- These ask for a name or a program, so nothing is selected --
            app.CatalogTable.Selection = [];
            app.onSelectionChanged();

            items = [ ...
                testCase.menuItem(app.DisplayMenu, "Export Data...", "exportWorkspace"), ...
                testCase.menuItem(app.DatasetMenu, "Export Profiles to File...", "exportProfiles")];

            for item = items
                app.setStatus("before");
                item.MenuSelectedFcn(item, []);
                testCase.verifySubstring(char(app.StatusLabel.Text), ...
                    'Select at least one section to export', item.Text);
            end

            app.setStatus("before");
            fiji = testCase.menuItem(app.DisplayMenu, "Open in Fiji", "openInFiji");
            fiji.MenuSelectedFcn(fiji, []);
            testCase.verifyEqual(string(app.StatusLevel), "warning", "Open in Fiji did nothing");

            app.setStatus("before");
            testCase.pressKey(app, "x", ["control", "shift"]);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Select at least one section to export');

            app.Catalog = app.Catalog([], :);
            everything = testCase.menuItem(app.DatasetMenu, "Export All Profiles to File...", "");
            everything.MenuSelectedFcn(everything, []);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'No dataset is loaded');
        end

        function aProjectionExportedAgainIsMeasuredAgain(testCase)
            [root, files] = testCase.makeDataset();
            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);
            row = app.selectedRows();

            before = app.readChannelProfiles(row);
            testCase.assertEqual([before.page], [1, 2]);
            testCase.assertGreaterThan(max(abs(before(2).intensity - 1000)), 1, ...
                "The fixture's second channel is already what the test writes");

            % The second page of the new projection is flat, uncompressed and so
            % of another size than the first export.
            path = files.base + ".tif";
            first = imread(path, 1);
            imwrite(first, path, "tif", Compression = "none");
            imwrite(repmat(uint16(1000), size(first)), path, "tif", ...
                WriteMode = "append", Compression = "none");

            after = app.readChannelProfiles(row);
            testCase.assertEqual([after.page], [1, 2]);
            testCase.verifyEqual(after(2).intensity, repmat(1000, numel(after(2).intensity), 1), ...
                "Channel 2 is still the old projection's", AbsTol = 1e-9);
            testCase.verifyEqual(after(1).intensity, before(1).intensity, ...
                "Channel 1 is the values file's and should not have changed");
        end

        function aTraceThatIsNotScaledIsNoted(testCase)
            [root, files] = testCase.makeDataset();
            P = measure_line_profile(files.base + ".tif", read_imagej_roi(files.base + "_roi.roi"));
            write_values_csv(files.base + "_values.csv", P.distance, zeros(P.nSamples, 1));

            app = testCase.openOn(root);
            testCase.selectStem(app, testCase.Stem);
            BrowserExportFileTest.setPlot(app, "max", "each");
            testCase.verifySubstring(char(BrowserExportFileTest.plotNotes(app)), ...
                '1 trace(s) not scaled: no positive maximum or mean');

            BrowserExportFileTest.setPlot(app, "none", "each");
            testCase.verifyFalse(contains(BrowserExportFileTest.plotNotes(app), "not scaled"));
        end

        function channelOneAlonePoolsStainByStain(testCase)
            app = testCase.openOn(testCase.makeDataset());
            testCase.selectStems(app, [testCase.Stem, testCase.OtherStem]);

            BrowserExportFileTest.setPlot(app, "none", "all");
            raw = BrowserExportFileTest.peaks(app);
            testCase.assertNumElements(raw, 2);
            testCase.assertGreaterThan(abs(diff(raw)), 1, "The two sections are equally bright");

            % WFA and NeuN: each is the brightest of its own stain.
            BrowserExportFileTest.setPlot(app, "max", "all");
            testCase.verifyEqual(BrowserExportFileTest.peaks(app), [100, 100], ...
                "One stain was scaled by the other", AbsTol = 1e-9);
            testCase.verifyEqual(string(app.ProfileAxes.Title.String), "Ch 1 (WFA) / Ch 1 (NeuN)");
        end
    end

    methods (Access = private)
        function [root, files] = makeDataset(testCase)
            %MAKEDATASET A dataset of this test's own, not loaded yet.
            % FILES has the path the files of the section STEM start with, up
            % to and including "_proj".
            root = make_test_dataset(string(tempname));
            testCase.addTeardown(@() BrowserTestCase.dropFolder(root));

            folder = string(fullfile(root, "SUBJ-ID-2087", testCase.Stem));
            files = struct(base = string(fullfile(folder, testCase.Stem + "_proj")));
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

        function folder = newFolder(testCase)
            %NEWFOLDER An empty folder that goes when the test ends.
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() BrowserTestCase.dropFolder(folder));
        end

        function selectStems(testCase, app, stems)
            %SELECTSTEMS Select several sections, as a multiple selection does.
            index = find(ismember(string(app.View.Stem), stems));
            testCase.assertNumElements(index, numel(stems), "The view lacks a section");
            app.MaxTilesField.Value = numel(stems);
            app.CatalogTable.Selection = index(:)';    % row selections are a row vector
            app.onSelectionChanged();
        end

        function rec = onlyRecord(testCase, folder)
            %ONLYRECORD The one provenance record beside the files in a folder.
            d = dir(fullfile(folder, ".provenance", "*.json"));
            testCase.assertNumElements(d, 1, "Expected one provenance record in " + folder);
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
        end

        function item = menuItem(testCase, menu, text, action)
            %MENUITEM The item of a menu with this label, naming the key of its action.
            wanted = text + HistologyImageBrowser.shortcutHint(action);
            items = findall(menu, Type = "uimenu");
            item = items(string({items.Text}) == wanted);
            testCase.assertNumElements(item, 1, "No one menu item is called " + wanted);
        end

        function addMarkedRoi(~, files, key)
            %ADDMARKEDROI Give the section one more level line, measured, with its surface marked.
            G = struct(x1 = 20, y1 = 30, x2 = 60, y2 = 30, strokeWidth = 5, surface = 10);
            roiPath = files.base + "_" + key + "_roi.roi";
            write_imagej_roi(roiPath, G);
            write_surface_mark(surface_mark_path(roiPath), G);
            P = measure_line_profile(files.base + ".tif", G);
            write_values_csv(files.base + "_" + key + "_values.csv", P.distance, P.intensity);
        end
    end

    methods (Static, Access = private)
        function T = readText(file)
            %READTEXT A CSV file as strings. No value of the fixture holds a comma.
            lines = readlines(file, EmptyLineRule = "skip");
            cells = split(lines(:), ",");
            T = array2table(cells(2:end, :), VariableNames = cells(1, :));
        end

        function names = fileNames(paths)
            %FILENAMES The paths' last parts in order, so the folder's spelling does not matter.
            [~, base, ext] = fileparts(reshape(string(paths), [], 1));
            names = sort(base + ext);
        end

        function setPlot(app, norm, scope)
            %SETPLOT Channel 1 of every line, under one normalization.
            app.ProfileChannelsDropDown.Value = "first";
            app.ProfileNormDropDown.Value = norm;
            app.ProfileDistanceDropDown.Value = "none";
            app.ProfileScopeDropDown.Value = scope;
            app.onProfileOptionChanged();
        end

        function values = peaks(app)
            %PEAKS The highest point of each trace on the plot.
            traces = reshape(findobj(app.ProfileAxes, Type = "line"), 1, []);
            values = arrayfun(@(h) max(h.YData), traces);
        end

        function text = plotNotes(app)
            %PLOTNOTES Everything written on the profile axes, as one string.
            text = "";

            for note = reshape(findobj(app.ProfileAxes, Type = "text"), 1, [])
                text = text + " " + join(reshape(string(note.String), 1, []), " ");
            end
        end

        function releaseClient(restore, top)
            %RELEASECLIENT Put the lab database client back, last set up first.
            for k = numel(restore):-1:1
                restore{k} = [];
            end

            BrowserTestCase.dropFolder(top);
        end
    end
end
