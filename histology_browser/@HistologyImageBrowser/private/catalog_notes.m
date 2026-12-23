function [pairing, tracker] = catalog_notes(rows)
%CATALOG_NOTES Which catalog rows have something to say about how they were put together.
%
% Returns
%   pairing: True where files were left out or could not be paired
%       (PairingNote).
%   tracker: True where the tracker row is not this section's alone: it matched
%       by the start of its name, several rows matched, or other sections
%       share it. A section with no tracker row has no note.
%
% See also BUILD_HISTOLOGY_IMAGE_CATALOG, MATCH_TRACKER_ROW.

present = string(rows.Properties.VariableNames);

pairing = false(height(rows), 1);
tracker = false(height(rows), 1);

if ismember("PairingNote", present)
    pairing = rows.PairingNote ~= "";
end

if ismember("TrackerMatch", present)
    tracker = rows.TrackerMatch ~= "" & rows.TrackerMatch ~= "exact";
end

if ismember("TrackerShare", present)
    tracker = tracker | rows.TrackerShare > 1;
end

end
