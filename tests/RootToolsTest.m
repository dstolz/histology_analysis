classdef RootToolsTest < matlab.unittest.TestCase
    %RootToolsTest The parts of the root-level tools that run without a user.

    methods (TestClassSetup)
        function addTools(testCase)
            repo = fileparts(fileparts(mfilename("fullpath")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(repo, "tools")));
        end
    end

    methods (Test)
        function labellerKeepsPointsAndCropsAligned(testCase)
            img = reshape(uint16(1:8000), 100, 80);
            XY = [40 50; 3 50; 60 70]; % the second crop would leave the image
            L = histologyLabeller(img, XY, halfWidth = 5, halfHeight = 5);

            testCase.verifyEqual(L.XY, [40 50; 60 70], "The point without a crop must be dropped from XY.");
            testCase.verifyEqual(numel(L.subimageLabel), 2, "One label per crop.");
            testCase.verifyEqual(L.subImages(6,6,1), img(50,40), "Crop 1 is centred on XY(1,:).");
            testCase.verifyEqual(L.subImages(6,6,2), img(70,60), "Crop 2 is centred on XY(2,:).");
        end

        function labellerRefusesAShorterSecondImage(testCase)
            img = reshape(uint16(1:8000), 100, 80);
            testCase.verifyError( ...
                @() histologyLabeller(img, [40 50; 60 70], ImgB = img(1:60,:), halfWidth = 5, halfHeight = 5), ...
                "histologyLabeller:ImagesNotAligned", "A crop missing from ImgB only would misalign A and B.");
        end

        function labellerRefusesColourImages(testCase)
            img = zeros(50, 60, "uint8");
            rgb = zeros(50, 60, 3, "uint8");
            testCase.verifyError(@() histologyLabeller(rgb, [20 20]), ...
                "histologyLabeller:RGBImage", "An RGB ImgA has no crop number in its third dimension.");
            testCase.verifyError(@() histologyLabeller(img, [20 20], ImgB = rgb), ...
                "histologyLabeller:RGBImage", "The same holds for ImgB.");
        end

        function cropsReportWhichPointsTheyCover(testCase)
            [crops, rects, inside] = histologyLabeller.computesubImages( ...
                zeros(20, 30), [10 10; 2 10; 25 15], 3, 2);
            testCase.verifyEqual(inside, [true; false; true], "Only the second crop leaves the image.");
            testCase.verifySize(crops, [5 7 2], "Two crops of 2*2+1 by 2*3+1 pixels.");
            testCase.verifyEqual(rects, [7 8 6 4; 22 13 6 4], "[x-3 y-2 6 4] for the kept points.");
        end

        function ylabelfWritesOnTheAxesGiven(testCase)
            fig = figure(Visible = "off");
            testCase.addTeardown(@() delete(fig));
            first = axes(Parent = fig);
            second = axes(Parent = fig); % made last, so the current axes of the figure

            ylabelf(first, "Plate %d", 9);

            testCase.verifyEqual(char(first.YLabel.String), 'Plate 9', "The label goes on the axes given.");
            testCase.verifyEmpty(char(second.YLabel.String), "The current axes is left alone.");
        end

        function imageJArgumentsKeepSpacedPaths(testCase)
            testCase.assumeFalse(ispc, "echo stands in for Fiji and shows the arguments only in a Unix shell.");
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            outputDir = fullfile(folder, "out dir");
            mkdir(outputDir);
            inputFile = fullfile(folder, "a b.tif");
            macroFile = fullfile(folder, "m.ijm");
            writelines("x", inputFile);
            writelines("x", macroFile);

            [status, out] = runImageJMacro("echo", macroFile, inputFile, outputDir);

            testCase.verifyEqual(status, 0, "echo succeeds.");
            expected = "input=""" + inputFile + """,output=""" + outputDir + """";
            testCase.verifySubstring(string(out), expected, "Each path reaches Fiji inside its quotes.");
        end
    end
end
