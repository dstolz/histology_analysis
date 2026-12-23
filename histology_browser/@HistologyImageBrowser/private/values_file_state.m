function state = values_file_state(valuesPath)
%VALUES_FILE_STATE What a values file is now, to tell later whether it is still that.
%
% Returns
%   state: Struct with fields
%      - key: MEASUREKEY of the file: its path, size and time.
%      - fingerprint: HISTDB.FINGERPRINT of it, for a provenance record.
%
% See also ONLOADDATA, REMEMBERVALUESFILE, READPROFILE, EXPORTTABLE.

arguments
    valuesPath (1,1) string
end

% The key first, so a file that changes in between does not match it later.
state = struct( ...
    "key", HistologyImageBrowser.measureKey(valuesPath), ...
    "fingerprint", histdb.fingerprint(valuesPath));

end
