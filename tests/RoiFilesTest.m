classdef RoiFilesTest < matlab.unittest.TestCase
    %ROIFILESTEST The functions that read, measure and write one line ROI's files.
    %   No browser is opened: .roi widths, surface marks, values files, the
    %   band outside the image, and WRITE_ROI_SET changing all three or none.
    %
    %   See also BROWSERROISAVETEST.

    properties
        Folder string = ""
    end

    methods (TestClassSetup)
        function addThePath(testCase)
            repo = fileparts(fileparts(mfilename("fullpath")));
            fixture = matlab.unittest.fixtures.PathFixture(char(fullfile(repo, "histology_browser")));
            testCase.applyFixture(fixture);
        end
    end

    methods (TestMethodSetup)
        function makeAFolder(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(fixture.Folder);
        end
    end

    methods (Test)
        function widthIsReadAsFijiReadsIt(testCase)
            % The whole number at byte 34 and the float in the second header.
            % Each pair is what a file holds, and the width it means.
            cases = [600 600 600; 40 0 40; 0 0.5 0.5; 0 0 0];

            for iCase = 1:size(cases, 1)
                file = testCase.lineFile("w" + iCase + "_roi.roi", cases(iCase, 1), cases(iCase, 2));
                R = read_imagej_roi(file);
                testCase.verifyEqual(R.strokeWidth, cases(iCase, 3), ...
                    sprintf("short %g, float %g", cases(iCase, 1), cases(iCase, 2)));
                testCase.verifyTrue(R.isLine);
            end
        end

        function widthIsWrittenInBothPlaces(testCase)
            file = fullfile(testCase.Folder, "a_roi.roi");
            write_imagej_roi(file, testCase.aLine(), name = "a");
            bytes = RoiFilesTest.readBytes(file);

            testCase.verifyEqual(bytes(35:36), uint8([0; 24]), "the whole number");
            % 24 as a big-endian single is 41C00000.
            testCase.verifyEqual(bytes(101:104), uint8([65; 192; 0; 0]), "the float");
        end

        function aMarkIsComparedWithTheLine(testCase)
            file = fullfile(testCase.Folder, "a_roi_surface.json");
            line = testCase.aLine();
            line.surface = 30;
            write_surface_mark(file, line);

            same = read_surface_mark(file, roi = line);
            testCase.verifyTrue(same.isValid && ~same.isStale, "the line it was made on");
            testCase.verifyEqual(same.offset, 30);

            near = line;
            near.x2 = line.x2 + 1;
            testCase.verifyTrue(read_surface_mark(file, roi = near).isValid, "one pixel is rounding");

            moved = line;
            moved.y1 = line.y1 + 2;
            M = read_surface_mark(file, roi = moved);
            testCase.verifyFalse(M.isValid, "a mark of another line is not a mark of this one");
            testCase.verifyTrue(M.isStale);
            testCase.verifyEqual(M.offset, 30, "the number stays readable");
            testCase.verifySubstring(char(M.message), 'earlier line');

            testCase.verifyTrue(read_surface_mark(file).isValid, "nothing to compare with");
        end

        function aMarkWithoutEndpointsIsNotStale(testCase)
            file = fullfile(testCase.Folder, "a_roi_surface.json");
            write_surface_mark(file, struct("surface", 30));

            testCase.verifyTrue(read_surface_mark(file, roi = testCase.aLine()).isValid, ...
                "unknown endpoints say nothing");

            short = testCase.aLine();
            short.x2 = short.x1 + 20;
            testCase.verifyTrue(read_surface_mark(file, roi = short).isStale, ...
                "30 px is not on a line of 20");
        end

        function aMarkPastTheEndIsRefused(testCase)
            file = fullfile(testCase.Folder, "a_roi_surface.json");
            line = testCase.aLine();     % 100 px long

            line.surface = 150;
            testCase.verifyError(@() write_surface_mark(file, line), "write_surface_mark:PastTheEnd");
            testCase.verifyFalse(isfile(file), "a refused mark left a file");

            line.surface = 100.4;
            info = write_surface_mark(file, line);
            testCase.verifyEqual(info.offset, 100, "less than a pixel over is the end");
        end

        function ordinaryValuesFilesAreWrittenAsBefore(testCase)
            file = fullfile(testCase.Folder, "a_values.csv");

            write_values_csv(file, (0:3)' * 1.6572864, [1; 2.5; 0.01234567891; 1234567]);
            expected = sprintf("distance_pixel_index,intensity\n" ...
                + "0.0000,1\n1.6573,2.5\n3.3146,0.01234568\n4.9719,1234567\n");
            testCase.verifyEqual(string(fileread(file)), expected);

            write_values_csv(file, (0:2)' * 0.01, [1; 2; 3]);
            expected = sprintf("distance_pixel_index,intensity\n" ...
                + "0.0000,1\n0.0100,2\n0.0200,3\n");
            testCase.verifyEqual(string(fileread(file)), expected, "a spacing of exactly 0.01");
        end

        function smallSpacingSurvivesTheValuesFile(testCase)
            file = fullfile(testCase.Folder, "a_values.csv");
            distance = (0:1000)' * 0.000325;
            write_values_csv(file, distance, ones(1001, 1));

            T = readtable(file);
            testCase.verifyEqual(height(T), 1001);
            testCase.verifyEqual(T.distance_pixel_index, distance, "AbsTol", 1e-8);
        end

        function theBandOutsideTheImageIsReported(testCase)
            img = 100 * ones(101, 201);

            % Rows -19 to 21 of an image that starts at 1: 20 of 41 outside.
            P = measure_line_profile(img, RoiFilesTest.makeLine(51, 1, 151, 1, 41));
            testCase.verifyEqual(P.fractionOutside, repmat(20 / 41, 101, 1), "AbsTol", 1e-12);
            testCase.verifyEqual(P.intensity, repmat(100, 101, 1), "AbsTol", 1e-9, ...
                "what is measured there is still the edge pixel");

            P = measure_line_profile(img, RoiFilesTest.makeLine(51, 50, 151, 50, 41));
            testCase.verifyEqual(P.fractionOutside, zeros(101, 1), "a band inside the image");

            % Columns 181 to 221 of 201: the last 20 samples are outside.
            ramp = repmat(1:201, 101, 1);
            P = measure_line_profile(ramp, RoiFilesTest.makeLine(181, 50, 221, 50, 1));
            testCase.verifyEqual(P.fractionOutside, [zeros(21, 1); ones(20, 1)]);
            testCase.verifyEqual(P.intensity, [(181:201)'; repmat(201, 20, 1)], "AbsTol", 1e-9);
        end

        function aSetKeepsWhatItReplaces(testCase)
            paths = testCase.setPaths();
            line = testCase.aLine();
            line.surface = 30;
            profile = struct("distance", (0:2)', "intensity", [1; 2; 3]);

            info = write_roi_set(paths, line, profile, name = "a");
            testCase.verifyTrue(info.surfaceWritten);
            testCase.verifyEmpty(info.backups, "there was nothing to back up");
            first = testCase.contents(paths);

            % Three saves in one second must not share a backup.
            for iSave = 1:2
                profile.intensity = profile.intensity + 1;
                info = write_roi_set(paths, line, profile, name = "a");
                testCase.verifyNumElements(info.backups, 3);
                stamps = regexp(info.backups, "\.(\d{8}T\d{6})\.bak$", "tokens", "once");
                testCase.verifyNumElements(unique(string([stamps{:}])), 1, ...
                    "the copies of one save have one time");

                if iSave == 1
                    for iFile = 1:3
                        testCase.verifyEqual(RoiFilesTest.readBytes(info.backups(iFile)), first{iFile});
                    end
                end
            end

            testCase.verifyNumElements(dir(fullfile(testCase.Folder, ".roi_backup", "*.bak")), 6);
            testCase.verifyEmpty(dir(fullfile(testCase.Folder, "*.partial")), "a temporary file stayed");
        end

        function aSetThatCannotBeMovedIsUndone(testCase)
            paths = testCase.setPaths();
            line = testCase.aLine();
            line.surface = 30;
            profile = struct("distance", (0:2)', "intensity", [1; 2; 3]);
            write_roi_set(paths, line, profile, name = "a");
            before = testCase.contents(paths);

            % The .roi goes into place, then the last file cannot, as when the
            % sidecar is open somewhere that locks it.
            moved = line;
            moved.x2 = 90;
            surfacePath = string(surface_mark_path(paths.roiPath));
            failing = @(varargin) RoiFilesTest.moveUnless(surfacePath, varargin{:});
            profile.intensity = [7; 8; 9];

            testCase.verifyError(@() write_roi_set(paths, moved, profile, name = "a", ...
                moveFcn = failing), "write_roi_set:CannotReplace");
            testCase.verifyEqual(testCase.contents(paths), before, "a file kept half a save");
            testCase.verifyEmpty(dir(fullfile(testCase.Folder, "*.partial")), "a temporary file stayed");
        end

        function aSetThatCannotBeBackedUpIsNotWritten(testCase)
            paths = testCase.setPaths();
            line = testCase.aLine();
            line.surface = 30;
            profile = struct("distance", (0:2)', "intensity", [1; 2; 3]);
            write_roi_set(paths, line, profile, name = "a");
            before = testCase.contents(paths);

            % A file where the folder of the copies has to go.
            fid = fopen(fullfile(testCase.Folder, ".roi_backup"), "w");
            testCase.assertGreaterThanOrEqual(fid, 0);
            fclose(fid);
            profile.intensity = [7; 8; 9];

            testCase.verifyError(@() write_roi_set(paths, line, profile, name = "a"), ...
                "write_roi_set:NoBackup");
            testCase.verifyEqual(testCase.contents(paths), before, "a file without a copy was replaced");
            testCase.verifyEmpty(dir(fullfile(testCase.Folder, "*.partial")), "a temporary file stayed");
        end

        function aFileThatCannotBePutBackIsNamed(testCase)
            paths = testCase.setPaths();
            line = testCase.aLine();
            profile = struct("distance", (0:2)', "intensity", [1; 2; 3]);
            write_roi_set(paths, line, profile, name = "a");

            % The .roi goes into place, then the values file cannot, and by then
            % the copies are gone.
            line.x2 = 90;
            folder = testCase.Folder;
            failing = @(varargin) RoiFilesTest.loseCopies(paths.valuesPath, folder, varargin{:});

            try
                write_roi_set(paths, line, profile, name = "a", moveFcn = failing);
                testCase.verifyFail("the failed save raised no error");
            catch ME
                testCase.verifyEqual(string(ME.identifier), "write_roi_set:NotRestored");
                testCase.verifySubstring(ME.message, 'a_proj_roi.roi');
                testCase.verifySubstring(ME.message, '.roi_backup');
            end
        end

        function aSetWithoutASurfaceRemovesTheSidecarOnlyWhenAsked(testCase)
            paths = testCase.setPaths();
            line = testCase.aLine();
            line.surface = 30;
            profile = struct("distance", (0:2)', "intensity", [1; 2; 3]);
            write_roi_set(paths, line, profile, name = "a");
            surfacePath = string(surface_mark_path(paths.roiPath));

            line.surface = NaN;
            info = write_roi_set(paths, line, profile, name = "a");
            testCase.verifyTrue(info.surfaceKept && isfile(surfacePath));

            info = write_roi_set(paths, line, profile, name = "a", removeSurface = true);
            testCase.verifyTrue(info.surfaceRemoved);
            testCase.verifyFalse(isfile(surfacePath));
            testCase.verifyTrue(any(contains(info.backups, "_surface.json.")), ...
                "a removed mark has a copy too");
        end
    end

    methods (Access = private)
        function paths = setPaths(testCase)
            paths = struct( ...
                "roiPath", string(fullfile(testCase.Folder, "a_proj_roi.roi")), ...
                "valuesPath", string(fullfile(testCase.Folder, "a_proj_values.csv")), ...
                "template", "");
        end

        function files = contents(~, paths)
            files = {RoiFilesTest.readBytes(paths.roiPath); ...
                RoiFilesTest.readBytes(paths.valuesPath); ...
                RoiFilesTest.readBytes(surface_mark_path(paths.roiPath))};
        end

        function line = aLine(~)
            line = RoiFilesTest.makeLine(10, 20, 110, 20, 24);
        end

        function file = lineFile(testCase, name, wholeWidth, floatWidth)
            %LINEFILE A line .roi with its two widths set apart.
            file = string(fullfile(testCase.Folder, name));
            write_imagej_roi(file, testCase.aLine(), name = "a");

            bytes = RoiFilesTest.readBytes(file);
            bytes(35:36) = flip(typecast(int16(wholeWidth), "uint8"));
            bytes(101:104) = flip(typecast(single(floatWidth), "uint8"));

            fid = fopen(file, "w");
            fwrite(fid, bytes, "uint8");
            fclose(fid);
        end
    end

    methods (Static, Access = private)
        function line = makeLine(x1, y1, x2, y2, width)
            line = struct("x1", x1, "y1", y1, "x2", x2, "y2", y2, "strokeWidth", width);
        end

        function [ok, message] = moveUnless(refused, source, destination, flag)
            %MOVEUNLESS MOVEFILE, except onto one path, which fails as a locked file does.
            if string(destination) == refused
                ok = false;
                message = 'The file is in use.';
                return
            end

            [ok, message] = movefile(source, destination, flag);
        end

        function [ok, message] = loseCopies(refused, folder, source, destination, flag)
            %LOSECOPIES MOVEUNLESS, with the copies made so far deleted before it fails.
            if string(destination) == refused
                delete(fullfile(folder, ".roi_backup", "*.bak"));
            end

            [ok, message] = RoiFilesTest.moveUnless(refused, source, destination, flag);
        end

        function bytes = readBytes(file)
            fid = fopen(file, "r");
            assert(fid >= 0, "Could not open %s", file);
            closeFile = onCleanup(@() fclose(fid));
            bytes = fread(fid, inf, "*uint8");
        end
    end
end
