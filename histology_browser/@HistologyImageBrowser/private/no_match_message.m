function message = no_match_message()
%NO_MATCH_MESSAGE What to say when the filters leave no section.
% The status bar and the empty plot say the same.

message = "No sections match the current filters. Reset " + ...
    strtrim(HistologyImageBrowser.shortcutHint("resetFilters")) + " shows them all.";

end
