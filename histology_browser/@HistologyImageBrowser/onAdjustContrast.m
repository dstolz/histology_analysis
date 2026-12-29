function onAdjustContrast(obj)
%ONADJUSTCONTRAST Open the Adjust Contrast window, or bring it forward.
% The Display panel has room for two percentiles and nothing else, and a pair
% of percentiles is not enough to work with: it stretches every section to its
% own extremes, which hides how bright one section was beside another, it has
% no way to lift faint staining without blowing out the bright, and it can say
% nothing at all about a composite. This window is where the rest lives:
%
%   - a histogram of the marked tile, one per channel in the channel's color,
%     with the black and white points drawn on it, the curve the pixels are
%     mapped through, and under it the colors they come out in;
%   - Channel, which everything below it is for: one channel, leaving the
%     others as they are drawn, or all of them;
%   - Black and White, which fix a range in image units, the same in every
%     tile, so sections are compared on the same scale;
%   - Gamma, for the dim end of the range;
%   - Auto, the percentiles, measured on each tile or over all of them;
%   - how an RGB composite is stretched: its colors together, keeping the
%     balance it was exported with, or each on its own.
%
% Whatever is set is remembered for the stain on screen, and the foot of the
% window says which stain that is.
%
% It stays on top of other windows, the way Fiji's Brightness/Contrast does,
% so it can sit over the corner of the browser while the tiles are worked on,
% and it is not modal: the browser goes on answering underneath it. The tiles
% follow a slider while it is dragged, restretched in place by
% REFRESHTILEIMAGES rather than rebuilt.
%
% The window keeps no setting of its own. Every control goes through
% SETCONTRAST, and SYNCCONTRASTDIALOG writes the settings back into the
% controls, so closing it loses nothing and the next one opens agreeing with
% the tiles. It closes with the browser.
%
% See also SETCONTRAST, SYNCCONTRASTDIALOG, CONTRASTLIMITS, APPLYCONTRAST.

if ~isempty(obj.ContrastWindow) && isvalid(obj.ContrastWindow)
    figure(obj.ContrastWindow);
    obj.syncContrastDialog();
    return
end

win = uifigure( ...
    Name = "Adjust Contrast", ...
    Position = window_position(obj), ...
    WindowStyle = "alwaysontop", ...
    Visible = "off", ...
    Tag = "HistologyContrastWindow");

win.CloseRequestFcn = @(~, ~) obj.closeContrastWindow();

ui = build_controls(obj, win);

% Deleting the browser's figure, by its close button or by anything else, takes
% the window with it, rather than leaving one on top of everything that adjusts
% a browser that is gone.
ui.Listener = addlistener(obj.Fig, "ObjectBeingDestroyed", ...
    @(~, ~) obj.closeContrastWindow());

obj.ContrastWindow = win;
obj.ContrastUi = ui;

obj.syncContrastDialog();
win.Visible = "on";

end

function ui = build_controls(obj, win)
%BUILD_CONTROLS Lay the window out and wire every control to SETCONTRAST.
% One grid, three columns -- a name, the control, its number -- with the
% histogram across the top taking whatever height the window is given.

grid = uigridlayout(win, [14 3]);
grid.ColumnWidth = {78, "1x", 76};
grid.RowHeight = {"fit", "1x", "fit", "fit", "fit", "fit", 2, "fit", "fit", "fit", "fit", ...
    "fit", "fit", "fit"};
grid.Padding = [10 10 10 10];
grid.RowSpacing = 6;
grid.ColumnSpacing = 8;

ui = struct();

ui.Header = uilabel(grid, Text = "", WordWrap = "on", FontColor = [0.30 0.30 0.30]);
place(ui.Header, 1, [1 3]);

ui.Axes = uiaxes(grid);
place(ui.Axes, 2, [1 3]);
style_axes(ui.Axes);

% -- Which channel the controls are for --------------------------------------
% A merge's channels are different stains of unrelated brightness, and one
% stretch for both would leave the dimmer one black, so each can have its own.
% SYNCCONTRASTDIALOG fills the list from the marked tile.
place(uilabel(grid, Text = "Channel"), 3, 1);

