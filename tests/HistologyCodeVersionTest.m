classdef HistologyCodeVersionTest < matlab.unittest.TestCase
    %HISTOLOGYCODEVERSIONTEST histology_code_version: which code is running.

    methods (Test)
        function namesTheCheckout(testCase)
            info = histology_code_version(Refresh = true);
            testCase.assumeNotEqual(info.Commit, "", "Not a git checkout, or no git on this machine.");
            testCase.verifyMatches(info.Commit, "^[0-9a-f]{7,}$");
            testCase.verifyTrue(startsWith(info.Version, info.Commit));
            testCase.verifyEqual(endsWith(info.Version, "-dirty"), info.Dirty);
            testCase.verifyEqual(contains(info.Text, "(with uncommitted changes)"), info.Dirty);
            testCase.verifyTrue(isfolder(info.Root));
        end

        function browserScopeIsTheBrowserFolder(testCase)
            repo = histology_code_version(Scope = "repo");
            browser = histology_code_version(Scope = "browser");
            testCase.verifyEqual(browser.Root, fullfile(repo.Root, "histology_browser"));
            testCase.verifyEqual(browser.Scope, "browser");
        end

        function namesTheMatlabRelease(testCase)
            info = histology_code_version();
            testCase.verifyMatches(info.MatlabRelease, "^R20\d\d[ab]", "The release is not named as R20xxa or R20xxb.");
        end

        function answersFromTheCacheWithinAMinute(testCase)
            % In a repository of its own, whose state changes between the calls.
            folder = string(tempname);
            code = fullfile(folder, "histology_browser");
            mkdir(code);
            testCase.addTeardown(@() removeFolder(folder));
            copyfile(which("histology_code_version"), code);
            for command = ["init -q", "add -A", "commit -q -m first"]
                [status, ~] = system(sprintf(['git -C "%s" -c user.name=t -c user.email=t@example.org ' ...
                    '-c commit.gpgsign=false %s'], folder, command));
                testCase.assumeEqual(status, 0, "No git on this machine.");
            end
            addpath(code);
            testCase.addTeardown(@() rmpath(code));
            testCase.assertEqual(string(which("histology_code_version")), ...
                string(fullfile(code, "histology_code_version.m")));

            first = histology_code_version(Refresh = true);
            testCase.assertMatches(first.Version, "^[0-9a-f]{7,}$");
            writelines("% an edit", fullfile(folder, "edited.m"));

            testCase.verifyEqual(histology_code_version(), first, ...
                "A second call within a minute should not ask git again.");
            testCase.verifyEqual(histology_code_version(Refresh = true).Version, first.Version + "-dirty", ...
                "Refresh asks git, whatever is kept.");
        end
    end
end


function removeFolder(folder)
%REMOVEFOLDER Delete a repository; what git keeps read-only is left to the system.
[~, ~] = rmdir(folder, "s");
end
