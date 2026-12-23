function indexFields(obj)
    %INDEXFIELDS Take a string view of every field worth selecting on.
    % One pass up front, so grouping, tiling, and filtering all compare
    % the same text and a numeric plate reads the same everywhere it
    % appears.

    varNames = string(obj.Files.Properties.VariableNames);

    for iVar = 1:numel(varNames)
        col = obj.Files.(varNames(iVar));

        if size(col, 2) ~= 1 || iscell(col)
            continue
        end

        txt = string(col);
        txt(ismissing(txt)) = obj.MissingText;

        nLevels = numel(unique(txt));

        if nLevels < 2 || nLevels > obj.MaxFilterLevels
            continue
        end

        % Text that takes a different value in every section is an
        % identifier and is worth filtering on; a number that does is a
        % measurement of the section, and singling one out by its peak
        % height is not something anyone reaches for.
        if nLevels > obj.MaxGroupLevels && ~isstring(col) && ~iscategorical(col)
            continue
        end

        obj.Text.(varNames(iVar)) = txt;
        obj.FilterFields(end+1, 1) = varNames(iVar);

        if nLevels <= obj.MaxGroupLevels
            obj.GroupFields(end+1, 1) = varNames(iVar);
        end
    end

    % The unit of the depth axis is the one the analysis was prepared with.
    % An analysis from before it was kept has one only where every section
    % agrees on it.
    if isfield(obj.Data, "unit")
        unit = strip(string(obj.Data.unit));

        if isscalar(unit) && ~ismissing(unit)
            obj.Unit = unit;
        end
    else
        units = obj.depthUnits();

        if isscalar(units)
            obj.Unit = units;
        elseif numel(units) > 1
            obj.Unit = obj.MixedUnits;
        end
    end

    % Offered alphabetically rather than in the table's own column
    % order, so a field is found by name instead of by where it
    % happens to sit in the sheet.
    obj.GroupFields = sort(obj.GroupFields);
    obj.FilterFields = sort(obj.FilterFields);

    obj.SectionKey = section_key(obj);

    % The field that tells the ROIs of one section apart, where any
    % section has more than one of them.
    nSections = numel(unique(obj.SectionKey));

    for field = ["ROILabel", "ROIKey"]
        if ismember(field, obj.GroupFields)
            inRoi = unique(obj.SectionKey + char(31) + obj.Text.(field));

            if numel(inRoi) > nSections
                obj.RoiField = field;
                break
            end
        end
    end

end

function key = section_key(obj)
%SECTION_KEY The section each row was measured in: the file it was read as.
% The variable ecm_prepare_analysis_data told the profiles apart by, or the
% first of the usual ones. A row that names none is a section of its own.

varNames = string(obj.Files.Properties.VariableNames);
fields = ["Stem", "ImagePath", "file_id"];

if isfield(obj.Data, "vars") && isfield(obj.Data.vars, "file")
    fields = [string(obj.Data.vars.file), fields];
end

fields = fields(ismember(fields, varNames));
key = strings(height(obj.Files), 1);

if ~isempty(fields)
    key = obj.fileText(fields(1));
end

blank = key == "";
key(blank) = "row " + string(find(blank));

end
