function T = viewTable(obj, layout)
    %VIEWTABLE The current view as one table, in the layout asked for.
    % The four tables SAVEDATA writes, built here rather than there so
    % that the clipboard and the file are handed the same one.
    %
    % The one row per section carries the summary metric in force
    % alongside the peak, so the numbers a statistics package is handed
    % are the ones the plot beside it was made of.

    v = obj.viewData(Groups = layout == "groups");

    if v.unit == "" || ismissing(v.unit)
        depthName = "Depth";
    else
        depthName = "Depth_" + v.unit;
    end

    depthName = string(matlab.lang.makeValidName(depthName));

    switch layout

        case "wide"
            T = array2table(v.values, VariableNames = cellstr(v.sectionNames));
            T = addvars(T, v.depth, Before = 1, NewVariableNames = depthName);

        case "long"
            nDepth = numel(v.depth);
            nSection = numel(v.sectionNames);

            own = [depthName, "Section", "Value"];

            T = table(repmat(v.depth, nSection, 1), ...
                repelem(v.sectionNames(:), nDepth, 1), ...
                v.values(:), ...
                VariableNames = own);

            % Every field the sections can be grouped or filtered by,
            % so the rows carry what the plot was split on and nothing
            % has to be joined back to A.grid.files to ask a question
            % of them. A field with the name of one of the three columns
            % above is written under a name of its own.
            fields = reshape(string(fieldnames(obj.View.Text)), 1, []);
            names = [own, fields];
            taken = [false(1, numel(own)), ismember(fields, own)];
            names = string(matlab.lang.makeUniqueStrings(names, taken));
            names = names(numel(own) + 1:end);

            for iField = 1:numel(fields)
                T.(names(iField)) = ...
                    repelem(obj.View.Text.(fields(iField))(v.rows), nDepth, 1);
            end

            % A section is interpolated onto the shared depth axis and
            % holds nothing outside the depths it measured, which in a
            % row-per-sample table is a row with no measurement in it.
            T(~isfinite(T.Value), :) = [];

        case "sections"
            T = writable_columns(v.sections);

            % The peak on the scale the profiles beside it are drawn
            % on, which is the one thing this table does not already
            % hold: PeakY is in the units it was measured in. A
            % comparison is read off the drawn profiles to begin with,
            % so its PeakY is already that number and adding a second
            % copy of it under another name would only invite the
            % question of how the two differ.
            if v.comparison == ""
                T.PeakY_drawn = v.peakHeight;
            end

            % And the summary metric beside it, named for whichever one
            % it is so that two exports taken under two metrics do not
            % come back looking like the same column twice. Written out
            % whether or not the plot is showing it: this table is the
            % one row per section, and a per-section number belongs in
            % it wherever the Show control happens to be left.
            T.(matlab.lang.makeValidName("Metric_" + v.metricName)) = v.metric;

            % And how much of the depth window that metric was taken over,
            % under a name no column of the section table already has.
            [~, coverage] = section_metrics(v.depth, v.values, v.metricName);
            covered = matlab.lang.makeUniqueStrings("Coverage", ...
                string(T.Properties.VariableNames));
            T.(covered) = coverage;

            named = matlab.lang.makeUniqueStrings( ...
                ["Section", string(T.Properties.VariableNames)], 1);
            T = addvars(T, v.sectionNames(:), Before = 1, ...
                NewVariableNames = named(1));

        case "groups"
            T = v.groups;
            isDepth = string(T.Properties.VariableNames) == "Depth";
            T.Properties.VariableNames(isDepth) = {char(depthName)};
    end

end
