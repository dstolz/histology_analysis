function file = saveTracked(file, name, value, opts)
%HISTDB.SAVETRACKED Save VALUE to a MAT file as variable NAME, and record the run that made it.
%   histdb.saveTracked("histology_ACxProfiles.mat", "histology", histology)
%   histdb.saveTracked(..., Pipeline = "histology_analysis/browser_export", ...
%       Inputs = paths, Parameters = s)
%   histdb.saveTracked(..., Snapshot = F)
%
% The same file save(file, name) would write: .mat is added to a name with no
% extension. Its provenance record
% (histdb.Run) names the file as the output and, as inputs, the files given
% in Inputs, or, for a sections table exported from the histology browser,
% the values, ROI and surface files its rows were read from and the images
% its profiles were measured from (histdb.tableInputs; an image is recorded by
% its size and time, not hashed).
%
% Snapshot is what those files were when they were read (histdb.fingerprint).
% Without it, a table that carries one as the field InputSnapshot of its
% UserData (T.Properties.UserData.InputSnapshot) is recorded with that: a file
% edited or removed between the export and the save is then recorded as it was
% read, and flagged. A sections table's inputs are the files its snapshot names
% (histdb.tableInputs), whatever is on disk now. With neither, the files are
% recorded as they are now.
%
% Returns the absolute path of the file written.
%
% See also HISTDB.RUN, HISTDB.TABLEINPUTS.

arguments
    file (1,1) string
    name (1,1) string
    value
    opts.Pipeline (1,1) string = "histology_analysis/browser_export"
    opts.Inputs string = string(missing)
    opts.Parameters = struct()
    opts.SubjectId (1,1) string = ""
    opts.Snapshot = []
end

[~, ~, ext] = fileparts(file);
if ext == ""
    file = file + ".mat";   % as save would, so that the record names the file written
end
file = absolutePath(file);
run = histdb.Run(opts.Pipeline, Parameters = opts.Parameters, SubjectId = opts.SubjectId);

inputs = strings(0, 1);
kinds = strings(0, 1);
snapshot = opts.Snapshot;
if isscalar(opts.Inputs) && ismissing(opts.Inputs)
    if istable(value)
        try
            T = value;   % the table saved is VALUE, untouched
            carried = T.Properties.UserData;
            if ~isempty(snapshot)
                T.Properties.UserData = struct("InputSnapshot", snapshot);
            elseif isstruct(carried) && isscalar(carried) && isfield(carried, "InputSnapshot")
                snapshot = carried.InputSnapshot;
            end
            [inputs, kinds] = histdb.tableInputs(T);
        catch ME
            warning("histdb:Provenance", "The files the table came from could not be found for its " + ...
                "provenance record: %s", ME.message);
        end
    end
else
    inputs = reshape(opts.Inputs, [], 1);
    kinds = repmat("histology_section_files", numel(inputs), 1);
end
for kind = reshape(unique(kinds, "stable"), 1, [])
    run.input(inputs(kinds == kind), Role = "derived", Kind = kind, ...
        Hash = kind ~= "projection_image", Snapshot = snapshot);
end
run.willWrite(file);
run.output(file, Role = "derived", Kind = "mat");

S.(name) = value;
try
    save(file, "-struct", "S");
catch ME
    run.fail(ME);
    rethrow(ME);
end

run.finish();

end
