function renderProfilePlot(obj, ax)
%RENDERPROFILEPLOT Plot the profiles of the selected sections.
% The Channels choice says which channels are plotted, and with it what a
% color and a stroke stand for:
%
%   one channel, or an axes each   color is the section, stroke is the ROI
%   all on one plot, one section   color is the channel, stroke is the ROI
%   all on one plot, several       color is the section, stroke is the channel,
%                                  and a marker tells a section's ROIs apart
%
% So wherever several sections are drawn a trace is in the color of its tile,
% and with a single section, where there is nothing to match, the color goes to
% the channel: the one it has on the Colors row and in the merge. Images with one
% channel are always drawn the first way.
%
% The traces are read in one pass and drawn in another, with NORMALIZEPROFILES
% between them, because a normalization measured over all traces cannot be
% applied to the first one until the last one has been read. Reading and
% drawing in a single loop was what this did before there was anything to
% measure across the plot.
%
% A section whose brain surface has been marked gets a dashed rule at that
% depth in its own trace's color, on the same switch as the tick the tiles
% carry. Under "From brain surface" every rule lands on zero and they draw as
% one, which is exactly what that alignment is claiming.
%
% The axes say what they show: the title names the channel wherever the traces
% are all of one, the distance axis is in the unit READPROFILE found for the
% traces drawn, and a normalized intensity axis says what it was measured over.
%
% Parameters
%   ax: Axes to draw into. The browser's own profile axes when omitted;
%       ONOPENINFIGURE passes the axes of the figure it opens, so the plot
%       there is drawn by this same code rather than copied off the screen.
%       With an axes per channel this one takes channel 1, and the others are
%       added to the tiled layout it is in, which then has to be a flow layout
%       holding nothing else.
%
% See also ATTACHCONTEXTMENU, NORMALIZEPROFILES, ONOPENINFIGURE,
% READCHANNELPROFILES, RENDERSELECTION.

arguments
    obj
    ax = obj.ProfileAxes
end

remove_channel_axes(ax);

% Plain cla plus an explicit legend removal, rather than "cla reset", so the
% layout keeps managing the axes position.
cla(ax);
legend(ax, "off");
title(ax, "");

grid(ax, "on");
box(ax, "on");

allAxes = draw_profiles(obj, ax);

% Attached once, from the one place this function ends. The traces are drawn by
% a helper for exactly that reason: with the four early returns inline, every
% one of them would have had to remember to hand out the menu, and the path
% that plots nothing is the one most likely to be forgotten and the one where a
% right-click is most likely to be a request to change the layout. Axes in
% another figure go without; ATTACHCONTEXTMENU declines them.
for iAxes = 1:numel(allAxes)
    obj.attachContextMenu(allAxes(iAxes), "profile");
end

end

function remove_channel_axes(ax)
%REMOVE_CHANNEL_AXES Take away the axes an earlier drawing added beside this one.

linkaxes(ax, "off");

if isa(ax.Parent, "matlab.graphics.layout.TiledChartLayout")
    delete(findobj(ax.Parent.Children, "flat", Tag = "profileChannelPlot"));
end

end

function ax = add_channel_axes(first)
%ADD_CHANNEL_AXES Put another axes in the layout, looking like the first one.

ax = nexttile(first.Parent);
ax.Tag = "profileChannelPlot";
ax.XColor = first.XColor;
ax.YColor = first.YColor;

grid(ax, "on");
box(ax, "on");
xlabel(ax, first.XLabel.String);
ylabel(ax, first.YLabel.String);

end

function allAxes = draw_profiles(obj, ax)
%DRAW_PROFILES Plot the traces of each selected section, or say why there are
% none. Returns every axes drawn into, the one passed in first.

allAxes = ax;

% Set before the early returns, so an empty plot is still labelled for the
% normalization in force rather than for whatever the last selection used.
N = obj.normalizeProfiles(struct([]), ...
    Normalization = obj.profileNorm(), ...
    Distance = obj.profileDistance(), ...
    Scope = obj.profileScope());

xlabel(ax, distance_label(N, strings(1, 0)));
ylabel(ax, intensity_label(N));

if ~obj.showProfile()
    return
end

rows = obj.selectedRows();

if isempty(rows) || height(rows) == 0
    text(ax, 0.5, 0.5, empty_plot_message(height(obj.Catalog), height(obj.View)), ...
        Units = "normalized", ...
        HorizontalAlignment = "center", ...
        Interpreter = "none", ...
        Color = [0.4 0.4 0.4]);
    return
