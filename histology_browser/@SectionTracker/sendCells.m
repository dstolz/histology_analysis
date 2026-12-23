function shortfall = sendCells(obj, updates)
%SENDCELLS Send one batch of cells, keeping apart refused and unanswered.
% Internal. An error with any identifier other than
% SectionTracker:WriteUnconfirmed means the batch was not written.
%
% Returns
%   shortfall: Sentence saying that Google wrote fewer cells than were sent,
%     or "" when it accounts for all of them. The caller raises it after
%     looking at what the sheet holds, which matters more. A blank that was
%     sent is not counted against Google, since clearing a cell that is
%     already empty may not be reported as an update.
%
% See also GSHEET.UPDATEVALUES.

shortfall = "";

try
    nUpdated = obj.Transport.updateValues(updates);
catch ME
    if strcmp(ME.identifier, "gsheet:WriteUnconfirmed")
        error("SectionTracker:WriteUnconfirmed", "%s", ME.message)
    end

    rethrow(ME)
end

nExpected = 0;

for iUpdate = 1:numel(updates)
    nExpected = nExpected + sum(string(updates(iUpdate).values) ~= "", "all");
end

if nUpdated < nExpected
    shortfall = sprintf("Google reports %d cell(s) written of the %d sent.", ...
        nUpdated, nExpected);
end

end
