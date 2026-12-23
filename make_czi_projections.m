function T = make_czi_projections(rootPath, options)
% make_czi_projections
%   T = make_czi_projections(rootPath)
%   T = make_czi_projections(rootPath, Method = ["max", "sum"])
%   T = make_czi_projections(rootPath, Planes = [2 4], Channels = 1)
%   T = make_czi_projections(rootPath, DryRun = true)
%
% Project Zeiss .czi Z stacks along Z and write each projection as a TIFF, one
% page per channel, in the .czi's channel order.
%
% Every file names its method: <stem>_proj-max.tif, <stem>_proj-sum.tif, and
% so on. <stem>_proj.tif, the image the histology browser shows and measures
% profiles from, is never written, whatever the options: the ones there are
% came from a Fiji macro as sums (GM6001) or maxima (NIHL ECM), and a file of
% that name says nothing about which.
%
% The pixels are the projection and nothing else: no background subtraction,
% contrast stretching, or rescaling.
%   max, min, median   the source's own data class. The median of an even
%                      number of planes is the mean of the middle two, and in
%                      an integer class a half rounds away from zero.
%   mean, sum, std     single, accumulated in double. std divides by N - 1, as
%                      ImageJ's does, and is 0 for one plane.
%
% The pixel size goes where IMAGEJ_PIXEL_SIZE and ImageJ look for it: the
% resolution tags, and unit= in the ImageDescription. A .czi that states none
% gives a file with neither, and a status that says "uncalibrated".
%
% Which image of a .czi is projected
%   Tiles are stitched by Bio-Formats, as in Fiji. The smaller copies of a
%   pyramid, and the slide's label, overview and thumbnail pictures, are never
%   taken for the section. A file is skipped, with the reason, when what is
%   left is not one Z stack: several scenes (or tiles that did not stitch),
%   time points, several angles, phases or illuminations, or a single plane.
%
% Planes are read one at a time, so a stack need not fit in memory. The median
% needs every plane at once, and is taken over blocks of rows instead.
%
% Each .czi that is projected keeps a provenance record beside its projections
% (histdb.Run, "histology_analysis/make_czi_projections"). A dry run keeps none.
%
% Parameters
%   rootPath: A .czi file, or a folder searched recursively for them.
%   options.Method: One or more of "max" (default), "min", "mean", "median",
%       "sum", "std".
%   options.Planes: [first last] Z planes to project, counted from 1. [] (the
%       default) is all of them. The file name does not say which planes were
%       used; the ImageDescription and the provenance record do.
%   options.Channels: Channels to write, counted from 1. [] (the default) is
%       all of them. Pages are in the .czi's order whatever order these are in.
%   options.OutputDir: Folder to write to, made when it is missing. "" (the
%       default) writes beside each .czi.
%   options.Overwrite: Replace a projection that is already there. false by
%       default, in which case it is skipped.
%   options.DryRun: Say what would be read and written, and write nothing.
%   options.MedianBlockMB: Most memory, in megabytes, the planes of one median
%       block may take. 256 by default. It does not change the result.
%
% A range of planes, or a channel, that a stack does not have is an error and
% is never clipped. For one .czi it is raised; in a folder it is that file's
% "failed" row, so the rest of the batch goes on.
%
% Returns
%   T: Table with one row per .czi and method, and columns
%      - Source, Method, Output
%      - NPlanes, NChannels: Planes projected and channels written. NaN when
%        the file was not opened or holds no one stack to project.
%      - Status: "written", "would write" (dry run), "skipped" or "failed".
%        The first two end in ", uncalibrated" without a pixel size.
%      - Reason: Why a file was skipped or failed, or is uncalibrated.
%
% See also IMAGEJ_PIXEL_SIZE, EXTRACT_CZI_METADATA, ENSURE_BIOFORMATS,
% BUILD_HISTOLOGY_IMAGE_CATALOG, HISTDB.RUN.

arguments
    rootPath (1,1) string
    options.Method (1,:) string {mustBeNonempty, mustBeMember(options.Method, ...
        ["max", "min", "mean", "median", "sum", "std"])} = "max"
    options.Planes double {mustBePlaneRange} = []
    options.Channels double {mustBeInteger, mustBePositive} = []
    options.OutputDir (1,1) string = ""
    options.Overwrite (1,1) logical = false
    options.DryRun (1,1) logical = false
    options.MedianBlockMB (1,1) double {mustBePositive} = 256
end