end

nDrawn = min(height(rows), max(1, round(obj.MaxTilesField.Value)));
wanted = obj.profileChannels();

[traces, missingLabels, remarks] = read_traces(obj, rows, nDrawn, wanted ~= "first");

if isempty(traces)
    text(ax, 0.5, 0.5, no_profile_message(missingLabels), ...
        Units = "normalized", ...
        HorizontalAlignment = "center", ...
        Interpreter = "none", ...
        Color = [0.4 0.4 0.4]);
    return
end

% All of them together, whatever axes they go on, so "All traces" pools a
% channel over the same sections on one plot as on several.
N = obj.normalizeProfiles(traces, ...
    Normalization = obj.profileNorm(), ...
    Distance = obj.profileDistance(), ...
    Scope = obj.profileScope());

% Before any other axes is added, because those take their labels from this one.
xlabel(ax, distance_label(N, unique([N.profiles.unit], "stable")));

channels = unique([N.profiles.channel]);
together = wanted == "overlay" && numel(channels) > 1;
apart = wanted == "separate" && numel(channels) > 1;

profiles = style_traces(obj, N.profiles, nDrawn, together);

% Whether the legend, described below, would hold too many names to be read.
isNamed = [profiles.channel] == channels(1) | (together && nDrawn == 1);
nNamed = sum(isNamed);
crowded = nNamed > 12;

if apart
    for iChannel = 1:numel(channels)
        if iChannel > 1
            allAxes(iChannel) = add_channel_axes(ax);
        end

        shown = profiles([profiles.channel] == channels(iChannel));
        draw_traces(obj, allAxes(iChannel), shown, crowded);
        title(allAxes(iChannel), channel_title(shown), ...
            Interpreter = "none", FontWeight = "normal", Color = ax.XColor);
    end

    % The same lines are on every axes, so they are read at one depth.
    linkaxes(allAxes, "x");
else
    draw_traces(obj, ax, profiles, crowded);

    if ~together
        title(ax, channel_title(profiles), ...
            Interpreter = "none", FontWeight = "normal", Color = ax.XColor);
    end
end

% The traces are named rather than the axes being asked what is on it, so the
% surface rules cannot end up in a legend that is meant to name traces. The
% axes of separate channels hold the same sections in the same strokes, so the
% first one's legend speaks for all of them.
%
% Several sections on a plot of all channels are named once each, by their
% first channel, and the title says which stroke is which channel: an entry per
% trace would make a legend taller than the plot, to repeat the same few names.
named = flip(findobj(ax, Type = "line"));

if together && nDrawn > 1
    named = named([profiles.channel] == channels(1));
    title(ax, stroke_key(profiles), Interpreter = "none", ...
        FontWeight = "normal", Color = ax.XColor);
end

if ~crowded
    legend(ax, named, Interpreter = "none", Location = "best", Box = "off");
end

% With a mixed selection the plotted traces alone would not reveal that some
% sections contributed nothing, or that some of them are sitting on their line
% start because no surface was ever marked on them, so both are stated on the
% axes rather than left to be inferred from a plot that looks complete.
lines = notes(missingLabels, remarks, N);

if crowded
    lines(end + 1, 1) = sprintf("%d names are too many for a legend: point at a trace for its name", ...
        nNamed);
end

if ~isempty(lines)
    text(ax, 0.99, 0.99, lines, ...
        Units = "normalized", ...
        HorizontalAlignment = "right", ...
        VerticalAlignment = "top", ...
        Interpreter = "none", ...
        FontSize = 8, ...
        Color = [0.4 0.4 0.4]);
end

end

function label = distance_label(N, units)
%DISTANCE_LABEL Name the distance axis, in the unit of the traces on it.
% The label comes with the unit of a calibrated image on it, which is taken off
% and replaced by what the traces are in. A percentage has no unit to replace.

label = N.xLabel;

if N.distance == "percent"
    return
end

label = replace(label, " (\mum)", "");

if isempty(units)
    return
end

if ~isscalar(units)
    label = label + " (mixed units)";
elseif units == "um"
    label = label + " (\mum)";
elseif units == "pixel"
    label = label + " (pixels)";
elseif units == "unknown"
    label = label + " (unit unknown)";
else
    % Whatever the image calls its unit is text, not markup.
    label = label + " (" + regexprep(units, "([\\_^{}])", "\\$1") + ")";
end

end

