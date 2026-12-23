classdef FilenameParserTest < matlab.unittest.TestCase
    %FILENAMEPARSERTEST parse_histology_filename: markers, labels, dots, crops and reserved tokens.
    %   Whether COMBINE_VALUES_CSV and the catalog read the same names the same
    %   way is in CombineValuesTest.
    %
    %   See also PARSE_HISTOLOGY_FILENAME, COMBINEVALUESTEST.

    properties (Constant)
        Base = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1"
    end

    properties (TestParameter)
        % Tail of the name, then the rendition and the ROI label it stands for.
        Tail = struct( ...
            "raw", {{".czi", "raw", ""}}, ...
            "bareValues", {{"_values.csv", "raw", ""}}, ...
            "proj", {{"_proj.tif", "proj", ""}}, ...
            "projUpperCaseExtension", {{"_proj.TIF", "proj", ""}}, ...
            "projValues", {{"_proj_values.csv", "proj", ""}}, ...
            "projGluedLabel", {{"_proj_ACxvalues.csv", "proj", "ACx"}}, ...
            "projLabel", {{"_proj_ACx_values.csv", "proj", "ACx"}}, ...
            "projHyphenLabel", {{"_proj_A-B_values.csv", "proj", "A-B"}}, ...
            "projSpaceLabel", {{"_proj_layer 4_roi.roi", "proj", "layer 4"}}, ...
            "projNoUnderscore", {{"_projACx_values.csv", "proj", "ACx"}}, ...
            "midValues", {{"_mid_values.csv", "mid", ""}}, ...
            "midLabel", {{"_mid_ACx_values.csv", "mid", "ACx"}}, ...
            "midRoi", {{"_mid_B_roi.roi", "mid", "B"}}, ...
            "compositeLabel", {{"_composite_A-B_values.csv", "composite", "A-B"}}, ...
            "crop", {{"_proj_roiCropped.tif", "crop", ""}}, ...
            "labelledCrop", {{"_proj_ACx_roiCropped.tif", "crop", ""}}, ...
            "rawCrop", {{"_roiCropped.tif", "crop", ""}}, ...
            "namedProjection", {{"_proj-max.tif", "proj-max", ""}}, ...
            "namedProjectionValues", {{"_proj-sum_values.csv", "proj-sum", ""}}, ...
            "namedProjectionLabel", {{"_proj-std_ACx_roi.roi", "proj-std", "ACx"}}, ...
            "namedProjectionCrop", {{"_proj-mean_roiCropped.tif", "crop", ""}})
    end

    methods (TestClassSetup)
        function addThePath(~)
            repo = fileparts(fileparts(mfilename("fullpath")));
            addpath(repo, fullfile(repo, "histology_browser"));
        end
    end

    methods (Test)
        function everyTailLeavesTheSameSection(tc, Tail)
            name = tc.Base + Tail{1};
            info = parse_histology_filename(name);

            tc.verifyTrue(info.isValid, name + " was not read");
            tc.verifyEqual(info.stem, tc.Base, "Wrong stem for " + name);
            tc.verifyEqual(info.variant, string(Tail{2}), "Wrong rendition for " + name);
            tc.verifyEqual(info.roi, string(Tail{3}), "Wrong ROI label for " + name);
            tc.verifyEqual([info.SubjectID, info.SampleID, info.SectionID, info.Hemisphere, ...
                info.Stain, info.ZPlane, info.DateCode, info.ImageNumber, info.Protocol, info.Series], ...
                ["SUBJ-ID-1174", "IHC_ECM26A260608S1", "1A", "L", "WFA-PV", "Z3", "260616", "1", ...
                "IHC_ECM26A", "1"], "Wrong fields for " + name);
        end

        function anUnknownMethodIsNotTakenForTheProjection(tc)
            for tail = ["_proj-other.tif", "_proj-other_values.csv", "_proj-other_roi.roi"]
                tc.verifyEqual(parse_histology_filename(tc.Base + tail).variant, "raw", tail);
            end
        end

        function aDotInTheStemIsKept(tc)
            half = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z2.5_260616_1";
            again = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1.2";

            for stem = [half, again]
                for tail = ["", ".czi", "_proj.tif", "_proj_values.csv"]
                    info = parse_histology_filename(stem + tail);
                    tc.verifyTrue(info.isValid, stem + tail + " was not read");
                    tc.verifyEqual(info.stem, stem, "The stem of " + stem + tail + " was cut");
                end

                tc.verifyEqual(parse_histology_filename(parse_histology_filename(stem + ".czi").stem), ...
                    parse_histology_filename(stem + ".czi"), "Reading a stem again changed the result");
            end

            tc.verifyEqual(parse_histology_filename(half + "_proj.tif").ZPlane, "Z2.5");
            tc.verifyEqual(parse_histology_filename(again + ".czi").ImageNumber, "1.2");
        end

        function aSampleNamedLikeAMarkerIsNotCutThere(tc)
            stem = "SUBJ-ID-7_mid_ECM26A260608S1_1A_L_DAPI_Z3_260616_1";

            info = parse_histology_filename(stem + "_proj_ACx_values.csv");
            tc.verifyEqual(info.stem, stem);
            tc.verifyEqual(info.roi, "ACx");

            info = parse_histology_filename(stem + "_values.csv");
            tc.verifyEqual(info.stem, stem);
            tc.verifyEqual(info.variant, "raw");
        end

        function aCustomSchemeKeepsItsOwnWords(tc)
            pattern = "^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?<Stain>[^_]+)$";

            % "mid" is the section here, so it is not a rendition marker.
            info = parse_histology_filename("M12_mid_DAPI_values.csv", pattern = pattern);
            tc.verifyTrue(info.isValid);
            tc.verifyEqual(info.stem, "M12_mid_DAPI");

            info = parse_histology_filename("M12_s3_DAPI_mid_A-B_values.csv", pattern = pattern);
            tc.verifyEqual([info.stem, info.variant, info.roi], ["M12_s3_DAPI", "mid", "A-B"]);
        end

        function aSchemeWithALooseEndKeepsItsOwnWords(tc)
            % This pattern also matches the start of a longer name.
            pattern = "^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)";

            % File, then the stem, rendition and label it stands for.
            cases = [ ...
                "M12_S3_mid_WFA_proj.tif", "M12_S3_mid_WFA", "proj", ""; ...
                "M12_S3_mid_WFA_proj_values.csv", "M12_S3_mid_WFA", "proj", ""; ...
                "M12_S3_mid_WFA_proj_ACx_values.csv", "M12_S3_mid_WFA", "proj", "ACx"; ...
                "M12_S3_mid_WFA_proj_B_roi.roi", "M12_S3_mid_WFA", "proj", "B"; ...
                "M12_S3_proj_WFA_proj_values.csv", "M12_S3_proj_WFA", "proj", ""; ...
                "M12_S3_WFA_proj_mid_values.csv", "M12_S3_WFA", "proj", "mid"; ...
                "M12_S3_composite_WFA_mid_values.csv", "M12_S3_composite_WFA", "mid", ""; ...
                "M12_S3_mid_WFA_proj_roiCropped.tif", "M12_S3_mid_WFA", "crop", ""];

            for k = 1:size(cases, 1)
                info = parse_histology_filename(cases(k, 1), pattern = pattern);
                tc.verifyTrue(info.isValid, cases(k, 1));
                tc.verifyEqual([info.stem, info.variant, info.roi], cases(k, 2:4), ...
                    "Misread " + cases(k, 1));
            end
        end

        function reservedTokensAreRefused(tc)
            for name = ["stem", "roi", "variant", "isValid"]
                [usable, why] = HistologyImageBrowser.checkFilenamePattern( ...
                    "^(?<SubjectID>[^_]+)_(?<" + name + ">[^_]+)$");
                tc.verifyFalse(usable, "A token named " + name + " was accepted");
                tc.verifySubstring(char(why), char(name), "The reason does not name the token");
            end

            tc.verifyTrue(HistologyImageBrowser.checkFilenamePattern( ...
                "^(?<SubjectID>[^_]+)_(?<Region>[^_]+)$"), "An ordinary token was refused");

            % Field names are case sensitive, so these are not the parser's own.
            for name = ["ROI", "Stem"]
                pattern = "^(?<SubjectID>[^_]+)_(?<" + name + ">[^_]+)$";
                tc.verifyTrue(HistologyImageBrowser.checkFilenamePattern(pattern), name + " was refused");

                info = parse_histology_filename("M12_ACx_proj_B_values.csv", pattern = pattern);
                tc.verifyTrue(info.isValid);
                tc.verifyEqual([info.(name), info.stem, info.roi], ["ACx", "M12_ACx", "B"]);
            end
        end

        function theParserIgnoresReservedTokens(tc)
            info = parse_histology_filename("M12_ACx_proj_B_values.csv", ...
                pattern = "^(?<SubjectID>[^_]+)_(?<roi>[^_]+)$");
            tc.verifyTrue(info.isValid);
            tc.verifyEqual(info.SubjectID, "M12");
            tc.verifyEqual(info.roi, "B", "The token replaced the sidecar's label");

            info = parse_histology_filename("M12_ACx.tif", pattern = "^(?<stem>[^_]+)_.*$");
            tc.verifyFalse(info.isValid, "A pattern with only a reserved token read something");
            tc.verifyEqual(info.stem, "M12_ACx");
        end
    end
end
