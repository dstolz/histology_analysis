classdef CombineValuesTest < matlab.unittest.TestCase
    %COMBINEVALUESTEST combine_values_csv and the catalog's tracker join, on small files of its own.
    %
    %   See also COMBINE_VALUES_CSV, BUILD_HISTOLOGY_IMAGE_CATALOG, MATCH_TRACKER_ROW.

    properties (Constant)
        Stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1"
        Other = "SUBJ-ID-1174IHC_ECM26A260608S1_1B_R_WFA-PV_Z3_260616_2"
        NameFields = ["SubjectID", "SampleID", "SectionID", "Hemisphere", "Stain", ...
            "ZPlane", "DateCode", "ImageNumber", "Protocol", "Series"]
    end

    properties
        Root
        Isolated
    end

    methods (TestClassSetup)
        function prepareTheClass(tc)
            repo = fileparts(fileparts(mfilename("fullpath")));
            addpath(repo, fullfile(repo, "histology_browser"), fullfile(repo, "tests"));
            tc.Isolated = histdb.isolate();
            tc.addTeardown(@() tc.releaseIsolation());
        end
    end

    methods (TestMethodSetup)
        function makeTheFolder(tc)
            tc.Root = string(tempname);
            mkdir(tc.Root);
            folder = tc.Root;
            tc.addTeardown(@() BrowserTestCase.dropFolder(folder));
        end
    end

    methods (Access = private)
        function releaseIsolation(tc)
            tc.Isolated = [];
        end

        function f = values(tc, name, level)
            %VALUES A three-sample values file whose intensities are all LEVEL.
            f = string(fullfile(tc.Root, name));
            write_values_csv(f, [0; 1; 2], repmat(level, 3, 1));
        end

        function f = text(tc, name, lines)
            f = string(fullfile(tc.Root, name));
            writelines(lines(:), f);
        end
    end

    methods (Static, Access = private)
        function T = tracker(names, plates)
            names = names(:);
            plates = plates(:);
            n = numel(names);
            T = table(names, plates, "note " + (1:n)', "UID-" + (1:n)', "2026-12-0" + (1:n)', ...
                VariableNames = ["Image Filename", "Atlas Plate #", "Notes", "Row UID", "Last Updated"]);
        end
    end

    methods (Test)
        function combineAndCatalogReadTheSameFields(tc)
            tails = ["_mid_values", "_mid_ACx_values", "_proj_A-B_values"];
            labels = ["", "ACx", "A-B"];
            expected = ["SUBJ-ID-1174", "IHC_ECM26A260608S1", "1A", "L", "WFA-PV", ...
                "Z3", "260616", "1", "IHC_ECM26A", "1"];

            for k = 1:numel(tails)
                f = tc.values(tc.Stem + tails(k) + ".csv", 5);
                S = combine_values_csv(tc.Root);
                C = build_histology_image_catalog(tc.Root);
                delete(f);

                tc.assertEqual(height(S.combined), 3, "Not combined: " + tails(k));
                tc.verifyEqual(S.combined{1, tc.NameFields}, expected, "Combine misread " + tails(k));
                tc.verifyEqual(S.combined.ROI(1), labels(k));

                tc.assertEqual(height(C), 1, "Not one section: " + tails(k));
                tc.verifyEqual(C.Stem, tc.Stem);
                tc.verifyEqual(C{1, tc.NameFields}, expected, "The catalog misread " + tails(k));
            end
        end

        function aNameThatCannotBeReadIsAnError(tc)
            tc.values("notes_values.csv", 5);
            tc.values(tc.Stem + "_proj_values.csv", 7);

            S = combine_values_csv(tc.Root);

            tc.verifyEqual(S.files.Status(S.files.Filename == "notes_values.csv"), "error");
            tc.verifyEqual(S.diagnostics.Identifier, "combine_values_csv:InvalidFilename");
            tc.verifyEqual(S.combined.intensity, [7; 7; 7], "The other file was not combined");
        end

        function aFilenamePatternIsUsed(tc)
            tc.values("M12_s3_DAPI_proj_values.csv", 5);
            pattern = "^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?<Stain>[^_]+)$";

            tc.verifyEqual(combine_values_csv(tc.Root).summary.nFailed, 1);

            S = combine_values_csv(tc.Root, filenamePattern = pattern, ...
                metadataTable = tc.tracker("M12_s3_DAPI_proj.tif", "31"));
            tc.assertEqual(S.summary.nSucceeded, 1);
            tc.verifyEqual(S.combined{1, ["SubjectID", "SectionID", "Stain", "Hemisphere"]}, ...
                ["M12", "s3", "DAPI", ""]);
            tc.verifyEqual(S.combined.("Atlas Plate #")(1), "31");
        end

        function aCropAddsNoSection(tc)
            tc.text(tc.Stem + "_proj.tif", "image");
            tc.text(tc.Stem + "_proj_roiCropped.tif", "crop");
            tc.text(tc.Stem + "_proj_ACx_roiCropped.tif", "crop");

            C = build_histology_image_catalog(tc.Root);

            tc.assertEqual(height(C), 1, "A crop became a section of its own");
            tc.verifyTrue(endsWith(C.ProjPath, tc.Stem + "_proj.tif"));
            tc.verifyEqual(C.NVariants, 1);
        end

        function twoTrackerRowsForOneImageAreAmbiguous(tc)
            tc.text(tc.Stem + "_proj.tif", "image");
            tc.values(tc.Stem + "_proj_values.csv", 5);
            T = tc.tracker([tc.Stem + "_proj.tif", tc.Stem], ["28", "30"]);

            C = tc.verifyWarning(@() build_histology_image_catalog(tc.Root, metadataTable = T), ...
                "build_histology_image_catalog:AmbiguousTrackerMatch");

            tc.verifyEqual(C.TrackerMatch, "ambiguous");
            tc.verifyEqual([C.TrackerUid, C.Notes, C.AtlasPlateText, C.TrackerFilename, C.TrackerUpdated], ...
                ["", "", "", "", ""], "A row was chosen anyway");
            tc.verifyTrue(isnan(C.AtlasPlate));
            tc.verifyEqual(C.TrackerShare, 0);

            S = combine_values_csv(tc.Root, metadataTable = T);
            tc.verifyEqual(S.combined.intensity, [5; 5; 5], "The profile was dropped");
            tc.verifyTrue(all(ismissing(S.combined.("Atlas Plate #"))));
            tc.verifyEqual(S.diagnostics.Identifier, "combine_values_csv:MultipleMetadataMatches");
            tc.verifyEqual([S.summary.nAmbiguous, S.summary.nUntracked, S.summary.nFailed], [1, 0, 0]);
        end

        function aPrefixJoinsItsOwnRow(tc)
            tc.text(tc.Stem + "_proj.tif", "image");
            tc.text(replace(tc.Stem, "_260616_1", "_260616_9") + "_proj.tif", "image");
            tc.text(tc.Other + "_proj.tif", "image");

            % An unrelated row comes first, so taking the first row would show.
            T = tc.tracker(["SUBJ-ID-9_x", "SUBJ-ID-1174IHC_ECM26A260608S1_1A", tc.Other + "_proj.tif"], ...
                ["10", "28", "30"]);
            C = build_histology_image_catalog(tc.Root, metadataTable = T);

            tc.assertEqual(height(C), 3);
            onA = C.SectionID == "1A";
            tc.verifyEqual(C.TrackerMatch(onA), ["prefix"; "prefix"]);
            tc.verifyEqual(C.TrackerShare(onA), [2; 2]);
            tc.verifyEqual(C.AtlasPlate(onA), [28; 28]);
            tc.verifyEqual(C.TrackerUid(onA), ["UID-2"; "UID-2"]);
            tc.verifyEqual(C.TrackerFilename(onA), repmat("SUBJ-ID-1174IHC_ECM26A260608S1_1A", 2, 1));

            tc.verifyEqual(C.TrackerMatch(~onA), "exact");
            tc.verifyEqual(C.TrackerShare(~onA), 1);
            tc.verifyEqual(C.TrackerFilename(~onA), tc.Other + "_proj.tif");
            tc.verifyEqual(C.TrackerUpdated(~onA), "2026-12-03");
        end

        function theMatcherNamesEveryState(tc)
            stems = ["a_b"; "a_b_c"; "x"; "x"; ""];

            [index, state] = match_tracker_row(stems, "a_b_c");
            tc.verifyEqual(index, 2, "The exact row wins over the prefix");
            tc.verifyEqual(state, "exact");

            [index, state] = match_tracker_row(stems, "a_b_d");
            tc.verifyEqual(index, 1);
            tc.verifyEqual(state, "prefix");

            [index, state, candidates] = match_tracker_row(stems, "x");
            tc.verifyEmpty(index);
            tc.verifyEqual(state, "ambiguous");
            tc.verifyEqual(candidates, [3; 4]);

            [index, state] = match_tracker_row(stems, "a_bc");
            tc.verifyEmpty(index);
            tc.verifyEqual(state, "none", "A prefix must end at an underscore");
        end

        function anEmptyCatalogHasTheTrackerColumns(tc)
            C = build_histology_image_catalog(tc.Root);

            tc.verifyEqual(height(C), 0);
            tc.verifyTrue(all(ismember(["Stem", "TrackerMatch", "TrackerShare", "TrackerFilename", ...
                "TrackerUpdated", "AtlasPlateText"], string(C.Properties.VariableNames))));
        end

        function anUntrackedProfileIsKept(tc)
            tc.values(tc.Stem + "_proj_values.csv", 5);
            tc.values(tc.Other + "_proj_values.csv", 7);

            S = combine_values_csv(tc.Root, metadataTable = tc.tracker(tc.Stem, "28"));

            tc.assertEqual(height(S.combined), 6, "The untracked profile was dropped");
            untracked = S.combined.SectionID == "1B";
            tc.verifyEqual(S.combined.intensity(untracked), [7; 7; 7]);
            tc.verifyTrue(all(ismissing(S.combined.("Atlas Plate #")(untracked))));
            tc.verifyTrue(all(S.combined.("Atlas Plate #")(~untracked) == "28"));
            tc.verifyEqual(S.files.Status, ["ok"; "ok"]);
            tc.verifyEqual(S.diagnostics.Identifier, "combine_values_csv:NoMetadataMatch");
            tc.verifyEqual(S.diagnostics.Filename, tc.Other + "_proj_values.csv");
            tc.verifyEqual([S.summary.nSucceeded, S.summary.nUntracked, S.summary.nFailed], [2, 1, 0]);
        end

        function aNumericTrackerColumnIsMissingAsNaN(tc)
            tc.values(tc.Stem + "_proj_values.csv", 5);
            tc.values(tc.Other + "_proj_values.csv", 7);

            S = combine_values_csv(tc.Root, metadataTable = table(tc.Stem, 28, ...
                VariableNames = ["Image Filename", "Atlas Plate #"]));

            tc.assertEqual(height(S.combined), 6);
            onB = S.combined.SectionID == "1B";
            tc.verifyTrue(all(isnan(S.combined.("Atlas Plate #")(onB))));
            tc.verifyEqual(S.combined.("Atlas Plate #")(~onB), [28; 28; 28]);
        end

        function aCopyInTheSectionFolderIsCombinedOnce(tc)
            name = tc.Stem + "_proj_values.csv";
            beside = tc.values(name, 5);
            inside = tc.values(fullfile(tc.Stem, name), 9);

            S = combine_values_csv(tc.Root);

            tc.verifyEqual(S.combined.intensity, [9; 9; 9], "Not the copy in the section folder, once");
            tc.verifyEqual(S.files.Status(S.files.FilePath == beside), "duplicate");
            tc.verifyEqual(S.files.Status(S.files.FilePath == inside), "ok");
            tc.verifyEqual(S.summary.nDuplicate, 1);
            tc.verifyEqual(S.diagnostics.Identifier, "combine_values_csv:DuplicateFile");
            tc.verifySubstring(char(S.diagnostics.Message), 'DIFFER');

            tc.values(name, 9);
            S = combine_values_csv(tc.Root);
            tc.verifySubstring(char(S.diagnostics.Message), 'identical');
            tc.verifyEqual(height(S.combined), 3);
        end

        function combineAndCatalogChooseTheSameCopy(tc)
            dotted = replace(tc.Stem, "_Z3_", "_Z2.5_");

            % Files of one profile, then the one both must use.
            cases = { ...
                "dottedStem", [dotted + "_proj_values.csv", ...
                    fullfile(dotted, dotted + "_proj_values.csv")], 2; ...
                "twoSpellings", fullfile(tc.Stem, tc.Stem + ["_proj_A_values.csv", "_proj_values.csv"]), 2; ...
                "labelBeforeFolder", [fullfile(tc.Stem, tc.Stem + "_proj_A_values.csv"), ...
                    tc.Stem + "_proj_values.csv"], 2};

            for k = 1:size(cases, 1)
                root = fullfile(tc.Root, cases{k, 1});
                names = cases{k, 2};

                for iFile = 1:numel(names)
                    f = fullfile(root, names(iFile));

                    if ~isfolder(fileparts(f))
                        mkdir(fileparts(f));
                    end

                    write_values_csv(f, [0; 1; 2], repmat(10 * iFile, 3, 1));
                end

                S = combine_values_csv(root);
                C = build_histology_image_catalog(root);

                tc.assertEqual(height(C), 1, cases{k, 1});
                tc.verifyEqual(S.combined.intensity, repmat(10 * cases{k, 3}, 3, 1), ...
                    "Combine used the wrong copy: " + cases{k, 1});
                tc.verifyEqual(unique(S.combined.SourceFilePath), C.RoiValues{1}, ...
                    "The catalog lists another copy: " + cases{k, 1});
                tc.verifyEqual(S.summary.nDuplicate, 1);
            end
        end

        function aBadPreferredCopyGivesWayToTheNext(tc)
            name = tc.Stem + "_proj_values.csv";
            tc.values(name, 5);
            other = fullfile(tc.Root, "elsewhere");
            mkdir(other);
            tc.values(fullfile("elsewhere", name), 5);
            mkdir(fullfile(tc.Root, tc.Stem));

            contents = {"distance_pixel_index,intensity", ["a,b"; "1,2"]};
            statuses = ["empty", "error"];

            for k = 1:2
                bad = tc.text(fullfile(tc.Stem, name), contents{k});
                S = combine_values_csv(tc.Root);

                tc.verifyEqual(S.combined.intensity, [5; 5; 5], "The good copy was not combined once");
                tc.verifyEqual(S.files.Status(S.files.FilePath == bad), statuses(k));
                tc.verifyEqual(sort(S.files.Status(S.files.FilePath ~= bad)), ["duplicate"; "ok"]);

                used = S.diagnostics(S.diagnostics.Identifier == "combine_values_csv:OtherCopyUsed", :);
                tc.assertEqual(height(used), 1, "Nothing says that another copy was used");
                tc.verifyEqual(used.FilePath, S.files.FilePath(S.files.Status == "ok"));
                tc.verifyTrue(contains(used.Message, bad), used.Message);

                duplicate = S.files.Message(S.files.Status == "duplicate");
                tc.verifyTrue(contains(duplicate, "read from " + used.FilePath), duplicate);
            end

            % With no good copy there is nothing for one to be a duplicate of.
            tc.text(name, contents{1});
            tc.text(fullfile("elsewhere", name), contents{1});
            S = combine_values_csv(tc.Root);
            tc.verifyEqual([S.summary.nSucceeded, S.summary.nFailed, S.summary.nEmpty, ...
                S.summary.nDuplicate], [0, 1, 2, 0]);
        end

        function aTrackerEntryMayHaveAnyExtension(tc)
            dotted = replace(tc.Stem, "_Z3_260616_1", "_Z2.5_260616_1.2");
            tc.text(tc.Stem + "_proj.tif", "image");
            tc.text(dotted + "_proj.tif", "image");
            tc.values(tc.Stem + "_proj_values.csv", 5);

            for tail = ["_proj.jpg", ".nd2", ".", "_proj.tif", ".czi", ""]
                T = tc.tracker([tc.Stem, dotted] + tail, ["28", "30"]);
                C = build_histology_image_catalog(tc.Root, metadataTable = T);

                tc.assertEqual(height(C), 2);
                [~, rows] = ismember([tc.Stem; dotted], C.Stem);
                tc.verifyEqual(C.TrackerMatch(rows), ["exact"; "exact"], "Not joined with """ + tail + """");
                tc.verifyEqual(C.AtlasPlate(rows), [28; 30], "Wrong row with """ + tail + """");

                S = combine_values_csv(tc.Root, metadataTable = T);
                tc.verifyEqual(S.combined.("Atlas Plate #"), ["28"; "28"; "28"], ...
                    "Combine did not join with """ + tail + """");
            end
        end

        function twoRoisAndTwoRenditionsAreNotCopies(tc)
            tc.values(tc.Stem + "_proj_values.csv", 1);
            tc.values(tc.Stem + "_proj_B_values.csv", 2);
            tc.values(tc.Stem + "_mid_values.csv", 3);

            S = combine_values_csv(tc.Root);

            tc.verifyEqual(S.summary.nDuplicate, 0);
            tc.verifyEqual(sort(S.combined.intensity), [1; 1; 1; 2; 2; 2; 3; 3; 3]);
        end

        function anExtraColumnIsAnErrorForThatFileOnly(tc)
            tc.values(tc.Other + "_proj_values.csv", 7);
            bad = tc.text(tc.Stem + "_proj_values.csv", ...
                ["distance_pixel_index,intensity,extra"; "0,1,5"; "1,2,6"]);

            S = combine_values_csv(tc.Root);

            isBad = S.files.FilePath == bad;
            tc.verifyEqual(S.files.Status(isBad), "error");
            tc.verifySubstring(char(S.files.Message(isBad)), 'extra', "The header is not in the message");
            tc.verifyEqual(S.combined.intensity, [7; 7; 7], "The other file was not combined");
        end

        function aFileWithoutSamplesIsEmpty(tc)
            tc.text(tc.Stem + "_proj_values.csv", "distance_pixel_index,intensity");
            tc.values(tc.Other + "_proj_values.csv", 7);

            S = combine_values_csv(tc.Root);

            tc.verifyEqual(S.files.Status(startsWith(S.files.Filename, tc.Stem)), "empty");
            tc.verifyEqual([S.summary.nEmpty, S.summary.nFailed, S.summary.nSucceeded], [1, 0, 1]);
            tc.verifyEqual(height(S.combined), 3);
        end

        function aTrackerCsvIsReadAsTyped(tc)
            third = replace(tc.Other, "_260616_2", "_260616_3");
            tc.text(tc.Stem + "_proj.tif", "image");
            tc.text(tc.Other + "_proj.tif", "image");
            tc.text(third + "_proj.tif", "image");
            tc.values(tc.Stem + "_proj_values.csv", 5);
            csv = tc.text("tracker.csv", [ ...
                "Sections; the Image Filename column is the key,,,,"; ...
                ",,,,"; ...
                "Slide #,Image Date,Image Filename,Atlas Plate #,Notes"; ...
                "01,2026-06-16," + tc.Stem + "_proj.tif,28,""left, ACx"""; ...
                "12b,6/7/26," + tc.Other + "_proj.tif,""20,21"","; ...
                "3,2026-06-18," + third + "_proj.tif,30.5,"]);

            S = combine_values_csv(tc.Root, metadataCSV = csv);
            T = S.metadata.table;

            tc.assertEqual(string(T.Properties.VariableNames), ...
                ["Slide #", "Image Date", "Image Filename", "Atlas Plate #", "Notes"]);
            tc.verifyEqual(T.("Slide #"), ["01"; "12b"; "3"]);
            tc.verifyEqual(T.("Image Date"), ["2026-06-16"; "6/7/26"; "2026-06-18"]);
            tc.verifyEqual(T.("Atlas Plate #"), ["28"; "20,21"; "30.5"]);
            tc.verifyEqual(T.Notes, ["left, ACx"; ""; ""]);
            tc.verifyEqual(S.combined.("Slide #"), ["01"; "01"; "01"]);

            C = build_histology_image_catalog(tc.Root, metadataTable = T);
            tc.assertEqual(height(C), 3);
            [~, order] = ismember([tc.Stem; tc.Other; third], C.Stem);
            tc.verifyEqual(C.Slide(order), ["01"; "12b"; "3"]);
            tc.verifyEqual(C.ImageDate(order), ["2026-06-16"; "6/7/26"; "2026-06-18"]);
            tc.verifyEqual(C.AtlasPlate(order), [28; NaN; 30.5], """20,21"" is not a plate number");
            tc.verifyEqual(C.AtlasPlateText(order), ["28"; "20,21"; "30.5"]);
        end

        function aTrackerCsvWithoutTheKeyColumnIsRefused(tc)
            tc.values(tc.Stem + "_proj_values.csv", 5);
            csv = tc.text("tracker.csv", ["Notes,Slide #"; "see Image Filename,3"]);

            tc.verifyError(@() combine_values_csv(tc.Root, metadataCSV = csv), ...
                "combine_values_csv:MissingImageFilenameColumn");
        end

        function theFileWrittenHasBlanksForMissing(tc)
            tc.values(tc.Stem + "_proj_values.csv", 5);
            out = string(fullfile(tc.Root, "out", "combined.csv"));
            mkdir(fileparts(out));

            combine_values_csv(tc.Root, outCSV = out, metadataTable = tc.tracker("SUBJ-ID-9_x", "28"));

            lines = readlines(out);
            tc.verifyTrue(contains(lines(1), "Atlas Plate #"));
            tc.verifyFalse(any(contains(lines, "missing")), "A missing value was written as a word");
            tc.verifyTrue(endsWith(lines(2), ",,,,"), "The tracker columns are not blank");
        end
    end
end
