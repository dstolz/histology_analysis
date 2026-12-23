classdef EcmPrepareAnalysisDataTest < matlab.unittest.TestCase
    %ECMPREPAREANALYSISDATATEST ecm_prepare_analysis_data: a smoke test on the ECM fixture.

    properties
        Folder string
        Histology table
    end

    methods (TestClassSetup)
        function isolateTheDatabase(testCase)
            % A run of this class alone keeps its records out of a person's outbox too.
            isolated = histdb.isolate();
            testCase.addTeardown(@() delete(isolated));
        end
    end

    methods (TestMethodSetup)
        function makeFixture(testCase)
            testCase.Folder = string(tempname);
            [H, projectFile] = ecm_test_fixture(testCase.Folder);
            testCase.Histology = ecm_attach_project_info(H, projectFile);
            testCase.addTeardown(@() rmdir(testCase.Folder, "s"));
        end
    end

    methods (Test)
        function preparesEverySection(testCase)
            A = ecm_prepare_analysis_data(testCase.Histology, ...
                fileVar = "ImagePath", ...
                groupVars = ["SubjectID", "AtlasPlate", "Treatment"], ...
                smoothingWindow = 25, ...
                verbose = false);

            for f = ["aligned", "peaks", "grouped", "grid", "diagnostics", "vars", "options"]
                testCase.verifyTrue(isfield(A, f), "A has no field " + f);
            end
            testCase.verifyEqual(height(A.diagnostics), height(testCase.Histology));
            testCase.verifyEqual(height(A.peaks), height(testCase.Histology));
            testCase.verifyEqual(A.options.smoothingWindow, 25);

            % Every profile holds 500 samples, and none is dropped.
            testCase.verifyEqual(unique(string(A.diagnostics.Status)), "ok");
            testCase.verifyEqual(A.diagnostics.NSamples, repmat(500, 16, 1));
            testCase.verifyEqual(height(A.aligned), 16 * 500);
        end

        function marksAlignTheSurface(testCase)
            A = ecm_prepare_analysis_data(testCase.Histology, fileVar = "ImagePath", verbose = false);
            marked = isfinite(testCase.Histology.SurfaceOffset);
            methods = string(A.peaks.SurfaceMethod);
            testCase.verifyEqual(nnz(methods == "mark"), nnz(marked));
        end

        function isDeterministic(testCase)
            A1 = ecm_prepare_analysis_data(testCase.Histology, fileVar = "ImagePath", verbose = false);
            A2 = ecm_prepare_analysis_data(testCase.Histology, fileVar = "ImagePath", verbose = false);
            testCase.verifyTrue(isequaln(A1.aligned, A2.aligned));
            testCase.verifyTrue(isequaln(A1.grouped, A2.grouped));

            % SUBJ-ID-1, left, plate 29 is section 1 alone, marked, with its
            % peak at depth 160: 20 + 60 exp(-(40/120)^2) at depth 200.
            G = A1.grouped;
            row = G.SubjectID == "SUBJ-ID-1" & G.Hemisphere == "L" & G.AtlasPlate == 29 ...
                & abs(G.depth_bin - 200) < 1e-6;
            testCase.assertEqual(nnz(row), 1);
            testCase.verifyEqual(G.n(row), 1);
            testCase.verifyEqual(G.mean_intensity_raw(row), 73.690359009, AbsTol = 1e-6);
        end

        function groupedCi95CountsSamples(testCase)
            % SUBJ-ID-1, left, in bins of 4: the bin at 200 holds the samples
            % at depths 198 and 200 of sections 1 and 2, 20 + 60 exp(-((depth
            % - peak)/120)^2) with peaks at 160 and 170: 74.275166553,
            % 73.690359009, 76.820667148 and 76.364783769. The error is 1.96
            % times their standard error with n = 4 samples, not 2 sections.
            A = testCase.prepare(testCase.Histology, ...
                groupVars = ["SubjectID", "Hemisphere"], errorMetric = "ci95", ...
                smoothingMethod = "movmean", smoothingWindow = 1, binStep = 4);
            G = A.grouped;
            row = G.SubjectID == "SUBJ-ID-1" & G.Hemisphere == "L" & abs(G.depth_bin - 200) < 1e-6;
            testCase.assertEqual(nnz(row), 1);
            testCase.verifyEqual(G.n(row), 4);
            testCase.verifyEqual(G.mean_intensity(row), 75.287744120, AbsTol = 1e-6);
            testCase.verifyEqual(G.error_intensity(row), 1.506229494, AbsTol = 1e-6);
        end

        function alignedDepthIsDistanceMinusTheSurface(testCase)
            % The marks are at 100. An unmarked profile's last sample below
            % the threshold is the one before the tissue starts, at 98.
            A = testCase.prepare(testCase.Histology);
            marked = isfinite(A.aligned.SurfaceOffset);
            testCase.assertEqual(nnz(marked), 11 * 500);
            testCase.verifyEqual(A.aligned.aligned_distance(marked), ...
                A.aligned.distance(marked) - 100, AbsTol = 1e-9);
            testCase.verifyEqual(A.aligned.aligned_distance(~marked), ...
                A.aligned.distance(~marked) - 98, AbsTol = 1e-9);
        end

        function peaksAreWhereTheFixturePutsThem(testCase)
            % Section k peaks 150 + 10 k below 100, at an intensity of 20 + 60.
            A = testCase.prepare(testCase.Histology, peakSource = "raw");
            k = str2double(extractBetween(A.peaks.ImagePath, "_260610_", "_proj"));
            testCase.assertEqual(sort(k), (1:16)');
            surface = repmat(100, 16, 1);
            surface(mod(k, 3) == 0) = 98;
            testCase.verifyEqual(A.peaks.SurfaceDistance, surface, AbsTol = 1e-9);
            testCase.verifyEqual(A.peaks.PeakX, 250 + 10 * k - surface, AbsTol = 1e-9);
            testCase.verifyEqual(A.peaks.PeakY, repmat(80, 16, 1), AbsTol = 1e-9);
        end

        function groupedMeanAndSemMatchAHandComputation(testCase)
            % SUBJ-ID-1, left: sections 1 and 2, both marked, peaks at depths
            % 160 and 170. At depth 200 they are 20 + 60 exp(-(40/120)^2) =
            % 73.690359009 and 20 + 60 exp(-(30/120)^2) = 76.364783769. The SEM
            % of two values is half their difference.
            A = testCase.prepare(testCase.Histology, ...
                groupVars = ["SubjectID", "Hemisphere"], ...
                smoothingMethod = "movmean", smoothingWindow = 1, binStep = 2);
            G = A.grouped;
            row = G.SubjectID == "SUBJ-ID-1" & G.Hemisphere == "L" & abs(G.depth_bin - 200) < 1e-6;
            testCase.assertEqual(nnz(row), 1);
            testCase.verifyEqual(G.n(row), 2);
            testCase.verifyEqual(G.mean_intensity(row), 75.027571389, AbsTol = 1e-6);
            testCase.verifyEqual(G.error_intensity(row), 1.337212380, AbsTol = 1e-6);
        end

        function aMarkBeyondTheLineIsNotUsed(testCase)
            H = testCase.Histology;
            row = find(isfinite(H.SurfaceOffset), 1);
            H.SurfaceOffset(row) = 1100;
            A = testCase.prepare(H);
            testCase.verifyEqual(string(A.diagnostics.SurfaceMethod(row)), "threshold");
            testCase.verifySubstring(string(A.diagnostics.Message(row)), "could not be placed");
            testCase.verifyEqual(A.peaks.SurfaceDistance(row), 98, ...
                "The surface is the one detected, not the profile's last sample.", AbsTol = 1e-9);
            testCase.verifyEqual(nnz(string(A.peaks.SurfaceMethod) == "mark"), 10);
        end

        function surfaceDistanceOnlyPlacesMarksOnTheLine(testCase)
            d = (0:2:998)';
            [s, hasMark] = ecm_surface_distance(-1, 998, d);
            testCase.verifyEqual({s, hasMark}, {NaN, true}, "before the line's start");
            [s, hasMark] = ecm_surface_distance(1100, 998, d);
            testCase.verifyEqual({s, hasMark}, {NaN, true}, "past the line's end");
            [s, hasMark] = ecm_surface_distance(0, 0, d);
            testCase.verifyEqual({s, hasMark}, {NaN, true}, "a line of no length");
            [s, hasMark] = ecm_surface_distance(NaN, 998, d);
            testCase.verifyEqual({s, hasMark}, {NaN, false}, "no mark");

            testCase.verifyEqual(ecm_surface_distance(998, 998, d), 998, "on the line's end");
            testCase.verifyEqual(ecm_surface_distance(998 * (1 + 1e-9), 998, d), 998, ...
                "past the end by rounding only");

            % halfway along the line is halfway between 10 and 30
            testCase.verifyEqual(ecm_surface_distance(50, 100, (10:2:30)'), 20, AbsTol = 1e-12);
        end

        function mixedUnitsAreRefused(testCase)
            H = testCase.Histology;
            H.PixelUnit = repmat("um", height(H), 1);
            H.PixelUnit(5) = "pixel";

            id = "";
            message = "";
            try
                testCase.prepare(H);
            catch ME
                id = string(ME.identifier);
                message = string(ME.message);
            end
            testCase.verifyEqual(id, "ecm_prepare_analysis_data:MixedUnits");
            testCase.verifySubstring(message, H.ImagePath(5), "The odd section is named.");
            testCase.verifyFalse(contains(message, H.ImagePath(1)), "The others are not.");

            A = testCase.prepare(H, allowMixedUnits = true);
            testCase.verifyEqual(height(A.peaks), height(H));
            testCase.verifyEqual(A.unit, "mixed units");
        end

        function aBlankUnitBesideARealOneIsMixed(testCase)
            for blank = ["", string(missing)]
                H = testCase.Histology;
                H.PixelUnit = repmat("um", height(H), 1);
                H.PixelUnit(5) = blank;

                id = "";
                message = "";
                try
                    testCase.prepare(H);
                catch ME
                    id = string(ME.identifier);
                    message = string(ME.message);
                end
                testCase.verifyEqual(id, "ecm_prepare_analysis_data:MixedUnits");
                testCase.verifySubstring(message, H.ImagePath(5) + " [(no unit)]", ...
                    "The section without a unit is named.");
                testCase.verifyFalse(contains(message, H.ImagePath(1)), "The others are not.");

                A = testCase.prepare(H, allowMixedUnits = true);
                testCase.verifyEqual(A.unit, "mixed units");
            end
        end

        function theSharedUnitIsKept(testCase)
            H = testCase.Histology;
            A = testCase.prepare(H);
            testCase.verifyEqual(A.unit, "", "no PixelUnit column");

            % A section that was never measured has no distances to compare.
            H.PixelUnit = repmat("um", height(H), 1);
            H.PixelUnit(5) = "pixel";
            H.Profile{5} = H.Profile{5}([], :);
            A = testCase.prepare(H);
            testCase.verifyEqual(A.unit, "um");
        end
    end

    methods
        function A = prepare(~, T, varargin)
            %PREPARE The analysis of T without its progress lines.
            A = ecm_prepare_analysis_data(T, varargin{:}, fileVar = "ImagePath", verbose = false);
        end
    end
end
