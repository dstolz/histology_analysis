function name = quoteSheetName(name)
%QUOTESHEETNAME Wrap a tab name in the quotes A1 notation needs.
%
%   gsheet.quoteSheetName("Sections")     returns "'Sections'"
%   gsheet.quoteSheetName("Bob's notes")  returns "'Bob''s notes'"
%
% Every name is quoted, not only one with a space or a hyphen. A bare name that
% happens to look like a cell, such as ECM26, can be read as that cell on the
% first tab, and quotes are always allowed.
%
% Parameters
%   name: Tab name. On its own, the quoted name is also the range of the whole
%     tab.
%
% See also GSHEET.A1RANGE, GSHEET.GETVALUES.

arguments
    name (1,1) string
end

name = "'" + replace(name, "'", "''") + "'";

end
