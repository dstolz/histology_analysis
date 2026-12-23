function restore = histdb_test_fallback()
%HISTDB_TEST_FALLBACK Point the provenance fallback folder at a temporary one until RESTORE is cleared.
%   restore = histdb_test_fallback()
%
% histdb.Run writes a record there when a run has no output folder, and
% histdb.backfill reads every record in it, so a test that uses either would
% touch or count the real records of the person running it. The folder is
% found from one environment variable on each platform
% (histdb.Run.fallbackFolder), which is set for the test and put back after.
%
% See also HISTDB_TEST_CLIENT, HISTDBCLIENTTEST, HISTDBRUNTEST.

if ispc
    name = "LOCALAPPDATA";
elseif ismac
    name = "HOME";
else
    name = "XDG_DATA_HOME";
end

previous = getenv(name);
folder = string(tempname);
mkdir(folder);
setenv(name, char(folder));
restore = onCleanup(@() putBack(name, previous, folder));
end

function putBack(name, previous, folder)
setenv(name, previous);
if isfolder(folder)
    [~, ~] = rmdir(folder, "s");   % what a program started meanwhile still holds is left to the system
end
end
