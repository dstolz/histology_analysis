function [tf, why] = available(opts)
%HISTDB.AVAILABLE True when the lab database client can be used here; WHY says in a sentence when not.
%   tf = histdb.available()
%   [tf, why] = histdb.available(Refresh = true)   % look again (tests)
%
% histology_analysis records its work in the lab database through the lab
% database client, the submodule external/CarasLabDB-client of this
% repository (one setup, one password, one outbox and one sender per
% computer). This package, histdb, is the only code here that uses it, and
% this function the only one that decides whether it can: everything else in
% histdb does nothing when it says false.
%
% The client is loaded once per MATLAB with useLabClient (23, the interface
% version this program uses), and this program is registered with it as the tool
% "histology_analysis". When another program in the same MATLAB loaded an
% older client first, the answer is false and WHY names both copies: update
% that program's submodule, or use a MATLAB of its own.
% It needs MATLAB R2024b or later; on an older release, or with the submodule
% not checked out (git submodule update --init), the answer is false and WHY
% says so. The environment variable HISTDB_NO_CLIENT=1 makes the answer false
% whatever is installed (tools\Run-Tests.ps1 -WithoutClient), so a run can
% prove the analyses do not need the client.
%
% Never an error: a client that is missing, too old or broken is "false".
%
% Without the client nothing is lost: every analysis run still writes its
% provenance record beside its outputs (histdb.Run), and histdb.backfill
% puts those records in the outbox once the client is here.
%
% See also HISTDB.RUN, HISTDB.BACKFILL, HISTDB.CAPTURING.

arguments
    opts.Refresh (1,1) logical = false
end

persistent known reason

if opts.Refresh
    known = [];
end

if string(getenv("HISTDB_NO_CLIENT")) == "1"
    tf = false;
    why = "The lab database client is turned off (HISTDB_NO_CLIENT=1).";
    return
end

if isempty(known)
    known = false;
    try
        if isMATLABReleaseOlderThan("R2024b")
            reason = "The lab database client needs MATLAB R2024b or later.";
        else
            root = fileparts(fileparts(mfilename("fullpath")));
            folder = fullfile(root, "external", "CarasLabDB-client");
            if isfile(fullfile(folder, "useLabClient.m"))
                addpath(folder);
                [known, reason] = useLabClient(23);
                if known
                    labclient.Sync.registerTool("histology_analysis");
                end
            else
                reason = "The lab database client is missing: run git submodule update --init.";
            end
        end
    catch ME
        known = false;
        reason = "The lab database client could not be loaded: " + string(ME.message);
    end
end

tf = known;
why = string(reason);

end
