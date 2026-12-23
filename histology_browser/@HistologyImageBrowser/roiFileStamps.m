function stamps = roiFileStamps(obj, row, key)
%ROIFILESTAMPS Size and time of one ROI's files as they are on disk now.
% Taken when an edit opens and compared when it is saved, so a line that was
% redrawn in Fiji meanwhile is not overwritten without a word.
%
% Returns
%   stamps: Struct array with fields path, bytes, and datenum, one element for
%      each file the ROI has or would have: its .roi, its values file, and the
%      surface sidecar beside its .roi. A file that is not there has -1 bytes.
%
% See also ONTOGGLEEDITROI, ONSAVEROIEDITS.

entry = obj.roiEntry(row, key);
files = [entry.roiPath; entry.valuesPath; string(surface_mark_path(entry.roiPath))];
files = files(files ~= "");

stamps = struct("path", {}, "bytes", {}, "datenum", {});

for iFile = 1:numel(files)
    stamp = struct("path", files(iFile), "bytes", -1, "datenum", 0);

    if isfile(files(iFile))
        listing = dir(files(iFile));
        stamp.bytes = listing(1).bytes;
        stamp.datenum = listing(1).datenum;
    end

    stamps(end + 1) = stamp; %#ok<AGROW>
end

end
