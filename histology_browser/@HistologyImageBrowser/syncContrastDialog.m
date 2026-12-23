function syncContrastDialog(obj, options)
%SYNCCONTRASTDIALOG Make the Adjust Contrast window agree with the settings
%and with the tiles on screen.
% The window holds no setting of its own, so this is how it learns of every
% change, whoever made it: a slider in the window itself, a percentile typed
% into the Display panel, a selection that put other sections on screen, a
% click that moved the marked tile. It does nothing while the window is shut.
%
% The histogram is of the marked tile -- the one the ROI controls act on, and
% the first tile when nobody has clicked one -- because a histogram pooled over
% a dozen sections would show a shape belonging to none of them, and under
% "Each tile" its black and white would be no tile's either. It has one series
% per channel of that tile (TILECHANNELS): one gray for a single channel or a
% composite kept in balance, one color per channel of the merge or per color of
% a composite stretched separately. Each series' lines are the points that
% channel is drawn with now, and its dashed curve the mapping they make with
% the gamma. The channel Black and White are set for is drawn in front, the
% others faded behind it. Counting the pixels is the costly part, so it is
% redone only when the tile, the channel or the RGB handling changes; dragging
% a slider moves the lines over the counts already made.
%
% Name-value arguments
%   Live: True during a slider drag. The sliders themselves are left alone, so
%       the thumb under the mouse is not pulled back to where the last
%       restretch put it, and the counts are not redone.
%
% See also ONADJUSTCONTRAST, SETCONTRAST, PAGECONTRASTLIMITS.

arguments
    obj
    options.Live (1,1) logical = false
end

if isempty(obj.ContrastWindow) || ~isvalid(obj.ContrastWindow)
    return
end

S = obj.contrastSettings();
source = histogram_source(obj, S);

if ~options.Live && obj.ContrastUi.SourceKey ~= source.Key
    count_histogram(obj, source, S);
end

chosen = sync_channels(obj);

ui = obj.ContrastUi;
gammas = arrayfun(@(s) HistologyImageBrowser.channelSettings(S, s.Key).Gamma, ui.Series);
limits = series_limits(obj, ui.Series, source.ImagePath, S);

% What the two sliders stand at: the points the chosen channel is drawn with,
% fixed or from the percentiles, or the first channel's under All channels.
index = find([ui.Series.Key] == chosen, 1);

if isempty(index)
    index = 1;
end

% The controls show the same channel's settings as the sliders.
if ~isempty(ui.Series)
    S = HistologyImageBrowser.channelSettings(S, ui.Series(index).Key);
end

if numel(limits) >= index && HistologyImageBrowser.isContrastRange(limits{index})
    shown = limits{index};
else
    shown = ui.DataRange;
end

sliderLimits = [min(ui.DataRange(1), shown(1)), max(ui.DataRange(2), shown(2))];

if ~(sliderLimits(2) > sliderLimits(1))
    sliderLimits(2) = sliderLimits(1) + 1;
end

obj.ContrastUi.ShownRange = shown;
obj.ContrastUi.SliderLimits = sliderLimits;

if ~options.Live
    set_slider(ui.BlackSlider, sliderLimits, shown(1));
    set_slider(ui.WhiteSlider, sliderLimits, shown(2));
    set_slider(ui.GammaSlider, ui.GammaSlider.Limits, log2(S.Gamma));
end

ui.BlackField.Value = shown(1);
ui.WhiteField.Value = shown(2);
ui.GammaField.Value = S.Gamma;

ui.ModeDropDown.Value = S.Mode;
ui.LowField.Value = S.Percentiles(1);
ui.HighField.Value = S.Percentiles(2);
ui.ScopeDropDown.Value = S.Scope;
ui.RgbDropDown.Value = S.Rgb;

% The percentile settings choose nothing while a fixed range is in force, so
% they are greyed the way the Display panel greys its two fields, and Auto is
% the way back to them. The RGB handling stays live: under a fixed range it
% decides whether a composite has one range or one for each color.
auto = S.Mode ~= "fixed";
state = matlab.lang.OnOffSwitchState(auto);
ui.LowField.Enable = state;
ui.HighField.Enable = state;
ui.ScopeDropDown.Enable = state;
ui.AutoButton.Enable = matlab.lang.OnOffSwitchState(~auto);

