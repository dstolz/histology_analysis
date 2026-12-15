function tf = start(opts)
%HISTDB.START Start the lab database client's sender in this MATLAB, when the database is turned on here.
%   tf = histdb.start()
%   tf = histdb.start(Parent = fig)   % the window that may show the client's subject dialog
%
% The sender is a timer of the client (labclient.Sync.start): it sends what
% waits in the outbox, a record at a time, and never while sending is
% suspended (histdb.suspend). It is started once per MATLAB; calling this
% again does nothing more. The lamp (histdb.addLamp) and the Database window
% start it too; histdb.Run calls this when a run's record went to the outbox,
% so a script with no window still sends what it recorded.
%
% TF is false, and nothing happens, without the client. Never an error.
%
% See also HISTDB.ADDLAMP, HISTDB.SUSPEND, LABCLIENT.SYNC.

arguments
    opts.Parent = []
end

tf = false;
try
    if histdb.available()
        labclient.Sync.start(Parent = opts.Parent, IfEnabled = true);
        tf = true;
    end
catch
end
end
