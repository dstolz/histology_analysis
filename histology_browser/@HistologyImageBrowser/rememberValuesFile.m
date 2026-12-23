function rememberValuesFile(obj, valuesPath, options)
%REMEMBERVALUESFILE Record which bytes a file's samples in the combined data are of.
% ONLOADDATA records every values file as it reads it, and READPROFILE uses the
% combined samples only while the file is still that one. Whatever replaces a
% file and its samples together calls this afterwards. Without the call the file
% no longer matches, and its profile is read from the file itself.
%
% Parameters
%   valuesPath: The values file, as SourceFilePath in the combined data has it.
%   options.Restored: True when the file and the samples are those from before
%       the last call for this file. They are only taken to belong together when
%       the file has the bytes it had then: it may have been rewritten between
%       the load and the save that is being undone.
%
% See also VALUESFILEISASREAD, ONSAVEROIEDITS, ONUNDOLASTSAVE.

arguments
    obj
    valuesPath (1,1) string
    options.Restored (1,1) logical = false
end

if ~isfield(obj.Data, "valuesFiles")
    return
end

known = obj.Data.valuesFiles;
path = char(valuesPath);
state = values_file_state(valuesPath);
before = [];

if isKey(known, path)
    before = known(path);
end

if options.Restored
    if ~isfield(before, "before") || ~same_bytes(before.before, state)
        if ~isempty(before)
            remove(known, path);
        end

        return
    end

    state.before = [];
else
    % One step back is all an undo can go.
    if isfield(before, "before")
        before = rmfield(before, "before");
    end

    state.before = before;
end

known(path) = state;

end

function tf = same_bytes(a, b)
%SAME_BYTES True when two states of a file have one SHA-256.

tf = isstruct(a) && isscalar(a.fingerprint) && isscalar(b.fingerprint) ...
    && a.fingerprint.sha256 ~= "" && a.fingerprint.sha256 == b.fingerprint.sha256;

end