ui.ChannelDropDown = uidropdown(grid, ...
    Items = "None", ...
    ItemsData = {"all"}, ...
    ValueChangedFcn = @(src, ~) choose_channel(obj, string(src.Value)));
place(ui.ChannelDropDown, 3, [2 3]);
ui.ChannelDropDown.Tooltip = "Which channel the controls below are for. The others " + ...
    "stay as they are; All channels changes them together. With the channels side by " + ...
    "side, clicking one chooses it here too.";

% -- Where black and white sit ---------------------------------------------
[ui.BlackSlider, ui.BlackField] = level_row(grid, 4, "Black", ...
    "Intensity drawn as black in the channel chosen above, the same in every " + ...
    "tile. Moving it fixes the range.");
[ui.WhiteSlider, ui.WhiteField] = level_row(grid, 5, "White", ...
    "Intensity drawn as white in the channel chosen above, the same in every " + ...
    "tile. Moving it fixes the range.");

ui.BlackSlider.ValueChangingFcn = @(~, evt) move_level(obj, 1, evt.Value);
ui.BlackSlider.ValueChangedFcn = @(src, ~) set_level(obj, 1, src.Value, false);
ui.BlackField.ValueChangedFcn = @(src, ~) set_level(obj, 1, src.Value, false);
ui.WhiteSlider.ValueChangingFcn = @(~, evt) move_level(obj, 2, evt.Value);
ui.WhiteSlider.ValueChangedFcn = @(src, ~) set_level(obj, 2, src.Value, false);
ui.WhiteField.ValueChangedFcn = @(src, ~) set_level(obj, 2, src.Value, false);

% -- Gamma -------------------------------------------------------------------
% The slider runs in log2 of the gamma, so 0.5 and 2 sit the same distance
% either side of 1 and the useful middle of the range is not squeezed into the
% left end of the track.
place(uilabel(grid, Text = "Gamma"), 6, 1);

gammaLimits = HistologyImageBrowser.GammaLimits;
ticks = [0.1 0.25 0.5 1 2 4 10];
ticks = ticks(ticks >= gammaLimits(1) & ticks <= gammaLimits(2));

ui.GammaSlider = uislider(grid, ...
    Limits = log2(gammaLimits), ...
    Value = 0, ...
    MajorTicks = log2(ticks), ...
    MajorTickLabels = string(ticks), ...
    MinorTicks = []);
place(ui.GammaSlider, 6, 2);
ui.GammaSlider.Tooltip = "Below 1 lifts faint staining; above 1 deepens it. " + ...
    "Black and white stay where they are.";

ui.GammaField = uieditfield(grid, "numeric", ...
    Limits = gammaLimits, ...
    Value = 1, ...
    ValueDisplayFormat = "%.2f");
place(ui.GammaField, 6, 3);
ui.GammaField.Tooltip = ui.GammaSlider.Tooltip;

ui.GammaSlider.ValueChangingFcn = @(~, evt) move_gamma(obj, 2 ^ evt.Value);
ui.GammaSlider.ValueChangedFcn = @(src, ~) change(obj, Gamma = 2 ^ src.Value);
ui.GammaField.ValueChangedFcn = @(src, ~) change(obj, Gamma = src.Value);

% Row 7 is a thin gap between the levels and the settings that choose them.

% -- How the points are chosen ---------------------------------------------
place(uilabel(grid, Text = "Method"), 8, 1);

ui.ModeDropDown = uidropdown(grid, ...
    Items = HistologyImageBrowser.ContrastModeNames, ...
    ItemsData = num2cell(HistologyImageBrowser.ContrastModeCodes), ...
    ValueChangedFcn = @(src, ~) change(obj, Mode = string(src.Value)));
place(ui.ModeDropDown, 8, [2 3]);
ui.ModeDropDown.Tooltip = "Auto takes black and white from the percentiles below; " + ...
    "a fixed range uses Black and White as set.";

place(uilabel(grid, Text = "Percentiles"), 9, 1);

