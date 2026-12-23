function writeTextAtomic(file, text)
%WRITETEXTATOMIC Write TEXT (UTF-8) to FILE through a temporary file and a rename.
%   A reader sees the whole file or none of it, and a crash leaves at most a
%   stray .partial file, never half a record. Errors (histdb:CannotWrite)
%   when not every byte was written (a full disk): FILE is then not made.

folder = fileparts(file);
if folder ~= "" && ~isfolder(folder)
    mkdir(folder);
end
tmp = file + ".partial";
fid = fopen(tmp, "w", "n", "UTF-8");
if fid < 0
    error("histdb:CannotWrite", "Cannot write %s.", tmp);
end
bytes = unicode2native(char(text), "UTF-8");
nWritten = fwrite(fid, bytes);
closed = fclose(fid);   % what was still buffered is written here, so a full disk may show only now
if nWritten ~= numel(bytes) || closed ~= 0
    if isfile(tmp); delete(tmp); end
    error("histdb:CannotWrite", "Cannot write all of %s: %d of %d bytes were written.", file, nWritten, numel(bytes));
end
[ok, msg] = movefile(tmp, file, "f");
if ~ok
    if isfile(tmp); delete(tmp); end
    error("histdb:CannotWrite", "Cannot write %s: %s", file, msg);
end
end
