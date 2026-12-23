function [tf, fingerprint] = valuesFileIsAsRead(obj, valuesPath)
%VALUESFILEISASREAD True while a values file is the one that was read at load.
% The one its samples in the combined data came from, when they are there.
%
% Returns
%   tf: False for a file that was rewritten or removed since, and for one the
%       load did not read.
%   fingerprint: HISTDB.FINGERPRINT of the file as it was read, [] when TF is
%       false.
%
% See also REMEMBERVALUESFILE, READPROFILE, EXPORTTABLE.

arguments
    obj
    valuesPath (1,1) string
end

tf = false;
fingerprint = [];

if ~isfield(obj.Data, "valuesFiles") || ~isKey(obj.Data.valuesFiles, char(valuesPath))
    return
end

state = obj.Data.valuesFiles(char(valuesPath));
tf = isfile(valuesPath) && state.key == HistologyImageBrowser.measureKey(valuesPath);

if tf
    fingerprint = state.fingerprint;
end

end
