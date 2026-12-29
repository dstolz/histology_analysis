function menu = buildColormapMenu(obj, parent, pagesOf)
%BUILDCOLORMAPMENU Add a Colormap submenu that sets the channels' colormaps.
% For one channel it holds the colormaps themselves, and for several a submenu
% for each channel, so no channel has to be chosen first. The Display menu's is
% about every channel the selection holds and a tile's right-click menu about
% those in that tile, so which ones they are has to be asked each time.
% SYNCDISPLAYMENU fills it in.
%
% Parameters
%   parent: Menu to add it to.
%   pagesOf: Function handle returning the channels to act on.
%
% See also SETCOLORMAP, COLORMAPCHOICES, CLICKEDPAGES, SYNCDISPLAYMENU.

arguments
    obj
    parent
    pagesOf (1,1) function_handle
end

menu = uimenu(parent, Text = "Colormap");

% What is on it now: the choices of each channel, and the menu each set is on.
menu.UserData = struct(PagesOf = pagesOf, Offered = {{}}, Menus = {{}});

obj.DisplayMirrors(end + 1, 1) = struct( ...
    Kind = "colormap", ...
    Menu = menu, ...
    Controls = {{}}, ...
    Label = "Colormap", ...
    Format = "");

end
