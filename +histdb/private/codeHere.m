function code = codeHere(refresh)
%CODEHERE The code that is running, for a provenance record (histology_code_version). Never an error.
%   REFRESH asks git now; false takes an answer up to a minute old.
try
    code = histology_code_version(Refresh = refresh);
catch ME
    code = struct("Version", "unknown", "Text", "unknown (" + string(ME.message) + ")", ...
        "MatlabRelease", string(version));
end
end
