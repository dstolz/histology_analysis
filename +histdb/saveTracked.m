function file = saveTracked(file, name, value, opts)
%HISTDB.SAVETRACKED Save VALUE to a MAT file as variable NAME, and record the run that made it.
%   histdb.saveTracked("histology_ACxProfiles.mat", "histology", histology)
%   histdb.saveTracked(..., Pipeline = "histology_analysis/browser_export", ...
%       Inputs = paths, Parameters = s)
%   histdb.saveTracked(..., Snapshot = F)
%
% The same file save(file, name) would write. Its provenance record
% (histdb.Run) names the file as the output and, as inputs, the files given
% in Inputs, or, for a sections table exported from the histology browser,
% the values, ROI and surface files its rows were read from and the images
% its profiles were measured from (histdb.tableInputs; an image is recorded by
% its size and time, not hashed).
%
% Snapshot is what those files were when they were read (histdb.fingerprint).
% Without it, a table that carries one as the field InputSnapshot of its
% UserData (T.Properties.UserData.InputSnapshot) is recorded with that: a file
% edited between the export and the save is then recorded as it was read, and
% flagged. With neither, the files are recorded as they are now.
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

file = absolutePath(file);
run = histdb.Run(opts.Pipeline, Parameters = opts.Parameters, SubjectId = opts.SubjectId);

inputs = strings(0, 1);
images = strings(0, 1);
snapshot = opts.Snapshot;
if isscalar(opts.Inputs) && ismissing(opts.Inputs)
    if istable(value)
        try
            [inputs, kinds] = histdb.tableInputs(value);
            images = inputs(kinds == "projection_image");
            inputs = inputs(kinds ~= "projection_image");
            carried = value.Properties.UserData;
            if isempty(snapshot) && isstruct(carried) && isscalar(carried) && isfield(carried, "InputSnapshot")
                snapshot = carried.InputSnapshot;
            end
        catch ME
            warning("histdb:Provenance", "The files the table came from could not be found for its " + ...
                "provenance record: %s", ME.message);
        end
    end
else
    inputs = opts.Inputs;
end
run.input(inputs, Role = "derived", Kind = "histology_section_files", Snapshot = snapshot);
run.input(images, Role = "derived", Kind = "projection_image", Hash = false, Snapshot = snapshot);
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
