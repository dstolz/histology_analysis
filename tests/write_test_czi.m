function write_test_czi(file, images, options)
%WRITE_TEST_CZI A small, real .czi with pixels of the test's choosing.
%   write_test_czi(file, stack)
%   write_test_czi(file, {scene1, scene2}, PixelSizeUm = [0.5 0.5])
%   write_test_czi(file, {left, right}, Tiles = [0 0; 0 32])
%   write_test_czi(file, stack, Label = labelCzi, Overview = overviewCzi)
%
% Bio-Formats reads .czi and cannot write it, so this writes the parts of the
% format (ZISRAW segments) that its reader needs: the file header, one
% uncompressed subblock per plane, the subblock directory, the XML metadata,
% and the attachments a slide scanner adds.
%
% Parameters
%   images: Rows x columns x Z x channel x time, uint8, uint16 or single; or a
%       cell of them, one per scene, or one per tile when Tiles is given.
%   options.PixelSizeUm: [x y] in microns; [] writes no scaling.
%   options.Tiles: [row column] offset of each tile, from 0, in one mosaic.
%   options.Label, options.Overview: .czi files to attach as the slide's label
%       and its overview picture.
%
% See also MAKECZIPROJECTIONSTEST.

arguments
    file (1,1) string
    images
    options.PixelSizeUm double = [0.5 0.5]
    options.Tiles double = []
    options.Label (1,1) string = ""
    options.Overview (1,1) string = ""
end

if ~iscell(images)
    images = {images};
end

isMosaic = ~isempty(options.Tiles);

fid = fopen(file, "w", "ieee-le");
closeFile = onCleanup(@() fclose(fid));

% The header is written again at the end, when the positions are known.
segment(fid, "ZISRAWFILE", zeros(1, 512, "uint8"));

entries = {};

