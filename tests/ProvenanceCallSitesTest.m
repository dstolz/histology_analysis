classdef ProvenanceCallSitesTest < matlab.unittest.TestCase
    %PROVENANCECALLSITESTEST What the analyses say in their provenance records when something goes wrong.
    %
    %   A run that fails names the files it changed and no others, a combine
    %   says which files it left out, a surface mark of an earlier line is not
    %   used, and a prepared analysis keeps what its source files were. A write
    %   is made to fail by a folder standing where the file must go.
    %
    %   Every test runs with HISTDB_NO_CLIENT=1, as on a computer without the
    %   lab database client.

    properties
        Folder string
        OldNoClient string
    end

    properties (Constant)
        Stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1"
        % The line drawn on every step image: 100 px long, starting off the tissue.
        Line = struct("x1", 11, "y1", 50, "x2", 111, "y2", 50, "strokeWidth", 5)
        % The step is between columns 39 and 40, 28 and 29 px along the line. The
        % three-sample average passes half its height midway between them.
        SurfacePx = 28.5
    end

    methods (TestClassSetup)
        function addCode(~)
            repo = fileparts(fileparts(mfilename("fullpath")));
            addpath(repo, fullfile(repo, "histology_browser"), ...
                fullfile(repo, "histology_browser", "tests"), ...
                fullfile(repo, "ECM_Analysis"), fullfile(repo, "tests"));
        end
    end

    methods (TestMethodSetup)
        function withoutClient(tc)
            fallback = histdb_test_fallback();   % a run that changed no file writes its record there
            tc.addTeardown(@() delete(fallback));
            tc.Folder = string(tempname);
            mkdir(tc.Folder);
            tc.OldNoClient = string(getenv("HISTDB_NO_CLIENT"));
            setenv("HISTDB_NO_CLIENT", "1");
            histdb.available(Refresh = true);
            tc.addTeardown(@() tc.restore());
        end
    end

    methods (Test)
        function aCropThatCannotBeWrittenNamesNoFile(tc)
            [imagePath, roiPath] = tc.stepSection(tc.Folder);
            inTheWay = fullfile(tc.Folder, tc.Stem + "_proj_roiCropped.tif");
            mkdir(inTheWay);

            tc.verifyError(@() crop_roi_image(imagePath, roiPath), "crop_roi_image:cannotWrite");

            rec = tc.onlyRecord(histdb.Run.fallbackFolder());
            tc.verifyEqual(string(rec.pipeline_name), "histology_analysis/crop_roi_image");
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifyEmpty(rec.outputs, "nothing was written");
            tc.verifyFalse(isfolder(fullfile(tc.Folder, ".provenance")), "no record beside a crop that is not there");
            left = string({dir(inTheWay).name});
            tc.verifyEmpty(setdiff(left, [".", ".."]), "the crop was put inside the folder");
        end

        function aCropDoesNotUseTheMarkOfAnEarlierLine(tc)
            [imagePath, roiPath] = tc.stepSection(tc.Folder);
            markPath = tc.markOfAnotherLine(roiPath, "manual");

            C = tc.verifyWarning(@() crop_roi_image(imagePath, roiPath), "crop_roi_image:staleSurfaceMark");

            tc.verifyEqual(C.surfacePoint, [NaN NaN]);
            rec = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            tc.verifyEqual(string({rec.inputs.kind}), ["section_image", "roi"], "the crop was not made from the mark");
            tc.verifyEqual(string(rec.parameters.surface_mark_not_used.path), markPath);
            tc.verifySubstring(string(rec.parameters.surface_mark_not_used.message), "earlier line");
        end

        function aCombineSaysWhatItLeftOut(tc)
            data = fullfile(tc.Folder, "data");
            mkdir(data);
            good = fullfile(data, tc.Stem + "_values.csv");
            write_values_csv(good, (0:9)', (1:10)');
            write_values_csv(tc.sectionFile(data, 2), (0:9)', (1:10)');
            bad = tc.sectionFile(data, 3);
            writelines(["a,b"; "1,2"], bad);
            writelines("distance_pixel_index,intensity", tc.sectionFile(data, 4));
            out = fullfile(tc.Folder, "combined.csv");

            S = combine_values_csv(data, outCSV = out);

            tc.assertEqual(S.files.Status(S.files.FilePath == bad), "error");
            rec = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.verifyNumElements(rec.inputs, 2);
            P = rec.parameters;
            tc.assertNumElements(P.files_not_combined, 1);
            tc.verifyEqual(string(P.files_not_combined.path), bad);
            tc.verifyEqual(string(P.files_not_combined.message), S.files.Message(S.files.FilePath == bad));
            tc.verifyEqual([P.nDiscovered, P.nCombined, P.nFailed, P.nEmpty, P.nDuplicate, ...
                P.nUntracked, P.nAmbiguous, P.nCancelled], [4 2 1 1 0 0 0 0]);
            tc.verifyTrue(P.continueOnError, "the settings are still there");
        end

        function aBatchWithoutItsReportNamesTheMarksItWrote(tc)
            [root, roiPaths] = tc.stepDataset();
            report = fullfile(tc.Folder, "report.csv");
            mkdir(report);

            tc.verifyError(@() quietly(@() batch_detect_brain_surface(root, OutputCsv = report)), ...
                tc.writeErrorAt(report));

            files = strings(0, 1);
            for k = 1:numel(roiPaths)
                tc.verifyTrue(isfile(surface_mark_path(roiPaths(k))), "the mark of " + roiPaths(k));
                d = dir(fullfile(fileparts(roiPaths(k)), ".provenance", "*.json"));
                for iFile = 1:numel(d)
                    files(end + 1, 1) = fullfile(string(d(iFile).folder), d(iFile).name); %#ok<AGROW>
                end
            end
            tc.assertNumElements(files, 1, "one record, beside one of the marks");
            rec = jsondecode(fileread(files));
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifyNotEmpty(rec.error);
            tc.verifyEqual(unique(string({rec.outputs.kind})), "surface_mark", "the report is not named");
            tc.verifyEqual(sort(namesOf(string({rec.outputs.path}))), ...
                sort(namesOf(regexprep(roiPaths, "\.roi$", "_surface.json"))));
            tc.verifyNumElements(rec.inputs, 2 * numel(roiPaths), "each ROI and its image");
        end

        function aBatchNamesItsReportAndMarks(tc)
            [root, roiPaths] = tc.stepDataset();
            report = fullfile(tc.Folder, "report.csv");

            quietly(@() batch_detect_brain_surface(root, OutputCsv = report));
            first = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            tc.verifyEqual(string(first.status), "succeeded");
            tc.verifyEqual(string({first.outputs.kind}), ...
                ["surface_detection_report", repmat("surface_mark", 1, numel(roiPaths))]);
            delete(fullfile(tc.Folder, ".provenance", "*.json"));

            writelines("another report", report);
            quietly(@() batch_detect_brain_surface(root, OutputCsv = report, Overwrite = "none"));
            second = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            tc.assertNumElements(second.outputs, 1, "every mark was kept");
            tc.verifyEqual(strlength(string(second.outputs.replaces_sha256)), 64, "what the report replaced");
            isMark = string({second.inputs.kind}) == "surface_mark";
            tc.verifyEqual(sort(namesOf(string({second.inputs(isMark).path}))), ...
                sort(namesOf(regexprep(roiPaths, "\.roi$", "_surface.json"))), "the report's distances are the marks'");
        end

        function aBatchNamesWhatItReadAsItWasThen(tc)
            root = tc.stepDataset();
            first = containers.Map("KeyType", "char", "ValueType", "any");
            report = fullfile(tc.Folder, "report");

            quietly(@() batch_detect_brain_surface(root, OutputCsv = report, ...
                ProgressFcn = @(k, ~, roiPath) tc.changeTheFirst(first, k, roiPath)));

            tc.assertTrue(isKey(first, 'was'), "the first ROI was changed while the second was next");
            was = first('was');
            rec = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            tc.verifyEqual(string(rec.status), "succeeded");
            tc.verifyEqual(string(rec.outputs(1).path), report + ".txt", "the name writetable gives it");
            tc.verifyTrue(isfile(report + ".txt"));
            tc.verifyEmpty(rec.missing_outputs);
            paths = string({rec.inputs.path});
            for k = 1:2
                f = rec.inputs(paths == was(k).path);
                tc.assertNumElements(f, 1);
                tc.verifyEqual(string(f.sha256), was(k).sha256);
                tc.verifyEqual(f.bytes, was(k).bytes);
                tc.verifyTrue(f.changed_since_read);
            end
            tc.verifyEqual(nnz([rec.inputs.changed_since_read]), 2, "no other file changed");
        end

        function aBatchThatIsStoppedNamesTheMarksItWrote(tc)
            [root, roiPaths] = tc.stepDataset();
            tc.assertGreaterThan(numel(roiPaths), 2);
            seen = containers.Map("KeyType", "double", "ValueType", "any");

            tc.verifyError(@() quietly(@() batch_detect_brain_surface(root, ...
                OutputCsv = fullfile(tc.Folder, "report.csv"), ...
                ProgressFcn = @(k, ~, roiPath) stopAtTheThird(seen, k, roiPath))), "test:stop");

            d = dir(fullfile(root, "**", ".provenance", "*.json"));
            tc.assertNumElements(d, 1, "one record, beside the first mark written");
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifySubstring(string(rec.error), "2 of " + numel(roiPaths));
            done = [string(seen(1)); string(seen(2))];
            tc.verifyEqual(sort(string({rec.outputs.path}))', ...
                sort(regexprep(done, "\.roi$", "_surface.json")), "the two marks written, and no other file");
            tc.verifyEqual(sort(string({rec.inputs.path}))', ...
                sort([done; replace(done, "_proj_roi.roi", "_proj.tif")]));
            tc.verifyFalse(isfolder(fullfile(tc.Folder, ".provenance")));
        end

        function aMarkLeftHalfWrittenIsOnTheRecord(tc)
            [root, roiPaths] = tc.stepDataset();
            shadow = fullfile(tc.Folder, "shadow");
            mkdir(shadow);
            writelines(["function write_surface_mark(markPath, ~)"; ...
                "writelines(""{ half"", markPath);"; ...
                "error(""test:full"", ""No space left"");"; "end"], fullfile(shadow, "write_surface_mark.m"));
            addpath(shadow);
            tc.addTeardown(@() rmpath(shadow));
            tc.assertEqual(string(which("write_surface_mark")), string(fullfile(shadow, "write_surface_mark.m")));

            T = quietly(@() batch_detect_brain_surface(root, OutputCsv = fullfile(tc.Folder, "report.csv")));

            tc.verifyEqual(unique(T.Action), "skipped");
            rec = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            n = numel(roiPaths);
            tc.verifyEqual(string({rec.outputs.kind}), ["surface_detection_report", repmat("surface_mark", 1, n)]);
            tc.assertNumElements(rec.parameters.marks_not_written_whole, n);
            tc.verifySubstring(string(rec.parameters.marks_not_written_whole(1).message), "No space left");
            tc.verifyNumElements(rec.inputs, 2 * n, "each ROI and its image");
        end

        function aCombineNamesWhatItReadAsItWasThen(tc)
            data = fullfile(tc.Folder, "data");
            mkdir(data);
            values = [string(fullfile(data, tc.Stem + "_values.csv")); string(tc.sectionFile(data, 2))];
            write_values_csv(values(1), (0:9)', (1:10)');
            write_values_csv(values(2), (0:9)', (1:10)');
            tracker = string(fullfile(tc.Folder, "tracker.csv"));
            writelines(["Image Filename,Slide"; tc.Stem + "_proj.tif,03"], tracker);
            was = histdb.fingerprint([values; tracker]);
            changed = containers.Map("KeyType", "char", "ValueType", "any");

            S = combine_values_csv(data, outCSV = fullfile(tc.Folder, "combined"), metadataCSV = tracker, ...
                progressFcn = @(k, ~, filePath) changeWhatWasRead(changed, k, filePath, tracker));

            tc.assertEqual(S.summary.nSucceeded, 2);
            tc.verifyFalse(any(S.combined.intensity > 10), "the first file was read before it changed");
            rec = tc.onlyRecord(fullfile(tc.Folder, ".provenance"));
            tc.verifyEqual(string(rec.outputs.path), fullfile(tc.Folder, "combined.txt"), "the name writetable gives it");
            tc.verifyTrue(isfile(rec.outputs.path));
            paths = string({rec.inputs.path});
            tc.verifyEqual(sort(paths), sort(string({was.path})));
            for k = 1:3
                f = rec.inputs(paths == was(k).path);
                tc.verifyEqual(string(f.sha256), was(k).sha256);
                tc.verifyEqual(f.changed_since_read, ismember(was(k).path, [string(changed('path')), tracker]));
            end
        end

        function aStaleManualMarkIsReportedAndLeftAlone(tc)
            [root, roiPaths] = tc.stepDataset();
            markPath = tc.markOfAnotherLine(roiPaths(1), "manual");
            before = fileread(markPath);

            for policy = ["auto", "none"]
                T = quietly(@() batch_detect_brain_surface(root, OutputCsv = "", Overwrite = policy));
                r = rowOf(T, roiPaths(1));
                tc.verifyEqual(r.Action, "kept", policy);
                tc.verifyTrue(r.PreviousIsStale, policy);
                tc.verifySubstring(r.Reason, "stale manual mark");
                tc.verifyEqual(r.PreviousSource, "manual");
                tc.verifyEqual(r.PreviousOffsetPx, 10);
                tc.verifyEqual([r.OffsetPx, r.FromTopPx, r.FromTop, r.FromTopPercent], NaN(1, 4), ...
                    "the old offset is not a place on this line");
                tc.verifyEqual(fileread(markPath), before, "the file is as the person left it");
                tc.verifyEqual(nnz(T.PreviousIsStale), 1, "the other marks are not stale");
            end

            T = quietly(@() batch_detect_brain_surface(root, OutputCsv = "", Overwrite = "all"));
            r = rowOf(T, roiPaths(1));
            tc.verifyEqual(r.Action, "written", "asked for");
            tc.verifyTrue(r.PreviousIsStale);
            tc.verifyEqual(r.OffsetPx, tc.SurfacePx, AbsTol = 1e-6);
            M = read_surface_mark(markPath, roi = tc.Line);
            tc.verifyTrue(M.isValid, "a mark of the line as it is");
            tc.verifyEqual(M.offset, tc.SurfacePx, AbsTol = 1e-6);
        end

        function aStaleDetectedMarkIsDetectedAgain(tc)
            [root, roiPaths] = tc.stepDataset();
            markPath = tc.markOfAnotherLine(roiPaths(1), "auto");

            T = quietly(@() batch_detect_brain_surface(root, OutputCsv = ""));

            r = rowOf(T, roiPaths(1));
            tc.verifyEqual(r.Action, "written");
            tc.verifyTrue(r.PreviousIsStale);
            tc.verifyEqual(read_surface_mark(markPath, roi = tc.Line).offset, tc.SurfacePx, AbsTol = 1e-6);
        end

        function aDryRunSaysWhatItWrites(tc)
            [root, roiPaths] = tc.stepDataset();
            report = fullfile(tc.Folder, "preview.csv");

            [~, printed] = quietly(@() batch_detect_brain_surface(root, DryRun = true, OutputCsv = report));
            tc.verifySubstring(printed, "no surface mark will be written");
            tc.verifySubstring(printed, "results table will be, to " + report);
            tc.verifyTrue(isfile(report));

            [~, printed] = quietly(@() batch_detect_brain_surface(root, DryRun = true, OutputCsv = ""));
            tc.verifySubstring(printed, "nothing will be written");

            for k = 1:numel(roiPaths)
                tc.verifyFalse(isfile(surface_mark_path(roiPaths(k))));
            end
            tc.verifyFalse(isfolder(fullfile(tc.Folder, ".provenance")), "a preview is not recorded");
        end

        function anExportThatFailsNamesOnlyTheFileItChanged(tc)
            histology = ecm_test_fixture(tc.Folder);
            mat = fullfile(tc.Folder, "sections.mat");
            save(mat, "histology");
            out = fullfile(tc.Folder, "R");
            sections = fullfile(out, "sections - sections.csv");
            inTheWay = fullfile(out, "sections - profiles.csv");
            mkdir(inTheWay);
            cannotWrite = tc.writeErrorAt(inTheWay);

            tc.verifyError(@() quietly(@() ecm_export_for_r(mat, out)), cannotWrite);
            rec = tc.onlyRecord(fullfile(out, ".provenance"));
            tc.verifyEqual(string(rec.status), "failed");
            tc.assertNumElements(rec.outputs, 1);
            tc.verifyEqual(string(rec.outputs.path), sections);

            % The same table again: the sections CSV comes out as it was.
            tc.verifyError(@() quietly(@() ecm_export_for_r(mat, out)), cannotWrite);
            rec = tc.onlyRecord(histdb.Run.fallbackFolder());
            tc.verifyEqual(string(rec.status), "failed");
            tc.verifyEmpty(rec.outputs, "no file has other bytes than before");
        end

        function aPreparedAnalysisKeepsWhatItsSourceWas(tc)
            histology = ecm_test_fixture(tc.Folder);
            source = fullfile(tc.Folder, "full.mat");
            writelines("as it was", source);
            was = histdb.fingerprint(source);
            bytes = dir(source).bytes;

            A = ecm_prepare_analysis_data(histology, fileVar = "ImagePath", verbose = false, sourceFiles = source);
            writelines("rewritten while the analysis is open", source);

            kept = A.options.sourceSnapshots;
            tc.assertNumElements(kept, 1);
            tc.verifyEqual(kept.path, source);
            tc.verifyEqual(kept.bytes, bytes);
            tc.verifyMatches(kept.sha256, "^[0-9a-f]{64}$");
            tc.verifyEqual(kept.sha256, was.sha256);
            tc.verifyNotEqual(histdb.fingerprint(source).sha256, kept.sha256);

            run = histdb.Run("histology_analysis/test_step");
            run.input(source, Snapshot = kept);
            made = fullfile(tc.Folder, "plot.txt");
            writelines("plot", made);
            run.output(made);
            rec = jsondecode(fileread(run.finish()));
            tc.verifyEqual(string(rec.inputs.sha256), was.sha256, "an export made later names the file that was read");
            tc.verifyTrue(rec.inputs.changed_since_read);

            B = ecm_prepare_analysis_data(histology, fileVar = "ImagePath", verbose = false);
            tc.verifyEmpty(B.options.sourceSnapshots);
            tc.verifyTrue(isequaln(A.aligned, B.aligned) && isequaln(A.peaks, B.peaks) ...
                && isequaln(A.grouped, B.grouped), "the results do not depend on it");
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

        function f = sectionFile(tc, folder, imageNumber)
            %SECTIONFILE The values file of another image of the same series.
            f = fullfile(folder, regexprep(tc.Stem, "_1$", "_" + imageNumber) + "_values.csv");
        end

        function [imagePath, roiPath] = stepSection(tc, folder)
            %STEPSECTION One section: a step image and the line drawn across its edge.
            imagePath = fullfile(folder, tc.Stem + "_proj.tif");
            roiPath = fullfile(folder, tc.Stem + "_proj_roi.roi");
            writeStep(imagePath);
            write_imagej_roi(roiPath, tc.Line);
        end

        function [root, roiPaths] = stepDataset(tc)
            %STEPDATASET The synthetic dataset with a surface that can be computed by hand under every line.
            root = make_test_dataset(fullfile(tc.Folder, "data"));
            d = dir(fullfile(root, "**", "*_proj_roi.roi"));
            tc.assertGreaterThan(numel(d), 1);
            roiPaths = reshape(string(fullfile({d.folder}, {d.name})), [], 1);
            for k = 1:numel(roiPaths)
                writeStep(replace(roiPaths(k), "_proj_roi.roi", "_proj.tif"));
                write_imagej_roi(roiPaths(k), tc.Line);
            end
        end

        function markPath = markOfAnotherLine(tc, roiPath, source)
            %MARKOFANOTHERLINE Leave a mark at 10 px made when the line's far end was 30 px lower.
            markPath = string(surface_mark_path(roiPath));
            mark = tc.Line;
            mark.y2 = mark.y2 + 30;
            mark.surface = 10;
            mark.surfaceSource = source;
            write_surface_mark(markPath, mark);
        end

        function id = writeErrorAt(tc, folder)
            %WRITEERRORAT The identifier writetable raises for a file it cannot write because a folder has its name.
            id = "";
            try
                writetable(table(1), folder);
            catch ME
                id = string(ME.identifier);
            end
            tc.assertNotEqual(id, "", "writetable raised no error to know it by");
        end

        function changeTheFirst(tc, first, k, roiPath)
            %CHANGETHEFIRST When the second ROI is next, rewrite the first one's files; FIRST keeps what they were.
            if k == 1
                first('path') = roiPath;
            elseif k == 2
                roi = string(first('path'));
                image = replace(roi, "_proj_roi.roi", "_proj.tif");
                first('was') = [histdb.fingerprint(roi), histdb.fingerprint(image, Hash = false)];
                moved = tc.Line;
                moved.y1 = 40;
                moved.y2 = 40;
                write_imagej_roi(roi, moved);
                fid = fopen(image, "a");
                fwrite(fid, zeros(1, 16, "uint8"));
                fclose(fid);
            end
        end

        function rec = onlyRecord(tc, folder)
            d = dir(fullfile(folder, "*.json"));
            tc.assertNumElements(d, 1, "Expected one provenance record in " + folder);
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
        end
    end
