function g = isolate()
%HISTDB.ISOLATE Test support: the client's settings, folder, password and sender are temporary until G is cleared.
%   g = histdb.isolate();   % ... tests ...;   clear g
%
% Until G is cleared the lab database client reads no settings of this
% computer, keeps its outbox in an empty temporary folder and its password
% in memory, and starts no sender: a test that runs an analysis or opens an
% app cannot put a record in a person's outbox, start their sender or reach
% the lab's server. The database is off in it until a test turns it on
% (tests/histdb_test_client). Without the client there is nothing to
% isolate, and G is an object whose clearing does nothing.
%
% See also RUN_HISTOLOGY_TESTS, HISTDB_TEST_CLIENT.

g = onCleanup(@() []);
try
    if histdb.available()
        h = {labclient.Prefs.useTemporary(), labclient.DB.useTemporary(), ...
            labclient.Secrets.useFake(), labclient.Sync.useManual()};
        g = onCleanup(@() release(h));
    end
catch ME
    warning("histdb:Isolate", "The lab database client could not be isolated: %s", ME.message);
end
end

function release(h)
for k = numel(h):-1:1
    if isvalid(h{k}); delete(h{k}); end
end
end
