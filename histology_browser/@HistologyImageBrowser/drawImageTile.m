function drawImageTile(obj, ax, row, tileColor, isActive, options)
%DRAWIMAGETILE Draw one section image, contrast stretched, with its overlay.
% The image is drawn in the full resolution coordinates of the image the section
% is measured on (MEASUREIMAGEPATH), even though the pixel data may be
% downsampled or come from a rendition exported at another size. An ROI is in
% those coordinates, so it needs no rescaling and lies over what it measures. A
% rendition of another shape cannot be laid over the measured image: it is drawn
% in its own pixels, with no ROI on it, and the tile says why.
%
% Parameters
%   tileColor: Frame, title and ROI color for this tile, from TILECOLORS.
%   isActive: Mark this tile as the one the ROI controls act on. RENDERSELECTION
%       sets it only when more than one tile is drawn, because on a single tile
%       the mark would be on the only thing it could be on.
%   options.Page: Channel this tile is fixed to when the channels are side by
%       side. NaN, the default, follows the Channel list.
%   options.ChannelName: Name of that channel, added to the title. "" for none.
%   options.Handles: False on the side by side tiles that do not carry the
%       draggable ROI handles, of which there is one set, and on every tile
%       drawn outside the browser.
%
% See also DRAWTILES, TILEHEADING, TILECOLORS, DRAWROIOVERLAY, ATTACHROIEDITOR,
% DRAWSCALEBAR, ACTIVEROISTEM, MARKTILE.

arguments
    obj
    ax
    row
    tileColor (1,3) double
    isActive (1,1) logical = false
    options.Page (1,1) double = NaN
    options.ChannelName (1,1) string = ""
    options.Handles (1,1) logical = true
end

% Stamped before the first early return, so a blank tile is still
% identifiable, and again once the picture is on it; see STAMP_TILE.
imagePath = obj.resolveImagePath(row);
[title, label] = obj.tileHeading(row, imagePath, options.Page, options.ChannelName);

stamp_tile(ax, row, tileColor, options, [], true, label, NaN);

ax.Color = obj.ImageBackground;

if imagePath == ""
    show_placeholder(obj, ax, title, tileColor, isActive, "No image file available");
    return
end

% Read and stretched by TILEPIXELS, which REFRESHTILEIMAGES also restretches a
% tile from when only the contrast moves, so the two cannot draw it differently.
if isnan(options.Page)
    [img, imageSize, reason, centers] = obj.tilePixels(imagePath);
else
    [img, imageSize, reason, centers] = obj.tilePixels(imagePath, options.Page);
end

if isempty(img)
    show_placeholder(obj, ax, title, tileColor, isActive, read_failure_text(imagePath, reason));
    return
end

% The colormap and its limits are set for a color picture too, which ignores
% them, because REFRESHTILEIMAGES may put a single channel in the same tile.
[frameSize, mismatch] = measured_frame(obj, row, imagePath, imageSize);

% Pixel edges, half a pixel outside the centers, are what the two images share.
scale = [frameSize(2) / imageSize(2); frameSize(1) / imageSize(1)];
centers = (centers - 0.5) .* scale + 0.5;

hImage = image(ax, centers(1, :), centers(2, :), img, CDataMapping = "scaled");
clim(ax, [0 1]);
colormap(ax, obj.tileColormap(options.Page));

% Hovering the picture used to raise a data tip over whatever was underneath
% the pointer, which got in the way of reading the section and of dragging an
% ROI across it. Zoom, pan and restore view still work on the axes.
hImage.PickableParts = "none";

% How REFRESHTILEIMAGES finds the picture to restretch, among whatever else
% ends up on the axes.
hImage.Tag = "tilePicture";

% The size of the file it was read from. An image exported again at another size
% can come back as a picture of the same size.
hImage.UserData = imageSize;

% IMAGE goes through NEWPLOT, which resets the axes to its
% defaults, and UserData is one of the properties reset. Stamping only before
% the picture is drawn therefore left every tile that actually had an image on
% it anonymous, and only the blank ones identifiable -- the exact opposite of
% what the stamp is for.
stamp_tile(ax, row, tileColor, options, frameSize, all(mismatch == ""), label, ...
    obj.tilePixelSize(row, imagePath, imageSize, frameSize, all(mismatch == "")));

axis(ax, "image");
ax.XTick = [];
ax.YTick = [];
ax.XLim = [1 frameSize(2)];
ax.YLim = [1 frameSize(1)];
ax.Box = "on";
ax.XColor = tileColor;
ax.YColor = tileColor;

