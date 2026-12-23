function [bytes, ok] = read_file_bytes(file)
% read_file_bytes
%   [bytes, ok] = read_file_bytes(file)
%
% Read a file's exact contents, to tell whether two files, or one file at two
% moments, hold the same bytes.
%
% Parameters
%   file: Path of the file.
%
% Returns
%   bytes: Column of uint8, empty when the file could not be read.
%   ok: True when the file was read.
%
% See also WRITE_ROI_SET, REPLACE_ROI_FILES.

arguments
    file (1,1) string
end

bytes = zeros(0, 1, "uint8");
ok = false;

fid = fopen(file, "r");

if fid < 0
    return
end

bytes = fread(fid, inf, "*uint8");
fclose(fid);
ok = true;

end
