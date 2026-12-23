function p = absolutePath(p)
%ABSOLUTEPATH P made absolute against the current folder (a path that already is, as it is).
%   On Linux and macOS a leading "~" is the user's home folder, as it is for
%   the functions that read and write the file.
p = string(p);
if ~ispc && (p == "~" || startsWith(p, "~/"))
    home = string(getenv("HOME"));
    if home ~= ""
        p = home + regexprep(p, "^~", "");
    end
end
if ~(startsWith(p, ["/", "\"]) || ~isempty(regexp(p, "^[A-Za-z]:", "once")))
    p = string(fullfile(pwd, p));
end
end
