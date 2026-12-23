function record_finish(run, failure)
%RECORD_FINISH Close the record RECORD_START began, once the files are written.
% With FAILURE, the error that stopped the write, the record says that the save
% failed and names only the files it changed.

if isempty(run)
    return
end

try
    if nargin < 2
        run.finish();
    else
        run.fail(failure);
    end
catch ME
    warning("histdb:Provenance", "The provenance record of this save was not kept: %s", ME.message);
end

end
