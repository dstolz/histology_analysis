function replace_export_files(targets, finished, options)
% replace_export_files
%   replace_export_files(targets, finished)
%
% Put the files of one export in their places as a set: either all of them are
% the new ones, or all of them are what they were.
%
% The files that are there are moved aside first, within their folder, so one
% that is open in another program is found out before anything is replaced. When
% a step fails, what had been put in place is taken out, the earlier files are
% moved back, and the error is raised. The earlier files are not copied, and are
% removed once the new set is whole.
%
% Parameters
%   targets: Files to put in place.
%   finished: For each of them, the complete file to move there. One that was
%       not moved is left for the caller.
%   options.moveFcn: Moves a file, called like MOVEFILE with (source,
%       destination, "f"). Not used to put files back. For tests.
%
% Errors
%   replace_export_files:CannotReplace, after which the files are as they were,
%   and replace_export_files:NotRestored when an earlier file could not be moved
%   back; that message says where it is.
%
% See also REPLACE_ROI_FILES, HISTOLOGYIMAGEBROWSER/ONEXPORTPROFILES.

arguments
    targets (:,1) string
    finished (:,1) string
    options.moveFcn (1,1) function_handle = @movefile
end

existed = isfile(targets);
aside = strings(size(targets));

try
    for iFile = reshape(find(existed), 1, [])
        kept = string(tempname(char(fileparts(targets(iFile))))) + ".earlier";
        [ok, message] = options.moveFcn(targets(iFile), kept, "f");

        if isfile(kept) && ~isfile(targets(iFile))
            aside(iFile) = kept;
        end

        if ~ok || aside(iFile) == ""
            error("replace_export_files:CannotReplace", ...
                "Cannot replace %s. It may be open in another program. %s", ...
                targets(iFile), string(message));
        end
    end

    for iFile = 1:numel(targets)
        % A file moved onto a folder would go into it.
        if isfolder(targets(iFile))
            error("replace_export_files:CannotReplace", ...
                "Cannot write %s: a folder has that name.", targets(iFile));
        end

        [ok, message] = options.moveFcn(finished(iFile), targets(iFile), "f");

        if ~ok || ~isfile(targets(iFile))
            error("replace_export_files:CannotReplace", "Cannot write %s: %s", ...
                targets(iFile), string(message));
        end
    end
catch ME
    put_back(targets, existed, aside, ME);
    rethrow(ME);
end

remove_files(aside(aside ~= ""));

end

function put_back(targets, existed, aside, cause)
%PUT_BACK Undo what had been changed when a step failed.
% A file that was there and was not moved aside is still the earlier one.

lost = strings(0, 1);

for iFile = 1:numel(targets)
    if existed(iFile) && aside(iFile) == ""
        continue
    end

    remove_files(targets(iFile));

    if ~existed(iFile)
        continue
    end

    if ~isfile(targets(iFile))
        [~, ~] = movefile(aside(iFile), targets(iFile), "f");
    end

    if isfile(aside(iFile))
        lost(end + 1, 1) = targets(iFile) + " (it is " + aside(iFile) + ")"; %#ok<AGROW>
    end
end

if ~isempty(lost)
    error("replace_export_files:NotRestored", ...
        "%s The earlier files were put back except for: %s.", string(cause.message), join(lost, "; "));
end

end

function remove_files(files)
%REMOVE_FILES Delete those of these files that are there.

for iFile = 1:numel(files)
    if isfile(files(iFile))
        delete(files(iFile));
    end
end

end
