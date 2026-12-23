function name = exportViewName(obj)
%EXPORTVIEWNAME Default file name, without extension, for Export View.
% Made of the subject, section, hemisphere and stain of the sections on screen,
% such as "SUBJ-ID-101_12_L_WFA". Where several sections are shown, the values
% that differ are joined with "-", or counted when there are too many to read.
% A section whose file name gave no subject is named by its file name.
%
% What is shown of them follows where it could be something else, so that
% exporting one channel after another does not offer to write each over the last:
% _ch2, _merge or _channels when there are several channels to choose from, and
% _profiles when the plot is alone.
%
% See also ONEXPORTVIEW.

name = "histology_view";

rows = obj.selectedRows();

if height(rows) == 0
    return
end

% Only the drawn tiles are in the picture, so only they are named.
rows = rows(1:min(height(rows), obj.maxTiles()), :);

subject = string(rows.SubjectID);
unparsed = ismissing(subject) | subject == "";
subject(unparsed) = string(rows.Stem(unparsed));

parts = [field_text(subject, "subjects"), ...
    field_text(rows.SectionID, "sections"), ...
    field_text(rows.Hemisphere, "hemispheres"), ...
    field_text(rows.Stain, "stains")];
parts = parts(parts ~= "");

if isempty(parts)
    return
end

% The fields come from file names and a pattern the user can edit, so anything
% Windows refuses in a file name is replaced.
name = regexprep(join(parts, "_"), '[<>:"/\\|?*\x00-\x1F]', "-") + shown_text(obj);

end

function text = shown_text(obj)
%SHOWN_TEXT The channel on screen, or that only the profile plot is.

text = "";

if ~obj.showImages()
    text = "_profiles";
elseif isscalar(obj.listedChannels())
    return
elseif obj.channelsSplit()
    text = "_channels";
elseif isnumeric(obj.ChannelDropDown.Value)
    text = "_ch" + obj.ChannelDropDown.Value;
else
    text = "_merge";
end

end

function text = field_text(values, noun)
%FIELD_TEXT The distinct values of one field, or how many there are.

values = string(values);
values = unique(values(~ismissing(values) & values ~= ""), "stable");

if numel(values) > 4
    text = numel(values) + noun;
else
    text = strjoin(values, "-");
end

end
