function menu = buildColormapMenu(obj, parent, pageOf)
%BUILDCOLORMAPMENU Add a Colormap submenu that sets one channel's colormap.
% The Display menu's acts on the channel the Colormap list does, and a tile's
% right-click menu on the channel of that tile, so which one it is has to be
% asked each time rather than read off the list. SYNCDISPLAYMENU checks the
% colormap in use and names the channel.
%
% Parameters
%   parent: Menu to add it to.
%   pageOf: Function handle returning the channel to act on, or NaN for none.
%
% See also SETCOLORMAP, COLORMAPPAGE, CLICKEDPAGE, SYNCDISPLAYMENU.

arguments
    obj
    parent
    pageOf (1,1) function_handle
end

menu = uimenu(parent, Text = "Colormap");
menu.UserData = pageOf;

for name = string(obj.ColormapDropDown.Items)
    uimenu(menu, Text = name, MenuSelectedFcn = @(~,~) obj.setColormap(pageOf(), name));
end

obj.DisplayMirrors(end + 1, 1) = struct( ...
    Kind = "colormap", ...
    Menu = menu, ...
    Controls = {{obj.ColormapDropDown}}, ...
    Label = "Colormap", ...
    Format = "");

end