end


function stopAtTheThird(seen, k, roiPath)
%STOPATTHETHIRD Keep each ROI's path in SEEN, and stop the batch before the third.
if k == 3
    error("test:stop", "stopped by the test");
end
seen(k) = roiPath;
end

function changeWhatWasRead(changed, k, filePath, tracker)
%CHANGEWHATWASREAD When the second values file is next, rewrite the first and the tracker.
if k == 1
    changed('path') = filePath;
elseif k == 2
    write_values_csv(changed('path'), (0:9)', (101:110)');
    writelines("Image Filename,Slide", tracker);
end
end

function writeStep(imagePath)
%WRITESTEP A calibrated 96 x 128 image, 0 up to column 39 and 20000 from column 40.
img = zeros(96, 128, "uint16");
img(:, 40:end) = 20000;
imwrite(img, imagePath, "tif", Compression = "none", Resolution = 1 / 2, ...
    Description = sprintf("ImageJ=1.54f\nimages=1\nunit=um\n"));
end

function [out, printed] = quietly(fcn) %#ok<INUSD> called in evalc
%QUIETLY Call FCN for its output, keeping what it prints out of the test log.
out = [];
printed = string(evalc("out = fcn();"));
end

function names = namesOf(paths)
%NAMESOF The file names of PATHS, as a column.
[~, names, ext] = fileparts(reshape(paths, [], 1));
names = names + ext;
end

function r = rowOf(T, roiPath)
%ROWOF The one row of the batch's table for a ROI file.
r = T(namesOf(T.RoiPath) == namesOf(roiPath), :);
assert(height(r) == 1, "Expected one row for " + roiPath);
end
