classdef EcmBrowserViewTest < EcmBrowserTestCase
    %ECMBROWSERVIEWTEST What the ECM Browser says about its view, and how a view is put back.
    %   The fixture holds 16 sections: subjects 1 to 4, hemispheres L and R,
    %   plates 29 and 31. Vehicle and GM6001 have 4 sections each, two in each
    %   hemisphere; Control L and Control R have 2; subject 4 has no treatment.

    methods (Test)
        function theHelpMenuHasTheLabDatabaseEntries(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            for tag = ["LabDatabaseMenu", "LabDatabaseHelpMenu", ...
                    "LabDatabaseLampHelpMenu", "LabDatabaseWindowHelpMenu"]
                testCase.verifyNumElements(findall(B.Fig, "Tag", tag), 1, "Help > " + tag);
            end
        end

        function commandsRebuildTheViewFromAnyState(testCase)
            A = testCase.prepareFixture();
            source = testCase.openBrowser(A);
            source.setComparison("difference", "Treatment", ...
                reference = "Vehicle", within = "AtlasPlate");
            source.setFilter("Condition", "Trained");
            source.setFilter("AtlasPlate", "31", keep = false);
            source.GroupDropDown.Value = "(none)";
            source.MetricDropDown.Value = "integral";
            source.DepthMinField.Value = 0;
            source.DepthMaxField.Value = 600;
            source.refresh();

            target = testCase.openBrowser(A);
            testCase.disturb(target);
            testCase.runCommands(source.viewCommands(Variable = "target"), target);

            wanted = source.viewData();
            got = target.viewData();
            testCase.verifyEqual(got.settings, wanted.settings, ...
                "the commands left a control as the browser had it before");
            testCase.verifyEqual(got.depth, wanted.depth);
            testCase.verifyEqual(got.values, wanted.values);
            testCase.verifyEqual(size(got.values, 2), 1, ...
                "plate 29 of the trained animals makes one comparison");
        end

        function commandsKeepEveryPartOfTheView(testCase)
            % An open-ended reference window, an OR of two filters, a grid of
            % two fields, all four ways of telling curves apart, and a style.
            A = testCase.prepareFixture();
            source = testCase.openBrowser(A);
            source.setNormalization("% of baseline", [200 Inf], scope = "within plot");
            source.setFilter("Condition", "Trained");
            source.setFilter("SubjectID", "SUBJ-ID-4");
            source.setFilter(match = "any");
            source.setTiling(["AtlasPlate" "Hemisphere"]);
            source.GroupDropDown.Value = "SubjectID";
            source.MarkerDropDown.Value = "Condition";
            source.LineStyleDropDown.Value = "Hemisphere";
            source.ShowDropDown.Value = "group mean";
            source.ErrorDropDown.Value = "ci95";
            source.setGroupStyle("SubjectID", "SUBJ-ID-1", ...
                Color = [0.1 0.2 0.3], LineStyle = ":", Marker = "d");
            source.refresh();

            target = testCase.openBrowser(A);
            testCase.disturb(target);
            testCase.runCommands(source.viewCommands(Variable = "target"), target);

            wanted = source.viewData();
            got = target.viewData();
            testCase.verifyEqual(got.settings, wanted.settings);
            testCase.verifyEqual(got.settings.RefMax, Inf);
            testCase.verifyEqual(numel(got.rows), 12, ...
                "Subjects 1 and 2 are trained, and subject 4 is asked for by name.");
            testCase.verifyEqual(got.values, wanted.values);
            testCase.verifyEqual(testCase.colorOf(target, "SUBJ-ID-1"), [0.1 0.2 0.3]);

            % The first line holds the time.
            wanted = source.viewCommands(Variable = "B");
            got = target.viewCommands(Variable = "B");
            testCase.verifyEqual(got(2:end), wanted(2:end), ...
                "the two browsers do not describe one view");
        end

        function aFilterThatKeepsNothingIsWrittenOut(testCase)
            A = testCase.prepareFixture();
            source = testCase.openBrowser(A);
            source.FilterFieldDropDown.Value = "Treatment";
            testCase.change(source.FilterFieldDropDown);
            source.FilterValuesListBox.Value = {};
            testCase.change(source.FilterValuesListBox);
            testCase.assertEmpty(source.viewData().rows);

            target = testCase.openBrowser(A);
            testCase.runCommands(source.viewCommands(Variable = "target"), target);
            testCase.verifyEmpty(target.viewData().rows, ...
                "the commands of an empty view draw every section");
            testCase.verifyEqual(target.viewData().settings, source.viewData().settings);

            % A field named with no values is still left unconstrained.
            target.setFilter("Treatment");
            testCase.verifyNumElements(target.viewData().rows, 16);
            testCase.verifyError(@() target.setFilter(none = true), ...
                "ECMBrowser:FilterNoneWithValues");
        end

        function resetViewLeavesPoppedOutFiguresAlone(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            palette = testCase.colorOf(B, "Vehicle");
            B.setGroupStyle("Treatment", "Vehicle", Color = [0 0 0]);
            f = B.popOut();
            testCase.addTeardown(@() delete(f));

            B.resetView();
            testCase.verifyEqual(testCase.colorIn(f, "Vehicle"), [0 0 0], ...
                "resetView repainted a figure that was finished");
            testCase.verifyEqual(testCase.colorOf(B, "Vehicle"), palette);

            % A later choice for another group repaints the figure as well.
            B.setGroupStyle("Treatment", "GM6001", Color = [0 1 0]);
            testCase.verifyEqual(testCase.colorIn(f, "Vehicle"), [0 0 0]);
        end

        function valuesInViewDoNotShareALineStyle(testCase)
            A = testCase.prepareFixture();
            A.grid.files.Slot = "s" + mod((0:15)', 8);
            B = testCase.openBrowser(A);
            B.LineStyleDropDown.Value = "Slot";
            B.refresh();
            testCase.verifySubstring(B.ViewStatus, "8 values of Slot share 4 line styles");

            % The second and third keep the styles of their places in the list.
            B.setFilter("Slot", ["s1" "s2"]);
            testCase.verifyEqual(testCase.lineStyles(B, ["s1" "s2"]), ["--" ":"]);
            testCase.verifyFalse(contains(B.ViewStatus, "line styles"), B.ViewStatus);

            % The first and fifth would both be solid.
            B.setFilter("Slot", ["s0" "s4"]);
            testCase.verifyEqual(testCase.lineStyles(B, ["s0" "s4"]), ["-" "--"]);
        end

        function theFigureNamesNoBandItDoesNotHave(testCase)
            A = testCase.prepareFixture();
            A.grid.files.Slot = "s" + (0:15)';
            B = testCase.openBrowser(A);
            B.setTiling();
            B.ErrorDropDown.Value = "sem";

            for show = ["group mean" "metric summary"]
                B.ShowDropDown.Value = show;
                B.GroupDropDown.Value = "Treatment";
                B.refresh();
                testCase.verifySubstring(testCase.layoutText(B, "Subtitle"), "SEM across sections");

                B.GroupDropDown.Value = "Slot";     % one section to each mean
                B.refresh();
                testCase.verifyFalse(contains(testCase.layoutText(B, "Subtitle"), "SEM"), ...
                    "the subtitle of a " + show + " names a band that was not drawn");
            end
        end

        function aFieldNameOnTheAxisIsPlainText(testCase)
            A = testCase.prepareFixture();
            A.grid.files.Slot_ID = "s" + mod((0:15)', 2);
            B = testCase.openBrowser(A);
            B.setTiling();
            B.GroupDropDown.Value = "Slot_ID";
            B.ShowDropDown.Value = "metric summary";
            B.refresh();

            t = findall(B.PlotPanel, "Type", "tiledlayout");
            testCase.verifyEqual(testCase.layoutText(B, "XLabel"), "Slot_ID");
            testCase.verifyEqual(string(t.XLabel.Interpreter), "none");
        end

        function resetViewGoesBackToTheOpeningView(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            opening = B.viewData();
            color = testCase.colorOf(B, "Vehicle");
            testCase.disturb(B);
            B.resetView();
            now = B.viewData();

            testCase.verifyEqual(rmfield(now.settings, "Filters"), ...
                rmfield(opening.settings, "Filters"));
            testCase.verifyEmpty(now.settings.Filters);
            testCase.verifyEqual(now.values, opening.values);
            testCase.verifyEqual(testCase.colorOf(B, "Vehicle"), color);
        end

        function wideColumnsNameTheSubjectAndTheHemisphere(testCase)
            A = testCase.prepareFixture();
            files = A.grid.files;
            files.SectionID = repmat("1A", height(files), 1);
            A.grid.files = files;
            B = testCase.openBrowser(A);

            header = testCase.wideHeader(B);
            wanted = replace(files.SubjectID, "-", "_") + "_" + ...
                string(files.AtlasPlate) + "_1A_" + files.Hemisphere;
            testCase.verifyEqual(header(2:end), reshape(wanted, 1, []));
        end

        function columnsThatWouldRepeatCarryTheFileId(testCase)
            A = testCase.prepareFixture();
            A.grid.files = removevars(A.grid.files, "Hemisphere");
            B = testCase.openBrowser(A);

            names = reshape(B.viewData().sectionNames, [], 1);
            testCase.verifyEqual(extractAfter(names, strlength(names) - 8), ...
                A.grid.files.file_id, ...
                "two hemispheres of one plate are told apart by nothing");
        end

        function theSummaryAfterASaveStillHoldsTheCount(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.ShowDropDown.Value = "group mean";
            B.refresh();

            file = fullfile(testCase.newFolder(), "profiles.csv");
            testCase.assertEqual(B.saveData(file), string(file));

            shown = string(B.StatusLabel.Text);
            testCase.verifyTrue(startsWith(shown, "Saved "), shown);
            testCase.verifySubstring(shown, "16 of 16 sections");

            text = B.summaryText();
            testCase.verifySubstring(text, "16 of 16 sections");
            testCase.verifySubstring(text, "Vehicle n=2 sections per mean", ...
                "each plate's Vehicle mean is of two sections");
            testCase.verifyFalse(contains(text, "Saved "), text);
        end

        function aComparisonOnAGridLabelsTheValueAxis(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.setTiling(["AtlasPlate" "Hemisphere"]);
            testCase.verifyFalse(contains(testCase.layoutText(B, "YLabel"), "intensity"), ...
                "a plain intensity stays off the grid until it is asked for");

            B.setFilter("Condition", "Trained");
            B.setComparison("difference", "Treatment", ...
                reference = "Vehicle", within = "AtlasPlate");
            label = testCase.layoutText(B, "YLabel");
            testCase.verifySubstring(label, "difference by Treatment");
            testCase.verifySubstring(label, "GM6001 - Vehicle");

            B.setComparison();
            B.setNormalization("z-score");
            testCase.verifySubstring(testCase.layoutText(B, "YLabel"), "z-score");

            B.setNormalization();
            B.ShowDropDown.Value = "metric summary";
            B.refresh();
            testCase.verifySubstring(testCase.layoutText(B, "YLabel"), "mean smoothed intensity");
        end

        function aScaleSetInPreparationIsNamed(testCase)
            B = testCase.openBrowser(testCase.prepareFixture("normalizeMode", "zscore"));
            said = "z-scored per section in preparation";
            testCase.verifySubstring(testCase.layoutText(B, "YLabel"), said);
            testCase.verifySubstring(B.summaryText(), said);
        end

        function mixedDepthUnitsAreReported(testCase)
            A = testCase.prepareFixture();
            unit = repmat("um", height(A.grid.files), 1);
            unit(5) = "pixel";
            A.grid.files.PixelUnit = unit;
            A = rmfield(A, "unit");     % as an analysis prepared before it was kept
            B = testCase.openBrowser(A);

            testCase.verifySubstring(testCase.layoutText(B, "XLabel"), "mixed units");
            testCase.verifySubstring(B.ViewStatus, "different depth units (pixel, um)");

            % A blank beside a real unit is another unit; one unit alone is not.
            unit(5) = "";
            A.grid.files.PixelUnit = unit;
            B = testCase.openBrowser(A);
            testCase.verifyEqual(B.viewData().unit, "mixed units");
            testCase.verifySubstring(B.ViewStatus, "different depth units ((no unit), um)");

            A.grid.files.PixelUnit(5) = "um";
            testCase.verifyEqual(testCase.openBrowser(A).viewData().unit, "um");
            A.grid.files.PixelUnit(:) = "";
            testCase.verifyEqual(testCase.openBrowser(A).viewData().unit, "");
        end

        function theUnitIsTheOneOfThePreparation(testCase)
            [~, histology] = testCase.prepareFixture();
            histology.PixelUnit = repmat("um", height(histology), 1);
            histology.PixelUnit(5) = "";
            A = testCase.prepare(histology, "allowMixedUnits", true);
            B = testCase.openBrowser(A);
            testCase.verifyEqual(B.viewData().unit, "mixed units");
            testCase.verifySubstring(testCase.layoutText(B, "XLabel"), "mixed units");
            testCase.verifySubstring(B.ViewStatus, "different depth units ((no unit), um)");

            % The sections need not carry the unit for the analysis to know it.
            kept = ["SubjectID" "Hemisphere" "AtlasPlate" "Treatment" "ImagePath"];
            A = testCase.prepare(histology, "allowMixedUnits", true, "keepVars", kept);
            testCase.assertFalse(ismember("PixelUnit", string(A.grid.files.Properties.VariableNames)));
            B = testCase.openBrowser(A);
            testCase.verifyEqual(B.viewData().unit, "mixed units");
            testCase.verifySubstring(B.ViewStatus, "sections are in different depth units, so");
        end

        function theLegendCountsTheSectionsBehindEachMean(testCase)
            A = testCase.prepareFixture();
            files = A.grid.files;
            left = find(files.Treatment == "Vehicle" & files.Hemisphere == "L", 1);
            B = testCase.openBrowser(A);
            B.setTiling();
            B.setFilter("ImagePath", files.ImagePath(left), keep = false);
            B.ShowDropDown.Value = "group mean";
            B.MarkerDropDown.Value = "Hemisphere";
            B.LegendDropDown.Value = "one at top";
            B.refresh();

            testCase.verifyEqual(testCase.sectionsBehindMeans(B, "Vehicle"), [1 2]);
            testCase.verifyTrue(ismember("Vehicle (n=1-2 sections per mean)", ...
                testCase.legendEntries(B)), strjoin(testCase.legendEntries(B), "; "));
        end

        function aSectionWithNoDataIsNotCounted(testCase)
            A = testCase.prepareFixture();
            gone = find(A.grid.files.Treatment == "Vehicle", 1);
            A.grid.smoothed(:, gone) = NaN;
            B = testCase.openBrowser(A);
            B.setTiling();
            B.ShowDropDown.Value = "group mean";
            B.refresh();
            testCase.verifyTrue(ismember("Vehicle (n=3 sections)", ...
                testCase.legendEntries(B)), strjoin(testCase.legendEntries(B), "; "));

            % With no legend the count is on the status line.
            B.LegendDropDown.Value = "none";
            B.setFilter("Treatment", "Vehicle");
            testCase.verifySubstring(B.ViewStatus, "| n=3 sections");
        end

        function aFilteredFigureIsNotTitledAllSections(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.GroupDropDown.Value = "(none)";
            B.setTiling();
            testCase.verifyEqual(testCase.layoutText(B, "Title"), "all sections");

            B.setFilter("Condition", "Trained");
            testCase.verifyEqual(testCase.layoutText(B, "Title"), "8 of 16 sections");
            testCase.verifySubstring(testCase.layoutText(B, "Subtitle"), "Condition = Trained");
        end

        function sectionsWithoutTheMetricAreReported(testCase)
            % Each profile of the fixture rises to one peak, so none has a
            % second one. The window leaves out the flat ends, where a
            % rounding error could pass for a peak.
            B = testCase.openBrowser(testCase.prepareFixture());
            B.DepthMinField.Value = 20;
            B.DepthMaxField.Value = 300;
            B.MetricDropDown.Value = "peak1 to peak2 (depth)";
            B.ShowDropDown.Value = "metric summary";
            B.refresh();

            testCase.assertTrue(all(isnan(B.viewData().metric)));
            said = "16 section(s) have no peak1 to peak2 (depth) and are not drawn";
            testCase.verifySubstring(B.ViewStatus, said);
            testCase.verifySubstring(B.summaryText(), said);
        end

        function settingsThatDoNotFitAreHandedBack(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.setComparison("difference", "Treatment", reference = "Vehicle");
            s = B.viewData().settings;
            s.CompareRef = "Saline";
            s.Filters = struct("Field", "NoSuchField", "Values", "x", "Keep", true);
            s.Signal = "no such signal";
            s.Group = "NoSuchColor";

            dropped = B.applySettings(s);

            for lost = ["Saline", "NoSuchField", "no such signal", "NoSuchColor"]
                testCase.verifyTrue(any(contains(dropped, lost)), lost + " was not handed back");
                testCase.verifySubstring(string(B.StatusLabel.Text), lost);
            end

            testCase.verifyEqual(string(B.CompareDropDown.Value), "none", ...
                "a comparison was taken against another reference");
            testCase.verifyEqual(B.viewData().comparison, "");
            testCase.verifyEqual(string(B.SignalDropDown.Value), "smoothed");
        end

        function settingsThatFitDropNothing(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            testCase.verifyEmpty(B.applySettings(B.viewData().settings));
        end

        function theOnlySavedConfigurationCanBeLoaded(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.ShowDropDown.Value = "group mean";
            B.refresh();
            testCase.press(findall(B.Fig, "Type", "uibutton", "Text", "Save"));

            B.ShowDropDown.Value = "sections";
            B.refresh();
            testCase.press(B.ConfigLoadButton);
            testCase.verifyEqual(string(B.ShowDropDown.Value), "group mean");
        end

        function aFilterDoesNotRecolorAGroup(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            before = testCase.colorOf(B, "Vehicle");
            B.setFilter("Treatment", "Vehicle");
            testCase.verifyEqual(testCase.colorOf(B, "Vehicle"), before);
        end

        function tenGroupsHaveTenColors(testCase)
            A = testCase.prepareFixture();
            A.grid.files.Slot = "s" + mod((0:15)', 10);
            B = testCase.openBrowser(A);
            B.GroupDropDown.Value = "Slot";
            B.refresh();

            colors = zeros(10, 3);

            for k = 1:10
                colors(k, :) = testCase.colorOf(B, "s" + (k - 1));
            end

            testCase.verifySize(unique(colors, "rows"), [10 3]);
        end

        function unlinkedTilesKeepTheirNumbers(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.TickLabelDropDown.Value = "bottom left axis only";
            B.refresh();
            testCase.verifyTrue(any(testCase.labelModes(B) == "manual"), ...
                "linked tiles are thinned");

            B.LinkCheckBox.Value = false;
            B.refresh();
            testCase.verifyTrue(all(testCase.labelModes(B) == "auto"));
        end

        function turningAFilterToDropDropsNothingByItself(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.FilterFieldDropDown.Value = "Condition";
            testCase.change(B.FilterFieldDropDown);
            B.FilterSenseDropDown.Value = "drop";
            testCase.change(B.FilterSenseDropDown);
            testCase.verifyEmpty(B.Filters);
            testCase.verifyNumElements(B.viewData().rows, 16);

            B.FilterValuesListBox.Value = {'Control'};
            testCase.change(B.FilterValuesListBox);
            testCase.verifyNumElements(B.viewData().rows, 12);
        end

        function anEmptyDepthWindowIsReportedAndExportsNothing(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.DepthMinField.Value = 500;
            B.DepthMaxField.Value = 400;
            B.refresh();
            testCase.verifySubstring(B.ViewStatus, "No samples between 500 and 400");

            file = fullfile(testCase.newFolder(), "nothing.csv");
            testCase.verifyEqual(B.saveData(file), "");
            testCase.verifyFalse(isfile(file));
        end

        function poppingOutAnEmptyViewOpensNoFigure(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.setFilter("Condition", "Trained");
            B.setFilter("SubjectID", "SUBJ-ID-3");
            testCase.verifySubstring(B.ViewStatus, "SubjectID = SUBJ-ID-3", ...
                "the message names the filters standing");

            before = numel(findall(groot, "Type", "figure"));
            f = B.popOut();
            testCase.verifyEmpty(f);
            testCase.verifyNumElements(findall(groot, "Type", "figure"), before);
        end

        function regionsOfOneSectionAreKeptApart(testCase)
            [~, histology] = testCase.prepareFixture();
            n = height(histology);
            both = [histology; histology];
            both.ROILabel = [repmat("upper", n, 1); repmat("lower", n, 1)];
            B = testCase.openBrowser(testCase.prepare(both));

            testCase.verifyEqual(sort(string(B.TileListBox.Value)), ["AtlasPlate" "ROILabel"]);
            testCase.verifyTrue(ismember("ROILabel", string(B.PairListBox.Value)));
            testCase.verifySubstring(B.ViewStatus, "32 of 32 profiles from 16 section(s)");
            testCase.verifyNumElements(unique(B.viewData().sectionNames), 32);
        end

        function sectionsMarkedNotForAnalysisAreReported(testCase)
            A = testCase.prepareFixture();
            marked = repmat("TRUE", height(A.grid.files), 1);
            marked(3) = "FALSE";
            A.grid.files.IncludeInAnalysis = marked;
            B = testCase.openBrowser(A);
            said = "includes 1 section(s) marked IncludeInAnalysis = FALSE";
            testCase.verifySubstring(B.ViewStatus, said);
            testCase.verifyNumElements(B.viewData().rows, 16);

            B.setFilter("IncludeInAnalysis", "TRUE");
            testCase.verifyFalse(contains(B.ViewStatus, "marked IncludeInAnalysis"));
        end

        function aComparisonSaysWhatItNeeds(testCase)
            B = testCase.openBrowser(testCase.prepareFixture());
            B.CompareDropDown.Value = "difference";
            B.refresh();
            testCase.verifySubstring(B.ViewStatus, "pick a field under Compare by");

            B.CompareFieldDropDown.Value = "Treatment";
            testCase.change(B.CompareFieldDropDown);
            testCase.verifyEqual(string(B.CompareRefDropDown.Value), "Vehicle");
        end

        function theWindowNamesTheDataset(testCase)
            A = testCase.prepareFixture("sourceFiles", "sections of may.mat");
            B = testCase.openBrowser(A);
            testCase.verifyEqual(string(B.Fig.Name), ...
                "ECM Browser - sections of may.mat - 16 sections");
        end
    end

    methods (Access = private)
        function folder = newFolder(testCase)
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() EcmBrowserTestCase.dropFolder(folder));
        end

        function disturb(~, B)
            %DISTURB Leave the browser on a view with little in common with the one it opened on.
            B.setGroupStyle("Treatment", "Vehicle", Color = [0 0 0]);
            B.setComparison("ratio", "Hemisphere", reference = "R", within = "SubjectID");
            B.setNormalization("z-score", [100 500], scope = "across plots");
            B.setFilter("Condition", "Control");
            B.setFilter("AtlasPlate", "29");
            B.setFilter(match = "any");
            B.setTiling("SubjectID");
            B.setDataTips("AtlasPlate");
            B.SignalDropDown.Value = "raw";
            B.ShowDropDown.Value = "group mean";
            B.ErrorDropDown.Value = "std";
            B.GroupDropDown.Value = "SubjectID";
            B.MarkerDropDown.Value = "Condition";
            B.DepthMinField.Value = 100;
            B.LegendDropDown.Value = "none";
            B.LinkCheckBox.Value = false;
            B.TransposeCheckBox.Value = true;
            B.refresh();
        end

        function runCommands(~, code, target) %#ok<INUSD>
            %RUNCOMMANDS Run what viewCommands wrote, one command at a time.
            % A command continued over two lines is put on one first.
            text = regexprep(strjoin(code, newline), "\.\.\.\s*\n\s*", " ");

            for command = reshape(splitlines(text), 1, [])
                if command ~= "" && ~startsWith(command, "%")
                    eval(command);
                end
            end
        end

        function header = wideHeader(testCase, B)
            file = fullfile(testCase.newFolder(), "wide.csv");
            B.saveData(file);
            lines = readlines(file);
            header = reshape(split(lines(1), ","), 1, []);
        end

        function text = layoutText(testCase, B, part)
            %LAYOUTTEXT One of the texts of the tiled layout, its lines joined.
            t = findall(B.PlotPanel, "Type", "tiledlayout");
            testCase.assertNumElements(t, 1);
            text = strjoin(reshape(string(t.(part).String), 1, []), newline);
        end

        function names = legendEntries(~, B)
            names = strings(1, 0);

            for lgd = reshape(findall(B.PlotPanel, "Type", "legend"), 1, [])
                names = [names, reshape(string(lgd.String), 1, [])]; %#ok<AGROW>
            end
        end

        function h = drawnArtists(~, parent)
            %DRAWNARTISTS What draws sections, without the stand-ins of the legends.
            h = findall(parent, "Tag", "ECMBrowser:styled");
            h = h(arrayfun(@(a) isappdata(a, 'ECMBrowserTip'), h));
        end

        function n = sectionsBehindMeans(testCase, B, group)
            n = zeros(1, 0);

            for h = reshape(testCase.drawnArtists(B.PlotPanel), 1, [])
                if h.UserData.Role == "line" && h.UserData.Group == group
                    n(end+1) = numel(getappdata(h, 'ECMBrowserTip').Text.SubjectID); %#ok<AGROW>
                end
            end

            n = sort(n);
        end

        function styles = lineStyles(testCase, B, levels)
            %LINESTYLES The line style the sections of each Line style by value are drawn in.
            styles = strings(1, numel(levels));

            for k = 1:numel(levels)
                h = testCase.drawnArtists(B.PlotPanel);
                h = h(arrayfun(@(a) a.UserData.LineLevel == levels(k), h));
                testCase.assertNotEmpty(h, "nothing is drawn for " + levels(k));
                styles(k) = strjoin(unique(arrayfun(@(a) string(a.LineStyle), h)), " and ");
            end
        end

        function color = colorOf(testCase, B, group)
            color = testCase.colorIn(B.PlotPanel, group);
        end

        function color = colorIn(testCase, parent, group)
            color = [];

            for h = reshape(testCase.drawnArtists(parent), 1, [])
                if h.UserData.Group == group
                    color = h.Color;
                    return
                end
            end

            testCase.assertFail("nothing is drawn for " + group);
        end

        function modes = labelModes(~, B)
            %LABELMODES Whether each axes still writes its own numbers.
            ax = findall(B.PlotPanel, "Type", "axes");
            modes = [string({ax.XTickLabelMode}), string({ax.YTickLabelMode})];
        end

        function press(~, button)
            feval(button.ButtonPushedFcn, button, []);
        end

        function change(~, control)
            feval(control.ValueChangedFcn, control, []);
        end
    end
end
