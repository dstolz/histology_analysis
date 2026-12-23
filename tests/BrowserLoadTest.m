classdef BrowserLoadTest < BrowserTestCase
    %BROWSERLOADTEST Loading a dataset, and what the browser opens on.
    %   A load that is cancelled, repeated, or missing its tracker; the
    %   measurement cache after an image was exported again; which tracker
    %   source is read, and what is saved of it; saved preferences that are
    %   missing or of the wrong type; and what a bug report gives away.
    %
    %   No sheet is reached: a tracker that fails is the in-memory one with a
    %   read that throws, and a published link that fails is one refused
    %   before anything is sent.
    %
    %   See also BROWSERTESTCASE, FAKE_SECTION_TRACKER.

    properties (Constant)
        SheetLink = "https://docs.google.com/spreadsheets/d/1SavedSheetIdForTests/edit?gid=7"
        PublishedLink = "https://docs.google.com/spreadsheets/d/e/2PACX-SavedCopy/pub?gid=7&output=csv"

        % A link to the spreadsheet rather than to a published copy of it,
        % which is refused without a network.
        RefusedLink = "https://docs.google.com/spreadsheets/d/1abcdef/edit"
    end

    properties (TestParameter)
        CancelStage = {"values", "images"}
    end

    methods (TestMethodSetup)
        function emptyThePreferences(testCase)
            if ispref(BrowserLoadTest.group())
                rmpref(BrowserLoadTest.group());
            end
        end
    end

    methods (Test)
        function aReloadMeasuresTheNewPixels(testCase)
            app = testCase.openBrowser();
            [stem, R] = BrowserLoadTest.measurableRoi(testCase, app);

            M = app.loadMeasureImage(app.rowForStem(stem));
            testCase.assertTrue(M.hasImage, "The projection could not be read");
            old = measure_line_profile(M.img, R);
            testCase.assertGreaterThan(max(abs(old.intensity - 1234)), 1, ...
                "The profile already read as the new pixels");

            BrowserLoadTest.exportAgain(M.imagePath, 1234, 20);
            app.SharedContrastKey = "pooled from the old pixels";
            app.onLoadData();

            testCase.verifyEmpty(app.MeasureImage, "The load kept the old full resolution page");
            testCase.verifyNotEqual(app.SharedContrastKey, "pooled from the old pixels", ...
                "The load kept contrast points pooled from the old pixels");

            M = app.loadMeasureImage(app.rowForStem(stem));
            new = measure_line_profile(M.img, R, pixelSize = M.pixelSize);
            onFile = measure_line_profile(M.imagePath, R);

            testCase.verifyEqual(new.intensity, repmat(1234, size(new.intensity)), "AbsTol", 1e-6, ...
                "The profile was not measured from the new pixels");
            testCase.verifyEqual(new.intensity, onFile.intensity, "AbsTol", 1e-6, ...
                "The profile differs from one measured straight from the file");
            testCase.verifyEqual(M.pixelSize, 20, "AbsTol", 1e-2, ...
                "The pixel size is not the new file's");
        end

        function aFileExportedAgainIsReadAgainWithoutALoad(testCase)
            app = testCase.openBrowser();
            [stem, R] = BrowserLoadTest.measurableRoi(testCase, app);
            row = app.rowForStem(stem);

            M = app.loadMeasureImage(row);
            testCase.assertEqual(app.MeasureKey, HistologyImageBrowser.measureKey(M.imagePath), ...
                "The page was not kept under the state of its file");

            BrowserLoadTest.exportAgain(M.imagePath, 4321, 20);

            M = app.loadMeasureImage(row);
            P = measure_line_profile(M.img, R);
            testCase.verifyEqual(P.intensity, repmat(4321, size(P.intensity)), "AbsTol", 1e-6, ...
                "The page was taken from the cache although its file had changed");
        end

        function aCancelledLoadChangesNothing(testCase, CancelStage)
            [app, rootPath] = testCase.openBrowser();
            app.CatalogTable.Selection = 3;
            app.onSelectionChanged();

            catalog = app.Catalog;
            view = app.View;
            combined = app.Data.combined;

            % Something for a completed load to notice.
            BrowserLoadTest.dropOneProfile(rootPath);

            app.LoadCancelFcn = @(stage) stage == CancelStage;
            app.onLoadData();

            testCase.verifyEqual(app.Catalog, catalog, "The catalog was replaced");
            testCase.verifyEqual(app.View, view, "The view was replaced");
            testCase.verifyEqual(app.Data.combined, combined, "The combined data was replaced");
            testCase.verifyEqual(app.Selection, 3, "The selection moved");
            testCase.verifySubstring(char(app.StatusLabel.Text), 'Load cancelled', ...
                "The status bar does not say the load was cancelled");
            testCase.verifyFalse(app.Loading, "The browser still thinks it is loading");
            testCase.verifyEqual(string(app.LoadButton.Enable), "on", "Load was left disabled");

            app.LoadCancelFcn = [];
            app.onLoadData();
            testCase.verifyEqual(sum(app.Catalog.NProfiles), sum(catalog.NProfiles) - 1, ...
                "A load that was not cancelled did not read the folder again");
        end

        function aLoadDoesNotStartInsideAnother(testCase)
            [app, rootPath] = testCase.openBrowser();
            catalog = app.Catalog;
            BrowserLoadTest.dropOneProfile(rootPath);

            app.Loading = true;
            app.onLoadData();
            testCase.verifyEqual(app.Catalog, catalog, "A second load ran while one was running");

            app.Loading = false;
            app.onLoadData();
            testCase.verifyEqual(sum(app.Catalog.NProfiles), sum(catalog.NProfiles) - 1, ...
                "The load did not run once the first was over");
            testCase.verifyFalse(app.Loading, "The finished load left the browser marked as loading");
        end

        function aSheetThatCannotBeReadCostsOnlyTheTracker(testCase)
            app = testCase.openBrowser();
            nSections = height(app.Catalog);
            csvPath = app.MetadataPath;

            tracker = fake_section_tracker();
            tracker.Transport.getValues = @(~) BrowserLoadTest.failToRead();
            BrowserLoadTest.useSheet(app, tracker);

            % The published copy comes before the CSV, and fails as well.
            app.PublishedUrl = testCase.RefusedLink;
            app.onLoadData();

            status = string(app.StatusLabel.Text);
            testCase.verifyEqual(height(app.Catalog), nSections, "The failed sheet cost the catalog");
            testCase.verifyTrue(any(app.Catalog.InTracker), "The CSV was not read in place of the sheet");
            testCase.verifyEqual(app.StatusLevel, "warning", "A degraded load was not a warning");
            testCase.verifyTrue(contains(status, "without the Google Sheet tracker"), status);
            testCase.verifyTrue(contains(status, "the test sheet is away"), status);
            testCase.verifyTrue(contains(status, "without the published tracker"), status);
            testCase.verifyTrue(contains(status, "tracker CSV instead: " + csvPath), status);
            testCase.verifyTrue(contains(status, "Reviews cannot be written"), status);
            testCase.verifyFalse(contains(status, newline), "The status is on more than one line");

            % With nothing to fall back to, the images load on their own.
            app.PublishedUrl = "";
            app.MetadataPath = "";
            app.onLoadData();

            status = string(app.StatusLabel.Text);
            testCase.verifyEqual(height(app.Catalog), nSections, "The failed sheet cost the catalog");
            testCase.verifyFalse(any(app.Catalog.InTracker), "A section was tracked with no tracker");
            testCase.verifyTrue(contains(status, "No tracker was read") && contains(status, "Plate"), status);
        end

        function filesMissingFromTheTrackerAreNotCalledUnreadable(testCase)
            app = testCase.openBrowser();

            % The in-memory sheet lists none of this dataset's images, so all
            % six of its values files are read with no tracker row.
            BrowserLoadTest.useSheet(app, fake_section_tracker());
            app.onLoadData();

            status = string(app.StatusLabel.Text);
            testCase.verifyTrue(contains(status, "Values files: 6 of 6 read."), status);
            testCase.verifyTrue(contains(status, "6 values file(s) have no tracker row"), status);
            testCase.verifyFalse(contains(status, "could not be read"), status);
            testCase.verifyFalse(contains(status, "left out"), status);
            testCase.verifyTrue(contains(status, "Tracker read from the 'Sections' tab"), status);
        end

        function aCsvNamedOnTheCallIsReadAndNotSaved(testCase)
            saved = struct( ...
                "SheetUrl", testCase.SheetLink, ...
                "SheetCredentials", "Z:/keys/saved-key.json", ...
                "PublishedUrl", testCase.PublishedLink, ...
                "LastMetadataPath", "Z:/trackers/saved.csv");
            setpref(BrowserLoadTest.group(), fieldnames(saved), struct2cell(saved));

            [app, ~, metadataCSV] = testCase.openBrowser();

            testCase.verifyEqual(app.SheetUrl, "", "The saved sheet would be read before the CSV");
            testCase.verifyEqual(app.PublishedUrl, "", "The saved copy would be read before the CSV");
            testCase.verifyEqual(app.MetadataPath, metadataCSV, "The named CSV is not set");
            testCase.verifyTrue(any(app.Catalog.InTracker), "The named CSV was not read");

            app.onLoadData();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "Tracker read from the CSV"), ...
                "The status does not name the source: " + app.StatusLabel.Text);

            app.onCloseRequest();
            testCase.verifySaved(saved);
        end

        function aPublishedSheetNamedOnTheCallIsReadFirst(testCase)
            saved = struct("SheetUrl", testCase.SheetLink, "PublishedUrl", testCase.PublishedLink);
            setpref(BrowserLoadTest.group(), fieldnames(saved), struct2cell(saved));

            named = replace(testCase.PublishedLink, "SavedCopy", "NamedCopy");
            app = HistologyImageBrowser("", publishedUrl = named);
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(app));

            testCase.verifyEqual(app.trackerInUse(), "published", "The saved sheet comes first");
            testCase.verifyEqual(app.PublishedUrl, named, "The named sheet is not set");

            app.savePreferences();
            testCase.verifySaved(saved);

            % Changed inside the browser, it is the user's own choice.
            changed = replace(testCase.PublishedLink, "SavedCopy", "ChangedCopy");
            app.PublishedUrl = changed;
            app.savePreferences();
            testCase.verifyEqual(string(getpref(BrowserLoadTest.group(), "PublishedUrl")), changed, ...
                "A source changed in the browser was not saved");
            testCase.verifyEqual(string(getpref(BrowserLoadTest.group(), "SheetUrl")), testCase.SheetLink, ...
                "The saved sheet was lost");
        end

        function savedPathsThatCannotBeReachedSurviveAClose(testCase)
            away = string(tempname);
            saved = struct( ...
                "LastRootPath", fullfile(away, "sections"), ...
                "LastMetadataPath", fullfile(away, "tracker.csv"), ...
                "SheetUrl", testCase.SheetLink, ...
                "SheetCredentials", fullfile(away, "key.json"));
            setpref(BrowserLoadTest.group(), fieldnames(saved), struct2cell(saved));

            app = testCase.bareBrowser();

            status = string(app.StatusLabel.Text);
            testCase.verifyEqual(app.StatusLevel, "warning", "Missing paths were not a warning");
            testCase.verifyTrue(contains(status, "Not found"), status);
            testCase.verifyTrue(contains(status, saved.LastRootPath), status);
            testCase.verifyTrue(contains(status, saved.LastMetadataPath), status);
            testCase.verifyTrue(contains(status, saved.SheetCredentials), status);

            app.onCloseRequest();
            testCase.verifySaved(saved);
        end

        function preferencesOfTheWrongTypeAreIgnored(testCase)
            names = ["LastRootPath", "LastMetadataPath", "FilenamePattern", "PublishedUrl", ...
                "FijiPath", "SheetUrl", "SheetTab", "SheetCredentials", "Variant", "Colormap", ...
                "ProfileLayout", "ProfileNorm", "ProfileScope", "ProfileDistance", ...
                "ProfileChannels", "FigureWindowState", "ColormapStains", "ColormapChoices", ...
                "RoiNameKeys", "RoiNameLabels", "CatalogColumns", "CatalogSortColumn", ...
                "CatalogSortDirection", "ContrastStains", "ContrastStainSettings", ...
                "Contrast", "LowPercentile", "HighPercentile", "ShowScaleBar"];
            wrong = {[], 42, struct(), {1, 2}, ["a", "b"], string(missing)};

            app = testCase.bareBrowser();

            for iWrong = 1:numel(wrong)
                setpref(BrowserLoadTest.group(), cellstr(names), repmat(wrong(iWrong), 1, numel(names)));

                try
                    app.loadPreferences();
                catch ME
                    testCase.verifyFail(sprintf("Wrong value %d stopped the preferences: %s", ...
                        iWrong, ME.message));
                end
            end

            testCase.verifyEqual(app.RootPath, "", "A wrong value became the root folder");
            testCase.verifyEqual(app.SheetUrl, "", "A wrong value became the sheet");
            testCase.verifyEqual(app.CatalogColumns, HistologyImageBrowser.DefaultCatalogColumns, ...
                "A wrong value became the column arrangement");

            % A new window opens on them too.
            setpref(BrowserLoadTest.group(), cellstr(names), repmat({struct()}, 1, numel(names)));
            opened = testCase.bareBrowser();
            testCase.verifyTrue(isvalid(opened.Fig), "The browser did not open");
            testCase.verifyEqual(opened.ContrastPercentiles, ...
                HistologyImageBrowser.DefaultContrastPercentiles, "A wrong value became a percentile");
            testCase.verifyEqual(opened.Colormaps, "gray", "A wrong value became a colormap");
        end

        function aFirstLaunchHasNoRootFolder(testCase)
            app = testCase.bareBrowser();

            testCase.verifyEqual(app.RootPath, "", "A folder nobody chose is set as the root");
            testCase.verifyEqual(string(app.OpenRootButton.Enable), "off", ...
                "Open Root is offered with no root");
            testCase.verifyTrue(contains(app.StatusLabel.Text, "Dataset > Root Folder"), ...
                "The opening message does not say where to start: " + app.StatusLabel.Text);

            app.onLoadData();
            testCase.verifyEqual(string(app.StatusLabel.Text), ...
                "Choose the folder that holds your sections first: Dataset > Root Folder.");
            testCase.verifyEqual(height(app.Catalog), 0, "Something was loaded with no root folder");
        end

        function lastTimesFolderIsNamedOnOpening(testCase)
            folder = testCase.emptyFolder();
            setpref(BrowserLoadTest.group(), "LastRootPath", folder);

            app = testCase.bareBrowser();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "Last folder: " + folder), ...
                "The opening message does not name the folder: " + app.StatusLabel.Text);

            app.onLoadData();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "No section images found"), ...
                "An empty folder was not reported: " + app.StatusLabel.Text);
        end

        function theLoadSaysWhatIsHiddenAndWhatDidNotMatch(testCase)
            [app, rootPath] = testCase.openBrowser();

            % Four of the nine sections are the other subject's.
            app.SearchField.Value = 'SUBJ-ID-2087';
            app.onLoadData();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "Filters are hiding 4 of 9 sections"), ...
                "Hidden sections were not reported: " + app.StatusLabel.Text);

            imwrite(zeros(8, 8, "uint8"), fullfile(rootPath, "oddname_proj.tif"));
            app.onResetFilters();
            app.onLoadData();
            status = string(app.StatusLabel.Text);
            testCase.verifyTrue(contains(status, "1 filename(s) did not match"), status);
            testCase.verifyTrue(contains(status, "Dataset > Filename Pattern"), status);
            testCase.verifyFalse(contains(status, "Filters are hiding"), status);
        end

        function trackerMessagesNameTheSourceTheNextLoadReads(testCase)
            app = testCase.bareBrowser();

            app.MetadataPath = "tracker.csv";
            testCase.verifyEqual(app.trackerInUse(), "csv");
            testCase.verifyEqual(app.sourceSetHint("csv"), "Load again to apply it.");

            app.PublishedUrl = testCase.PublishedLink;
            testCase.verifyEqual(app.trackerInUse(), "published");
            testCase.verifyTrue(contains(app.sourceSetHint("csv"), "still reads the published sheet"), ...
                "A CSV that will not be read was announced as the next source");

            app.SheetUrl = testCase.SheetLink;
            testCase.verifyEqual(app.trackerInUse(), "sheet");

            app.onClearSheet();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "The next load reads the published sheet."), ...
                app.StatusLabel.Text);

            app.onClearPublishedSheet();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "The next load reads the tracker CSV."), ...
                app.StatusLabel.Text);

            app.onClearMetadata();
            testCase.verifyTrue(contains(app.StatusLabel.Text, "The next load reads no tracker."), ...
                app.StatusLabel.Text);
        end

        function theBugReportWithholdsTheTrackerLinks(testCase)
            app = testCase.bareBrowser();
            app.SheetUrl = testCase.SheetLink;
            app.PublishedUrl = testCase.PublishedLink;
            app.savePreferences();

            % What a failed read leaves in the status history.
            app.setError("Nothing came back from " + testCase.PublishedLink + " just now");
            app.setError("No tab in 1SavedSheetIdForTests");

            text = app.diagnosticsReport();

            testCase.verifyTrue(contains(text, "SheetUrl") && contains(text, "PublishedUrl"), ...
                "The report does not say that the trackers are set");
            testCase.verifyTrue(contains(text, "(set, withheld)"), "Nothing was withheld");
            testCase.verifyTrue(contains(text, "Nothing came back from"), "The status history is missing");
            testCase.verifyFalse(contains(text, "1SavedSheetIdForTests"), "The spreadsheet is named");
            testCase.verifyFalse(contains(text, "2PACX-SavedCopy"), "The published link is given away");
        end

        function theIssueMessageOnlyNamesACopyThatExists(testCase)
            [level, text] = HistologyImageBrowser.issueOutcome("bug", false, true, "");
            testCase.verifyEqual(level, "warning");
            testCase.verifyTrue(contains(text, "paste it from the clipboard"), text);

            [~, text] = HistologyImageBrowser.issueOutcome("bug", false, false, "report.md");
            testCase.verifyFalse(contains(text, "clipboard"), text);
            testCase.verifyTrue(contains(text, "report.md"), text);

            [~, text] = HistologyImageBrowser.issueOutcome("bug", false, false, "");
            testCase.verifyFalse(contains(text, "clipboard"), text);

            [level, text] = HistologyImageBrowser.issueOutcome("feature", true, false, "");
            testCase.verifyEqual(level, "success");
            testCase.verifyEqual(text, "Opened a new feature issue.");
        end
    end

    methods (Access = private)
        function app = bareBrowser(testCase)
            %BAREBROWSER A browser with no root folder named, so nothing is loaded.
            app = HistologyImageBrowser();
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(app));
        end

        function folder = emptyFolder(testCase)
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() BrowserTestCase.dropFolder(folder));
        end

        function verifySaved(testCase, saved)
            %VERIFYSAVED Check that each saved preference is still what it was.
            names = string(fieldnames(saved));

            for iName = 1:numel(names)
                testCase.verifyEqual(string(getpref(BrowserLoadTest.group(), char(names(iName)))), ...
                    string(saved.(names(iName))), names(iName) + " was overwritten");
            end
        end
    end

    methods (Static)
        function name = group()
            %GROUP The browser's preference group, asked for once it is on the path.
            name = char(HistologyImageBrowser.PrefGroup);
        end

        function [stem, R] = measurableRoi(testCase, app)
            %MEASURABLEROI A section with a line on file, and that line.
            index = find(app.Catalog.RoiPath ~= "" & app.Catalog.NProfiles > 0, 1);
            testCase.assertNotEmpty(index, "The dataset has no measured section");

            row = app.Catalog(index, :);
            stem = string(row.Stem);
            R = app.roiForRow(row, app.activeRoiKey(row));
            testCase.assertTrue(R.isValid && R.isLine, "The section's ROI is not a line");
        end

        function exportAgain(imagePath, value, pixelSize)
            %EXPORTAGAIN Rewrite a projection in place, every pixel VALUE.
            page = repmat(uint16(value), 96, 128);
            description = sprintf("ImageJ=1.54f\nimages=2\nchannels=2\nslices=1\nunit=um\n");

            imwrite(page, imagePath, "tif", WriteMode = "overwrite", ...
                Description = description, Resolution = 1 / pixelSize);
            imwrite(page, imagePath, "tif", WriteMode = "append", ...
                Description = description, Resolution = 1 / pixelSize);
        end

        function dropOneProfile(rootPath)
            %DROPONEPROFILE Delete one values file, so a new load finds one fewer.
            files = dir(fullfile(rootPath, "**", "*values.csv"));
            delete(fullfile(files(1).folder, files(1).name));
        end

        function useSheet(app, tracker)
            %USESHEET Point the browser at an in-memory sheet.
            app.SheetUrl = "fake-spreadsheet";
            app.SheetTab = "Sections";
            app.SheetCredentials = "fake-key.json";
            app.Tracker = tracker;
        end

        function grid = failToRead()
            grid = []; %#ok<NASGU>
            error("BrowserLoadTest:Away", "the test sheet is away\n\nTry again later.");
        end
    end
end
