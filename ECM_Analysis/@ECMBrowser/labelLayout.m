function labelLayout(obj, t, groupField, tileFields, nTiles, edgeLabels, note)
    %LABELLAYOUT Name the axes once for the whole layout.
    % Two or more Tile by fields split the grid on one field down its
    % rows and one across its columns, and that split is what the
    % layout's own axis labels are for -- a reader already has it once
    % on the edges of the grid, not once again in a subtitle. Fewer
    % than two fields leaves nothing to split an axis on, so the axes
    % fall back to naming the quantity every tile plots instead. NOTE is
    % the count of what is drawn, for a title with no split to name.

    if string(obj.ShowDropDown.Value) == "metric summary"
        % The x axis is the split itself rather than a quantity: the
        % ticks under the points already name the groups, so what is
        % said here is the field they are values of. With no field to
        % color by there is one slot holding everything, and naming it
        % "(none)" would say less than saying nothing.
        depthLabel = groupField;

        if groupField == obj.NoField
            depthLabel = "";
        end

        valueLabel = obj.metricLabel();

    elseif string(obj.ShowDropDown.Value) == "peak summary"
        % Named from the analysis rather than from the Signal control,
        % which does not reach the peaks: they were taken from whichever
        % trace ecm_prepare_analysis_data was asked to search.
        depthLabel = obj.withUnit("peak depth from surface");
        valueLabel = obj.withNormalization(strtrim(obj.peakSource() + " peak intensity"));

        if obj.View.Comparison ~= ""
            % The peaks of a comparison are the peaks of the curves
            % drawn from it, not of the trace A.peaks was searched in.
            depthLabel = obj.withUnit("depth of largest difference");
            valueLabel = obj.withNormalization( ...
                string(obj.SignalDropDown.Value) + " intensity there");
        end
    else
        depthLabel = obj.withUnit("depth from cortical surface");
        valueLabel = obj.withNormalization(string(obj.SignalDropDown.Value) + " intensity");
    end

    valueLabel = obj.withComparison(valueLabel);

    % And under it, the comparison written out in the values it was
    % taken between -- "GM6001 - Vehicle" -- so that what the plot
    % computes is on the figure whatever the curves are colored by.
    formula = obj.comparisonFormula();

    if edgeLabels
        % The edges wear values rather than field names, so the field
        % names are said here instead, split the way the grid is --
        % which is the other way round on a transposed layout.
        lead = strjoin(tileFields(1:end-1), " x ");
        last = tileFields(end);

        if obj.TransposeCheckBox.Value
            [rowsBy, colsBy] = deal(last, lead);
        else
            [rowsBy, colsBy] = deal(lead, last);
        end

        if obj.AxisQuantityCheckBox.Value && depthLabel ~= ""
            colsBy = colsBy + "  (" + depthLabel + ")";
        end

        % A plain intensity may be left off as understood. A metric, a
        % rescaled intensity, or a comparison is not: nothing else on the
        % figure says what its numbers are.
        rescaled = string(obj.NormalizeDropDown.Value) ~= "none" || ...
            obj.preparedText() ~= "";

        if obj.AxisQuantityCheckBox.Value || rescaled || ...
                obj.View.Comparison ~= "" || ...
                string(obj.ShowDropDown.Value) == "metric summary"
            rowsBy = rowsBy + "  (" + valueLabel + ")";
            rowsBy = with_formula(rowsBy, formula);
        end

        xlabel(t, colsBy, Interpreter = "none")
        ylabel(t, rowsBy, Interpreter = "none")
    else
        % Read as plain text rather than as TeX: a metric summary names a
        % field here and the formula is made of values off the sheet, and
        % an underscore in one of them would otherwise take the rest of
        % the name down into a subscript.
        xlabel(t, depthLabel, Interpreter = "none")
        ylabel(t, with_formula(valueLabel, formula), Interpreter = "none")
    end

    % The title says what tells the curves apart: the color, and the
    % marker and line style where a field is drawn by them.
    named = strings(1, 0);
    aesthetic = obj.aestheticFields();

    if groupField ~= obj.NoField
        named(end+1) = "colored by " + groupField;
    end

    if aesthetic(1) ~= obj.NoField
        named(end+1) = "marker by " + aesthetic(1);
    end

    if aesthetic(2) ~= obj.NoField
        named(end+1) = "line style by " + aesthetic(2);
    end

    if isempty(named) && isempty(obj.Filters) && obj.View.Comparison == ""
        title(t, "all sections")
    elseif isempty(named)
        title(t, note, Interpreter = "none")
    else
        title(t, strjoin(named, ", "), Interpreter = "none")
    end

    % Under it, what the tiles are, what the band spans, and which sections
    % were picked: three things a figure away from the browser cannot be
    % read without.
    under = strings(0, 1);

    if ~edgeLabels && nTiles > 1 && ~isempty(tileFields)
        under(end+1, 1) = "tiled by " + strjoin(tileFields, " x ");
    end

    band = obj.bandText();

    if band ~= ""
        under(end+1, 1) = band;
    end

    if numel(under) > 1
        under = strjoin(under, ", ");
    end

    if ~isempty(obj.Filters)
        filter = "filter: " + obj.filterText();

        if strlength(filter) > obj.MaxSubtitleChars
            filter = extractBefore(filter, obj.MaxSubtitleChars - 2) + "...";
        end

        under(end+1, 1) = filter;
    end

    if ~isempty(under)
        subtitle(t, cellstr(under), Interpreter = "none")
    end

end

function lines = with_formula(label, formula)
%WITH_FORMULA LABEL, with FORMULA under it where there is one.
% A cell array of strings, which is what a text object reads as one line
% each; a label with nothing to put under it stays the one line it was.

if formula == ""
    lines = cellstr(label);
    return
end

lines = cellstr([label; formula]);

end
