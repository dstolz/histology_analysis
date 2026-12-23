function drawRoiOverlay(obj, ax, row, tileColor)
%DRAWROIOVERLAY Draw every line ROI of one section and, optionally, its profile.
%
% A section may carry several ROIs, one per region measured across it. All of
% them are drawn, and each is captioned with what it is called, because a tile
% showing two lines and no names says only that two things were measured.
%
% The profile in a *values.csv file is the mean intensity across the full line
% width at each step along the line, so the shaded overlay is drawn as a strip
% of quads spanning that width rather than as a thin line. That keeps the
% picture honest about which pixels each sample actually came from.
%
% The line and the band outline are stroked by ROISTATESTYLE, so how an ROI
% stands against the .roi file beside it -- read from disk, being edited,
% edited and not yet written, or just written -- is readable off the tile.
%
% The band can also be ruled with an optional grid. It is drawn in the band's
% own rotated frame rather than the axes', because the only thing anyone wants
% to know from it is whether the band is square to the boundary it is being
% aimed at, and an axis-aligned grid cannot answer that.
%
% A section whose brain surface has been marked gets a tick across the band at
% that point, square to the line. It is drawn on every tile rather than only on
% the one being edited, because the whole reason to mark a surface is to line
% sections up against each other, and a grid of tiles is where that is judged.
%
% The shading is of the channel the tile shows. A merge or a composite shows
% several at once, so there it is channel 1, the one in the values file, and the
% tile says so.
%
% Nothing is drawn on a tile that is not in the pixels of the image the ROIs are
% measured on; DRAWIMAGETILE has said why on the tile.
%
% See also ROISTATESTYLE, REFRESHTILEOVERLAY, REFRESHROIOVERLAY,
% BUILDDISPLAYPANEL, ATTACHCONTEXTMENU.

% Every overlay object is tagged so a drag can replace just these graphics
% without redrawing, and so rereading, the image underneath them.
if ~HistologyImageBrowser.tileStamp(ax, "Measured", true)
    return
end

keys = obj.roiKeysForRow(row);

if isempty(keys)
    return
end

[page, isColor] = shown_channel(obj, ax);
shadings = strings(1, numel(keys));

badges = strings(0, 1);
badgeStyles = {};

for iKey = 1:numel(keys)
    [style, shadings(iKey)] = draw_one_roi(obj, ax, row, tileColor, keys(iKey), page);

    if isempty(style) || style.Badge == ""
        continue
    end

    badges(end + 1, 1) = style.Badge; %#ok<AGROW>
    badgeStyles{end + 1} = style; %#ok<AGROW>
end

label_states(ax, badges, badgeStyles);
note_shading(obj, ax, row, shadings, page, isColor);

end

function [page, isColor] = shown_channel(obj, ax)
%SHOWN_CHANNEL Channel a tile's ROIs are shaded by, and whether it is in color.
% A picture in color shows every channel, or a file's own three, so no one of
% them is the channel of the tile and the first stands in.

picture = findobj(ax, Type = "image", Tag = "tilePicture");
isColor = isscalar(picture) && size(picture.CData, 3) == 3;
page = 1;

if isColor
    return
end

fixedPage = HistologyImageBrowser.tilePage(ax);
chosen = obj.ChannelDropDown.Value;

if ~isnan(fixedPage)
    page = fixedPage;
elseif isnumeric(chosen)
    page = double(chosen);
end

end

function note_shading(obj, ax, row, shadings, page, isColor)
%NOTE_SHADING Say which channel the shading is of where the picture does not.
% Also where the channel on screen has no profile to shade with, because an
% unshaded band would otherwise read as the switch having failed. It is under the
% title, because the scale bar has the bottom right corner and the note on
% missing metadata the bottom left.

if isColor && any(shadings == "drawn")
    nPages = HistologyImageBrowser.countPages(obj.measureImagePath(row));
    names = HistologyImageBrowser.channelNames(row.Stain, nPages);
    note = "ROI shaded by " + names(1);
elseif any(shadings == "missing")
    note = "ROI not shaded: no profile of " + obj.channelLabel(page);
else
    return
end

text(ax, 0.02, 0.88, note, ...
    Units = "normalized", ...
    HorizontalAlignment = "left", ...
    VerticalAlignment = "top", ...
    Interpreter = "none", ...
    FontSize = 8, ...
    Color = [0.95 0.95 0.95], ...
    BackgroundColor = [0.09 0.09 0.09], ...
    Margin = 2, ...
    Tag = "roiOverlay", ...
    UserData = "roiShadingNote");

