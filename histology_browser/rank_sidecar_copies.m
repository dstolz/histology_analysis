function order = rank_sidecar_copies(folders, labels, stem, wantedLabel)
% rank_sidecar_copies
%   order = rank_sidecar_copies(folders, labels, stem)
%   order = rank_sidecar_copies(folders, labels, stem, wantedLabel)
%
% Rank several files that hold the same thing, the one to use first. The same
% image, line or profile is commonly kept both beside a section folder and
% inside it, and the first ROI's files may or may not spell out its label.
% COMBINE_VALUES_CSV and BUILD_HISTOLOGY_IMAGE_CATALOG both choose through this
% function, so the profile combined is the one the section is shown with.
%
% A file with the wanted label comes before one without, then a file in the
% section's own folder before one elsewhere. Files that tie stay in the order
% given.
%
% Parameters
%   folders: Folder of each file.
%   labels: ROI label in each file's name, from PARSE_HISTOLOGY_FILENAME.
%   stem: Stem of the section the files belong to. Its own folder has that name.
%   wantedLabel: Label to prefer. "" (the default) is how a section's first ROI
%     is written.
%
% Returns
%   order: Indices of the files as a column, best first.
%
% See also COMBINE_VALUES_CSV, BUILD_HISTOLOGY_IMAGE_CATALOG,
% HISTOLOGY_ROI_KEY.

arguments
    folders (:,1) string
    labels (:,1) string
    stem (1,1) string
    wantedLabel (1,1) string = ""
end

rank = zeros(numel(folders), 1);

for iFile = 1:numel(folders)
    % What follows a dot in a folder's name is part of the name.
    [~, folderName, afterDot] = fileparts(folders(iFile));

    rank(iFile) = 2 * (labels(iFile) ~= wantedLabel) + (folderName + afterDot ~= stem);
end

% SORT keeps the order of equal ranks.
[~, order] = sort(rank);

end