function label = intensity_label(N)
%INTENSITY_LABEL Name the intensity axis, and what it was normalized over.
% Traces each scaled to their own range cannot be compared in height and traces
% scaled together can, and the numbers on the axis look the same either way.

label = N.yLabel;

if N.normalization == "none"
    return
end

scope = lower(HistologyImageBrowser.ProfileScopeNames( ...
    HistologyImageBrowser.ProfileScopeCodes == N.scope));

if endsWith(label, ")")
    label = extractBefore(label, strlength(label)) + ", " + scope + ")";
else
    label = label + " (" + scope + ")";
end

end

function profiles = style_traces(obj, profiles, nDrawn, together)
%STYLE_TRACES Give each trace its color, stroke, marker, and legend entry.
% Set on the traces themselves, so an axes of one channel and a plot of all of
% them are drawn by the same code. TOGETHER is true when several channels share
% a plot, which is when the channel has to be told from the trace.

% The same colors the tiles are framed and titled in, from the same place, so
% a trace can be matched to its picture without counting positions.
sectionColors = HistologyImageBrowser.tileColors(nDrawn);
channelColors = obj.channelPlotColors([profiles.channel]);

% One stroke per ROI of a section, in the order the section lists them, so the
% same region draws the same way on every section that has it.
strokes = ["-", "--", ":", "-."];
markers = ["none", "o", "square", "^", "diamond", "v"];

pick = @(list, index) list(mod(index - 1, numel(list)) + 1);

for iTrace = 1:numel(profiles)
    T = profiles(iTrace);

    color = sectionColors(T.colorIndex, :);
    stroke = pick(strokes, T.strokeIndex);
    marker = "none";

    if together
        if nDrawn == 1
            T.label = T.label + "  " + T.channelName;
            color = channelColors(iTrace, :);
        else
            stroke = pick(strokes, T.channel);
            marker = pick(markers, T.strokeIndex);
        end
    end

    profiles(iTrace).label = T.label;
    profiles(iTrace).color = color;
    profiles(iTrace).stroke = stroke;
    profiles(iTrace).marker = marker;

    % A surface rule belongs to the line rather than to a channel of it, so on
    % a plot colored by channel it takes none of their colors.
    if together && nDrawn == 1
        profiles(iTrace).ruleColor = [0.35 0.35 0.35];
    else
        profiles(iTrace).ruleColor = color;
    end
end

end

function draw_traces(obj, ax, profiles, withNames)
%DRAW_TRACES Draw styled traces, and their surface rules, on one axes.
% WITHNAMES has each trace give its name when it is pointed at, for a plot that
% has no legend to give it.

hold(ax, "on");

for iTrace = 1:numel(profiles)
    T = profiles(iTrace);
    n = numel(T.distance);

    % A dozen markers a trace, enough to name it and too few to hide it.
    drawn = plot(ax, T.distance, T.intensity, ...
        LineWidth = 1.25, ...
        LineStyle = T.stroke, ...
        Color = T.color, ...
        Marker = T.marker, ...
        MarkerSize = 5, ...
        MarkerIndices = unique(round(linspace(1, n, min(n, 12)))), ...
        DisplayName = T.label);

    if withNames
        name_trace(drawn, T);
    end
end

% Drawn after the traces so a rule sits over the curve it belongs to.
if obj.ShowSurfaceCheck.Value
    draw_surface_rules(ax, profiles);
end

hold(ax, "off");

axis(ax, "tight");

end

function name_trace(drawn, T)
%NAME_TRACE Put a trace's name, and its channel, on its data tips.

n = numel(T.distance);

% A single value would be read as the name of a property of the line.
if n < 2
    return
end

name = T.label;

if ~contains(name, T.channelName)
    name = name + "  " + T.channelName;
end

tip = drawn.DataTipTemplate;
tip.Interpreter = "none";
tip.DataTipRows(1).Label = "Distance";
tip.DataTipRows(2).Label = "Intensity";
tip.DataTipRows(end + 1) = dataTipTextRow("Trace", repmat(name, n, 1));

end

function label = channel_title(profiles)
%CHANNEL_TITLE Name the channel of one axes.
% The same page can be a different stain in different sections, and then the
% title gives each of the names rather than one that is wrong for the rest.

label = join(unique([profiles.channelName], "stable"), " / ");

end

function key = stroke_key(profiles)
%STROKE_KEY Say which stroke is which channel.

strokeNames = ["solid", "dashed", "dotted", "dash-dot"];
channels = unique([profiles.channel]);
parts = strings(1, numel(channels));