end

function [P, isMissing] = shading_profile(obj, row, key, page)
%SHADING_PROFILE Profile of one channel under one ROI, to shade its band with.
% ISMISSING is true when the ROI has a profile but not in this channel.

P = obj.readProfile(row, key);
isMissing = false;

if ~P.hasData || page == 1
    return
end

% Measuring says it is busy, and not every caller has something to say after
% it, so what the status bar said before is put back.
level = obj.StatusLevel;
message = string(obj.StatusLabel.Text);

channels = obj.readChannelProfiles(row, key, P);

if obj.StatusLevel == "busy" && level ~= "busy"
    obj.pushStatus(level, message);
end

channel = channels([channels.page] == page);

if isempty(channel)
    P.hasData = false;
    isMissing = true;
    return
end

P.distance = channel.distance;
P.intensity = channel.intensity;

end

function [style, shading] = draw_one_roi(obj, ax, row, tileColor, key, page)
%DRAW_ONE_ROI Draw one ROI's band, shading, line, and caption.
% Returns the style it was drawn in, or [] when nothing was drawn, so the
% caller can collect the badges and stack them rather than let two ROIs in
% different states write over each other in the same corner of the tile. SHADING
% says what became of the intensity shading: "drawn", "missing" when channel PAGE
% has no profile under this line, or "".

style = [];
shading = "";

R = obj.roiForRow(row, key);

if ~R.isValid || ~R.isLine
    return
end

wantsRoi = obj.ShowRoiCheck.Value;
wantsShading = obj.ColorByIntensityCheck.Value;

% A line being dragged has nothing measured under it yet, so the band is left
% fully transparent until the mouse comes up and the new profile is read.
if R.isEditing && obj.RoiEditDragging
    wantsShading = false;
end

% While a line is being edited its width is one of the things being set, so
% the band is outlined and labelled whether or not the overlay is switched on.
wantsBand = obj.ShowBandCheck.Value || R.isEditing;

% The grid answers one question -- is the band square to the boundary it is
% aimed at -- and that is asked of a line already on disk as often as of one
% being placed: a band drawn on an earlier pass is checked the same way before
% its profile is trusted. So the checkbox alone says whether a line is ruled,
% and it rules every ROI on the view rather than only the one under edit. It
% still rules a band that is drawn, because the rules are interior ones and
% read as unbounded without the outline: turning the band off takes the grid
% with it rather than leaving the band on screen against its own switch.
wantsGrid = wantsBand && obj.ShowBandGridCheck.Value;

% The mark has a switch of its own rather than following the line's, because a
% surface is a different question from where the band sits: comparing a run of
% sections by depth wants the ticks with the pictures behind them clear, and
% aiming a band wants the band without a tick across it.
wantsSurface = obj.ShowSurfaceCheck.Value && isfinite(R.surface);

if ~(wantsRoi || wantsBand || wantsShading || wantsSurface)
    return
end

geometry = line_geometry(R);
style = HistologyImageBrowser.roiStateStyle(R.state, tileColor);

if wantsShading
    [P, isMissing] = shading_profile(obj, row, key, page);

    if P.hasData
        draw_intensity_strip(ax, geometry, P);
        shading = "drawn";
    elseif isMissing
        shading = "missing";
    end
end

if wantsBand && geometry.halfWidth > 0
    % Ruled before the outline so the outline, the line, and the drag handles
    % all sit above the grid rather than being broken up by it.
    if wantsGrid
        draw_band_grid(ax, geometry, style);
    end

    corners = band_corners(geometry);

    plot(ax, corners(:, 1), corners(:, 2), ...
        LineStyle = style.BandLineStyle, ...
        LineWidth = style.BandLineWidth, ...
        Color = style.Color, ...
        Tag = "roiOverlay");

    if R.isEditing
        label_band(ax, geometry, style, obj.describeRoiWidth(R.strokeWidth));
    end
end

% While the ROI is being edited the draggable line is the line, so drawing a
% second one over it would only make the handles harder to grab. With the
% channels side by side only one tile has that line, and the others need theirs.
hasHandles = R.isEditing && HistologyImageBrowser.tileStamp(ax, "Handles", true);

