classdef BrowserRoiSaveTest < BrowserTestCase
    %BROWSERROISAVETEST What an ROI edit writes, and what it must leave alone.
    %   Edits are made through the callbacks the mouse would have run. Each test
    %   has its own dataset, so it can compare the bytes on disk.
    %
    %   See also ROIFILESTEST, WRITE_ROI_SET.

    properties
        Asked string = strings(0, 1)    % Questions CONFIRM put to the test.
    end

    methods (TestMethodSetup)
        function needTheToolbox(testCase)
            testCase.requireRoiEditing();
            testCase.Asked = strings(0, 1);
        end
    end

    methods (Test)
        function lookingAndSavingWritesNothing(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);

            testCase.edit(app);
            app.onSaveRoiEdits();

            testCase.verifyEqual(testCase.contents(s), before, "an unchanged save wrote a file");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Nothing changed');
            testCase.verifyFalse(isfolder(fullfile(s.folder, ".roi_backup")));
            testCase.verifyEmpty(testCase.Asked);
        end

        function aMissingProfileIsStillMade(testCase)
            [app, s] = testCase.openMeasured();
            delete(s.valuesPath);

            testCase.answerWith(app, "Save");   % the file went away before the edit opened
            testCase.edit(app);
            app.onSaveRoiEdits();

            testCase.verifyTrue(isfile(s.valuesPath), "an ROI without a profile did not get one");
            testCase.verifyEmpty(testCase.Asked);
        end

        function aMovedLineIsWrittenWhole(testCase)
            [app, s, rootPath] = testCase.openMeasured();
            before = testCase.contents(s);

            testCase.edit(app);
            G = testCase.moveEnd(app);
            app.onSaveRoiEdits();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            R = read_imagej_roi(s.roiPath);
            testCase.verifyEqual([R.x1 R.y1 R.x2 R.y2 R.strokeWidth], ...
                [G.x1 G.y1 G.x2 G.y2 24], "the .roi is not the line that was dragged");

            P = measure_line_profile(s.projPath, G);
            T = readtable(s.valuesPath);
            testCase.verifyEqual(T.distance_pixel_index, P.distance, "AbsTol", 6e-5);
            testCase.verifyEqual(T.intensity, P.intensity, "RelTol", 1e-6, ...
                "the values are not the projection's under that line");

            testCase.verifySubstring(char(app.StatusLabel.Text), 'band 24 px');
            testCase.verifySubstring(char(app.StatusLabel.Text), '_proj.tif');

            % What was there is beside the files, under one time.
            [copies, stamps] = testCase.backups(s);
            testCase.assertNumElements(copies, 2);
            testCase.verifyNumElements(unique(stamps), 1);
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "_roi.roi."))), before{1});
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "values.csv."))), before{2});

            % And nothing that reads the folder takes it for data.
            C = build_histology_image_catalog(rootPath);
            row = C(C.Stem == s.stem, :);
            testCase.verifyEqual(row.NRois, 1, "a backup was listed as an ROI");
            testCase.verifyEqual(row.NProfiles, 1, "a backup was listed as a profile");
            testCase.verifyEqual(numel(unique(C.Stem)), height(app.Catalog), "a backup made a section");
            S = combine_values_csv(rootPath);
            testCase.verifyFalse(any(contains(string(S.combined.SourceFilePath), ".roi_backup")));
        end

        function aFailedSaveLeavesEveryFile(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s, 0);
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.assertTrue(isfinite(app.RoiEditGeom.surface), "the mark was not read");
            testCase.moveEnd(app);

            % A folder where the temporary values file has to go.
            blocker = s.valuesPath + ".partial";
            mkdir(blocker);
            app.onSaveRoiEdits();

            testCase.verifyEqual(testCase.contents(s), before, "a failed save changed a file");
            testCase.verifyTrue(app.RoiEditDirty, "a failed save was reported as saved");
            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifyFalse(isfile(s.roiPath + ".partial"), "a temporary file stayed");

            rmdir(blocker);
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, "the edit could not be saved afterwards");
            testCase.verifyEmpty(testCase.Asked, "the failed save counted as a change on disk");
        end

        function aProfileWithoutALineIsNotReplacedByLooking(testCase)
            [app, s] = testCase.openWithProfileOnly();
            before = testCase.readBytes(s.valuesPath);

            app.EditRoiButton.Value = true;
            app.onToggleEditRoi("S1");
            testCase.assertEqual(app.RoiEditKey, "S1");

            testCase.verifyTrue(app.RoiEditDirty, "the made-up line reads as one on disk");
            testCase.verifyFalse(app.RoiEditCreated, "the made-up line would be saved as it is drawn");
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            app.exitRoiEdit(false);

            testCase.verifyEqual(testCase.readBytes(s.valuesPath), before, "looking replaced the profile");
            testCase.verifyFalse(isfile(s.roiPath), "looking wrote a .roi");
        end

        function aProfileWithoutALineIsReplacedOnlyWhenConfirmed(testCase)
            [app, s] = testCase.openWithProfileOnly();
            before = testCase.readBytes(s.valuesPath);

            app.EditRoiButton.Value = true;
            app.onToggleEditRoi("S1");
            testCase.verifyTrue(app.applyDrawnLine(s.stem, "S1", [30 50; 90 50], 10));
            testCase.verifyTrue(app.RoiEditDirty, "a line drawn over a profile was saved at once");
            testCase.verifyEqual(testCase.readBytes(s.valuesPath), before);

            testCase.answerWith(app, "Cancel");
            app.onSaveRoiEdits();
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), '_proj_S1values.csv');
            testCase.verifyEqual(testCase.readBytes(s.valuesPath), before, "Cancel did not cancel");
            testCase.verifyFalse(isfile(s.roiPath));
            testCase.verifyTrue(app.RoiEditDirty);

            testCase.answerWith(app, "Save");
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyTrue(isfile(s.roiPath));
            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 1);
            testCase.verifyEqual(testCase.readBytes(copies), before);
        end

        function aRoiThatIsNotALineIsKept(testCase)
            [app, s] = testCase.openMeasured();
            bytes = testCase.readBytes(s.roiPath);
            bytes(7) = 5;       % a polyline
            testCase.writeBytes(s.roiPath, bytes);
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.verifyTrue(app.RoiEditDirty && ~app.RoiEditCreated);
            app.exitRoiEdit(false);

            testCase.verifyEqual(testCase.contents(s), before, "looking replaced a polyline");
        end

        function filesChangedSinceAreAskedAbout(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);

            % As when the section is measured again in Fiji meanwhile.
            changed = [testCase.readBytes(s.valuesPath); uint8(sprintf('9999.0000,1\n'))'];
            testCase.writeBytes(s.valuesPath, changed);
            before = testCase.contents(s);

            testCase.answerWith(app, "Cancel");
            app.onSaveRoiEdits();
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), 'Changed on disk');
            testCase.verifyEqual(testCase.contents(s), before, "Cancel did not cancel");
            testCase.verifyTrue(app.RoiEditDirty);

            testCase.answerWith(app, "Save");
            app.onSaveRoiEdits();
            copies = testCase.backups(s);
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "values.csv."))), changed, ...
                "the backup is not of what was replaced");
        end

        function theSurfaceStaysOnItsImagePoint(testCase)
            app = testCase.openMeasured();
            testCase.edit(app);

            app.onRoiEditChanged([20 50; 100 50], true);
            app.onSurfaceEditChanged([60 50], true);
            testCase.assertEqual(app.RoiEditGeom.surface, 40);

            % The start alone, past the mark and back again within one drag.
            app.onRoiEditChanged([80 50; 100 50], false);
            app.onRoiEditChanged([10 50; 100 50], true);
            testCase.verifyEqual(app.RoiEditGeom.surface, 50, "AbsTol", 1e-9);
            testCase.verifyEqual(HistologyImageBrowser.surfacePoint(app.RoiEditGeom), [60 50], "AbsTol", 1e-9);
            testCase.verifyEqual(string(app.RoiEditGeom.surfaceSource), "manual");

            % The far end alone, and the whole line.
            app.onRoiEditChanged([10 50; 90 50], true);
            testCase.verifyEqual(app.RoiEditGeom.surface, 50, "AbsTol", 1e-9);
            app.onRoiEditChanged([15 55; 95 55], true);
            testCase.verifyEqual(app.RoiEditGeom.surface, 50, "AbsTol", 1e-9, ...
                "a line moved whole keeps its offset");

            % Off the line, from the start and then from the far end.
            app.onRoiEditChanged([80 55; 95 55], true);
            testCase.verifyTrue(isnan(app.RoiEditGeom.surface), "a mark off the line was kept");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'cleared');

            app.onSurfaceEditChanged([90 55], true);
            app.onRoiEditChanged([80 55; 85 55], true);
            testCase.verifyTrue(isnan(app.RoiEditGeom.surface), "a mark past the end was kept");
        end

        function aSidecarOfAnotherLineIsNotUsed(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s, 10);
            testCase.checkSidecarSurvives(app, s, "earlier line");
        end

        function aSidecarThatCannotBeReadIsKept(testCase)
            [app, s] = testCase.openMeasured();
            testCase.writeBytes(s.surfacePath, uint8('not json at all')');
            testCase.checkSidecarSurvives(app, s, "");
        end

        function clearingAMarkRemovesItsSidecar(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s, 0);
            before = testCase.contents(s);

            testCase.edit(app);
            app.onClearSurface();
            app.onSaveRoiEdits();

            testCase.verifyFalse(isfile(s.surfacePath), "a cleared mark stayed on disk");
            copies = testCase.backups(s);
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "_surface.json."))), before{3});
        end

        function theWidthForNewLinesIsTheUsers(testCase)
            [app, s] = testCase.openMeasured();
            app.RoiWidthField.Value = 40;
            app.onRoiWidthChanged();

            testCase.edit(app);
            testCase.verifyEqual(app.RoiWidthField.Value, 24, "the field shows the ROI being edited");
            app.savePreferences();
            testCase.verifyEqual(testCase.savedWidth(), 40, "opening an ROI changed the setting");

            app.RoiWidthField.Value = 30;
            app.onRoiWidthChanged();
            testCase.verifyEqual(app.RoiEditGeom.strokeWidth, 30);
            app.savePreferences();
            testCase.verifyEqual(testCase.savedWidth(), 40, "widening an ROI changed the setting");

            app.exitRoiEdit(false);
            testCase.verifyEqual(app.RoiWidthField.Value, 40, "leaving the edit did not bring it back");

            app.onAddRoi();
            entry = app.roiEntry(app.editedRow(), app.RoiEditKey);
            testCase.assertTrue(isfile(entry.roiPath), char(app.StatusLabel.Text));
            testCase.verifyNotEqual(entry.roiPath, s.roiPath);
            testCase.verifyEqual(read_imagej_roi(entry.roiPath).strokeWidth, 40);
        end

        function aFileWithoutAWidthIsMeasuredAtOnePixel(testCase)
            [app, s] = testCase.openMeasured();
            bytes = testCase.readBytes(s.roiPath);
            bytes([35:36, 101:104]) = 0;
            testCase.writeBytes(s.roiPath, bytes);

            testCase.edit(app);
            testCase.verifyEqual(app.RoiEditGeom.strokeWidth, 1);
            testCase.verifyFalse(app.RoiEditDirty);
            testCase.verifySubstring(char(app.StatusLabel.Text), '1 px wide');
        end

        function anAddedRoiIsListedAndThenSavedByHand(testCase)
            [app, s] = testCase.openMeasured();
            app.onAddRoi();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            names = string(app.CatalogTable.Data.Properties.VariableNames);
            testCase.verifyFalse(ismember("ROIs", names), "a stray column was added");
            index = find(string(app.View.Stem) == s.stem, 1);
            row = app.View(index, :);
            testCase.verifyEqual(string(app.CatalogTable.Data.ROI(index)), app.describeRoiList(row));
            testCase.verifyEqual(row.NRois, 2);
            testCase.verifyEqual(double(app.CatalogTable.Data.Prof(index)), 2);

            % A line drawn now is still part of adding it.
            key = app.RoiEditKey;
            app.applyDrawnLine(s.stem, key, [30 50; 90 50], 10);
            testCase.verifyFalse(app.RoiEditDirty, "a line for a new ROI was not saved as it was drawn");
            testCase.verifyTrue(app.RoiEditCreated);

            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditCreated, "Save ROI did not end the adding");
            entry = app.roiEntry(app.editedRow(), key);
            before = testCase.readBytes(entry.roiPath);
            app.applyDrawnLine(s.stem, key, [30 40; 90 40], 10);
            testCase.verifyTrue(app.RoiEditDirty);
            testCase.verifyEqual(testCase.readBytes(entry.roiPath), before, ...
                "a line drawn over a saved ROI replaced it at once");
        end

        function aPlacementForAnotherRoiIsDropped(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            key = app.RoiEditKey;
            before = app.RoiEditGeom;

            testCase.verifyFalse(app.applySurfaceClick(s.stem, "other", [50 50]));
            testCase.verifyFalse(app.applyDrawnLine("other", key, [30 50; 90 50], 10));
            testCase.verifyEqual(app.RoiEditGeom, before);
            testCase.verifyFalse(app.RoiEditDirty);

            % A width set while the click was waited for stays.
            app.RoiWidthField.Value = 30;
            app.onRoiWidthChanged();
            testCase.verifyTrue(app.applySurfaceClick(s.stem, key, [before.x1 before.y1]));
            testCase.verifyEqual(app.RoiEditGeom.strokeWidth, 30);
            testCase.verifyEqual(app.RoiEditGeom.surface, 0, "AbsTol", 1e-9);
        end

        function savingWaitsForAPlacement(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.moveEnd(app);

            app.RoiPlacing = true;
            app.onSaveRoiEdits();
            app.RoiPlacing = false;

            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyTrue(app.RoiEditDirty);
        end

        function anotherImageIsNamedBeforeItIsMeasured(testCase)
            [app, rootPath] = testCase.openBrowser();
            stem = app.View.Stem(find(app.View.MidPath ~= "" & app.View.CompositePath == "", 1));
            delete(app.View.ProjPath(app.View.Stem == stem));
            app.onLoadData();
            app.onResetFilters();
            s = testCase.selectForEdit(app, app.View.Stem == stem);
            testCase.assertEqual(s.projPath, "", "the section still has a projection in " + rootPath);
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.moveEnd(app);

            testCase.answerWith(app, "Cancel");
            app.onSaveRoiEdits();
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), '_mid.tif');
            testCase.verifyEqual(testCase.contents(s), before, "Cancel did not cancel");

            testCase.answerWith(app, "Save");
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifySubstring(char(app.StatusLabel.Text), '_mid.tif');
        end
    end

    methods (Access = private)
        function [app, s, rootPath] = openMeasured(testCase)
            %OPENMEASURED A browser with one measured section with one ROI selected.
            [app, rootPath] = testCase.openBrowser();
            s = testCase.selectForEdit(app, app.View.NRois == 1 & app.View.NProfiles == 1 ...
                & app.View.ROI == "A");
        end

        function [app, s] = openWithProfileOnly(testCase)
            %OPENWITHPROFILEONLY A section with a second profile, S1, that has no .roi.
            [app, s] = testCase.openMeasured();
            valuesPath = string(fullfile(s.folder, s.stem + "_proj_S1values.csv"));
            copyfile(s.valuesPath, valuesPath);
            app.onLoadData();
            app.onResetFilters();
            testCase.selectForEdit(app, app.View.Stem == s.stem);

            entry = app.roiEntry(app.selectedRows(), "S1");
            testCase.assertEqual(entry.valuesPath, valuesPath, "the profile was not listed");
            testCase.assertEqual(entry.roiPath, "", "the profile was given another ROI's line");

            s.valuesPath = valuesPath;
            s.roiPath = string(fullfile(s.folder, s.stem + "_proj_S1_roi.roi"));
        end

        function s = selectForEdit(testCase, app, wanted)
            %SELECTFOREDIT Select the first section that fits, and name its files.
            index = find(wanted, 1);
            testCase.assertNotEmpty(index, "the dataset has no such section");
            row = app.View(index, :);

            s = struct( ...
                "stem", string(row.Stem), ...
                "roiPath", string(row.RoiPaths{1}(1)), ...
                "valuesPath", string(row.RoiValues{1}(1)), ...
                "surfacePath", string(surface_mark_path(row.RoiPaths{1}(1))), ...
                "projPath", string(row.ProjPath), ...
                "folder", string(fileparts(row.RoiPaths{1}(1))));

            app.ConfirmFcn = @(message, varargin) testCase.unexpected(message);
            app.MaxTilesField.Value = 1;
            testCase.selectStem(app, s.stem);
        end

        function edit(testCase, app)
            %EDIT Open the edit, as a press of Edit ROI does.
            app.EditRoiButton.Value = true;
            app.onToggleEditRoi();
            testCase.assertNotEqual(app.RoiEditStem, "", char(app.StatusLabel.Text));
        end

        function G = moveEnd(testCase, app)
            %MOVEEND Drag the far end 4 px toward the start, so a mark near the start stays on.
            G = app.RoiEditGeom;
            unit = [G.x2 - G.x1, G.y2 - G.y1] / hypot(G.x2 - G.x1, G.y2 - G.y1);
            app.onRoiEditChanged([G.x1, G.y1; [G.x2, G.y2] - 4 * unit], true);
            testCase.assertTrue(app.RoiEditDirty);
            G = app.RoiEditGeom;
        end

        function markOnDisk(~, s, shift)
            %MARKONDISK Write a sidecar 5 px along the line, or along one SHIFT px off it.
            R = read_imagej_roi(s.roiPath);
            write_surface_mark(s.surfacePath, struct("x1", R.x1, "y1", R.y1 + shift, ...
                "x2", R.x2, "y2", R.y2 + shift, "surface", 5, "surfaceSource", "manual"));
        end

        function checkSidecarSurvives(testCase, app, s, reason)
            %CHECKSIDECARSURVIVES A mark that is not used is said, and outlives a save.
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.verifyTrue(isnan(app.RoiEditGeom.surface), "the mark was used");
            testCase.verifyNotEqual(app.RoiEditGeom.surfaceMessage, "", "nothing says why");
            testCase.verifyTrue(reason == "" || contains(app.StatusLabel.Text, reason), ...
                char(app.StatusLabel.Text));
            testCase.verifyFalse(app.RoiEditDirty);

            testCase.moveEnd(app);
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            after = testCase.contents(s);
            testCase.verifyEqual(after{3}, before{3}, "moving the line changed or removed the sidecar");
            testCase.verifyEqual(string(app.StatusLevel), "warning");
        end

        function files = contents(testCase, s)
            %CONTENTS The bytes of the .roi, the values file and the sidecar, [] for one not there.
            files = cell(3, 1);
            names = [s.roiPath, s.valuesPath, s.surfacePath];

            for iFile = 1:3
                if isfile(names(iFile))
                    files{iFile} = testCase.readBytes(names(iFile));
                end
            end
        end

        function [copies, stamps] = backups(~, s)
            listing = dir(fullfile(s.folder, ".roi_backup", "*.bak"));
            copies = string(fullfile({listing.folder}, {listing.name}));
            stamps = extractBefore(extractAfter(copies, strlength(copies) - 19), 16);
        end

        function answerWith(testCase, app, reply)
            testCase.Asked = strings(0, 1);
            app.ConfirmFcn = @(message, varargin) testCase.answer(message, reply);
        end

        function reply = answer(testCase, message, reply)
            testCase.Asked(end + 1, 1) = message;
        end

        function reply = unexpected(testCase, message)
            testCase.Asked(end + 1, 1) = message;
            testCase.verifyFail("The browser asked: " + message);
            reply = "Cancel";
        end
    end

    methods (Static, Access = private)
        function width = savedWidth()
            width = getpref(char(HistologyImageBrowser.PrefGroup), "RoiWidth");
        end

        function writeBytes(file, bytes)
            fid = fopen(file, "w");
            assert(fid >= 0, "Could not open %s", file);
            closeFile = onCleanup(@() fclose(fid));
            fwrite(fid, bytes, "uint8");
        end
    end
end
