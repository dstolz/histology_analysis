function onExportWorkspace(obj, variableName, scope)
%ONEXPORTWORKSPACE Copy the selected sections into a table in the base workspace.
% Finding the sections happens in this window, but the analysis that follows
% happens at the command line, and the only way across used to be rebuilding
% the catalog by hand and re-reading every ROI and values file. This hands over
% exactly what is on screen instead: one row per ROI of each selected section,
% carrying the tokenized name, the files it was read from, the tracker's
% annotations, the line ROI in pixel coordinates, and the profile measured
% through it. A section measured across several regions contributes one row per
% region, told apart by ROIKey, with its own columns repeated down them.
%
% The profile is packed into a single cell per row, each holding its own
% two-column table, rather than being unnested into one row per sample. A
% flattened export would repeat all forty section columns for each of the
% hundreds of samples in a profile, and the first thing any analysis does is
% group those samples back by ROI anyway.
%
% Profile is channel 1, as the values files hold it. ChannelProfiles is every
% channel under the same line, as the profile plot shows them, one row per
% channel and sample, with the channel's number and name on each. Where the
% other channels are missing, or may be of another line than channel 1,
% ChannelNote says why, and the finishing message says how many rows that is.
%
% Every row names the files of its own ROI: RoiPath and ValuesPath, "" for one
% that does not exist. ValuesPaths is every values file of the section.
% MeasuredImagePath is the image that the coordinates, the calibration and the
% profiles belong to, of the rendition the ROI's files are named for, and ""
% when that image is not there; ImagePath is the rendition on screen, named by Variant,
% and may be another image of another size.
%
% The brain surface mark comes out beside the geometry, as an offset along the
% line and as the image point that offset lands on. It is what an alignment
% across sections is done on, and reading it back out of the sidecars at the
% command line would mean reimplementing here what ROIFORROW already resolves.
% SurfaceDistance is the same mark on the profile's own distance axis, so a
% trace can be aligned on it without converting. A mark that is there and was not
% used, because it belongs to an earlier line or cannot be read, leaves these
% empty, and SurfaceNote says why.
%
% ROI coordinates are exported in pixels, as they are stored and as the overlay
% draws them, with the calibration beside them rather than applied to them.
% Converting here would have discarded the pixel geometry that the .roi files,
% Fiji, and this window all speak, and a section whose image carries no
% calibration would have come out with no coordinates at all.
%
% ROIFORROW and READPROFILE supply the geometry and the samples, so a line that
% has been dragged but not saved exports as the line the user can see rather
% than as the one still on disk.
%
% The whole catalog can be exported instead of the selection. That is the
% export for handing the entire dataset to an analysis, and it deliberately
% ignores the filters and the selection: a search left typed in, or a handful
% of rows left highlighted, would otherwise silently shrink a table that was
% meant to be everything. Every section comes out with its profiles, exactly as
% the selection export builds them.
%
% Parameters
%   variableName: Name to assign in the base workspace. Asked for when it is
%       omitted. A name passed in is taken as already decided and overwrites
%       without a prompt, which is what keeps this callable from a script or a
%       test where a modal dialog would stall.
%   scope: "selection" for the selected sections (the default), or "all" for
%       every section in the catalog regardless of filters and selection.
%
% See also EXPORTTABLE, ONEXPORTPROFILES, ONEXPORTVIEW, SELECTEDROWS, ROIFORROW,
% READPROFILE, IMAGEJ_PIXEL_SIZE.

arguments
    obj
    variableName (1,1) string = ""
    scope (1,1) string {mustBeMember(scope, ["selection", "all"])} = "selection"
end

everything = scope == "all";

if everything
    rows = obj.Catalog;
else
    rows = obj.selectedRows();
end

if isempty(rows) || height(rows) == 0
    % The status bar rather than a dialog: the table the selection is missing
    % from is right beside it, and a modal would only stand between the user
    % and the fix.
    if everything
        obj.setWarning("No dataset is loaded, so there is nothing to export.");
    else
        obj.setWarning("Select at least one section to export.");
    end

    return
end

% Only a name the user typed here gets the prompts. One handed in came from a
% caller that has already decided, and stopping to ask would defeat the point.
asked = variableName == "";

if asked
    variableName = ask_for_name(everything);

    if variableName == ""
        obj.setStatus("Export to the workspace was cancelled.");
        return
    end
end

if ~isvarname(variableName)
    obj.setWarning("""%s"" is not a valid MATLAB variable name, so nothing was exported.", ...
        variableName);
    return
end

replacing = exists_in_base(variableName);

if replacing && asked && ~confirm_overwrite(obj, variableName)
    obj.setStatus("Export to the workspace was cancelled.");
    return
end

obj.setBusy("Building a table of %d section(s) with their profiles ...", height(rows));

try
    [T, counts] = obj.exportTable(rows);
catch ME
    obj.setError("Export to the workspace failed: %s", ME.message);
    uialert(obj.Fig, ME.message, "Export Failed");
    return
end

assignin("base", char(variableName), T);

% HEAD is what makes the export visible, and it prints rows without naming the
% variable they went into, so the name is written above them.
fprintf("\n%s =\n\n", variableName);
head(T);

if replacing
    place = "replacing what was there";
else
    place = "in the base workspace";
end

message = sprintf("Exported %d row(s) from %d section(s) to ""%s"", %s: %s.", ...
    height(T), height(rows), variableName, place, counts.summary);

message = message + counts.caution;

if replacing || counts.caution ~= ""
    obj.setWarning(message);
    return
end

obj.setSuccess(message);

end

function name = ask_for_name(everything)
%ASK_FOR_NAME Ask which variable the table should land in.
% INPUTDLG rather than a hand-built modal, because it is already what
% PROMPTDISPLAYNUMBER uses for the one other typed value this window asks for.
% The whole-dataset export proposes a different name, so accepting both
% defaults in a row does not replace the selection with everything.
% Returns "" when the prompt was cancelled.

suggestion = {'histology'};

if everything
    suggestion = {'histologyAll'};
end

answer = inputdlg("Base workspace variable name:", "Export to Workspace", ...
    [1 50], suggestion);

if isempty(answer)
    name = "";
    return
end

name = strtrim(string(answer{1}));

end

function tf = exists_in_base(name)
%EXISTS_IN_BASE True when the base workspace already holds this name.
% WHO is asked rather than EXIST, which also answers for every function on the
% path and would warn about clobbering a variable that is not there.

tf = ismember(name, string(evalin("base", "who")));

end

function tf = confirm_overwrite(obj, name)
%CONFIRM_OVERWRITE Ask before replacing a variable that is already there.

choice = obj.confirm( ...
    """" + name + """ already exists in the base workspace. Replace it?", ...
    "Replace Variable", ["Replace", "Cancel"], "Cancel", "Cancel");

tf = choice == "Replace";

end