if (wantsRoi || R.isEditing) && ~hasHandles
    plot(ax, [geometry.x1 geometry.x2], [geometry.y1 geometry.y2], ...
        LineStyle = style.LineStyle, ...
        LineWidth = style.LineWidth, ...
        Color = style.Color, ...
        Tag = "roiOverlay");

    % Mark the start so the profile direction is unambiguous.
    plot(ax, geometry.x1, geometry.y1, ...
        Marker = style.Marker, ...
        MarkerSize = style.MarkerSize, ...
        MarkerFaceColor = style.Color, ...
        MarkerEdgeColor = "w", ...
        LineStyle = "none", ...
        Tag = "roiOverlay");
end

label_roi(ax, geometry, style, obj.roiName(key));

% Drawn after the line and the band so the tick sits on top of both. While the
% line is being edited the draggable handle is the thing to grab, but the tick is
% still what says where the mark is once the handle has been let go of, and it
% is the only mark at all on every tile that is not the one being edited.
if wantsSurface
    draw_surface_mark(ax, geometry, style, R);
end

% The save-state badge is not written here. A tile can carry several ROIs and
% would then stack several badges on one corner, so the caller collects them
% and LABEL_STATES lays them out down the tile in one pass.

% The right-click menu is handed out by whichever function finishes the tile --
% DRAWIMAGETILE on a full redraw, REFRESHTILEOVERLAY on an overlay change --
% rather than from here. Both would then walk the same tile twice on every
% redraw, and the objects created here are still on the axes when either of
% them does its walk, so nothing is missed by leaving it to them.

end

function label_roi(ax, geometry, style, name)
%LABEL_ROI Write what an ROI is called at the end its profile starts from.
% Two lines across one section are only ever told apart by name, and the name
% belongs where the profile begins, so it says which way along the line the
% trace in the plot runs as well as which line it came from.
%
% The caption sits just short of the first endpoint rather than on it, so it
% clears both the start marker and the sampling band; clipping keeps it inside
% the tile when a line starts at the very edge of the image.

if name == ""
    return
end

anchor = [geometry.x1, geometry.y1] - geometry.unit * (0.05 * geometry.length);

text(ax, anchor(1), anchor(2), name, ...
    Color = style.BadgeTextColor, ...
    BackgroundColor = style.Color, ...
    FontSize = 8, ...
    FontWeight = "bold", ...
    Margin = 2, ...
    Interpreter = "none", ...
    HorizontalAlignment = "center", ...
    VerticalAlignment = "middle", ...
    Clipping = "on", ...
    Tag = "roiOverlay");

end

function label_states(ax, badges, styles)
%LABEL_STATES Name the ROI save states in the corner of the tile they belong to.
% The on-disk state is deliberately unlabelled: it is the ordinary case, on
% every tile of a grid at once, and a badge on all of them would say nothing.
% What is left is at most one ROI being edited and at most one just written,
% and those two are stacked rather than drawn over each other.
%
% Top right, because DRAWIMAGETILE writes the tile's own label along the top
% left inside the same box. Both are pinned to the top edge, where the eye goes
% first; putting them in opposite corners is what keeps a long section label
% from being overwritten by "UNSAVED EDITS", which is the one word on the tile
% that must never be hidden.

for iBadge = 1:numel(badges)
    style = styles{iBadge};

    text(ax, 0.98, 0.98 - 0.07 * (iBadge - 1), badges(iBadge), ...
        Units = "normalized", ...
        HorizontalAlignment = "right", ...
        VerticalAlignment = "top", ...
        Color = style.BadgeTextColor, ...
        BackgroundColor = style.Color, ...
        FontSize = 8, ...
        FontWeight = "bold", ...
        Margin = 3, ...
        Tag = "roiOverlay");
end

end

function geometry = line_geometry(R)
%LINE_GEOMETRY Derive the unit direction and normal of the line ROI.

geometry = struct();
geometry.x1 = R.x1;
geometry.y1 = R.y1;
geometry.x2 = R.x2;
geometry.y2 = R.y2;

delta = [R.x2 - R.x1, R.y2 - R.y1];
geometry.length = hypot(delta(1), delta(2));

if geometry.length > 0
    unit = delta / geometry.length;
else
    unit = [1 0];
end

geometry.unit = unit;
geometry.normal = [-unit(2), unit(1)];
geometry.halfWidth = max(R.strokeWidth, 0) / 2;

