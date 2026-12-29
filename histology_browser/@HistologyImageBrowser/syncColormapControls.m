function syncColormapControls(obj)
%SYNCCOLORMAPCONTROLS Give each channel its own colormap list on the Colors row.
% The row has one list for every channel the selection holds, whichever of them
% is on screen, so a channel's color is changed in one place without choosing the
% channel first. The channels, their names and their colormaps all change with
% the selection and with its stain, so this runs wherever one of them does.
%
% A list is filled with the color its channel goes by: the solid color it is
% drawn in, or in the merge the one CHANNELCOLORS gives it. The same color is on
% the channel's histogram and on its trace, so the row is also their key. Each
% solid color in an open list is shown in itself.
%
% See also SETCOLORMAP, COLORMAPCHOICES, CHANNELCOLORS, BUILDCOLORMAPMENU.

pages = obj.listedChannels();
pages = pages(1:min(end, HistologyImageBrowser.MaxColorLists));

add_lists(obj, numel(pages));
nLists = numel(obj.ColormapDropDowns);

% Six lists fit the row when they are narrower and their channels are numbered.
listWidth = 120;

if numel(pages) > 4
    listWidth = 90;
end

widths = [repmat({"fit", listWidth}, 1, numel(pages)), ...
    repmat({0}, 1, 2 * (nLists - numel(pages))), {"1x"}];

if ~isequal(obj.ColorRow.ColumnWidth, widths)
    obj.ColorRow.ColumnWidth = widths;
end

for iList = 1:nLists
    shown = matlab.lang.OnOffSwitchState(iList <= numel(pages));
    obj.ColormapLabels(iList).Visible = shown;
    obj.ColormapDropDowns(iList).Visible = shown;
end

for page = pages
    name_channel(obj, page, numel(pages), listWidth);
    fill_list(obj, page);
end

end

function add_lists(obj, count)
%ADD_LISTS Make a label and a list for every channel up to COUNT that has none.
% They stay when a selection has fewer channels, hidden, for the next that has more.

for page = numel(obj.ColormapDropDowns) + 1:count
    label = uilabel(obj.ColorRow, Text = "");
    label.Layout.Row = 1;
    label.Layout.Column = 2 * page - 1;

    list = uidropdown(obj.ColorRow, ...
        Items = strings(1, 0), ...
        ValueChangedFcn = @(~, ~) obj.onColormapChanged(page));
    list.Layout.Row = 1;
    list.Layout.Column = 2 * page;

    % What an unfilled list looks like, to go back to.
    list.UserData = struct(Fill = list.BackgroundColor, Text = list.FontColor);

    obj.ColormapLabels(page) = label;
    obj.ColormapDropDowns(page) = list;
end

end

function name_channel(obj, page, count, listWidth)
%NAME_CHANNEL Name a list's channel, by its number where its name has no room.
% The label's column is sized to its text, so a long stain name would push the
% lists after it off the panel, which is about 900 px wide at the width the window
% opens at.

name = obj.channelLabel(page);
room = 900 / count - listWidth - 2 * obj.ColorRow.ColumnSpacing;
pixelsPerLetter = 7;

if pixelsPerLetter * strlength(name) > room
    name = "Ch " + page;
end

obj.ColormapLabels(page).Text = name;

end

function fill_list(obj, page)
%FILL_LIST Offer one channel's colormaps, and show the one in use.

list = obj.ColormapDropDowns(page);
[items, names] = obj.colormapChoices(page);

if ~isequal(string(list.Items), items) || ~isequal(string(list.ItemsData), names)
    offer(list, items, names, obj.channelColorNames(page, page));
end

map = obj.pageColormap(page);
list.Value = map;

merged = isequal(obj.ChannelDropDown.Value, "merge");

if merged || HistologyImageBrowser.isSolidColor(map)
    color = obj.channelColors(page);
    list.BackgroundColor = color;
    list.FontColor = text_color(color);
else
    list.BackgroundColor = list.UserData.Fill;
    list.FontColor = list.UserData.Text;
end

tooltip = "What " + obj.channelLabel(page) + " is drawn in. A solid color is also the " + ...
    "channel's color in the merge, the Contrast window and the profile plot. ";

if merged && page > HistologyImageBrowser.MaxMergedChannels
    tooltip = tooltip + "The merge adds up the first " + ...
        HistologyImageBrowser.MaxMergedChannels + " channels, so this one is not in it. ";
elseif merged
    tooltip = tooltip + "The merge adds solid colors, so " + items(1) + " is what this " + ...
        "channel gets there while it has none of its own. ";
end

list.Tooltip = tooltip + "An RGB composite keeps the colors it was exported in. " + ...
    "The choice is remembered for the stain on screen and comes back with it.";

end

function offer(list, items, names, automatic)
%OFFER Put the choices in a list, each solid color shown in itself.
% The first choice in the merge is the color the channel is given, AUTOMATIC. A
% map of many colors looks as it does in an unfilled list: left alone it would
% take the list's own fill, and gray would be offered on red.

% The styles go first: they are kept by position, and the list can get shorter.
styled = ismethod(list, "addStyle");

if styled
    removeStyle(list);
end

set(list, Items = items, ItemsData = num2cell(names), Value = names(1));

% Releases before R2023a cannot style the items of a list.
if ~styled
    return
end

for iItem = 1:numel(items)
    name = names(iItem);

    if startsWith(items(iItem), "auto")
        name = automatic;
    end

    look = list.UserData;

    if HistologyImageBrowser.isSolidColor(name)
        look.Fill = HistologyImageBrowser.solidColor(name);
        look.Text = text_color(look.Fill);
    end

    addStyle(list, uistyle(BackgroundColor = look.Fill, FontColor = look.Text), ...
        "item", iItem);
end

end

function color = text_color(fill)
%TEXT_COLOR Black or white, whichever is easier to read on a color.
% By the contrast ratio of the web accessibility guidelines, because the pure
% colors here are brighter to the eye than their numbers say: white on magenta or
% on red reads worse than black.

linear = ((fill + 0.055) / 1.055) .^ 2.4;
linear(fill <= 0.04045) = fill(fill <= 0.04045) / 12.92;
luminance = linear * [0.2126; 0.7152; 0.0722];

if 1.05 / (luminance + 0.05) > (luminance + 0.05) / 0.05
    color = [1 1 1];
else
    color = [0 0 0];
end

end