for iChannel = 1:numel(channels)
    parts(iChannel) = strokeNames(mod(channels(iChannel) - 1, 4) + 1) + ": " ...
        + channel_title(profiles([profiles.channel] == channels(iChannel)));
end

key = join(parts, ",   ");

end

function lines = notes(missingLabels, remarks, N)
%NOTES Collect what the plot has to say about what is not on it, one line each.

lines = strings(0, 1);

% One trace per line. A mark that is there and was not used is not a missing one.
ofLine = N.profiles([N.profiles.channel] == 1);
needsRedoing = [ofLine.surfaceMessage] ~= "";
isUnmarked = isnan([ofLine.surface]) & ~needsRedoing;

if ~isempty(missingLabels)
    lines(end + 1, 1) = label_note("No profile", missingLabels);
end

% The lines a remark holds for are named together, after the remark.
if ~isempty(remarks)
    said = [remarks.text];
    texts = unique(said, "stable");

    for iText = 1:numel(texts)
        lines(end + 1, 1) = label_note(texts(iText), ...
            [remarks(said == texts(iText)).label]); %#ok<AGROW>
    end
end

units = unique([N.profiles.unit], "stable");

if N.distance ~= "percent" && ~isscalar(units)
    lines(end + 1, 1) = "Distances are in different units: " + join(units, ", ");
end

% Only under the alignment that needed a mark. Under every other distance
% mapping an unmarked section is not missing anything.
if N.distance == "surface" && any(isUnmarked)
    lines(end + 1, 1) = sprintf("%d line(s) not surface-marked, shown from the line start", ...
        sum(isUnmarked));
end

if any(needsRedoing)
    heading = "Surface mark not used, needs redoing";

    if N.distance == "surface"
        heading = heading + " (shown from the line start)";
    end

    lines(end + 1, 1) = label_note(heading, [ofLine(needsRedoing).label]);
end

% These keep their own values, so the intensity axis does not hold for them.
if N.nUnscaled > 0
    lines(end + 1, 1) = sprintf("%d trace(s) not scaled: no positive maximum or mean", ...
        N.nUnscaled);
end

end

function draw_surface_rules(ax, profiles)
%DRAW_SURFACE_RULES Rule each line at the depth its brain surface was marked.
% XLINE rather than a plotted pair of points, so the rule spans whatever the
% intensity axis turns out to be after the normalization has had it, and so it
% keeps spanning it if the axis is later zoomed.
%
% Once per line, however many of its channels are on these axes: they all cross
% the surface at the same depth.

