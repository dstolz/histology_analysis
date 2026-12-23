function h = sha256File(file)
%SHA256FILE SHA-256 of a file as 64 lowercase hexadecimal digits, read in 16 MB chunks.
%   Java's MessageDigest, so it needs no toolbox and no other process.
%   Errors (histdb:CannotRead) when the file cannot be opened, or when fewer
%   or more bytes were read than the file holds: a read that stopped early (a
%   locked file, a lost network share) must not give a hash of other bytes.

md = java.security.MessageDigest.getInstance("SHA-256");
fid = fopen(file, "r");
if fid < 0
    error("histdb:CannotRead", "Cannot read %s to hash it.", file);
end
closeFile = onCleanup(@() fclose(fid));
chunk = 16 * 2^20;
nRead = 0;
while true
    data = fread(fid, chunk, "*uint8");
    if isempty(data)
        break
    end
    nRead = nRead + numel(data);
    md.update(data);
end
d = dir(file);
if isscalar(d) && double(d.bytes) ~= nRead
    error("histdb:CannotRead", "Read %d of the %d bytes of %s: it was not hashed.", nRead, d.bytes, file);
end
h = string(lower(reshape(dec2hex(typecast(md.digest(), "uint8"), 2)', 1, [])));
end
