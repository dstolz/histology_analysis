classdef (Abstract) EcmBrowserTestCase < matlab.unittest.TestCase
    %ECMBROWSERTESTCASE Base class for tests that open the ECM Browser.
    %   A test class that derives from this one gets, for the length of the
    %   class: the repository on the path, the lab database client isolated
    %   (histdb.isolate), and the ECM Browser's saved configurations emptied,
    %   then put back as they were. prepareFixture gives the analysis struct of
    %   the ECM test fixture, and openBrowser a browser on an analysis struct,
    %   closed when the test ends.
    %
    %   The suites run under matlab -batch, where nobody can answer a dialog: a
    %   test must never reach uiconfirm, uigetfile, uiputfile or questdlg.
    %
    %   See also ECM_TEST_FIXTURE, ECM_PREPARE_ANALYSIS_DATA, RUN_HISTOLOGY_TESTS.

    properties (Constant, Access = private)
        PrefGroup = 'ECMBrowser'    % ECMBrowser keeps the name private
    end

    properties (Access = private)
        Isolated    % histdb.isolate's guard, held until the class is done
    end

    methods (TestClassSetup)
        function isolateTheClass(testCase)
            here = fileparts(mfilename("fullpath"));
            repo = fileparts(here);
            addpath(repo, fullfile(repo, "histology_browser"), ...
                fullfile(repo, "ECM_Analysis"), here);

            testCase.Isolated = histdb.isolate();
            testCase.addTeardown(@() testCase.releaseIsolation());

            group = EcmBrowserTestCase.PrefGroup;
            saved = struct();
            if ispref(group)
                saved = getpref(group);
                rmpref(group);
            end
            testCase.addTeardown(@() EcmBrowserTestCase.restorePreferences(group, saved));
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

        function startWithNothingSaved(~)
            % Each test starts with no saved configuration of an earlier one.
            group = EcmBrowserTestCase.PrefGroup;
            if ispref(group)
                rmpref(group);
            end
        end
    end

    methods (Access = protected)
        function [A, histology] = prepareFixture(testCase, varargin)
            %PREPAREFIXTURE The ECM fixture's sections, joined to its project sheet and prepared.
            %   [A, histology] = prepareFixture(testCase) prepares with fileVar
            %   "ImagePath", groupVars SubjectID, AtlasPlate and Treatment,
            %   smoothingWindow 25 and verbose false. Name-value pairs replace
            %   or add options of ecm_prepare_analysis_data.
            folder = string(tempname);
            [H, projectFile] = ecm_test_fixture(folder);
            testCase.addTeardown(@() EcmBrowserTestCase.dropFolder(folder));

            histology = ecm_attach_project_info(H, projectFile);
            A = testCase.prepare(histology, varargin{:});
        end

        function A = prepare(~, histology, varargin)
            %PREPARE ecm_prepare_analysis_data on a sections table, with prepareFixture's options.
            options = struct();
            options.fileVar = "ImagePath";
            options.groupVars = ["SubjectID", "AtlasPlate", "Treatment"];
            options.smoothingWindow = 25;
            options.verbose = false;
            for k = 1:2:numel(varargin)
                options.(char(varargin{k})) = varargin{k + 1};
            end

            args = namedargs2cell(options);
            A = ecm_prepare_analysis_data(histology, args{:});
        end

        function B = openBrowser(testCase, A)
            %OPENBROWSER An ECM Browser on the analysis struct A.
            B = ECMBrowser(A);
            testCase.addTeardown(@() EcmBrowserTestCase.closeBrowser(B));
        end
    end

    methods (Static)
        function closeBrowser(B)
            %CLOSEBROWSER Take the window down.
            if isvalid(B) && ~isempty(B.Fig) && isvalid(B.Fig)
                delete(B.Fig);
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