ui.Header.Text = source.Header;
ui.StainNote.Text = obj.contrastStainNote();

draw_histogram(ui, limits, gammas, sliderLimits, chosen);

end

function chosen = sync_channels(obj)
%SYNC_CHANNELS List the marked tile's channels, and settle which one the
%controls are for.
% With more than one there is also All channels, but the first channel, or side
% by side the one last clicked, is the one chosen until another is: a merge's
% channels are of unrelated brightness, and the sliders moving all of them at
% once is rarely what was meant. A choice the new tile still has is kept, so
% stepping through sections stays on one channel.

ui = obj.ContrastUi;
series = ui.Series;

if numel(series) > 1
    items = ["All channels", [series.Name]];
    data = ["all", [series.Key]];
elseif isscalar(series)
    items = series.Name;
    data = series.Key;
else
    items = "None";
    data = "all";
end

chosen = ui.Channel;

if ~ismember(chosen, data)
    chosen = data(min(2, numel(data)));
    clicked = [series.Page] == obj.colormapPage();

    if any(clicked)
        chosen = series(find(clicked, 1)).Key;
    end
end

ui.ChannelDropDown.Items = items;
ui.ChannelDropDown.ItemsData = num2cell(data);
ui.ChannelDropDown.Value = chosen;
ui.ChannelDropDown.Enable = matlab.lang.OnOffSwitchState(numel(series) > 1);

obj.ContrastUi.Channel = chosen;

end

function source = histogram_source(obj, S)
%HISTOGRAM_SOURCE The tile the histogram is of, and what its counts depend on.

source = struct(Stem = "", ImagePath = "", Key = "none", ...
    Header = "No section is on screen. Select one in the Sections table.");

if ~obj.showImages()
    source.Header = "This layout draws no tiles. Choose one under Profiles " + ...
        "that does to see a histogram.";
    return
end

stem = obj.activeRoiStem();
row = obj.rowForStem(stem);

if stem == "" || height(row) ~= 1
    return
end

imagePath = obj.resolveImagePath(row);

if imagePath == ""
    source.Header = "The marked section has no image file for this rendition.";
    return
end

source.Stem = stem;
source.ImagePath = imagePath;

% The key covers the selection, the rendition and the channel, which is
% everything that decides which pixels are counted; the RGB handling decides
% whether a composite is counted as one series or three.
source.Key = obj.channelRenderKey() + "|" + stem + "|" + S.Rgb;

label = tile_label(obj, stem);

if numel(obj.drawnStems()) > 1
    source.Header = "Histogram of the marked tile, " + label + ...
        ". Click another tile to see its own.";
else
    source.Header = "Histogram of " + label + ".";
end

end

function label = tile_label(obj, stem)
%TILE_LABEL What the tile's title calls the section, or its stem when it has none.
% Without the channel a side by side tile adds, since the histogram is of all
% of the section's channels.

label = HistologyImageBrowser.tileStamp(obj.tileAxes(stem), "Label", stem);

end

function count_histogram(obj, source, S)
%COUNT_HISTOGRAM Count the marked tile's pixels into one series per curve.
% The bins span every drawn tile rather than this one alone, which is also the
% range the sliders run over, so a fixed range can be set past this tile's
% brightest pixel to make room for a brighter section elsewhere on screen.
%
% Counts are shown on a log scale and scaled to a height of one. A section is
% mostly background, and on a linear scale the tissue would be a sliver along
% the bottom of one enormous bar.

series = struct(Key = {}, Name = {}, Color = {}, Page = {}, Plane = {}, Counts = {});
dataRange = drawn_range(obj);
edges = linspace(dataRange(1), dataRange(2), 257);

for channel = obj.tileChannels(source.ImagePath, S)
    raw = obj.loadDisplayImage(source.ImagePath, channel.Page);

    if channel.Plane > 0
        values = raw(:, :, channel.Plane);
    elseif size(raw, 3) == 3
        % A composite kept in balance is stretched by its brightest color at
        % each pixel, so that is what is counted.
        values = max(raw, [], 3);
    else
        values = raw;
    end

    series(end + 1) = make_series(channel, values, edges); %#ok<AGROW>
end