percentRow = uigridlayout(grid, [1 4]);
percentRow.ColumnWidth = {64, "fit", 64, "1x"};
percentRow.RowHeight = {"fit"};
percentRow.Padding = [0 0 0 0];
percentRow.ColumnSpacing = 6;
place(percentRow, 9, [2 3]);

ui.LowField = uieditfield(percentRow, "numeric", Limits = [0 100], ValueDisplayFormat = "%g%%");
place(ui.LowField, 1, 1);
place(uilabel(percentRow, Text = "to"), 1, 2);
ui.HighField = uieditfield(percentRow, "numeric", Limits = [0 100], ValueDisplayFormat = "%g%%");
place(ui.HighField, 1, 3);

ui.LowField.Tooltip = "Percentile drawn as black. The Display panel shows the same two.";
ui.HighField.Tooltip = "Percentile drawn as white. The Display panel shows the same two.";
ui.LowField.ValueChangedFcn = @(~, ~) set_percentiles(obj);
ui.HighField.ValueChangedFcn = @(~, ~) set_percentiles(obj);

place(uilabel(grid, Text = "Measured on"), 10, 1);

ui.ScopeDropDown = uidropdown(grid, ...
    Items = HistologyImageBrowser.ContrastScopeNames, ...
    ItemsData = num2cell(HistologyImageBrowser.ContrastScopeCodes), ...
    ValueChangedFcn = @(src, ~) change(obj, Scope = string(src.Value)));
place(ui.ScopeDropDown, 10, [2 3]);
ui.ScopeDropDown.Tooltip = "Each tile fills the range on its own. All tiles together " + ...
    "share one pair of points, so a dimmer section looks dimmer.";

place(uilabel(grid, Text = "RGB images"), 11, 1);

ui.RgbDropDown = uidropdown(grid, ...
    Items = HistologyImageBrowser.ContrastRgbNames, ...
    ItemsData = num2cell(HistologyImageBrowser.ContrastRgbCodes), ...
    ValueChangedFcn = @(src, ~) obj.setContrast(Rgb = string(src.Value)));
place(ui.RgbDropDown, 11, [2 3]);
ui.RgbDropDown.Tooltip = "For composites and other RGB files. Keeping the balance " + ...
    "stretches the three colors together, with one range; stretching each brings " + ...
    "up a dim stain, and gives each color a range of its own.";

% -- Buttons -----------------------------------------------------------------
buttonRow = uigridlayout(grid, [1 4]);
buttonRow.ColumnWidth = {"fit", "fit", "1x", "fit"};
buttonRow.RowHeight = {"fit"};
buttonRow.Padding = [0 0 0 0];
buttonRow.ColumnSpacing = 8;
place(buttonRow, 12, [1 3]);

ui.AutoButton = uibutton(buttonRow, "push", Text = "Auto", ...
    Icon = browser_icon("wand"), ...
    ButtonPushedFcn = @(~, ~) change(obj, Mode = "percentile"));
place(ui.AutoButton, 1, 1);
ui.AutoButton.Tooltip = "Go back to the percentiles, leaving the fixed range set for later.";

ui.ResetButton = uibutton(buttonRow, "push", Text = "Reset", ...
    Icon = browser_icon("restore"), ...
    ButtonPushedFcn = @(~, ~) reset_contrast(obj));
place(ui.ResetButton, 1, 2);
ui.ResetButton.Tooltip = sprintf("Put the chosen channel back to auto, %g to %g " + ...
    "percentile of each tile, gamma 1, and no fixed range. Choose All channels to " + ...
    "reset every one.", ...
    HistologyImageBrowser.DefaultContrastPercentiles);

ui.CloseButton = uibutton(buttonRow, "push", Text = "Close", ...
    Icon = browser_icon("cancel"), ...
    ButtonPushedFcn = @(~, ~) obj.closeContrastWindow());
place(ui.CloseButton, 1, 4);

% Whose contrast this is. CONTRASTSTAINNOTE writes it at every sync, because
% the selection decides it and can move while the window is open.
ui.StainNote = uilabel(grid, ...
    Text = "", ...
    WordWrap = "on", ...
    FontColor = [0.30 0.30 0.30], ...
    FontSize = 11);
