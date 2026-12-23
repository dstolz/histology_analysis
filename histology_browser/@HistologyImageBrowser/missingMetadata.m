function summary = missingMetadata(row)
%MISSINGMETADATA Name the annotations one catalog row is lacking.
% Missing atlas plate or profile data never hides an image, so the browser
% labels what is absent instead. Returns "" when nothing is missing.
%
% A plate the tracker holds as something other than a number is quoted, because
% it is there to be corrected rather than missing. A section that several
% tracker rows match has no plate for that reason, so the reason is given.

parts = strings(0, 1);

if isnan(row.AtlasPlate)
    parts(end + 1) = missing_plate(row);
end

if row.NProfiles == 0
    parts(end + 1) = "no profile";
end

if isempty(parts)
    summary = "";
    return
end

summary = join(parts, ", ");

end

function text = missing_plate(row)
%MISSING_PLATE Say why a section has no plate number.

text = "no atlas plate";
present = string(row.Properties.VariableNames);

if ismember("AtlasPlateText", present) && ~ismissing(row.AtlasPlateText) && row.AtlasPlateText ~= ""
    text = "plate """ + row.AtlasPlateText + """ is not a number";
elseif ismember("TrackerMatch", present) && row.TrackerMatch == "ambiguous"
    text = "no atlas plate (several tracker rows match)";
end

end