obj.ContrastUi.Series = series;
obj.ContrastUi.Centers = edges(1:end - 1) + diff(edges) / 2;
obj.ContrastUi.DataRange = dataRange;
obj.ContrastUi.SourceKey = source.Key;

end

function s = make_series(channel, values, edges)
%MAKE_SERIES One curve of the histogram: a channel, and its counts.

counts = histcounts(values(isfinite(values)), edges);
counts = log1p(counts);

if max(counts) > 0
    counts = counts / max(counts);
end

s = struct(Key = channel.Key, Name = channel.Name, Color = channel.Color, ...
    Page = channel.Page, Plane = channel.Plane, Counts = counts);

end

function range = drawn_range(obj)
%DRAWN_RANGE Lowest and highest intensity over every page every drawn tile shows.
% Starts at zero whatever the pages hold, so the black slider can always be
% taken right down to the bottom of the scale.

low = 0;
high = -Inf;

stems = obj.drawnStems();

for iStem = 1:numel(stems)
    row = obj.rowForStem(stems(iStem));

    if height(row) ~= 1
        continue
    end

    imagePath = obj.resolveImagePath(row);

    if imagePath == ""
        continue
    end

    for page = obj.displayPages(imagePath)
        raw = obj.loadDisplayImage(imagePath, page);
        values = raw(isfinite(raw));

        if isempty(values)
            continue
        end

        low = min(low, min(values));
        high = max(high, max(values));
    end
end

if ~(high > low)
    high = low + 1;
end

range = double([low high]);

end

function limits = series_limits(obj, series, imagePath, S)
%SERIES_LIMITS The black and white each curve's pixels are drawn with now.
% Asked of PAGECONTRASTLIMITS, the same function the tile is stretched by, so
% under "All tiles together" the lines are the pooled points and not this
% tile's own.

limits = cell(1, numel(series));

for iSeries = 1:numel(series)
    s = series(iSeries);
    raw = obj.loadDisplayImage(imagePath, s.Page);

    if isempty(raw)
        limits{iSeries} = [NaN NaN];
        continue
    end

    L = obj.pageContrastLimits(s.Page, raw, S);

    if s.Plane > 0 && size(L, 1) >= s.Plane
        limits{iSeries} = L(s.Plane, :);
    else
        limits{iSeries} = L(1, :);
    end
end

end

function draw_histogram(ui, limits, gammas, xLimits, chosen)
%DRAW_HISTOGRAM Draw the counts, the black and white lines, and the curve.
% The channel the sliders are for is drawn last and in full; the others are
% faded behind it, so it is plain which lines a drag will move. Under All
% channels every one is drawn in full.

ax = ui.Axes;
cla(ax);

if isempty(ui.Series)
    text(ax, 0.5, 0.5, "Nothing to measure", Units = "normalized", ...
        HorizontalAlignment = "center", Color = [0.45 0.45 0.45]);
    ax.XLim = xLimits;
    ax.YLim = [0 1.05];
    return
end

hold(ax, "on");

x = linspace(xLimits(1), xLimits(2), 256);

inFront = chosen == "all" | [ui.Series.Key] == chosen;
[~, order] = sort(inFront);

for iSeries = order
    s = ui.Series(iSeries);
    color = s.Color;
    alpha = 0.25;
    width = 1.5;

    if ~inFront(iSeries)
        color = 0.45 * color + 0.55;
        alpha = 0.10;
        width = 0.75;
    end

    area(ax, ui.Centers, s.Counts, ...
        FaceColor = color, ...
        FaceAlpha = alpha, ...
        EdgeColor = color, ...
        LineWidth = 0.75);

    L = limits{iSeries};

    if any(~isfinite(L))
        continue
    end

    plot(ax, x, HistologyImageBrowser.applyContrast(x, L, gammas(iSeries)), ...
        Color = color, LineStyle = "--", LineWidth = width - 0.25);
    xline(ax, L, Color = color, LineWidth = width);
end

hold(ax, "off");

ax.XLim = xLimits;
ax.YLim = [0 1.05];
ax.YTick = [];

end

function set_slider(slider, limits, value)
%SET_SLIDER Move a slider to a value, widening its track first when needed.
% Limits before Value, and the value pinned inside them, so neither assignment
% can find the other out of range.

slider.Limits = limits;
slider.Value = min(max(value, limits(1)), limits(2));

end
