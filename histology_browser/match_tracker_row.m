function [index, state, candidates] = match_tracker_row(trackerStems, stem)
% match_tracker_row
%   [index, state] = match_tracker_row(trackerStems, stem)
%   [index, state, candidates] = match_tracker_row(trackerStems, stem)
%
% Find the section tracker row that describes one image. COMBINE_VALUES_CSV
% and BUILD_HISTOLOGY_IMAGE_CATALOG both join the tracker through this
% function, so a profile and the section it is shown under always carry the
% same row's annotations.
%
% A row whose stem is the image's stem is an exact match. Without one, a row
% whose stem is the start of the image's stem, up to a "_", is a prefix match,
% because tracker entries sometimes stop short of the full image name. More
% than one row at the level that matched is ambiguous, and no row is chosen:
% taking the first would put one section's annotations on another.
%
% Parameters
%   trackerStems: Stem of each tracker row, from PARSE_HISTOLOGY_FILENAME.
%     A blank stem never matches.
%   stem: Stem of the image or values file.
%
% Returns
%   index: Row of the tracker, or [] when state is "none" or "ambiguous".
%   state: One of none, exact, prefix, or ambiguous.
%   candidates: Every row that matched, as a column.
%
% See also COMBINE_VALUES_CSV, BUILD_HISTOLOGY_IMAGE_CATALOG,
% PARSE_HISTOLOGY_FILENAME.

arguments
    trackerStems (:,1) string
    stem (1,1) string
end

index = [];
state = "none";
candidates = zeros(0, 1);

if ismissing(stem) || stem == ""
    return
end

candidates = find(trackerStems == stem);
matched = "exact";

if isempty(candidates)
    candidates = find(trackerStems ~= "" & ismember(trackerStems, stem_prefixes(stem)));
    matched = "prefix";
end

candidates = candidates(:);

if isempty(candidates)
    return
end

if numel(candidates) > 1
    state = "ambiguous";
    return
end

index = candidates;
state = matched;

end

function prefixes = stem_prefixes(stem)
%STEM_PREFIXES Every leading part of a stem that ends just before a "_".

text = char(stem);
cuts = strfind(text, '_');
prefixes = strings(numel(cuts), 1);

for iCut = 1:numel(cuts)
    prefixes(iCut) = string(text(1:cuts(iCut) - 1));
end

end
