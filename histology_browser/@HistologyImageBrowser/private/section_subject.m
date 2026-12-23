function id = section_subject(row)
%SECTION_SUBJECT A section's subject, for a provenance record ("" when unknown).
%
% Parameters
%   row: One catalog row.

id = "";

if ismember("SubjectID", string(row.Properties.VariableNames))
    id = string(row.SubjectID(1));

    if ismissing(id)
        id = "";
    end
end

end
