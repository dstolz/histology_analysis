function run = record_start(settings, data, pipeline, files, roles)
%RECORD_START Begin the provenance record of files about to be saved from the browser.
% The view (captureSettings), the analysis settings the sections were
% prepared with, and the files they came from (ecm_prepare_analysis_data's
% sourceFiles), beside the files written (histdb.Run). Called before the
% write, so that the record knows what each file replaces; RECORD_FINISH
% closes it. Keeping it never changes a file or stops the save: RUN is [] when
% it could not be begun.
%
% An analysis that fingerprinted its source files when it was prepared
% (sourceSnapshots) has them recorded as they were then, not as they are now.
% The fingerprints are the record's inputs, and are not repeated among the
% settings.

run = [];

try
    analysis = struct();
    snapshots = [];
    sources = source_files(data);

    if isfield(data, "options") && isstruct(data.options)
        analysis = data.options;

        if isfield(analysis, "sourceSnapshots")
            snapshots = analysis.sourceSnapshots;
            analysis = rmfield(analysis, "sourceSnapshots");
        end
    end

    % A source named without its folder was in the folder that was current
    % then, which the fingerprint holds.
    if isstruct(snapshots) && isfield(snapshots, "path") && ...
            numel(snapshots) == numel(unique(sources))
        sources = reshape(string({snapshots.path}), [], 1);
    end

    run = histdb.Run(pipeline, Parameters = struct("View", settings, "Analysis", analysis));
    run.input(sources, Kind = "ecm_sections", Snapshot = snapshots);
    run.willWrite(files);

    for k = 1:numel(files)
        run.output(files(k), Role = roles(k), Kind = "ecm_browser_export");
    end
catch ME
    run = [];
    warning("histdb:Provenance", "No provenance record is kept of this save: %s", ME.message);
end

end
