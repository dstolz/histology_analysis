function F = fingerprint(paths, opts)
%HISTDB.FINGERPRINT What files are at the moment they are read, to be recorded by a later run.
%   F = histdb.fingerprint(paths)
%   F = histdb.fingerprint(paths, Hash = false)   % size and time only (large images)
%   F = histdb.fingerprint(paths, Kind = "projection_image")
%   run.input(paths, Snapshot = F)                % later, when a result is saved
%
% Data can stay in memory for hours between the moment its file is read and
% the moment a result is saved from it, and the file can be rewritten in
% between. Take F when the files are read and keep it with the data; a run
% (histdb.Run) given it as Snapshot records the files as they were then, and
% says when one has changed since.
%
% F is a struct array, one element per path, in order and without repeats:
%   path        absolute
%   bytes, mtime   size, and modification time as text with its zone (NaN and
%               "" when there is no such file)
%   sha256      "" with Hash = false, for a file over the limit a run hashes
%               in MATLAB (histdb.Run.hashLimitBytes), and when the file could
%               not be read
%   not_hashed  why a file that should have a SHA-256 has none, else ""
%   kind        Kind: what a run records the files as (histdb.Run's Kind), ""
%               when not given. A table that carries F says with it which of
%               its inputs are what (histdb.tableInputs)
%
% It needs no lab database client and changes nothing. Never an error.
%
% See also HISTDB.RUN, HISTDB.TABLEINPUTS.

arguments
    paths string = strings(0, 1)
    opts.Hash (1,1) logical = true
    opts.Kind (1,1) string = ""
end

F = struct("path", {}, "bytes", {}, "mtime", {}, "sha256", {}, "not_hashed", {}, "kind", {});

try
    limit = histdb.Run.hashLimitBytes();
    paths = unique(paths(strlength(paths) > 0 & ~ismissing(paths)), "stable");
    for p = reshape(paths, 1, [])
        f = struct("path", absolutePath(p), "bytes", NaN, "mtime", "", "sha256", "", "not_hashed", "", ...
            "kind", opts.Kind);
        try
            s = fileSnapshot(f.path);
            f.bytes = s.bytes;
            f.mtime = s.mtime;
            if opts.Hash && ~isfinite(s.bytes)
                f.not_hashed = "there was no such file when it was read";
            elseif opts.Hash && s.bytes <= limit
                f.sha256 = sha256File(f.path);
            end
        catch ME
            f.not_hashed = string(ME.message);
        end
        F(end + 1) = f; %#ok<AGROW>
    end
catch ME
    warning("histdb:Provenance", "The files could not all be fingerprinted: %s", ME.message);
end
end