% Channels side by side meet with nothing between them, so the section's frame
% is only the lines along the top and the bottom.
if options.ChannelName ~= ""
    ax.YColor = "none";
end

hold(ax, "on");
obj.drawRoiOverlay(ax, row, tileColor);

% The brain surface mark is a second handle on the same line. Only for the row
% being edited: ATTACHSURFACEEDITOR takes the handle off for any other, and the
% other tiles of a grid are drawn after the one that has it.
if options.Handles && obj.isEditingRow(row)
    obj.attachRoiEditor(ax, row);
    obj.attachSurfaceEditor(ax, row);
end

obj.drawScaleBar(ax);
note_missing_metadata(ax, row);
note_mismatch(ax, mismatch);
place_title(ax, title, tileColor);
hold(ax, "off");

% After the label exists, because the mark is written into it as well as into
% the frame. MARKROITARGET calls the same thing when the target moves later.
HistologyImageBrowser.markTile(ax, isActive);

% Attached last, so the title and the overlay drawn above are both covered by
% the one walk. The image is given the menu along with everything else even
% though the click can never reach it: its PickableParts were switched off a
% few lines up, which is what makes the axes behind it answer instead.
obj.attachContextMenu(ax, "tile");

end

function place_title(ax, label, tileColor)
%PLACE_TITLE Write the tile's label inside the axes box rather than above it.
% A MATLAB title sits outside the box and takes a strip of the layout with it,
% and on a grid of a dozen sections that is a strip taken a dozen times, out of
% the pictures the window exists to show. Pinned to the top of the axes in
% normalized units instead, the label costs the section nothing and stays put
% through a zoom or a pan.
%
% Sections are usually near-black fluorescence, so the label is set on an
% opaque plate rather than drawn straight onto the picture: over a dark section
% the plate disappears and only the color reads, and over a bright brightfield
% one the plate is what keeps it legible.
%
% Written unmarked, and MARKTILE restyles it afterwards. The plain wording is
% kept in UserData because that is what MARKTILE has to put back when the ROI
% target moves off this tile, and recovering it by trimming a suffix would mean
% the marked wording was spelled out in two files at once.
%
% Left aligned, because DRAWROIOVERLAY puts the ROI state badge in the opposite
% corner; the two share the top edge and must not be able to collide.

% Not tagged "roiOverlay": REFRESHTILEOVERLAY sweeps that tag away on every
% overlay change and would take the title with it, never to redraw it.
handle = text(ax, 0.012, 0.988, label, ...
    Units = "normalized", ...
    HorizontalAlignment = "left", ...
    VerticalAlignment = "top", ...
    Interpreter = "none", ...
    FontSize = 9, ...
    FontWeight = "normal", ...
    Color = tileColor, ...
    BackgroundColor = [0.09 0.09 0.09], ...
    Margin = 2, ...
    Tag = "tileTitle");

handle.UserData = string(label);

end

function stamp_tile(ax, row, tileColor, options, imageSize, isMeasured, label, pixelSize)
%STAMP_TILE Record on the axes which section it shows and in what color.
% Anything reaching this axes later -- the ROI editor looking for its own tile,
% an overlay redrawn mid-drag, a context menu item asked to act on the tile
% under the pointer -- reads what it needs off the axes rather than
% recomputing the layout that produced it. TILESTEM, TILECOLOR, TILEPAGE and
% TILESTAMP are the readers; this is the one writer, but for SETROITARGET, which
% moves Handles from one channel to another, and REFRESHTILEIMAGES, which
% rewords Label when the channel changes. ImageSize is the size of the image the
% axes are in the pixels of, and empty on a tile with no picture. PixelSize is the
% microns in one of those pixels, NaN when they are not calibrated. Measured is
% false when that is not the image the ROIs are measured on, so no ROI may be
% drawn or placed there. Label is the title, without the channel on a side by
% side tile.

ax.UserData = struct(Stem = string(row.Stem), TileColor = tileColor, ...
    Page = options.Page, Handles = options.Handles, ...
    ImageSize = imageSize, PixelSize = pixelSize, Measured = isMeasured, Label = label);

end

function note_missing_metadata(ax, row)
%NOTE_MISSING_METADATA Say on the image itself which annotations are absent.
% The picture is always worth showing, so a section without an atlas plate or
% without a measured profile is labelled rather than withheld.

missing = HistologyImageBrowser.missingMetadata(row);

if missing == ""
    return
end