place(ui.StainNote, 13, [1 3]);

ui.Note = uilabel(grid, ...
    Text = "Changes the picture only. Profiles are always measured from the " + ...
        "original pixels.", ...
    WordWrap = "on", ...
    FontColor = [0.40 0.40 0.40], ...
    FontSize = 11);
place(ui.Note, 14, [1 3]);

% What the histogram was last counted from, which channel the controls are for,
% and the state of a slider drag. SYNCCONTRASTDIALOG fills the first group in,
% CHOOSE_CHANNEL the second, and MOVE_LEVEL and MOVE_GAMMA keep the third.
ui.SourceKey = "";
ui.Series = struct(Key = {}, Name = {}, Color = {}, Page = {}, Plane = {}, Counts = {});
ui.Centers = zeros(1, 0);
ui.DataRange = [0 1];
ui.Channel = "";
ui.ShownRange = [0 1];
ui.SliderLimits = [0 1];
ui.LastLive = tic;
ui.LiveBusy = false;

end

function [slider, field] = level_row(grid, row, name, tooltip)
%LEVEL_ROW Lay out one level: its name, a slider, and the number it is at.
% The slider has no ticks. Its range is the image's own, which runs to tens of
% thousands on a 16-bit page and would crowd the track with labels, and the
% histogram right above it already shows the scale.

place(uilabel(grid, Text = name), row, 1);

slider = uislider(grid, Limits = [0 1], Value = 0, MajorTicks = [], MinorTicks = []);
place(slider, row, 2);
slider.Tooltip = tooltip;

field = uieditfield(grid, "numeric", Value = 0, ValueDisplayFormat = "%.6g");
place(field, row, 3);
field.Tooltip = tooltip;

end

function style_axes(ax)
%STYLE_AXES Make the histogram axes a picture to read rather than to explore.

ax.Toolbar.Visible = "off";
disableDefaultInteractivity(ax);
ax.YTick = [];
ax.Box = "on";
ax.FontSize = 9;
ax.XLabel.String = "Intensity (image units)";

end

function set_level(obj, index, value, live)
%SET_LEVEL Move black (1) or white (2) to a value, keeping the other where it is.
% For the channel chosen in the window, or for all of them. The other point is
% read off what the window shows rather than off the settings, because in Auto
% the settings hold no range at all: the first move of either slider fixes the
% range at the picture as it stands, with only the one point moved.

if isempty(obj.ContrastWindow) || ~isvalid(obj.ContrastWindow)
    return
end

ui = obj.ContrastUi;

range = ui.ShownRange;
range(index) = value;
range = keep_apart(range, index, ui.SliderLimits);

change(obj, Mode = "fixed", Range = range, Live = live);

end

function change(obj, varargin)
%CHANGE Make a change through SETCONTRAST, for the channel chosen in the window.

channel = obj.ContrastUi.Channel;

if channel == ""
    channel = "all";
end

obj.setContrast(varargin{:}, Channel = channel);

end

function choose_channel(obj, key)
%CHOOSE_CHANNEL Point the controls at another channel, or at all of them.
% Changes no setting: the controls move to that channel's and its histogram
% comes forward. Side by side it is the same choice as clicking the channel, so
% the Display panel's percentiles move to it too.

if isempty(obj.ContrastWindow) || ~isvalid(obj.ContrastWindow)
    return
end

obj.ContrastUi.Channel = key;

series = obj.ContrastUi.Series;
series = series([series.Key] == key);

if obj.channelsSplit() && ~isempty(series) && ~obj.RoiPlacing
    obj.setRoiTarget(obj.activeRoiStem(), series(1).Page);
end

obj.syncContrastDialog();

end

function range = keep_apart(range, moved, limits)
%KEEP_APART Push the other point along when one is dragged past it.
% The way Fiji's minimum and maximum behave: a black dragged over the white
% carries the white up with it, rather than being refused or crossing over into
% a range that maps nothing.

gap = max(diff(limits) / 1000, 1e-9);

if range(2) - range(1) >= gap
    return
end

if moved == 1
    range(2) = range(1) + gap;
