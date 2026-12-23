function text = summaryText(obj)
    %SUMMARYTEXT A written account of the view, as COPYSUMMARY copies it.
    %   text = B.summaryText()
    %
    % Every choice that decides what the plot means -- the scale, how
    % many sections were pooled to set it, what is shown, split, and
    % filtered -- which is what a figure legend or a methods paragraph
    % has to say, and what a picture of the plot does not hold. The
    % counts and the caveats are the ones the plot was last drawn with,
    % and not whatever notice the status line shows in front of them.
    %
    % See also COPYSUMMARY, VIEWCOMMANDS.

    s = obj.captureSettings();

    lines = "ECM Browser view";
    lines(end+1) = "  Signal: " + s.Signal;
    lines(end+1) = "  Normalize: " + s.Normalize;

    if s.Normalize ~= "none"
        lines(end) = lines(end) + " (" + s.Scope + "), reference " + ...
            s.RefMin + " to " + s.RefMax;
    end

    prepared = obj.preparedText();

    if prepared ~= ""
        lines(end+1) = "  Prepared as: " + prepared;
    end

    lines(end+1) = "  Compare: " + s.Compare;

    if obj.fieldMissing()
        lines(end) = "  Compare: none (" + s.Compare + ...
            " is chosen with no field to compare by)";
    end

    if s.Compare ~= "none" && s.CompareField ~= obj.NoField
        lines(end) = lines(end) + " by " + s.CompareField + ...
            ", against " + s.CompareRef;

        % What the comparison was actually taken within, which is more
        % than Pair within names: MATCHFIELDS adds whatever the plot is
        % split on, so that no comparison spans a tile or a color. A
        % caption has to carry the pairing the numbers were taken under
        % rather than the one that was typed into the control.
        paired = obj.matchFields();

        if isempty(paired)
            lines(end) = lines(end) + ", pooled over every section in view";
        else
            lines(end) = lines(end) + ", paired within " + ...
                strjoin(paired, " x ");
        end
    end

    lines(end+1) = "  Show: " + s.Show;

    if s.Show == "metric summary"
        lines(end) = lines(end) + ", metric " + s.Metric + ...
            " (per section, over the depth window and on the scale above)";
    end

    if ismember(s.Show, ["group mean", "metric summary"])
        lines(end) = lines(end) + ", " + band_text(obj, s.ErrorBand);
    end

    if s.Show == "group mean"
        lines(end) = lines(end) + ...
            ", sections behind the mean: " + string(logical(s.SectionsBehind));
    end

    lines(end+1) = "  Color by: " + s.Group;

    % Said as they are drawn rather than as they are set: a line style
    % field is left in its control but reaches nothing while the plot is
    % points, and a caption should not claim a split the figure lacks.
    aesthetic = obj.aestheticFields();

    if aesthetic(1) ~= obj.NoField
        lines(end+1) = "  Marker by: " + aesthetic(1);
    end

    if aesthetic(2) ~= obj.NoField
        lines(end+1) = "  Line style by: " + aesthetic(2);
    end

    lines(end+1) = "  Tile by: " + strjoin(s.Tile, " x ");
    % One condition to a line, spelled out in full: a caption has room for
    % the values a panel had to abbreviate, and which sections a figure was
    % made from is exactly what a methods paragraph is being asked for.
    if isempty(s.Filters)
        lines(end+1) = "  Filter: " + obj.AllSections;
    else
        conditions = strings(1, numel(s.Filters));

        for k = 1:numel(s.Filters)
            if s.Filters(k).Keep
                operator = " = ";
            else
                operator = " is not ";
            end

            conditions(k) = s.Filters(k).Field + operator + ...
                strjoin(s.Filters(k).Values, ", ");
        end

        % Under the second and later conditions goes the word that
        % combines them, so that a list of three is not left to be read as
        % an AND when it was asked as an OR.
        joiner = lower(string(extractBetween(s.FilterMatch, "(", ")")));
        conditions(2:end) = joiner + " " + conditions(2:end);

        lines = [lines, "  Filter: " + conditions(1), ...
            "          " + conditions(2:end)];
    end

    lines(end+1) = "  " + obj.withUnit("Depth") + ": " + ...
        s.DepthMin + " to " + s.DepthMax;

    if ~isempty(obj.GroupCounts)
        lines(end+1) = "  Per group: " + strjoin(obj.GroupCounts, "; ");
    end

    lines(end+1) = "  " + obj.ViewStatus;

    text = strjoin(lines, newline);

end

function text = band_text(obj, band)
    %BAND_TEXT The error band the plot was drawn with, and how it was taken.
    % Read from the last draw rather than from the control alone: a band
    % that could not be taken from the sections in view is not on the plot,
    % and a caption is not to describe it.

    if band == "none"
        text = "no error band";
        return
    end

    nBanded = obj.DrawnBands(1);
    nMeans = obj.DrawnBands(2);

    if nBanded == 0
        text = "no error band was drawn (" + band + " was asked for)";
        return
    end

    text = "error band " + band;

    switch band
        case "ci95"
            text = text + " (t interval, n - 1 degrees of freedom)";
        case "bootstrap 95%"
            text = text + " (percentile, " + obj.BootReps + " resamples of the " + ...
                obj.columnNoun(2) + ", seed " + sprintf("%d", obj.BootSeed) + ")";
    end

    if nBanded < nMeans
        text = text + ", drawn for " + nBanded + " of " + nMeans + " means";
    end

end
