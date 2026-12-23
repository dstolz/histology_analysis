function file = saveData(obj, filename, options)
    %SAVEDATA Write the numbers behind the plot to a delimited file.
    %   B.saveData()                                asks where
    %   B.saveData("profiles.csv")
    %   B.saveData("samples.csv", Layout = "long")
    %   B.saveData("sections.csv", Layout = "sections")
    %   B.saveData("means.csv", Layout = "groups")
    %
    % Four layouts, because four different things get asked of one
    % view. "wide" is a depth column and one intensity column per
    % section, which is what a plotting program wants pasted into it.
    % "long" is one row per sample, carrying every field the sections
    % can be grouped or filtered by, which is what a statistics
    % package wants; the depths a section never reached are left out
    % rather than written as blanks. "sections" is one row per section
    % -- the table beside the profiles, with the peak added to it on
    % the scale the plot is drawn on, and the summary metric the Metric
    % control names taken over the depth window on screen. "groups" is one
    % row per depth for each group mean -- the mean, the edges of its
    % error band, and how many sections are behind it at that depth, all
    % as they are drawn -- or one row per mean in the metric summary. See
    % GROUPTABLE for its columns. Where the plot shows the sections or their
    % peaks these are the means Show = group mean would draw.
    %
    % A file named .txt is tab separated and any other text file comma
    % separated. A name with no extension is given .csv, and FILE is the name
    % written.
    %
    % Under a comparison all four are written per comparison rather
    % than per section, and "sections" carries the account of it:
    % which operation between which two values, how many sections
    % went into each side, and the peak of the result.

    arguments
        obj
        filename (1,1) string = ""
        options.Layout (1,1) string ...
            {mustBeMember(options.Layout, ["wide", "long", "sections", "groups"])} = "wide"
    end

    file = "";

    % The profiles are samples of the depth window whatever is shown; the
    % section table is what the plot is made of.
    samples = options.Layout ~= "sections" || ...
        string(obj.ShowDropDown.Value) ~= "peak summary";

    show = string(obj.ShowDropDown.Value);

    if options.Layout == "groups"
        show = obj.meansShow();
    end

    if ~obj.canExport(NeedsDepth = samples, Show = show)
        return
    end

    if filename == ""
        filename = obj.askForFile(obj.DataFormats, ...
            "Save " + options.Layout + " data", ...
            obj.defaultFileName() + " " + options.Layout);

        if filename == ""
            return
        end
    end

    % Settled before anything is recorded, so that the record, the notice,
    % and FILE all name the file that is made.
    [~, ~, ext] = fileparts(filename);
    ext = lower(string(ext));

    if ext == ""
        ext = ".csv";
        filename = filename + ext;
    end

    try
        T = obj.viewTable(options.Layout);
    catch ME
        uialert(obj.Fig, ME.message, "Could not save the data");
        return
    end

    run = record_start(obj.captureSettings(), obj.Data, ...
        "histology_analysis/ecm_browser_data", filename, "derived");

    try
        if ext == ".txt"
            writetable(T, filename, Delimiter = "\t")
        else
            writetable(T, filename)
        end
    catch ME
        record_finish(run, ME)
        uialert(obj.Fig, ME.message, "Could not save the data");
        return
    end

    file = filename;
    record_finish(run)

    note = "";

    if options.Layout == "groups"
        note = obj.meansNote(T);
    end

    obj.setNotice("Saved " + height(T) + " row(s) to " + filename + note + ...
        source_note(obj.Data));

end
