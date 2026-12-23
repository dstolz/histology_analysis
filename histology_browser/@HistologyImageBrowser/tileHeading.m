function [title, label] = tileHeading(obj, row, imagePath, page, channelName)
%TILEHEADING What a tile's title says: the section, and what is shown of it.
% The section comes first, then the rendition when it is not the one chosen, then
% the channel when the file has more than one. RESOLVEIMAGEPATH falls back to
% another rendition for a section that lacks the chosen one, and a projection
% passing for a mid plane would be compared with real ones.
%
% DRAWIMAGETILE titles a tile from here, and REFRESHTILEIMAGES titles it again
% when the channel in it changes.
%
% Parameters
%   row: One catalog row.
%   imagePath: File the tile is drawn from, or "" when there is none.
%   page: Channel a side by side tile is fixed to, or NaN for a tile that
%       follows the Channel list.
%   channelName: Name of that channel, "" for none. A tile that follows the
%       Channel list works its own out.
%
% Returns
%   title: The whole title.
%   label: The title without the channel on a side by side tile, and the same as
%       the title on any other. The Adjust Contrast window heads its histogram
%       with it.
%
% See also DRAWIMAGETILE, REFRESHTILEIMAGES, CHANNELNAMES, RESOLVEIMAGEPATH.

arguments
    obj
    row table
    imagePath (1,1) string
    page (1,1) double = NaN
    channelName (1,1) string = ""
end

label = section_label(row) + rendition_note(obj, row, imagePath);
title = label;

if ~isnan(page)
    if channelName ~= ""
        title = label + " | " + channelName;
    end

    return
end

shown = obj.ChannelDropDown.Value;

if imagePath == "" || ~isnumeric(shown)
    return
end

nPages = HistologyImageBrowser.countPages(imagePath);

if nPages > 1 && shown <= nPages
    names = HistologyImageBrowser.channelNames(row.Stain, nPages);
    title = label + " | " + names(shown);
    label = title;
end

end

function label = section_label(row)
%SECTION_LABEL Build a compact identifying label for one section.

subject = replace(string(row.SubjectID), "SUBJ-ID-", "");

if subject == ""
    label = string(row.Stem);
else
    label = subject + " " + row.SectionID + " " + row.Hemisphere;

    if row.Stain ~= ""
        label = label + " " + row.Stain;
    end
end

% The plate is always stated, as "n/a" when unknown, so a section whose atlas
% assignment is simply missing cannot be mistaken for one never checked.
if isnan(row.AtlasPlate)
    label = label + " | plate n/a";
else
    label = label + sprintf(" | plate %g", row.AtlasPlate);
end

end

function note = rendition_note(obj, row, imagePath)
%RENDITION_NOTE Name the rendition drawn when it is not the one chosen.

note = "";

if imagePath == ""
    return
end

codes = ["proj", "mid", "composite", "raw"];
names = ["projection", "mid plane", "composite", "raw"];
paths = strings(1, 4);
fields = ["ProjPath", "MidPath", "CompositePath", "RawPath"];

for iField = 1:4
    path = string(row.(fields(iField)));

    if isscalar(path)
        paths(iField) = path;
    end
end

chosen = codes == string(obj.VariantDropDown.Value);
drawn = find(paths == imagePath, 1);

if ~any(chosen) || isempty(drawn) || paths(chosen) == imagePath
    return
end

note = " | " + names(drawn) + " (no " + names(chosen) + ")";

end
