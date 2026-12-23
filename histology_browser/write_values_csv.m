function info = write_values_csv(csvPath, distance, intensity)
% write_values_csv
%   info = write_values_csv(csvPath, distance, intensity)
%
% Write a line profile in the same layout MACRO_Batch_LineMeasure saves, so a
% profile remeasured in MATLAB drops straight into the existing analysis
% pipeline: a distance_pixel_index,intensity header followed by one row per
% sample.
%
% Distances are written with four decimals, as Fiji writes them, unless the
% samples are less than 0.01 apart: then four would round the spacing away, and
% as many more are written as it takes to keep it. Intensities
% keep seven significant digits, which covers both the near-zero background
% and the bright end of a 32-bit projection without padding out the file.
%
% Parameters
%   csvPath: Destination CSV path.
%   distance: Distance of each sample from the start of the line.
%   intensity: Mean intensity at each sample.
%
% Returns
%   info: Struct with fields csvPath and nSamples.
%
% See also MEASURE_LINE_PROFILE, COMBINE_VALUES_CSV.

arguments
    csvPath (1,1) string
    distance (:,1) double
    intensity (:,1) double
end

if numel(distance) ~= numel(intensity)
    error("write_values_csv:LengthMismatch", ...
        "distance has %d samples but intensity has %d.", numel(distance), numel(intensity));
end

folder = fileparts(csvPath);

if folder ~= "" && ~isfolder(folder)
    mkdir(folder);
end

fid = fopen(csvPath, "w");

if fid < 0
    error("write_values_csv:CannotOpen", "Could not open %s for writing.", csvPath);
end

text = sprintf("distance_pixel_index,intensity\n") ...
    + sprintf("%." + distance_decimals(distance) + "f,%.7g\n", [distance, intensity]');
nWritten = fprintf(fid, "%s", text);

% A full disk can show up only when the file is closed.
closed = fclose(fid);

if nWritten ~= strlength(text) || closed ~= 0
    error("write_values_csv:CannotWrite", "Could not write all of %s.", csvPath);
end

info = struct("csvPath", csvPath, "nSamples", numel(distance));

end

function n = distance_decimals(distance)
%DISTANCE_DECIMALS Decimals that keep the sample spacing: 4, as Fiji has, from 0.01 up.
% The margin keeps a spacing of exactly 0.01, which is a hair under it once
% differences are taken, on Fiji's side.

n = 4;
steps = diff(distance);
steps = steps(isfinite(steps) & steps > 0);

if isempty(steps)
    return
end

spacing = median(steps);

if spacing < 0.01 * (1 - 1e-6)
    n = min(ceil(-log10(spacing)) + 4, 15);
end

end
