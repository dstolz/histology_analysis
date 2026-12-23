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

        function theTableSaysWhatKindEachOfItsFilesIs(testCase)
            [root, files] = testCase.makeDataset();
            testCase.addMarkedRoi(files, "B");
            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            T = app.exportTable(app.selectedRows());

            F = T.Properties.UserData.InputSnapshot;
            isImage = endsWith(string({F.path}), ".tif");
            kinds = repmat("histology_section_files", 1, 6);
            kinds(isImage) = "projection_image";
            testCase.assertNumElements(F, 6);
            testCase.assertEqual(sum(isImage), 1);
            testCase.verifyEqual(string({F.kind}), kinds, "A fingerprint was taken without its kind");
            testCase.verifyEqual(string({F.sha256}) == "", isImage, "Only the image goes unhashed");

            % The values files are described as they were at load, kinds and all.
            [isAsRead, atLoad] = app.valuesFileIsAsRead(app.roiEntry(app.selectedRows(), "A").valuesPath);
            testCase.assertTrue(isAsRead);
            isValues = string({F.path}) == atLoad.path;
            testCase.assertEqual(sum(isValues), 1);
            testCase.verifyEqual(F(isValues).sha256, atLoad.sha256);

            [paths, given] = histdb.tableInputs(T);
            testCase.verifyEqual(paths, reshape(string({F.path}), [], 1));
            testCase.verifyEqual(given, kinds(:));
        end

        function aLineMeasuredAgainInFijiIsReadWithItsOwnValues(testCase)
            [root, files] = testCase.makeDataset();
            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            before = app.readProfile(app.selectedRows());
            testCase.assertEqual(before.source, "combine_values_csv");

            % Fiji writes the line and its values; the dataset is not loaded again.
            G = struct(x1 = 20, y1 = 30, x2 = 60, y2 = 30, strokeWidth = 5);
            write_imagej_roi(files.base + "_roi.roi", G);
            P = measure_line_profile(files.base + ".tif", G);
            other = measure_line_profile(files.base + ".tif", G, page = 2);
            write_values_csv(files.base + "_values.csv", P.distance, P.intensity);
            testCase.assertNotEqual(numel(before.intensity), 41, "The new line has the old one's length");

            T = app.exportTable(app.selectedRows());
            testCase.verifyEqual([T.RoiY1, T.NSamples], [30 41], "The samples are of the old line");
            testCase.verifyEqual(T.Profile{1}.Intensity, P.intensity, ...
                "Channel 1 is not the new values file's", RelTol = 1e-5);

            S = T.ChannelProfiles{1};
            testCase.verifyEqual(S.Intensity(S.Channel == 2), other.intensity, ...
                "Channel 2 is not of the line channel 1 is of", RelTol = 1e-9);
            testCase.verifyEqual(T.ChannelNote, "");

            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "fiji.csv"));
            input = BrowserExportFileTest.inputNamed(testCase.onlyRecord(out), "_proj_values.csv");
            now = histdb.fingerprint(files.base + "_values.csv");
            testCase.verifyEqual(string(input.sha256), now.sha256, "The record names other bytes");
            testCase.verifyFalse(input.changed_since_read);

            delete(files.base + "_values.csv");
            gone = app.readProfile(app.selectedRows());
            testCase.verifyFalse(gone.hasData, "A profile was shown for a file that is gone");
        end

        function theRecordNamesTheBytesReadAtLoad(testCase)
            [root, files] = testCase.makeDataset();
            valuesPath = files.base + "_values.csv";
            moment = 1000 * floor(java.lang.System.currentTimeMillis() / 1000) - 3600000;
            BrowserExportFileTest.setTime(valuesPath, moment);
            BrowserExportFileTest.setTime(files.base + "_roi.roi", moment);    % not newer than its values
            atLoad = histdb.fingerprint(valuesPath);
            testCase.assertEqual(strlength(atLoad.sha256), 64);

            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            before = app.readProfile(app.selectedRows());

            % Another digit in a file of the same size and time: the browser
            % still has the samples it read, and only the bytes tell.
            key = HistologyImageBrowser.measureKey(valuesPath);
            bytes = BrowserTestCase.readBytes(valuesPath);
            last = find(bytes >= uint8('0') & bytes <= uint8('9'), 1, "last");
            bytes(last) = uint8('1') + uint8(bytes(last) == uint8('1'));
            BrowserExportFileTest.writeBytes(valuesPath, bytes);
            BrowserExportFileTest.setTime(valuesPath, moment);
            testCase.assertEqual(HistologyImageBrowser.measureKey(valuesPath), key);
            testCase.assertNotEqual(histdb.fingerprint(valuesPath).sha256, atLoad.sha256);

            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "loaded.csv"));
            profiles = BrowserExportFileTest.readText(fullfile(out, "loaded_profiles.csv"));
            testCase.verifyEqual(double(profiles.Intensity(profiles.Channel == "1")), before.intensity);

            input = BrowserExportFileTest.inputNamed(testCase.onlyRecord(out), "_proj_values.csv");
            testCase.verifyEqual(string(input.sha256), atLoad.sha256, ...
                "The record does not name the bytes the numbers came from");
            testCase.verifyTrue(input.changed_since_read);
        end

        function aSaveAndItsUndoKeepSamplesAndFileTogether(testCase)
            [root, files] = testCase.makeDataset();
            app = testCase.openOn(root);
            testCase.selectStems(app, testCase.Stem);
            valuesPath = app.roiEntry(app.selectedRows(), "A").valuesPath;
            original = BrowserTestCase.readBytes(valuesPath);
            [isAsRead, atLoad] = app.valuesFileIsAsRead(valuesPath);
            testCase.assertTrue(isAsRead);

            write_values_csv(files.base + "_values.csv", (0:9)', (1:10)');
            testCase.verifyFalse(app.valuesFileIsAsRead(valuesPath), "A rewritten file passed as the loaded one");
            app.rememberValuesFile(valuesPath);
            testCase.verifyTrue(app.valuesFileIsAsRead(valuesPath));

            BrowserExportFileTest.writeBytes(valuesPath, original);
            app.rememberValuesFile(valuesPath, Restored = true);
            [isAsRead, now] = app.valuesFileIsAsRead(valuesPath);
            testCase.verifyTrue(isAsRead, "The file put back was not taken for the loaded one");
            testCase.verifyEqual(now.sha256, atLoad.sha256);

            % What is put back is not what was loaded: its samples are not known.
            write_values_csv(files.base + "_values.csv", (0:9)', (1:10)');
            app.rememberValuesFile(valuesPath);
            write_values_csv(files.base + "_values.csv", (0:4)', (1:5)');
            app.rememberValuesFile(valuesPath, Restored = true);
            testCase.verifyFalse(app.valuesFileIsAsRead(valuesPath));
            testCase.verifyEqual(app.readProfile(app.selectedRows()).intensity, (1:5)');
        end

        function theSectionsRemarksAreInBothFiles(testCase)
            app = testCase.openOn(testCase.makeDataset());
            isRow = app.View.Stem == testCase.Stem;
            app.View.AtlasPlate(isRow) = NaN;
            app.View.AtlasPlateText(isRow) = "28-29";
            app.View.TrackerMatch(isRow) = "prefix";
            app.View.TrackerShare(isRow) = 3;
            app.View.PairingNote(isRow) = "ROI B: left out";
            testCase.selectStems(app, testCase.Stem);
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "remarks.csv"));
            columns = fileread(fullfile(out, "remarks_columns.csv"));

            for file = ["rois", "profiles"]
                T = BrowserExportFileTest.readText(fullfile(out, "remarks_" + file + ".csv"));
                testCase.verifyEqual(unique(T.AtlasPlate), "NaN", file);
                testCase.verifyEqual(unique(T.AtlasPlateText), "28-29", file);
                testCase.verifyEqual(unique(T.TrackerMatch), "prefix", file);
                testCase.verifyEqual(unique(T.TrackerShare), "3", file);
                testCase.verifyEqual(unique(T.PairingNote), "ROI B: left out", file);
                testCase.verifyEqual(unique(T.SurfaceNote), "", file);

                for name = ["AtlasPlateText", "TrackerMatch", "TrackerShare", "PairingNote", "SurfaceNote"]
                    testCase.verifyNotEmpty(regexp(columns, file + "," + name + ",,""?\w", "once"), ...
                        name + " of the " + file + " file has no meaning");
                end
            end
        end

        function aFailedMovePutsTheEarlierFilesBack(testCase)
            folder = testCase.newFolder();
            targets = fullfile(folder, ["x_rois.csv"; "x_profiles.csv"; "x_columns.csv"]);
            finished = targets + ".new";

            % The third new file cannot be put in place; then the third earlier
            % one cannot be moved aside.
            for blocked = [finished(3), targets(3)]
                for iFile = 1:3
                    BrowserExportFileTest.writeBytes(targets(iFile), [uint8('earlier'), uint8(iFile)]);
                    BrowserExportFileTest.writeBytes(finished(iFile), uint8(iFile));
                end

                before = BrowserExportFileTest.contents(targets);
                testCase.verifyError(@() replace_export_files(targets, finished, moveFcn = ...
                    @(varargin) BrowserExportFileTest.moveUnless(blocked, varargin{:})), ...
                    "replace_export_files:CannotReplace");
                testCase.verifyEqual(BrowserExportFileTest.contents(targets), before, ...
                    "The earlier export is not as it was");
                testCase.verifyEqual(numel(dir(fullfile(folder, "*.earlier"))), 0, "A file was left aside");
            end

            for iFile = 1:3
                BrowserExportFileTest.writeBytes(finished(iFile), uint8(iFile));
            end

            replace_export_files(targets, finished);
            testCase.verifyEqual(arrayfun(@(f) double(BrowserTestCase.readBytes(f)), targets), [1; 2; 3]);
            left = dir(folder);
            testCase.verifyEqual(sum(~[left.isdir]), 3, "The earlier files were left behind");
        end

        function anExportThatFailsSaysTheEarlierOneIsThere(testCase)
            app = testCase.openOn(testCase.makeDataset());
            testCase.selectStems(app, testCase.Stem);
            out = testCase.newFolder();
            app.onExportProfiles(fullfile(out, "x.csv"));
            files = fullfile(out, ["x_rois.csv"; "x_profiles.csv"]);
            before = BrowserExportFileTest.contents(files);

            % A folder in the third file's place, and another selection.
            delete(fullfile(out, "x_columns.csv"));
            mkdir(fullfile(out, "x_columns.csv"));
            testCase.selectStems(app, testCase.OtherStem);
            app.onExportProfiles(fullfile(out, "x.csv"));

            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'The earlier export of that name is as it was');
            testCase.verifyEqual(BrowserExportFileTest.contents(files), before, ...
                "The earlier files were replaced");
            testCase.verifyEqual(numel(dir(fullfile(out, "*.csv"))), 3, "Temporary files were left behind");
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

        function input = inputNamed(rec, ending)
            %INPUTNAMED The one input of a record whose path ends like this.
            isIt = endsWith(string({rec.inputs.path}), ending);
            assert(sum(isIt) == 1, "%d inputs end in %s", sum(isIt), ending);
            input = rec.inputs(isIt);
        end

        function setTime(file, milliseconds)
            %SETTIME Give a file a modification time, in ms since 1970.
            handle = java.io.File(char(file));
            assert(handle.setLastModified(milliseconds), "The time of %s could not be set", file);
        end

        function bytes = contents(files)
            %CONTENTS The exact bytes of each file, one cell each.
            bytes = arrayfun(@(f) BrowserTestCase.readBytes(f), files, UniformOutput = false);
        end

        function writeBytes(file, bytes)
            %WRITEBYTES Make a file of exactly these bytes.
            fid = fopen(file, "w");
            assert(fid >= 0, "Could not open %s", file);
            closeFile = onCleanup(@() fclose(fid));
            fwrite(fid, bytes, "uint8");
        end

        function [ok, message] = moveUnless(blocked, source, destination, mode)
            %MOVEUNLESS Move a file as MOVEFILE does, but for one that will not go.
            ok = false;
            message = 'blocked by the test';

            if string(source) ~= blocked
                [ok, message] = movefile(source, destination, mode);
            end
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
