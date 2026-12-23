classdef CalibrationAndCropTest < matlab.unittest.TestCase
    %CALIBRATIONANDCROPTEST Pixel sizes read from TIFFs, crops that spare their source, display scaling.
    %   imagej_pixel_size, crop_roi_image and the static
    %   HistologyImageBrowser.normalizeProfiles. No window is opened.

    properties
        Folder string
    end

    properties (Access = private)
        Isolated    % histdb.isolate's guard, held until the class is done
    end

    properties (Constant)
        Line = struct("x1", 5, "y1", 20, "x2", 35, "y2", 20, "strokeWidth", 5)
    end

    properties (TestParameter)
        % An ImageJ unit, the pixel width in it, and that width in microns.
        Unit = struct( ...
            "micron", {{"micron", 0.65, 0.65}}, ...
            "microSignEscape", {{"\u00B5m", 0.65, 0.65}}, ...
            "greekMuEscape", {{"\u03BCm", 0.65, 0.65}}, ...
            "mm", {{"mm", 0.000325, 0.325}}, ...
            "nm", {{"nm", 325, 0.325}}, ...
            "m", {{"m", 3.25e-7, 0.325}}, ...
            "cm", {{"cm", 3.25e-5, 0.325}}, ...
            "inch", {{"inch", 1 / 72, 25400 / 72}})
        DefaultPerInch = struct("dpi72", 72, "dpi96", 96, "dpi150", 150, "dpi300", 300)
    end

    methods (TestClassSetup)
        function isolateTheClass(tc)
            tc.Isolated = histdb.isolate();
            tc.addTeardown(@() tc.releaseIsolation());
        end
    end

    methods (TestMethodSetup)
        function makeFolder(tc)
            tc.Folder = string(tempname);
            mkdir(tc.Folder);
            tc.addTeardown(@() rmdir(tc.Folder, "s"));
        end
    end

    methods
        function releaseIsolation(tc)
            tc.Isolated = [];
        end

        function f = writeImage(tc, name, varargin)
            %WRITEIMAGE A one-page 16-bit TIFF, with any further imwrite options.
            f = string(fullfile(tc.Folder, name));
            imwrite(uint16(magic(40)), f, "tif", "Compression", "none", varargin{:});
        end
    end

    methods (Static)
        function bytes = readBytes(path)
            fid = fopen(path, "r");
            assert(fid >= 0, "Could not open %s", path);
            closeFile = onCleanup(@() fclose(fid));
            bytes = fread(fid, inf, "*uint8");
        end
    end

    methods (Test)
        % ----- calibration -----

        function anImageJUnitIsReadInMicrons(tc, Unit)
            f = tc.writeImage("sec_proj.tif", ...
                "Description", char("ImageJ=1.54f" + newline + "unit=" + Unit{1} + newline), ...
                "Resolution", 1 / Unit{2});

            C = imagej_pixel_size(f);

            tc.verifyTrue(C.isCalibrated, C.message);
            tc.verifyEqual(string(C.unit), "um");
            tc.verifyEqual(C.pixelSize, Unit{3}, "RelTol", 1e-4);
        end

        function aDefaultResolutionIsNotACalibration(tc, DefaultPerInch)
            f = tc.writeImage("sec_proj.tif", "Resolution", DefaultPerInch);

            C = imagej_pixel_size(f);

            tc.verifyFalse(C.isCalibrated);
            tc.verifyEqual(C.pixelSize, 1);
            tc.verifyEqual(string(C.unit), "pixel");
            tc.verifyTrue(contains(C.message, "per inch"), "The reason is not given: " + C.message);
        end

        function aProfileOfSuchAnImageIsInPixels(tc)
            f = tc.writeImage("sec_proj.tif", "Resolution", 72);
            P = measure_line_profile(f, tc.Line);
            tc.verifyEqual(P.distance, (0:30)');
        end

        function anyOtherTagIsStillHonored(tc)
            C = imagej_pixel_size(tc.writeImage("a.tif", "Resolution", 254));
            tc.verifyTrue(C.isCalibrated, C.message);
            tc.verifyEqual(string(C.unit), "um");
            tc.verifyEqual(C.pixelSize, 100, "RelTol", 1e-6);

            % 72 on one axis alone is not the default.
            C = imagej_pixel_size(tc.writeImage("b.tif", "Resolution", [72 90]));
            tc.verifyTrue(C.isCalibrated, C.message);
        end

        function anImageWithNoTagIsUncalibrated(tc)
            f = string(fullfile(tc.Folder, "bare.tif"));
            t = Tiff(char(f), "w");
            tags = struct("ImageLength", 8, "ImageWidth", 8, "SamplesPerPixel", 1, ...
                "BitsPerSample", 8, "SampleFormat", Tiff.SampleFormat.UInt, ...
                "Photometric", Tiff.Photometric.MinIsBlack, ...
                "PlanarConfiguration", Tiff.PlanarConfiguration.Chunky, ...
                "Compression", Tiff.Compression.None);
            t.setTag(tags);
            t.write(uint8(magic(8)));
            t.close();

            C = imagej_pixel_size(f);

            tc.verifyFalse(C.isCalibrated);
            tc.verifyEqual(C.pixelSize, 1);
            tc.verifyEqual(string(C.unit), "pixel");
            tc.verifyNotEqual(string(C.message), "");
        end

        % ----- crops -----

        function aCropNeverReplacesItsSource(tc)
            f = tc.writeImage("sec_proj.tif");
            before = CalibrationAndCropTest.readBytes(f);
            respelled = tc.Folder + "/./sec_proj.tif";

            tc.verifyError(@() crop_roi_image(respelled, tc.Line, suffix = "", overwrite = true), ...
                "crop_roi_image:wouldOverwriteSource");
            tc.verifyError(@() crop_roi_image(f, tc.Line, suffix = "", overwrite = true, ...
                outputFolder = tc.Folder + "/."), "crop_roi_image:wouldOverwriteSource");
            tc.verifyError(@() crop_roi_image(f, tc.Line, suffix = "", overwrite = true), ...
                "crop_roi_image:wouldOverwriteSource");

            if ispc
                tc.verifyError(@() crop_roi_image(f, tc.Line, suffix = "", overwrite = true, ...
                    outputFolder = upper(tc.Folder)), "crop_roi_image:wouldOverwriteSource");
            end

            tc.verifyEqual(CalibrationAndCropTest.readBytes(f), before, "The original was written to");
        end

        function aCropOfTheSameNameGoesToAnotherFolder(tc)
            f = tc.writeImage("sec_proj.tif");
            before = CalibrationAndCropTest.readBytes(f);
            out = string(fullfile(tc.Folder, "crops"));

            C = crop_roi_image(f, tc.Line, suffix = "", outputFolder = out);
            crop_roi_image(f, tc.Line, suffix = "", outputFolder = out, overwrite = true);

            M = uint16(magic(40));
            tc.verifyEqual(imread(C.outputPath), M(18:22, 5:35));
            tc.verifyNumElements(dir(fullfile(out, "*.tif")), 1, ...
                "The temporary file was left beside the crop");
            tc.verifyEqual(CalibrationAndCropTest.readBytes(f), before, "The original was written to");
        end

        % ----- display scaling -----

        function aSampleThatIsNotFiniteCostsOnlyItself(tc)
            profiles = struct(distance = (1:4)', intensity = [1; NaN; 3; 5]);

            N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "range");
            tc.verifyEqual(N.profiles.intensity, [0; NaN; 0.5; 1]);

            % Mean 3 and SD 2 over the three samples there are.
            N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "zscore");
            tc.verifyEqual(N.profiles.intensity, [-1; NaN; 0; 1]);

            N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "mean");
            tc.verifyEqual(N.profiles.intensity, [1; NaN; 3; 5] / 3, "AbsTol", 1e-12);
            tc.verifyEqual(N.nUnscaled, 0);
        end

        function aTraceWithoutAPositiveDivisorIsLeftAloneAndCounted(tc)
            profiles = struct( ...
                distance = {(1:2)'; (1:2)'; (1:2)'}, ...
                intensity = {[-3; -1]; [-1; 0]; [1; 4]});

            N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "max");
            tc.verifyEqual(N.profiles(1).intensity, [-3; -1]);
            tc.verifyEqual(N.profiles(2).intensity, [-1; 0]);
            tc.verifyEqual(N.profiles(3).intensity, [25; 100]);
            tc.verifyEqual(N.nUnscaled, 2);

            N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "mean");
            tc.verifyEqual(N.profiles(1).intensity, [-3; -1]);
            tc.verifyEqual(N.profiles(3).intensity, [0.4; 1.6], "AbsTol", 1e-12);
            tc.verifyEqual(N.nUnscaled, 2);

            N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "range");
            tc.verifyEqual(N.profiles(1).intensity, [0; 1]);
            tc.verifyEqual(N.nUnscaled, 0);
        end

        function allTracesPoolsStainByStain(tc)
            % WFA is channel 1 of one section and channel 2 of another.
            profiles = struct( ...
                distance = {(1:2)'; (1:2)'; (1:2)'}, ...
                intensity = {[0; 10]; [0; 1000]; [0; 20]}, ...
                channel = {1; 1; 2}, ...
                channelName = {"Ch 1 (WFA)"; "Ch 1 (NeuN)"; "Ch 2 (WFA)"});

            N = HistologyImageBrowser.normalizeProfiles(profiles, ...
                Normalization = "range", Scope = "all");

            tc.verifyEqual(N.profiles(1).intensity, [0; 0.5]);
            tc.verifyEqual(N.profiles(2).intensity, [0; 1]);
            tc.verifyEqual(N.profiles(3).intensity, [0; 1]);
        end

        function tracesWithNoStainArePooledByChannel(tc)
            profiles = struct( ...
                distance = {(1:2)'; (1:2)'; (1:2)'}, ...
                intensity = {[0; 10]; [0; 1000]; [0; 20]}, ...
                channel = {1; 2; 1}, ...
                channelName = {""; "Channel 2"; ""});

            N = HistologyImageBrowser.normalizeProfiles(profiles, ...
                Normalization = "range", Scope = "all");

            tc.verifyEqual(N.profiles(1).intensity, [0; 0.5]);
            tc.verifyEqual(N.profiles(2).intensity, [0; 1]);
            tc.verifyEqual(N.profiles(3).intensity, [0; 1]);
        end
    end
end
