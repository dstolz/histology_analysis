function name = exportFileName(obj)
%EXPORTFILENAME File name Export View offers: what is on screen, in a word or two.
% The section's own stem, or how many sections there are, and the channel where
% there is a choice of one, so that exporting one view after another does not
% offer to write each over the last.
%
% See also ONEXPORTVIEW.

stems = obj.drawnStems();

if isempty(stems)
    name = "histology_view";
elseif isscalar(stems)
    name = stems;
else
    name = numel(stems) + "_sections";
end

if ~obj.showImages()
    name = name + "_profiles.png";
    return
end

channel = obj.ChannelDropDown.Value;

if numel(obj.ChannelDropDown.ItemsData) > 1
    if isnumeric(channel)
        name = name + "_ch" + channel;
    elseif obj.channelsSplit()
        name = name + "_channels";
    else
        name = name + "_merge";
    end
end

name = name + ".png";

end
