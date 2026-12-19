function refreshTileImages(obj)
%REFRESHTILEIMAGES Restretch the picture on every tile, keeping everything else.
% A change of contrast or gamma changes the pixels and nothing else: the same
% sections in the same tiles, the same image sizes, the same overlays over
% them. RENDERSELECTION would throw the layout away and build it again, and
% with it every ROI handle and overlay, which is a second or so on a full grid
% -- fine once, and no use at all for a slider in the Adjust Contrast window,
% which asks for the tiles to follow it while it is being dragged. So the
% pictures are given new pixels where they stand. LOADDISPLAYIMAGE's cache
% means nothing is read from disk to do it; the cost is the stretch itself.
%
% The pixels come from TILEPIXELS, the same function the tiles were drawn from.
% A tile with no picture on it -- a placeholder for a file that would not read
% -- is left as it is, because a contrast change cannot make a file readable.
% Should a picture somehow come back a different size from the one on screen,
% the whole view is redrawn instead of drawing pixels into the wrong frame.
%
% Records the render key on the way in, as RENDERSELECTION does, because what
% is on screen afterwards is exactly what the settings now say.
%
% See also TILEPIXELS, RENDERSELECTION, ONDISPLAYOPTIONCHANGED, SETCONTRAST.

obj.RenderKey = obj.displayRenderKey();

if isempty(obj.ImageLayout) || ~isvalid(obj.ImageLayout)
    return
end

tiles = findobj(obj.ImageLayout, Type = "axes");

for iTile = 1:numel(tiles)
    ax = tiles(iTile);
    picture = findobj(ax, Type = "image", Tag = "tilePicture");

    if numel(picture) ~= 1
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

    img = obj.tilePixels(imagePath);

    if isempty(img)
        continue
    end

    if ~isequal(size(img), size(picture.CData))
        obj.renderSelection();
        return
    end

    picture.CData = img;
end

end
