function [files, roles] = bundle_files(baseFile)
%BUNDLE_FILES The files an export bundle writes under one base name.
% ROLES says what each is to the lab database's record of the export. The
% commands end in _view so that the script never takes the name of a function
% the figure happens to be called after.

[~, ~, ext] = fileparts(baseFile);

if ismember(lower(ext), [".pdf", ".png", ".csv", ".txt", ".m"])
    baseFile = extractBefore(baseFile, strlength(baseFile) - strlength(ext) + 1);
end

files = baseFile + [".pdf"; ".png"; "_long.csv"; "_sections.csv"; ...
    "_groups.csv"; "_summary.txt"; "_view.m"];
roles = ["figure"; "figure"; "derived"; "derived"; "derived"; "report"; "derived"];

end
