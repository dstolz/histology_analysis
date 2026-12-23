classdef BrowserWorklistTest < BrowserTestCase
    %BROWSERWORKLISTTEST What is left to do in a stack, and what the catalog found.
    %   The Show choice, the filter lists' "(none)" entry, the search, the order
    %   of the Sections table, its note columns, and what an empty plot says.
    %   Expected sections are worked out from the files on disk, or known from
    %   MAKE_TEST_DATASET, never from the filter.
    %
    %   See also MAKE_TEST_DATASET, BROWSERROISAVETEST.

    methods (Test)
        function eachShowChoiceListsItsSections(testCase)
            [app, rootPath, metadataCSV] = testCase.openBrowser();
            stems = string(app.Catalog.Stem);
            measured = string(app.View.Stem(app.View.NRois == 1));
            testCase.assertNumElements(measured, 6);

            % One line without a profile, one with a surface mark, one section
            % with a second profile of its key, one with two tracker rows.
            [~, valuesPath] = BrowserWorklistTest.filesOf(app, measured(1));
            delete(valuesPath);
            BrowserWorklistTest.markSurface(app, measured(2));
            BrowserWorklistTest.addMidProfile(app, measured(3));
            BrowserWorklistTest.repeatTrackerRow(metadataCSV, measured(4));

            app.onLoadData();
            app.onResetFilters();

            hasRoi = BrowserWorklistTest.haveFile(rootPath, stems, "*.roi");
            hasProfile = BrowserWorklistTest.haveFile(rootPath, stems, "*values.csv");
            hasMark = BrowserWorklistTest.haveFile(rootPath, stems, "*_surface.json");

            testCase.verifyShown(app, "noRoi", stems(~hasRoi & ~hasProfile), 3);
            testCase.verifyShown(app, "noProfile", stems(~hasProfile), 4);
            testCase.verifyShown(app, "noSurface", stems((hasRoi | hasProfile) & ~hasMark), 5);
            testCase.verifyShown(app, "notes", measured([3 4]), 2);
            testCase.verifyShown(app, "all", stems, 9);
        end

        function aSavedSurfaceMarkLeavesTheWorklist(testCase)
            testCase.requireRoiEditing();
            app = testCase.openBrowser();
            stem = testCase.lineToEdit(app);

            BrowserWorklistTest.show(app, "noSurface");
            testCase.assertTrue(any(app.View.Stem == stem), "The unmarked section is not listed");

            testCase.openEdit(app, stem);
            G = app.RoiEditGeom;
            app.onSurfaceEditChanged([G.x1 + G.x2, G.y1 + G.y2] / 2, true);
            app.onSaveRoiEdits();

            markPath = surface_mark_path(BrowserWorklistTest.filesOf(app, stem));
            testCase.assertTrue(isfile(markPath), "No mark was written: " + app.StatusLabel.Text);
            testCase.verifyEqual(app.Catalog.NSurfaceMarks(app.Catalog.Stem == stem), 1);
            testCase.verifyEqual(app.View.NSurfaceMarks(app.View.Stem == stem), 1, ...
                "The section left the view, or was not counted again there");

            app.applyFilters();
            testCase.verifyFalse(any(app.View.Stem == stem), "The marked section is still listed");
            testCase.verifyEqual(height(app.View), 5);

            % Taking the mark off puts the section back.
            app.onResetFilters();
            testCase.openEdit(app, stem);
            app.onClearSurface();
            app.onSaveRoiEdits();
            testCase.assertFalse(isfile(markPath), "The mark was not removed: " + app.StatusLabel.Text);
            testCase.verifyEqual(app.Catalog.NSurfaceMarks(app.Catalog.Stem == stem), 0);

            BrowserWorklistTest.show(app, "noSurface");
            testCase.verifyTrue(any(app.View.Stem == stem), "The section did not come back");
        end

        function theShowChoiceIsResetAndNotRemembered(testCase)
            [app, rootPath, metadataCSV] = testCase.openBrowser();
            BrowserWorklistTest.show(app, "noProfile");
            testCase.assertEqual(height(app.View), 3);
            app.onResetFilters();
            testCase.verifyEqual(string(app.ShowDropDown.Value), "all", "Reset left the choice");
            testCase.verifyEqual(height(app.View), 9);

            % Like the other filters, it is not saved: a browser never opens
            % with sections already hidden.
            BrowserWorklistTest.show(app, "noProfile");
            group = char(HistologyImageBrowser.PrefGroup);
            rmpref(group);
            app.onCloseRequest();
            testCase.assertTrue(ispref(group, 'LastRootPath'), ...
                "Closing saved no preferences");

            second = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(second));
            testCase.verifyEqual(string(second.ShowDropDown.Value), "all", "The choice was remembered");
            testCase.verifyEqual(height(second.View), 9, "The browser opened with sections hidden");
        end

        function aSavedPatternIsRestoredAndKept(testCase)
            % ROI in capitals is a token of the lab's own.
            pattern = "^(?<SubjectID>[^_]+)_(?<ROI>[^_]+)_(?<Stain>[^_]+)$";
            group = char(HistologyImageBrowser.PrefGroup);
            setpref(group, 'FilenamePattern', pattern);

            app = BrowserWorklistTest.bareBrowser(testCase);
            testCase.verifyEqual(app.FilenamePattern, pattern, "The saved pattern is not in force");

            app.onCloseRequest();
            testCase.verifyEqual(string(getpref(group, 'FilenamePattern')), pattern);
        end

        function aSavedPatternThatCannotBeUsedIsNamedAndKept(testCase)
            group = char(HistologyImageBrowser.PrefGroup);

            for pattern = ["^(?<SubjectID>[^_]+)_(?<roi>[^_]+)$", "^(?<Broken>.+$"]
                setpref(group, 'FilenamePattern', pattern);

                app = BrowserWorklistTest.bareBrowser(testCase);
                testCase.verifyEqual(app.FilenamePattern, "", "An unusable pattern is in force");
                testCase.verifyEqual(string(app.StatusLevel), "warning");
                testCase.verifyTrue(contains(string(app.StatusLabel.Text), pattern), ...
                    "The pattern is not named: " + app.StatusLabel.Text);

                app.onCloseRequest();
                testCase.verifyEqual(string(getpref(group, 'FilenamePattern')), pattern, ...
                    "Closing erased the pattern");
            end

            app = BrowserWorklistTest.bareBrowser(testCase);
            testCase.assertTrue(app.applyFilenamePattern(""));
            testCase.verifyEqual(string(getpref(group, 'FilenamePattern')), "", ...
                "Clearing the pattern did not clear the saved one");
        end

        function cancelPutsTheShowChoiceBack(testCase)
            testCase.requireRoiEditing();
            app = testCase.openBrowser();
            stem = testCase.lineToEdit(app);
            testCase.openEdit(app, stem);
            G = app.RoiEditGeom;
            app.onRoiEditChanged([G.x1 + 1, G.y1 + 1; G.x2, G.y2], true);
            testCase.assertTrue(app.RoiEditDirty);

            app.ConfirmFcn = @(varargin) "Cancel";
            BrowserWorklistTest.show(app, "noRoi");

            testCase.verifyEqual(string(app.ShowDropDown.Value), "all", "The choice was not put back");
            testCase.verifyEqual(height(app.View), 9);
            testCase.verifyEqual(app.RoiEditStem, stem, "The edit was closed");
        end

        function numbersInTextAreSortedBySize(testCase)
            sections = table(["2B"; "10A"; "1A"], VariableNames = "Section");
            testCase.verifyEqual(HistologyImageBrowser.catalogSortOrder(sections, "Section", "ascend"), ...
                [3; 1; 2]);
            testCase.verifyEqual(HistologyImageBrowser.catalogSortOrder(sections, "Section", "descend"), ...
                [2; 1; 3]);

            blanks = table([""; "10"; "9"], VariableNames = "Slide");
            testCase.verifyEqual(HistologyImageBrowser.catalogSortOrder(blanks, "Slide", "descend"), ...
                [2; 3; 1], "A blank is not last");
        end

        function theTableIsSortedBySize(testCase)
            app = testCase.openBrowser();
            first = app.Catalog.SubjectID == "SUBJ-ID-1174";
            app.Catalog.SectionID(first) = ["10A"; "2B"; "1A"; "1A"];
            app.applyFilters();
            testCase.verifyEqual(app.View.SectionID(app.View.SubjectID == "SUBJ-ID-1174"), ...
                ["1A"; "1A"; "2B"; "10A"], "The preset sorts sections as text");

            % The widget sorts the column as text on a click; the rows end up by size.
            bySize = ["1A"; "1A"; "2B"; "3A"; "3A"; "4C"; "4C"; "5A"; "10A"];
            BrowserWorklistTest.clickSection(app);
            testCase.verifyEqual(app.View.SectionID, bySize);
            testCase.verifyEqual(string(app.CatalogTable.Data.Section), bySize, ...
                "The table does not show the view's order");
            testCase.verifyEqual([app.CatalogSortColumn, app.CatalogSortDirection], ["SectionID", "ascend"]);

            app.applyFilters();
            testCase.verifyEqual(app.View.SectionID, bySize, "The sort did not survive a filter");

            % The widget offers ascending again after every rewrite.
            BrowserWorklistTest.clickSection(app);
            testCase.verifyEqual(app.View.SectionID, flipud(bySize), "A second click did not turn the order");
            testCase.verifyEqual(app.CatalogSortDirection, "descend");

            BrowserWorklistTest.clickSection(app);
            testCase.verifyEqual(app.View.SectionID, bySize, "A third click did not turn it back");
        end

        function theClickedColumnIsTheOneSorted(testCase)
            app = testCase.openBrowser();
            BrowserWorklistTest.keepSections(app, ["2B"; "10A"], ["WFA-PV"; "NeuN-DAPI"]);
            testCase.assertEqual(app.View.SectionID, ["2B"; "10A"]);

            % Section sorted as text gives this order too.
            BrowserWorklistTest.clickHeading(app, "Stain");

            testCase.verifyEqual(app.View.Stain, ["NeuN-DAPI"; "WFA-PV"], "The click did nothing");
            testCase.verifyEqual([app.CatalogSortColumn, app.CatalogSortDirection], ["Stain", "ascend"]);
            testCase.verifyEqual(string(getpref(char(HistologyImageBrowser.PrefGroup), ...
                'CatalogSortColumn')), "Stain", "Another column was saved");

            % Section descending gives the same order as Stain here, so only the
            % event tells them apart. It may name the column or number it.
            for event = {struct("InteractionVariable", 'Stain'), struct("InteractionColumn", ...
                    find(string(app.CatalogTable.Data.Properties.VariableNames) == "Stain"))}
                app.CatalogSortColumn = "";
                BrowserWorklistTest.keepSections(app, ["1A"; "2B"], ["WFA-PV"; "NeuN-DAPI"]);
                BrowserWorklistTest.clickHeading(app, "Stain", event{1});
                testCase.verifyEqual(app.View.SectionID, ["2B"; "1A"]);
                testCase.verifyEqual([app.CatalogSortColumn, app.CatalogSortDirection], ["Stain", "ascend"]);
            end
        end

        function aColumnThatMatchesOutrightComesBeforeOneThatMatchesAsText(testCase)
            app = testCase.openBrowser();
            BrowserWorklistTest.keepSections(app, ["2B"; "3C"; "10A"], ["Beta"; "Gamma"; "Alpha"]);
            testCase.assertEqual(app.View.SectionID, ["2B"; "3C"; "10A"]);

            % As text, Section gives 10A, 2B, 3C as well. The event names no column.
            BrowserWorklistTest.clickHeading(app, "Stain", struct());

            testCase.verifyEqual(app.View.Stain, ["Alpha"; "Beta"; "Gamma"]);
            testCase.verifyEqual(app.CatalogSortColumn, "Stain");
        end

        function aColumnWithBlanksIsSortedBySize(testCase)
            app = testCase.openBrowser();
            BrowserWorklistTest.keepSections(app, ["1A"; "2B"; "3C"], ["WFA-PV"; "WFA-PV"; "WFA-PV"]);
            app.Catalog.Slide = ["10"; ""; "2"];
            app.applyCatalogColumns(["SectionID", "Slide"], persist = false);

            for event = {struct(), struct("InteractionColumn", 2)}
                app.CatalogSortColumn = "";
                app.applyFilters();
                testCase.assertEqual(app.View.Slide, ["10"; ""; "2"]);

                % The widget shows the blank first, then 10, then 2.
                BrowserWorklistTest.clickHeading(app, "Slide", event{1});
                testCase.verifyEqual(app.View.Slide, ["2"; "10"; ""]);
                testCase.verifyEqual([app.CatalogSortColumn, app.CatalogSortDirection], ["Slide", "ascend"]);

                app.applyFilters();
                testCase.verifyEqual(app.View.Slide, ["2"; "10"; ""], "The sort did not survive a filter");

                BrowserWorklistTest.clickHeading(app, "Slide", event{1});
                testCase.verifyEqual(app.View.Slide, ["10"; "2"; ""], "A second click did not turn the order");
            end
        end

        function theSearchReadsWhatTheTableShows(testCase)
            app = testCase.openBrowser();
            hasA = cellfun(@(keys) any(string(keys) == "A"), app.Catalog.RoiKeys);
            testCase.assertTrue(any(hasA) && ~all(hasA));

            app.setRoiName("A", "AuditoryCore");
            testCase.verifySearch(app, 'auditorycore', app.Catalog.Stem(hasA));

            % Both hemispheres of 4C are in the tracker, and four of 2087's five sections.
            is2087 = app.Catalog.SubjectID == "SUBJ-ID-2087";
            testCase.verifySearch(app, '2087-4C', ...
                app.Catalog.Stem(is2087 & app.Catalog.SectionID == "4C"));
            testCase.verifySearch(app, '2026-07-14', ...
                app.Catalog.Stem(is2087 & app.Catalog.SectionID ~= "5A"));

            app.Catalog.Slide(2) = "box7-slide3";
            testCase.verifySearch(app, 'box7-slide3', app.Catalog.Stem(2));
        end

        function sectionsWithNoValueCanBeListed(testCase)
            app = testCase.openBrowser();
            plates = string(app.PlateList.Items);
            testCase.assertEqual(plates(end), "(none)");
            testCase.verifyFalse(any(string(app.StainList.Items) == "(none)"), ...
                "A list whose sections all have a value offers none");

            % 4C R has no plate in the tracker, and 5A L no tracker row.
            app.PlateList.Value = {'(none)'};
            app.applyFilters();
            testCase.verifyEqual(sort(app.View.SectionID + app.View.Hemisphere), ["4CR"; "5AL"]);
            testCase.verifyEqual(string(app.CountLabel.Text), ...
                "Showing 2 of 9 sections. The filters hide 7.");

            app.PlateList.Value = {'28', '(none)'};
            app.applyFilters();
            testCase.verifyEqual(height(app.View), 4);

            app.onResetFilters();
            testCase.verifyEqual(string(app.CountLabel.Text), "Showing 9 of 9 sections.");
        end

        function anEmptyPlotSaysWhatToDo(testCase)
            bare = HistologyImageBrowser();
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(bare));
            testCase.verifyEqual(BrowserWorklistTest.plotText(bare), "No dataset loaded. " ...
                + "1. Dataset > Root Folder: choose the folder that holds your sections. " ...
                + "2. Press Load (Ctrl+L).");

            app = testCase.openBrowser();
            testCase.verifyFalse(contains(BrowserWorklistTest.plotText(app), "No dataset loaded"));

            app.CatalogTable.Selection = [];
            app.onSelectionChanged();
            testCase.verifyEqual(BrowserWorklistTest.plotText(app), ...
                "Select a section in the table at the left.");

            app.SearchField.Value = 'nosuchsectionanywhere';
            app.applyFilters();
            message = "No sections match the current filters. Reset (Ctrl+Shift+R) shows them all.";
            testCase.verifyEqual(BrowserWorklistTest.plotText(app), message);
            testCase.verifyEqual(string(app.StatusLabel.Text), message);
        end

        function aPlateThatIsNotANumberIsQuoted(testCase)
            [app, ~, metadataCSV] = testCase.openBrowser();
            text = fileread(metadataCSV);
            testCase.assertEqual(count(text, ",L,28,"), 1);
            BrowserWorklistTest.writeText(metadataCSV, replace(text, ",L,28,", ",L,28-29,"));

            app.onLoadData();
            app.onResetFilters();

            row = app.Catalog(app.Catalog.SectionID == "1A" & app.Catalog.Hemisphere == "L", :);
            testCase.assertEqual(height(row), 1);
            testCase.verifyEqual(HistologyImageBrowser.missingMetadata(row), ...
                "plate ""28-29"" is not a number");

            row.AtlasPlateText = "";
            testCase.verifyEqual(HistologyImageBrowser.missingMetadata(row), "no atlas plate");
            row.TrackerMatch = "ambiguous";
            testCase.verifyEqual(HistologyImageBrowser.missingMetadata(row), ...
                "no atlas plate (several tracker rows match)");
        end

        function theNotesCanBeShownAsColumns(testCase)
            app = testCase.openBrowser();
            stem = testCase.lineToEdit(app);
            BrowserWorklistTest.addMidProfile(app, stem);
            BrowserWorklistTest.markSurface(app, stem);

            app.onLoadData();
            testCase.verifySubstring(char(app.StatusLabel.Text), ...
                '1 section(s) have pairing notes; add the Pairing column to see them.');
            testCase.verifyEqual(string(app.StatusLevel), "warning");

            app.onResetFilters();
            app.applyCatalogColumns(["SectionID", "Status", "PairingNote", "TrackerMatch", ...
                "NSurfaceMarks"], persist = false);
            shown = app.CatalogTable.Data;
            testCase.assertEqual(string(shown.Properties.VariableNames), ["Section", "Status", ...
                "Pairing", "TrackerRow", "Surf", HistologyImageBrowser.CatalogKeyColumn]);

            isNoted = app.View.Stem == stem;
            testCase.verifyTrue(contains(shown.Pairing(isNoted), "_mid_values.csv"), shown.Pairing(isNoted));
            testCase.verifyTrue(all(shown.Pairing(~isNoted) == ""));
            testCase.verifyEqual(shown.Status(isNoted), "image + profile, pairing note");
            testCase.verifyFalse(any(contains(shown.Status(~isNoted), "note")));
            testCase.verifyEqual(shown.Surf, double(isNoted));

            % Only 5A has no tracker row.
            testCase.verifyEqual(shown.TrackerRow == "", app.View.SectionID == "5A");
            testCase.verifyTrue(all(ismember(shown.TrackerRow, ["", "exact"])));

            row = app.View(isNoted, :);
            row.PairingNote = "";
            row.TrackerMatch = "prefix";
            row.TrackerShare = 3;
            shared = HistologyImageBrowser.catalogDisplayTable(row, ["TrackerMatch", "Status"]);
            testCase.verifyEqual(shared.TrackerRow, "prefix, row shared by 3 sections");
            testCase.verifyEqual(shared.Status, "image + profile, tracker note");
        end
    end

    methods (Access = private)
        function verifyShown(testCase, app, choice, expected, nExpected)
            %VERIFYSHOWN One Show choice lists these sections, and as many as the test counted.
            testCase.assertNumElements(expected, nExpected, "The test's own list is wrong for " + choice);
            BrowserWorklistTest.show(app, choice);
            testCase.verifyEqual(sort(string(app.View.Stem)), sort(expected), ...
                "Wrong sections for " + choice);
        end

        function verifySearch(testCase, app, words, expected)
            app.SearchField.Value = words;
            app.applyFilters();
            testCase.verifyNotEmpty(expected);
            testCase.verifyEqual(sort(string(app.View.Stem)), sort(string(expected)), ...
                "Wrong sections for the search " + words);
        end

        function stem = lineToEdit(testCase, app)
            %LINETOEDIT The first section with one measured line, keyed A.
            index = find(app.View.NRois == 1 & app.View.NProfiles == 1 & app.View.ROI == "A", 1);
            testCase.assertNotEmpty(index, "The dataset has no such section");
            stem = string(app.View.Stem(index));
        end

        function openEdit(testCase, app, stem)
            %OPENEDIT Open the section's line, as a press of Edit ROI does.
            app.MaxTilesField.Value = 1;
            testCase.selectStem(app, stem);
            app.EditRoiButton.Value = true;
            app.onToggleEditRoi();
            testCase.assertEqual(app.RoiEditStem, stem, char(app.StatusLabel.Text));
        end
    end

    methods (Static, Access = private)
        function show(app, choice)
            app.ShowDropDown.Value = choice;
            app.applyFilters();
        end

        function [roiPath, valuesPath] = filesOf(app, stem)
            row = app.Catalog(app.Catalog.Stem == stem, :);
            roiPath = string(row.RoiPaths{1}(1));
            valuesPath = string(row.RoiValues{1}(1));
        end

        function markSurface(app, stem)
            roiPath = BrowserWorklistTest.filesOf(app, stem);
            R = read_imagej_roi(roiPath);
            write_surface_mark(surface_mark_path(roiPath), struct("x1", R.x1, "y1", R.y1, ...
                "x2", R.x2, "y2", R.y2, "surface", 5, "surfaceSource", "manual"));
        end

        function addMidProfile(app, stem)
            %ADDMIDPROFILE Give a section a second profile, of its mid-plane, under the same key.
            [~, valuesPath] = BrowserWorklistTest.filesOf(app, stem);
            copyfile(valuesPath, fullfile(fileparts(valuesPath), stem + "_mid_values.csv"));
        end

        function repeatTrackerRow(metadataCSV, stem)
            lines = splitlines(string(fileread(metadataCSV)));
            row = lines(find(contains(lines, stem), 1));
            BrowserWorklistTest.writeText(metadataCSV, join([lines(lines ~= ""); row; ""], newline));
        end

        function has = haveFile(rootPath, stems, pattern)
            %HAVEFILE Which sections have a file of this kind on disk.
            listing = dir(fullfile(rootPath, "**", pattern));
            names = string({listing.name});
            has = arrayfun(@(stem) any(startsWith(names, stem + "_")), stems);
        end

        function clickSection(app)
            %CLICKSECTION Leave the table as a click on the Section heading does: sorted as text.
            BrowserWorklistTest.clickHeading(app, "Section");
        end

        function clickHeading(app, heading, event)
            %CLICKHEADING Leave the table as a click on a heading does: ascending, as text, blanks first.
            shown = app.CatalogTable.Data;

            if nargin < 3
                event = struct("InteractionColumn", ...
                    find(string(shown.Properties.VariableNames) == heading));
            end

            [~, order] = sortrows(shown, heading);
            app.CatalogTable.DisplayRowOrder = order(:)';
            feval(app.CatalogTable.DisplayDataChangedFcn, app.CatalogTable, event);
        end

        function keepSections(app, sections, stains)
            %KEEPSECTIONS Leave as many sections as named, of one subject and hemisphere.
            C = app.Catalog(1:numel(sections), :);
            C.SubjectID(:) = "SUBJ-ID-1174";
            C.SampleID(:) = C.SampleID(1);
            C.Hemisphere(:) = "L";
            C.SectionID = sections;
            C.Stain = stains;
            app.Catalog = C;
            app.applyFilters();
        end

        function app = bareBrowser(testCase)
            %BAREBROWSER A browser with no root folder named, so nothing is loaded.
            app = HistologyImageBrowser();
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(app));
        end

        function text = plotText(app)
            %PLOTTEXT What is written on the profile axes, on one line.
            text = "";

            for note = reshape(findobj(app.ProfileAxes, Type = "text"), 1, [])
                written = strtrim(reshape(string(note.String), 1, []));
                text = text + " " + replace(join(written, " "), newline, " ");
            end

            text = strtrim(text);
        end

        function writeText(file, text)
            fid = fopen(file, "w");
            assert(fid >= 0, "Could not open %s", file);
            closeFile = onCleanup(@() fclose(fid));
            fwrite(fid, char(text), "char");
        end
    end
end
