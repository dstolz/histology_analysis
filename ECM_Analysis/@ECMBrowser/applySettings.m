function dropped = applySettings(obj, s)
    %APPLYSETTINGS Put every control on the panel into the state S describes.
    % Color by, Marker by, Line style by, Tile by, and Filter by name
    % fields that belong to
    % whatever dataset was open when S was saved. Anything this
    % dataset does not also have is left as it was rather than
    % raising an error over a mismatch, and so is a choice this version
    % no longer offers. What was left out is handed back, one entry each,
    % and named on the status line: the view is then not the one saved.

    dropped = strings(1, 0);

    dropped = choose(obj.SignalDropDown, s.Signal, "Signal", dropped);
    dropped = choose(obj.NormalizeDropDown, s.Normalize, "Normalize", dropped);
    dropped = choose(obj.ScopeDropDown, s.Scope, "Scope", dropped);
    obj.RefMinField.Value = s.RefMin;
    obj.RefMaxField.Value = s.RefMax;
    dropped = choose(obj.ShowDropDown, s.Show, "Show", dropped);
    dropped = choose(obj.ErrorDropDown, s.ErrorBand, "Error band", dropped);

    % A configuration saved before the metric summary existed says
    % nothing about which metric, and opens on the first of them.
    if isfield(s, "Metric")
        dropped = choose(obj.MetricDropDown, s.Metric, "Metric", dropped);
    end
    obj.SectionsCheckBox.Value = s.SectionsBehind;

    if ismember(s.Group, string(obj.GroupDropDown.Items))
        obj.GroupDropDown.Value = s.Group;
    else
        dropped(end+1) = "Color by " + s.Group;
    end

    % A configuration saved before there was a marker or line style to
    % draw by says nothing about either, and leaves both where they are.
    if isfield(s, "Marker")
        if ismember(s.Marker, string(obj.MarkerDropDown.Items))
            obj.MarkerDropDown.Value = s.Marker;
        else
            dropped(end+1) = "Marker by " + s.Marker;
        end
    end

    if isfield(s, "LineStyle")
        if ismember(s.LineStyle, string(obj.LineStyleDropDown.Items))
            obj.LineStyleDropDown.Value = s.LineStyle;
        else
            dropped(end+1) = "Line style by " + s.LineStyle;
        end
    end

    known = ismember(s.Tile, string(obj.TileListBox.Items));
    tile = s.Tile(known);

    if ~all(known)
        dropped(end+1) = "Tile by " + strjoin(s.Tile(~known), ", ");
    end

    if isempty(tile)
        tile = obj.NoField;
    end

    obj.TileListBox.Value = cellstr(tile);

    % A configuration saved before a filter could hold more than one field
    % names the one it held, and comes back as the single condition it was.
    if isfield(s, "Filters")
        [obj.Filters, lost] = obj.knownFilters(s.Filters);
        dropped = [dropped, lost];
    elseif isfield(s, "FilterField") && s.FilterField ~= obj.AllSections
        [obj.Filters, lost] = obj.knownFilters(struct( ...
            Field = s.FilterField, Values = s.FilterValues, Keep = true));
        dropped = [dropped, lost];
    else
        obj.Filters(:) = [];
    end

    if isfield(s, "FilterMatch")
        dropped = choose(obj.FilterMatchDropDown, s.FilterMatch, "Combine", dropped);
    end

    % The editor opens on the first condition restored, so that a view put
    % back filtered shows what it is filtered by rather than an empty list
    % of values over a panel that is quietly dropping sections.
    if isempty(obj.Filters)
        obj.FilterFieldDropDown.Value = obj.AllSections;
    else
        obj.FilterFieldDropDown.Value = obj.Filters(1).Field;
    end

    obj.onFilterFieldChanged(false);
    obj.refreshFilterList();

    obj.DepthMinField.Value = s.DepthMin;
    obj.DepthMaxField.Value = s.DepthMax;
    obj.LegendDropDown.Value = obj.legendPlacement(s.Legend);
    obj.LinkCheckBox.Value = s.Link;

    % A configuration saved before one of these was a control says
    % nothing about it, and is left at whatever the panel is showing
    % rather than being read as a missing field.
    if isfield(s, "Transpose")
        obj.TransposeCheckBox.Value = s.Transpose;
    end

    if isfield(s, "TileSpacing")
        dropped = choose(obj.SpacingDropDown, s.TileSpacing, "Tile spacing", dropped);
    end

    if isfield(s, "Padding")
        dropped = choose(obj.PaddingDropDown, s.Padding, "Padding", dropped);
    end

    if isfield(s, "TickLabels")
        dropped = choose(obj.TickLabelDropDown, s.TickLabels, "Tick labels", dropped);
    end

    if isfield(s, "AxisQuantity")
        obj.AxisQuantityCheckBox.Value = s.AxisQuantity;
    end

    % Fields this dataset does not have are dropped, as they are from the
    % split; a configuration saved before the tips could be chosen says
    % nothing about them and leaves them as they are.
    if isfield(s, "DataTips")
        tips = reshape(string(s.DataTips), 1, []);
        known = ismember(tips, obj.tipChoices());
        obj.TipFields = tips(known);

        if ~all(known)
            dropped(end+1) = "Data tips " + strjoin(tips(~known), ", ");
        end

        obj.tickDataTips();
    end

    % The reference is one value of whichever field is compared, so
    % the field is set first and its values offered before the
    % reference is picked out of them. A field or a reference this
    % dataset does not have turns the comparison off: taken against
    % another value it would be another comparison under the same name.
    if isfield(s, "Compare")
        dropped = choose(obj.CompareDropDown, s.Compare, "Compare", dropped);
        compared = string(obj.CompareDropDown.Value) ~= "none";

        if ismember(s.CompareField, string(obj.CompareFieldDropDown.Items))
            obj.CompareFieldDropDown.Value = s.CompareField;
        else
            obj.CompareFieldDropDown.Value = obj.NoField;

            if compared
                obj.CompareDropDown.Value = "none";
                compared = false;
                dropped(end+1) = "Compare by " + s.CompareField + ...
                    " (the comparison is off)";
            end
        end

        obj.onCompareFieldChanged(false);

        if ismember(s.CompareRef, string(obj.CompareRefDropDown.Items))
            obj.CompareRefDropDown.Value = s.CompareRef;
        elseif compared
            obj.CompareDropDown.Value = "none";
            compared = false;
            dropped(end+1) = "Reference " + s.CompareRef + ...
                " (the comparison is off)";
        end

        known = ismember(s.PairWithin, string(obj.PairListBox.Items));
        paired = s.PairWithin(known);

        if compared && ~all(known)
            dropped(end+1) = "Pair within " + strjoin(s.PairWithin(~known), ", ");
        end

        if isempty(paired)
            paired = obj.NoField;
        end

        obj.PairListBox.Value = cellstr(paired);
    end

    obj.refresh();

    if ~isempty(dropped)
        obj.setNotice("Restored without what this dataset lacks: " + ...
            strjoin(dropped, "; "));
    end

end

function dropped = choose(control, saved, name, dropped)
%CHOOSE Put a dropdown on the saved choice, or on its first where it is not offered.
% A configuration written by a version that offered a choice this one has
% since dropped names something not on the list, which is read as the
% default and added to DROPPED rather than raised as an error.

saved = string(saved);
offered = string(control.Items);

if isscalar(saved) && ismember(saved, offered)
    control.Value = saved;
    return
end

control.Value = offered(1);
dropped(end+1) = name + " " + strjoin(reshape(saved, 1, []), ", ");

end
