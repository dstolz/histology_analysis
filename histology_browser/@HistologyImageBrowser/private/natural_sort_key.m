function keys = natural_sort_key(values)
%NATURAL_SORT_KEY Text that sorts numbers inside it by size.
% Every run of digits is padded with zeros to one length, so "2B" comes before
% "10A". The key is for ordering only and is never shown.
%
% Parameters
%   values: String array. Missing and empty values come back as they are.
%
% Returns
%   keys: String array of the same size.
%
% See also CATALOGSORTORDER, APPLYFILTERS.

nDigits = 20;
keys = string(values);

for iValue = 1:numel(keys)
    if ismissing(keys(iValue))
        continue
    end

    [numbers, between] = regexp(char(keys(iValue)), '\d+', 'match', 'split');

    if isempty(numbers)
        continue
    end

    padded = pad(string(numbers), nDigits, "left", "0");
    text = string(between{1});

    for iNumber = 1:numel(numbers)
        text = text + padded(iNumber) + string(between{iNumber + 1});
    end

    keys(iValue) = text;
end

end
