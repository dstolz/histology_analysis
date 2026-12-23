classdef EcmBrowserStatsTest < EcmBrowserTestCase
    %ECMBROWSERSTATSTEST The numbers the ECM Browser computes, against values worked out by hand.
    %   Each test prepares a few sections of known profile without smoothing or
    %   surface alignment, so that the grid holds exactly the samples given.

    properties (Constant)
        Tol = 1e-9
    end

    methods (Test)
        function sectionWithoutReferenceIsLeftOut(testCase)
            % Medians over depths 80 to 100 are 90 and 270; the third section stops at 50.
            d = (0:10:100)';
            short = (0:10:50)';
            A = testCase.sections(["S1" "S2" "S3"], ["L" "L" "L"], [28 28 28], ...
                {[d, d], [d, 3 * d], [short, 1000 + short]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");
            B.setNormalization("subtract baseline", [80 100]);

            v = B.viewData();
            testCase.verifyEqual(v.values(:, 1:2), [d - 90, 3 * d - 270], ...
                "The usable sections are not baseline subtracted.", AbsTol = testCase.Tol);
            testCase.verifyTrue(all(isnan(v.values(:, 3))), ...
                "A section that never reaches the reference window still has values.");
            testCase.verifyTrue(isnan(v.peakHeight(3)), ...
                "A section that was left out still has a peak height.");

            curve = testCase.drawn(B, "line");
            testCase.assertNumElements(curve, 1, "One group mean was expected.");
            testCase.verifyEqual(curve.YData(:), 2 * d - 180, ...
                "The group mean is not the mean of the usable sections.", AbsTol = testCase.Tol);
            testCase.verifySubstring(B.StatusLabel.Text, "1 section(s) left out: " + ...
                "subtract baseline could not be taken from the reference window");
        end

        function referenceOutsideEverySectionLeavesAllOut(testCase)
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2"], ["L" "L"], [28 28], {[d, d], [d, 3 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "sem");
            B.setNormalization("z-score", [200 300]);

            v = B.viewData();
            testCase.verifyTrue(all(isnan(v.values), "all"), ...
                "Sections are drawn in raw units under a scale that could not be taken.");
            testCase.verifySubstring(B.StatusLabel.Text, "all 2 section(s) left out: z-score");
        end

        function leftOutSectionIsOnNoSideOfAComparison(testCase)
            % S1 has two right sections, one of which never reaches the window.
            d = (0:10:100)';
            short = (0:10:50)';
            A = testCase.sections(["S1" "S1" "S1" "S2" "S2"], ["L" "R" "R" "L" "R"], ...
                [28 28 28 28 28], {[d, d], [d, 3 * d], [short, 1000 + short], [d, d], [d, 2 * d]});
            B = testCase.openBrowser(A);
            B.setNormalization("subtract baseline", [80 100]);
            B.setComparison("difference", "Hemisphere", reference = "L", within = "SubjectID");

            v = B.viewData();
            testCase.verifyEqual(v.sections.NCompared, [1; 1], ...
                "A section that was left out is counted in a side.");
            testCase.verifyEqual(v.values, [2 * d - 180, d - 90], ...
                "The comparisons are not those of the usable sections.", AbsTol = testCase.Tol);
            testCase.verifySubstring(B.StatusLabel.Text, "1 section(s) left out");
            testCase.verifyFalse(contains(B.StatusLabel.Text, "with no match"), ...
                "A section that was left out is also reported as unmatched.");
        end

        function comparisonPeakStaysBelowTheSurface(testCase)
            % The ratio is 50 above the surface, 2 below it and 4 at depth 50.
            A = testCase.surfaceSections();
            testCase.assertEqual(A.options.peakRange, [0 Inf]);
            B = testCase.openBrowser(A);
            B.setComparison("ratio", "Hemisphere", reference = "L", within = "SubjectID");

            v = B.viewData();
            testCase.verifyEqual(v.peakDepth, [50; 50], ...
                "A comparison peak was taken outside [0 Inf].", AbsTol = testCase.Tol);
            testCase.verifyEqual(v.peakHeight, [4; 4], ...
                "The peak is not the ratio at depth 50.", AbsTol = testCase.Tol);
        end

        function missingPeakRangeSearchesEveryDepth(testCase)
            A = testCase.surfaceSections();
            A.options.peakRange = [NaN NaN];
            B = testCase.openBrowser(A);
            B.setComparison("ratio", "Hemisphere", reference = "L", within = "SubjectID");

            v = B.viewData();
            testCase.verifyTrue(all(v.peakDepth < 0), ...
                "Without a range the largest departure is above the surface.");
            testCase.verifyEqual(v.peakHeight, [50; 50], AbsTol = testCase.Tol);
        end

        function percentChangeOfZScoresKeepsItsSign(testCase)
            % The z-scores are z on the left and -z on the right, so right against
            % left is -200% where z is positive and has no answer elsewhere.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S1" "S2" "S2"], ["L" "R" "L" "R"], [28 28 28 28], ...
                {[d, d], [d, 100 - d], [d, d], [d, 100 - d]});
            B = testCase.openBrowser(A);
            B.setNormalization("z-score", [0 100]);

            B.setComparison("difference", "Hemisphere", reference = "L", within = "SubjectID");
            difference = B.viewData().values;
            B.setComparison("% change", "Hemisphere", reference = "L", within = "SubjectID");
            change = B.viewData().values;

            finite = isfinite(change);
            testCase.verifyTrue(all(sign(change(finite)) == sign(difference(finite))), ...
                "A percent change has the opposite sign to the difference.");
            testCase.verifyEqual(change(d > 50, :), repmat(-200, 5, 2), AbsTol = 1e-6);
            testCase.verifyTrue(all(isnan(change(d <= 50, :)), "all"), ...
                "A percent change was taken against a reference that is not positive.");
            testCase.verifySubstring(B.StatusLabel.Text, ...
                "12 of 22 compared depths left blank: the reference is not positive");
        end

        function operationsAreBlankWhereUndefined(testCase)
            d = (0:10:30)';
            left = [1; -1; 3; 0];
            right = [2; 2; -2; 4];
            A = testCase.sections(["S1" "S1" "S2" "S2"], ["L" "R" "L" "R"], [28 28 28 28], ...
                {[d, left], [d, right], [d, left], [d, right]});
            B = testCase.openBrowser(A);

            expected = { ...
                "difference", [1; 3; -5; 4]; ...
                "ratio", [2; NaN; -2/3; NaN]; ...
                "log2 ratio", [1; NaN; NaN; NaN]; ...
                "% change", [100; NaN; -500/3; NaN]; ...
                "normalized difference", [1/3; NaN; NaN; 1]};

            for k = 1:size(expected, 1)
                B.setComparison(expected{k, 1}, "Hemisphere", reference = "L", within = "SubjectID");
                v = B.viewData();
                testCase.verifyEqual(v.values, repmat(expected{k, 2}, 1, 2), ...
                    "Wrong values for " + expected{k, 1}, AbsTol = testCase.Tol);
            end
        end

        function missingPlatesDoNotMatch(testCase)
            B = testCase.openBrowser(testCase.sectionsWithoutPlate());
            B.setComparison("difference", "Hemisphere", reference = "L", ...
                within = ["SubjectID" "AtlasPlate"]);

            v = B.viewData();
            testCase.verifyEqual(sort(v.sections.SubjectID), ["S1"; "S3"], ...
                "Two sections with no plate were compared as though on one plate.");
            testCase.verifySubstring(B.StatusLabel.Text, "2 section(s) with no match");
        end

        function missingTilesDoNotMatch(testCase)
            % The plate joins the match only because the plot is tiled by it.
            B = testCase.openBrowser(testCase.sectionsWithoutPlate());
            B.GroupDropDown.Value = "(none)";
            B.setTiling("AtlasPlate");
            B.setComparison("difference", "Hemisphere", reference = "L", within = "SubjectID");

            v = B.viewData();
            testCase.verifyEqual(sort(v.sections.SubjectID), ["S1"; "S3"], ...
                "Two sections with no plate were compared in the tile of the missing plates.");
            testCase.verifySubstring(B.ViewStatus, "2 section(s) with no match");

            % A color is no claim that two sections are of one plate.
            B.GroupDropDown.Value = "AtlasPlate";
            B.setTiling();
            testCase.verifyEqual(height(B.viewData().sections), 3);
        end

        function missingValueIsNotALevelToCompare(testCase)
            B = testCase.openBrowser(testCase.sectionsWithoutPlate());
            B.setComparison("difference", "AtlasPlate", ...
                reference = "(each vs. the rest)", within = "Hemisphere");

            testCase.verifyFalse(ismember("n/a", string(B.CompareRefDropDown.Items)), ...
                "A missing plate is offered as a reference.");
            v = B.viewData();
            testCase.verifyEqual(height(v.sections), 4, ...
                "Plates 28 and 30 on two sides make four comparisons.");
            testCase.verifyEqual(v.sections.NReference, ones(4, 1), ...
                "A section with no plate is counted in the rest.");
            testCase.verifySubstring(B.StatusLabel.Text, "2 section(s) with no match");
        end

        function bootstrapBandIsReproducible(testCase)
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2" "S3" "S4"], ["L" "L" "L" "L"], [28 28 28 28], ...
                {[d, d], [d, 2 * d + 7], [d, 100 - d], [d, 40 + 0 * d]});
            B = testCase.openBrowser(A);

            before = rng;
            testCase.showOneMean(B, "bootstrap 95%");
            first = testCase.drawn(B, "band").YData;
            B.refresh();
            second = testCase.drawn(B, "band").YData;
            after = rng;

            f = B.popOut();
            testCase.addTeardown(@() delete(f));
            popped = testCase.drawnIn(f, "band").YData;

            testCase.verifyEqual(second, first, ...
                "Two draws of one view have different bands.", AbsTol = testCase.Tol);
            testCase.verifyEqual(popped, first, ...
                "The popped-out figure has another band than the browser.", AbsTol = testCase.Tol);
            testCase.verifyEqual(after.State, before.State, ...
                "Drawing the band moved the global random stream.");
        end

        function bootstrapBandOfTwoSectionsSpansThem(testCase)
            % A quarter of the resamples hold only the lower section and a quarter
            % only the upper, so the 2.5 and 97.5 percentiles are the two values.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2"], ["L" "L"], [28 28], ...
                {[d, 10 + 0 * d], [d, 20 + 0 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "bootstrap 95%");

            band = testCase.drawn(B, "band");
            testCase.assertNumElements(band, 1, "No bootstrap band was drawn.");
            testCase.verifyEqual([min(band.YData), max(band.YData)], [10 20], AbsTol = testCase.Tol);
        end

        function bootstrapBandFollowsTheBinomial(testCase)
            % Four sections, one at 30 and three at 0. How often the one is drawn
            % in a resample is binomial (4, 1/4): never in 0.32 of them, three
            % times or more in 0.051, four times in 0.004. The 2.5 percentile of
            % the mean is therefore 0, and the 97.5 is 3 * 30 / 4 = 22.5; of 2000
            % resamples both are many standard deviations from the next value.
            d = (0:10:100)';
            zero = [d, 0 * d];
            A = testCase.sections("S" + (1:4), repmat("L", 1, 4), repmat(28, 1, 4), ...
                {zero, [d, 30 + 0 * d], zero, zero});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "bootstrap 95%");

            T = B.viewData().groups;
            testCase.verifyEqual(T.Mean, repmat(7.5, 11, 1), AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Lo, zeros(11, 1), AbsTol = testCase.Tol);
            testCase.verifyEqual(T.Hi, repmat(22.5, 11, 1), AbsTol = testCase.Tol);
        end

        function statusSaysWhyABandIsMissing(testCase)
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2" "S2"], ["L" "L" "L"], [28 28 28], ...
                {[d, d], [d, 2 * d], [d, 3 * d]});
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "bootstrap 95%");
            B.GroupDropDown.Value = "SubjectID";
            B.refresh();

            testCase.verifyNumElements(testCase.drawn(B, "band"), 1, ...
                "Only the subject with two sections has a band.");
            testCase.verifySubstring(B.StatusLabel.Text, ...
                "1 mean(s) with no error band: fewer than 2 sections");
        end

        function ci95UsesTheTQuantile(testCase)
            % Two sections at 10 and 20: SEM 5, t(1) = 12.7062.
            % Eleven sections at 0 to 10: SEM 1, t(10) = 2.2281.
            d = (0:10:100)';
            testCase.verifyHalfWidth({[d, 10 + 0 * d], [d, 20 + 0 * d]}, 5 * 12.7062);
            testCase.verifyHalfWidth(arrayfun(@(k) [d, k + 0 * d], 0:10, ...
                UniformOutput = false), 2.2281);
        end

        function anOpenEndedReferenceWindowIsTaken(testCase)
            % The medians over 80 to 100 are 90 and 270.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S2"], ["L" "L"], [28 28], {[d, d], [d, 3 * d]});
            B = testCase.openBrowser(A);
            B.setNormalization("subtract baseline", [80 Inf]);
            testCase.verifyEqual(B.viewData().values, [d - 90, 3 * d - 270], AbsTol = testCase.Tol);

            for window = {[80 NaN], [50 50], [60 40], [Inf Inf]}
                testCase.verifyError(@() B.setNormalization("subtract baseline", window{1}), ...
                    "ECMBrowser:EmptyReferenceWindow");
            end
        end

        function aSectionIsCountedOnceInTheStatus(testCase)
            % The third section stops at 50: it misses the reference window, and
            % then the depth window.
            d = (0:10:100)';
            short = (0:10:50)';
            A = testCase.sections(["S1" "S2" "S3"], ["L" "L" "L"], [28 28 28], ...
                {[d, d], [d, 3 * d], [short, short]});
            B = testCase.openBrowser(A);
            B.MetricDropDown.Value = "mean";
            B.ShowDropDown.Value = "metric summary";
            B.setNormalization("subtract baseline", [80 100]);
            testCase.verifySubstring(B.ViewStatus, "1 section(s) left out: subtract baseline");
            testCase.verifyFalse(contains(B.ViewStatus, "have no mean"), B.ViewStatus);
            testCase.verifyFalse(contains(B.summaryText(), "have no mean"));
            testCase.verifyFalse(contains(B.ViewStatus, "cover less than"), B.ViewStatus);

            B.setNormalization();
            B.DepthMinField.Value = 60;
            B.refresh();
            testCase.verifySubstring(B.ViewStatus, "1 section(s) have no mean and are not drawn");
            testCase.verifyFalse(contains(B.ViewStatus, "cover less than"), B.ViewStatus);
        end

        function shortSectionReportsItsCoverage(testCase)
            d = (0:10:100)';
            short = (0:10:60)';
            A = testCase.sections(["S1" "S2"], ["L" "L"], [28 28], ...
                {[d, 50 + 0 * d], [short, 50 + 0 * short]});
            B = testCase.openBrowser(A);
            B.MetricDropDown.Value = "integral";
            B.ShowDropDown.Value = "metric summary";
            B.refresh();

            v = B.viewData();
            testCase.verifyEqual(v.metric, [5000; 3000], AbsTol = testCase.Tol);
            testCase.verifySubstring(B.StatusLabel.Text, ...
                "1 of the sections cover less than 95% of the depth window");

            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() EcmBrowserTestCase.dropFolder(folder));
            file = fullfile(folder, "sections.csv");
            B.saveData(file, Layout = "sections");
            testCase.assertTrue(isfile(file), "The sections table was not written.");

            T = readtable(file);
            testCase.assertTrue(ismember("Coverage", string(T.Properties.VariableNames)), ...
                "The sections table has no Coverage column.");
            testCase.verifyEqual(T.Coverage, [1; 0.6], AbsTol = testCase.Tol);
        end
    end

    methods (Access = private)
        function A = sections(testCase, subject, hemisphere, plate, profiles)
            %SECTIONS An analysis of one section per entry, profiles as [depth intensity].
            n = numel(profiles);
            profile = cell(n, 1);
            for k = 1:n
                profile{k} = array2table(profiles{k}, VariableNames = ["Distance", "Intensity"]);
            end

            H = table(subject(:), hemisphere(:), plate(:), ...
                "C:/data/section" + (1:n)' + ".tif", profile, VariableNames = ...
                ["SubjectID", "Hemisphere", "AtlasPlate", "ImagePath", "Profile"]);

            % A moving mean over one sample is the sample.
            A = testCase.prepare(H, "surfaceMode", "none", ...
                "smoothingMethod", "movmean", "smoothingWindow", 1);
        end

        function A = surfaceSections(testCase)
            %SURFACESECTIONS Two subjects whose sides differ most above the surface.
            d = (-100:10:100)';
            left = 10 + 0 * d;
            left(d < 0) = 0.1;
            right = 20 + 0 * d;
            right(d < 0) = 5;
            right(d == 50) = 40;
            A = testCase.sections(["S1" "S1" "S2" "S2"], ["L" "R" "L" "R"], [28 28 28 28], ...
                {[d, left], [d, right], [d, left], [d, right]});
        end

        function A = sectionsWithoutPlate(testCase)
            %SECTIONSWITHOUTPLATE Three subjects, both sides each; S2 has no plate.
            d = (0:10:100)';
            A = testCase.sections(["S1" "S1" "S2" "S2" "S3" "S3"], ...
                ["L" "R" "L" "R" "L" "R"], [28 28 NaN NaN 30 30], ...
                {[d, d], [d, 2 * d], [d, d], [d, 3 * d], [d, d], [d, 4 * d]});
        end

        function showOneMean(~, B, band)
            %SHOWONEMEAN Every section in one group mean on one axes.
            B.ShowDropDown.Value = "group mean";
            B.ErrorDropDown.Value = band;
            B.GroupDropDown.Value = "(none)";
            B.LegendDropDown.Value = "none";
            B.setTiling();
        end

        function h = drawn(testCase, B, role)
            h = testCase.drawnIn(B.Fig, role);
        end

        function h = drawnIn(~, fig, role)
            %DRAWNIN The artists playing one part in the plot: "line", "band", ...
            h = findall(fig, "Tag", "ECMBrowser:styled");
            h = h(arrayfun(@(a) string(a.UserData.Role) == role, h));
        end

        function verifyHalfWidth(testCase, profiles, expected)
            n = numel(profiles);
            A = testCase.sections("S" + (1:n), repmat("L", 1, n), repmat(28, 1, n), profiles);
            B = testCase.openBrowser(A);
            testCase.showOneMean(B, "ci95");
            band = testCase.drawn(B, "band");
            testCase.assertNumElements(band, 1, "No ci95 band was drawn.");
            testCase.verifyEqual((max(band.YData) - min(band.YData)) / 2, expected, ...
                sprintf("Wrong 95%% interval for %d sections.", n), AbsTol = 1e-3);
        end
    end
end
