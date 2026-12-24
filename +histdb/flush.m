function res = flush(opts)
%HISTDB.FLUSH Send what waits in the outbox now, for at most Budget seconds.
%   res = histdb.flush()               % 10 seconds at most
%   res = histdb.flush(Budget = 30)
%
% For a script or a batch that has no window, after its run: a program with a
% window lets the sender's timer send (histdb.start, the lamp). Nothing is
% sent while sending is suspended (histdb.suspend), that is while a run is
% going; never call it during a run.
%
% RES counts what the client did (labclient.Sync.flush): sent, pending, held,
% failed and unreadable (damaged files), and message, a sentence when nothing
% could be sent. Without the client nothing was sent, and message says why.
% Never an error.
%
% See also HISTDB.START, HISTDB.SUSPEND, LABCLIENT.SYNC.

arguments
    opts.Budget (1,1) double {mustBeNonnegative} = 10
end

res = struct("sent", 0, "pending", 0, "held", 0, "failed", 0, "unreadable", 0, "message", "");

[ok, why] = histdb.available();
if ~ok
    res.message = "Nothing was sent: " + why;
    return
end

try
    if labclient.Sync.suspended()
        res.message = "Nothing was sent: sending waits while a run is going (histdb.suspend).";
        return
    end
    res = labclient.Sync.flush(Budget = opts.Budget);
catch ME
    res.message = "Nothing was sent: " + string(ME.message);
end
end