end

function label_band(ax, geometry, style, widthText)
%LABEL_BAND Write the band width on the edge of the band it describes.
% A 994 px band on a downsampled tile is easy to misjudge by eye, so the
% number sits on the edge being set rather than only in the control panel.

midpoint = [(geometry.x1 + geometry.x2) / 2, (geometry.y1 + geometry.y2) / 2];
anchor = midpoint + geometry.normal * geometry.halfWidth;

text(ax, anchor(1), anchor(2), "band " + widthText, ...
    Color = style.BadgeTextColor, ...
    BackgroundColor = style.Color, ...
    FontSize = 8, ...
    Margin = 2, ...
    HorizontalAlignment = "center", ...
    VerticalAlignment = "middle", ...
    Clipping = "on", ...
    Tag = "roiOverlay");

end

function draw_surface_mark(ax, geometry, style, R)
%DRAW_SURFACE_MARK Tick the line where the brain surface was marked.
% Square to the line and the full width of the band, so it reads as a depth
% along the profile rather than as a point in the image: the surface is where
% the profile starts being tissue, and the profile is the whole band.
%
% A band of no width still gets a tick, sized off the line instead, because a
% mark that vanished whenever the band was thin would be missing exactly when
% the line is hardest to read.

point = HistologyImageBrowser.surfacePoint(R);

if isempty(point)
    return
end

halfWidth = geometry.halfWidth;

if halfWidth <= 0
    halfWidth = max(geometry.length * 0.02, 2);
end

offset = geometry.normal * halfWidth;

plot(ax, ...
    [point(1) - offset(1), point(1) + offset(1)], ...
    [point(2) - offset(2), point(2) + offset(2)], ...
    LineStyle = "-", ...
    LineWidth = style.LineWidth + 1, ...
    Color = style.Color, ...
    Tag = "roiOverlay", ...
    UserData = "roiSurfaceMark");

% A detected mark is labelled differently from one that was placed by hand, so
% a grid of sections says at a glance which of them have been checked over and
% which are still showing the detector's first answer.
if R.surfaceSource == "auto"
    caption = "surface (auto)";
else
    caption = "surface";
end

% Written on the opposite edge of the band from the width label, which sits on
% the band's midpoint, so a mark near the middle of a short line does not land
% under it.
anchor = point - offset;

text(ax, anchor(1), anchor(2), caption, ...
    Color = style.BadgeTextColor, ...
    BackgroundColor = style.Color, ...
    FontSize = 7, ...
    Margin = 2, ...
    HorizontalAlignment = "center", ...
    VerticalAlignment = "top", ...
    Clipping = "on", ...
    Tag = "roiOverlay", ...
    UserData = "roiSurfaceLabel");

end

function corners = band_corners(geometry)
%BAND_CORNERS Compute the closed outline of the averaged sampling band.

offset = geometry.normal * geometry.halfWidth;

p1 = [geometry.x1, geometry.y1];
p2 = [geometry.x2, geometry.y2];

corners = [ ...
    p1 + offset; ...
    p2 + offset; ...
    p2 - offset; ...
    p1 - offset; ...
    p1 + offset];

end

function draw_band_grid(ax, geometry, style)
%DRAW_BAND_GRID Rule the sampling band in the band's own rotated frame.
% Every rule is built from the band's unit direction and its normal rather than
% from x and y, so the whole grid turns with the line: a layer boundary running
% along a rule is parallel to the line, and one running across a rule is square
% to it. An axis-aligned grid was the obvious thing to draw first and is no use
% here, because it says nothing about the line unless the line happens to point
% along an axis, which is the one case nobody needs help with.
%
% The pitch comes from the band width rather than from the tile, the image, or
% a field of its own, because the band is the thing being lined up. Eight
% divisions across put a rule every 75 to 125 px for the 600 to 1000 px bands
% this study samples with: close enough that a couple of degrees of tilt shows
% as a visible drift between a boundary and the rule beside it, and far enough
% apart that the section stays readable between them. That same pitch is
% repeated along the length so the cells come out square, which is what lets an
% angle be judged the same way whichever direction the line points; a fixed
% count of divisions in both directions was the alternative, and it stretches
% the cells with the line, so the grid would read differently on a long line
% than on a short one.
%
% Endpoints land on the band's own edges, so the grid is bounded by the band by
% construction and needs no clipping mask to keep it off the rest of the tile.

