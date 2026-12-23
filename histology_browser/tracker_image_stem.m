function stem = tracker_image_stem(entry, filenamePattern)
% tracker_image_stem
%   stem = tracker_image_stem(entry)
%   stem = tracker_image_stem(entry, filenamePattern)
%
% Reduce one Image Filename entry of the section tracker to the stem its image
% is matched on. Entries are typed by hand and may name a file this toolbox
% does not read ("..._1.nd2", "..._1_proj.jpg") or end in a dot, so any ending
% that looks like an extension is taken off, not only the ones
% PARSE_HISTOLOGY_FILENAME knows. An extension starts with a letter and has two
% to five characters: "Z2.5_260616_1" and "..._1.2" are kept whole.
%
% Whether the entry reads as a name is no guide to this, because the last field
% of the built-in convention can be "1.nd2".
%
% Parameters
%   entry: Text of the tracker cell. Blank and missing give "".
%   filenamePattern: Pattern for PARSE_HISTOLOGY_FILENAME.
%
% See also MATCH_TRACKER_ROW, PARSE_HISTOLOGY_FILENAME.

arguments
    entry (1,1) string
    filenamePattern (1,1) string = ""
end

stem = "";

if ismissing(entry)
    return
end

entry = regexprep(strtrim(entry), "\.([A-Za-z][A-Za-z0-9]{1,4})?$", "");

if entry == ""
    return
end

stem = parse_histology_filename(entry, pattern = filenamePattern).stem;

end
