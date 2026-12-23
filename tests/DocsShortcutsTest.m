classdef DocsShortcutsTest < matlab.unittest.TestCase
    %DOCSSHORTCUTSTEST The wiki's shortcut page names every key the browser binds.
    %   The bindings and the way a chord is written come from the browser's own
    %   key table, so a shortcut added there fails here until the page has it.
    %   No window is opened.
    %
    %   See also HISTOLOGYIMAGEBROWSER, RUN_HISTOLOGY_TESTS.

    methods (TestClassSetup)
        function findTheCode(testCase)
            repo = fileparts(fileparts(mfilename("fullpath")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, "histology_browser")));
        end
    end

    methods (Test)
        function everyShortcutIsOnThePage(testCase)
            repo = fileparts(fileparts(mfilename("fullpath")));
            page = string(fileread(fullfile(repo, "docs", "wiki", "Keyboard-Shortcuts.md")));

            bindings = HistologyImageBrowser.keyBindings();
            testCase.assertNotEmpty(bindings);

            missing = strings(0, 1);

            for iBinding = 1:numel(bindings)
                % The page sets each chord off as code, so Ctrl+E is not
                % taken to be named by a longer one.
                chord = HistologyImageBrowser.shortcutLabel(bindings(iBinding));

                if ~contains(page, "`" + chord + "`")
                    missing(end + 1, 1) = chord; %#ok<AGROW>
                end
            end

            testCase.verifyEmpty(missing, ...
                "Not on docs/wiki/Keyboard-Shortcuts.md: " + strjoin(missing, ", "));
        end
    end
end
