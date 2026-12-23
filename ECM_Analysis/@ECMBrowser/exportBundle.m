function [written, failed] = exportBundle(obj, baseFile)
    %EXPORTBUNDLE Write the figure, its numbers, and its account, under one name.
    %   B.exportBundle("D:/figures/figure2")
    %   [written, failed] = B.exportBundle("D:/figures/figure2")
    %
    % Seven files, named from BASEFILE:
    %   figure2.pdf, figure2.png   the plot
    %   figure2_long.csv           one row per sample (SAVEDATA's "long")
    %   figure2_sections.csv       one row per section ("sections")
    %   figure2_groups.csv         the group means, bands, and counts ("groups")
    %   figure2_summary.txt        the written account (SUMMARYTEXT)
    %   figure2_view.m             the commands that rebuild it (VIEWCOMMANDS)
    % An extension the bundle uses itself is taken off BASEFILE first, and
    % files already under these names are replaced.
    %
    % All seven are made from one view: the numbers, the figure, and the
    % texts are put together before the first file is written, and a view
    % changed meanwhile writes nothing. WRITTEN names the files written, and
    % FAILED has one line per file that was not, saying why. A file that
    % cannot be written costs only itself: the others are written and kept.
    % The status line says the same, and one provenance record names them.
    %
    % See also SAVEPLOT, SAVEDATA, SUMMARYTEXT, VIEWCOMMANDS.

    arguments
        obj
        baseFile (1,1) string {mustBeNonzeroLengthText}
    end

    written = strings(0, 1);
    failed = strings(0, 1);

    if ~obj.canExport(NeedsDepth = true)
        return
    end

    [files, roles] = bundle_files(baseFile);

    settings = obj.captureSettings();
    styles = obj.styleCommands("B");

    try
        samples = obj.viewTable("long");
        sections = obj.viewTable("sections");
        groups = obj.viewTable("groups");

        % Drawing the figure lets waiting callbacks run. A redraw one of
        % them asks for is put off until the figure is finished.
        holding = ~obj.IsRefreshing;

        if holding
            obj.IsRefreshing = true;
            release = onCleanup(@() obj.setNotRefreshing());
        end

        f = obj.exportFigure();
        closeWhenDone = onCleanup(@() delete(f));

        % After the figure, because the counts and caveats in the account
        % are those of the last draw.
        account = splitlines(obj.summaryText());
        commands = obj.viewCommands();

        changed = ~isequaln(obj.captureSettings(), settings) || ...
            ~isequal(obj.styleCommands("B"), styles);

        clear release

        if holding && obj.RefreshPending
            obj.refresh();
        end
    catch ME
        failed = files + ": " + one_line(ME.message);
        obj.setNotice("The bundle was not written: " + one_line(ME.message));
        return
    end

    if changed
        why = "the view was changed while its figure was drawn";
        failed = files + ": " + why;
        obj.setNotice("The bundle was not written: " + why + ". Export it again.");
        return
    end

    background = obj.backgroundArg(".pdf");
    [paper, note] = obj.backgroundArg(".png");
    dpi = obj.ExportResolution;

    writers = { ...
        @() write_plot(f, files(1), background, dpi), ...
        @() write_plot(f, files(2), paper, dpi), ...
        @() writetable(samples, files(3)), ...
        @() writetable(sections, files(4)), ...
        @() writetable(groups, files(5)), ...
        @() writelines(account, files(6)), ...
        @() writelines(commands, files(7))};

    run = record_start(settings, obj.Data, ...
        "histology_analysis/ecm_browser_bundle", files, roles);

    for k = 1:numel(files)
        try
            writers{k}();

            if ~isfile(files(k))
                error("ECMBrowser:NotWritten", "no file was made")
            end

            written(end+1, 1) = files(k); %#ok<AGROW>
        catch ME
            failed(end+1, 1) = files(k) + ": " + one_line(ME.message); %#ok<AGROW>
        end
    end

    if isempty(failed)
        record_finish(run)
        obj.setNotice("Saved " + strjoin(short_name(written), ", ") + ...
            note + source_note(obj.Data));
        return
    end

    record_finish(run, MException("ECMBrowser:BundleIncomplete", "%s", ...
        "Not written: " + strjoin(failed, "; ")))

    kept = "nothing";

    if ~isempty(written)
        kept = strjoin(short_name(written), ", ");
    end

    obj.setNotice("Not written: " + strjoin(failed, "; ") + ...
        " | Saved " + kept + source_note(obj.Data));

end

function text = one_line(text)
%ONE_LINE An error message without its line breaks.

text = strtrim(regexprep(string(text), "\s+", " "));

end

function names = short_name(files)
%SHORT_NAME Each file's name and extension, without its folder.

[~, stem, ext] = fileparts(files);
names = stem + ext;

end
