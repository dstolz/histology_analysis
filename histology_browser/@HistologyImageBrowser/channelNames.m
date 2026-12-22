function names = channelNames(stain, nPages)
%CHANNELNAMES Name each channel of an image, after its stain where that is known.
% A stain label such as WFA-PV names one channel per part, so on a two-channel
% image page 1 is "Ch 1 (WFA)". The label is only used when it splits into
% exactly one name per page, so an unrelated hyphenated label never mislabels
% a channel; every other page is plainly "Channel 2". The Channel dropdown and
% the profile plot both name channels here, so they cannot disagree.
%
% Parameters
%   stain: The section's stain label.
%   nPages: How many channels the image has.
%
% Returns
%   names: 1-by-nPages string array.
%
% See also READCHANNELPROFILES, ONSELECTIONCHANGED.

arguments
    stain (1,1) string
    nPages (1,1) double
end

names = "Channel " + (1:nPages);

if ismissing(stain) || strtrim(stain) == ""
    return
end

parts = split(strtrim(stain), "-");

if numel(parts) ~= nPages
    return
end

named = (parts ~= "")';
names(named) = "Ch " + find(named) + " (" + parts(named)' + ")";

end
