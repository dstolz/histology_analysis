classdef BrowserRoiFeaturesTest < BrowserTestCase
    %BROWSERROIFEATURESTEST Saving only a surface mark, Remove ROI, Save and Next, and Undo Last Save.
    %   Edits are made through the callbacks the mouse would have run. Each test
    %   has its own dataset, so it can compare the bytes on disk.
    %
    %   See also BROWSERROISAVETEST, WRITE_ROI_SET, REPLACE_ROI_FILES.

    properties
        Asked string = strings(0, 1)    % Questions CONFIRM put to the test.
        Defaults string = strings(0, 1) % The default answer of each.
    end

    methods (TestMethodSetup)
        function needTheToolbox(testCase)
            testCase.requireRoiEditing();
            testCase.Asked = strings(0, 1);
            testCase.Defaults = strings(0, 1);
        end
    end

    methods (Test)
        function aSurfaceOnlySaveWritesOnlyTheSidecar(testCase)
            [app, s] = testCase.openMeasured();
            testCase.doubleTheProfile(s);
            before = testCase.contents(s);
            testCase.assertEmpty(before{3}, "the section already has a mark");

            testCase.edit(app);
            testCase.placeMark(app, 6);
            app.onSaveRoiEdits();

            after = testCase.contents(s);
            testCase.verifyEqual(after(1:2), before(1:2), "the line or its profile was rewritten");
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifySubstring(char(app.StatusLabel.Text), 'not written');
            M = read_surface_mark(s.surfacePath, roi = read_imagej_roi(s.roiPath));
            testCase.verifyTrue(M.isValid, "the mark cannot be read back");
            testCase.verifyEqual(M.offset, 6, "AbsTol", 1e-6);
            testCase.verifyEmpty(testCase.backups(s), "a copy was made of a file that was not replaced");

            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_edit");
            testCase.verifyEqual(string({rec.outputs.path}), s.surfacePath, ...
                "the record names a file that did not change");
            testCase.verifyEmpty(rec.inputs, "nothing was measured");

            % A second mark replaces the first, and only the mark has a copy.
            testCase.placeMark(app, 9);
            app.onSaveRoiEdits();
            again = testCase.contents(s);
            testCase.verifyEqual(again(1:2), before(1:2));
            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 1);
            testCase.verifyEqual(testCase.readBytes(copies), after{3});
            testCase.verifyEmpty(testCase.Asked);
        end

        function aMarkTakenOffIsRemovedAlone(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s);
            testCase.doubleTheProfile(s);
            before = testCase.contents(s);

            testCase.edit(app);
            app.onClearSurface();
            app.onSaveRoiEdits();

            after = testCase.contents(s);
            testCase.verifyEqual(after(1:2), before(1:2), "the line or its profile was rewritten");
            testCase.verifyEmpty(after{3}, "the mark stayed on disk");
            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 1);
            testCase.verifyEqual(testCase.readBytes(copies), before{3});

            rec = testCase.lastRecord(fullfile(s.folder, ".roi_backup", ".provenance"), "roi_edit");
            testCase.verifyEqual(string({rec.removed.path}), s.surfacePath);
            testCase.verifyEqual(string({rec.outputs.path}), copies);
        end

        function aMarkPlacedAndTakenOffWritesNothing(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.placeMark(app, 6);
            app.onClearSurface();
            testCase.assertTrue(app.RoiEditDirty);
            app.onSaveRoiEdits();

            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyFalse(app.RoiEditDirty);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Nothing changed');
        end

        function filesOfAnotherRenditionAreAskedAbout(testCase)
            % The ROI is of the mid plane, and the section has no such image.
            [app, s, rootPath] = testCase.openMeasured();
            projection = s;
            s.roiPath = replace(s.roiPath, "_proj_", "_mid_");
            s.valuesPath = replace(s.valuesPath, "_proj_", "_mid_");
            s.surfacePath = string(surface_mark_path(s.roiPath));
            write_imagej_roi(s.roiPath, read_imagej_roi(projection.roiPath), ...
                template = projection.roiPath, name = s.stem + "_mid_roi");
            delete(projection.roiPath);
            movefile(projection.valuesPath, s.valuesPath);
            testCase.markOnDisk(s);
            wanted = [s.roiPath, s.valuesPath];
            app.onLoadData();
            app.onResetFilters();
            s = testCase.selectForEdit(app, app.View.Stem == s.stem);
            testCase.assertEqual([s.roiPath, s.valuesPath], wanted);
            before = testCase.contents(s);

            testCase.edit(app);
            testCase.moveEnd(app);
            G = app.RoiEditGeom;
            testCase.answerWith(app, "Cancel");
            app.onSaveRoiEdits();
            testCase.assertNumElements(testCase.Asked, 1);
            for name = ["_mid_roi.roi", "_mid_values.csv", "_mid_roi_surface.json", ...
                    "_proj.tif", "_proj_roi.roi", "_proj_values.csv"]
                testCase.verifySubstring(char(testCase.Asked), char(s.stem + name));
            end
            testCase.verifyEqual(testCase.Defaults, "Cancel");
            testCase.verifyEqual(testCase.contents(s), before, "Cancel did not cancel");
            testCase.verifyEqual(testCase.contents(projection), cell(3, 1), "Cancel wrote a file");
            testCase.verifyTrue(app.RoiEditDirty);

            testCase.answerWith(app, "Save");
            app.onSaveRoiEdits();
            testCase.verifyFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyNumElements(testCase.Asked, 1);
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'measured from');
            testCase.verifySubstring(char(app.StatusLabel.Text), '_proj.tif');
            testCase.verifySubstring(char(app.StatusLabel.Text), '.roi_backup');

            % No file says it is of the mid plane, and those there are the projection's.
            testCase.verifyEqual(testCase.contents(s), cell(3, 1), "a file still names the mid plane");
            R = read_imagej_roi(projection.roiPath);
            testCase.verifyEqual([R.x1 R.y1 R.x2 R.y2], [G.x1 G.y1 G.x2 G.y2]);
            testCase.verifyFalse(contains(R.name, "_mid"), "the name Fiji shows says the mid plane");
            P = measure_line_profile(s.projPath, G);
            T = readtable(projection.valuesPath);
            testCase.verifyEqual(T.intensity, P.intensity, "RelTol", 1e-6);
            mark = jsondecode(fileread(projection.surfacePath));
            testCase.verifyEqual(mark.surfaceOffsetPx, 5, "AbsTol", 1e-9);

            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 3);
            testCase.verifyTrue(all(contains(copies, "_mid_")));
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "_roi.roi."))), before{1});
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "values.csv."))), before{2});
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "_surface.json."))), before{3});

            % What the browser shows is what the next load gives.
            C = build_histology_image_catalog(rootPath);
            onDisk = C(C.Stem == s.stem, :);
            testCase.verifyEqual([onDisk.RoiPaths{1}, onDisk.RoiValues{1}], ...
                [projection.roiPath, projection.valuesPath]);
            shown = app.View(app.View.Stem == s.stem, :);
            for name = ["RoiKeys", "RoiPaths", "RoiValues", "ValuesPaths", "ROILabels", "RoiPath", ...
                    "NRois", "NProfiles", "NSurfaceMarks", "PairingNote", "Status"]
                testCase.verifyEqual(shown.(name), onDisk.(name), name);
            end
            Q = app.readProfile(shown, "A");
            testCase.verifyEqual(Q.intensity, T.intensity, "RelTol", 1e-6);

            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_edit");
            testCase.verifyEqual(string(rec.inputs.path), s.projPath);
            testCase.verifyEqual(sort(string({rec.outputs.path})), ...
                sort([projection.roiPath, projection.valuesPath, projection.surfacePath]));
            testCase.verifyEqual(sort(string({rec.removed.path})), ...
                sort([s.roiPath, s.valuesPath, s.surfacePath]));

            app.onUndoLastSave();
            testCase.verifySubstring(char(app.StatusLabel.Text), 'no ROI save to undo');
            testCase.verifyTrue(isfile(projection.roiPath));
        end

        function theImageIsRecordedAsItWasRead(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);      % measures, and so reads the projection
            listing = dir(s.projPath);

            % Written again before the save: one byte after the last page.
            BrowserRoiFeaturesTest.appendTo(s.projPath, uint8(0));
            app.onSaveRoiEdits();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_edit");
            testCase.assertNumElements(rec.inputs, 1);
            testCase.verifyEqual(string(rec.inputs.path), s.projPath);
            testCase.verifyEqual(double(rec.inputs.bytes), double(listing.bytes));
            testCase.verifyTrue(rec.inputs.changed_since_read);
            testCase.verifyEqual(sort(string({rec.outputs.path})), sort([s.roiPath, s.valuesPath]));
        end

        function theImageIsRecordedAsItWasMeasured(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);
            listing = dir(s.projPath);

            % Written again, and read again by Detect, which measures nothing.
            BrowserRoiFeaturesTest.appendTo(s.projPath, uint8(0));
            app.onDetectSurface();
            testCase.assertEqual(double(app.MeasureFingerprint.bytes), double(listing.bytes) + 1, ...
                "Detect did not read the image again");
            app.onSaveRoiEdits();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));

            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_edit");
            testCase.assertNumElements(rec.inputs, 1);
            testCase.verifyEqual(double(rec.inputs.bytes), double(listing.bytes), ...
                "the record names an image the profile was not measured from");
            testCase.verifyTrue(rec.inputs.changed_since_read);
        end

        function aDetectedMarkRecordsWhatItWasReadFrom(testCase)
            [app, s] = testCase.openMeasured();
            T = readtable(s.valuesPath);
            n = height(T);
            step = [1000 * ones(floor(n / 2), 1); 40000 * ones(n - floor(n / 2), 1)];
            write_values_csv(s.valuesPath, T.distance_pixel_index, step);
            app.onLoadData();
            app.onResetFilters();
            s = testCase.selectForEdit(app, app.View.Stem == s.stem);
            before = testCase.contents(s);

            testCase.edit(app);
            app.onDetectSurface();
            testCase.assertEqual(string(app.RoiEditGeom.surfaceSource), "auto", ...
                char(app.StatusLabel.Text));
            app.onSaveRoiEdits();

            after = testCase.contents(s);
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyEqual(after(1:2), before(1:2));
            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_edit");
            testCase.assertNumElements(rec.inputs, 3);
            testCase.verifyEqual(string({rec.inputs.path}), [s.roiPath, s.valuesPath, s.projPath]);
            testCase.verifyFalse(any([rec.inputs.changed_since_read]));
            testCase.verifyEqual(strlength(string(rec.inputs(2).sha256)), 64);
            listing = dir(s.projPath);
            testCase.verifyEqual(double(rec.inputs(3).bytes), double(listing.bytes));
        end

        function aMarkIsNotReadAgainstAnotherImage(testCase)
            % The profile is of a mid plane that is not there: the projection's
            % background is not the one it starts from.
            [app, s] = testCase.openMeasured();
            T = readtable(s.valuesPath);
            n = height(T);
            step = [1000 * ones(floor(n / 2), 1); 40000 * ones(n - floor(n / 2), 1)];
            valuesPath = replace(s.valuesPath, "_proj_", "_mid_");
            write_values_csv(valuesPath, T.distance_pixel_index, step);
            delete(s.valuesPath);
            movefile(s.roiPath, replace(s.roiPath, "_proj_", "_mid_"));
            app.onLoadData();
            app.onResetFilters();
            s = testCase.selectForEdit(app, app.View.Stem == s.stem);
            testCase.assertEqual(s.valuesPath, valuesPath);
            before = testCase.contents(s);

            testCase.edit(app);
            app.onDetectSurface();
            testCase.assertEqual(string(app.RoiEditGeom.surfaceSource), "auto", ...
                char(app.StatusLabel.Text));
            app.onSaveRoiEdits();

            % The mark alone is written, so nothing is measured or renamed.
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            after = testCase.contents(s);
            testCase.verifyEqual(after(1:2), before(1:2));
            testCase.verifyTrue(isfile(s.surfacePath));
            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_edit");
            testCase.verifyEqual(string({rec.inputs.path}), [s.roiPath, s.valuesPath], ...
                "the record names an image the mark was not read from");
        end

        function detectMeasuresALineThatMovedSince(testCase)
            [app, ~] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);
            G = app.RoiEditGeom;
            app.onRoiEditChanged([G.x1 + 6, G.y1 + 3; G.x2, G.y2], false);
            delete(app.RoiEditor);

            app.onDetectSurface();

            G = app.RoiEditGeom;
            testCase.verifyEqual(app.RoiPreview.measuredLine, ...
                [G.x1, G.y1, G.x2, G.y2, G.strokeWidth], "Detect read another line's profile");
        end

        function aLineThatCannotBeMeasuredGetsNoMark(testCase)
            [app, ~] = testCase.openBrowser();
            s = testCase.selectForEdit(app, app.View.NRois == 1 & app.View.NProfiles == 1 ...
                & app.View.MidPath == "" & app.View.CompositePath == "");
            testCase.edit(app);
            key = app.RoiEditKey;
            delete(s.projPath);
            testCase.moveEnd(app);
            testCase.assertFalse(isfinite(app.RoiEditGeom.surface));

            app.setStatus("before");
            app.onDetectSurface();
            testCase.verifyFalse(isfinite(app.RoiEditGeom.surface), "a mark was read off the old line");
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'could not be measured');

            testCase.verifyTrue(app.applyDrawnLine(s.stem, key, [30 50; 90 50], 10));
            testCase.verifyFalse(isfinite(app.RoiEditGeom.surface), "a mark was read off the old line");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'could not be measured');
        end

        function aLineMeasuredOnAnotherImageSaysSo(testCase)
            % Without its projection a line is measured on the composite, whose
            % gray levels are others: the plot and the status bar have to say so.
            [app, s] = testCase.openMeasured();
            % It is slide along the first half of the line and tissue along the rest.
            R = read_imagej_roi(s.roiPath);
            [x, y] = meshgrid(1:size(imread(s.projPath, 1), 2), 1:size(imread(s.projPath, 1), 1));
            along = (x - R.x1) * (R.x2 - R.x1) + (y - R.y1) * (R.y2 - R.y1);
            page = uint8(5 + 200 * (along > hypot(R.x2 - R.x1, R.y2 - R.y1)^2 / 2));
            imwrite(cat(3, page, page, page), fullfile(s.folder, s.stem + "_composite.png"));
            app.onLoadData();
            app.onResetFilters();
            s = testCase.selectForEdit(app, app.View.Stem == s.stem);
            said = 'Measured on the composite image, because';

            testCase.edit(app);
            testCase.changeWidth(app, 2);
            testCase.verifyEqual(string(app.StatusLevel), "info", char(app.StatusLabel.Text));
            testCase.verifyEqual(app.readProfile(app.selectedRows()).imageNote, "");
            testCase.verifyFalse(testCase.plotSays(app, said), "The ROI's own image is called another one");

            delete(s.projPath);
            testCase.changeWidth(app, 2);
            P = app.readProfile(app.selectedRows());
            testCase.assertTrue(P.hasData, char(P.message));
            testCase.verifySubstring(char(P.imageNote), said);
            testCase.verifyTrue(testCase.plotSays(app, said), "The plot does not name the image");
            testCase.verifyWarned(app, 'Sampling band of ROI', said);

            testCase.moveEnd(app);
            testCase.verifyWarned(app, said);
            testCase.verifyTrue(testCase.plotSays(app, said), "The plot does not name the image");

            app.onDetectSurface();
            testCase.verifyWarned(app, 'Marked the brain surface', said);

            G = app.RoiEditGeom;
            testCase.assertTrue(app.applyDrawnLine(s.stem, app.RoiEditKey, ...
                [G.x1, G.y1; G.x2, G.y2], G.strokeWidth));
            testCase.verifyWarned(app, 'Drew ROI', said);

            % The file's own profile is not of the composite.
            app.onRevertRoiEdits();
            testCase.verifyEqual(app.readProfile(app.selectedRows()).imageNote, "");
            testCase.verifyFalse(testCase.plotSays(app, said), "The note outlived the edit");
        end

        function removeRoiMovesItsFilesAndNoOthers(testCase)
            [app, s, rootPath] = testCase.openWithSecondRoi();
            testCase.markOnDisk(s);
            before = testCase.contents(s);
            other = testCase.contents(s.other);
            catalog = app.Catalog;

            testCase.answerWith(app, "Cancel");
            app.onRemoveRoi();
            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifyEqual(testCase.Defaults, "Cancel");
            for file = [s.roiPath, s.valuesPath, s.surfacePath]
                testCase.verifySubstring(char(testCase.Asked), char(BrowserRoiFeaturesTest.fileName(file)));
            end
            testCase.verifyEqual(testCase.contents(s), before, "Cancel removed a file");
            testCase.verifyTrue(isequaln(app.Catalog, catalog), "Cancel changed the catalog");

            testCase.answerWith(app, "Remove");
            app.onRemoveRoi();
            testCase.verifyEqual(string(app.StatusLevel), "success", char(app.StatusLabel.Text));

            testCase.verifyFalse(any(isfile([s.roiPath, s.valuesPath, s.surfacePath])));
            testCase.verifyEqual(testCase.contents(s.other), other, "the other ROI changed");
            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 3);
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "_roi.roi."))), before{1});
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "values.csv."))), before{2});
            testCase.verifyEqual(testCase.readBytes(copies(contains(copies, "_surface.json."))), before{3});

            % In memory, and as the folder reads.
            row = app.View(app.View.Stem == s.stem, :);
            C = build_histology_image_catalog(rootPath);
            onDisk = C(C.Stem == s.stem, :);
            testCase.verifyEqual(string(row.RoiKeys{1}), s.other.key);
            testCase.verifyEqual(string(onDisk.RoiKeys{1}), s.other.key, "the folder still lists the ROI");
            for name = ["NRois", "NProfiles", "ROI", "RoiPath", "Status"]
                testCase.verifyEqual(row.(name), onDisk.(name), name);
            end
            for name = ["RoiPaths", "RoiValues", "ValuesPaths", "ROILabels"]
                testCase.verifyEqual(row.(name){1}, onDisk.(name){1}, name);
            end
            testCase.verifyFalse(any(string(app.Data.combined.SourceFilePath) == s.valuesPath));
            index = find(app.View.Stem == s.stem, 1);
            testCase.verifyEqual(string(app.CatalogTable.Data.ROI(index)), app.describeRoiList(row));

            rec = testCase.lastRecord(fullfile(s.folder, ".roi_backup", ".provenance"), "roi_remove");
            testCase.verifyEqual(sort(string({rec.removed.path})), ...
                sort([s.roiPath, s.valuesPath, s.surfacePath]));
        end

        function theOnlyRoiCanBeRemoved(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);     % open, with nothing unsaved
            testCase.answerWith(app, "Remove");
            app.runShortcut("removeRoi");

            row = app.View(app.View.Stem == s.stem, :);
            testCase.verifyEqual([row.NRois, row.NProfiles], [0 0]);
            testCase.verifyEqual([row.ROI, row.RoiPath, row.Status], ["", "", "image only"]);
            testCase.verifyEqual(app.RoiEditStem, "", "an edit stayed open on a line that is gone");

            testCase.Asked = strings(0, 1);
            app.onRemoveRoi();
            testCase.verifyEmpty(testCase.Asked);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'no ROI to remove');
        end

        function aRoiWithAFileAlreadyGoneIsRemoved(testCase)
            [app, s] = testCase.openMeasured();
            delete(s.roiPath);
            bytes = testCase.readBytes(s.valuesPath);

            testCase.answerWith(app, "Remove");
            app.onRemoveRoi();

            testCase.assertNumElements(testCase.Asked, 1);
            testCase.verifySubstring(char(testCase.Asked), 'no longer on disk');
            testCase.verifyEqual(string(app.StatusLevel), "success", char(app.StatusLabel.Text));
            row = app.View(app.View.Stem == s.stem, :);
            testCase.verifyEqual([row.NRois, row.NProfiles], [0 0], "the table still lists the ROI");
            testCase.verifyEqual(row.RoiPath, "");
            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 1);
            testCase.verifyEqual(testCase.readBytes(copies), bytes);
        end

        function aRemovedRoiCanBeAddedAgain(testCase)
            [app, s, rootPath] = testCase.openMeasured();
            testCase.answerWith(app, "Remove");
            app.onRemoveRoi();
            testCase.assertFalse(isfile(s.roiPath));

            app.onAddRoi();

            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            testCase.verifyEqual(app.RoiEditKey, "A");
            C = build_histology_image_catalog(rootPath);
            onDisk = C(C.Stem == s.stem, :);
            shown = app.View(app.View.Stem == s.stem, :);
            testCase.verifyEqual(onDisk.NRois, 1);
            testCase.verifyEqual(shown.RoiPaths{1}, onDisk.RoiPaths{1});
            testCase.verifyEqual(shown.RoiValues{1}, onDisk.RoiValues{1});
            testCase.verifyNumElements(testCase.backups(s), 2, "the copies of the removed ROI changed");
        end

        function aRemovalThatFailsRestoresEverything(testCase)
            fallback = histdb_test_fallback(); %#ok<NASGU> A run that changed nothing is recorded there.
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s);
            before = testCase.contents(s);
            catalog = app.Catalog;
            combined = app.Data.combined;

            testCase.answerWith(app, "Remove");
            app.onRemoveRoi(MoveFcn = ...
                @(varargin) BrowserRoiFeaturesTest.moveUnless(s.surfacePath, varargin{:}));

            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifyEqual(testCase.contents(s), before, "a failed removal left a file out");
            testCase.verifyEmpty(dir(fullfile(s.folder, "*.removed")));
            testCase.verifyTrue(isequaln(app.Catalog, catalog), "a failed removal changed the catalog");
            testCase.verifyTrue(isequaln(app.Data.combined, combined));
        end

        function removingWaitsForUnsavedWork(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);
            testCase.edit(app);

            app.RoiPlacing = true;
            app.onRemoveRoi();
            app.RoiPlacing = false;
            testCase.verifyEqual(string(app.StatusLevel), "warning");

            testCase.moveEnd(app);
            app.onRemoveRoi();
            testCase.verifySubstring(char(app.StatusLabel.Text), 'unsaved');
            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyTrue(app.RoiEditDirty);
            testCase.verifyEmpty(testCase.Asked);
        end

        function saveAndNextOpensTheSameRoi(testCase)
            [app, s, here] = testCase.openAbove(true);
            next = string(app.View.Stem(here + 1));
            before = testCase.contents(s);
            testCase.edit(app);
            key = app.RoiEditKey;
            testCase.moveEnd(app);

            testCase.pressKey(app, "s", ["control", "shift"]);

            testCase.verifyNotEqual(testCase.contents(s), before, "the edit was not saved");
            testCase.verifyEqual(app.Selection, here + 1);
            testCase.verifyEqual(app.RoiEditStem, next, char(app.StatusLabel.Text));
            testCase.verifyEqual(app.RoiEditKey, key);
            testCase.verifyFalse(app.RoiEditDirty, "opening the next ROI changed it");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Saved ROI');
        end

        function saveAndNextMakesNothing(testCase)
            [app, s, here, rootPath] = testCase.openAbove(false);
            next = string(app.View.Stem(here + 1));
            before = BrowserRoiFeaturesTest.filesOf(rootPath, next);
            unsaved = testCase.contents(s);
            testCase.edit(app);
            testCase.moveEnd(app);

            app.onSaveAndNext();

            now = testCase.contents(s);
            testCase.verifyNotEqual(now{1}, unsaved{1}, "the line was not saved");
            testCase.verifyNotEqual(now{2}, unsaved{2}, "the profile was not saved");
            testCase.verifyEqual(app.Selection, here + 1);
            testCase.verifyEqual(app.RoiEditStem, "", "an edit was opened with no line to edit");
            testCase.verifyEqual(BrowserRoiFeaturesTest.filesOf(rootPath, next), before, ...
                "arriving at a section wrote a file");
            testCase.verifyEqual(app.View.NRois(here + 1), 0);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'no ROI yet');
        end

        function saveAndNextSaysWhatWasWritten(testCase)
            [app, s] = testCase.openAbove(true);

            % A band wider than the image, and no profile of it yet.
            R = read_imagej_roi(s.roiPath);
            write_imagej_roi(s.roiPath, struct("x1", R.x1, "y1", R.y1, "x2", R.x2, "y2", R.y2, ...
                "strokeWidth", 200));
            delete(s.valuesPath);
            testCase.edit(app);
            testCase.assertFalse(app.RoiEditDirty);

            app.onSaveAndNext();

            testCase.verifyTrue(isfile(s.valuesPath));
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Saved ROI');
            testCase.verifySubstring(char(app.StatusLabel.Text), 'outside the image');
            testCase.verifyEqual(string(app.StatusLevel), "warning");
        end

        function saveAndNextSaysWhenNothingWasWritten(testCase)
            [app, s, here] = testCase.openAbove(true);
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.placeMark(app, 6);
            app.onClearSurface();
            testCase.assertTrue(app.RoiEditDirty);

            app.onSaveAndNext();

            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyEqual(app.Selection, here + 1);
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Nothing changed');
            testCase.verifyFalse(contains(app.StatusLabel.Text, "Saved ROI"));
        end

        function saveAndNextStaysWhenTheSaveFails(testCase)
            fallback = histdb_test_fallback(); %#ok<NASGU> A run that changed nothing is recorded there.
            [app, s, here] = testCase.openAbove(true);
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.moveEnd(app);
            mkdir(s.valuesPath + ".partial");

            app.onSaveAndNext();

            testCase.verifyEqual(app.Selection, here);
            testCase.verifyEqual(app.RoiEditStem, s.stem);
            testCase.verifyTrue(app.RoiEditDirty);
            testCase.verifyEqual(string(app.StatusLevel), "error");
            testCase.verifyEqual(testCase.contents(s), before);
        end

        function saveAndNextStaysAtTheLastRow(testCase)
            [app, s] = testCase.openMeasured();
            app.View = app.View(app.View.Stem == s.stem, :);
            app.writeCatalogTable();
            testCase.selectStem(app, s.stem);
            testCase.edit(app);
            testCase.moveEnd(app);

            app.onSaveAndNext();

            testCase.verifyFalse(app.RoiEditDirty);
            testCase.verifyEqual(app.RoiEditStem, s.stem, "the edit was closed");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'last section');
        end

        function undoPutsAllThreeFilesBack(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s);
            before = testCase.contents(s);
            combined = app.Data.combined;
            samples = combined(string(combined.SourceFilePath) == s.valuesPath, :);
            testCase.assertGreaterThan(height(samples), 0);

            testCase.edit(app);
            geometry = app.RoiEditGeom;
            testCase.moveEnd(app);
            app.onSurfaceEditChanged([geometry.x1, geometry.y1], true);
            app.onSaveRoiEdits();
            saved = testCase.contents(s);
            for iFile = 1:3
                testCase.assertNotEqual(saved{iFile}, before{iFile});
            end

            app.onUndoLastSave();

            testCase.verifyEqual(string(app.StatusLevel), "success", char(app.StatusLabel.Text));
            testCase.verifyEqual(testCase.contents(s), before, "the files are not what they were");
            testCase.verifyTrue(isequaln(app.RoiEditGeom, geometry), "the open edit shows another line");
            testCase.verifyFalse(app.RoiEditDirty);
            now = app.Data.combined(string(app.Data.combined.SourceFilePath) == s.valuesPath, :);
            testCase.verifyTrue(isequaln(now, samples), "the loaded profile is not the one restored");

            % What the undo replaced has copies of its own.
            copies = testCase.backups(s);
            testCase.assertNumElements(copies, 6);
            held = arrayfun(@(file) testCase.readBytes(file), copies, UniformOutput = false);
            for iFile = 1:3
                testCase.verifyTrue(any(cellfun(@(bytes) isequal(bytes, saved{iFile}), held)));
            end

            rec = testCase.lastRecord(fullfile(s.folder, ".provenance"), "roi_undo");
            testCase.verifyEqual(sort(string({rec.outputs.path})), ...
                sort([s.roiPath, s.valuesPath, s.surfacePath]));

            app.onUndoLastSave();
            testCase.verifySubstring(char(app.StatusLabel.Text), 'no ROI save to undo');
            testCase.verifyEqual(testCase.contents(s), before);
        end

        function undoPutsAMarkSavedAloneBack(testCase)
            [app, s] = testCase.openMeasured();
            testCase.markOnDisk(s);
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.placeMark(app, 9);
            app.onSaveRoiEdits();
            saved = testCase.contents(s);
            testCase.assertEqual(saved(1:2), before(1:2));
            testCase.assertNotEqual(saved{3}, before{3});

            app.onUndoLastSave();

            testCase.verifyEqual(string(app.StatusLevel), "success", char(app.StatusLabel.Text));
            testCase.verifyEqual(testCase.contents(s), before);
            testCase.verifyEqual(app.RoiEditGeom.surface, 5, "AbsTol", 1e-6);
        end

        function undoRefusesWhenTheFilesChangedAgain(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);
            app.onSaveRoiEdits();
            BrowserRoiFeaturesTest.appendTo(s.valuesPath, uint8(sprintf('9999.0000,1\n')));
            changed = testCase.contents(s);

            app.onUndoLastSave();

            testCase.verifyEqual(testCase.contents(s), changed, "an undo replaced newer work");
            testCase.verifyEqual(string(app.StatusLevel), "warning");
            testCase.verifySubstring(char(app.StatusLabel.Text), ...
                char(BrowserRoiFeaturesTest.fileName(s.valuesPath)));
        end

        function undoRefusesOverUnsavedWorkAndAfterALoad(testCase)
            [app, s] = testCase.openMeasured();
            testCase.edit(app);
            testCase.moveEnd(app);
            app.onSaveRoiEdits();
            saved = testCase.contents(s);

            testCase.moveEnd(app);
            app.onUndoLastSave();
            testCase.verifySubstring(char(app.StatusLabel.Text), 'unsaved');
            testCase.verifyEqual(testCase.contents(s), saved);

            app.onRevertRoiEdits();
            app.onLoadData();
            app.onUndoLastSave();
            testCase.verifySubstring(char(app.StatusLabel.Text), 'no ROI save to undo');
            testCase.verifyEqual(testCase.contents(s), saved);
        end

        function undoTakesOutWhatTheSaveCreated(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);
            catalog = app.Catalog;
            app.onAddRoi();
            entry = app.roiEntry(app.editedRow(), app.RoiEditKey);
            testCase.assertTrue(isfile(entry.roiPath) && isfile(entry.valuesPath), ...
                char(app.StatusLabel.Text));

            app.onUndoLastSave();

            testCase.verifyEqual(string(app.StatusLevel), "success", char(app.StatusLabel.Text));
            testCase.verifyFalse(isfile(entry.roiPath) || isfile(entry.valuesPath));
            testCase.verifyEqual(app.RoiEditStem, "", "an edit stayed open on a line that is gone");
            testCase.verifyTrue(isequaln(app.Catalog, catalog), "the catalog still lists the ROI");
            testCase.verifyEqual(testCase.contents(s), before);
        end

        function keysWaitForALoad(testCase)
            [app, s] = testCase.openMeasured();
            before = testCase.contents(s);
            testCase.edit(app);
            testCase.moveEnd(app);
            selection = app.Selection;

            app.Loading = true;
            testCase.pressKey(app, "s", "control");
            testCase.pressKey(app, "z", "control");
            testCase.pressKey(app, "downarrow", "control");
            testCase.verifyEqual(testCase.contents(s), before, "a key saved during a load");
            testCase.verifyTrue(app.RoiEditDirty, "a key reverted during a load");
            testCase.verifyEqual(app.Selection, selection);
            testCase.verifyEmpty(testCase.Asked);

            testCase.answerWith(app, "Discard");
            testCase.pressKey(app, "escape", strings(1, 0));
            app.Loading = false;
            testCase.verifyEqual(app.RoiEditStem, "", "Escape was ignored during a load");
        end

        function refusedKeysSayWhatToPressFirst(testCase)
            app = testCase.openMeasured();

            for action = ["saveRoi", "saveAndNext", "detectSurface", "markSurface"]
                app.setStatus("before");
                app.runShortcut(action);
                testCase.verifyEqual(string(app.StatusLevel), "warning", action);
                testCase.verifySubstring(char(app.StatusLabel.Text), 'Edit ROI (Ctrl+E)');
            end
        end

        function aPictureOfAnotherShapeIsNamedAsTheReason(testCase)
            [app, ~] = testCase.openBrowser();
            index = find(app.View.MidPath ~= "" & app.View.NRois == 1, 1, "last");
            delete(app.View.MidPath(index));
            imwrite(repmat(uint8(0:95), 96, 1), app.View.MidPath(index));
            testCase.selectForEdit(app, (1:height(app.View))' == index);
            testCase.edit(app);

            app.VariantDropDown.Value = "mid";
            app.onSelectionChanged();

            testCase.verifySubstring(char(app.StatusLabel.Text), 'Set Image to Projection');
            testCase.verifyFalse(contains(app.StatusLabel.Text, "Max tiles"));
        end
    end

    methods (Access = private)
        function [app, s, rootPath] = openMeasured(testCase)
            %OPENMEASURED A browser with one measured section with one ROI, A, selected.
            [app, rootPath] = testCase.openBrowser();
            s = testCase.selectForEdit(app, app.View.NRois == 1 & app.View.NProfiles == 1 ...
                & app.View.ROI == "A");
        end

        function [app, s, rootPath] = openWithSecondRoi(testCase)
            %OPENWITHSECONDROI A section whose unlabelled .roi is shown as ACx, with an ROI added.
            [app, rootPath] = testCase.openBrowser();
            s = testCase.selectForEdit(app, app.View.NRois == 1 & app.View.ROI == "ACx");
            testCase.assertTrue(endsWith(s.roiPath, "_proj_roi.roi"));

            app.onAddRoi();
            testCase.assertFalse(app.RoiEditDirty, char(app.StatusLabel.Text));
            key = app.RoiEditKey;
            entry = app.roiEntry(app.editedRow(), key);
            app.exitRoiEdit(false);
            app.ActiveRoiKey = "ACx";

            s.other = struct("key", key, "roiPath", entry.roiPath, "valuesPath", entry.valuesPath, ...
                "surfacePath", string(surface_mark_path(entry.roiPath)));
        end

        function [app, s, here, rootPath] = openAbove(testCase, nextHasIt)
            %OPENABOVE A section selected whose next row has the same ROI, or no ROI at all.
            [app, rootPath] = testCase.openBrowser();
            V = app.View;
            wanted = false(height(V), 1);

            for iRow = 1:height(V) - 1
                if nextHasIt
                    wanted(iRow) = V.NRois(iRow) == 1 && V.NRois(iRow + 1) == 1 ...
                        && V.ROI(iRow) == V.ROI(iRow + 1);
                else
                    wanted(iRow) = V.NRois(iRow) == 1 && V.NRois(iRow + 1) == 0;
                end
            end

            here = find(wanted, 1);
            s = testCase.selectForEdit(app, wanted);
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

        function moveEnd(testCase, app)
            %MOVEEND Drag the far end 4 px toward the start, so a mark near the start stays on.
            G = app.RoiEditGeom;
            unit = [G.x2 - G.x1, G.y2 - G.y1] / hypot(G.x2 - G.x1, G.y2 - G.y1);
            app.onRoiEditChanged([G.x1, G.y1; [G.x2, G.y2] - 4 * unit], true);
            testCase.assertTrue(app.RoiEditDirty);
        end

        function changeWidth(~, app, step)
            %CHANGEWIDTH Widen the sampling band by STEP px, as typing in its field does.
            app.RoiWidthField.Value = app.RoiEditGeom.strokeWidth + step;
            app.onRoiWidthChanged();
        end

        function tf = plotSays(~, app, words)
            %PLOTSAYS Whether the notes on the profile plot hold WORDS.
            shown = findobj(app.ProfileAxes, Type = "text");
            tf = any(arrayfun(@(t) any(contains(string(t.String), words)), shown));
        end

        function verifyWarned(testCase, app, varargin)
            %VERIFYWARNED The status bar warns, in each of these words.
            testCase.verifyEqual(string(app.StatusLevel), "warning", char(app.StatusLabel.Text));
            for iPart = 1:numel(varargin)
                testCase.verifySubstring(char(app.StatusLabel.Text), varargin{iPart});
            end
        end

        function placeMark(testCase, app, offset)
            %PLACEMARK Drag the surface mark to OFFSET px along the line.
            G = app.RoiEditGeom;
            unit = [G.x2 - G.x1, G.y2 - G.y1] / hypot(G.x2 - G.x1, G.y2 - G.y1);
            app.onSurfaceEditChanged([G.x1, G.y1] + offset * unit, true);
            testCase.assertEqual(app.RoiEditGeom.surface, offset, "AbsTol", 1e-6);
        end

        function markOnDisk(~, s)
            %MARKONDISK Write a sidecar 5 px along the line.
            R = read_imagej_roi(s.roiPath);
            write_surface_mark(s.surfacePath, struct("x1", R.x1, "y1", R.y1, ...
                "x2", R.x2, "y2", R.y2, "surface", 5, "surfaceSource", "manual"));
        end

        function doubleTheProfile(~, s)
            %DOUBLETHEPROFILE Make the values something no measurement here would write.
            T = readtable(s.valuesPath);
            write_values_csv(s.valuesPath, T.distance_pixel_index, 2 * T.intensity + 1);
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

        function copies = backups(~, s)
            listing = dir(fullfile(s.folder, ".roi_backup", "*.bak"));
            copies = string(fullfile({listing.folder}, {listing.name}));
        end

        function rec = lastRecord(testCase, folder, step)
            %LASTRECORD The newest provenance record of one step in a folder.
            listing = dir(fullfile(folder, "*_" + step + "_*.json"));
            testCase.assertNotEmpty(listing, "no record of " + step + " in " + folder);
            [~, order] = sort([listing.datenum]);
            file = listing(order(end));
            rec = jsondecode(fileread(fullfile(file.folder, file.name)));
        end

        function answerWith(testCase, app, reply)
            testCase.Asked = strings(0, 1);
            testCase.Defaults = strings(0, 1);
            app.ConfirmFcn = @(varargin) testCase.answer(reply, varargin{:});
        end

        function reply = answer(testCase, reply, message, ~, ~, defaultOption, ~)
            testCase.Asked(end + 1, 1) = message;
            testCase.Defaults(end + 1, 1) = defaultOption;
        end

        function reply = unexpected(testCase, message)
            testCase.Asked(end + 1, 1) = message;
            testCase.verifyFail("The browser asked: " + message);
            reply = "Cancel";
        end
    end

    methods (Static, Access = private)
        function [ok, message] = moveUnless(refused, source, destination, varargin)
            %MOVEUNLESS Move a file, except the one a program is said to hold open.
            if string(source) == refused
                ok = false;
                message = 'it is held open';
                return
            end

            [ok, message] = movefile(source, destination, varargin{:});
        end

        function appendTo(file, bytes)
            fid = fopen(file, "a");
            assert(fid >= 0, "Could not open %s", file);
            closeFile = onCleanup(@() fclose(fid));
            fwrite(fid, bytes, "uint8");
        end

        function name = fileName(file)
            [~, base, ext] = fileparts(file);
            name = base + ext;
        end

        function files = filesOf(rootPath, stem)
            %FILESOF Path and bytes of every file under the root that belongs to one section.
            listing = dir(fullfile(rootPath, "**", stem + "*"));
            listing = listing(~[listing.isdir]);
            paths = sort(string(fullfile({listing.folder}, {listing.name})));
            files = [cellstr(paths); ...
                arrayfun(@(file) BrowserTestCase.readBytes(file), paths, UniformOutput = false)];
        end
    end
end
