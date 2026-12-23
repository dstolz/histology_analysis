function onSaveAndNext(obj)
%ONSAVEANDNEXT Save the open ROI, then open the same ROI of the next section.
% For working down a stack one region at a time. The next section is the row
% below in the Sections table. Edit ROI is opened there only when that section
% already has a line for this ROI: a line is never made up on arrival, because
% a new one is saved the moment it is placed.
%
% The browser stays where it is when the save failed or was declined, and when
% there is no next row.
%
% See also ONSAVEROIEDITS, ONTOGGLEEDITROI.

if obj.RoiEditStem == ""
    obj.setWarning("No ROI is open for editing. Press Edit ROI (Ctrl+E) first.");
    return
end

stem = obj.RoiEditStem;
key = obj.RoiEditKey;
name = obj.roiName(key);

[caution, wrote] = obj.onSaveRoiEdits();

% A save that did not happen has said why. A line that was not changed can
% still have been without its profile, so the files are asked as well.
entry = obj.roiEntry(obj.editedRow(), key);

if ~wrote && (obj.RoiPlacing || obj.RoiEditDirty || ~isfile(entry.roiPath) || ~isfile(entry.valuesPath))
    return
end

if wrote
    done = "Saved ROI " + name + " of " + stem + "." + caution;
else
    done = "Nothing changed on ROI " + name + " of " + stem + ", so its files were left as they are.";
end

here = find(string(obj.View.Stem) == stem, 1);

if isempty(here)
    report(obj, "warning", done + " It is not in the table while the filters hide it, so there is no next section.");
    return
end

if here == height(obj.View)
    report(obj, worse(caution), done + " This is the last section in the table.");
    return
end

obj.CatalogTable.Selection = here + 1;
obj.onSelectionChanged();

row = obj.View(here + 1, :);
R = obj.roiForRow(row, key);

if ~(R.isValid && R.isLine)
    report(obj, worse(caution), done + " " + no_line_note(obj, row, name));
    return
end

obj.ActiveRoiKey = key;
obj.EditRoiButton.Value = true;
obj.onToggleEditRoi(key);

% What opening it had to say stays in the message: a width or a surface mark
% to check, or why it could not be opened.
level = obj.StatusLevel;

if caution ~= "" && level ~= "error"
    level = "warning";
end

report(obj, level, done + " " + string(obj.StatusLabel.Text));

end

function text = no_line_note(obj, row, name)
%NO_LINE_NOTE Say that the section arrived at has no line for this ROI.

listed = obj.describeRoiList(row);

if listed == ""
    text = string(row.Stem) + " has no ROI yet. Draw Line (Ctrl+D) draws one.";
    return
end

text = string(row.Stem) + " has no line for ROI " + name + " (it has " + listed + "), so none was opened.";

end

function level = worse(caution)
%WORSE The severity of a message that may carry a caution.

level = "success";

if caution ~= ""
    level = "warning";
end

end

function report(obj, level, message)
%REPORT Put a whole message on the status bar as it is.

switch level
    case "error"
        obj.setError(message);
    case "warning"
        obj.setWarning(message);
    case "success"
        obj.setSuccess(message);
    otherwise
        obj.setStatus(message);
end

end
