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
            tc.verifyTrue(isfield(rec.parameters, "not_recorded"));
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
            home = string(getenv("HOME"));
            if ispc
                base = string(getenv("LOCALAPPDATA"));
            elseif ismac
                base = "";
                if home ~= ""; base = string(fullfile(home, "Library", "Application Support")); end
            else
                base = string(getenv("XDG_DATA_HOME"));
                if ~startsWith(base, "/")
                    base = "";
                    if home ~= ""; base = string(fullfile(home, ".local", "share")); end
                end
            end
            tc.assumeNotEqual(base, "", "this computer gives no folder for application data");
            tc.verifyEqual(histdb.Run.fallbackFolder(), ...
                string(fullfile(base, "histology_analysis", "provenance")), ...
                "a record with nowhere else to go is kept where it survives a restart");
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
    end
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