options.Method = unique(options.Method, "stable");
options.Channels = unique(options.Channels(:)');

[files, isOneFile] = find_czi_files(rootPath);
nFiles = numel(files);

fprintf("Found %d .czi file(s).\n", nFiles);

if options.DryRun
    fprintf("Dry run: nothing will be written.\n");
end

T = planned_rows(files, options);

if nFiles == 0
    return
end

ensure_bioformats();

% Nothing is sent to the lab database until the batch is done.
quiet = histdb.suspend(); %#ok<NASGU>

nMethods = numel(options.Method);

for iFile = 1:nFiles
    rows = (iFile - 1) * nMethods + (1:nMethods);

    try
        T(rows, :) = project_file(files(iFile), T(rows, :), options);
    catch ME
        if isOneFile && startsWith(ME.identifier, "make_czi_projections:notInStack")
            rethrow(ME)
        end

        open = rows(T.Status(rows) == "");
        T.Status(open) = "failed";
        T.Reason(open) = first_line(ME.message);
    end

    print_rows(iFile, nFiles, T(rows, :));
end

end

function mustBePlaneRange(planes)
%MUSTBEPLANERANGE Accept [] or a [first last] pair of plane numbers.

if isempty(planes)
    return
end

if numel(planes) ~= 2 || any(planes ~= round(planes)) || any(~isfinite(planes)) ...
        || planes(1) < 1 || planes(2) < planes(1)
    error("make_czi_projections:badPlanes", ...
        "Planes must be [first last], counted from 1, with first <= last.")
end

end

function [files, isOneFile] = find_czi_files(rootPath)
%FIND_CZI_FILES The .czi file given, or every one under the folder given.

isOneFile = isfile(rootPath);

if isOneFile
    if ~endsWith(rootPath, ".czi", IgnoreCase = true)
        error("make_czi_projections:notCzi", "Not a .czi file: %s", rootPath)
    end

    % Through DIR, which gives the whole path of a relative one.
    listing = dir(rootPath);
elseif isfolder(rootPath)
    listing = dir(fullfile(rootPath, "**", "*.czi"));
    listing = listing(~[listing.isdir]);
else
    error("make_czi_projections:noInput", "No such file or folder: %s", rootPath)
end

files = strings(numel(listing), 1);

for iFile = 1:numel(listing)
    files(iFile) = fullfile(listing(iFile).folder, listing(iFile).name);
end

end

function T = planned_rows(files, options)
%PLANNED_ROWS One row per file and method, with the file each would write.

nMethods = numel(options.Method);
nRows = numel(files) * nMethods;

Source = reshape(repmat(files', nMethods, 1), [], 1);
Method = repmat(options.Method(:), numel(files), 1);
Output = strings(nRows, 1);

for iRow = 1:nRows
    [folder, stem] = fileparts(Source(iRow));

    if options.OutputDir ~= ""
        folder = options.OutputDir;
    end

    Output(iRow) = fullfile(folder, stem + "_proj-" + Method(iRow) + ".tif");
end

T = table(Source, Method, Output, NaN(nRows, 1), NaN(nRows, 1), ...
    strings(nRows, 1), strings(nRows, 1), VariableNames = ...
    ["Source", "Method", "Output", "NPlanes", "NChannels", "Status", "Reason"]);

% Two .czi files of one name, sent to one folder, would write the same file.
% Neither is the right one to keep, so neither is written.
[~, ~, group] = unique(lower(Output));

for iRow = 1:nRows
    others = Source(group == group(iRow) & Source ~= Source(iRow));

    if ~isempty(others)
        T.Status(iRow) = "skipped";
        T.Reason(iRow) = "would write the same file as " + others(1);
    end
end

end

function T = project_file(file, T, options)
%PROJECT_FILE Write (or, in a dry run, plan) every projection of one .czi.

if ~options.Overwrite
    exists = T.Status == "" & isfile(T.Output);
    T.Status(exists) = "skipped";
    T.Reason(exists) = "already exists";
end

todo = find(T.Status == "");

if isempty(todo)
    return
end

reader = open_czi(file);
closeReader = onCleanup(@() reader.close());

[S, reason] = find_stack(reader);

if reason ~= ""
    T.Status(todo) = "skipped";
    T.Reason(todo) = reason;
    return
end

planes = requested_planes(options.Planes, S.nPlanes);
channels = requested_channels(options.Channels, S.nChannels);

T.NPlanes(:) = numel(planes);
T.NChannels(:) = numel(channels);

suffix = "";

if any(isnan(S.pixelSize))
    suffix = ", uncalibrated";
    T.Reason(todo) = "the .czi states no pixel size";
end

if options.DryRun
    T.Status(todo) = "would write" + suffix;
    return
end

outputs = T.Output(todo);
folder = fileparts(outputs(1));

if ~isfolder(folder)
    mkdir(folder);
end

[~, stem] = fileparts(file);
name = parse_histology_filename(stem);

run = histdb.Run("histology_analysis/make_czi_projections", SubjectId = name.SubjectID, ...
    Parameters = struct( ...
        "Method", T.Method(todo), ...
        "Planes", planes([1 end]), ...
        "Channels", {num2cell(channels)}, ...
        "Overwrite", options.Overwrite, ...
        "PixelSizeUm", {num2cell(S.pixelSize(~isnan(S.pixelSize)))}, ...
        "BioFormats", string(char(loci.formats.FormatTools.VERSION))));
run.input(file, Role = "raw", Kind = "czi");
run.willWrite(outputs(isfile(outputs)));

% Each file is written under another name and takes its own only when all of
% them are whole, so a read that fails halfway leaves what was there before.
partial = outputs + ".partial";
deletePartial = onCleanup(@() delete_files(partial));

try
    write_projections(reader, S, planes, channels, T.Method(todo), partial, options.MedianBlockMB);
catch ME
    run.fail(ME);
    rethrow(ME)
end

for iOutput = 1:numel(outputs)
    problem = put_in_place(partial(iOutput), outputs(iOutput), options.Overwrite);

    if problem == ""
        T.Status(todo(iOutput)) = "written" + suffix;
    else
        T.Status(todo(iOutput)) = "failed";
        T.Reason(todo(iOutput)) = problem;
    end
end

failed = T.Status(todo) == "failed";
run.output(outputs(~failed), Role = "derived", Kind = "projection_image");

if any(failed)
    run.finish(Status = "failed", Error = join(T.Reason(todo(failed)), "; "));
else
    run.finish();
end

end

function problem = put_in_place(partial, output, overwrite)
%PUT_IN_PLACE Give a finished file its name; what went wrong, or "".

problem = "";

if isfile(output) && ~overwrite
    problem = "something else wrote it meanwhile";
    return
end

[moved, message] = movefile(partial, output, "f");

if ~moved
    problem = "could not be written: " + first_line(message);
end

end

function reader = open_czi(file)
%OPEN_CZI Open a .czi with each pyramid as one image, not one per level.

reader = bfGetReader();
reader.setFlattenedResolutions(false);

try
    reader.setId(char(file));
catch ME
    reader.close();
    error("make_czi_projections:unreadable", "Bio-Formats could not read it: %s", java_message(ME))
end

end

function text = java_message(ME)
%JAVA_MESSAGE What a Java exception says, without its stack.

text = string(ME.message);

if isa(ME, "matlab.exception.JavaException")
    text = string(char(ME.ExceptionObject.toString()));
end

text = first_line(text);

end

function [S, reason] = find_stack(reader)
%FIND_STACK The one Z stack a .czi holds, or why there is no saying which.
%
% Returns
%   S: Struct with series (from 0), nPlanes, nChannels, height, width, and
%      pixelSize, [x y] in microns, both NaN when the file does not state them.
%   reason: "" when S is the section's stack.

S = struct();
reason = "";

store = reader.getMetadataStore();
nSeries = reader.getSeriesCount();
isSlidePicture = false(1, nSeries);

% The names Bio-Formats gives the pictures a slide scanner attaches.
for iSeries = 1:nSeries
    name = string(char(store.getImageName(iSeries - 1)));
    isSlidePicture(iSeries) = ismember(name, ["label image", "macro image", "thumbnail image"]);
end

series = find(~isSlidePicture) - 1;

if isempty(series)
    reason = "holds no image besides the slide's label or overview";
    return
end

if numel(series) > 1
    sizes = strings(1, numel(series));

    for iSeries = 1:numel(series)
        reader.setSeries(series(iSeries));
        sizes(iSeries) = reader.getSizeX() + "x" + reader.getSizeY() + "x" + reader.getSizeZ();
    end

    if numel(sizes) > 4
        sizes = [sizes(1:4), "..."];
    end

    reason = "ambiguous: holds " + numel(series) + " images (scenes, or tiles that did not stitch): " + ...
        join(sizes, ", ");
    return
end

reader.setSeries(series);

if reader.getSizeT() > 1
    reason = "ambiguous: holds " + reader.getSizeT() + " time points, angles or phases";
    return
end

% Bio-Formats folds an acquisition's angles, phases and illuminations into
% these axes, and only then is a modulo longer than one.
if reader.getModuloZ().length() > 1 || reader.getModuloC().length() > 1
    reason = "ambiguous: its planes or channels also step through angles, phases or illuminations";
    return
end

if reader.getSizeZ() < 2
    reason = "not a Z stack: holds one plane";
    return
end

S.series = series;
S.nPlanes = reader.getSizeZ();
S.nChannels = reader.getSizeC();
S.height = reader.getSizeY();
S.width = reader.getSizeX();
S.pixelSize = [microns(store.getPixelsPhysicalSizeX(series)), ...
    microns(store.getPixelsPhysicalSizeY(series))];

if any(isnan(S.pixelSize))
    S.pixelSize = [NaN NaN];
end

end

function um = microns(quantity)
%MICRONS A Bio-Formats length in microns, or NaN when it is not one.

um = NaN;

if isempty(quantity)
    return
end

value = quantity.value(ome.units.UNITS.MICROMETER);

if ~isempty(value) && isfinite(double(value)) && double(value) > 0
    um = double(value);
end

end

function planes = requested_planes(range, nPlanes)
%REQUESTED_PLANES The plane numbers to project, all of them in the stack.

if isempty(range)
    planes = 1:nPlanes;
    return
end

if range(2) > nPlanes
    error("make_czi_projections:notInStackPlanes", ...
        "Planes [%d %d] fall outside the stack, which has %d.", range(1), range(2), nPlanes)
end

planes = range(1):range(2);

end

function channels = requested_channels(channels, nChannels)
%REQUESTED_CHANNELS The channel numbers to write, all of them in the file.

if isempty(channels)
    channels = 1:nChannels;
    return
end

if channels(end) > nChannels
    error("make_czi_projections:notInStackChannels", ...
        "Channel %d was asked for, and the file has %d.", channels(end), nChannels)
end

end

function write_projections(reader, S, planes, channels, methods, paths, medianBlockMB)
%WRITE_PROJECTIONS Project every channel by every method, a file per method.

files = cell(1, numel(methods));

for iMethod = 1:numel(methods)
    files{iMethod} = Tiff(paths(iMethod), tiff_mode(S, numel(channels)));
end

closeFiles = onCleanup(@() close_files(files));

for iChannel = 1:numel(channels)
    pages = project_channel(reader, S, channels(iChannel), planes, methods, medianBlockMB);

    for iMethod = 1:numel(methods)
        write_page(files{iMethod}, pages{iMethod}, iChannel, ...
            description(methods(iMethod), S, planes, channels), S.pixelSize);
    end
end

end

function pages = project_channel(reader, S, channel, planes, methods, medianBlockMB)
%PROJECT_CHANNEL One channel's projections, a cell per method.
% One pass over the planes serves every method but the median.

wants = @(varargin) any(ismember(methods, string(varargin)));

pages = cell(1, numel(methods));
n = numel(planes);

total = 0;
average = 0;
squares = 0;

if wants("max", "min", "mean", "sum", "std")
    for iPlane = 1:n
        raw = read_plane(reader, S, channel, planes(iPlane));

        if iPlane == 1
            highest = raw;
            lowest = raw;
        end

        if wants("max")
            highest = max(highest, raw);
        end

        if wants("min")
            lowest = min(lowest, raw);
        end

        if wants("mean", "sum")
            total = total + double(raw);
        end

        if wants("std")
            % Welford's update, which does not subtract two large sums.
            step = double(raw) - average;
            average = average + step / iPlane;
            squares = squares + step .* (double(raw) - average);
        end
    end
end

for iMethod = 1:numel(methods)
    switch methods(iMethod)
        case "max"
            pages{iMethod} = highest;
        case "min"
            pages{iMethod} = lowest;
        case "sum"
            pages{iMethod} = single(total);
        case "mean"
            pages{iMethod} = single(total / n);
        case "std"
            pages{iMethod} = single(sqrt(squares / max(n - 1, 1)));
        case "median"
            pages{iMethod} = median_of_planes(reader, S, channel, planes, medianBlockMB);
    end
end

end

function page = median_of_planes(reader, S, channel, planes, blockMB)
%MEDIAN_OF_PLANES The median along Z, over blocks of rows that fit in memory.

n = numel(planes);
bytesPerPixel = loci.formats.FormatTools.getBytesPerPixel(reader.getPixelType());
rowsPerBlock = max(1, floor(blockMB * 2^20 / (S.width * n * bytesPerPixel)));
page = [];

for top = 1:rowsPerBlock:S.height
    nRows = min(rowsPerBlock, S.height - top + 1);
    block = [];

    for iPlane = 1:n
        raw = read_plane(reader, S, channel, planes(iPlane), top, nRows);

        if isempty(block)
            block = zeros(nRows, S.width, n, "like", raw);
        end

        block(:, :, iPlane) = raw;
    end

    if isempty(page)
        page = zeros(S.height, S.width, "like", raw);
    end

    page(top:top + nRows - 1, :) = median(block, 3);
end

end

function raw = read_plane(reader, S, channel, plane, top, nRows)
%READ_PLANE One plane of one channel, or a band of its rows.

arguments
    reader
    S
    channel
    plane
    top = 1
    nRows = S.height
end

index = reader.getIndex(plane - 1, channel - 1, 0) + 1;

try
    raw = bfGetPlane(reader, index, 1, top, S.width, nRows);
catch ME
    error("make_czi_projections:unreadable", "Bio-Formats could not read plane %d of channel %d: %s", ...
        plane, channel, java_message(ME))
end

end

function mode = tiff_mode(S, nPages)
%TIFF_MODE BigTIFF for a file that could pass a TIFF's 4 GB, else TIFF.
% Taken at 8 bytes a pixel, the widest there is.

mode = "w";

if S.height * S.width * nPages * 8 > 4e9
    mode = "w8";
end

end

function text = description(method, S, planes, channels)
%DESCRIPTION The ImageDescription: what ImageJ reads, then what was projected.
% There is no "images=" line. ImageJ takes one to mean that the pages follow
% each other with nothing in between, which holds only for the TIFFs it writes.

unit = strings(0, 1);

if ~any(isnan(S.pixelSize))
    unit = "unit=micron";
end

lines = ["ImageJ=1.11a"
    "channels=" + numel(channels)
    "mode=grayscale"
    "loop=false"
    unit
    "projection=" + method
    "czi_planes=" + planes(1) + "-" + planes(end)
    "czi_channels=" + join(string(channels), " ")];

text = char(join(lines, newline) + newline);

end

function write_page(file, page, iPage, text, pixelSize)
%WRITE_PAGE Add one page to an open TIFF.
% The Tiff class rather than IMWRITE, which can write neither single pixels nor
% a resolution without a unit.

if iPage > 1
    file.writeDirectory();
end

bytesPerPixel = numel(typecast(cast(0, class(page)), "uint8"));

tags = struct();
tags.ImageLength = size(page, 1);
tags.ImageWidth = size(page, 2);
tags.SamplesPerPixel = 1;
tags.BitsPerSample = 8 * bytesPerPixel;
tags.SampleFormat = Tiff.SampleFormat.UInt;
tags.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
tags.Compression = Tiff.Compression.None;
tags.Photometric = Tiff.Photometric.MinIsBlack;
tags.RowsPerStrip = max(1, floor(2^20 / (size(page, 2) * bytesPerPixel)));

if isfloat(page)
    tags.SampleFormat = Tiff.SampleFormat.IEEEFP;
elseif startsWith(class(page), "int")
    tags.SampleFormat = Tiff.SampleFormat.Int;
end

if ~any(isnan(pixelSize))
    % Pixels per micron, with no TIFF unit, as ImageJ writes it: the unit is in
    % the description.
    tags.XResolution = 1 / pixelSize(1);
    tags.YResolution = 1 / pixelSize(2);
    tags.ResolutionUnit = Tiff.ResolutionUnit.None;
end

if iPage == 1
    tags.ImageDescription = text;
end

file.setTag(tags);
file.write(page);

end

function close_files(files)
%CLOSE_FILES Close every TIFF still open.

for iFile = 1:numel(files)
    close(files{iFile});
end

end

function delete_files(paths)
%DELETE_FILES Delete whichever of these files are there.

for path = reshape(paths(isfile(paths)), 1, [])
    delete(path);
end

end

function text = first_line(text)
%FIRST_LINE The first line of a message, for one cell of the table.

lines = splitlines(strtrim(string(text)));
text = lines(1);

end

function print_rows(iFile, nFiles, T)
%PRINT_ROWS Say what became of one .czi.

fprintf("[%d/%d] %s\n", iFile, nFiles, T.Source(1));

for iRow = 1:height(T)
    counts = "";

    if ~isnan(T.NPlanes(iRow))
        counts = sprintf(" (%d planes, %d channels)", T.NPlanes(iRow), T.NChannels(iRow));
    end

    reason = "";

    if T.Reason(iRow) ~= ""
        reason = ": " + T.Reason(iRow);
    end

    fprintf("    %s -> %s%s%s\n", T.Status(iRow), T.Output(iRow), counts, reason);
end

end
