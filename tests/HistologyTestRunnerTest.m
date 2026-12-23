classdef HistologyTestRunnerTest < matlab.unittest.TestCase
    %HISTOLOGYTESTRUNNERTEST How a function-style suite's outcome is read (HistologyLegacySuiteTest.runSuite).
    %   Each test writes a small suite of its own into a temporary folder that
    %   is on the path for the length of the test.

    properties
        Folder string
    end

    methods (TestMethodSetup)
        function makeFolder(testCase)
            testCase.Folder = string(tempname);
            mkdir(testCase.Folder);
            addpath(testCase.Folder);
            testCase.addTeardown(@() testCase.dropFolder());
        end
    end

    methods
        function dropFolder(testCase)
            rmpath(testCase.Folder);
            [~, ~] = rmdir(testCase.Folder, "s");
        end

        function writeSuite(testCase, name, lines)
            writelines(lines, fullfile(testCase.Folder, name + ".m"));
            rehash
        end
    end

    methods (Test)
        function aReturnedCountIsTheOutcome(testCase)
            testCase.writeSuite("stub_suite_counts", [ ...
                "function varargout = stub_suite_counts()"; ...
                "fprintf(""FAIL  one: it broke\n"");"; ...
                "varargout{1} = 2;"; ...
                "end"]);
            nFailed = HistologyLegacySuiteTest.runSuite("stub_suite_counts");
            testCase.verifyEqual(nFailed, 2, "The suite's own count was not taken.");
        end

        function failuresAreCountedFromTheLogOfASuiteThatReturnsNothing(testCase)
            testCase.writeSuite("stub_suite_prints", [ ...
                "function stub_suite_prints()"; ...
                "fprintf(""PASS  one\n"");"; ...
                "fprintf(2, ""FAIL  two: it broke\n"");"; ...
                "fprintf(2, ""1 check(s) failed.\n"");"; ...
                "end"]);
            [nFailed, failures] = HistologyLegacySuiteTest.runSuite("stub_suite_prints");
            testCase.verifyEqual(nFailed, 1, "The FAIL line in the log was not counted.");
            testCase.verifyEqual(failures(:), "FAIL  two: it broke", "The failed check was not named.");
        end

        function aSkippedCheckIsNamedAndIsNotAFailure(testCase)
            testCase.writeSuite("stub_suite_skips", [ ...
                "function varargout = stub_suite_skips()"; ...
                "fprintf(""PASS  one\n"");"; ...
                "fprintf(""SKIP  two: no toolbox\n"");"; ...
                "fprintf(""All checks passed; 1 skipped.\n"");"; ...
                "varargout{1} = 0;"; ...
                "varargout{2} = 1;"; ...
                "end"]);
            [nFailed, failures, skipped] = HistologyLegacySuiteTest.runSuite("stub_suite_skips");
            testCase.verifyEqual(nFailed, 0, "A skipped check was counted as failed.");
            testCase.verifyEmpty(failures, "A skipped check was named as failed.");
            testCase.verifyEqual(numel(skipped), 1, "The skipped check was not counted.");
            testCase.verifyEqual(skipped(:), "SKIP  two: no toolbox", "The skipped check was not named.");
        end

        function aClosingLineWithSkipsCountsAsHavingFinished(testCase)
            testCase.writeSuite("stub_suite_prints_skip", [ ...
                "function stub_suite_prints_skip()"; ...
                "fprintf(""SKIP  one: no data\n"");"; ...
                "fprintf(""All checks passed; 1 skipped.\n"");"; ...
                "end"]);
            [nFailed, ~, skipped] = HistologyLegacySuiteTest.runSuite("stub_suite_prints_skip");
            testCase.verifyEqual(nFailed, 0, "A suite that only skipped was counted as failed.");
            testCase.verifyEqual(skipped(:), "SKIP  one: no data", "The skipped check was not named.");
        end

        function aSuiteThatSaysNothingOfItsEndIsAnError(testCase)
            testCase.writeSuite("stub_suite_silent", [ ...
                "function stub_suite_silent()"; ...
                "fprintf(""PASS  one\n"");"; ...
                "end"]);
            testCase.verifyError(@() HistologyLegacySuiteTest.runSuite("stub_suite_silent"), ...
                "HistologyLegacySuiteTest:NoOutcome", ...
                "A suite that returned no count and never said it finished was taken as passed.");
        end
    end
end
