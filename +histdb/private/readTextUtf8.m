function t = readTextUtf8(file)
%READTEXTUTF8 A text file's contents, read as UTF-8 (as writeTextAtomic writes), as one string.
%   Errors (histdb:CannotRead) when the file cannot be opened.
fid = fopen(file, "r");
if fid < 0
    error("histdb:CannotRead", "Cannot read %s.", file);
end
closeFile = onCleanup(@() fclose(fid));
bytes = reshape(fread(fid, Inf, "*uint8"), 1, []);
t = string(native2unicode(bytes, "UTF-8"));
end
