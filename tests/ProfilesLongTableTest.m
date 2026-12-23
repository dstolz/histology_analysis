classdef ProfilesLongTableTest < matlab.unittest.TestCase
    %PROFILESLONGTABLETEST The export table taken apart into flat tables.
    %   The tables are built and the answers written down by hand; no browser is
    %   opened and no file read.
    %
    %   See also PROFILES_LONG_TABLE, BROWSEREXPORTFILETEST.

    methods (TestClassSetup)
        function findTheCode(testCase)
            repo = fileparts(fileparts(mfilename("fullpath")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(repo, "histology_browser")));
        end
    end

    methods (Test)
        function theLongTableIsWhatTheRowsHold(testCase)
            [~, profiles] = profiles_long_table(ProfilesLongTableTest.twoRows());

            expected = table( ...
                ["s1"; "s1"; "s1"; "s1"; "s2"; "s2"; "s2"], ...
                ["m1"; "m1"; "m1"; "m1"; "m2"; "m2"; "m2"], ...
                ["L"; "L"; "L"; "L"; "R"; "R"; "R"], ...
                ["WFA-PV"; "WFA-PV"; "WFA-PV"; "WFA-PV"; "NeuN"; "NeuN"; "NeuN"], ...
                [28; 28; 28; 28; NaN; NaN; NaN], ...
                ["28"; "28"; "28"; "28"; "20,21"; "20,21"; "20,21"], ...
                ["A"; "A"; "A"; "A"; "B"; "B"; "B"], ...
                ["ACx"; "ACx"; "ACx"; "ACx"; "B"; "B"; "B"], ...
                [1; 1; 2; 2; 1; 1; 1], ...
                ["Ch 1 (WFA)"; "Ch 1 (WFA)"; "Ch 2 (PV)"; "Ch 2 (PV)"; ...
                "Channel 1"; "Channel 1"; "Channel 1"], ...
                [1; 2; 1; 2; 1; 2; 3], ...
                [0; 2; 0; 2; 0; 1; 2], ...
                ["um"; "um"; "um"; "um"; "pixel"; "pixel"; "pixel"], ...
                [0.5; 0.5; 0.5; 0.5; NaN; NaN; NaN], ...
                [-0.5; 1.5; -0.5; 1.5; NaN; NaN; NaN], ...
                [10; 11; 20; 21; 5; 6; 7], ...
                ["file"; "file"; "file"; "file"; "dirty"; "dirty"; "dirty"], ...
                [""; ""; ""; ""; "why"; "why"; "why"], ...
                [""; ""; ""; ""; "stale"; "stale"; "stale"], ...
                ["exact"; "exact"; "exact"; "exact"; "prefix"; "prefix"; "prefix"], ...
                [1; 1; 1; 1; 2; 2; 2], ...
                [""; ""; ""; ""; "left out"; "left out"; "left out"], ...
                VariableNames = ["Stem", "SubjectID", "Hemisphere", "Stain", "AtlasPlate", ...
                "AtlasPlateText", "ROIKey", "ROIName", "Channel", "ChannelName", "SampleIndex", "Distance", ...
                "DistanceUnit", "SurfaceDistance", "DistanceFromSurface", "Intensity", ...
                "RoiState", "ChannelNote", "SurfaceNote", "TrackerMatch", "TrackerShare", ...
                "PairingNote"]);

            testCase.verifySameColumns(profiles, expected);
        end

        function aSingleRowIsStillColumns(testCase)
            T = ProfilesLongTableTest.twoRows();
            [rois, profiles] = profiles_long_table(T(2, :));

            testCase.verifyEqual(height(rois), 1);
            testCase.verifyEqual(profiles.SampleIndex, [1; 2; 3]);
            testCase.verifyEqual(profiles.Intensity, [5; 6; 7]);
            testCase.verifyEqual(profiles.Stem, ["s2"; "s2"; "s2"]);
            testCase.verifyEqual(profiles.DistanceFromSurface, nan(3, 1));
        end

        function anRoiWithoutAProfileIsARowAndNoSamples(testCase)
            T = ProfilesLongTableTest.twoRows();
            T.ChannelProfiles{1} = T.ChannelProfiles{1}([], :);

            [rois, profiles] = profiles_long_table(T);
            testCase.verifyEqual(rois.Stem, ["s1"; "s2"], "The ROI is not in the table of ROIs");
            testCase.verifyEqual(unique(profiles.Stem), "s2", "Samples were made for it");

            [rois, profiles] = profiles_long_table(T(1, :));
            testCase.verifyEqual(height(rois), 1);
            testCase.verifyEqual(height(profiles), 0);
            testCase.verifyEqual(width(profiles), 22, "An empty table lost its columns");
        end

        function aTableWithoutTheTrackersColumnsIsTakenApartToo(testCase)
            T = ProfilesLongTableTest.twoRows();
            absent = ["AtlasPlate", "AtlasPlateText", "TrackerMatch", "TrackerShare", "PairingNote"];
            [rois, profiles] = profiles_long_table(removevars(T, absent));

            testCase.verifyFalse(any(ismember(absent, string(rois.Properties.VariableNames))));
            testCase.verifyEqual(width(profiles), 17);
            testCase.verifyEqual(profiles.Intensity, [10; 11; 20; 21; 5; 6; 7]);
        end

        function theRoiTableKeepsEveryColumnThatIsOneValue(testCase)
            T = ProfilesLongTableTest.twoRows();
            rois = profiles_long_table(T);

            nested = ["ValuesPaths", "Profile", "ChannelProfiles"];
            names = string(T.Properties.VariableNames);
            testCase.verifySameColumns(rois, T(:, names(~ismember(names, nested))));
        end

        function everyColumnIsDescribed(testCase)
            T = ProfilesLongTableTest.twoRows();
            [rois, profiles, columns] = profiles_long_table(T);

            testCase.verifyEqual(columns.Column(columns.File == "rois"), ...
                string(rois.Properties.VariableNames)');
            testCase.verifyEqual(columns.Column(columns.File == "profiles"), ...
                string(profiles.Properties.VariableNames)');
            testCase.verifyEqual(columns.Column(columns.Meaning == ""), strings(0, 1), ...
                "A column has no meaning");
            testCase.verifyEqual(columns.Unit(columns.Column == "SurfaceOffset"), "pixel");

            isDistance = columns.File == "profiles" & columns.Column == "Distance";
            testCase.verifyEqual(columns.Unit(isDistance), "", ...
                "Distances in two units were given one");

            [~, ~, columns] = profiles_long_table(T(1, :));
            testCase.verifyEqual(columns.Unit(isDistance), "um");
        end
    end

    methods (Access = private)
        function verifySameColumns(testCase, actual, expected)
            %VERIFYSAMECOLUMNS The same names in the same order, and the same values in each.
            names = string(expected.Properties.VariableNames);
            testCase.assertEqual(string(actual.Properties.VariableNames), names);

            for name = names
                testCase.verifyEqual(actual.(name), expected.(name), name + " differs");
            end
        end
    end

    methods (Static, Access = private)
        function T = twoRows()
            %TWOROWS A marked ROI of two channels in um, and an unmarked one of one channel in pixels.
            first = table([1; 1; 2; 2], ["Ch 1 (WFA)"; "Ch 1 (WFA)"; "Ch 2 (PV)"; "Ch 2 (PV)"], ...
                [0; 2; 0; 2], [10; 11; 20; 21], ...
                VariableNames = ["Channel", "ChannelName", "Distance", "Intensity"]);
            first.Properties.VariableUnits = ["", "", "um", ""];

            second = table([1; 1; 1], ["Channel 1"; "Channel 1"; "Channel 1"], ...
                [0; 1; 2], [5; 6; 7], VariableNames = first.Properties.VariableNames);
            second.Properties.VariableUnits = ["", "", "pixel", ""];

            T = table(["s1"; "s2"], ["m1"; "m2"], ["L"; "R"], ["WFA-PV"; "NeuN"], ...
                ["A"; "B"], ["ACx"; "B"], {["a.csv"; "b.csv"]; "c.csv"}, [28; NaN], ...
                ["file"; "dirty"], [1; NaN], [2; 3], [0.5; NaN], ...
                {first(1:2, 3:4); second(:, 3:4)}, [2; 1], [""; "why"], {first; second}, ...
                ["28"; "20,21"], [""; "stale"], ["exact"; "prefix"], [1; 2], [""; "left out"], ...
                VariableNames = ["Stem", "SubjectID", "Hemisphere", "Stain", ...
                "ROIKey", "ROIName", "ValuesPaths", "AtlasPlate", ...
                "RoiState", "SurfaceOffset", "NSamples", "SurfaceDistance", ...
                "Profile", "NChannels", "ChannelNote", "ChannelProfiles", ...
                "AtlasPlateText", "SurfaceNote", "TrackerMatch", "TrackerShare", "PairingNote"]);

            units = strings(1, width(T));
            units(string(T.Properties.VariableNames) == "SurfaceOffset") = "pixel";
            T.Properties.VariableUnits = units;
        end
    end
end
