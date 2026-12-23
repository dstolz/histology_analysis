function renderSelection(obj)
%RENDERSELECTION Draw every selected section as a tile, plus their profiles.
% This is the expensive path: the tiled layout is destroyed and rebuilt, so
% every image is read again and every pixel restretched. Only a change that
% actually alters the pixels is worth it, so the two kinds of change that do
% not are routed elsewhere: ONDISPLAYOPTIONCHANGED sends an overlay option to
% REFRESHOVERLAYS, and every step of an ROI edit goes to REFRESHROIEDIT.
%
% See also REFRESHOVERLAYS, REFRESHROIEDIT, TILELAYOUT, DRAWTILES,
% RENDERPROFILEPLOT.

% Recorded before anything is drawn rather than after, so that every way out of
% this function -- including the early return on an empty selection -- leaves
% the key describing what is on screen. Nothing below changes a setting the key
% is built from, so the two moments are the same state.
obj.RenderKey = obj.displayRenderKey();
obj.RenderTilesKey = obj.tileRenderKey();

obj.applyViewLayout();

if ~isempty(obj.ImageLayout) && isvalid(obj.ImageLayout)
    delete(obj.ImageLayout);
end

rows = obj.selectedRows();

if isempty(rows) || height(rows) == 0
    obj.renderProfilePlot();
    obj.setStatus("No section selected.");
    obj.syncContrastControls();
    obj.syncContrastDialog();
    return
end

maxTiles = max(1, round(obj.MaxTilesField.Value));
nSelected = height(rows);
nDrawn = min(nSelected, maxTiles);

% Reading and stretching several large sections is slow enough to look like a
% hang, so the bar says what is happening before the first tile is drawn.
if nDrawn > 1
    obj.setBusy("Drawing %d sections ...", nDrawn);
else
    obj.setBusy("Drawing 1 section ...");
end

% Tiles are skipped outright when the layout hides them, so "Profiles only"
% costs nothing in image loading.
if obj.showImages()
    obj.applyImageBackground();

    drawnRows = rows(1:nDrawn, :);
    obj.ImageLayout = obj.tileLayout(obj.ImagePanel, drawnRows);

    % Which tile Edit ROI and Draw Line will act on is not something the
    % pictures say, and finding out by pressing the button and watching a line
    % land on the wrong section is a poor way to be told. It is marked only
    % when there is a choice to mark: with one tile drawn, the mark would be
    % on the only thing it could be on.
    activeStem = "";

    if nDrawn > 1
        activeStem = obj.activeRoiStem();
    end

    obj.drawTiles(obj.ImageLayout, drawnRows, activeStem);
    obj.fitImageTiles();
end

obj.renderProfilePlot();

report_status(obj, nSelected, nDrawn, rows(1:nDrawn, :));

% The percentile fields show those of a channel on screen, and the Adjust
% Contrast window the histogram of a tile on screen, and the tiles on screen
% have just been replaced.
obj.syncContrastControls();
obj.syncContrastDialog();

end

function report_status(obj, nSelected, nDrawn, drawnRows)
%REPORT_STATUS Say what was drawn, including anything the tile cap withheld.
% Sections lacking an atlas plate or a profile are still drawn, so the status
% line names the gap rather than letting a blank profile panel imply an error.
% A missing image file is the one gap that leaves an empty tile, so it is
% reported as a warning rather than as ordinary progress.

gaps = describe_gaps(drawnRows) + describe_missing_images(obj, drawnRows);
nMissing = count_missing_images(obj, drawnRows);

if nDrawn < nSelected
    obj.setWarning("Showing %d of %d selected sections.%s Raise Max tiles to see the rest.", ...
        nDrawn, nSelected, gaps);
    return
end

if nMissing > 0
    obj.setWarning("Showing %d of %d sections.%s", nDrawn - nMissing, nSelected, gaps);
    return
end

if nSelected == 1
    obj.setStatus("Showing 1 section.%s", gaps);
    return
end

obj.setStatus("Showing %d sections.%s", nSelected, gaps);

end

function text = describe_missing_images(obj, rows)
%DESCRIBE_MISSING_IMAGES Name the sections whose chosen rendition is absent.

text = "";
nMissing = count_missing_images(obj, rows);

if nMissing == 0
    return
end

text = sprintf(" %d section(s) have no image file for the chosen rendition; pick another at " ...
    + "the start of the Image row.", nMissing);

end

function nMissing = count_missing_images(obj, rows)
%COUNT_MISSING_IMAGES Count the drawn rows with no readable image on disk.

nMissing = 0;

for iRow = 1:height(rows)
    imagePath = obj.resolveImagePath(rows(iRow, :));

    if imagePath == "" || ~isfile(imagePath)
        nMissing = nMissing + 1;
    end
end

end

function text = describe_gaps(rows)
%DESCRIBE_GAPS Summarize which annotations the drawn sections are missing.

text = "";

if height(rows) == 0
    return
end

if height(rows) == 1
    missing = HistologyImageBrowser.missingMetadata(rows);

    if missing ~= ""
        text = " Missing metadata: " + missing + ".";
    end

    return
end

nNoPlate = sum(isnan(rows.AtlasPlate));
nNoProfile = sum(rows.NProfiles == 0);

parts = strings(0, 1);

if nNoPlate > 0
    parts(end + 1) = sprintf("%d without an atlas plate", nNoPlate);
end

if nNoProfile > 0
    parts(end + 1) = sprintf("%d without a profile", nNoProfile);
end

if isempty(parts)
    return
end

text = " " + join(parts, ", ") + ".";

end
