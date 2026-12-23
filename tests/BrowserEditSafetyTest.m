classdef BrowserEditSafetyTest < BrowserTestCase
    %BROWSEREDITSAFETYTEST An unsaved ROI edit is lost only when the user discards it.
    %   Each way out of an edit is taken with ConfirmFcn answering the
    %   question: another section, a filter, a load and the window's close. The
    %   questions are recorded, so a test can also say that none was asked.
    %
    %   See also BROWSERTESTCASE, HISTOLOGYIMAGEBROWSER.

    methods (Test)
        function cancelKeepsTheEditWhenAnotherSectionIsSelected(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");
            selection = app.Selection;
            editor = app.RoiEditor;

            app.CatalogTable.Selection = BrowserEditSafetyTest.otherRow(app, stem);
            app.onSelectionChanged();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(app.Selection, selection, "The selection did not go back");
            testCase.verifyEqual(app.CatalogTable.Selection(:), selection(:), ...
                "The table highlights another section than the one being edited");
            testCase.verifyTrue(isvalid(editor) && isequal(app.RoiEditor, editor), ...
                "The draggable line went although the edit stayed");
        end

        function failedSaveKeepsTheEditWhenAnotherSectionIsSelected(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            testCase.blockValuesFile(app, stem);
            asked = BrowserEditSafetyTest.answerWith(app, "Save");
            selection = app.Selection;

            app.CatalogTable.Selection = BrowserEditSafetyTest.otherRow(app, stem);
            app.onSelectionChanged();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(app.Selection, selection, "The selection did not go back");
            testCase.verifyEqual(app.StatusLevel, "error", "The status bar does not say the save failed");
        end

        function discardMovesToTheOtherSection(testCase)
            [app, stem] = testCase.openDirtyEdit();
            [roiPath, valuesPath] = BrowserEditSafetyTest.editedFiles(app);
            roiBytes = testCase.readBytes(roiPath);
            valuesBytes = testCase.readBytes(valuesPath);
            asked = BrowserEditSafetyTest.answerWith(app, "Discard");
            other = BrowserEditSafetyTest.otherRow(app, stem);

            app.CatalogTable.Selection = other;
            app.onSelectionChanged();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEqual(app.RoiEditStem, "", "Discard left the edit open");
            testCase.verifyEqual(app.Selection, other, "Discard did not move to the other section");
            testCase.verifyEqual(testCase.readBytes(roiPath), roiBytes, "Discard wrote the .roi file");
            testCase.verifyEqual(testCase.readBytes(valuesPath), valuesBytes, "Discard wrote the values file");
        end

        function saveWritesTheEditAFilterWouldHide(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            [roiPath, valuesPath] = BrowserEditSafetyTest.editedFiles(app);
            valuesBytes = testCase.readBytes(valuesPath);
            asked = BrowserEditSafetyTest.answerWith(app, "Save");

            app.StainList.Value = {'NeuN-DAPI'};
            app.applyFilters();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEqual(app.RoiEditStem, "", "The saved edit was left open");
            testCase.verifyEqual(unique(app.View.Stain), "NeuN-DAPI", "The filter was not applied");
            testCase.verifyFalse(any(app.View.Stem == stem), "The filter kept the edited section");

            saved = read_imagej_roi(roiPath);
            testCase.verifyEqual(double([saved.x1, saved.y1, saved.x2, saved.y2]), ...
                [geometry.x1, geometry.y1, geometry.x2, geometry.y2], ...
                "The .roi file does not hold the line that was saved");
            testCase.verifyNotEqual(testCase.readBytes(valuesPath), valuesBytes, ...
                "The values file was not remeasured under the moved line");
        end

        function cancelPutsTheFiltersBack(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            app.ProfileOnlyCheck.Value = true;
            app.applyFilters();
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");
            stems = app.View.Stem;

            app.StainList.Value = {'NeuN-DAPI'};
            app.applyFilters();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(app.View.Stem, stems, "The filter was applied after Cancel");
            testCase.verifyEmpty(app.StainList.Value, "The stain list still shows the filter");
            testCase.verifyTrue(logical(app.ProfileOnlyCheck.Value), ...
                "A filter that was already in force was dropped");
            testCase.verifyEqual(app.StatusLevel, "warning", "Nothing says the filter was not applied");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Filters not applied');
        end

        function failedSavePutsTheFiltersBack(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            testCase.blockValuesFile(app, stem);
            BrowserEditSafetyTest.answerWith(app, "Save");
            stems = app.View.Stem;

            app.StainList.Value = {'NeuN-DAPI'};
            app.applyFilters();

            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(app.View.Stem, stems, "The filter was applied after a failed save");
            testCase.verifyEmpty(app.StainList.Value, "The stain list still shows the filter");
        end

        function searchMatchingNothingAsksFirst(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");
            stems = app.View.Stem;

            app.SearchField.Value = 'nosuchsectionanywhere';
            app.applyFilters();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(app.View.Stem, stems, "The search was applied after Cancel");
            testCase.verifyEqual(string(app.SearchField.Value), "", "The search box was not put back");
        end

        function filterThatKeepsTheSectionAsksNothing(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");

            app.StainList.Value = {'WFA-PV'};
            app.applyFilters();

            testCase.verifyEqual(double(asked.Count), 0, "A filter that keeps the section asked about it");
            testCase.verifyEqual(unique(app.View.Stain), "WFA-PV", "The filter was not applied");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(string(app.selectedRows().Stem), stem, ...
                "The edited section did not stay selected");
            testCase.verifyTrue(~isempty(app.RoiEditor) && isvalid(app.RoiEditor), ...
                "The redraw left the edit without its draggable line");
        end

        function filterKeepsTheSelectedSections(testCase)
            app = testCase.openBrowser();
            stems = app.View.Stem(app.View.Stain == "WFA-PV");
            wanted = stems([2 3]);
            app.CatalogTable.Selection = find(ismember(app.View.Stem, wanted)).';
            app.onSelectionChanged();

            app.StainList.Value = {'WFA-PV'};
            app.applyFilters();
            testCase.verifyEqual(sort(string(app.selectedRows().Stem)), sort(wanted), ...
                "The selected sections did not stay selected");

            app.StainList.Value = {'NeuN-DAPI'};
            app.applyFilters();
            testCase.verifyEqual(app.Selection, 1, ...
                "The first row was not selected when no selected section passed");
        end

        function editedRowComesFromTheCatalogWhenTheViewLacksIt(testCase)
            [app, stem] = testCase.openDirtyEdit();

            app.View = app.View(app.View.Stem ~= stem, :);

            row = app.editedRow();
            testCase.assertEqual(height(row), 1, "The edited section was not found");
            testCase.verifyEqual(string(row.Stem), stem);
        end

        function cancelStopsALoad(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");
            app.Catalog.Notes(1) = "from before the load";

            app.onLoadData();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(string(app.Catalog.Notes(1)), "from before the load", ...
                "The dataset was loaded again after Cancel");
        end

        function cancelKeepsTheWindow(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");

            app.onCloseRequest();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.assertTrue(isvalid(app.Fig), "The window closed after Cancel");
            testCase.verifyEditOpen(app, stem, geometry);
        end

        function discardClosesTheWindow(testCase)
            app = testCase.openDirtyEdit();
            [roiPath, valuesPath] = BrowserEditSafetyTest.editedFiles(app);
            roiBytes = testCase.readBytes(roiPath);
            valuesBytes = testCase.readBytes(valuesPath);
            asked = BrowserEditSafetyTest.answerWith(app, "Discard");

            app.onCloseRequest();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about once");
            testCase.verifyFalse(isvalid(app.Fig), "The window stayed after Discard");
            testCase.verifyEqual(testCase.readBytes(roiPath), roiBytes, "Discard wrote the .roi file");
            testCase.verifyEqual(testCase.readBytes(valuesPath), valuesBytes, "Discard wrote the values file");
        end

        function anErrorInTheQuestionStillClosesTheWindow(testCase)
            app = testCase.openDirtyEdit();
            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) BrowserEditSafetyTest.failToAnswer(asked, varargin);

            app.onCloseRequest();

            testCase.verifyEqual(double(asked.Count), 1, "The unsaved edit was not asked about");
            testCase.verifyFalse(isvalid(app.Fig), "A question that failed trapped the window open");
        end

        function cleanEditClosesWithoutAQuestion(testCase)
            app = testCase.openDirtyEdit();
            app.onRevertRoiEdits();
            testCase.assertFalse(app.RoiEditDirty, "Revert left the edit unsaved");
            asked = BrowserEditSafetyTest.answerWith(app, "Cancel");

            app.onCloseRequest();

            testCase.verifyEqual(double(asked.Count), 0, "A clean edit was asked about");
            testCase.verifyFalse(isvalid(app.Fig), "The window stayed with nothing unsaved");
        end

        function noShortcutRunsWhilePlacing(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();
            asked = BrowserEditSafetyTest.answerWith(app, "Discard");
            key = app.RoiEditKey;
            selection = app.Selection;

            app.RoiPlacing = true;
            testCase.pressKey(app, "n", "control");
            testCase.pressKey(app, "z", "control");
            testCase.pressKey(app, "downarrow", "control");
            testCase.pressKey(app, "escape", strings(1, 0));
            app.RoiPlacing = false;

            testCase.verifyEqual(double(asked.Count), 0, "A key pressed while placing reached the edit");
            testCase.verifyEditOpen(app, stem, geometry);
            testCase.verifyEqual(app.RoiEditKey, key, "A key pressed while placing changed the ROI");
            testCase.verifyEqual(app.Selection, selection, "A key pressed while placing moved the selection");

            testCase.pressKey(app, "escape", strings(1, 0));
            testCase.verifyEqual(double(asked.Count), 1, "Escape did not leave the edit after the placement");
            testCase.verifyEqual(app.RoiEditStem, "", "Escape and Discard left the edit open");
        end

        function undoInTheSearchBoxLeavesTheEdit(testCase)
            [app, stem, geometry] = testCase.openDirtyEdit();

            testCase.pressKey(app, "f", "control");
            testCase.pressKey(app, "z", "control");

            testCase.verifyEditOpen(app, stem, geometry);
        end

        function titleMarksAnUnsavedEdit(testCase)
            % Opened and moved, and nothing else asks for the title.
            app = testCase.openDirtyEdit();

            testCase.verifyTrue(startsWith(app.Fig.Name, "* "), "The title does not mark the unsaved edit");
            testCase.verifyTrue(contains(app.Fig.Name, app.RootPath), "The title lost the root folder");

            app.refreshDatasetMenu();
            testCase.verifyTrue(startsWith(app.Fig.Name, "* "), "The Dataset menu took the mark off");

            app.exitRoiEdit(false);
            testCase.verifyFalse(startsWith(app.Fig.Name, "* "), "The mark outlived the edit");
            testCase.verifyTrue(contains(app.Fig.Name, app.RootPath), "The title lost the root folder");
        end
    end

    methods (Access = private)
        function [app, stem, geometry] = openDirtyEdit(testCase)
            %OPENDIRTYEDIT A browser with a moved, unsaved line on its second WFA-PV section.
            % Not the first row, so a selection that fell back to row 1 shows.
            testCase.requireRoiEditing();
            app = testCase.openBrowser();
            app.MaxTilesField.Value = 1;

            rows = find(app.View.Stain == "WFA-PV" & app.View.RoiPath ~= "" ...
                & isfile(app.View.RoiPath), 2);
            testCase.assertNumElements(rows, 2, "The dataset lacks two WFA-PV sections with a line");
            stem = string(app.View.Stem(rows(2)));
            testCase.selectStem(app, stem);

            app.EditRoiButton.Value = true;
            app.onToggleEditRoi();
            testCase.assertEqual(app.RoiEditStem, stem, "The edit did not open");

            G = app.RoiEditGeom;
            app.onRoiEditChanged([G.x1, G.y1 + 5; G.x2, G.y2], true);
            testCase.assertTrue(app.RoiEditDirty, "Moving the line did not mark the edit unsaved");
            geometry = app.RoiEditGeom;
        end

        function verifyEditOpen(testCase, app, stem, geometry)
            %VERIFYEDITOPEN The edit is still open, unsaved and where it was left.
            testCase.verifyEqual(app.RoiEditStem, stem, "The edit was closed");
            testCase.verifyTrue(app.RoiEditDirty, "The edit no longer counts as unsaved");
            testCase.verifyTrue(isequaln(app.RoiEditGeom, geometry), "The edited line changed");
            testCase.verifyTrue(logical(app.EditRoiButton.Value), "The Edit ROI button came up");
        end

        function blockValuesFile(testCase, app, stem)
            %BLOCKVALUESFILE Send the section's values file where none can be written.
            % Its folder is a regular file, which no permission gets around.
            blocker = string(tempname);
            fid = fopen(blocker, "w");
            testCase.assertGreaterThanOrEqual(fid, 0, "Could not make the blocking file");
            fclose(fid);
            testCase.addTeardown(@() delete(blocker));

            V = app.View;
            index = find(V.Stem == stem, 1);
            paths = string(V.RoiValues{index});
            paths(:) = fullfile(blocker, "values.csv");
            V.RoiValues{index} = paths;
            app.View = V;
        end
    end

    methods (Static)
        function asked = answerWith(app, reply)
            %ANSWERWITH Answer every question with REPLY; a map holding one entry per question.
            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) BrowserEditSafetyTest.record(asked, reply, varargin);
        end

        function reply = record(asked, reply, question)
            %RECORD Keep one question; containers.Map is a handle, so the test sees it.
            asked(double(asked.Count) + 1) = question; %#ok<NASGU>
        end

        function reply = failToAnswer(asked, question)
            %FAILTOANSWER Keep the question, then fail as a dialog that cannot open does.
            reply = BrowserEditSafetyTest.record(asked, "", question); %#ok<NASGU>
            error("BrowserEditSafetyTest:NoAnswer", "No answer");
        end

        function row = otherRow(app, stem)
            %OTHERROW The first row that is not the section STEM.
            row = find(app.View.Stem ~= stem, 1);
        end

        function [roiPath, valuesPath] = editedFiles(app)
            %EDITEDFILES The two files the open edit is saved to.
            entry = app.roiEntry(app.editedRow(), app.RoiEditKey);
            roiPath = string(entry.roiPath);
            valuesPath = string(entry.valuesPath);
        end
    end
end
