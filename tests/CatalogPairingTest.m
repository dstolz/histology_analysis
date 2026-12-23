classdef CatalogPairingTest < matlab.unittest.TestCase
    %CATALOGPAIRINGTEST build_histology_image_catalog: which .roi and values file make one ROI.
    %   Every dataset here is a few sidecars of one section, so
    %   what is checked is only which files share an ROI, which are left out,
    %   and that PairingNote says so.

    properties
        Root string
        Folder string
    end

    properties (Constant)
        Stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1"
    end

    methods (TestMethodSetup)
        function makeSectionFolder(tc)
            tc.Root = string(tempname);
            tc.Folder = string(fullfile(tc.Root, tc.Stem));
            mkdir(tc.Folder);
            tc.addTeardown(@() rmdir(tc.Root, "s"));
        end
    end

    methods
        function writeLine(tc, tail)
            %WRITELINE A .roi file named for the section, ending in TAIL.
            write_imagej_roi(string(fullfile(tc.Folder, tc.Stem + tail)), ...
                struct("x1", 40, "y1", 90, "x2", 210, "y2", 100, "strokeWidth", 40));
        end

        function writeValues(tc, tail, folder)
            %WRITEVALUES A values file named for the section, ending in TAIL.
            if nargin < 3
                folder = tc.Folder;
            end
            write_values_csv(string(fullfile(folder, tc.Stem + tail)), (0:9)', ones(10, 1));
        end

        function writeImage(tc, tail)
            imwrite(uint8(magic(8)), fullfile(tc.Folder, tc.Stem + tail), "tif");
        end

        function C = oneSection(tc)
            C = build_histology_image_catalog(tc.Root);
            tc.assertEqual(height(C), 1, "The files belong to one section");
            tc.verifyEqual(numel(C.ValuesPaths{1}), C.NProfiles, ...
                "NProfiles does not count the listed values files");
            tc.verifyEqual(sum(C.RoiValues{1} ~= ""), C.NProfiles, ...
                "NProfiles does not count the ROIs that have a profile");
        end
    end

    methods (Test)
        function theProjectionKeepsTheKey(tc)
            tc.writeLine("_mid_roi.roi");
            tc.writeValues("_mid_values.csv");
            tc.writeLine("_proj_roi.roi");
            tc.writeValues("_proj_values.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, "A");
            tc.verifyTrue(endsWith(C.RoiPaths{1}, "_proj_roi.roi"), C.RoiPaths{1});
            tc.verifyTrue(endsWith(C.RoiValues{1}, "_proj_values.csv"), C.RoiValues{1});
            tc.verifyTrue(endsWith(C.RoiPath, "_proj_roi.roi"), C.RoiPath);
            tc.verifyEqual(C.NProfiles, 1);
            tc.verifyTrue(contains(C.PairingNote, "_mid_values.csv"), C.PairingNote);
            tc.verifyTrue(contains(C.PairingNote, "_mid_roi.roi"), C.PairingNote);
        end

        function aLineNeverTakesTheProfileOfAnotherRendition(tc)
            tc.writeLine("_proj_roi.roi");
            tc.writeValues("_mid_values.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, "A");
            tc.verifyTrue(endsWith(C.RoiPaths{1}, "_proj_roi.roi"), C.RoiPaths{1});
            tc.verifyEqual(C.RoiValues{1}, "");
            tc.verifyEqual(C.NProfiles, 0);
            tc.verifyTrue(contains(C.PairingNote, "_mid_values.csv"), C.PairingNote);
        end

        function aSectionMeasuredOnlyOnItsMidPlaneIsStillListed(tc)
            tc.writeImage("_proj.tif");
            tc.writeLine("_mid_roi.roi");
            tc.writeValues("_mid_values.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, "A");
            tc.verifyTrue(endsWith(C.RoiPaths{1}, "_mid_roi.roi"), C.RoiPaths{1});
            tc.verifyTrue(endsWith(C.RoiValues{1}, "_mid_values.csv"), C.RoiValues{1});
            tc.verifyTrue(contains(C.PairingNote, "mid rendition"), C.PairingNote);
        end

        function twoSpellingsOfOneKeyAreNoted(tc)
            tc.writeLine("_proj_roi.roi");
            tc.writeLine("_proj_A_roi.roi");
            tc.writeValues("_proj_values.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, "A");
            tc.verifyTrue(endsWith(C.RoiPaths{1}, "_proj_roi.roi"), ...
                "The line is not the one named as its profile is: " + C.RoiPaths{1});
            tc.verifyTrue(contains(C.PairingNote, "_proj_A_roi.roi"), C.PairingNote);
        end

        function theLineFollowsTheLabelOfItsProfile(tc)
            tc.writeLine("_proj_roi.roi");
            tc.writeLine("_proj_A_roi.roi");
            tc.writeValues("_proj_A_values.csv");

            C = tc.oneSection();

            tc.verifyTrue(endsWith(C.RoiPaths{1}, "_proj_A_roi.roi"), C.RoiPaths{1});
            tc.verifyTrue(contains(C.PairingNote, "_proj_roi.roi"), C.PairingNote);
        end

        function anUnlabelledLineIsNotGivenToOneOfTwoProfiles(tc)
            tc.writeLine("_proj_roi.roi");
            tc.writeValues("_proj_ACxvalues.csv");
            tc.writeValues("_proj_V1values.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, ["A"; "ACx"; "V1"]);
            tc.verifyEqual(C.RoiPaths{1}(2:3), [""; ""], "A profile was given a line that may not be its own");
            tc.verifyTrue(endsWith(C.RoiPaths{1}(1), "_proj_roi.roi"), C.RoiPaths{1}(1));
            tc.verifyEqual(C.RoiValues{1}(1), "");
            tc.verifyEqual(C.NProfiles, 2);
            tc.verifyTrue(contains(C.PairingNote, "ACx") && contains(C.PairingNote, "V1"), C.PairingNote);
        end

        function anUnlabelledLineIsGivenToTheOnlyProfileWithoutOne(tc)
            tc.writeLine("_proj_roi.roi");
            tc.writeValues("_proj_ACxvalues.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, "ACx");
            tc.verifyTrue(endsWith(C.RoiPaths{1}, "_proj_roi.roi"), C.RoiPaths{1});
            tc.verifyTrue(endsWith(C.RoiValues{1}, "_proj_ACxvalues.csv"), C.RoiValues{1});
            tc.verifyEqual(C.PairingNote, "");
        end

        function regionsMeasuredByTheMacroPairByTheirLabel(tc)
            % What the macro writes for the suffixes _ACx_values and _V1values.
            tc.writeLine("_proj_ACx_roi.roi");
            tc.writeValues("_proj_ACx_values.csv");
            tc.writeLine("_proj_V1_roi.roi");
            tc.writeValues("_proj_V1values.csv");

            C = tc.oneSection();

            tc.verifyEqual(C.RoiKeys{1}, ["ACx"; "V1"]);
            tc.verifyTrue(all(endsWith(C.RoiPaths{1}, ["_ACx_roi.roi"; "_V1_roi.roi"])));
            tc.verifyTrue(all(endsWith(C.RoiValues{1}, ["_ACx_values.csv"; "_V1values.csv"])));
            tc.verifyEqual(C.PairingNote, "");
        end

        function aSecondCopyOfAProfileIsCountedOnceAndNoted(tc)
            tc.writeLine("_proj_roi.roi");
            tc.writeValues("_proj_values.csv");
            tc.writeValues("_proj_values.csv", tc.Root);

            C = tc.oneSection();

            tc.verifyEqual(C.NProfiles, 1);
            [~, parent] = fileparts(fileparts(C.RoiValues{1}));
            tc.verifyEqual(parent, tc.Stem, "The copy in the section folder is the one to show");
            tc.verifyTrue(contains(C.PairingNote, "another copy of _proj_values.csv"), C.PairingNote);
        end

        function theCopyInADottedSectionFolderIsShown(tc)
            stem = replace(tc.Stem, "_Z3_", "_Z2.5_");
            folder = string(fullfile(tc.Root, stem));
            mkdir(folder);

            for place = [tc.Root, folder]
                imwrite(uint8(magic(8)), fullfile(place, stem + "_proj.tif"), "tif");
                write_values_csv(string(fullfile(place, stem + "_proj_values.csv")), (0:9)', ones(10, 1));
            end

            C = tc.oneSection();

            tc.verifyEqual(C.Stem, stem);
            tc.verifyTrue(endsWith(fileparts(C.ProjPath), stem), C.ProjPath);
            tc.verifyTrue(endsWith(fileparts(C.RoiValues{1}), stem), C.RoiValues{1});
        end

        function aProjectionThatNamesItsMethodIsLeftOut(tc)
            tc.writeImage("_proj.tif");
            tc.writeLine("_proj_roi.roi");
            tc.writeValues("_proj_values.csv");
            before = build_histology_image_catalog(tc.Root);

            tc.writeImage("_proj-sum.tif");
            tc.writeLine("_proj-sum_roi.roi");
            tc.writeValues("_proj-sum_values.csv");
            tc.writeValues("_proj-max_ACx_values.csv");
            tc.verifyEqual(build_histology_image_catalog(tc.Root), before, ...
                "A file measured on another projection changed the section");

            alone = string(tempname);
            mkdir(alone);
            tc.addTeardown(@() rmdir(alone, "s"));
            imwrite(uint8(magic(8)), fullfile(alone, tc.Stem + "_proj-max.tif"), "tif");
            tc.verifyEqual(height(build_histology_image_catalog(alone)), 0, ...
                "Such a projection made a section of its own");
        end

        function anEmptyCatalogHasTheSameColumns(tc)
            tc.writeValues("_proj_values.csv");
            full = build_histology_image_catalog(tc.Root);

            empty = string(fullfile(tc.Root, "nothing"));
            mkdir(empty);
            C = build_histology_image_catalog(empty);

            tc.verifyEqual(height(C), 0);
            tc.verifyEqual(C.Properties.VariableNames, full.Properties.VariableNames);
            tc.verifyTrue(ismember("PairingNote", string(C.Properties.VariableNames)));
        end
    end
end
