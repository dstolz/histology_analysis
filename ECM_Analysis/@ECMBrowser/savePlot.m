function file = savePlot(obj, filename)
    %SAVEPLOT Write the plot to a file, without the panel beside it.
    %   B.savePlot()                   asks where, and in what format
    %   B.savePlot("profiles.pdf")
    %
    % The format is the extension: PNG, TIFF, and JPEG are written at
    % the resolution the Export menu is set to, PDF, EPS, and SVG as
    % vector graphics that stay sharp however large they are printed,
    % and .fig as the figure itself, to be opened and edited later.
    % What was written is handed back, and "" if the dialog was
    % canceled or the write failed.

    arguments
        obj
        filename (1,1) string = ""
    end

    file = "";

    if ~obj.canExport()
        return
    end

    if filename == ""
        filename = obj.askForFile(obj.PlotFormats, "Save plot", obj.defaultFileName());

        if filename == ""
            return
        end
    end

    [~, ~, ext] = fileparts(filename);
    ext = lower(string(ext));

    if ext == ""
        ext = ".png";
        filename = filename + ext;
    end

    [background, note] = obj.backgroundArg(ext);

    % Read before the figure is drawn, because a control changed while it is
    % being drawn is not part of it.
    settings = obj.captureSettings();

    f = obj.exportFigure();
    closeWhenDone = onCleanup(@() delete(f));

    run = record_start(settings, obj.Data, ...
        "histology_analysis/ecm_browser_plot", filename, "figure");

    try
        write_plot(f, filename, background, obj.ExportResolution)
    catch ME
        record_finish(run, ME)
        uialert(obj.Fig, ME.message, "Could not save the plot");
        return
    end

    file = filename;
    record_finish(run)
    obj.setNotice("Saved " + filename + note + source_note(obj.Data));

end
