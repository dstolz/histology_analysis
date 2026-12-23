function histology = ecm_attach_project_info(histology, project, options)
%ECM_ATTACH_PROJECT_INFO Join the project sheet's per-hemisphere design onto the sections.
%   histology = ecm_attach_project_info(histology, projectFile)
%   histology = ecm_attach_project_info(histology, P)
%   histology = ecm_attach_project_info(..., SaveTo = "...full.mat")
%
% The project sheet ("ECM Projects - GM6001") has one row per subject and says
% which hemisphere received the drug and which the vehicle. The sections table
% exported from the histology browser has one row per section and hemisphere.
% This reshapes the sheet to one row per subject and hemisphere, so the drug
% and vehicle columns land on the hemisphere they were infused into, and joins
% it onto the sections:
%
%   Treatment    "GM6001" or "Vehicle" on an infused hemisphere; for a
%                control (no infused hemisphere, and Condition "Control")
%                "Control L" / "Control R". A subject with no infused
%                hemisphere and another Condition is left missing, with a
%                warning that names it. Case and surrounding spaces in
%                "Control" do not matter
%   Infusion1h, Infusion3h   that hemisphere's infusion columns
%   CannulaDist  AtlasPlate minus that hemisphere's cannula plate (a control
%                is measured from ControlCannulaPlate)
%
% plus the subject-level columns Condition, LeftCannulaPlate,
% RightCannulaPlate, Sex, InfusionQuality, GM6001Molarity_uM_ and
% IncludeInAnalysis. Condition is kept as it is typed; a warning names the
% spellings other than "Control" and "Trained", the two ecm_analysis.R reads.
%
% The sheet must give each subject and hemisphere once: a subject listed twice,
% or with the drug and the vehicle on one side, is an error, because its
% sections would be repeated. Subjects of the sections that are not in the
% sheet are printed; their sections are kept, with the sheet's columns missing.
% So are those of a subject that is in the sheet with an infusion side for the
% other hemisphere only; a warning names them.
%
% Parameters
%   histology: Sections table (SubjectID, Hemisphere "L"/"R", AtlasPlate, ...).
%   project: The project sheet as a CSV path, or as a table read with
%       readtable(..., TextType = "string").
%   options.ControlCannulaPlate: Plate a control's CannulaDist is measured
%       from. Default 30.
%   options.SaveTo: When set, the joined table is saved there as the variable
%       "histology" (.mat is added to a name with no extension), and the
%       run's provenance is recorded beside it
%       (histdb.Run, "histology_analysis/ecm_attach_project"; a .provenance
%       folder): the project sheet and InputFiles as inputs, the saved file
%       as the output, ControlCannulaPlate as the parameter. Recording never
%       changes the table or the file, and never stops the save.
%   options.InputFiles: Files the sections table was loaded from (e.g. the
%       browser export's .mat), named as inputs in the provenance record.
%
% Returns
%   histology: The joined table. The join is a left outer join on SubjectID and
%       Hemisphere with merged keys, so its rows come back sorted by those keys.
%
% See also ECM_EXPORT_FOR_R, ECM_PREPARE_ANALYSIS_DATA, S_ECMANALYSIS.

arguments
    histology table
    project
    options.ControlCannulaPlate (1,1) double = 30
    options.SaveTo (1,1) string = ""
    options.InputFiles string = strings(0, 1)
end

sheetAsRead = [];
if istable(project)
    P = project;
else
    if options.SaveTo ~= ""
        sheetAsRead = histdb.fingerprint(string(project));   % recorded as it was read
    end
    P = readtable(string(project), "TextType", "string");
end

% "Left"/"Right" in the project sheet -> "L"/"R" used in the image filenames
hemiCode = @(s) upper(regexprep(strtrim(plain_text(s)), "^(L|R).*$", "$1", "ignorecase"));

P = P(P.SubjectID ~= "" & ~ismissing(P.SubjectID), :);
projVars = ["SubjectID", "Condition", "LeftCannulaPlate", "RightCannulaPlate", "Sex", ...
    "InfusionQuality", "GM6001Molarity_uM_", "IncludeInAnalysis"];

% reshape to one row per (subject, hemisphere) so the drug/vehicle columns
% land on the hemisphere they were actually infused into
Pveh = P(:, projVars);
Pveh.Hemisphere = hemiCode(P.VehicleInfusionHemisphere);
Pveh.Treatment  = repmat("Vehicle", height(P), 1);
Pveh.Infusion1h = P.VehicleInfusion1H;
Pveh.Infusion3h = P.VehicleInfusion3H;

Pdrug = P(:, projVars);
Pdrug.Hemisphere = hemiCode(P.GM6001InfusionHemisphere);
Pdrug.Treatment  = repmat("GM6001", height(P), 1);
Pdrug.Infusion1h = P.GM6001Infusion1H;
Pdrug.Infusion3h = P.GM6001Infusion3H;

% controls have no infused hemisphere; keep their subject-level info on both
noSide = ~ismember(Pveh.Hemisphere, ["L", "R"]) & ~ismember(Pdrug.Hemisphere, ["L", "R"]);
Pctl = [Pveh(noSide, :); Pdrug(noSide, :)];
Pctl.Hemisphere = [repmat("L", sum(noSide), 1); repmat("R", sum(noSide), 1)];
Pctl.Treatment  = repmat("None", height(Pctl), 1);

% without a side only the Condition can say that a subject is a control; for
% any other, what each hemisphere received is not known
unknownSide = noSide & ~is_control(P.Condition);
if any(unknownSide)
    ind = repmat(unknownSide(noSide), 2, 1);
    Pctl.Treatment(ind) = missing;
    Pctl.Infusion1h = blank_rows(Pctl.Infusion1h, ind);
    Pctl.Infusion3h = blank_rows(Pctl.Infusion3h, ind);
end

Plong = [Pveh; Pdrug; Pctl];
Plong(~ismember(Plong.Hemisphere, ["L", "R"]), :) = [];   % drop uninfused/NA rows

% a key given twice would repeat every section it matches
sheetIds = string(Plong.SubjectID);
[~, first] = unique(sheetIds + "|" + Plong.Hemisphere);
repeated = true(height(Plong), 1);
repeated(first) = false;
if any(repeated)
    error("ecm_attach_project_info:duplicateKeys", ...
        "The project sheet gives a hemisphere more than once for %s: " + ...
        "the subject is listed twice, or the drug and the vehicle are on the same side.", ...
        strjoin(unique(sheetIds(repeated)), ", "));
end

sectionIds = plain_text(histology.SubjectID);
sectionIds(sectionIds == "") = "(no SubjectID)";
sectionSides = plain_text(histology.Hemisphere);

unknownIds = unique(string(P.SubjectID(unknownSide)));
unknownIds = unknownIds(ismember(unknownIds, sectionIds));
if ~isempty(unknownIds)
    warning("ecm_attach_project_info:noInfusionSide", ...
        "No infusion side is given for %s, and the Condition is not Control. Treatment is left missing on these sections.", ...
        strjoin(unknownIds, ", "));
end

% ecm_analysis.R and the filters of the figures read these two words exactly
conditions = plain_text(P.Condition);
conditions = unique(conditions(ismember(string(P.SubjectID), sectionIds)));
conditions = conditions(~ismember(conditions, ["", "Control", "Trained"]));
if ~isempty(conditions)
    warning("ecm_attach_project_info:conditionSpelling", ...
        "The project sheet's Condition has %s. Only ""Control"" and ""Trained"", spelled so, are read by ecm_analysis.R; it reads another spelling as missing.", ...
        strjoin("""" + conditions + """", ", "));
end

nSections = height(histology);
histology = outerjoin(histology, Plong, ...
    Keys = ["SubjectID", "Hemisphere"], ...
    MergeKeys = true, ...
    Type = "left");
assert(height(histology) == nSections, "ecm_attach_project_info:rowCount", ...
    "The join gave %d rows for %d sections.", height(histology), nSections);

notInSheet = ~ismember(sectionIds, string(P.SubjectID));
if any(notInSheet)
    fprintf("%d of %d sections are of subjects not in the project sheet: %s\n", ...
        sum(notInSheet), nSections, strjoin(unique(sectionIds(notInSheet)), ", "));
end

% a subject infused on one recognised side only has no row for the other
noRow = ~notInSheet & ~ismember(sectionIds + "|" + sectionSides, sheetIds + "|" + Plong.Hemisphere);
if any(noRow)
    sectionSides(sectionSides == "") = "no Hemisphere";
    warning("ecm_attach_project_info:noRowForHemisphere", ...
        "%d of %d sections are of a subject in the project sheet that has no row for their hemisphere: %s. The sheet's columns are missing on them. Check that the sheet gives both infusion sides as Left or Right.", ...
        sum(noRow), nSections, ...
        strjoin(unique(sectionIds(noRow) + " (" + sectionSides(noRow) + ")"), ", "));
end

ind = histology.Treatment == "None";
histology.Treatment(ind) = "Control " + histology.Hemisphere(ind);

% cannula distance
d = nan(size(histology, 1), 1);
ind = histology.Hemisphere == "L";
d(ind) = histology.AtlasPlate(ind) - histology.LeftCannulaPlate(ind);
ind = histology.Hemisphere == "R";
d(ind) = histology.AtlasPlate(ind) - histology.RightCannulaPlate(ind);
ind = is_control(histology.Condition);
d(ind) = histology.AtlasPlate(ind) - options.ControlCannulaPlate;
histology.CannulaDist = d;

if options.SaveTo ~= ""
    [~, ~, ext] = fileparts(options.SaveTo);
    if ext == ""
        options.SaveTo = options.SaveTo + ".mat";   % as save would, so that the record names the file written
    end
    run = histdb.Run("histology_analysis/ecm_attach_project", ...
        Parameters = struct("ControlCannulaPlate", options.ControlCannulaPlate));
    run.input(options.InputFiles, Kind = "histology_sections");
    if ~istable(project)
        run.input(string(project), Role = "other", Kind = "project_sheet", Snapshot = sheetAsRead);
    end
    run.willWrite(options.SaveTo);
    run.output(options.SaveTo, Kind = "ecm_sections");
    try
        save(options.SaveTo, "histology");
    catch ME
        run.fail(ME);
        rethrow(ME);
    end
    run.finish();
end

end

function t = plain_text(v)
%PLAIN_TEXT V as strings, "" where it is missing.
t = string(v);
t(ismissing(t)) = "";
end

function tf = is_control(condition)
%IS_CONTROL Whether each CONDITION says control, in any case and with spaces around it.
tf = strcmpi(strtrim(plain_text(condition)), "Control");
end

function v = blank_rows(v, rows)
%BLANK_ROWS Clear ROWS of a sheet column to what the join gives an unmatched section.
if iscell(v)
    v(rows) = {''};
elseif islogical(v) || isinteger(v)
    v(rows) = 0;
else
    v(rows) = missing;
end
end
