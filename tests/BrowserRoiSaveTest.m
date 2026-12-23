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

        function aSaveThatCannotMoveAFilePutsTheOthersBack(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s, 0);
            before = testCase.contents(s);
            combined = app.Data.combined;
            testCase.edit(app);
            testCase.moveEnd(app);
            G = app.RoiEditGeom;

            % The .roi and the values file are in place by the time this one fails.
            moves = containers.Map("KeyType", "char", "ValueType", "logical");
            app.onSaveRoiEdits(MoveFcn = ...
                @(varargin) BrowserRoiSaveTest.moveUnless(moves, s.surfacePath, varargin{:}));

            testCase.assertTrue(isKey(moves, char(s.roiPath)) && isKey(moves, char(s.valuesPath)), ...
                "the save failed before it replaced a file");
            testCase.verifyEqual(testCase.contents(s), before, "a file kept half a save");
            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifyTrue(app.RoiEditDirty, "a failed save was reported as saved");
            testCase.verifyTrue(isequaln(app.RoiEditGeom, G), "the failed save changed the edit");
            testCase.verifyTrue(isequaln(app.Data.combined, combined), "the loaded profile changed");

            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyEmpty(testCase.Asked, "the failed save counted as a change on disk");
        end

        function savingWaitsForTheMouse(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.moveEnd(app);      % so there is a profile, of this position
            G = app.RoiEditGeom;
            selection = app.Selection;

            app.onRoiEditChanged([G.x1 + 6, G.y1 + 3; G.x2, G.y2], false);
            editor = app.RoiEditor;
            testCase.assertTrue(app.RoiEditDragging && isvalid(editor));

            for iWay = 1:3
                app.setStatus("before");
                switch iWay
                    case 1, app.onSaveRoiEdits();
                    case 2, app.onSaveAndNext();
                    case 3, testCase.pressKey(app, "s", "control");
                end
                testCase.verifyEqual(string(app.StatusLabel.Text), "Release the mouse first.");
                testCase.verifyEqual(string(app.StatusLevel), "warning");
            end

            % Keys that would take the handle from under the mouse.
            moved = app.RoiEditGeom;
            testCase.pressKey(app, "z", "control");
            testCase.pressKey(app, "escape", strings(1, 0));
            testCase.pressKey(app, "downarrow", "control");
            testCase.verifyTrue(isvalid(editor) && isequal(app.RoiEditor, editor), "a key deleted the handle");
            testCase.verifyTrue(isequaln(app.RoiEditGeom, moved), "a key changed the line");
            testCase.verifyEqual(app.Selection, selection);
            testCase.verifyEqual(testCase.contents(s), before, "a save during a drag wrote a file");
            testCase.verifyTrue(app.RoiEditDirty);

            app.onRoiEditChanged([G.x1 + 6, G.y1 + 3; G.x2, G.y2], true);
            app.onSaveRoiEdits();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyMeasured(s, moved);
            testCase.verifyEmpty(testCase.Asked);
        end

        function savingWaitsForTheSurfaceMark(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s, 0);
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.assertTrue(~isempty(app.SurfaceEditor) && isvalid(app.SurfaceEditor));
            G = app.RoiEditGeom;

            app.onSurfaceEditChanged([G.x1, G.y1], false);
            app.onSaveRoiEdits();
            testCase.verifyEqual(string(app.StatusLabel.Text), "Release the mouse first.");
            testCase.verifyEqual(testCase.contents(s), before);

            app.onSurfaceEditChanged([G.x1, G.y1], true);
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
        end

        function theProfileWrittenIsOfTheLineWritten(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);      % so there is a profile, of this position
            G = app.RoiEditGeom;

            % A drag that lost its handle never ends, and so never measures.
            app.onRoiEditChanged([G.x1 + 9, G.y1 + 3; G.x2, G.y2], false);
            moved = app.RoiEditGeom;
            delete(app.RoiEditor);
            app.onSaveRoiEdits();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyMeasured(s, moved);
            testCase.verifyFalse(app.RoiEditDragging);
            testCase.verifyEmpty(app.RoiDragFrom, "the next drag would start from an old line");
        end

        function aRedrawEndsADrag(testCase)
            app = testCase.openMeasured();
            testCase.edit(app);
            G = app.RoiEditGeom;
            app.onRoiEditChanged([G.x1 + 6, G.y1; G.x2, G.y2], false);

            app.refreshRoiEdit();       % builds the handles again

            testCase.verifyFalse(app.RoiEditDragging);
            testCase.verifyEmpty(app.RoiDragFrom);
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

        function aMarkIsSaidToHaveMovedOnlyWhenTheStartDid(testCase)
            app = testCase.openMeasured();
            testCase.edit(app);
            app.onRoiEditChanged([20 50; 100 50], true);
            app.onSurfaceEditChanged([60 50], true);

            app.setStatus("before");
            app.onRoiEditChanged([20 50; 101 50], true);
            testCase.verifyEqual(app.RoiEditGeom.surface, 40);
            testCase.verifyFalse(contains(app.StatusLabel.Text, "moved with the line"), ...
                char(app.StatusLabel.Text));

            app.onRoiEditChanged([21 50; 102 50], true);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'moved with the line');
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

        function aPlacementIsNotStartedInsideAnother(testCase)
            app = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);
            before = app.RoiEditGeom;
            editor = app.RoiEditor;

            app.RoiPlacing = true;
            for start = {@() app.onDrawRoi(), @() app.onMarkSurface(), @() app.onRevertRoiEdits()}
                app.setStatus("before");
                start{1}();
                testCase.verifyEqual(string(app.StatusLevel), "warning");
                testCase.verifySubstring(char(app.StatusLabel.Text), 'Finish or cancel (Esc)');
                testCase.verifyTrue(app.RoiPlacing, "the placement still waiting lost its flag");
            end
            app.RoiPlacing = false;

            testCase.verifyTrue(isequaln(app.RoiEditGeom, before));
            testCase.verifyTrue(app.RoiEditDirty);
            testCase.verifyTrue(isvalid(editor), "the handle was taken away");
        end

        function aLineOfTheMidPlaneGetsAProfileBesideIt(testCase)
            testCase.checkMissingHalf("roi", "_mid_roi.roi", "_mid_values.csv", "_mid.tif");
        end

        function aProfileOfTheMidPlaneGetsALineBesideIt(testCase)
            testCase.checkMissingHalf("values", "_mid_values.csv", "_mid_roi.roi", "_mid.tif");
        end

        function aLineWithoutARenditionGetsAProfileBesideIt(testCase)
            testCase.checkMissingHalf("roi", "_roi.roi", "_values.csv", ".tif");
        end

        function aLabelledLineGetsAProfileWithItsLabel(testCase)
            testCase.checkMissingHalf("roi", "_proj_S1_roi.roi", "_proj_S1_values.csv", "_proj.tif");
        end

        function newFilesAreNamedForTheImageMeasured(testCase)
            [app, rootPath] = testCase.openBrowser();
            row = app.View(find(app.View.MidPath ~= "" & app.View.CompositePath == "", 1), :);
            stem = string(row.Stem);
            delete(row.ProjPath);
            delete(row.RoiPaths{1}(1));
            delete(row.RoiValues{1}(1));
            app.onLoadData();
            app.onResetFilters();
            app.MaxTilesField.Value = 1;
            testCase.selectStem(app, stem);

            testCase.answerWith(app, "Save");
            app.onAddRoi();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), '_mid_roi.roi');
            testCase.verifySubstring(char(testCase.Asked), '_mid_values.csv');

            app.onAddRoi();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            C = build_histology_image_catalog(rootPath);
            onDisk = C(C.Stem == stem, :);
            testCase.verifyEqual(onDisk.RoiKeys{1}, ["A"; "B"]);
            base = extractBefore(string(row.MidPath), strlength(row.MidPath) - 3);
            testCase.verifyEqual(onDisk.RoiPaths{1}, base + ["_roi.roi"; "_B_roi.roi"]);
            testCase.verifyEqual(onDisk.RoiValues{1}, base + ["_values.csv"; "_B_values.csv"]);
            shown = app.View(app.View.Stem == stem, :);
            testCase.verifyEqual(shown.RoiPaths{1}, onDisk.RoiPaths{1});
            testCase.verifyEqual(shown.RoiValues{1}, onDisk.RoiValues{1});
        end

        function aNameThatCannotSayTheImageIsSaid(testCase)
            % The name of a raw image has no marker, so a second ROI of one
            % cannot be named for it.
            [app, s, rootPath] = testCase.openMeasured();
            movefile(s.projPath, fullfile(s.folder, s.stem + ".tif"));
            app.onLoadData();
            app.onResetFilters();
            app.VariantDropDown.Value = "raw";
            app.MaxTilesField.Value = 1;
            testCase.selectStem(app, s.stem);

            testCase.answerWith(app, "Save");
            app.onAddRoi();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), 'named for another image');
            testCase.verifySubstring(char(testCase.Asked), '_proj_B_values.csv');
            testCase.verifySubstring(char(app.StatusLabel.Text), 'The file names say proj');
            C = build_histology_image_catalog(rootPath);
            row = C(C.Stem == s.stem, :);
            testCase.assertEqual(row.RoiKeys{1}, ["A"; "B"]);
            testCase.verifyTrue(all([row.RoiPaths{1}; row.RoiValues{1}] ~= ""));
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
            row = app.selectedRows();
            midPath = string(row.MidPath);
            renamed = testCase.named(s, "_mid_roi.roi", "_mid_values.csv");

            testCase.edit(app);
            G = testCase.moveEnd(app);

            testCase.answerWith(app, "Cancel");
            app.onSaveRoiEdits();
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), '_mid.tif');
            testCase.verifySubstring(char(testCase.Asked), '_mid_values.csv');
            testCase.verifySubstring(char(testCase.Asked), '_proj_values.csv');
            testCase.verifyEqual(testCase.contents(s), before, "Cancel did not cancel");
            testCase.verifyFalse(isfile(renamed.roiPath) || isfile(renamed.valuesPath));

            testCase.answerWith(app, "Save");
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifySubstring(char(app.StatusLabel.Text), 'measured from');
            testCase.verifySubstring(char(app.StatusLabel.Text), '_mid.tif');
            testCase.verifyFalse(isfile(s.roiPath) || isfile(s.valuesPath), ...
                "a file still says that its line was measured on the projection");
            testCase.verifyMeasured(renamed, G, midPath);

            C = build_histology_image_catalog(rootPath);
            row = C(C.Stem == s.stem, :);
            testCase.verifyEqual([row.RoiPaths{1}, row.RoiValues{1}], ...
                [renamed.roiPath, renamed.valuesPath], "the ROI is not under its new names");
        end

        function aRoiOfTheMidPlaneIsMeasuredOnTheMidPlane(testCase)
            [app, s, midPath, rootPath] = testCase.openWithMidRoi();
            testCase.edit(app);
            G = testCase.moveEnd(app);
            testCase.verifyEqual(app.RoiPreview.imagePath, midPath, "the preview is of another image");
            app.onSaveRoiEdits();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyEmpty(testCase.Asked, "names and image agree, so there is nothing to ask");
            testCase.verifySubstring(char(app.StatusLabel.Text), '_mid.tif');
            testCase.verifyFalse(contains(app.StatusLabel.Text, "The file names say"));
            testCase.verifyMeasured(s, G, midPath);

            wrong = measure_line_profile(s.projPath, G);
            T = readtable(s.valuesPath);
            testCase.verifyGreaterThan(max(abs(T.intensity - wrong.intensity)), 100, ...
                "the two images give one profile here, so the test shows nothing");

            C = build_histology_image_catalog(rootPath);
            onDisk = C(C.Stem == s.stem, :);
            testCase.assertEqual(onDisk.NRois, 1);
            testCase.verifyEqual([onDisk.RoiPaths{1}, onDisk.RoiValues{1}], [s.roiPath, s.valuesPath]);

            app.exitRoiEdit(false);
            app.onLoadData();
            app.onResetFilters();
            testCase.selectStem(app, s.stem);
            T = app.exportTable(app.selectedRows());
            testCase.assertEqual(height(T), 1);
            testCase.verifyEqual(T.MeasuredImagePath, midPath);
            P = measure_line_profile(midPath, G);
            testCase.verifyEqual(T.Profile{1}.Intensity, P.intensity, "RelTol", 1e-6);
        end

        function aRoiOfTheProjectionIsMeasuredOnTheProjection(testCase)
            % Beside a mid plane, with that one on screen.
            [app, rootPath] = testCase.openBrowser();
            s = testCase.selectForEdit(app, app.View.MidPath ~= "" & app.View.ROI == "A");
            app.VariantDropDown.Value = "mid";
            testCase.selectStem(app, s.stem);
            testCase.edit(app);
            G = testCase.moveEnd(app);
            app.onSaveRoiEdits();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyEmpty(testCase.Asked);
            testCase.verifySubstring(char(app.StatusLabel.Text), '_proj.tif');
            testCase.verifyFalse(contains(app.StatusLabel.Text, ["not a projection", "The file names say"]));
            testCase.verifyMeasured(s, G);
            C = build_histology_image_catalog(rootPath);
            row = C(C.Stem == s.stem, :);
            testCase.verifyEqual([row.RoiPaths{1}, row.RoiValues{1}], [s.roiPath, s.valuesPath]);
        end

        function aPreviewOfAnotherImageIsMeasuredAgain(testCase)
            [app, s, midPath] = testCase.openWithMidRoi();
            away = midPath + ".away";
            movefile(midPath, away);
            testCase.edit(app);
            G = testCase.moveEnd(app);
            testCase.assertEqual(app.RoiPreview.imagePath, s.projPath);

            movefile(away, midPath);
            app.onSaveRoiEdits();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyEmpty(testCase.Asked);
            testCase.verifyMeasured(s, G, midPath);
        end

        function aSaveUnderNewNamesThatFailsLeavesEveryFile(testCase)
            [app, s, midPath] = testCase.openWithMidRoi();
            testCase.markOnDisk(s, 0);
            delete(midPath);
            before = testCase.contents(s);
            renamed = testCase.named(s, "_proj_roi.roi", "_proj_values.csv");
            testCase.edit(app);
            testCase.moveEnd(app);

            % The new files are in place, and one old file gone, by the time
            % this one will not go.
            testCase.answerWith(app, "Save");
            moves = containers.Map("KeyType", "char", "ValueType", "logical");
            app.onSaveRoiEdits(MoveFcn = @(varargin) BrowserRoiSaveTest.moveUnless( ...
                moves, s.valuesPath + ".removed", varargin{:}));

            testCase.assertTrue(isKey(moves, char(renamed.roiPath)) ...
                && isKey(moves, char(renamed.valuesPath)) && isKey(moves, char(s.roiPath + ".removed")), ...
                "the save failed before it changed a file");
            testCase.verifyEqual(testCase.contents(s), before, "an old file is not as it was");
            testCase.verifyEqual(testCase.contents(renamed), cell(3, 1), "a new file stayed");
            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifyTrue(app.RoiEditDirty);
            left = [dir(fullfile(s.folder, "*.partial")); dir(fullfile(s.folder, "*.removed"))];
            testCase.verifyEmpty(left, "a temporary file stayed");
        end

        function aNewNameThatIsTakenStopsTheSave(testCase)
            [app, s, midPath] = testCase.openWithMidRoi();
            delete(midPath);
            taken = testCase.named(s, "_proj_roi.roi", "_proj_values.csv");
            testCase.writeBytes(taken.valuesPath, uint8('another profile')');
            before = testCase.contents(s);
            other = testCase.contents(taken);
            testCase.edit(app);
            testCase.moveEnd(app);
            app.onSaveRoiEdits();

            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifySubstring(char(app.StatusLabel.Text), '_proj_values.csv');
            testCase.verifySubstring(char(app.StatusLabel.Text), 'is taken');
            testCase.verifyEmpty(testCase.Asked);
            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyEqual(testCase.contents(taken), other);
            testCase.verifyTrue(app.RoiEditDirty);
        end

        function anImageThatCannotBeNamedStopsTheSave(testCase)
            % A second ROI of the mid plane, with only a raw image left.
            [app, s] = testCase.openMeasured();
            renamed = testCase.named(s, "_mid_B_roi.roi", "_mid_B_values.csv");
            movefile(s.roiPath, renamed.roiPath);
            movefile(s.valuesPath, renamed.valuesPath);
            movefile(s.projPath, fullfile(s.folder, s.stem + ".tif"));
            delete(fullfile(s.folder, s.stem + "_composite.png"));
            app.onLoadData();
            app.onResetFilters();
            app.VariantDropDown.Value = "raw";
            s = testCase.selectForEdit(app, app.View.Stem == s.stem);
            testCase.assertEqual(s.roiPath, renamed.roiPath);
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.assertEqual(app.RoiEditKey, "B");
            testCase.moveEnd(app);
            app.onSaveRoiEdits();

            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'cannot be named for');
            testCase.verifyEmpty(testCase.Asked);
            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyEmpty(dir(fullfile(s.folder, "*_proj_B_*")));
            testCase.verifyTrue(app.RoiEditDirty);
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

        function checkMissingHalf(testCase, kept, keptName, madeName, imageName)
            %CHECKMISSINGHALF Save an ROI that has one file, and read the folder again.
            %   KEPT is "roi" or "values", the half that is there, under
            %   KEPTNAME; MADENAME is what the other half must be called, and
            %   IMAGENAME the image both are named for, beside the projection.
            [app, s, rootPath] = testCase.openMeasured();
            imagePath = string(fullfile(s.folder, s.stem + imageName));

            if imagePath ~= s.projPath
                BrowserRoiSaveTest.writeOtherImage(s.projPath, imagePath);
            end

            keptPath = fullfile(s.folder, s.stem + keptName);
            madePath = fullfile(s.folder, s.stem + madeName);

            if kept == "roi"
                movefile(s.roiPath, keptPath);
                delete(s.valuesPath);
                wanted = [keptPath, madePath];
            else
                movefile(s.valuesPath, keptPath);
                delete(s.roiPath);
                wanted = [madePath, keptPath];
            end

            app.onLoadData();
            app.onResetFilters();
            app.MaxTilesField.Value = 1;
            testCase.selectStem(app, s.stem);
            testCase.assertEqual(app.selectedRows().NRois, 1);
            testCase.assertFalse(isfile(madePath));

            testCase.answerWith(app, "Save");
            testCase.edit(app);
            app.onSaveRoiEdits();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            % A profile whose line is made up is asked about, the image never.
            testCase.verifyNumElements(testCase.Asked, double(kept == "values"));
            testCase.verifyFalse(any(contains(testCase.Asked, ["named for", "no projection"])));
            testCase.verifyFalse(contains(app.StatusLabel.Text, "The file names say"));
            written = struct("roiPath", wanted(1), "valuesPath", wanted(2));
            testCase.verifyMeasured(written, read_imagej_roi(wanted(1)), imagePath);

            C = build_histology_image_catalog(rootPath);
            onDisk = C(C.Stem == s.stem, :);
            testCase.assertEqual(onDisk.NRois, 1, "the two files read back as two ROIs");
            testCase.verifyEqual([onDisk.RoiPaths{1}, onDisk.RoiValues{1}], wanted);
            testCase.verifyFalse(contains(onDisk.PairingNote, "not listed"), char(onDisk.PairingNote));
            shown = app.View(app.View.Stem == s.stem, :);
            testCase.verifyEqual([shown.RoiPaths{1}, shown.RoiValues{1}], wanted);
        end

        function [app, s, midPath, rootPath] = openWithMidRoi(testCase)
            %OPENWITHMIDROI A section with a projection, whose one ROI is of its mid plane.
            [app, s, rootPath] = testCase.openMeasured();
            midPath = string(fullfile(s.folder, s.stem + "_mid.tif"));
            BrowserRoiSaveTest.writeOtherImage(s.projPath, midPath);
            renamed = testCase.named(s, "_mid_roi.roi", "_mid_values.csv");
            movefile(s.roiPath, renamed.roiPath);
            movefile(s.valuesPath, renamed.valuesPath);
            app.onLoadData();
            app.onResetFilters();
            s = testCase.selectForEdit(app, app.View.Stem == s.stem);
            testCase.assertEqual([s.roiPath, s.valuesPath], [renamed.roiPath, renamed.valuesPath]);
        end

        function s = named(~, s, roiName, valuesName)
            %NAMED The same section, with the ROI's files under other names.
            s.roiPath = string(fullfile(s.folder, s.stem + roiName));
            s.valuesPath = string(fullfile(s.folder, s.stem + valuesName));
            s.surfacePath = string(surface_mark_path(s.roiPath));
        end

        function verifyMeasured(testCase, s, G, imagePath)
            %VERIFYMEASURED The files hold the line G and an image's profile under it.
            %   The image is the projection when none is given.
            if nargin < 4
                imagePath = s.projPath;
            end

            R = read_imagej_roi(s.roiPath);
            testCase.verifyEqual([R.x1 R.y1 R.x2 R.y2], [G.x1 G.y1 G.x2 G.y2], ...
                "the .roi is not the line on screen");
            P = measure_line_profile(imagePath, G);
            T = readtable(s.valuesPath);
            testCase.assertEqual(height(T), P.nSamples, "the profile is of another line");
            testCase.verifyEqual(T.distance_pixel_index, P.distance, "AbsTol", 6e-5);
            testCase.verifyEqual(T.intensity, P.intensity, "RelTol", 1e-6, ...
                "the profile is of another line or image");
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
        function [ok, message] = moveUnless(moves, refused, source, destination, flag)
            %MOVEUNLESS Move a file and note it, except onto a path that fails as a locked file does.
            if string(destination) == refused
                ok = false;
                message = 'The file is in use.';
                return
            end

            [ok, message] = movefile(source, destination, flag);
            moves(char(destination)) = logical(ok); %#ok<NASGU> A handle.
        end

        function writeOtherImage(projPath, imagePath)
            %WRITEOTHERIMAGE Another rendition of a projection: mirrored and darker, at its scale.
            info = imfinfo(projPath);
            img = fliplr(imread(projPath, 1));
            imwrite(uint16(0.5 * double(img)), imagePath, "tif", ...
                Description = sprintf("ImageJ=1.54f\nimages=1\nunit=um\n"), ...
                Resolution = info(1).XResolution);
        end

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