[~, first] = unique([profiles.colorIndex; profiles.strokeIndex]', "rows");

for iProfile = reshape(first, 1, [])
    surface = profiles(iProfile).surface;

    if ~isscalar(surface) || ~isfinite(surface)
        continue
    end

    xline(ax, surface, ...
        LineStyle = "--", ...
        LineWidth = 1, ...
        Color = profiles(iProfile).ruleColor, ...
        Alpha = 0.9);
end

end

function [traces, missingLabels, remarks] = read_traces(obj, rows, nDrawn, everyChannel)
%READ_TRACES Collect the profiles that have data, and name the ones that do not.
% Each trace carries the color index, the stroke index, and the legend entry it
% earns, so the drawing pass never has to look at the catalog again -- which
% matters because NORMALIZEPROFILES returns a copy, and a copy that had to be
% lined back up against the rows by position would break the moment a row
% contributed nothing. With several ROIs to a section there is no one trace per
% row to line up against in the first place.
%
% With EVERYCHANNEL each ROI contributes a trace per channel of its image, and
% REMARKS says of which lines the other channels are missing or in doubt, and
% why. Without it only the values files are read, and no image's pixels: an
% image's header says how many channels it has, which is what names the first.
% Either way REMARKS names a line that was measured on an image not its own.

% Declared with its fields rather than as a bare empty struct, so the first
% append lands in an array that already has the shape it is growing.
traces = struct(distance = {}, intensity = {}, surface = {}, ...
    colorIndex = {}, strokeIndex = {}, label = {}, channel = {}, channelName = {}, ...
    unit = {}, surfaceMessage = {});
missingLabels = strings(0, 1);
remarks = struct(label = {}, text = {});
nMeasured = obj.ChannelProfileCache.Count;

for iRow = 1:nDrawn
    row = rows(iRow, :);
    keys = obj.roiKeysForRow(row);

    % A section with no ROI at all is named once, by itself: there is no key to
    % report it under, and listing it per missing ROI would report nothing.
    if isempty(keys)
        missingLabels(end + 1) = section_label(row); %#ok<AGROW>
        continue
    end

    for iKey = 1:numel(keys)
        P = obj.readProfile(row, keys(iKey));

        if ~P.hasData
            missingLabels(end + 1) = trace_label(obj, row, keys, keys(iKey)); %#ok<AGROW>
            continue
        end

        label = trace_label(obj, row, keys, keys(iKey));

        if P.imageNote ~= ""
            remarks(end + 1) = struct(label = label, text = P.imageNote); %#ok<AGROW>
        end

        if everyChannel
            [channels, note] = obj.readChannelProfiles(row, keys(iKey), P);

            if note ~= ""
                if isscalar(channels)
                    note = "Channel 1 only (" + note + ")";
                else
                    note = "Check the line (" + note + ")";
                end

                remarks(end + 1) = struct(label = label, text = note); %#ok<AGROW>
            end
        else
            channels = struct(page = 1, name = "", ...
                distance = double(P.distance(:)), intensity = double(P.intensity(:)));
        end

        % Channel 1 by itself is still named after its stain, because that is
        % what NORMALIZEPROFILES pools the traces of several sections by.
        if isscalar(channels)
            names = HistologyImageBrowser.channelNames(row.Stain, ...
                channel_count(naming_image(obj, row, keys(iKey))));
            channels.name = names(1);
        end

        % The surface rides along on the trace rather than being looked up
        % again at drawing time, for the same reason the color, the stroke, and
        % the label do: NORMALIZEPROFILES returns a copy, and anything that had
        % to be lined back up against the rows by position would break the
        % moment a row contributed nothing. It is per ROI, not per section:
        % each line crosses the surface at its own depth.
        for channel = channels
            traces(end + 1, 1) = struct( ...
                distance = channel.distance, ...
                intensity = channel.intensity, ...
                surface = double(P.surface), ...
                colorIndex = iRow, ...
                strokeIndex = iKey, ...
                label = label, ...
                channel = channel.page, ...
                channelName = channel.name, ...
                unit = P.unit, ...
                surfaceMessage = P.surfaceMessage); %#ok<AGROW>
        end
    end
end

% Measuring says it is busy, and not every caller has something to say after it.
nMeasured = obj.ChannelProfileCache.Count - nMeasured;

if nMeasured > 0 && obj.StatusLevel == "busy"
    obj.setStatus("Measured every channel under %d line(s).", nMeasured);
end

end

function imagePath = naming_image(obj, row, key)
%NAMING_IMAGE The image whose channels say what channel 1 of an ROI is called.
% The projection, which has every channel of the section, else the ROI's own.

imagePath = obj.measureImagePath(row);

if imagePath ~= string(row.ProjPath)
    imagePath = obj.measureImagePath(row, key);
end

end

function note = label_note(heading, labels)
%LABEL_NOTE Name the lines something is to be said about, abbreviating a long list.

if numel(labels) > 3
    note = sprintf("%s: %s and %d more", ...
        heading, join(labels(1:3), ", "), numel(labels) - 3);
    return
end

note = heading + ": " + join(labels, ", ");

end

function message = no_profile_message(missingLabels)
%NO_PROFILE_MESSAGE Name the sections that had nothing to plot.

if isempty(missingLabels)
    message = "No profile data for the current selection.";
    return
end

if numel(missingLabels) <= 4
    message = "No profile data for " + join(missingLabels, ", ") + ".";
    return
end

message = sprintf("No profile data for the %d selected sections.", numel(missingLabels));

end

function label = section_label(row)
%SECTION_LABEL Identify one section compactly enough for an axes annotation.

subject = replace(string(row.SubjectID), "SUBJ-ID-", "");

if subject == ""
    label = string(row.Stem);
    return
end

label = subject + " " + row.SectionID + " " + row.Hemisphere;

end

function label = trace_label(obj, row, keys, key)
%TRACE_LABEL Build a concise legend entry for one ROI of one section.
% The ROI is named only when naming it says something. A section with a single
% ROI still called by the letter it was filed under would otherwise add "(A)"
% to every entry in the legend while distinguishing nothing; a key that is a
% region's own name always earns its place, and so does any ROI on a section
% that has more than one.

label = section_label(row);

name = obj.roiName(key);

if isscalar(keys) && name == key && strlength(key) == 1
    return
end

label = label + " (" + name + ")";

end
