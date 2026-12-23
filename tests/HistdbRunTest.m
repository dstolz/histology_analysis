classdef HistdbRunTest < matlab.unittest.TestCase
    %HISTDBRUNTEST histdb.Run and the runs that keep their provenance, with no lab database client.
    %
    %   Every test runs with HISTDB_NO_CLIENT=1, as on a computer without the
    %   lab database client: the provenance record is still written beside the
    %   outputs, and nothing else happens. (HistdbClientTest covers the outbox.)

    properties
        Folder string
        OldNoClient string
    end

    properties (Constant)
        Stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1"   % a section name combine_values_csv reads
    end

    methods (TestMethodSetup)
        function withoutClient(tc)
            fallback = histdb_test_fallback();   % a run with no outputs writes its record there
            tc.addTeardown(@() delete(fallback));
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
            if isfolder(tc.Folder)
                rmdir(tc.Folder, "s");
            end
        end

        function f = writeFile(tc, rel, text)
            f = string(fullfile(tc.Folder, rel));
            if ~isfolder(fileparts(f)); mkdir(fileparts(f)); end
            fid = fopen(f, "w");
            fwrite(fid, uint8(char(text)));
            fclose(fid);
        end

        function f = writeImage(tc, name)
            %WRITEIMAGE A small one-page 16-bit TIFF in the test's folder.
            f = string(fullfile(tc.Folder, name));
            imwrite(uint16(magic(40)), f, "tif", Compression = "none");
        end

        function f = writeValues(~, folder, name)
            %WRITEVALUES A values file as the line-measure macro writes it.
            f = string(fullfile(folder, name));
            write_values_csv(f, (0:9)', (1:10)');
        end

        function [T, files] = exportedRow(tc, name)
            %EXPORTEDROW One row of a sections table and what its files were, as the browser exports them.
            files = [tc.writeFile(name + "/" + name + "_values.csv", "values " + name); ...
                tc.writeFile(name + "/" + name + "_roi.roi", "roi " + name); ...
                tc.writeFile(name + "/" + name + "_proj.tif", "image")];
            T = table({files(1)}, files(2), files(3), ...
                VariableNames = ["ValuesPaths", "RoiPath", "MeasuredImagePath"]);
            T.Properties.UserData = struct("InputSnapshot", ...
                [histdb.fingerprint(files(1:2), Kind = "histology_section_files"), ...
                histdb.fingerprint(files(3), Hash = false, Kind = "projection_image")]);
        end

        function rec = onlyRecord(tc, folder)
            d = dir(fullfile(folder, ".provenance", "*.json"));
            tc.assertNumElements(d, 1, "Expected one provenance record in " + folder);
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
        end
    end

    methods (Test)
        function theRecordIsKeptBesideTheFirstOutput(tc)
            in = tc.writeFile("in.txt", "abc");
            out = tc.writeFile("out/out.csv", "x,y");
            run = histdb.Run("histology_analysis/test_step", ...
                Parameters = struct("a", 1), SubjectId = "SUBJ-ID-1");
            run.input(in, Kind = "test_input");
            run.output(out, Kind = "test_output");
            file = run.finish();

            tc.verifyTrue(startsWith(file, fullfile(tc.Folder, "out", ".provenance")));
            rec = jsondecode(fileread(file));
            tc.verifyEqual(string(rec.format), "histology-provenance/1");
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/test_step");
            tc.verifyEqual(string(rec.subject_id), "SUBJ-ID-1");
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.verifyEqual(rec.parameters.a, 1);
            tc.verifyNotEmpty(rec.code_version);
            tc.verifyEqual(string(rec.inputs(1).sha256), ...
                "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
            tc.verifyEqual(rec.inputs(1).bytes, 3);
            tc.verifyMatches(string(rec.outputs(1).artifact_id), "^[0-9a-f]{8}-[0-9a-f]{4}-4");
            tc.verifyEqual(string(rec.outputs(1).format), "csv");
        end

        function anInputTakesTheIdAnEarlierRecordGaveTheFile(tc)
            made = tc.writeFile("s/v_values.csv", "1,2");
            first = histdb.Run("histology_analysis/test_step");
            first.output(made, Kind = "line_profile");
            rec1 = jsondecode(fileread(first.finish()));

            out = tc.writeFile("out/table.csv", "t");
            second = histdb.Run("histology_analysis/test_step");
            second.input(made, Kind = "line_profile");
            second.output(out);
            rec2 = jsondecode(fileread(second.finish()));
            tc.verifyEqual(string(rec2.inputs(1).artifact_id), string(rec1.outputs(1).artifact_id), ...
                "the file the first run wrote, by its id: the database links it whichever record arrives first");
            tc.verifyEqual(string(rec2.inputs(1).sha256), string(rec1.outputs(1).sha256));
        end

        function anUnhashedInputIsKnownByItsSizeAndTime(tc)
            made = tc.writeFile("s/w_values.csv", "3,4");
            first = histdb.Run("histology_analysis/test_step");
            first.output(made);
            rec1 = jsondecode(fileread(first.finish()));

            second = histdb.Run("histology_analysis/test_step");
            second.input(made, Hash = false);
            second.output(tc.writeFile("out/u.csv", "u"));
            rec2 = jsondecode(fileread(second.finish()));
            tc.verifyEqual(string(rec2.inputs(1).artifact_id), string(rec1.outputs(1).artifact_id));
            tc.verifyEqual(string(rec2.inputs(1).sha256), string(rec1.outputs(1).sha256), ...
                "the SHA-256 the earlier record holds for the file as it is");
        end

        function anInputNoRecordNamesHasNoId(tc)
            in = tc.writeFile("loose.txt", "loose");
            run = histdb.Run("histology_analysis/test_step");
            run.input(in);
            run.output(tc.writeFile("out/o.txt", "o"));
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(string(rec.inputs(1).artifact_id), "", "never a guess");
            tc.verifyEqual(string(rec.inputs(1).sha256), sha256Text("loose"));
        end

        function theRecordNamesAnIdForItsOwnFile(tc)
            run = histdb.Run("histology_analysis/test_step");
            run.output(tc.writeFile("r.txt", "r"));
            rec = jsondecode(fileread(run.finish()));
            tc.verifyMatches(string(rec.record_artifact_id), "^[0-9a-f]{8}-[0-9a-f]{4}-4");
            tc.verifyNotEqual(string(rec.record_artifact_id), string(rec.outputs(1).artifact_id));
        end

        function filesAreHashedHereUpToTheClientsLimit(tc)
            tc.verifyEqual(histdb.Run.hashLimitBytes(), 256 * 2^20, ...
                "without the client, the client's default HashInProcessMB");
        end

        function overwrittenBytesAreNamed(tc)
            out = tc.writeFile("o.txt", "old");
            run = histdb.Run("histology_analysis/test_step");
            run.willWrite(out);
            tc.writeFile("o.txt", "new");
            run.output(out);
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(string(rec.outputs(1).replaces_sha256), sha256Text("old"));
            tc.verifyEqual(string(rec.outputs(1).sha256), sha256Text("new"));
        end

        function unchangedBytesReplaceNothing(tc)
            out = tc.writeFile("same.txt", "same");
            run = histdb.Run("histology_analysis/test_step");
            run.willWrite(out);
            tc.writeFile("same.txt", "same");
            run.output(out);
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(string(rec.outputs(1).replaces_sha256), "");
        end

        function aFailedRunIsRecorded(tc)
            out = tc.writeFile("f.txt", "partial");
            run = histdb.Run("histology_analysis/test_step");
            run.output(out);
            rec = jsondecode(fileread(run.fail(MException("test:boom", "boom"))));
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifyEqual(string(rec.error), "boom");
        end

        function parametersJsonCannotWriteAreNoted(tc)
            out = tc.writeFile("p.txt", "p");
            run = histdb.Run("histology_analysis/test_step", Parameters = struct("f", @sin));
            run.output(out);
            rec = jsondecode(fileread(run.finish()));
            tc.verifyTrue(isfield(rec.parameters.f, "not_recorded"), "the note stands in the place of the value");
        end

        function finishingTwiceWritesOnce(tc)
            out = tc.writeFile("t.txt", "t");
            run = histdb.Run("histology_analysis/test_step");
            run.output(out);
            first = run.finish();
            tc.verifyEqual(run.finish(), first);
            tc.verifyNumElements(dir(fullfile(tc.Folder, ".provenance", "*.json")), 1);
        end

        function aRunWithNoOutputsUsesTheFallbackFolder(tc)
            run = histdb.Run("histology_analysis/test_nothing_written");
            file = run.finish();
            tc.addTeardown(@() delete(file));
            tc.verifyTrue(startsWith(file, histdb.Run.fallbackFolder()));
            tc.verifyTrue(isfile(file));
        end

        function theFallbackFolderIsThisPlatformsFolderForApplicationData(tc)
            % the test's setup has pointed the platform's folder at a temporary one
            here = histdb.Run.fallbackFolder();
            tc.verifyTrue(endsWith(here, fullfile("histology_analysis", "provenance")));
            tc.verifyTrue(startsWith(here, string(tempdir)), "under the folder the platform's variable names");
            tc.verifyNotEqual(here, histdb.Run.temporaryFolder(), ...
                "a record with nowhere else to go is kept where it survives a restart");

            other = histdb_test_fallback();
            there = histdb.Run.fallbackFolder();
            tc.verifyNotEqual(there, here, "it follows the variable");
            tc.verifyTrue(endsWith(there, fullfile("histology_analysis", "provenance")));
            delete(other);
            tc.verifyEqual(histdb.Run.fallbackFolder(), here);
        end

        function theRecordNamesTheUserAndTheComputer(tc)
            out = tc.writeFile("who.txt", "who");
            run = histdb.Run("histology_analysis/test_step");
            run.output(out);
            rec = jsondecode(fileread(run.finish()));
            user = string(getenv("USERNAME"));
            if user == ""; user = string(getenv("USER")); end
            tc.verifyEqual(string(rec.os_user), user, "USERNAME on Windows, USER on macOS and Linux");
            tc.verifyGreaterThan(strlength(string(rec.host)), 0, "the computer is named on every platform");
        end

        function withoutTheClientNothingIsQueued(tc)
            [ok, why] = histdb.available();
            tc.verifyFalse(ok);
            tc.verifyNotEmpty(why, "a person is told why the database is off");
            tc.verifyFalse(histdb.capturing());
            r = histdb.backfill(tc.Folder);
            tc.verifyEqual(r.queued, 0);
            tc.verifySubstring(r.message, "nothing was put in the outbox");
            [kept, status] = histdb.recordAnalysis("no such file.json");
            tc.verifyFalse(kept);
            tc.verifyEqual(status, "off");
            res = histdb.flush();
            tc.verifyEqual(res.sent, 0);
            tc.verifySubstring(res.message, "Nothing was sent");
            q = histdb.suspend(); %#ok<NASGU> clearing it must do nothing
            clear q
            tc.verifyFalse(histdb.start(), "no client: no sender to start");
            g = histdb.isolate(); %#ok<NASGU> nothing to isolate, and clearing it must do nothing
            clear g
        end

        function withoutTheClientTheLampSaysWhy(tc)
            fig = uifigure(Visible = "off");
            tc.addTeardown(@() delete(fig));
            grid = uigridlayout(fig, [1 1]);
            lamp = histdb.lamp(grid);
            tc.verifyClass(lamp, "matlab.ui.control.Button");
            tc.verifySubstring(lamp.Tooltip, "cannot be used here");
        end

        function attachProjectInfoKeepsItsProvenance(tc)
            [H, projectFile] = ecm_test_fixture(tc.Folder);
            out = fullfile(tc.Folder, "full.mat");
            joined = ecm_attach_project_info(H, projectFile, SaveTo = out);
            tc.verifyTrue(isequaln(joined, ecm_attach_project_info(H, projectFile)), ...
                "Saving and recording must not change the table.");
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/ecm_attach_project");
            tc.verifyEqual(string(rec.outputs(1).path), string(out));
            tc.verifyTrue(any(string({rec.inputs.path}) == string(projectFile)));
            tc.verifyEqual(rec.parameters.ControlCannulaPlate, 30);
        end

        function exportForRKeepsItsProvenance(tc)
            [H, projectFile] = ecm_test_fixture(tc.Folder);
            mat = fullfile(tc.Folder, "full.mat");
            ecm_attach_project_info(H, projectFile, SaveTo = mat);
            outDir = fullfile(tc.Folder, "R");
            evalc("ecm_export_for_r(mat, outDir);");
            rec = tc.onlyRecord(outDir);
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/ecm_export_for_r");
            tc.verifyNumElements(rec.outputs, 2);
            tc.verifyEqual(string(rec.inputs(1).path), string(mat));
            tc.verifyEqual(string(rec.inputs(1).sha256), sha256File(mat));
        end

        function saveTrackedWritesWhatSaveWrites(tc)
            T = table(["a"; "b"], [1; 2], VariableNames = ["Name", "Value"]);
            file = histdb.saveTracked(fullfile(tc.Folder, "t.mat"), "histology", T);
            S = load(file);
            tc.verifyEqual(fieldnames(S), {'histology'});
            tc.verifyEqual(S.histology, T);
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/browser_export");
        end

        function aCropKeepsItsProvenance(tc)
            imagePath = tc.writeImage("sec_proj.tif");
            roiPath = string(fullfile(tc.Folder, "sec_proj_roi.roi"));
            roi = struct("x1", 5, "y1", 20, "x2", 35, "y2", 20, "strokeWidth", 5, "surface", 3);
            write_imagej_roi(roiPath, roi);
            markPath = string(surface_mark_path(roiPath));
            write_surface_mark(markPath, roi);

            C = crop_roi_image(imagePath, roiPath, rotate = true);

            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/crop_roi_image");
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.verifyNumElements(rec.outputs, 1);
            tc.verifyEqual(string(rec.outputs(1).path), string(C.outputPath));
            tc.verifyEqual(string(rec.outputs(1).sha256), sha256File(C.outputPath));
            tc.verifyEqual(string({rec.inputs.path}), [imagePath, roiPath, markPath], ...
                "the image, the .roi file and its surface sidecar, in that order");
            tc.verifyEqual(string({rec.inputs.sha256}), ...
                [sha256File(imagePath), sha256File(roiPath), sha256File(markPath)]);
            tc.verifyTrue(rec.parameters.rotate);
            tc.verifyEqual(string(rec.parameters.surfaceAt), "start");
            tc.verifyFalse(isfield(rec.parameters, "roi"), "a line read from a file is named by its file");
        end

        function aCropOfALineGivenAsAStructKeepsTheLine(tc)
            imagePath = tc.writeImage("sec_proj.tif");
            roi = struct("x1", 5, "y1", 20, "x2", 35, "y2", 20, "strokeWidth", 5);

            crop_roi_image(imagePath, roi, suffix = "_struct");

            rec = tc.onlyRecord(tc.Folder);
            tc.verifyNumElements(rec.inputs, 1, "only the image: the line is not a file");
            tc.verifyEqual(string(rec.inputs(1).path), imagePath);
            tc.verifyEqual([rec.parameters.roi.x1, rec.parameters.roi.y1, rec.parameters.roi.x2, ...
                rec.parameters.roi.y2, rec.parameters.roi.strokeWidth], [5 20 35 20 5]);
            tc.verifyFalse(isfield(rec.parameters.roi, "surface"));
        end

        function aRefusedCropKeepsNoRecord(tc)
            imagePath = tc.writeImage("sec_proj.tif");
            roi = struct("x1", 5, "y1", 20, "x2", 35, "y2", 20, "strokeWidth", 5);
            crop_roi_image(imagePath, roi);
            tc.verifyError(@() crop_roi_image(imagePath, roi), "crop_roi_image:exists");
            tc.verifyNumElements(dir(fullfile(tc.Folder, ".provenance", "*.json")), 1, ...
                "the crop that was not written has no record");
        end

        function aCombineThatWritesAFileKeepsItsProvenance(tc)
            data = fullfile(tc.Folder, "data");
            v = tc.writeValues(data, tc.Stem + "_values.csv");

            S = combine_values_csv(data);
            tc.verifyFalse(isfolder(fullfile(data, ".provenance")), "no file written: nothing to record");

            out = string(fullfile(tc.Folder, "out", "combined.csv"));
            mkdir(fileparts(out));
            S2 = combine_values_csv(data, outCSV = out);
            tc.verifyTrue(isequaln(S2.combined, S.combined), "Writing and recording must not change the table.");

            rec = tc.onlyRecord(fileparts(out));
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/combine_values_csv");
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.verifyEqual(string(rec.inputs(1).path), v);
            tc.verifyEqual(string(rec.inputs(1).sha256), sha256File(v));
            tc.verifyNumElements(rec.inputs, 1);
            tc.verifyEqual(string(rec.outputs(1).path), out);
            tc.verifyEqual(string(rec.outputs(1).sha256), sha256File(out));
            tc.verifyEqual(string(rec.metadata_source.kind), "none");
            tc.verifyTrue(rec.parameters.continueOnError);
        end

        function aCancelledCombineIsRecordedAsFailed(tc)
            data = fullfile(tc.Folder, "data");
            tc.writeValues(data, tc.Stem + "_values.csv");
            tc.writeValues(data, replace(tc.Stem, "_260616_1", "_260616_2") + "_values.csv");
            out = string(fullfile(tc.Folder, "combined.csv"));
            calls = java.util.concurrent.atomic.AtomicInteger(0);

            S = combine_values_csv(data, outCSV = out, ...
                cancelRequestedFcn = @() calls.incrementAndGet() >= 2);

            tc.verifyTrue(S.summary.wasCancelled);
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifySubstring(string(rec.error), "Cancelled by request after 1 of 2 values files");
            tc.verifyNumElements(rec.inputs, 1, "only the file the table holds");
            tc.verifyEqual(string(rec.inputs(1).path), S.files.FilePath(S.files.Status == "ok"));
            tc.verifyEqual(string(rec.outputs(1).path), out, "the file written is named, whatever it holds");
        end

        function tableInputsAreTheFilesTheRowsCameFrom(tc)
            v1 = tc.writeFile("s1/a_values.csv", "1");
            v2 = tc.writeFile("s1/b_values.csv", "2");
            roi = tc.writeFile("s1/a_roi.roi", "r");
            T = table({[v1; v2]; v1}, [roi; ""], VariableNames = ["ValuesPaths", "RoiPath"]);
            p = histdb.tableInputs(T);
            tc.verifyEqual(p, [v1; v2; roi]);
        end

        function tableInputsNamesEachRowsOwnRoiAndTheMeasuredImage(tc)
            v = tc.writeFile("s1/a_values.csv", "1");
            roiA = tc.writeFile("s1/a_roi.roi", "a");
            roiB = tc.writeFile("s1/a_B_roi.roi", "b");
            markB = tc.writeFile("s1/a_B_roi_surface.json", "{}");
            img = tc.writeFile("s1/a_proj.tif", "i");
            T = table({v; v; v}, [roiA; roiB; ""], [img; img; ""], ...
                VariableNames = ["ValuesPaths", "RoiPath", "MeasuredImagePath"]);
            [p, kinds] = histdb.tableInputs(T);
            tc.verifyEqual(p, [v; roiA; roiB; markB; img]);
            tc.verifyEqual(kinds, [repmat("histology_section_files", 4, 1); "projection_image"]);

            file = histdb.saveTracked(fullfile(tc.Folder, "t.mat"), "histology", T);
            rec = tc.onlyRecord(fileparts(file));
            tc.verifyEqual(string({rec.inputs.path})', p);
            tc.verifyEqual(string({rec.inputs.kind})', kinds);
            tc.verifyEqual(string(rec.inputs(5).sha256), "", "an image is recorded by its size and time");
        end

        function anUnreadableInputCostsOnlyItsOwnHash(tc)
            a = tc.writeFile("a.txt", "a");
            b = tc.writeFile("b.txt", "bb");
            c = tc.writeFile("c.txt", "c");
            out = tc.writeFile("out/o.txt", "o");
            makeUnreadable(tc, b);

            run = histdb.Run("histology_analysis/test_step");
            tc.verifyWarning(@() run.input([a; b; c]), "histdb:Provenance");
            run.output(out);
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(string({rec.inputs.path}), [a b c], "the unreadable file and those after it are listed");
            tc.verifyEqual(string({rec.inputs.sha256}), [sha256Text("a"), "", sha256Text("c")]);
            tc.verifyEqual(rec.inputs(2).bytes, 2);
            tc.verifyNotEmpty(rec.inputs(2).not_hashed, "and why it has no SHA-256");
            tc.verifyEmpty(rec.inputs(1).not_hashed);
        end

        function anUnreadableOutputDoesNotCostTheRecord(tc)
            a = tc.writeFile("a.txt", "a");
            b = tc.writeFile("b.txt", "bb");
            c = tc.writeFile("c.txt", "old");
            makeUnreadable(tc, b);

            run = histdb.Run("histology_analysis/test_step");
            tc.verifyWarning(@() run.willWrite([a; b; c]), "histdb:Provenance");
            tc.writeFile("c.txt", "new");
            run.output([a; b; c]);
            tc.verifyWarning(@() run.finish(), "histdb:Provenance");
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string({rec.outputs.path}), [a b c]);
            tc.verifyEqual(string({rec.outputs.sha256}), [sha256Text("a"), "", sha256Text("new")]);
            tc.verifyNotEmpty(rec.outputs(2).not_hashed);
            tc.verifyEqual(string({rec.outputs.replaces_sha256}), ["", "", sha256Text("old")], ...
                "the file after the unreadable one still says what it replaced");
        end

        function aFolderThatCannotTakeTheRecordLeavesItInTheFallbackFolder(tc)
            out = tc.writeFile("o.txt", "o");
            tc.writeFile(".provenance", "a file where the folder would be");
            run = histdb.Run("histology_analysis/test_step");
            run.output(out);
            file = run.finish();
            tc.addTeardown(@() delete(file));
            tc.verifyTrue(startsWith(file, histdb.Run.fallbackFolder()));
            rec = jsondecode(fileread(file));
            tc.verifyEqual(string(rec.record_file), "", "not beside the outputs");
        end

        function theRecordSaysWhereItWasPut(tc)
            run = histdb.Run("histology_analysis/test_step");
            run.output(tc.writeFile("o.txt", "o"));
            file = run.finish();
            rec = jsondecode(fileread(file));
            tc.verifyEqual(string(rec.record_file), file);
        end

        function aRunThatCannotStartWarnsOnceAndDoesNothing(tc)
            in = tc.writeFile("in.txt", "i");
            lastwarn("");
            run = histdb.Run("histology_analysis/test_step", SubjectId = struct("not", "text"));
            [~, id] = lastwarn();
            tc.verifyEqual(string(id), "histdb:Provenance");

            lastwarn("");
            run.willWrite(in);
            run.input(in);
            run.output(in);
            run.removed(in);
            run.note("n", 1);
            tc.verifyEqual(run.finish(), "");
            tc.verifyEqual(run.fail(MException("test:boom", "boom")), "");
            tc.verifyEqual(string(lastwarn()), "", "said once");
            tc.verifyFalse(isfolder(fullfile(tc.Folder, ".provenance")));
        end

        function aRunGetsAnIdWithoutJava(tc)
            before = rng();
            ids = [histdb.Run.idWithoutJava(), histdb.Run.idWithoutJava()];
            tc.verifyMatches(ids(1), "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$");
            tc.verifyMatches(ids(2), "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$");
            tc.verifyNotEqual(ids(1), ids(2));
            tc.verifyEqual(rng(), before, "an analysis drawing random numbers draws the same ones");
        end

        function openWindowNeverThrows(tc)
            tc.verifyWarning(@() histdb.openWindow(Parent = "not a window"), "histdb:Window");
        end

        function numbersThatAreNotFiniteAreToldApart(tc)
            P = struct();
            P.a = 1;
            P.finite = [0.1 2; 3 4];
            P.depth = [-Inf Inf];
            P.peak = [0 Inf];
            P.unset = NaN;
            P.m = [1 NaN; 3 4];
            P.deep = {struct("x", NaN), "text"};
            P.f = @sin;
            run = histdb.Run("histology_analysis/test_step", Parameters = P);
            run.output(tc.writeFile("p.txt", "p"));
            file = run.finish();
            rec = jsondecode(fileread(file));
            tc.verifyEqual(rec.parameters.a, 1, "a value beside one that cannot be written is kept");
            tc.verifyEqual(rec.parameters.finite, [0.1 2; 3 4]);
            tc.verifyTrue(isfield(rec.parameters.f, "not_recorded"));
            flat = regexprep(string(fileread(file)), "\s", "");
            tc.verifySubstring(flat, """depth"":[""-Inf"",""Inf""]");
            tc.verifySubstring(flat, """peak"":[0,""Inf""]");
            tc.verifySubstring(flat, """unset"":""NaN""");
            tc.verifySubstring(flat, """m"":[[1,""NaN""],[3,4]]");
            tc.verifySubstring(flat, """deep"":[{""x"":""NaN""},""text""]");
        end

        function theCodeVersionIsTheOneTheRunStartedWith(tc)
            % a repository of its own, whose histology_code_version is the one found first
            repo = string(fullfile(tc.Folder, "repo"));
            code = string(fullfile(repo, "histology_browser"));
            mkdir(code);
            copyfile(which("histology_code_version"), code);
            git = @(what) system(sprintf('git -C "%s" -c user.name=t -c user.email=t@example.org -c commit.gpgsign=false %s', repo, what));
            [status, ~] = git("init -q");
            tc.assumeEqual(status, 0, "No git on this machine.");
            [status, ~] = git("add -A");
            tc.assumeEqual(status, 0);
            [status, ~] = git("commit -q -m first");
            tc.assumeEqual(status, 0);
            addpath(code);
            tc.addTeardown(@() rmpath(code));
            tc.assertEqual(string(which("histology_code_version")), string(fullfile(code, "histology_code_version.m")));

            clean = histdb.Run("histology_analysis/test_step");
            tc.writeFile("repo/edited.m", "% changed while the first run was going");
            cached = histdb.Run("histology_analysis/test_step", CachedVersion = true);
            edited = histdb.Run("histology_analysis/test_step");
            versions = strings(1, 3);
            runs = {clean, cached, edited};
            for k = 1:3
                runs{k}.output(tc.writeFile("out" + k + "/o.txt", "o"));
                rec = jsondecode(fileread(runs{k}.finish()));
                versions(k) = string(rec.code_version);
            end
            tc.verifyMatches(versions(1), "^[0-9a-f]{7,}$", "the code as it was when the run started");
            tc.verifyEqual(versions(2), versions(1), "a cached answer, when the caller accepts one");
            tc.verifyEqual(versions(3), versions(1) + "-dirty", "git is asked again, though the last answer is seconds old");
        end

        function theEarliestRecordIsTheEarliestInstant(tc)
            % the clocks went back between the two runs: 01:30 at -04:00 is before 01:10 at -05:00
            made = tc.writeFile("s/v.csv", "same");
            ids = ["aaaaaaaa-0000-4000-8000-000000000001", "aaaaaaaa-0000-4000-8000-000000000002"];
            times = ["2026-11-01T01:30:00.000000-04:00", "2026-11-01T01:10:00.000000-05:00"];
            for k = 1:2
                run = histdb.Run("histology_analysis/test_step");
                run.output(made);
                file = run.finish();
                rec = jsondecode(fileread(file));
                rec.finished_at = char(times(k));
                rec.outputs.artifact_id = char(ids(k));
                rewrite(file, rec);
            end
            run = histdb.Run("histology_analysis/test_step");
            run.input(made);
            run.output(tc.writeFile("out/o.txt", "o"));
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(string(rec.inputs.artifact_id), ids(1));
        end

        function recordsAreReadAgainWhenTheyChange(tc)
            first = tc.writeFile("s/first.csv", "1");
            second = tc.writeFile("s/second.csv", "2");
            run1 = histdb.Run("histology_analysis/test_step");
            run1.output(first);
            file1 = run1.finish();

            going = histdb.Run("histology_analysis/test_step");
            going.input(first);                       % the folder's records are read here
            run2 = histdb.Run("histology_analysis/test_step");
            run2.output(second);
            rec2 = jsondecode(fileread(run2.finish()));   % a record written while the first run is going
            going.input(second);
            going.output(tc.writeFile("out/o.txt", "o"));
            rec = jsondecode(fileread(going.finish()));
            tc.verifyEqual(string(rec.inputs(2).artifact_id), string(rec2.outputs.artifact_id));

            rec1 = jsondecode(fileread(file1));
            rec1.outputs.artifact_id = '';            % the record no longer names the file
            rewrite(file1, rec1);
            later = histdb.Run("histology_analysis/test_step");
            later.input([first; second]);
            later.output(tc.writeFile("out/p.txt", "p"));
            rec = jsondecode(fileread(later.finish()));
            tc.verifyEqual(string(rec.inputs(1).artifact_id), "", "a record file that changed is read again");
            tc.verifyEqual(string(rec.inputs(2).artifact_id), string(rec2.outputs.artifact_id));
        end

        function aFailedRunNamesOnlyTheFilesItChanged(tc)
            untouched = tc.writeFile("out/a.txt", "a");
            changed = tc.writeFile("out/b.txt", "old");
            never = string(fullfile(tc.Folder, "out", "c.txt"));
            made = string(fullfile(tc.Folder, "out", "d.txt"));
            run = histdb.Run("histology_analysis/test_step");
            run.willWrite([untouched; changed; never; made]);
            run.output([untouched; changed; never; made]);
            tc.writeFile("out/b.txt", "new");
            tc.writeFile("out/d.txt", "d");
            rec = jsondecode(fileread(run.fail(MException("test:boom", "boom"))));
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifyEqual(string({rec.outputs.path}), [changed made]);
            tc.verifyEqual(string({rec.outputs.replaces_sha256}), [sha256Text("old"), ""]);
        end

        function aFailedRunThatWroteNothingMakesNoFolder(tc)
            out = string(fullfile(tc.Folder, "missing", "report.csv"));
            run = histdb.Run("histology_analysis/test_step");
            run.willWrite(out);
            run.output(out);
            file = run.fail(MException("test:boom", "boom"));
            tc.addTeardown(@() delete(file));
            tc.verifyTrue(startsWith(file, histdb.Run.fallbackFolder()));
            tc.verifyFalse(isfolder(fullfile(tc.Folder, "missing")));
            rec = jsondecode(fileread(file));
            tc.verifyEmpty(rec.outputs);
        end

        function aRemovedFileIsNamedWithTheRunThatMadeIt(tc)
            mark = tc.writeFile("s/m_surface.json", "{}");
            first = histdb.Run("histology_analysis/test_step");
            first.output(mark);
            rec1 = jsondecode(fileread(first.finish()));

            absent = string(fullfile(tc.Folder, "s", "never_there.json"));
            kept = tc.writeFile("s/m.roi", "r");
            run = histdb.Run("histology_analysis/test_step");
            run.willWrite([mark; absent; kept]);
            delete(mark);
            run.removed([mark; absent; kept]);
            run.output(kept);
            rec = jsondecode(fileread(run.finish()));
            tc.assertNumElements(rec.removed, 1, "not a file that was never there, nor one that still is");
            tc.verifyEqual(string(rec.removed.path), mark);
            tc.verifyEqual(string(rec.removed.sha256), sha256Text("{}"));
            tc.verifyEqual(string(rec.removed.artifact_id), string(rec1.outputs.artifact_id));
            tc.verifyEqual(string(rec.removed.run_id), first.RunId);
        end

        function aNoteIsKeptWithTheParameters(tc)
            run = histdb.Run("histology_analysis/test_step", Parameters = struct("a", 1));
            run.note("nCombined", 1);
            run.note("nCombined", 197);
            run.note("a", 2);
            run.note("files_not_combined", struct("path", {"x.csv", "y.csv"}, "message", {"bad", "worse"}));
            run.output(tc.writeFile("n.txt", "n"));
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(rec.parameters.nCombined, 197);
            tc.verifyEqual(rec.parameters.a, 1, "a setting of the run is never overwritten");
            tc.verifyEqual(rec.parameters.a_1, 2);
            tc.verifyEqual(string({rec.parameters.files_not_combined.path}), ["x.csv", "y.csv"]);
        end

        function anInputIsRecordedAsItWasWhenItWasRead(tc)
            src = tc.writeFile("s/full.mat", "old");
            other = tc.writeFile("s/other.mat", "other");
            run1 = histdb.Run("histology_analysis/test_step");
            run1.output(src);
            rec1 = jsondecode(fileread(run1.finish()));
            F = histdb.fingerprint([src; other; src; ""]);
            tc.verifyEqual(string({F.path}), [src other]);
            tc.verifyEqual(string({F.sha256}), [sha256Text("old"), sha256Text("other")]);
            tc.verifyEqual([F.bytes], [3 5]);

            run2 = histdb.Run("histology_analysis/test_step");   % the file is made again meanwhile
            run2.willWrite(src);
            tc.writeFile("s/full.mat", "new");
            run2.output(src);
            run2.finish();

            late = histdb.Run("histology_analysis/test_step");
            late.input([src; other], Snapshot = F);
            late.output(tc.writeFile("out/plot.pdf", "p"));
            rec = jsondecode(fileread(late.finish()));
            tc.verifyEqual(string({rec.inputs.sha256}), [sha256Text("old"), sha256Text("other")]);
            tc.verifyEqual(string(rec.inputs(1).artifact_id), string(rec1.outputs.artifact_id), ...
                "linked to the run whose bytes were read, not to the later one");
            tc.verifyEqual([rec.inputs.changed_since_read], [true false]);
        end

        function aFingerprintOfNothingIsHarmless(tc)
            tc.verifyEmpty(histdb.fingerprint());
            F = histdb.fingerprint(fullfile(tc.Folder, "no such file"));
            tc.verifyEqual(F.bytes, NaN);
            tc.verifyEqual(F.sha256, "");
            F = histdb.fingerprint(tc.writeFile("i.tif", "i"), Hash = false);
            tc.verifyEqual(F.bytes, 1);
            tc.verifyEqual(F.sha256, "");
        end

        function saveTrackedSaysWhatItReplaced(tc)
            file = fullfile(tc.Folder, "t.mat");
            histdb.saveTracked(file, "histology", table(1));
            rec1 = tc.onlyRecord(tc.Folder);
            old = sha256File(file);
            histdb.saveTracked(file, "histology", table((1:100)'));
            d = dir(fullfile(tc.Folder, ".provenance", "*.json"));
            tc.assertNumElements(d, 2);
            found = false;
            for k = 1:2
                rec = jsondecode(fileread(fullfile(d(k).folder, d(k).name)));
                if string(rec.run_id) == string(rec1.run_id); continue; end
                found = true;
                tc.verifyEqual(string(rec.outputs.replaces_sha256), old);
                tc.verifyEqual(string(rec.outputs.replaces_artifact_id), string(rec1.outputs.artifact_id));
            end
            tc.verifyTrue(found);
        end

        function saveTrackedUsesTheSnapshotTheTableCarries(tc)
            roi = tc.writeFile("s1/a_roi.roi", "as exported");
            T = table(roi, VariableNames = "RoiPath");
            T.Properties.UserData = struct("InputSnapshot", histdb.fingerprint(roi));
            tc.writeFile("s1/a_roi.roi", "edited since");
            histdb.saveTracked(fullfile(tc.Folder, "t.mat"), "histology", T);
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string(rec.inputs.sha256), sha256Text("as exported"));
            tc.verifyTrue(rec.inputs.changed_since_read);
        end

        function aTablesInputsAreTheFilesItWasExportedFrom(tc)
            [T, files] = tc.exportedRow("a");
            delete(files(2));                                    % the ROI is removed after the export
            tc.writeFile("a/a_roi_surface.json", "marked since");
            tc.writeFile("a/a_proj.tif", "a longer image");

            [p, kinds] = histdb.tableInputs(T);
            tc.verifyEqual(p, files);
            tc.verifyEqual(kinds, ["histology_section_files"; "histology_section_files"; "projection_image"]);

            file = histdb.saveTracked(fullfile(tc.Folder, "t.mat"), "histology", T);
            tc.verifyTrue(isequaln(load(file).histology, T), "the table saved is the one given");
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string({rec.inputs.path})', files, "the ROI that has gone is named, the new mark is not");
            tc.verifyEqual(string({rec.inputs.kind})', kinds);
            tc.verifyEqual([rec.inputs.changed_since_read], [false true true]);
            tc.verifyEqual(string({rec.inputs.sha256}), [sha256Text("values a"), sha256Text("roi a"), ""]);
        end

        function aSnapshotWithoutKindsStillTellsTheImages(tc)
            [T, files] = tc.exportedRow("a");
            T.Properties.UserData.InputSnapshot = rmfield(T.Properties.UserData.InputSnapshot, "kind");
            [p, kinds] = histdb.tableInputs(T);
            tc.verifyEqual(p, files);
            tc.verifyEqual(kinds, ["histology_section_files"; "histology_section_files"; "projection_image"]);
        end

        function aTableCutOrJoinedNamesTheFilesOfItsRows(tc)
            [A, filesA] = tc.exportedRow("a");
            [B, filesB] = tc.exportedRow("b");
            both = [A; B];                                       % keeps the snapshot of the first
            tc.verifyEqual(sort(histdb.tableInputs(both)), sort([filesA; filesB]));

            both.Properties.UserData = struct("InputSnapshot", ...
                [A.Properties.UserData.InputSnapshot, B.Properties.UserData.InputSnapshot]);
            tc.verifyEqual(histdb.tableInputs(both(2, :)), filesB, "not the files of the row taken out");
        end

        function aSucceededRunSaysWhichOfItsFilesAreNotThere(tc)
            made = tc.writeFile("out/a.txt", "a");
            missing = string(fullfile(tc.Folder, "out", "b.txt"));
            run = histdb.Run("histology_analysis/test_step");
            run.output(missing, Kind = "test_b");
            run.output(made, Kind = "test_a");
            tc.verifyWarning(@() run.finish(), "histdb:Provenance");
            rec = tc.onlyRecord(fullfile(tc.Folder, "out"));
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.assertNumElements(rec.outputs, 1);
            tc.verifyEqual(string(rec.outputs.path), made);
            tc.assertNumElements(rec.missing_outputs, 1);
            tc.verifyEqual(string(rec.missing_outputs.path), missing);
            tc.verifyEqual(string(rec.missing_outputs.kind), "test_b");

            run = histdb.Run("histology_analysis/test_step");
            run.output(made);
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEmpty(rec.missing_outputs);
        end

        function aSaveUnderANameWithNoExtensionNamesTheFileWritten(tc)
            written = string(fullfile(tc.Folder, "t.mat"));
            file = histdb.saveTracked(fullfile(tc.Folder, "t"), "histology", table(1));
            tc.verifyEqual(file, written);
            tc.verifyTrue(isfile(written));
            rec = tc.onlyRecord(tc.Folder);
            tc.verifyEqual(string(rec.outputs.path), written);
            tc.verifyEqual(string(rec.outputs.sha256), sha256File(written));

            [H, projectFile] = ecm_test_fixture(fullfile(tc.Folder, "project"));
            written = tc.writeFile("full/full.mat", "an earlier file");
            ecm_attach_project_info(H, projectFile, SaveTo = fullfile(tc.Folder, "full", "full"));
            rec = tc.onlyRecord(fullfile(tc.Folder, "full"));
            tc.verifyEqual(string(rec.outputs.path), written);
            tc.verifyEqual(string(rec.outputs.sha256), sha256File(written));
            tc.verifyEqual(string(rec.outputs.replaces_sha256), sha256Text("an earlier file"));
        end

        function aPathInTheHomeFolderIsMadeAbsolute(tc)
            made = tc.writeFile("h.txt", "abc");
            old = getenv("HOME");
            tc.addTeardown(@() setenv("HOME", old));
            setenv("HOME", char(tc.Folder));
            F = histdb.fingerprint("~/h.txt");
            if ispc
                tc.verifyEqual(string(F.path), string(fullfile(pwd, "~/h.txt")), "a name like any other on Windows");
            else
                tc.verifyEqual(string(F.path), made);
                tc.verifyEqual(F.bytes, 3);
            end
        end
    end
end


function rewrite(file, rec)
%REWRITE Put the decoded record REC back in its FILE, as a record edited by hand would be.
fid = fopen(file, "w");
fwrite(fid, unicode2native(jsonencode(rec, PrettyPrint = true), "UTF-8"));
fclose(fid);
end

function makeUnreadable(tc, file)
%MAKEUNREADABLE Keep FILE there but not readable until the test ends; the test is skipped where that cannot be done.
if isunix
    system(sprintf('chmod 000 "%s"', file));
    tc.addTeardown(@() system(sprintf('chmod 644 "%s"', file)));
else
    held = java.io.RandomAccessFile(char(file), 'rw');
    tc.addTeardown(@() held.close());
    channel = held.getChannel();
    channel.lock();
end
n = 0;
fid = fopen(file, "r");
if fid > 0
    n = numel(fread(fid, Inf, "*uint8"));
    fclose(fid);
end
tc.assumeEqual(n, 0, "this user reads the file all the same");
end


function h = sha256Text(text)
md = java.security.MessageDigest.getInstance("SHA-256");
md.update(uint8(char(text)));
h = string(lower(reshape(dec2hex(typecast(md.digest(), "uint8"), 2)', 1, [])));
end

function h = sha256File(file)
fid = fopen(file, "r");
assert(fid > 0, "Cannot open " + file);
data = fread(fid, Inf, "*uint8");
fclose(fid);
md = java.security.MessageDigest.getInstance("SHA-256");
md.update(data);
h = string(lower(reshape(dec2hex(typecast(md.digest(), "uint8"), 2)', 1, [])));
end
