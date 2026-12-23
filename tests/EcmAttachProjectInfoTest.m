classdef EcmAttachProjectInfoTest < matlab.unittest.TestCase
    %ECMATTACHPROJECTINFOTEST ecm_attach_project_info: the project join S_ECManalysis used to do inline.

    properties
        Folder string
        Histology table
        ProjectFile string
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
            [testCase.Histology, testCase.ProjectFile] = ecm_test_fixture(testCase.Folder);
            testCase.addTeardown(@() rmdir(testCase.Folder, "s"));
        end
    end

    methods (Test)
        function matchesTheScriptItReplaced(testCase)
            % The same table, row for row and column for column, as the
            % inline code S_ECManalysis ran before it was moved out.
            expected = scriptJoin(testCase.Histology, testCase.ProjectFile);
            actual = ecm_attach_project_info(testCase.Histology, testCase.ProjectFile);
            testCase.verifyTrue(isequaln(actual, expected), ...
                "The joined table differs from the one the script produced.");
        end

        function infusedHemispheresGetTheirTreatment(testCase)
            T = ecm_attach_project_info(testCase.Histology, testCase.ProjectFile);
            s1 = T(T.SubjectID == "SUBJ-ID-1", :);
            testCase.verifyEqual(unique(s1.Treatment(s1.Hemisphere == "L")), "Vehicle");
            testCase.verifyEqual(unique(s1.Treatment(s1.Hemisphere == "R")), "GM6001");
            testCase.verifyEqual(s1.CannulaDist(s1.Hemisphere == "L"), s1.AtlasPlate(s1.Hemisphere == "L") - 29);
            testCase.verifyEqual(s1.CannulaDist(s1.Hemisphere == "R"), s1.AtlasPlate(s1.Hemisphere == "R") - 31);
        end

        function controlsAreMeasuredFromTheControlPlate(testCase)
            T = ecm_attach_project_info(testCase.Histology, testCase.ProjectFile, ControlCannulaPlate = 28);
            s3 = T(T.SubjectID == "SUBJ-ID-3", :);
            testCase.verifyEqual(sort(unique(s3.Treatment)), ["Control L"; "Control R"]);
            testCase.verifyEqual(s3.CannulaDist, s3.AtlasPlate - 28);
        end

        function sectionsOutsideTheSheetAreKept(testCase)
            T = ecm_attach_project_info(testCase.Histology, testCase.ProjectFile);
            testCase.verifyEqual(height(T), height(testCase.Histology));
            s4 = T(T.SubjectID == "SUBJ-ID-4", :);
            testCase.verifyTrue(all(ismissing(s4.Treatment)));
            testCase.verifyTrue(all(isnan(s4.CannulaDist)));
        end

        function acceptsTheSheetAsATable(testCase)
            P = readtable(testCase.ProjectFile, TextType = "string");
            fromTable = ecm_attach_project_info(testCase.Histology, P);
            fromFile = ecm_attach_project_info(testCase.Histology, testCase.ProjectFile);
            testCase.verifyTrue(isequaln(fromTable, fromFile));
        end

        function savesWhenAsked(testCase)
            out = fullfile(testCase.Folder, "full.mat");
            T = ecm_attach_project_info(testCase.Histology, testCase.ProjectFile, SaveTo = out);
            testCase.verifyTrue(isfile(out));
            S = load(out);
            testCase.verifyEqual(fieldnames(S), {'histology'});
            testCase.verifyTrue(isequaln(S.histology, T));
        end

        function lowerCaseSidesAreRecognised(testCase)
            P = testCase.sheet();
            expected = ecm_attach_project_info(testCase.Histology, P);
            P.VehicleInfusionHemisphere = lower(P.VehicleInfusionHemisphere);
            P.GM6001InfusionHemisphere = lower(P.GM6001InfusionHemisphere);
            actual = ecm_attach_project_info(testCase.Histology, P);
            testCase.verifyTrue(isequaln(actual, expected), ...
                "left/right must give the table that Left/Right gives.");
        end

        function aTrainedSubjectWithoutSidesIsNotAControl(testCase)
            P = testCase.sheet();
            row = P.SubjectID == "SUBJ-ID-1";
            P.VehicleInfusionHemisphere(row) = missing;
            P.GM6001InfusionHemisphere(row) = "";

            lastwarn("");
            T = ecm_attach_project_info(testCase.Histology, P);
            [message, id] = lastwarn();
            testCase.verifyEqual(string(id), "ecm_attach_project_info:noInfusionSide");
            testCase.verifySubstring(message, "SUBJ-ID-1", "The warning names the subject.");
            testCase.verifyFalse(contains(message, "SUBJ-ID-3"), "A true control is not named.");

            testCase.verifyEqual(height(T), height(testCase.Histology));
            s1 = T(T.SubjectID == "SUBJ-ID-1", :);
            testCase.verifyTrue(all(ismissing(s1.Treatment)), "Treatment is not known.");
            testCase.verifyTrue(all(ismissing(s1.Infusion1h)), "Which side was infused is not known.");
            testCase.verifyTrue(all(ismissing(s1.Infusion3h)), "Which side was infused is not known.");
            testCase.verifyEqual(unique(s1.Condition), "Trained", "The subject's own columns are kept.");

            s3 = T(T.SubjectID == "SUBJ-ID-3", :);
            testCase.verifyEqual(sort(unique(s3.Treatment)), ["Control L"; "Control R"]);
        end

        function aSubjectWithOneSideIsNamed(testCase)
            % SUBJ-ID-1 has the drug on the right. Its vehicle side is blank,
            % or a word that is no side.
            for side = ["", "contra"]
                P = testCase.sheet();
                P.VehicleInfusionHemisphere(P.SubjectID == "SUBJ-ID-1") = side;

                lastwarn("");
                T = ecm_attach_project_info(testCase.Histology, P);
                [message, id] = lastwarn();
                testCase.verifyEqual(string(id), "ecm_attach_project_info:noRowForHemisphere");
                testCase.verifySubstring(message, "2 of 16 sections");
                testCase.verifySubstring(message, "SUBJ-ID-1 (L)");
                testCase.verifyFalse(contains(message, "SUBJ-ID-1 (R)"), "The infused side has its row.");
                testCase.verifyFalse(contains(message, ["SUBJ-ID-2", "SUBJ-ID-3"]), "Complete subjects are not named.");
                testCase.verifyFalse(contains(message, "SUBJ-ID-4"), "A subject outside the sheet is not named.");

                testCase.verifyEqual(height(T), 16);
                left = T(T.SubjectID == "SUBJ-ID-1" & T.Hemisphere == "L", :);
                testCase.assertEqual(height(left), 2);
                testCase.verifyTrue(all(ismissing(left.Treatment)), "No treatment is made up.");
                testCase.verifyTrue(all(ismissing(left.Condition)), "No condition is made up.");
                testCase.verifyTrue(all(isnan(left.CannulaDist)), "No distance is made up.");

                right = T(T.SubjectID == "SUBJ-ID-1" & T.Hemisphere == "R", :);
                testCase.verifyEqual(right.Treatment, ["GM6001"; "GM6001"]);
                testCase.verifyEqual(sort(right.CannulaDist), [-2; 0], "Plates 29 and 31, cannula at 31.");
            end
        end

        function aControlInAnotherSpellingIsAControl(testCase)
            for spelling = ["control", " CONTROL "]
                P = testCase.sheet();
                P.Condition(P.SubjectID == "SUBJ-ID-3") = spelling;

                lastwarn("");
                T = ecm_attach_project_info(testCase.Histology, P);
                [message, id] = lastwarn();
                testCase.verifyEqual(string(id), "ecm_attach_project_info:conditionSpelling");
                testCase.verifySubstring(message, "Condition has """ + spelling + """.", ...
                    "The warning gives the spelling and no other.");

                s3 = T(T.SubjectID == "SUBJ-ID-3", :);
                testCase.assertEqual(height(s3), 4);
                testCase.verifyEqual(s3.Treatment, "Control " + s3.Hemisphere);
                testCase.verifyEqual(sort(s3.CannulaDist), [-1; -1; 1; 1], ...
                    "Plates 29 and 31, measured from 30.");
                testCase.verifyEqual(unique(s3.Condition), spelling, "The text is kept as typed.");
            end
        end

        function aCompleteSheetGivesNoWarning(testCase)
            testCase.verifyWarningFree(@() ecm_attach_project_info(testCase.Histology, testCase.ProjectFile));
        end

        function bothSidesTheSameIsAnError(testCase)
            P = testCase.sheet();
            P.GM6001InfusionHemisphere(P.SubjectID == "SUBJ-ID-1") = "Left";
            testCase.verifyRefusedNaming(P, "SUBJ-ID-1");
        end

        function aSubjectListedTwiceIsAnError(testCase)
            P = testCase.sheet();
            P = [P; P(P.SubjectID == "SUBJ-ID-2", :)];
            testCase.verifyRefusedNaming(P, "SUBJ-ID-2");
        end

        function subjectsNotInTheSheetArePrinted(testCase)
            text = evalc("ecm_attach_project_info(testCase.Histology, testCase.ProjectFile);");
            testCase.verifySubstring(text, "4 of 16 sections");
            testCase.verifySubstring(text, "SUBJ-ID-4");
            testCase.verifyFalse(contains(text, "SUBJ-ID-1"), "A subject in the sheet is not listed.");
        end

        function aFailedSaveIsRecorded(testCase)
            % A run with no output keeps its record in the user's data folder,
            % which is a temporary one here.
            for name = ["XDG_DATA_HOME", "LOCALAPPDATA", "HOME"]
                old = getenv(name);
                testCase.addTeardown(@() setenv(name, old));
                setenv(name, testCase.Folder);
            end

            out = fullfile(testCase.Folder, "no such folder", "full.mat");
            testCase.verifyError(@() ecm_attach_project_info(testCase.Histology, ...
                testCase.ProjectFile, SaveTo = out), ?MException);

            d = dir(fullfile(histdb.Run.fallbackFolder(), "*.json"));
            testCase.assertNumElements(d, 1, "The failed run keeps one record.");
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
            testCase.verifyEqual(string(rec.status), "failed");
            testCase.verifyNotEmpty(rec.error);
        end
    end

    methods
        function P = sheet(testCase)
            %SHEET The fixture's project sheet as a table, for a test to change.
            P = readtable(testCase.ProjectFile, TextType = "string");
        end

        function verifyRefusedNaming(testCase, P, subject)
            %VERIFYREFUSEDNAMING The join stops on repeated keys, naming SUBJECT.
            id = "";
            message = "";
            try
                ecm_attach_project_info(testCase.Histology, P);
            catch ME
                id = string(ME.identifier);
                message = string(ME.message);
            end
            testCase.verifyEqual(id, "ecm_attach_project_info:duplicateKeys");
            testCase.verifySubstring(message, subject);
        end
    end
end


function histology = scriptJoin(histology, projectFile)
%SCRIPTJOIN The code S_ECManalysis ran inline before ecm_attach_project_info, kept frozen.

P = readtable(projectFile,"TextType","string");

hemiCode = @(s) regexprep(strtrim(string(s)), "^(L|R).*$", "$1", "ignorecase");

P = P(P.SubjectID ~= "" & ~ismissing(P.SubjectID), :);
projVars = ["SubjectID", "Condition", "LeftCannulaPlate", "RightCannulaPlate", "Sex", "InfusionQuality", "GM6001Molarity_uM_","IncludeInAnalysis"];

Pveh = P(:,projVars);
Pveh.Hemisphere = hemiCode(P.VehicleInfusionHemisphere);
Pveh.Treatment  = repmat("Vehicle",height(P),1);
Pveh.Infusion1h = P.VehicleInfusion1H;
Pveh.Infusion3h = P.VehicleInfusion3H;

Pdrug = P(:,projVars);
Pdrug.Hemisphere = hemiCode(P.GM6001InfusionHemisphere);
Pdrug.Treatment  = repmat("GM6001",height(P),1);
Pdrug.Infusion1h = P.GM6001Infusion1H;
Pdrug.Infusion3h = P.GM6001Infusion3H;

isCtl = ~ismember(Pveh.Hemisphere,["L","R"]) & ~ismember(Pdrug.Hemisphere,["L","R"]);
Pctl = [Pveh(isCtl,:); Pdrug(isCtl,:)];
Pctl.Hemisphere = [repmat("L",sum(isCtl),1); repmat("R",sum(isCtl),1)];
Pctl.Treatment  = repmat("None",height(Pctl),1);

Plong = [Pveh; Pdrug; Pctl];
Plong(~ismember(Plong.Hemisphere,["L","R"]),:) = [];

histology = outerjoin(histology, Plong, ...
    Keys = ["SubjectID","Hemisphere"], ...
    MergeKeys = true, ...
    Type = "left");

ind = histology.Treatment == "None";
histology.Treatment(ind) = "Control " + histology.Hemisphere(ind);

d = nan(size(histology,1),1);
ind = histology.Hemisphere == "L";
d(ind) = histology.AtlasPlate(ind) - histology.LeftCannulaPlate(ind);
ind = histology.Hemisphere == "R";
d(ind) = histology.AtlasPlate(ind) - histology.RightCannulaPlate(ind);
ind = histology.Condition == "Control";
d(ind) = histology.AtlasPlate(ind) - 30;
histology.CannulaDist = d;
end
