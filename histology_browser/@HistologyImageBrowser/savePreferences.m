function savePreferences(obj)
%SAVEPREFERENCES Persist paths and display settings for the next session.

group = char(obj.PrefGroup);

setpref(group, "LastRootPath", obj.RootPath);
save_source(obj, group, "LastMetadataPath", obj.MetadataPath);

% The published URL is a link to a document, not a secret: anyone who has it
% can read the published tab, which is what publishing it means.
save_source(obj, group, "PublishedUrl", obj.PublishedUrl);
setpref(group, "FijiPath", obj.FijiPath);

% Where the tracker is, not what is in it. The key file is named rather than
% read, so nothing secret is written to the preference store.
save_source(obj, group, "SheetUrl", obj.SheetUrl);
save_source(obj, group, "SheetTab", obj.SheetTab);
save_source(obj, group, "SheetCredentials", obj.SheetCredentials);
setpref(group, "Variant", obj.VariantDropDown.Value);
setpref(group, "Colormap", join(obj.Colormaps, ","));
setpref(group, "LowPercentile", obj.ContrastPercentiles(1));
setpref(group, "HighPercentile", obj.ContrastPercentiles(2));

% The whole contrast, as the Adjust Contrast window set it, percentiles and all.
% A fixed range is in the units of the images it was set on, so it is kept for
% the next session the way the percentiles are: a lab looking at one stain all
% week should not have to set it every morning. One line of text rather than a
% preference per setting, because the ranges are a list of channels of any
% length, and because the contrast remembered for each stain below is in the
% same form and comes back through the same checks.
setpref(group, "Contrast", HistologyImageBrowser.encodeContrast(obj.contrastSettings()));
setpref(group, "ContrastStains", obj.ContrastStains);
setpref(group, "ContrastStainSettings", obj.ContrastStainSettings);
setpref(group, "MaxTiles", obj.MaxTilesField.Value);
setpref(group, "ShowRoi", obj.ShowRoiCheck.Value);
setpref(group, "ShowBand", obj.ShowBandCheck.Value);
setpref(group, "ShowBandGrid", obj.ShowBandGridCheck.Value);
setpref(group, "ColorByIntensity", obj.ColorByIntensityCheck.Value);
setpref(group, "ShowSurface", obj.ShowSurfaceCheck.Value);
setpref(group, "ShowScaleBar", obj.ShowScaleBarCheck.Value);
setpref(group, "ProfileLayout", obj.ProfileLayoutDropDown.Value);
setpref(group, "ProfileSize", obj.ProfileSizeField.Value);
setpref(group, "ProfileNorm", obj.ProfileNormDropDown.Value);
setpref(group, "ProfileScope", obj.ProfileScopeDropDown.Value);
setpref(group, "ProfileDistance", obj.ProfileDistanceDropDown.Value);
setpref(group, "ProfileChannels", obj.ProfileChannelsDropDown.Value);
setpref(group, "ImageBackground", obj.ImageBackground);

% The band width is a property of how the study samples cortex, not of one
% sitting with the browser, so it carries over to the next session. The field
% shows the width of the ROI being edited while there is one, which is not it.
setpref(group, "RoiWidth", obj.NewLineWidth);

% How a lab names its files is a property of the lab, not of one sitting, so
% the pattern carries over. It is written as the plain string the parser takes
% rather than as the dialog's mode plus its fields, because that is the only
% form anything outside the dialog has to understand. A saved pattern that could
% not be used stays saved until the user sets or clears the pattern.
pattern = obj.FilenamePattern;

if pattern == ""
    pattern = obj.UnusableFilenamePattern;
end

setpref(group, "FilenamePattern", pattern);

% Which colormap reads best is a property of the stain rather than of one
% sitting, so the per-stain choices carry over too. They are written as two
% string arrays rather than a map, so what prefs hold stays a plain value, with
% the colormaps of a stain's channels joined by commas.
setpref(group, "ColormapStains", obj.ColormapStains);
setpref(group, "ColormapChoices", obj.ColormapChoices);

% Which columns of a section are worth looking at, and which one the sections
% are worth being in the order of, are properties of the study rather than of
% one sitting, so both carry over. They are written as the catalog's own
% variable names rather than as the headings on screen, because a heading is a
% label this code is free to reword and a saved arrangement is not.
setpref(group, "CatalogColumns", obj.CatalogColumns);
setpref(group, "CatalogSortColumn", obj.CatalogSortColumn);
setpref(group, "CatalogSortDirection", obj.CatalogSortDirection);

% What each ROI key is called is a property of the study rather than of one
% sitting, and of the whole dataset rather than of one section, so naming A
% after auditory cortex once should hold for every section measured after it
% and for every session that follows. Written as two string arrays, for the
% same reason the colormaps are.
setpref(group, "RoiNameKeys", obj.RoiNameKeys);
setpref(group, "RoiNameLabels", obj.RoiNameLabels);

save_figure_geometry(obj, group);

end

function save_source(obj, group, name, value)
%SAVE_SOURCE Save one tracker setting, unless the constructor call decided it.
% A source named on the call is for that session, so the saved one stays as it
% was until the setting is changed from inside the browser.

if isfield(obj.SessionSources, name) && isequal(obj.SessionSources.(name), value)
    return
end

setpref(group, name, value);

end

function save_figure_geometry(obj, group)
%SAVE_FIGURE_GEOMETRY Record where the window sits and how it is shown.
% A maximized window reports its maximized bounds as its position, so that
% geometry is left as it was and only the state is written. The window then
% reopens maximized, and restores down to wherever it sat before.

if isempty(obj.Fig) || ~isvalid(obj.Fig)
    return
end

state = string(obj.Fig.WindowState);

if state == "normal"
    setpref(group, "FigurePosition", obj.Fig.Position);
end

% Minimized is a passing state rather than a way to open, so it is recorded
% as the ordinary window it would restore to.
if state == "minimized"
    state = "normal";
end

setpref(group, "FigureWindowState", state);

end
