classdef (Abstract) BrowserTestCase < matlab.unittest.TestCase
    %BROWSERTESTCASE Base class for tests that open the histology browser.
    %   A test class that derives from this one gets, for the length of the
    %   class: the repository on the path, the lab database client isolated
    %   (histdb.isolate), the provenance fallback folder a temporary one for
    %   each test, and the browser's preference group emptied before each test,
    %   then put back as it was. openBrowser gives a test a synthetic
    %   dataset of its own (make_test_dataset) and a browser loaded with it; both
    %   go when the test ends, so a test may write ROI, values and surface files
    %   freely.
    %
    %   The suites run under matlab -batch, where nobody can answer a dialog: a
    %   test must never reach uiconfirm, uigetfile, uiputfile or questdlg.
    %
    %   See also TEST_HISTOLOGY_BROWSER, MAKE_TEST_DATASET, RUN_HISTOLOGY_TESTS.

    properties (Access = private)
        Isolated    % histdb.isolate's guard, held until the class is done
    end

    methods (TestClassSetup)
        function isolateTheClass(testCase)
            here = fileparts(mfilename("fullpath"));
            repo = fileparts(here);
            addpath(repo, fullfile(repo, "histology_browser"), ...
                fullfile(repo, "histology_browser", "tests"), here);

            testCase.Isolated = histdb.isolate();
            testCase.addTeardown(@() testCase.releaseIsolation());

            group = char(HistologyImageBrowser.PrefGroup);
            saved = struct();
            if ispref(group)
                saved = getpref(group);
                rmpref(group);
            end
            testCase.addTeardown(@() BrowserTestCase.restorePreferences(group, saved));
        end
    end

    methods (TestMethodSetup)
        function keepRecordsOutOfTheFallbackFolder(testCase)
            % A run that fails before it changes a file keeps its record in the
            % provenance fallback folder, which is a person's own: a test that
            % makes a save fail would leave its record there for a later
            % backfill to send.
            fallback = histdb_test_fallback();
            testCase.addTeardown(@() delete(fallback));
        end

        function startFromDefaults(~)
            % A browser saves its display settings as they change, and the next
            % one opens with them: each test starts with none saved.
            group = char(HistologyImageBrowser.PrefGroup);
            if ispref(group)
                rmpref(group);
            end
        end
    end

    methods (Access = protected)
        function [app, rootPath, metadataCSV] = openBrowser(testCase)
            %OPENBROWSER A browser on a synthetic dataset of this test's own, every section in view.
            [rootPath, metadataCSV] = make_test_dataset(string(tempname));
            testCase.addTeardown(@() BrowserTestCase.dropFolder(rootPath));

            app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(app));

            app.onResetFilters();
        end

        function index = selectStem(testCase, app, stem)
            %SELECTSTEM Select the section STEM alone, as a click on its row does.
            index = find(string(app.View.Stem) == string(stem), 1);
            testCase.assertNotEmpty(index, "No section " + string(stem) + " in the view");

            app.CatalogTable.Selection = index;
            app.onSelectionChanged();
        end

        function requireRoiEditing(testCase)
            %REQUIREROIEDITING Skip the test where the draggable line is not installed.
            testCase.assumeTrue(exist("images.roi.Line", "class") == 8, ...
                "ROI editing needs the Image Processing Toolbox");
        end
    end

    methods (Static)
        function bytes = readBytes(path)
            %READBYTES A file's exact contents, to tell whether anything wrote to it.
            fid = fopen(path, "r");
            assert(fid >= 0, "Could not open %s", path);
            closeFile = onCleanup(@() fclose(fid));
            bytes = fread(fid, inf, "*uint8");
        end

        function pressKey(app, key, modifier)
            %PRESSKEY Send the browser's window one key press.
            app.onFigureKeyPress(struct(Key = key, Modifier = {cellstr(modifier)}));
        end

        function closeBrowser(app)
            %CLOSEBROWSER Take the window down without its close request (no prompt, no preferences).
            if isvalid(app) && ~isempty(app.Fig) && isvalid(app.Fig)
                delete(app.Fig);
            end
        end

        function dropFolder(folder)
            %DROPFOLDER Remove a test's folder; one that will not go is left for the system to clear.
            if isfolder(folder)
                [~, ~] = rmdir(folder, "s");
            end
        end
    end

    methods (Access = private)
        function releaseIsolation(testCase)
            testCase.Isolated = [];
        end
    end

    methods (Static, Access = private)
        function restorePreferences(group, saved)
            % The saved values go back before anything is removed, so a failure
            % part way leaves the group holding too much rather than nothing.
            names = fieldnames(saved);

            if isempty(names)
                if ispref(group)
                    rmpref(group);
                end
                return
            end

            setpref(group, names, struct2cell(saved));

            invented = setdiff(fieldnames(getpref(group)), names);
            if ~isempty(invented)
                rmpref(group, invented);
            end
        end
    end
end
