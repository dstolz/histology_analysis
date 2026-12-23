function refreshTileImages(obj)
%REFRESHTILEIMAGES Give every tile new pixels, keeping everything else.
% A change of contrast, gamma or channel changes the pixels and nothing else:
% the same sections in the same tiles, the same image sizes, the same overlays
% over them. RENDERSELECTION would throw the layout away and build it again, and
% with it every ROI handle and overlay, which is a second or so on a full grid
% -- fine once, and no use at all for a slider in the Adjust Contrast window,
% which asks for the tiles to follow it while it is being dragged. So the
% pictures are given new pixels where they stand. LOADDISPLAYIMAGE's cache
% means nothing is read from disk to do it; the cost is the stretch itself.
%
% Keeping the axes is also what keeps the zoom and the position on them, so
% stepping through the channels compares them at one place.
%
% The pixels come from TILEPIXELS, the same function the tiles were drawn from.
% A tile with no picture on it -- a placeholder for a file that would not read
% -- is left as it is, because a contrast change cannot make a file readable. A
% change of channel can, and can fail to read where the last one did not; the
% whole view is then redrawn, zoomed where it was. It is too should a picture somehow come back a
% different size from the one on screen, instead of drawing pixels into the
% wrong frame. A placeholder whose file lacks the new channel as well only has
% its message reworded. A tile that follows the Channel list names its channel in
% its title, so the title moves with it.
%
% Records the render key on the way in, as RENDERSELECTION does, because what
% is on screen afterwards is exactly what the settings now say.
%
% See also TILEPIXELS, RENDERSELECTION, ONDISPLAYOPTIONCHANGED, SETCONTRAST.

channelMoved = ~startsWith(obj.RenderKey, obj.channelRenderKey() + "|");
obj.RenderKey = obj.displayRenderKey();

if isempty(obj.ImageLayout) || ~isvalid(obj.ImageLayout)
    return
end

tiles = findobj(obj.ImageLayout, Type = "axes");

for iTile = 1:numel(tiles)
    ax = tiles(iTile);
    picture = findobj(ax, Type = "image", Tag = "tilePicture");

    hasPicture = isscalar(picture);

    if ~hasPicture && ~channelMoved
        continue
    end

    row = obj.rowForStem(HistologyImageBrowser.tileStem(ax));

    if height(row) ~= 1
        continue
    end

    imagePath = obj.resolveImagePath(row);

    if imagePath == ""
        continue
    end

    page = HistologyImageBrowser.tilePage(ax);

    if isnan(page)
        [img, imageSize, reason] = obj.tilePixels(imagePath);
    else
        [img, imageSize, reason] = obj.tilePixels(imagePath, page);
    end

    if channelMoved && isnan(page)
        retitle(obj, ax, row, imagePath);
    end

    if isempty(img) && ~hasPicture
        reword_message(ax, reason);
        continue
    end

    if isempty(img) && ~channelMoved
        continue
    end

    % The merge has three planes and a channel one, in the same frame, so only
    % the height and width have to match, here and in the file.
    if isempty(img) || ~hasPicture || ~isequal(size(img, 1:2), size(picture.CData, 1:2)) ...
            || ~isequal(imageSize, picture.UserData)
        views = obj.zoomedViews();
        obj.renderSelection();
        obj.restoreViews(views);
        return
    end

    picture.CData = img;

    % Another channel comes with a colormap of its own.
    if channelMoved
        colormap(ax, obj.tileColormap(page));
    end
end

end

function retitle(obj, ax, row, imagePath)
%RETITLE Name the channel now in a tile in its title, keeping the target mark.

[title, label] = obj.tileHeading(row, imagePath);
handle = findobj(ax, Tag = "tileTitle");

if ~isscalar(handle)
    return
end

handle.UserData = title;
ax.UserData.Label = label;

% MARKTILE writes the wording, and draws the marked tile's frame at 3 points and
% the others' at 1.5.
HistologyImageBrowser.markTile(ax, ax.LineWidth > 2);

end

function reword_message(ax, reason)
%REWORD_MESSAGE Give a placeholder the reason its new channel is not there.

handle = findobj(ax, Tag = "tileMessage");

if isscalar(handle) && reason ~= ""
    handle.String = [string(handle.UserData); reason];
end

end
