function file = browser_icon(name)
%BROWSER_ICON Path of one of the browser's button and toolbar icons.
%   file = BROWSER_ICON(name) names the SVG file histology_browser/icons/<name>.svg,
%   ready to give a button or toolbar tool as its Icon.
%
% The icons are drawn by histology_browser/icons/make_icons.py, which says what
% each colour stands for, and are committed beside it. A file that is missing
% comes back as "", the Icon of a button with none, so a checkout without the
% icons still opens the window, only with plain buttons.
%
% Parameters
%   name: Icon name, the file name without its extension, e.g. "save".
%
% Returns
%   file: Full path of the icon, or "" when there is no such file.

arguments
    name (1,1) string
end

persistent folder

if isempty(folder)
    % private -> @HistologyImageBrowser -> histology_browser
    here = fileparts(mfilename("fullpath"));
    folder = fullfile(fileparts(fileparts(here)), "icons");
end

file = string(fullfile(folder, name + ".svg"));

if ~isfile(file)
    file = "";
end

end
