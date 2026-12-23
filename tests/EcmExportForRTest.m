classdef EcmExportForRTest < matlab.unittest.TestCase
    %ECMEXPORTFORRTEST ecm_export_for_r: the nested sections table flattened to two CSVs.

    properties
        Folder string
        MatFile string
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
            testCase.MatFile = fullfile(testCase.Folder, "full.mat");
            testCase.Histology = ecm_attach_project_info(H, projectFile, SaveTo = testCase.MatFile);
            testCase.addTeardown(@() rmdir(testCase.Folder, "s"));
        end
    end

    methods (Test)
        function writesSectionsAndLongProfiles(testCase)
            out = testCase.Folder + filesep + "R";
            files = evalcQuiet(@() ecm_export_for_r(testCase.MatFile, out));
            testCase.verifyTrue(isfile(files.sections));
            testCase.verifyTrue(isfile(files.profiles));

            sections = readtable(files.sections, TextType = "string");
            profiles = readtable(files.profiles, TextType = "string");
            testCase.verifyEqual(height(sections), height(testCase.Histology));

            nSamples = sum(cellfun(@height, testCase.Histology.Profile));
            testCase.verifyEqual(height(profiles), nSamples);
            testCase.verifyTrue(all(ismember(["SampleIndex", "Distance", "Intensity", "SurfaceDistance"], ...
                string(profiles.Properties.VariableNames))));
        end

        function unmarkedSectionsHaveNoSurfaceDistance(testCase)
            files = evalcQuiet(@() ecm_export_for_r(testCase.MatFile, testCase.Folder));
            sections = readtable(files.sections, TextType = "string");
            marked = isfinite(testCase.Histology.SurfaceOffset);
            testCase.verifyTrue(all(isfinite(sections.SurfaceDistance(marked))));
            testCase.verifyTrue(all(isnan(sections.SurfaceDistance(~marked))));
        end

        function refusesATableWithoutSurfaceMarks(testCase)
            H = removevars(testCase.Histology, "SurfaceOffset");
            bad = fullfile(testCase.Folder, "nomarks.mat");
            histology = H; %#ok<NASGU> saved under the name the export reads
            save(bad, "histology");
            testCase.verifyError(@() ecm_export_for_r(bad, testCase.Folder), "ecm_export_for_r:noSurfaceMark");
        end

        function surfaceDistanceIsTheMarkOnTheProfile(testCase)
            % The fixture's line and profile both span 998, so a mark at 100
            % along the line is at 100 on the profile.
            files = evalcQuiet(@() ecm_export_for_r(testCase.MatFile, testCase.Folder));
            sections = readtable(files.sections, TextType = "string");
            marked = isfinite(testCase.Histology.SurfaceOffset);
            testCase.assertEqual(nnz(marked), 11);
            testCase.verifyEqual(sections.SurfaceDistance(marked), repmat(100, 11, 1), AbsTol = 1e-9);
        end

        function everyProfileRowIsItsSectionsSample(testCase)
            files = evalcQuiet(@() ecm_export_for_r(testCase.MatFile, testCase.Folder));
            sections = readtable(files.sections, TextType = "string");
            profiles = readtable(files.profiles, TextType = "string");
            H = testCase.Histology;

            testCase.verifyEqual(string(sections.Properties.VariableNames{end}), "SectionRow");
            testCase.verifyEqual(string(profiles.Properties.VariableNames{end}), "SectionRow");
            testCase.verifyEqual(sections.SectionRow, (1:height(H))');
            testCase.verifyEqual(sections.ImagePath, H.ImagePath);

            for i = 1:height(H)
                rows = profiles(profiles.SectionRow == i, :);
                testCase.assertEqual(height(rows), height(H.Profile{i}), "samples of section " + i);
                testCase.verifyEqual(unique(rows.ImagePath), H.ImagePath(i));
                testCase.verifyEqual(rows.SampleIndex, (1:height(rows))');
                testCase.verifyEqual(rows.Distance, H.Profile{i}.Distance, AbsTol = 1e-9);
                testCase.verifyEqual(rows.Intensity, H.Profile{i}.Intensity, AbsTol = 1e-9);
            end
        end

        function twoRoisUnderOneStemStayDistinct(testCase)
            H = testCase.Histology(1:2, :);
            H.Stem = ["one_section"; "one_section"];
            H.ImagePath(2) = H.ImagePath(1);
            mat = testCase.saveSections("rois.mat", H);
            files = evalcQuiet(@() ecm_export_for_r(mat, testCase.Folder));
            profiles = readtable(files.profiles, TextType = "string");

            testCase.verifyEqual(unique(profiles.Stem), "one_section");
            testCase.verifyEqual(unique(profiles.SectionRow), [1; 2]);
            keys = unique(profiles(:, ["SectionRow", "SampleIndex"]));
            testCase.verifyEqual(height(keys), height(profiles), "SectionRow and SampleIndex name one row.");
            for i = 1:2
                testCase.verifyEqual(profiles.Intensity(profiles.SectionRow == i), ...
                    H.Profile{i}.Intensity, AbsTol = 1e-9);
            end
        end

        function aMarkBeyondTheLineHasNoSurfaceDistance(testCase)
            H = testCase.Histology;
            row = find(isfinite(H.SurfaceOffset), 1);
            H.SurfaceOffset(row) = 1100;
            mat = testCase.saveSections("beyond.mat", H);

            lastwarn("");
            files = evalcQuiet(@() ecm_export_for_r(mat, testCase.Folder));
            [~, id] = lastwarn();
            testCase.verifyEqual(string(id), "ecm_export_for_r:unplacedSurfaceMark");
            sections = readtable(files.sections, TextType = "string");
            testCase.verifyTrue(isnan(sections.SurfaceDistance(row)));
            testCase.verifyEqual(nnz(isfinite(sections.SurfaceDistance)), 10, "The other marks are placed.");
        end

        function theFilesAreNamedAfterTheTable(testCase)
            gm = testCase.saveSections("ECM Projects - GM6001 - full.mat", testCase.Histology);
            other = testCase.saveSections("Other project - full.mat", testCase.Histology);
            plain = testCase.saveSections("profiles2026.mat", testCase.Histology);

            files = evalcQuiet(@() ecm_export_for_r(gm));
            testCase.verifyEqual(files.profiles, fullfile(testCase.Folder, "ECM Projects - GM6001 - profiles.csv"));
            testCase.verifyEqual(files.sections, fullfile(testCase.Folder, "ECM Projects - GM6001 - sections.csv"));

            files = evalcQuiet(@() ecm_export_for_r(other));
            testCase.verifyEqual(files.profiles, fullfile(testCase.Folder, "Other project - profiles.csv"));
            testCase.verifyEqual(files.sections, fullfile(testCase.Folder, "Other project - sections.csv"));

            files = evalcQuiet(@() ecm_export_for_r(plain));
            testCase.verifyEqual(files.profiles, fullfile(testCase.Folder, "profiles2026 - profiles.csv"));

            out = fullfile(testCase.Folder, "named");
            files = evalcQuiet(@() ecm_export_for_r(plain, out, BaseName = "ECM Projects - GM6001"));
            testCase.verifyEqual(files.sections, fullfile(out, "ECM Projects - GM6001 - sections.csv"));
            testCase.verifyTrue(isfile(files.sections));
        end

        function aFailedExportIsRecorded(testCase)
            % No section holds a sample, so there is no profiles table to write.
            H = testCase.Histology;
            H.Profile = repmat({table(zeros(0, 1), zeros(0, 1), ...
                VariableNames = ["Distance", "Intensity"])}, height(H), 1);
            H.SurfaceOffset(:) = NaN;
            mat = testCase.saveSections("empty.mat", H);
            out = fullfile(testCase.Folder, "failed");
            testCase.verifyError(@() evalcQuiet(@() ecm_export_for_r(mat, out)), ?MException);

            d = dir(fullfile(out, ".provenance", "*.json"));
            testCase.assertNumElements(d, 1, "The failed run keeps one record.");
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
            testCase.verifyEqual(string(rec.status), "failed");
            testCase.verifyNumElements(rec.outputs, 1, "Only the sections CSV was written.");
        end
    end

    methods
        function mat = saveSections(testCase, name, histology) %#ok<INUSD> saved below
            %SAVESECTIONS Save a sections table in the test's folder, under the name the export reads.
            mat = fullfile(testCase.Folder, name);
            save(mat, "histology");
        end
    end
end


function out = evalcQuiet(fcn)
%EVALCQUIET Call FCN for its output, keeping what it prints out of the test log.
out = [];
evalc("out = fcn();");
end
