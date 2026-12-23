function message = empty_plot_message(nLoaded, nShown)
%EMPTY_PLOT_MESSAGE What the plot area says when no section is selected.
%
% Parameters
%   nLoaded: Sections in the catalog.
%   nShown: Sections that pass the filters.

if nLoaded == 0
    message = join(["No dataset loaded.", ...
        "1. Dataset > Root Folder: choose the folder that holds your sections.", ...
        "2. Press Load " + strtrim(HistologyImageBrowser.shortcutHint("loadDataset")) + "."], ...
        newline);
elseif nShown == 0
    message = no_match_message();
else
    message = "Select a section in the table at the left.";
end

end
