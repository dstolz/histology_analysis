classdef HistdbInvarianceTest < matlab.unittest.TestCase
    %HISTDBINVARIANCETEST The analyses give the same results whatever the state of the lab database.
    %
    %   The ECM pipeline on the fixture (ecm_attach_project_info with its save,
    %   ecm_export_for_r, ecm_prepare_analysis_data) is run once with no client
    %   at all, as the reference, and once in each state:
    %
    %     absent       no client (HISTDB_NO_CLIENT=1)
    %     disabled     the client here, the database turned off
    %     unreachable  turned on, the server not answering
    %     connected    turned on, the (fake) server answering
    %
    %   The saved table, the CSVs for R and the prepared analysis must be the
    %   same as the reference's; every run keeps its provenance record; and the
    %   outbox holds nothing (absent, disabled), waits (unreachable) or has sent
    %   everything (connected). The client states need the labclient package
    %   and are skipped without it, and in a run that keeps it off
    %   (HISTDB_NO_CLIENT=1).
    %
    %   A combine, a surface batch and a crop are compared the same way on the
    %   synthetic dataset, made anew at the same place for each run, because
    %   their files name the paths they were read from.

    properties (TestParameter)
        State = {"absent", "disabled", "unreachable", "connected"}
    end

    properties
        OldNoClient string
        Restore = {}
        Folders = strings(0, 1)
    end

    methods (TestMethodSetup)
        function remember(tc)
            tc.OldNoClient = string(getenv("HISTDB_NO_CLIENT"));
            tc.addTeardown(@() tc.cleanUp());
        end
    end

    methods
        function cleanUp(tc)
            for k = numel(tc.Restore):-1:1
                tc.Restore{k} = [];
            end
            tc.Restore = {};
            setenv("HISTDB_NO_CLIENT", char(tc.OldNoClient));
            histdb.available(Refresh = true);
            for f = reshape(tc.Folders, 1, [])
                if isfolder(f); rmdir(f, "s"); end
            end
        end

        function [fake, top] = enter(tc, state)
            fake = [];
            if state == "absent"
                setenv("HISTDB_NO_CLIENT", "1");
                histdb.available(Refresh = true);
                top = string(tempname);
                mkdir(top);
                return
            end
            tc.assumeNotEqual(tc.OldNoClient, "1", ...
                "This run keeps the lab database client off (HISTDB_NO_CLIENT=1).");
            setenv("HISTDB_NO_CLIENT", "");
            tc.assumeTrue(histdb.available(Refresh = true), ...
                "The lab database client is not usable here (submodule not checked out, or MATLAB older than R2024b).");
            [fake, tc.Restore, top] = histdb_test_client(Enabled = state ~= "disabled");
            fake.Reachable = state ~= "unreachable";
        end

        function leave(tc)
            for k = numel(tc.Restore):-1:1
                tc.Restore{k} = [];
            end
            tc.Restore = {};
        end

        function R = imaging(~, top)
            %IMAGING A combine, a surface batch and a crop in TOP: every file they write, as bytes.
            work = fullfile(top, "imaging");
            if isfolder(work); rmdir(work, "s"); end
            root = make_test_dataset(fullfile(work, "data"));
            out = fullfile(work, "analysis");
            mkdir(out);

            % one section with a surface that is certain to be found
            d = dir(fullfile(root, "**", "*_proj_roi.roi"));
            roiPath = string(fullfile(d(1).folder, d(1).name));
            imagePath = replace(roiPath, "_proj_roi.roi", "_proj.tif");
            img = zeros(96, 128, "uint16");
            img(:, 40:end) = 20000;
            imwrite(img, imagePath, "tif", Compression = "none");
            write_imagej_roi(roiPath, struct("x1", 11, "y1", 50, "x2", 111, "y2", 50, "strokeWidth", 5));

            R.combined = combine_values_csv(root, outCSV = fullfile(out, "combined.csv")).combined;
            R.combinedCsv = bytesOf(fullfile(out, "combined.csv"));

            T = table();
            report = fullfile(out, "report.csv");
            evalc("T = batch_detect_brain_surface(root, OutputCsv = report);");
            R.surfaces = T;
            R.report = bytesOf(report);
            marks = dir(fullfile(root, "**", "*_surface.json"));
            R.marks = strings(numel(marks), 1);
            for k = 1:numel(marks)
                text = string(fileread(fullfile(marks(k).folder, marks(k).name)));
                R.marks(k) = marks(k).name + ": " + regexprep(text, """written"":[^\n]*", "");   % the time it was written
            end

            C = crop_roi_image(imagePath, roiPath, rotate = true, outputFolder = out);
            R.crop = bytesOf(C.outputPath);
            R.surfacePoint = C.surfacePoint;
            R.nRecords = numel(dir(fullfile(out, ".provenance", "*.json")));
        end

        function R = pipeline(tc, top)
            tc.Folders(end + 1) = top;
            [H, projectFile] = ecm_test_fixture(fullfile(top, "project"));
            mat = fullfile(top, "analysis", "full.mat");
            if ~isfolder(fileparts(mat)); mkdir(fileparts(mat)); end
            R.joined = ecm_attach_project_info(H, projectFile, SaveTo = mat);
            S = load(mat);
            R.saved = S.histology;
            outDir = fullfile(top, "analysis", "R");
            files = [];
            evalc("files = ecm_export_for_r(mat, outDir);");
            R.profilesCsv = string(fileread(files.profiles));
            R.sectionsCsv = string(fileread(files.sections));
            A = ecm_prepare_analysis_data(R.joined, fileVar = "ImagePath", verbose = false, sourceFiles = mat);
            R.aligned = A.aligned;
            R.grouped = A.grouped;
            R.records = [dir(fullfile(top, "analysis", ".provenance", "*.json")); ...
                dir(fullfile(outDir, ".provenance", "*.json"))];
        end
    end

    methods (Test)
        function resultsDoNotDependOnTheDatabase(tc, State)
            tc.enter("absent");
            ref = tc.pipeline(string(tempname));

            [fake, top] = tc.enter(State);
            t = tic;
            got = tc.pipeline(top);
            elapsed = toc(t);

            tc.verifyTrue(isequaln(got.joined, ref.joined), "joined table");
            tc.verifyTrue(isequaln(got.saved, ref.saved), "saved table");
            tc.verifyEqual(got.profilesCsv, ref.profilesCsv, "profiles CSV, byte for byte");
            tc.verifyEqual(got.sectionsCsv, ref.sectionsCsv, "sections CSV, byte for byte");
            tc.verifyTrue(isequaln(got.aligned, ref.aligned), "aligned samples");
            tc.verifyTrue(isequaln(got.grouped, ref.grouped), "grouped summary");
            tc.verifyNumElements(got.records, 2, "a provenance record for each of the two runs that wrote files");

            switch State
                case "absent"
                    tc.verifyFalse(histdb.capturing());
                case "disabled"
                    c = labclient.Outbox.counts();
                    tc.verifyEqual(c.pending + c.held + c.failed + c.done, 0, "nothing kept for the database");
                case "unreachable"
                    tc.verifyLessThan(elapsed, 30, "the analyses never wait for the server");
                    labclient.Sync.flush(Budget = 2);
                    c = labclient.Outbox.counts();
                    tc.verifyEqual(c.pending, 2, "both runs wait in the outbox");
                case "connected"
                    labclient.Sync.flush(Budget = 20);
                    c = labclient.Outbox.counts();
                    tc.verifyEqual([c.done c.pending c.held c.failed], [2 0 0 0], "both runs sent");
                    tc.verifyNumElements(fake.Events, 2);
            end
            tc.leave();
        end

        function imagesAndProfilesDoNotDependOnTheDatabase(tc, State)
            [fake, top] = tc.enter(State);
            tc.Folders(end + 1) = top;
            here = getenv("HISTDB_NO_CLIENT");
            setenv("HISTDB_NO_CLIENT", "1");
            histdb.available(Refresh = true);
            ref = tc.imaging(top);
            setenv("HISTDB_NO_CLIENT", here);
            tc.assertEqual(histdb.available(Refresh = true), State ~= "absent");
            got = tc.imaging(top);

            tc.assertNotEmpty(ref.marks, "the batch wrote no mark to compare");
            tc.verifyTrue(isequaln(got.combined, ref.combined), "combined table");
            tc.verifyEqual(got.combinedCsv, ref.combinedCsv, "combined CSV, byte for byte");
            tc.verifyTrue(isequaln(got.surfaces, ref.surfaces), "the batch's table");
            tc.verifyEqual(got.report, ref.report, "the batch's report, byte for byte");
            tc.verifyEqual(got.marks, ref.marks, "the marks, but for the time they were written");
            tc.verifyEqual(got.crop, ref.crop, "the crop, byte for byte");
            tc.verifyEqual(got.surfacePoint, ref.surfacePoint);
            tc.verifyEqual([ref.nRecords got.nRecords], [3 3], "a provenance record for each run");

            switch State
                case "absent"
                    tc.verifyFalse(histdb.capturing());
                case "disabled"
                    c = labclient.Outbox.counts();
                    tc.verifyEqual(c.pending + c.held + c.failed + c.done, 0, "nothing kept for the database");
                case "unreachable"
                    labclient.Sync.flush(Budget = 2);
                    c = labclient.Outbox.counts();
                    tc.verifyEqual(c.pending, 3, "the three runs wait in the outbox");
                case "connected"
                    labclient.Sync.flush(Budget = 30);
                    c = labclient.Outbox.counts();
                    tc.verifyEqual([c.done c.pending c.held c.failed], [3 0 0 0], "the three runs sent");
                    tc.verifyNumElements(fake.Events, 3);
            end
            tc.leave();
        end
    end
end


function b = bytesOf(file)
%BYTESOF A file's exact contents.
fid = fopen(file, "r");
assert(fid > 0, "Cannot open " + file);
b = fread(fid, Inf, "*uint8");
fclose(fid);
end