for iImage = 1:numel(images)
    img = images{iImage};
    origin = [0 0];
    where = struct("S", iImage - 1);

    if isMosaic
        origin = options.Tiles(iImage, :);
        where = struct("S", 0, "M", iImage - 1);
    elseif isscalar(images)
        where = struct();
    end

    for iTime = 1:size(img, 5)
        for iChannel = 1:size(img, 4)
            for iPlane = 1:size(img, 3)
                at = where;
                at.C = iChannel - 1;
                at.Z = iPlane - 1;
                at.T = iTime - 1;

                position = ftell(fid);
                entry = directory_entry(img, at, origin, position);
                pixels = typecast(reshape(img(:, :, iPlane, iChannel, iTime)', 1, []), "uint8");
                head = [bytes(int32([0 0])), bytes(int64(numel(pixels))), entry];
                head(end + 1:256) = 0;
                segment(fid, "ZISRAWSUBBLOCK", [head, pixels]);
                entries{end + 1} = entry; %#ok<AGROW>
            end
        end
    end
end

directoryPosition = ftell(fid);
segment(fid, "ZISRAWDIRECTORY", [bytes(int32(numel(entries))), zeros(1, 124, "uint8"), entries{:}]);

metadataPosition = ftell(fid);
xml = unicode2native(char(metadata_xml(images, options)), "UTF-8");
segment(fid, "ZISRAWMETADATA", [bytes(int32([numel(xml) 0])), zeros(1, 248, "uint8"), xml]);

attachmentPosition = attach(fid, [options.Label, options.Overview], ["Label", "SlidePreview"]);

guid = zeros(1, 16, "uint8");
header = [bytes(int32([1 0 0 0])), guid, guid, bytes(int32(0)), bytes(int64(directoryPosition)), ...
    bytes(int64(metadataPosition)), bytes(int32(0)), bytes(int64(attachmentPosition))];
header(end + 1:512) = 0;

fseek(fid, 0, "bof");
segment(fid, "ZISRAWFILE", header);

end

function position = attach(fid, files, names)
%ATTACH Write attachment segments and their directory; where that is, or 0.

position = 0;
entries = {};

for iFile = 1:numel(files)
    if files(iFile) == ""
        continue
    end

    source = fopen(files(iFile), "r");
    data = fread(source, [1 Inf], "*uint8");
    fclose(source);

    entry = [uint8('A1'), zeros(1, 10, "uint8"), bytes(int64(ftell(fid))), bytes(int32(0)), ...
        zeros(1, 16, "uint8"), padded("CZI", 8), padded(names(iFile), 80)];
    head = [bytes(int32(numel(data))), zeros(1, 12, "uint8"), entry];
    head(end + 1:256) = 0;
    segment(fid, "ZISRAWATTACH", [head, data]);
    entries{end + 1} = entry; %#ok<AGROW>
end

if ~isempty(entries)
    position = ftell(fid);
    segment(fid, "ZISRAWATTDIR", [bytes(int32(numel(entries))), zeros(1, 252, "uint8"), entries{:}]);
end

end

function entry = directory_entry(img, at, origin, position)
%DIRECTORY_ENTRY A subblock's DirectoryEntryDV: its pixels and where they belong.

pixelTypes = struct("uint8", 0, "uint16", 1, "single", 2);

rows = {["X", ""], origin(2), size(img, 2); ["Y", ""], origin(1), size(img, 1)};

for name = string(fieldnames(at))'
    rows(end + 1, :) = {name, at.(name), 1}; %#ok<AGROW>
end

dimensions = [];

for iRow = 1:size(rows, 1)
    dimensions = [dimensions, padded(rows{iRow, 1}(1), 4), ...
        bytes(int32([rows{iRow, 2}, rows{iRow, 3}])), bytes(single(rows{iRow, 2})), ...
        bytes(int32(rows{iRow, 3}))]; %#ok<AGROW>
end

entry = [uint8('DV'), bytes(int32(pixelTypes.(class(img)))), bytes(int64(position)), ...
    bytes(int32([0 0])), zeros(1, 6, "uint8"), bytes(int32(size(rows, 1))), dimensions];

end

function xml = metadata_xml(images, options)
%METADATA_XML The image's sizes, its channels, and its scaling when it has one.

img = images{1};
nChannels = size(img, 4);
pixelTypes = struct("uint8", "Gray8", "uint16", "Gray16", "single", "Gray32Float");
pixelType = pixelTypes.(class(img));

extent = [size(img, 1), size(img, 2)];
scenes = "";

if ~isempty(options.Tiles)
    extent = extent + max(options.Tiles, [], 1);
    scenes = "<SizeS>1</SizeS><SizeM>" + numel(images) + "</SizeM>";
elseif numel(images) > 1
    scenes = "<SizeS>" + numel(images) + "</SizeS>";
end

channels = "";

for iChannel = 1:nChannels
    channels = channels + sprintf('<Channel Id="Channel:%d" Name="Ch%d"><PixelType>%s</PixelType></Channel>', ...
        iChannel - 1, iChannel, pixelType);
end

scaling = "";

if ~isempty(options.PixelSizeUm)
    for k = 1:2
        axisName = extractBetween("XY", k, k);
        scaling = scaling + sprintf('<Distance Id="%s"><Value>%.17g</Value></Distance>', ...
            axisName, options.PixelSizeUm(k) * 1e-6);
    end

    scaling = "<Scaling><Items>" + scaling + "</Items></Scaling>";
end

xml = "<?xml version=""1.0"" encoding=""utf-8""?><ImageDocument><Metadata><Information><Image>" + ...
    "<SizeX>" + extent(2) + "</SizeX><SizeY>" + extent(1) + "</SizeY>" + ...
    "<SizeC>" + nChannels + "</SizeC><SizeZ>" + size(img, 3) + "</SizeZ>" + ...
    "<SizeT>" + size(img, 5) + "</SizeT>" + scenes + "<PixelType>" + pixelType + "</PixelType>" + ...
    "<Dimensions><Channels>" + channels + "</Channels></Dimensions>" + ...
    "</Image></Information>" + scaling + "</Metadata></ImageDocument>";

end

function segment(fid, id, data)
%SEGMENT Write one ZISRAW segment, padded to the format's 32 bytes.

allocated = ceil(numel(data) / 32) * 32;
fwrite(fid, [padded(id, 16), bytes(int64([allocated, numel(data)])), data, ...
    zeros(1, allocated - numel(data), "uint8")], "uint8");

end

function b = padded(text, n)
%PADDED Text as N bytes, zeros after it.

b = zeros(1, n, "uint8");
b(1:strlength(text)) = uint8(char(text));

end

function b = bytes(values)
%BYTES The bytes of numbers, little end first.

b = typecast(values(:)', "uint8");

end
