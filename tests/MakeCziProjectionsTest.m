classdef MakeCziProjectionsTest < matlab.unittest.TestCase
    %MAKECZIPROJECTIONSTEST make_czi_projections on small .czi files whose pixels are known.
    %
    %   WRITE_TEST_CZI writes real .czi files, read here through Bio-Formats
    %   as any other. Skipped where Bio-Formats is not installed.
    %
    %   Runs with HISTDB_NO_CLIENT=1: the provenance records are written beside
    %   the projections and nothing else happens. theDatabaseChangesNothing
    %   turns the client on, with its fake server.
    %
    %   See also MAKE_CZI_PROJECTIONS, WRITE_TEST_CZI.

    properties
        Folder string
        OldNoClient string
    end

    properties (Constant)
        Stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1"
        Methods = ["max", "min", "mean", "median", "sum", "std"]
    end

    properties (TestParameter)
        Method = {"max", "min", "mean", "median", "sum", "std"}
        Depth = {"uint8", "uint16", "single"}
    end

    methods (TestClassSetup)
        function needBioFormats(tc)
            try
                ensure_bioformats();
            catch ME
                tc.assumeFail(string(ME.message));
            end
        end
    end

    methods (TestMethodSetup)
        function ownFolder(tc)
            tc.Folder = string(tempname);
            mkdir(tc.Folder);
            tc.OldNoClient = string(getenv("HISTDB_NO_CLIENT"));
            setenv("HISTDB_NO_CLIENT", "1");
            histdb.available(Refresh = true);
            tc.addTeardown(@() tc.restore());
        end
    end

    methods
        function restore(tc)
            setenv("HISTDB_NO_CLIENT", char(tc.OldNoClient));
            histdb.available(Refresh = true);
            rmdir(tc.Folder, "s");
        end

        function f = path(tc, name)
            f = string(fullfile(tc.Folder, name));
        end

        function [file, stack] = section(tc, depth, varargin)
            %SECTION A section's .czi: 40 x 64 pixels, 4 planes, 2 channels.
            stack = MakeCziProjectionsTest.stack(depth);
            file = tc.path(tc.Stem + ".czi");
            write_test_czi(file, stack, varargin{:});
        end

        function T = project(~, varargin)
            %PROJECT make_czi_projections without its printing.
            [~, T] = evalc("make_czi_projections(varargin{:})");
        end

        function names = written(tc)
            %WRITTEN Every file in the folder but the .czi inputs, records included.
            d = dir(fullfile(tc.Folder, "**", "*"));
            names = string({d(~[d.isdir]).name});
            names = names(~endsWith(names, ".czi"));
        end
    end

    methods (Static)
        function stack = stack(depth)
            %STACK Rows x columns x 4 planes x 2 channels, with its extremes in it.
            stream = RandStream("twister", Seed = 7);
            top = 255;
            if depth ~= "uint8"; top = 60000; end
            stack = cast(randi(stream, [0 top], [40 64 4 2]), depth);
            stack(1, 1, :, 1) = [1 2 3 10];        % worked by hand in theFirstPixelIsWorkedByHand
            stack(1, 2, :, 1) = top;               % a sum past the end of an integer class
            stack(:, :, :, 2) = stack(:, :, :, 2) / 2;   % the channels differ
        end

        function page = expected(stack, method)
            %EXPECTED One channel's projection by MATLAB's own functions, in double.
            d = double(stack);
            switch method
                case "max";    page = max(d, [], 3);
                case "min";    page = min(d, [], 3);
                case "mean";   page = mean(d, 3);
                case "median"; page = median(d, 3);
                case "sum";    page = sum(d, 3);
                case "std";    page = std(d, 0, 3);
            end
            if ismember(method, ["mean", "sum", "std"])
                page = single(page);
            else
                page = cast(page, class(stack));   % rounds a half away from zero
            end
        end
    end

    methods (Test)
        function theFirstPixelIsWorkedByHand(tc)
            file = tc.section("uint8");
            T = tc.project(file, Method = tc.Methods);
            tc.verifyEqual(T.Status, repmat("written", 6, 1));
            % planes 1 2 3 10
            answers = {uint8(10), uint8(1), single(4), uint8(3), single(16), single(sqrt(50 / 3))};
            for k = 1:6
                page = imread(T.Output(k), 1);
                tc.verifyClass(page, class(answers{k}), T.Method(k));
                tc.verifyEqual(double(page(1, 1)), double(answers{k}), T.Method(k), AbsTol = 1e-6);
            end
            page = imread(T.Output(T.Method == "sum"), 1);
            tc.verifyEqual(page(1, 2), single(4 * 255), "a sum does not saturate");
        end

        function everyMethodAtEveryDepth(tc, Method, Depth)
            [file, stack] = tc.section(Depth);
            T = tc.project(file, Method = Method);

            tc.verifyEqual(T.Output, tc.path(tc.Stem + "_proj-" + Method + ".tif"));
            tc.verifyEqual([T.NPlanes, T.NChannels], [4 2]);
            tc.verifyNumElements(imfinfo(T.Output), 2, "one page per channel");
            for channel = 1:2
                page = imread(T.Output, channel);
                want = tc.expected(stack(:, :, :, channel), Method);
                tc.verifyClass(page, class(want));
                if Method == "std"
                    tc.verifyEqual(page, want, RelTol = single(1e-6));
                else
                    tc.verifyEqual(page, want, "channel " + channel);
                end
            end
        end

        function methodsTogetherAreTheMethodsAlone(tc)
            file = tc.section("uint16");
            alone = tc.path("alone");
            together = tc.path("together");
            tc.project(file, Method = tc.Methods, OutputDir = together);
            for m = tc.Methods
                a = tc.project(file, Method = m, OutputDir = alone);
                for channel = 1:2
                    tc.verifyEqual(imread(a.Output, channel), ...
                        imread(fullfile(together, tc.Stem + "_proj-" + m + ".tif"), channel), m);
                end
            end
        end

        function theMedianDoesNotDependOnItsBlocks(tc)
            [file, stack] = tc.section("uint16");
            for rowsPerBlock = [1 7 39 40]
                mb = rowsPerBlock * 64 * 4 * 2 / 2^20;
                T = tc.project(file, Method = "median", MedianBlockMB = mb, Overwrite = true);
                tc.verifyEqual(imread(T.Output, 2), tc.expected(stack(:, :, :, 2), "median"), ...
                    rowsPerBlock + " rows a block");
            end
        end

        function aRangeOfPlanes(tc)
            [file, stack] = tc.section("uint8");
            T = tc.project(file, Method = tc.Methods, Planes = [2 3]);
            tc.verifyEqual(T.NPlanes, repmat(2, 6, 1));
            for k = 1:6
                tc.verifyEqual(imread(T.Output(k), 1), tc.expected(stack(:, :, 2:3, 1), T.Method(k)), ...
                    RelTol = 1e-6);
            end
            info = imfinfo(T.Output(1));
            tc.verifySubstring(info(1).ImageDescription, "czi_planes=2-3");

            one = tc.project(file, Method = "std", Planes = [2 2], Overwrite = true);
            tc.verifyEqual(nnz(imread(one.Output, 1)), 0, "one plane has no spread");
        end

        function aRangeOutsideTheStackIsNeverClipped(tc)
            file = tc.section("uint8");
            tc.verifyError(@() tc.project(file, Planes = [1 5]), "make_czi_projections:notInStackPlanes");
            tc.verifyError(@() tc.project(file, Planes = [1 5], DryRun = true), ...
                "make_czi_projections:notInStackPlanes");
            tc.verifyError(@() tc.project(file, Channels = 3), "make_czi_projections:notInStackChannels");
            for bad = {[0 2], [3 2], 2, [1 2.5], [1 Inf]}
                tc.verifyError(@() tc.project(file, Planes = bad{1}), "make_czi_projections:badPlanes");
            end
            tc.verifyEmpty(tc.written());

            % in a folder it is that file's row, and the others go on
            write_test_czi(tc.path("tall.czi"), repmat(MakeCziProjectionsTest.stack("uint8"), 1, 1, 2));
            T = tc.project(tc.Folder, Planes = [1 5]);
            tc.verifyEqual(sort(T.Status), ["failed"; "written"]);
            tc.verifySubstring(T.Reason(T.Status == "failed"), "[1 5] fall outside the stack, which has 4");
            tc.verifyEqual(T.NPlanes(T.Status == "written"), 5);
        end

        function channelsKeepTheOrderOfTheFile(tc)
            [file, stack] = tc.section("uint8");
            T = tc.project(file, Channels = [2 1]);
            for channel = 1:2
                tc.verifyEqual(imread(T.Output, channel), max(stack(:, :, :, channel), [], 3));
            end
            T = tc.project(file, Channels = 2, OutputDir = tc.path("second"));
            tc.verifyEqual(T.NChannels, 1);
            tc.verifyNumElements(imfinfo(T.Output), 1);
            tc.verifyEqual(imread(T.Output), max(stack(:, :, :, 2), [], 3));
        end

        function thePixelSizeReadsBack(tc)
            file = tc.section("uint8", PixelSizeUm = [1.65729 0.5]);
            T = tc.project(file, Method = ["max", "sum"]);
            for output = T.Output'
                C = imagej_pixel_size(output);
                tc.verifyTrue(C.isCalibrated);
                tc.verifyEqual(C.unit, "um");
                tc.verifyEqual(C.pixelSize, 1.65729, RelTol = 1e-6);
                tc.verifySubstring(C.source, "ImageJ unit");
                info = imfinfo(output);
                tc.verifyEqual(1 / info(1).YResolution, 0.5, RelTol = 1e-6);
            end
        end

        function noPixelSizeIsSaidAndNotMadeUp(tc)
            file = tc.section("uint8", PixelSizeUm = []);
            planned = tc.project(file, DryRun = true);
            tc.verifyEqual(planned.Status, "would write, uncalibrated");
            T = tc.project(file);
            tc.verifyEqual(T.Status, "written, uncalibrated");
            tc.verifySubstring(T.Reason, "no pixel size");
            C = imagej_pixel_size(T.Output);
            tc.verifyFalse(C.isCalibrated);
            info = imfinfo(T.Output);
            tc.verifyFalse(contains(info(1).ImageDescription, "unit="));
        end

        function whatIsThereIsNotOverwritten(tc)
            file = tc.section("uint8");
            measured = tc.path(tc.Stem + "_proj.tif");
            old = tc.path(tc.Stem + "_proj-max.tif");
            imwrite(uint8(magic(8)), measured);
            imwrite(uint8(magic(8)), old);
            before = {MakeCziProjectionsTest.contents(measured), MakeCziProjectionsTest.contents(old)};

            T = tc.project(file, Method = ["max", "sum"]);
            tc.verifyEqual(T.Status, ["skipped"; "written"]);
            tc.verifyEqual(T.Reason(1), "already exists");
            tc.verifyEqual(MakeCziProjectionsTest.contents(old), before{2});

            T = tc.project(file, Method = tc.Methods, Overwrite = true);
            tc.verifyEqual(T.Status, repmat("written", 6, 1));
            tc.verifyNotEqual(MakeCziProjectionsTest.contents(old), before{2});
            tc.verifyEqual(MakeCziProjectionsTest.contents(measured), before{1}, ...
                "_proj.tif is never this function's to write");
        end

        function aDryRunWritesAndRecordsNothing(tc)
            file = tc.section("uint8");
            out = tc.path("elsewhere");
            T = tc.project(file, Method = ["max", "sum"], OutputDir = out, DryRun = true);
            tc.verifyEqual(T.Status, ["would write"; "would write"]);
            tc.verifyEqual(T.Source, [file; file]);
            tc.verifyEqual(T.Output, fullfile(out, tc.Stem + ["_proj-max.tif"; "_proj-sum.tif"]));
            tc.verifyEqual([T.NPlanes, T.NChannels], [4 2; 4 2]);
            tc.verifyEmpty(tc.written(), "no projection, no provenance record");
            tc.verifyFalse(isfolder(out));
        end

        function oneBadFileDoesNotStopTheBatch(tc)
            tc.section("uint8");
            fid = fopen(tc.path("a_broken.czi"), "w");
            fwrite(fid, "this is not a .czi");
            fclose(fid);
            mkdir(tc.path("sub"));
            write_test_czi(tc.path("sub/z_last.czi"), MakeCziProjectionsTest.stack("uint8"));

            T = tc.project(tc.Folder);
            [~, names] = fileparts(T.Source);
            tc.verifyEqual(T.Status(names == "a_broken"), "failed");
            tc.verifyNotEqual(T.Reason(names == "a_broken"), "");
            tc.verifyEqual(T.Status(names ~= "a_broken"), ["written"; "written"]);
            tc.verifyTrue(isfile(tc.path("sub/z_last_proj-max.tif")), "beside its own source");
            tc.verifyFalse(any(endsWith(tc.written(), ".partial")));
        end

        function whatIsNotOneStackIsSkippedWithTheReason(tc)
            stack = MakeCziProjectionsTest.stack("uint8");
            write_test_czi(tc.path("scenes.czi"), {stack, stack});
            write_test_czi(tc.path("times.czi"), cat(5, stack, stack));
            write_test_czi(tc.path("flat.czi"), stack(:, :, 1, :));
            T = tc.project(tc.Folder);
            [~, names] = fileparts(T.Source);
            tc.verifyEqual(T.Status, repmat("skipped", 3, 1));
            tc.verifySubstring(T.Reason(names == "scenes"), "holds 2 images");
            tc.verifySubstring(T.Reason(names == "times"), "2 time points");
            tc.verifySubstring(T.Reason(names == "flat"), "one plane");
            tc.verifyEmpty(tc.written());
        end

        function tilesAreOneImage(tc)
            stack = MakeCziProjectionsTest.stack("uint8");
            write_test_czi(tc.path("tiles.czi"), {stack(:, 1:32, :, :), stack(:, 33:64, :, :)}, ...
                Tiles = [0 0; 0 32]);
            T = tc.project(tc.path("tiles.czi"));
            tc.verifyEqual(T.Status, "written");
            for channel = 1:2
                tc.verifyEqual(imread(T.Output, channel), max(stack(:, :, :, channel), [], 3));
            end
        end

        function theSlidesOwnPicturesAreNotTheSection(tc)
            label = tc.path("label.czi");
            write_test_czi(label, uint8(200 * ones(16, 24)));
            attachments = {"Label", label, "Overview", label};
            [file, stack] = tc.section("uint8", attachments{:});
            T = tc.project(file);
            tc.verifyEqual(T.Status, "written");
            tc.verifyEqual(imread(T.Output, 1), max(stack(:, :, :, 1), [], 3));
        end

        function twoFilesOfOneNameAreNotWrittenOverEachOther(tc)
            for sub = ["a", "b"]
                mkdir(tc.path(sub));
                write_test_czi(fullfile(tc.path(sub), "same.czi"), MakeCziProjectionsTest.stack("uint8"));
            end
            T = tc.project(tc.Folder, OutputDir = tc.path("out"), Overwrite = true);
            tc.verifyEqual(T.Status, ["skipped"; "skipped"]);
            tc.verifySubstring(T.Reason(1), "would write the same file as");
            tc.verifyEmpty(tc.written());
        end

        function theCatalogHasOneRowForTheSection(tc)
            file = tc.section("uint8");
            imwrite(uint8(magic(8)), tc.path(tc.Stem + "_proj.tif"));
            before = build_histology_image_catalog(tc.Folder);

            tc.project(file, Method = tc.Methods);
            write_values_csv(tc.path(tc.Stem + "_proj-sum_values.csv"), (0:9)', ones(10, 1));
            tc.verifyEqual(build_histology_image_catalog(tc.Folder), before, ...
                "nothing measured or shown changes");

            only = tc.path("only");
            tc.project(file, OutputDir = only);
            tc.verifyEmpty(build_histology_image_catalog(only));
        end

        function theNameGivesTheMethodAndTheStem(tc)
            for m = tc.Methods
                for tail = [".tif", "_values.csv", "_roi.roi", "_ACx_values.csv"]
                    info = parse_histology_filename(tc.Stem + "_proj-" + m + tail);
                    tc.verifyEqual(info.stem, tc.Stem, m + tail);
                    tc.verifyEqual(info.variant, "proj-" + m, m + tail);
                    tc.verifyTrue(info.isValid);
                end
            end
            tc.verifyEqual(info.roi, "ACx");
            tc.verifyEqual(parse_histology_filename("sec_proj-other.tif").variant, "raw");
        end

        function eachFileKeepsItsProvenance(tc)
            file = tc.section("uint8");
            T = tc.project(file, Method = ["max", "sum"], Planes = [1 3]);
            rec = tc.onlyRecord();
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/make_czi_projections");
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.verifyEqual(string(rec.subject_id), "SUBJ-ID-1174");
            tc.verifyEqual(string(rec.inputs.path), file);
            tc.verifyEqual(string({rec.outputs.path})', T.Output);
            tc.verifyEqual(string(rec.parameters.Method), ["max"; "sum"]);
            tc.verifyEqual(rec.parameters.Planes, [1; 3]);
            tc.verifyEqual(rec.parameters.Channels, [1; 2]);

            tc.project(file, Method = ["max", "sum"]);
            tc.onlyRecord();   % nothing written, nothing recorded
        end

        function theDatabaseChangesNothing(tc)
            % A name with no subject in it: the fake server knows none of these animals.
            write_test_czi(tc.path("sec.czi"), MakeCziProjectionsTest.stack("uint16"));
            without = tc.project(tc.path("sec.czi"), Method = tc.Methods, OutputDir = tc.path("without"));

            setenv("HISTDB_NO_CLIENT", "");
            tc.assumeTrue(histdb.available(Refresh = true), "The lab database client is not usable here.");
            [fake, restore, top] = histdb_test_client();
            czi = fullfile(top, "sec.czi");
            copyfile(tc.path("sec.czi"), czi);

            tc.project(czi, Method = tc.Methods, DryRun = true);
            c = labclient.Outbox.counts();
            tc.verifyEqual(c.pending + c.held + c.failed + c.done, 0, "a dry run is not recorded");

            with = tc.project(czi, Method = tc.Methods);
            for k = 1:numel(tc.Methods)
                tc.verifyEqual(MakeCziProjectionsTest.contents(with.Output(k)), ...
                    MakeCziProjectionsTest.contents(without.Output(k)), tc.Methods(k) + ", byte for byte");
            end
            labclient.Sync.flush(Budget = 20);
            c = labclient.Outbox.counts();
            tc.verifyEqual([c.done c.pending c.held c.failed], [1 0 0 0], "one record, sent");
            tc.verifyNumElements(fake.Events, 1);

            for k = numel(restore):-1:1
                restore{k} = [];
            end
            rmdir(top, "s");
        end

        function theFileListIsWhatWasGiven(tc)
            tc.verifyError(@() tc.project(tc.path("none")), "make_czi_projections:noInput");
            imwrite(uint8(1), tc.path("x.tif"));
            tc.verifyError(@() tc.project(tc.path("x.tif")), "make_czi_projections:notCzi");
            T = tc.project(tc.Folder);
            tc.verifyEqual(height(T), 0);
            tc.verifyEqual(string(T.Properties.VariableNames), ...
                ["Source", "Method", "Output", "NPlanes", "NChannels", "Status", "Reason"]);
        end
    end

    methods
        function rec = onlyRecord(tc)
            d = dir(fullfile(tc.Folder, ".provenance", "*.json"));
            tc.assertNumElements(d, 1);
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
        end
    end

    methods (Static)
        function b = contents(file)
            fid = fopen(file, "r");
            b = fread(fid, Inf, "*uint8");
            fclose(fid);
        end
    end
end