divisions = 8;
maxRules = 200;

spacing = 2 * geometry.halfWidth / divisions;

if ~isfinite(spacing) || spacing <= 0 || ~isfinite(geometry.length) || geometry.length <= 0
    return
end

origin = [geometry.x1, geometry.y1];

% Interior rules only: the band outline already strokes the perimeter, and a
% second stroke along it would thicken the very edge being judged. DIVISIONS is
% even, so the middle rule lands on the line itself.
half = divisions / 2 - 1;
across = (-half:half)' * spacing;

alongSpacing = spacing;
nAlong = floor(geometry.length / alongSpacing) - 1;

% A band many times longer than it is wide would otherwise be ruled into
% hundreds of cells. Square cells give way to a bounded count there, because a
% wash of rules hides the section the grid exists to be read against.
if nAlong > maxRules
    alongSpacing = geometry.length / (maxRules + 1);
    nAlong = maxRules;
end

along = (1:max(nAlong, 0))' * alongSpacing;

starts = [ ...
    origin + across .* geometry.normal; ...
    origin + along .* geometry.unit - geometry.normal * geometry.halfWidth];

spans = [ ...
    repmat(geometry.unit * geometry.length, numel(across), 1); ...
    repmat(geometry.normal * 2 * geometry.halfWidth, numel(along), 1)];

% One patch of two-vertex faces rather than a line object per rule: a drag
% replaces a single object instead of a few dozen, and a patch edge is the only
% documented way to hold the alpha that keeps the grid off the section. The tag
% is what REFRESHROIOVERLAY sweeps up mid-drag, so it has to be the shared one;
% UserData is what names this particular overlay.
nRules = size(starts, 1);

patch(ax, ...
    Faces = [(1:nRules)', (1:nRules)' + nRules], ...
    Vertices = [starts; starts + spans], ...
    FaceColor = "none", ...
    EdgeColor = style.Color, ...
    EdgeAlpha = 0.35, ...
    LineWidth = 0.5, ...
    Tag = "roiOverlay", ...
    UserData = "roiBandGrid");

end

function draw_intensity_strip(ax, geometry, P)
%DRAW_INTENSITY_STRIP Shade the sampled band by the measured intensity.
% Colors are supplied as explicit RGB so the overlay never competes with the
% colormap the image itself is drawn with.

maxQuads = 200;

span = P.distance(end) - P.distance(1);

if span <= 0
    return
end

t = (P.distance - P.distance(1)) / span;

nQuads = min(maxQuads, numel(t) - 1);

if nQuads < 1
    return
end

edges = linspace(0, 1, nQuads + 1)';
faceValues = interp1(t, P.intensity, (edges(1:end-1) + edges(2:end)) / 2, "linear", "extrap");

p1 = [geometry.x1, geometry.y1];
delta = [geometry.x2 - geometry.x1, geometry.y2 - geometry.y1];

halfWidth = geometry.halfWidth;

if halfWidth <= 0
    halfWidth = max(geometry.length * 0.02, 2);
end

offset = geometry.normal * halfWidth;

centers = p1 + edges .* delta;
upper = centers + offset;
lower = centers - offset;

vertices = [upper; lower];

nEdges = nQuads + 1;
idx = (1:nQuads)';
faces = [idx, idx + 1, idx + 1 + nEdges, idx + nEdges];

patch(ax, ...
    Faces = faces, ...
    Vertices = vertices, ...
    FaceVertexCData = intensity_to_rgb(faceValues), ...
    FaceColor = "flat", ...
    FaceAlpha = 0.55, ...
    EdgeColor = "none", ...
    Tag = "roiOverlay");

end

function rgb = intensity_to_rgb(values)
%INTENSITY_TO_RGB Map profile intensities onto a fixed perceptual colormap.

cmap = turbo(256);

finiteValues = values(isfinite(values));

if isempty(finiteValues)
    rgb = repmat(cmap(1, :), numel(values), 1);
    return
end

lo = min(finiteValues);
hi = max(finiteValues);

if hi <= lo
    scaled = zeros(size(values));
else
    scaled = (values - lo) / (hi - lo);
end

scaled(~isfinite(scaled)) = 0;

idx = round(scaled * (size(cmap, 1) - 1)) + 1;
idx = min(max(idx, 1), size(cmap, 1));

rgb = cmap(idx, :);

end
