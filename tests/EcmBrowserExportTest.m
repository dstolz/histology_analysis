classdef EcmBrowserExportTest < EcmBrowserTestCase
    %ECMBROWSEREXPORTTEST What leaves the ECM Browser: the group means, the bundle, and their records.
    %   The numbers are compared with values worked out by hand on sections of
    %   known profile, prepared without smoothing or surface alignment so that
    %   the grid holds exactly the samples given. Every test runs with
    %   HISTDB_NO_CLIENT=1, as on a computer without the lab database client,
    %   but the one that is about the client, which is skipped when the run
    %   itself was started with it.

    properties (Constant)
        Tol = 1e-9
    end

    properties
        NoClientOnEntry (1,1) string = ""
    end

    methods (TestMethodSetup)
        function withoutClient(testCase)
            fallback = histdb_test_fallback();   % a save that wrote nothing keeps its record there
            testCase.addTeardown(@() delete(fallback));
            old = string(getenv("HISTDB_NO_CLIENT"));
            testCase.NoClientOnEntry = old;
            testCase.addTeardown(@() EcmBrowserExportTest.useClient(old));
            EcmBrowserExportTest.useClient("1");
        end
    end

    methods (Test)
        function groupsHoldTheMeanAndSem(testCase)
            % d, d + 3 and d + 9: the mean is d + 4, the SD sqrt(21), the SEM sqrt(7).
            d = (0:10:100)';
            B = testCase.openBrowser(testCase.threeSections());
            testCase.showOneMean(B, "sem");

            T = testCase.savedGroups(B);
            testCase.assertEqual(string(T.Properties.VariableNames), ...
                ["Tile" "Group" "Depth" "Mean" "Lo" "Hi" "N" "ErrorBand"]);
            testCase.verifyEqual(T.Depth, d, AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Mean, d + 4, "Wrong mean.", AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Lo, d + 4 - sqrt(7), "Wrong lower edge.", AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Hi, d + 4 + sqrt(7), "Wrong upper edge.", AbsTol = testCase.Tol);
            testCase.verifyEqual(T.N, repmat(3, 11, 1));
            testCase.verifyEqual(unique(T.ErrorBand), "sem");
            testCase.verifyEqual(unique(T.Group), "all");
            testCase.verifyEqual(unique(T.Tile), "all");
        end

        function groupsHoldTheTInterval(testCase)
            d = (0:10:100)';
            B = testCase.openBrowser(testCase.threeSections());
            testCase.showOneMean(B, "ci95");

            T = testCase.savedGroups(B);
            testCase.verifyEqual(T.Lo, d + 4 - 4.3027 * sqrt(7), AbsTol = 1e-3);
            testCase.verifyEqual(T.Hi, d + 4 + 4.3027 * sqrt(7), AbsTol = 1e-3);
            testCase.verifyEqual(unique(T.ErrorBand), "ci95");
        end

        function groupsHoldTheStandardDeviation(testCase)
            d = (0:10:100)';
            B = testCase.openBrowser(testCase.threeSections());
            testCase.showOneMean(B, "std");

            T = testCase.savedGroups(B);
            testCase.verifyEqual(T.Lo, d + 4 - sqrt(21), AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Hi, d + 4 + sqrt(21), AbsTol = testCase.Tol);
            testCase.verifyEqual(unique(T.ErrorBand), "std");
        end

        function groupsHoldTheBootstrapEdgesOfTwoSections(testCase)
            % A quarter of the resamples hold only the one section and a quarter
            % only the other, so the percentiles are the two sections. They
            % cross at 50, where the lower one becomes the upper.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2"], ["L" "R"], {[d, d], [d, 100 - d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "bootstrap 95%");

            T = testCase.savedGroups(B);
            testCase.verifyEqual(T.Mean, repmat(50, 11, 1), AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Lo, min(d, 100 - d), AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Hi, max(d, 100 - d), AbsTol = testCase.Tol);
        end

        function theDepthColumnNamesTheUnit(testCase)
            A = testCase.threeSections();
            A.unit = "um";
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");

            names = string(testCase.savedGroups(B).Properties.VariableNames);
            testCase.verifyEqual(names(3), "Depth_um");
        end

        function groupsEqualWhatIsDrawn(testCase)
            % S1 has three sections, one of which stops at 50; S2 has two.
            d = (0:10:100)';
            short = (0:10:50)';
            A = testCase.sections(["S1" "S1" "S1" "S2" "S2"], ["L" "L" "R" "L" "R"], ...
                {[d, d], [d, 2 * d], [short, short + 5], [d, 40 + 0 * d], [d, 100 - d]});
            B = testCase.openBrowser(A);

            for band = ["sem" "std" "ci95" "bootstrap 95%"]
                testCase.showOneMean(B, band);
                B.GroupDropDown.Value = "SubjectID";
                B.refresh();
                T = B.viewData().groups;

                for group = ["S1" "S2"]
                    rows = T(T.Group == group, :);
                    curve = testCase.drawn(B, "line", group);
                    testCase.assertNumElements(curve, 1);
                    testCase.verifyEqual(rows.Depth, curve.XData(:), AbsTol = testCase.Tol);
                    testCase.verifyEqual(rows.Mean, curve.YData(:), ...
                        "The mean written is not the mean drawn.", AbsTol = testCase.Tol);

                    patch = testCase.drawn(B, "band", group);
                    testCase.assertNumElements(patch, 1, "No " + band + " band was drawn.");
                    testCase.verifyEqual([rows.Lo; flipud(rows.Hi)], patch.YData(:), ...
                        "The " + band + " band written is not the one drawn.", ...
                        AbsTol = testCase.Tol);
                end
            end
        end

        function aGroupOfOneSectionHasNoBand(testCase)
            B = testCase.openBrowser(testCase.oneAndTwoSections());
            testCase.showOneMean(B, "sem");
            B.GroupDropDown.Value = "SubjectID";
            B.refresh();

            T = B.viewData().groups;
            lone = T(T.Group == "S1", :);
            testCase.verifyEqual(lone.N, ones(11, 1));
            testCase.verifyTrue(all(isnan([lone.Lo; lone.Hi])), ...
                "One section was given an error band.");
            testCase.verifyTrue(all(isfinite(T.Lo(T.Group == "S2"))));
        end

        function eachDepthCountsTheSectionsThatReachIt(testCase)
            % Two sections stop at 50, so past it the mean is the third alone.
            d = (0:10:100)';
            short = (0:10:50)';
            A = testCase.sections(["S1" "S2" "S3"], ["L" "L" "R"], ...
                {[d, d], [short, short + 3], [short, short + 6]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");

            T = testCase.savedGroups(B);
            deep = d > 50;
            testCase.verifyEqual(T.N, 3 - 2 * deep);
            testCase.verifyEqual(T.Mean, d + 3 * ~deep, AbsTol = testCase.Tol);
            testCase.verifyTrue(all(isnan([T.Lo(deep); T.Hi(deep)])), ...
                "A band was written where one section is left.");
            testCase.verifyTrue(all(isfinite([T.Lo(~deep); T.Hi(~deep)])));
        end

        function theMetricSummaryGivesOneRowPerMean(testCase)
            % S1 has 10 and 20 on the left and 40 on the right; S2 has 7.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S1" "S1" "S2"], ["L" "L" "R" "L"], ...
                {[d, 10 + 0 * d], [d, 20 + 0 * d], [d, 40 + 0 * d], [d, 7 + 0 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");
            B.ShowDropDown.Value = "metric summary";
            B.MetricDropDown.Value = "mean";
            B.GroupDropDown.Value = "SubjectID";
            B.MarkerDropDown.Value = "Hemisphere";
            B.refresh();

            T = B.viewData().groups;
            testCase.assertEqual(height(T), 3, "There are three means on the plot.");
            testCase.verifyEqual(T.Group, ["S1"; "S1"; "S2"]);
            testCase.verifyEqual(T.Marker_Hemisphere, ["L"; "R"; "L"]);
            testCase.verifyEqual(T.Metric, repmat("mean", 3, 1));
            testCase.verifyEqual(T.Mean, [15; 40; 7], AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Lo, [10; NaN; NaN], AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Hi, [20; NaN; NaN], AbsTol = testCase.Tol);
            testCase.verifyEqual(T.N, [2; 1; 1]);
        end

        function theMeansCanBeSavedFromAViewOfTheSections(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            testCase.showOneMean(B, "std");
            wanted = B.viewData().groups;
            B.ShowDropDown.Value = "sections";
            B.refresh();

            testCase.verifyEqual(B.viewData().groups, wanted);
            testCase.savedGroups(B);
            testCase.verifySubstring(B.StatusLabel.Text, "the plot shows sections");
        end

        function aPeakSummaryGivesTheMeansOfTheGroupMean(testCase)
            % S1 has 10 on the left and 40 on the right, S2 has 20 and 60.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S1" "S2" "S2"], ["L" "R" "L" "R"], ...
                {[d, 10 + 0 * d], [d, 40 + 0 * d], [d, 20 + 0 * d], [d, 60 + 0 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");
            B.GroupDropDown.Value = "SubjectID";
            B.LineStyleDropDown.Value = "Hemisphere";
            B.ShowDropDown.Value = "peak summary";
            B.refresh();

            T = testCase.savedGroups(B);
            testCase.assertTrue(ismember("LineStyle_Hemisphere", ...
                string(T.Properties.VariableNames)), "The means are not divided by the line style.");
            top = T(T.Depth == 0, :);
            testCase.verifyEqual(top.Group, ["S1"; "S1"; "S2"; "S2"]);
            testCase.verifyEqual(top.LineStyle_Hemisphere, ["L"; "R"; "L"; "R"]);
            testCase.verifyEqual(top.Mean, [10; 40; 20; 60], AbsTol = testCase.Tol);
            testCase.verifyEqual(T.N, ones(44, 1));
            testCase.verifySubstring(B.StatusLabel.Text, ...
                "the plot shows peak summary: the means saved are those Show = group mean draws");

            B.ShowDropDown.Value = "group mean";
            B.refresh();
            testCase.verifyEqual(testCase.savedGroups(B), T);
        end

        function aPeakSummaryComparesAsTheGroupMeanDoes(testCase)
            % S2 against S1 is 15 - 10 on the left and 70 - 40 on the right. The
            % peak summary draws no line, so it compares the subjects' averages:
            % 42.5 - 25.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S1" "S2" "S2"], ["L" "R" "L" "R"], ...
                {[d, 10 + 0 * d], [d, 40 + 0 * d], [d, 15 + 0 * d], [d, 70 + 0 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");
            B.LineStyleDropDown.Value = "Hemisphere";
            B.ShowDropDown.Value = "peak summary";
            B.setComparison("difference", "SubjectID", reference = "S1", within = "(none)");

            v = B.viewData();
            testCase.verifyEqual(v.values, repmat(17.5, 11, 1), AbsTol = testCase.Tol);
            testCase.verifyEqual(height(v.sections), 1);
            top = v.groups(v.groups.Depth == 0, :);
            testCase.assertEqual(height(top), 2, "There is one mean per hemisphere.");
            testCase.verifyEqual(top.LineStyle_Hemisphere, ["L"; "R"]);
            testCase.verifyEqual(top.Mean, [5; 30], AbsTol = testCase.Tol);

            % The other tables are still of what the peak summary draws.
            file = fullfile(testCase.newFolder(), "sections.csv");
            testCase.assertEqual(B.saveData(file, Layout = "sections"), string(file));
            testCase.verifyEqual(height(readtable(file)), 1);
        end

        function aGroupMeanWithNothingToCompareIsNotSaved(testCase)
            % Matched on the hemisphere too, the two sections have no partner.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2"], ["L" "R"], {[d, 10 + 0 * d], [d, 15 + 0 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");
            B.LineStyleDropDown.Value = "Hemisphere";
            B.ShowDropDown.Value = "peak summary";
            B.setComparison("difference", "SubjectID", reference = "S1", within = "(none)");
            testCase.assertNumElements(B.viewData().rows, 1);

            file = fullfile(testCase.newFolder(), "means.csv");
            testCase.verifyEqual(B.saveData(file, Layout = "groups"), "");
            testCase.verifyFalse(isfile(file));
            testCase.verifySubstring(B.StatusLabel.Text, "Sections are matched on Hemisphere");
        end

        function aNameWithoutAnExtensionIsACsv(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            base = fullfile(testCase.newFolder(), "means");
            file = B.saveData(base, Layout = "groups");
            testCase.assertEqual(file, string(base) + ".csv");
            testCase.assertTrue(isfile(file), "The name handed back is of no file.");
            testCase.verifySubstring(B.StatusLabel.Text, "means.csv");

            rec = testCase.onlyRecord(fileparts(base));
            testCase.verifyEqual(string(rec.outputs.path), file);
            testCase.verifyEqual(rec.outputs.bytes, dir(file).bytes);
        end

        function aTxtFileIsTabSeparated(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            testCase.showOneMean(B, "sem");
            folder = testCase.newFolder();
            wanted = ["Tile" "Group" "Depth" "Mean" "Lo" "Hi" "N" "ErrorBand"];

            lines = readlines(B.saveData(fullfile(folder, "means.txt"), Layout = "groups"));
            testCase.verifyEqual(lines(1), strjoin(wanted, char(9)));
            lines = readlines(B.saveData(fullfile(folder, "means.csv"), Layout = "groups"));
            testCase.verifyEqual(lines(1), strjoin(wanted, ","));
        end

        function fieldsNamedLikeTheColumnsAreKept(testCase)
            A = testCase.threeSections();
            A.grid.files.Section = ["a"; "b"; "c"];
            A.grid.files.Value = ["low"; "low"; "high"];
            A.grid.files.Depth = ["p"; "q"; "q"];
            B = testCase.openBrowser(A);

            file = fullfile(testCase.newFolder(), "long.csv");
            testCase.assertEqual(B.saveData(file, Layout = "long"), string(file));
            T = readtable(file, TextType = "string", Delimiter = ",");
            testCase.assertTrue(all(ismember(["Section_1" "Value_1" "Depth_1"], ...
                string(T.Properties.VariableNames))), "A field of the sections was dropped.");
            testCase.verifyEqual(T.Section_1, repelem(["a"; "b"; "c"], 11));
            testCase.verifyEqual(T.Value_1, repelem(["low"; "low"; "high"], 11));
            testCase.verifyEqual(T.Depth_1, repelem(["p"; "q"; "q"], 11));
            testCase.verifyEqual(T.Depth, repmat((0:10:100)', 3, 1), AbsTol = testCase.Tol);
        end

        function aControlChangedWhileAPlotIsSavedIsNotInItsRecord(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.setTiling(["AtlasPlate" "Hemisphere"]);
            changer = testCase.filterDuringDraw(B, "ECM Browser export");

            file = fullfile(testCase.newFolder(), "plot.png");
            testCase.assertEqual(B.savePlot(file), string(file));
            stop(changer);
            testCase.assertTrue(changer.UserData, "No filter was set while the figure was drawn.");

            rec = testCase.onlyRecord(fileparts(file));
            testCase.verifyEmpty(rec.parameters.View.Filters, ...
                "The record has a filter the saved figure was drawn without.");
            testCase.verifySubstring(B.ViewStatus, "8 of 16 sections");
            testCase.verifyTrue(startsWith(string(B.StatusLabel.Text), "Saved "));
        end

        function aControlChangedWhileAPlotIsPoppedOutIsDrawnAfter(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.setTiling(["AtlasPlate" "Hemisphere"]);
            changer = testCase.filterDuringDraw(B, "ECM Browser");

            f = B.popOut();
            testCase.addTeardown(@() delete(f));
            stop(changer);
            testCase.assertTrue(changer.UserData, "No filter was set while the figure was drawn.");
            testCase.verifySubstring(B.ViewStatus, "8 of 16 sections", ...
                "The status line describes the figure that was popped out.");
        end

        function anEmptyViewHasNoGroups(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            B.DepthMinField.Value = 90;
            B.DepthMaxField.Value = 80;
            B.refresh();
            testCase.verifyEqual(height(B.viewData().groups), 0);
        end

        function theSummaryDescribesTheBandThatWasDrawn(testCase)
            B = testCase.openBrowser(testCase.oneAndTwoSections());
            testCase.showOneMean(B, "bootstrap 95%");
            text = B.summaryText();
            testCase.verifySubstring(text, "2000 resamples of the sections");
            testCase.verifySubstring(text, "seed 20261223");

            B.ErrorDropDown.Value = "ci95";
            B.GroupDropDown.Value = "SubjectID";
            B.refresh();
            text = B.summaryText();
            testCase.verifySubstring(text, "t interval, n - 1 degrees of freedom");
            testCase.verifySubstring(text, "drawn for 1 of 2 means");

            % What is left is one section, which has no band of any kind.
            B.ErrorDropDown.Value = "bootstrap 95%";
            B.setFilter("SubjectID", "S1");
            text = B.summaryText();
            testCase.verifySubstring(text, "no error band was drawn");
            testCase.verifyFalse(contains(text, "resamples"), ...
                "The summary describes a bootstrap that was not drawn.");

            tip = strjoin(reshape(string(B.ErrorDropDown.Tooltip), 1, []), " ");
            testCase.verifyFalse(contains(tip, "Toolbox"), tip);
        end

        function anEmptyComparisonNamesTheNormalization(testCase)
            % No section reaches 200, so none has a scale and none is compared.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S1" "S2" "S2"], ["L" "R" "L" "R"], ...
                {[d, d], [d, 2 * d], [d, d], [d, 3 * d]});
            B = testCase.openBrowser(A);
            B.setNormalization("z-score", [200 300]);
            B.setComparison("difference", "Hemisphere", reference = "L", within = "SubjectID");

            said = "all 4 section(s) left out: z-score";
            testCase.verifySubstring(B.ViewStatus, "Nothing to compare");
            testCase.verifySubstring(B.ViewStatus, said);
            shown = findall(B.PlotPanel, "Type", "uilabel");
            testCase.assertNumElements(shown, 1);
            testCase.verifySubstring(string(shown.Text), said);
        end

        function theBundleHoldsTheWholeView(testCase)
            A = testCase.prepareFixture();
            B = testCase.openBrowser(A);
            B.setFilter("Condition", "Trained");
            B.setNormalization("peak = 1", [0 412.3456789], scope = "within plot");
            B.ShowDropDown.Value = "group mean";
            B.ErrorDropDown.Value = "bootstrap 95%";
            B.GroupDropDown.Value = "Treatment";
            B.DepthMinField.Value = 12.3456789;
            B.DepthMaxField.Value = 600;
            B.refresh();
            settings = B.viewData().settings;

            base = fullfile(testCase.newFolder(), "figure2");
            [written, failed] = B.exportBundle(base);
            testCase.verifyEmpty(failed, strjoin(failed, newline));
            testCase.assertEqual(written, testCase.bundleOf(base));

            for file = reshape(written, 1, [])
                testCase.verifyGreaterThan(dir(file).bytes, 0, file + " is empty");
            end

            testCase.verifyTrue(startsWith(string(B.StatusLabel.Text), "Saved figure2.pdf, "));
            testCase.verifyEqual(B.viewData().settings, settings, "The export changed the view.");

            alone = testCase.newFolder();
            for layout = ["long" "sections" "groups"]
                file = fullfile(alone, layout + ".csv");
                testCase.assertEqual(B.saveData(file, Layout = layout), string(file));
                testCase.verifyEqual(fileread(base + "_" + layout + ".csv"), fileread(file), ...
                    "The bundle and Save data write different " + layout + " tables.");
            end

            testCase.verifySubstring(fileread(base + "_summary.txt"), "2000 resamples");

            target = testCase.openBrowser(A);
            target.setComparison("ratio", "Hemisphere", reference = "R", within = "SubjectID");
            target.setFilter("AtlasPlate", "29");
            target.ErrorDropDown.Value = "std";
            target.DepthMinField.Value = 100;
            target.refresh();
            testCase.runCommands(readlines(base + "_view.m"), target);
            testCase.verifyEqual(target.viewData().settings, settings, ...
                "The commands of the bundle do not give its view back.");

            rec = testCase.onlyRecord(fileparts(base));
            testCase.verifyEqual(string(rec.status), "succeeded");
            testCase.verifyEqual(sort(string({rec.outputs.path})), sort(reshape(written, 1, [])), ...
                "One record names every file of the bundle.");
        end

        function anExtensionIsTakenOffTheBundlesName(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            base = fullfile(testCase.newFolder(), "fig v1.2");
            written = B.exportBundle(base + ".pdf");
            testCase.verifyEqual(written, testCase.bundleOf(base));
        end

        function aFileThatCannotBeWrittenCostsOnlyItself(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            base = fullfile(testCase.newFolder(), "figure3");
            mkdir(base + ".pdf");   % no file can be made under the name of a folder

            [written, failed] = B.exportBundle(base);

            wanted = testCase.bundleOf(base);
            testCase.verifyEqual(written, wanted(2:end));
            testCase.verifyTrue(all(isfile(wanted(2:end))), "A file said to be written is not there.");
            testCase.assertNumElements(failed, 1);
            testCase.verifyTrue(startsWith(failed, wanted(1) + ": "), failed);
            testCase.verifySubstring(B.StatusLabel.Text, "Not written: " + wanted(1));
            testCase.verifySubstring(B.StatusLabel.Text, "figure3_groups.csv");

            rec = testCase.onlyRecord(fileparts(base));
            testCase.verifyEqual(string(rec.status), "failed");
            testCase.verifyEqual(sort(string({rec.outputs.path})), ...
                sort(reshape(wanted(2:end), 1, [])));
        end

        function anEmptyViewGivesNoBundle(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            B.DepthMinField.Value = 90;
            B.DepthMaxField.Value = 80;
            B.refresh();

            folder = testCase.newFolder();
            base = fullfile(folder, "nothing");
            [written, failed] = B.exportBundle(base);
            testCase.verifyEmpty(written);
            testCase.assertNumElements(failed, 7, "Each file that was not written has a line.");
            testCase.verifyEqual(extractBefore(failed, ": "), testCase.bundleOf(base));
            testCase.verifyTrue(all(contains(failed, "No samples between 90 and 80")), failed(1));
            testCase.verifySubstring(B.StatusLabel.Text, "Nothing to export");
            testCase.verifyEmpty(dir(fullfile(folder, "nothing*")));
        end

        function aSaveRecordsTheSourceAsItWasRead(testCase)
            source = fullfile(testCase.newFolder(), "sections.mat");
            testCase.writeText(source, "abc");
            A = testCase.prepareFixture("sourceFiles", source);
            A.options.sourceSnapshots = histdb.fingerprint(source);
            testCase.writeText(source, "written again since");

            B = testCase.openBrowser(A);
            B.ShowDropDown.Value = "group mean";
            B.refresh();
            file = fullfile(testCase.newFolder(), "profiles.csv");
            testCase.assertEqual(B.saveData(file), string(file));

            rec = testCase.onlyRecord(fileparts(file));
            testCase.verifyEqual(string(rec.pipeline_name), "histology_analysis/ecm_browser_data");
            testCase.verifyEqual(string(rec.outputs.path), string(file));
            testCase.verifyEqual(rec.outputs.bytes, dir(file).bytes);
            testCase.verifyEqual(string(rec.inputs.path), string(source));
            testCase.verifyEqual(string(rec.inputs.sha256), ...
                "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", ...
                "The source is not recorded as it was read.");
            testCase.verifyTrue(rec.inputs.changed_since_read);
            testCase.verifyEqual(string(rec.parameters.View.Show), "group mean");
            testCase.verifyFalse(isfield(rec.parameters.Analysis, "sourceSnapshots"), ...
                "The fingerprints are repeated among the settings.");
            testCase.verifyFalse(contains(B.StatusLabel.Text, "source files are not known"));
        end

        function aSaveWithoutSourceFilesSaysSo(testCase)
            B = testCase.openBrowser(testCase.threeSections());
            file = fullfile(testCase.newFolder(), "plot.png");
            testCase.assertEqual(B.savePlot(file), string(file));
            testCase.verifySubstring(B.StatusLabel.Text, "the source files are not known");
            testCase.verifySubstring(B.StatusLabel.Text, "sourceFiles = ");

            rec = testCase.onlyRecord(fileparts(file));
            testCase.verifyEmpty(rec.inputs);
            testCase.verifyEqual(string(rec.outputs.path), string(file));
        end

        function theClientChangesNothingInASave(testCase)
            testCase.assumeNotEqual(testCase.NoClientOnEntry, "1", ...
                "This run keeps the lab database client off (HISTDB_NO_CLIENT=1).");
            B = testCase.openBrowser(testCase.threeSections());
            without = fullfile(testCase.newFolder(), "means.csv");
            testCase.assertEqual(B.saveData(without, Layout = "groups"), string(without));

            testCase.assumeTrue(EcmBrowserExportTest.useClient(""), ...
                "The lab database client is not usable here.");
            [~, restore, top] = histdb_test_client();
            testCase.addTeardown(@() EcmBrowserExportTest.dropClient(restore, top));

            with = fullfile(top, "means.csv");
            testCase.assertEqual(B.saveData(with, Layout = "groups"), string(with));
            testCase.verifyEqual(fileread(with), fileread(without));
            rec = testCase.onlyRecord(top);
            testCase.verifyEqual(string(rec.outputs.path), string(with));
        end
    end

    methods (Access = private)
        function A = sections(testCase, subject, hemisphere, profiles)
            %SECTIONS An analysis of one section per entry, profiles as [depth intensity].
            n = numel(profiles);
            profile = cell(n, 1);
            for k = 1:n
                profile{k} = array2table(profiles{k}, VariableNames = ["Distance", "Intensity"]);
            end

            H = table(subject(:), hemisphere(:), repmat(28, n, 1), ...
                "C:/data/section" + (1:n)' + ".tif", profile, VariableNames = ...
                ["SubjectID", "Hemisphere", "AtlasPlate", "ImagePath", "Profile"]);

            % A moving mean over one sample is the sample.
            A = testCase.prepare(H, "surfaceMode", "none", ...
                "smoothingMethod", "movmean", "smoothingWindow", 1);
        end

        function A = threeSections(testCase)
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2" "S3"], ["L" "L" "R"], ...
                {[d, d], [d, d + 3], [d, d + 9]});
        end

        function A = oneAndTwoSections(testCase)
            %ONEANDTWOSECTIONS One section of S1 and two of S2.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2" "S2"], ["L" "L" "R"], ...
                {[d, d], [d, 2 * d + 1], [d, 3 * d + 5]});
        end

        function showOneMean(~, B, band)
            %SHOWONEMEAN Every section in one group mean on one axes.
            B.ShowDropDown.Value = "group mean";
            B.ErrorDropDown.Value = band;
            B.GroupDropDown.Value = "(none)";
            B.LegendDropDown.Value = "none";
            B.setTiling();
        end

        function changer = filterDuringDraw(testCase, B, name)
            %FILTERDURINGDRAW Filter B once, while the figure NAME is being drawn.
            % The timer waits for the figure to have its title, which comes
            % just before the drawing lets waiting callbacks run. Its
            % UserData says whether it set the filter.
            changer = timer(ExecutionMode = "fixedSpacing", Period = 0.01, ...
                BusyMode = "drop", UserData = false, ...
                TimerFcn = @(t, ~) EcmBrowserExportTest.filterOnce(t, B, name));
            testCase.addTeardown(@() delete(changer));
            testCase.addTeardown(@() stop(changer));
            start(changer);
        end

        function h = drawn(~, B, role, group)
            %DRAWN The artists playing one part of one group: "line", "band", ...
            h = findall(B.PlotPanel, "Tag", "ECMBrowser:styled");
            h = h(arrayfun(@(a) string(a.UserData.Role) == role && ...
                string(a.UserData.Group) == group, h));
        end

        function T = savedGroups(testCase, B)
            %SAVEDGROUPS The groups table, read back from the file it is saved to.
            file = fullfile(testCase.newFolder(), "groups.csv");
            testCase.assertEqual(B.saveData(file, Layout = "groups"), string(file));
            T = readtable(file, TextType = "string", Delimiter = ",");
        end

        function folder = newFolder(testCase)
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() EcmBrowserTestCase.dropFolder(folder));
        end

        function files = bundleOf(~, base)
            files = base + [".pdf"; ".png"; "_long.csv"; "_sections.csv"; ...
                "_groups.csv"; "_summary.txt"; "_view.m"];
        end

        function writeText(~, file, text)
            fid = fopen(file, "w");
            fwrite(fid, uint8(char(text)));
            fclose(fid);
        end

        function rec = onlyRecord(testCase, folder)
            d = dir(fullfile(folder, ".provenance", "*.json"));
            testCase.assertNumElements(d, 1, "Expected one provenance record in " + folder);
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
        end

        function runCommands(~, lines, B) %#ok<INUSD>
            %RUNCOMMANDS Run a bundle's commands on the browser B, one at a time.
            % A command continued over two lines is put on one first.
            text = regexprep(strjoin(lines, newline), "\.\.\.\s*\n\s*", " ");

            for command = reshape(splitlines(text), 1, [])
                if command ~= "" && ~startsWith(command, "%")
                    eval(command);
                end
            end
        end
    end

    methods (Static, Access = private)
        function tf = useClient(value)
            %USECLIENT Set HISTDB_NO_CLIENT, and ask again whether the client is here.
            setenv("HISTDB_NO_CLIENT", char(value));
            tf = histdb.available(Refresh = true);
        end

        function filterOnce(t, B, name)
            %FILTERONCE Set the filter if the figure NAME has got as far as its title.
            if t.UserData
                return
            end

            f = findall(groot, "Type", "figure", "Name", name);

            if isempty(f)
                return
            end

            layout = findall(f, "Type", "tiledlayout");

            if isempty(layout) || strlength(strjoin(string(layout(1).Title.String))) == 0
                return
            end

            t.UserData = true;
            B.setFilter("Condition", "Trained");
        end

        function dropClient(restore, top)
            %DROPCLIENT Put back what histdb_test_client replaced, last first.
            for k = numel(restore):-1:1
                delete(restore{k});
            end

            EcmBrowserTestCase.dropFolder(top);
        end
    end
end