else
    range(1) = range(2) - gap;
end

end

function move_level(obj, index, value)
%MOVE_LEVEL Follow black or white while its slider is being dragged.

if ~live_due(obj)
    return
end

mark_live(obj, true);
finish = onCleanup(@() mark_live(obj, false));

set_level(obj, index, value, true);

end

function move_gamma(obj, gamma)
%MOVE_GAMMA Follow the gamma while its slider is being dragged.

if ~live_due(obj)
    return
end

mark_live(obj, true);
finish = onCleanup(@() mark_live(obj, false));

change(obj, Gamma = gamma, Live = true);

end

function due = live_due(obj)
%LIVE_DUE True when a drag has waited long enough since the last restretch.
% A slider reports many times a second and a grid of tiles cannot be
% restretched that often, so moves are dropped until LIVECONTRASTINTERVAL has
% passed since the last restretch finished -- finished, not started, or a
% restretch slower than the interval would run back to back with the queue of
% moves behind it and fall further behind the mouse. The release is never
% dropped: it arrives as a ValueChanged, which does not come through here.

due = false;

if isempty(obj.ContrastWindow) || ~isvalid(obj.ContrastWindow)
    return
end

ui = obj.ContrastUi;

if ui.LiveBusy
    return
end

due = toc(ui.LastLive) >= HistologyImageBrowser.LiveContrastInterval;

end

function mark_live(obj, busy)
%MARK_LIVE Note a live restretch starting or finishing.
% The restretch ends in a DRAWNOW, which is a point at which the next queued
% move could run inside this one; the busy flag turns it away.

if isempty(obj.ContrastWindow) || ~isvalid(obj.ContrastWindow)
    return
end

obj.ContrastUi.LiveBusy = busy;

if ~busy
    obj.ContrastUi.LastLive = tic;
end

end

function set_percentiles(obj)
%SET_PERCENTILES Take both percentile fields as one change.

ui = obj.ContrastUi;
change(obj, Percentiles = [ui.LowField.Value, ui.HighField.Value]);

end

function reset_contrast(obj)
%RESET_CONTRAST Put the chosen channel back to how the browser draws it when
% nothing is set. Under All channels every channel's settings go, not only those
% on screen, so nothing set earlier comes back the next time another is shown.
% A composite is reset whole, whichever of its colors is chosen.

channel = HistologyImageBrowser.contrastKey(obj.ContrastUi.Channel);
defaults = { ...
    "Mode", "percentile", ...
    "Range", [NaN NaN], ...
    "Channel", channel, ...
    "Percentiles", HistologyImageBrowser.DefaultContrastPercentiles, ...
    "Scope", "each", ...
    "Gamma", 1};

if ismember(channel, ["all", "rgb"])
    defaults = [defaults, {"Rgb", "linked"}];
end

obj.setContrast(defaults{:});

end

function position = window_position(obj)
%WINDOW_POSITION Beside the browser when the screen has room, over its right
% edge when it does not, and level with its top either way.

width = 400;
height = 660;

browser = obj.Fig.Position;
screen = browser_monitor(browser);

gap = 8;
x = browser(1) + browser(3) + gap;

if x + width > screen(1) + screen(3)
    x = browser(1) + browser(3) - width - 2 * gap;
end

y = browser(2) + browser(4) - height;

% Never below the bottom of the screen, which a short browser window would
% otherwise put the bottom of this one past.
y = max(y, screen(2) + 40);

position = [x, y, width, height];

end

function screen = browser_monitor(browser)
%BROWSER_MONITOR The monitor the middle of the browser window is on.

monitors = get(groot, "MonitorPositions");
screen = monitors(1, :);

center = browser(1:2) + browser(3:4) / 2;

for iMonitor = 1:size(monitors, 1)
    m = monitors(iMonitor, :);

    if center(1) >= m(1) && center(1) < m(1) + m(3) ...
            && center(2) >= m(2) && center(2) < m(2) + m(4)
        screen = m;
        return
    end
end

end

function place(component, row, column)
%PLACE Assign an explicit grid position to a component.

component.Layout.Row = row;
component.Layout.Column = column;

end