text(ax, 0.02, 0.02, missing, ...
    Units = "normalized", ...
    HorizontalAlignment = "left", ...
    VerticalAlignment = "bottom", ...
    Interpreter = "none", ...
    FontSize = 8, ...
    Color = [0.95 0.95 0.95], ...
    BackgroundColor = [0.35 0.15 0.15], ...
    Margin = 2);

end

function [frameSize, mismatch] = measured_frame(obj, row, imagePath, imageSize)
%MEASURED_FRAME Size of the image whose pixels the tile's axes are in.
% That is the image the section's ROIs are placed and measured on, whichever
% rendition is on screen, as long as the two are the same shape. When they are
% not, or the measured image cannot be read to tell, it is the rendition's own
% size and MISMATCH says why no ROI can be laid over it.

frameSize = imageSize;
mismatch = "";

measurePath = obj.measureImagePath(row);

if measurePath == "" || measurePath == imagePath
    return
end

key = char(HistologyImageBrowser.measureKey(measurePath) + "|1");

if isKey(obj.ImageCache, key)
    cached = obj.ImageCache(key);
    measured = cached.imageSize;
else
    try
        info = imfinfo(measurePath);
        measured = double([info(1).Height, info(1).Width]);
    catch
        mismatch = ["ROIs not drawn: the image they are"; "measured on could not be read"];
        return
    end
end

aspect = (imageSize(2) / imageSize(1)) / (measured(2) / measured(1));

if abs(aspect - 1) > 0.01
    mismatch = [sprintf("ROIs not drawn: this image is %d x %d px,", imageSize(2), imageSize(1)); ...
        sprintf("not the shape of the %d x %d px one", measured(2), measured(1)); ...
        "they are measured on"];
    return
end

frameSize = measured;

end

function note_mismatch(ax, mismatch)
%NOTE_MISMATCH Say on the tile why its section's ROIs are not on it.
% Under the title, clear of the note on missing metadata along the bottom.

if all(mismatch == "")
    return
end

text(ax, 0.02, 0.88, mismatch, ...
    Units = "normalized", ...
    HorizontalAlignment = "left", ...
    VerticalAlignment = "top", ...
    Interpreter = "none", ...
    FontSize = 8, ...
    Color = [0.95 0.95 0.95], ...
    BackgroundColor = [0.35 0.15 0.15], ...
    Margin = 2, ...
    Tag = "tileMismatch");

end

function show_placeholder(obj, ax, title, tileColor, isActive, message)
%SHOW_PLACEHOLDER Explain why a tile is blank instead of leaving it empty.
% The reason has to stay readable whatever the panel background is, so it takes
% its color from the background rather than being fixed. The title does not:
% it sits on its own plate, which is opaque, so it reads the same here as on a
% tile that has a picture on it.
%
% The message's first line is kept in UserData: REFRESHTILEIMAGES rewrites the
% reason under it when another channel cannot be read either.

cla(ax);
ax.Color = obj.ImageBackground;
ax.XTick = [];
ax.YTick = [];
ax.XLim = [0 1];
ax.YLim = [0 1];
ax.Box = "on";
ax.XColor = obj.tileTextColor();
ax.YColor = obj.tileTextColor();

text(ax, 0.5, 0.5, message, ...
    HorizontalAlignment = "center", ...
    VerticalAlignment = "middle", ...
    Interpreter = "none", ...
    FontSize = 9, ...
    Color = obj.tileAlertColor(), ...
    Tag = "tileMessage", ...
    UserData = message(1));

place_title(ax, title, tileColor);

% CLA leaves UserData alone, so the stamp made at the top of DRAWIMAGETILE is
% still there for MARKTILE to read the tile color back off.
HistologyImageBrowser.markTile(ax, isActive);

% A tile with no picture on it is still a tile: the colormap, the variant, and
% the channel are exactly the settings someone would reach for after seeing
% one, so it raises the same menu the drawn tiles do.
obj.attachContextMenu(ax, "tile");

end

function txt = read_failure_text(imagePath, reason)
%READ_FAILURE_TEXT Say why a file would not read, not only that it would not.
% A missing Bio-Formats path and a corrupt file look identical on a blank tile,
% so the reader's own words go on the tile underneath the filename.

txt = "Could not read " + string(shorten(imagePath));

if reason ~= ""
    txt = [txt; reason];
end

end

function short = shorten(p)
%SHORTEN Reduce a path to its filename for message text.

[~, name, ext] = fileparts(p);
short = name + ext;

end
