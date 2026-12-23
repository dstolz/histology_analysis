classdef HistologyLegacySuiteTest < matlab.unittest.TestCase
    %HISTOLOGYLEGACYSUITETEST The function-style suites, each run as one test.
    %   test_histology_browser and test_section_tracker are plain functions
    %   that print PASS / FAIL per check and return normally either way. Here
    %   each runs as one test that fails when any of its checks did, so
    %   run_histology_tests (and tools\Run-Tests.ps1) can report it.
    %
    %   Each suite returns its count of failed checks (nFailed =
    %   test_section_tracker()) and is asked for it. One that returns nothing
    %   is judged by its log: its "FAIL  " lines are counted, and it must have
    %   printed the line it ends on, "All checks passed." or "N check(s)
    %   failed.", since an empty log would otherwise count as no failure.
    %
    %   A check a suite skipped ("SKIP  " lines) leaves the test incomplete.
    %
    %   See also RUN_HISTOLOGY_TESTS.

    properties (TestParameter)
        Suite = struct( ...
            "test_histology_browser", "test_histology_browser", ...
            "test_section_tracker", "test_section_tracker")
    end

    methods (Test)
        function suitePasses(testCase, Suite)
            [nFailed, failures, skipped] = HistologyLegacySuiteTest.runSuite(Suite);
            testCase.verifyEqual(nFailed, 0, sprintf("%s: %d check(s) failed:\n%s", ...
                Suite, nFailed, strjoin(failures, newline)));

            if ~isempty(skipped)
                testCase.assumeFail(sprintf("%s: %d check(s) skipped:\n%s", ...
                    Suite, numel(skipped), strjoin(skipped, newline)));
            end
        end
    end

    methods (Static)
        function [nFailed, failures, skipped] = runSuite(name)
            %RUNSUITE Run function-style suite NAME; the count and lines of its failed checks,
            %   and the lines of its skipped ones.
            name = string(name);
            logFile = string(tempname) + ".log";
            cleanLog = onCleanup(@() HistologyLegacySuiteTest.dropFile(logFile));

            diary(char(logFile));
            stopDiary = onCleanup(@() diary("off"));
            if nargout(char(name)) ~= 0
                nFailed = feval(char(name));
            else
                feval(char(name));
                nFailed = NaN;
            end
            clear stopDiary

            text = "";
            if isfile(logFile)
                text = string(fileread(logFile));
            end
            lines = splitlines(text);
            failures = strtrim(lines(startsWith(lines, "FAIL  ")));
            skipped = strtrim(lines(startsWith(lines, "SKIP  ")));
            if isnan(nFailed)
                if ~contains(text, ["All checks passed.", "All checks passed;", ...
                        "check(s) failed.", "check(s) failed;"])
                    error("HistologyLegacySuiteTest:NoOutcome", ...
                        "%s returned no count of failed checks, and its log does not say it ran to the end.", name);
                end
                nFailed = numel(failures);
            end
        end

        function dropFile(file)
            if isfile(file)
                delete(file);
            end
        end
    end
end
