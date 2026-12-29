classdef HistologyImageBrowser < handle
    %HISTOLOGYIMAGEBROWSER Browse histology images and overlay line-profile data.
    %
    %   app = HistologyImageBrowser()
    %   app = HistologyImageBrowser(rootPath)
    %   app = HistologyImageBrowser(rootPath, metadataCSV = trackerPath)
    %
    % Loads a histology root folder with COMBINE_VALUES_CSV, catalogs every
    % image rendition found beside the values files, and provides filtered
    % lookup plus single or multi-image display. The line ROIs written by the
    % Fiji line-measure macro can be overlaid on each image, optionally shaded
    % by the intensities recorded in the matching *values.csv file.
    %
    % A section may carry several line ROIs, one per region measured across
    % it. Each is keyed by the letter in its filenames -- A, B, C, and so on,
    % with the macro's unlabelled pair taken as A -- and each key can be given
    % the region's own name, so a study that measures auditory and
    % somatosensory cortex reads as ACx and S1 wherever an ROI is drawn,
    % plotted, or listed. Those names persist between sessions.
    %
    % See also COMBINE_VALUES_CSV, BUILD_HISTOLOGY_IMAGE_CATALOG,
    % HISTOLOGY_ROI_KEY, READ_IMAGEJ_ROI, LAUNCH_HISTOLOGY_BROWSER.

    properties
        Fig matlab.ui.Figure
        MainGrid matlab.ui.container.GridLayout
        ContentGrid matlab.ui.container.GridLayout
        BrowseGrid matlab.ui.container.GridLayout
        ViewColumnGrid matlab.ui.container.GridLayout
        ViewGrid matlab.ui.container.GridLayout

        DatasetMenu matlab.ui.container.Menu
        RootFolderMenu matlab.ui.container.Menu
        MetadataMenu matlab.ui.container.Menu
        ClearMetadataMenu matlab.ui.container.Menu
        FilenamePatternMenu matlab.ui.container.Menu
        PublishedSheetMenu matlab.ui.container.Menu
        ClearPublishedSheetMenu matlab.ui.container.Menu
        SheetMenu matlab.ui.container.Menu
        SheetConfigureMenu matlab.ui.container.Menu
        SheetPrepareMenu matlab.ui.container.Menu
        SheetClearMenu matlab.ui.container.Menu
        LoadMenu matlab.ui.container.Menu
        ExportWorkspaceMenu matlab.ui.container.Menu
        ExportAllWorkspaceMenu matlab.ui.container.Menu

        DisplayMenu matlab.ui.container.Menu

        % One entry per Display menu item that mirrors a panel control, so
        % SYNCDISPLAYMENU can walk the menu without a handle property each.
        DisplayMirrors struct = struct([])

        ViewMenu matlab.ui.container.Menu
        DataColumnMenu matlab.ui.container.Menu
        DisplayRowMenu matlab.ui.container.Menu
        AllPanelsMenu matlab.ui.container.Menu

        HelpMenu matlab.ui.container.Menu
        ShortcutsMenu matlab.ui.container.Menu
        AtlasExplorerMenu matlab.ui.container.Menu
        ReportBugMenu matlab.ui.container.Menu
        RequestFeatureMenu matlab.ui.container.Menu

        % The tools along the top of the window, and what each one stands for,
        % so SYNCTOOLBAR can copy the panels' state onto them.
        Toolbar matlab.ui.container.Toolbar
        ToolbarMirrors struct = struct([])

        TrackerLinkLabel matlab.ui.control.Hyperlink
        SearchField matlab.ui.control.EditField
        SubjectList matlab.ui.control.ListBox
        HemisphereList matlab.ui.control.ListBox
        StainList matlab.ui.control.ListBox
        PlateList matlab.ui.control.ListBox
        ProfileOnlyCheck matlab.ui.control.CheckBox
        ShowDropDown matlab.ui.control.DropDown
        SortDropDown matlab.ui.control.DropDown
        ResetFiltersButton matlab.ui.control.Button
        OpenRootButton matlab.ui.control.Button

        CatalogTable matlab.ui.control.Table
        CountLabel matlab.ui.control.Label
        LoadButton matlab.ui.control.Button
        PreviousButton matlab.ui.control.Button
        NextButton matlab.ui.control.Button
        SelectAllButton matlab.ui.control.Button
        ArrangeColumnsButton matlab.ui.control.Button

        VariantDropDown matlab.ui.control.DropDown
        ChannelDropDown matlab.ui.control.DropDown
        PreviousChannelButton matlab.ui.control.Button
        NextChannelButton matlab.ui.control.Button
        ContrastButton matlab.ui.control.Button
        PercentileLabel matlab.ui.control.Label
        LowPercentileField matlab.ui.control.NumericEditField
        HighPercentileField matlab.ui.control.NumericEditField
        MaxTilesField matlab.ui.control.NumericEditField

        BackgroundDropDown matlab.ui.control.DropDown

        % The Colors row, and in it a label and a list for each channel, by
        % page. SYNCCOLORMAPCONTROLS adds them as a selection first needs them.
        ColorRow matlab.ui.container.GridLayout
        ColormapLabels matlab.ui.control.Label
        ColormapDropDowns matlab.ui.control.DropDown

        ShowRoiCheck matlab.ui.control.CheckBox
        ShowBandCheck matlab.ui.control.CheckBox
        ShowBandGridCheck matlab.ui.control.CheckBox
        ColorByIntensityCheck matlab.ui.control.CheckBox
        ShowScaleBarCheck matlab.ui.control.CheckBox
        ProfileLayoutDropDown matlab.ui.control.DropDown
        ProfileSizeField matlab.ui.control.NumericEditField
        ProfileNormDropDown matlab.ui.control.DropDown
        ProfileScopeDropDown matlab.ui.control.DropDown
        ProfileDistanceDropDown matlab.ui.control.DropDown
        ProfileChannelsDropDown matlab.ui.control.DropDown

        RoiSelectDropDown matlab.ui.control.DropDown
        AddRoiButton matlab.ui.control.Button
        RoiNamesButton matlab.ui.control.Button
        RoiListLabel matlab.ui.control.Label

        EditRoiButton matlab.ui.control.StateButton
        RoiWidthField matlab.ui.control.NumericEditField
        DrawRoiButton matlab.ui.control.Button
        SaveRoiButton matlab.ui.control.Button
        RevertRoiButton matlab.ui.control.Button
        RoiEditLabel matlab.ui.control.Label

        ShowSurfaceCheck matlab.ui.control.CheckBox
        MarkSurfaceButton matlab.ui.control.Button
        DetectSurfaceButton matlab.ui.control.Button
        ClearSurfaceButton matlab.ui.control.Button
        SurfaceLabel matlab.ui.control.Label

        NewFigureButton matlab.ui.control.Button
        FijiButton matlab.ui.control.Button
        ExportButton matlab.ui.control.Button
        ExportDataButton matlab.ui.control.Button
        OpenFolderButton matlab.ui.control.Button

        StatusBar matlab.ui.container.Panel
        StatusLamp matlab.ui.control.Label
        StatusLabel matlab.ui.control.Label
        StatusDetail matlab.ui.control.Label

        ImagePanel matlab.ui.container.Panel
        ProfilePanel matlab.ui.container.Panel
        ImageLayout matlab.graphics.layout.TiledChartLayout

        % The profile plot, in a layout of its own so that RENDERPROFILEPLOT can
        % add an axes per channel beside the first, which is always there.
        ProfileLayout matlab.graphics.layout.TiledChartLayout
        ProfileAxes matlab.graphics.axis.Axes

        % One right-click menu for every tile and one for the profile axes,
        % both parented to the figure and handed out to each object drawn in a
        % plot. A menu per tile was the obvious alternative and was rejected:
        % twelve copies of the same twenty items would be built and thrown away
        % on every redraw, which is exactly the cost ONDISPLAYOPTIONCHANGED
        % now goes out of its way to avoid.
        TileContextMenu matlab.ui.container.ContextMenu
        ProfileContextMenu matlab.ui.container.ContextMenu
    end

    properties
        RootPath string = ""        % Folder scanned for images and values files.
        MetadataPath string = ""    % Optional section tracker CSV.

        % Named-capture pattern PARSE_HISTOLOGY_FILENAME reads names with, or
        % "" for the built-in convention. Empty by default, so an app nobody
        % has configured catalogs exactly as it always did.
        FilenamePattern string = ""

        % A saved pattern this release cannot use, "" when there is none. It
        % reads no names, and is kept so that the preference is not lost.
        UnusableFilenamePattern string = ""

        % The tracker can come from three places, and ONLOADDATA reads them in
        % the order they are declared here: the Sheets API first, then the
        % published copy, then the CSV. The order runs from the most current
        % and most capable source to the one that asks least of the machine it
        % runs on, so a browser configured with several uses the best of them
        % and the others stay set as fallbacks rather than having to be cleared.

        % The tracker read from the Google Sheet it is maintained in rather
        % than from an export of it. What the browser shows is what the sheet
        % says now rather than what it said when somebody last exported, and
        % this is the only source REVIEW can write back to.
        SheetUrl string = ""        % Spreadsheet URL or ID.
        SheetTab string = "Sections"
        SheetCredentials string = "" % Service account JSON key file.
        Tracker = []                % SECTIONTRACKER once one has been built.

        % The same tracker, downloaded from the published copy of the sheet it
        % is maintained in rather than from an export somebody made by hand.
        % Used in place of the CSV when set, so a load picks up whatever the
        % sheet said the last time Google republished it. Needs no credentials,
        % and is read only.
        PublishedUrl string = ""

        % Fiji launcher ONOPENINFIJI starts, found or chosen on first use and
        % remembered, or "" until then.
        FijiPath string = ""


        Data struct = struct()      % Structured output from COMBINE_VALUES_CSV, and
                                    % lastRoiSave, what ONUNDOLASTSAVE can undo.
        Catalog table = table()     % One row per image stem.
        View table = table()        % Catalog rows passing the active filters.
        Selection double = []       % Row indices into View.

        % Catalog variables the Sections table shows, in the order it shows
        % them. Held as catalog variable names rather than as the headings
        % they are drawn under, because a heading is a label this code is free
        % to reword while a saved arrangement has to keep meaning the same
        % thing across releases.
        CatalogColumns string = HistologyImageBrowser.DefaultCatalogColumns

        % Column the Sections table is sorted on, as a catalog variable name,
        % and the direction it runs in. "" when no header sort is in force, in
        % which case the Sort by preset alone decides the order.
        CatalogSortColumn string = ""
        CatalogSortDirection string = "ascend"

        % Sort by preset the column sort was made under. The dropdown's own
        % callback belongs to BUILDFILTERPANEL and calls straight into
        % APPLYFILTERS, so that is where the preset moving is noticed, by
        % comparing it against this rather than by giving the dropdown a
        % callback of its own.
        CatalogSortPreset string = ""

        % Values of the filter controls the view was last made with, in the
        % order APPLYFILTERS lists the controls. It puts them back when a
        % filter would hide a section whose ROI edit the user keeps.
        AppliedFilters cell = {}

        % True while WRITECATALOGTABLE is assigning the table's Data. The
        % assignment is what ONCATALOGDISPLAYCHANGED reacts to, so without this
        % the handler could answer its own write.
        CatalogTableSyncing logical = false
        ImageCache = []             % containers.Map of decoded display images.
        CacheOrder string = strings(0, 1)

        % Microns per pixel of each image file asked about, NaN for one that
        % does not say. TILEPIXELSIZE reads it, and LOADDISPLAYIMAGE writes the
        % one it finds while it has a .czi open.
        PixelSizes = []             % containers.Map, by MEASUREKEY.

        % Colormap of each channel, by page: one of COLORMAPNAMES or
        % SOLIDNAMES. SETCOLORMAP is the one writer while the app runs, and
        % PAGECOLORMAP the reader, which also answers for a page past the end
        % of the list. CHANNELCOLORS turns them into the color a channel has
        % in the merge, in its histogram and in its trace.
        Colormaps (1,:) string = "gray"

        % Colormaps last chosen for each stain, kept as parallel lists: the
        % stain, and its channels' colormaps joined by commas. Selecting a
        % section brings back the colormaps its stain was last shown in, so
        % moving between stains does not mean setting them again.
        ColormapStains string = strings(0, 1)
        ColormapChoices string = strings(0, 1)

        % What each ROI key is called on screen, kept as parallel lists for
        % the same reason the colormaps are. A section's ROIs are keyed by the
        % letters A, B, C ... in the filenames of their .roi and values.csv
        % sidecars, and those letters say nothing about what was measured, so
        % a key can be given the region's own name -- A is ACx, B is S1 -- and
        % the overlay, the legend, and the catalog then use it. The names
        % belong to the study rather than to one sitting with the browser, so
        % they are kept between sessions. A key with no name here shows as
        % itself.
        RoiNameKeys string = strings(0, 1)
        RoiNameLabels string = strings(0, 1)

        % Color behind the image tiles. Set from the panel's own default when
        % the UI is built, so an untouched app looks exactly as it always did.
        ImageBackground double = [0.96 0.96 0.96]

        % How a page's intensities become the tile's black and white.
        % SETCONTRAST is the one writer, and the Adjust Contrast window is
        % where they are set; CONTRASTSETTINGS gathers all of them into the
        % struct the stretch itself reads.
        %
        %   ContrastMode:   "percentile", each page's own percentiles, or
        %                   "fixed", ContrastRanges in every tile.
        %   ContrastPercentiles: [low high], in percent. The Display panel's
        %                   two fields show those of the channel they act on.
        %   ContrastRanges: The fixed ranges, one [black white] in image units
        %                   for each channel, in a struct whose field names are
        %                   the channels' keys (CHANNELKEYS): ch1, ch2 ... for
        %                   the pages of a multi-channel file, rgb for an RGB
        %                   composite kept in balance, and red, green and blue
        %                   for one stretched color by color. A channel without
        %                   a range of its own is drawn by its percentiles.
        %   ContrastScope:  "each" tile on its own, or "all" pooled, so a dim
        %                   section stays dim beside a bright one.
        %   ContrastRgb:    "linked" keeps an RGB composite's color balance by
        %                   giving its colors one pair of points; "separate"
        %                   stretches each color on its own.
        %   DisplayGamma:   out = in .^ gamma after the stretch; 1 is linear.
        %   ContrastChannels: What single channels do differently: a struct
        %                   whose field names are channel keys (CONTRASTKEY:
        %                   ch1, ch2 ..., and rgb for a composite), each
        %                   holding any of Mode, Percentiles, Scope and Gamma.
        %                   A channel takes what it lacks from the settings
        %                   above, which are for all channels. CHANNELSETTINGS
        %                   is the one reader.
        %
        % The ranges are kept per channel because the channels of a section
        % are different stains of unrelated brightness, and because a page
        % of a 16-bit stack and an 8-bit composite are not even in the same
        % units: one range for all of them would leave one channel black or
        % another white.
        ContrastMode string = "percentile"
        ContrastPercentiles (1,2) double = HistologyImageBrowser.DefaultContrastPercentiles
        ContrastRanges struct = struct()
        ContrastScope string = "each"
        ContrastRgb string = "linked"
        DisplayGamma double = 1
        ContrastChannels struct = struct()

        % Contrast last set for each stain, kept as parallel lists the way the
        % colormaps are: the stain, and the settings as ENCODECONTRAST writes
        % them. Selecting sections of one stain brings back the contrast it
        % was last shown with, because a range that suits one antibody rarely
        % suits another, and setting it again at every switch is the chore
        % this saves.
        ContrastStains string = strings(0, 1)
        ContrastStainSettings string = strings(0, 1)

        % Points pooled over the drawn tiles for the "all" scope, one pair per
        % page, and what they were pooled under. PAGECONTRASTLIMITS fills them
        % in and compares the key, so nothing has to remember to clear them.
        SharedContrastLimits = []
        SharedContrastKey string = ""

        % The Adjust Contrast window while it is open, and the handles in it.
        % ContrastUi also holds what its histogram was last drawn from, so a
        % slider drag redraws the lines without recounting the pixels.
        ContrastWindow = []
        ContrastUi struct = struct()

        % True while the lookup and catalog column, or the display controls
        % above the tiles, are collapsed. The two hide independently, because
        % one sitting wants the filters out of the way and another wants the
        % display options out of the way. They are only resized, never rebuilt,
        % so everything in them survives being hidden.
        DataColumnHidden logical = false
        DisplayRowHidden logical = false

        % Settings the tiles now on screen were drawn from, as one string.
        % ONDISPLAYOPTIONCHANGED compares it against the settings in force to
        % tell a change of pixels from a change of overlay, because every
        % display control shares that one callback and none of them says which
        % one moved.
        RenderKey string = ""

        % The part of RENDERKEY that decides which tiles there are and what is
        % read into them: everything but the contrast. When it still matches,
        % a change of the key was a change of contrast alone, and the tiles
        % can be restretched where they stand.
        RenderTilesKey string = ""

        % Channel choice to go back to when the side by side view is switched
        % off: the page, or "merge", that was last shown one to a section.
        SingleChannel = 1

        % Axes the last right-click landed on, so a context menu item can act
        % on the tile under the pointer rather than on the first selected row.
        ContextAxes = []

        StatusLevel string = "info" % Severity of the message now on the status bar.
        StatusHistory string = strings(0, 1)

        % Which of the selected section's ROIs the edit controls act on. The
        % key is kept rather than an index into the section's list, so
        % stepping through sections stays on the same region -- ACx after ACx
        % -- instead of landing on whichever ROI each section happens to list
        % first.
        ActiveRoiKey string = ""

        RoiEditStem string = ""     % Stem being edited; empty when idle.
        RoiEditKey string = ""      % Which ROI of that stem is being edited.

        % Section the ROI controls act on, chosen by clicking its tile. Empty
        % means nobody has chosen and the browser picks the first selected row,
        % which is what an untouched view does and what one whose target has
        % left the selection falls back to. ACTIVEROISTEM is the reader, and it
        % validates against what is on screen, so a stale stem here can never
        % point the buttons at a section nobody can see.
        %
        % Which section, only. Which of that section's ROIs is ACTIVEROIKEY,
        % chosen from the ROI dropdown rather than by clicking.
        RoiTargetStem string = ""

        % Channel whose tile carries the draggable handles when a section's
        % channels are side by side: the one last clicked, or NaN for the first.
        RoiTargetPage double = NaN

        RoiEditGeom struct = struct()   % Unsaved line; see INITIALROIGEOMETRY.
        RoiEditDirty logical = false    % True when the edit differs from the file.

        % True when the ROI had no files when this edit session opened. Such a
        % line is saved as soon as it is placed or drawn, so adding an ROI
        % creates its data without a separate Save, until the user saves it.
        RoiEditCreated logical = false

        % The ROI's files as they were when the edit opened or last saved
        % (ROIFILESTAMPS). A save compares them with what is there by then.
        RoiEditFiles struct = struct("path", {}, "bytes", {}, "datenum", {})

        % The geometry a line drag started from, [] between drags. The brain
        % surface is carried from this one on every move, so the steps of a
        % drag cannot add up to a shift.
        RoiDragFrom = []

        % Band width a new line is drawn at, in pixels. It is the user's
        % setting, kept between sessions, and is changed only by typing in the
        % Width field with no edit open; during an edit that field shows the
        % width of the ROI being edited.
        NewLineWidth double = HistologyImageBrowser.DefaultRoiWidth
        RoiPreview struct = struct()    % Profile measured from the unsaved geometry.
        RoiEditor = []              % images.roi.Line drawn on the edited tile.

        % images.roi.Point marking the brain surface on the edited line, and
        % true while it is the thing being dragged. The point is constrained to
        % the line rather than free in the image: a surface off the line has no
        % depth along the profile, which is the only thing the mark is for, so
        % ONSURFACEEDITCHANGED projects every position back onto it.
        SurfaceEditor = []
        SurfaceEditDragging logical = false

        % True between the first move of a drag and the mouse coming back up.
        % The shading under the band is measured data, and data measured from a
        % line that is still moving would be wrong, so it is left out until the
        % drag ends.
        RoiEditDragging logical = false

        % True while DRAWLINE or DRAWPOINT is waiting for the mouse. Both are
        % after a click on one particular tile, and a click that wandered onto
        % another one must not retarget the ROI controls in the middle of them:
        % that would close the very edit the line or mark is being placed into,
        % and could raise an unsaved-changes dialog underneath a placement that
        % is still running. ATTACHCONTEXTMENU's click handler is the reader.
        RoiPlacing logical = false

        % Stem and ROI written to disk in this session. They drive the green
        % "saved" aesthetic on the tile, which outlives the edit session so
        % leaving edit mode does not erase the confirmation, and is cleared as
        % soon as the selection moves on or the line is touched again. The key
        % is carried too, so a section holding several ROIs marks the one that
        % was actually written rather than all of them.
        RoiSavedStem string = ""
        RoiSavedKey string = ""

        % Answers CONFIRM in place of its dialog when set: a function handle
        % called with (message, title, options, defaultOption, cancelOption)
        % that returns one of the options. For tests and scripts, which cannot
        % answer a dialog.
        ConfirmFcn = []

        MeasureImage = []           % Full resolution page profiles are measured from.
        MeasureKey string = ""      % MEASUREKEY of the file the cached page came from.
        MeasureFingerprint = []     % That file as it was when read (HISTDB.FINGERPRINT).
        MeasurePixelSize double = NaN
        MeasurePixelSizeSource string = ""

        % True while ONLOADDATA is running. A shortcut can reach it while the
        % progress dialog is up, and a second load inside the first would be
        % replaced by it when the first one finished.
        Loading logical = false

        % Asked beside the progress dialog's Cancel button when set: a
        % function handle called with "values" while the values files are
        % read and "images" once the images are cataloged, returning true to
        % cancel. For tests and scripts, which cannot press the button.
        LoadCancelFcn = []

        % Tracker settings the constructor call decided, by the name of the
        % preference each one is saved under. They hold for this session:
        % SAVEPREFERENCES leaves a saved preference alone for as long as the
        % setting still has the value recorded here.
        SessionSources struct = struct()

        % What READCHANNELPROFILES measured from the channels the values files
        % do not hold, by image and line, and the pages it last read. The
        % profiles are small and all kept; the pages are not, so only one
        % section's are.
        ChannelProfileCache = []        % containers.Map of cell arrays.
        ChannelPages cell = {}
        ChannelPagesPath string = ""
    end

    properties (Constant)
        PrefGroup = "HistologyImageBrowser"
        MaxCachedImages = 40
        MaxDisplayEdge = 1400       % Longest displayed edge, in pixels.
        DefaultRoiWidth = 994       % Sampling band width for a new line, in pixels.
        MaxStatusHistory = 15       % Messages kept in the status bar tooltip.
        BrowseColumnWidth = 460     % Width of the lookup and catalog column, in pixels.

        % The built-in naming convention written out as a pattern, offered by
        % ONEDITFILENAMEPATTERN as the starting point for editing rather than
        % used to parse anything: an empty FilenamePattern runs the convention
        % directly, which is the only way to keep an unconfigured app parsing
        % byte-for-byte as it did before patterns existed. Everything the
        % convention extracts is here except the split of SampleID into
        % Protocol and Series, which no single flat pattern expresses without
        % becoming unreadable to the person meant to edit it.
        DefaultFilenamePattern = "^(?<SubjectID>SUBJ-ID-\d+)(?<SampleID>.*)_(?<SectionID>[^_]+)_(?<Hemisphere>[^_]+)_(?<Stain>[^_]+)_(?<ZPlane>[^_]+)_(?<DateCode>[^_]+)_(?<ImageNumber>[^_]+)$"

        % Filenames the pattern dialog previews against. The table is rebuilt on
        % every keystroke, so the head of a large catalog stands in for it and
        % the count is reported beside the table.
        MaxPatternPreviewNames = 200

        % Keys the naming dialog always offers, whether or not a section uses
        % them yet, so the regions a study measures can be named once at the
        % start rather than one at a time as each is first drawn. Any further
        % key a dataset turns out to hold is offered alongside them.
        DefaultRoiKeys = ["A", "B", "C", "D", "E", "F"]

        % Status severities, and the lamp glyph each one shows.
        StatusLevels = ["info", "busy", "success", "warning", "error"]
        StatusGlyphs = string(char([9679; 9680; 9679; 9650; 9632]))

        % Placement choices for the profile plot, and their stored codes.
        ProfileLayoutNames = ["Below images", "Above images", "Left of images", "Right of images", "Hidden", "Profiles only"]
        ProfileLayoutCodes = ["bottom", "top", "left", "right", "hidden", "only"]

        % Normalizations the profile plot can put the intensity axis through,
        % their stored codes, and what the axis is called under each. Three
        % parallel arrays rather than a struct array, matching how the
        % background and layout choices beside them are already written.
        %
        % These change the picture and never the data: NORMALIZEPROFILES works
        % on the copy RENDERPROFILEPLOT is about to draw, so the values files,
        % a remeasured ROI, and everything ONEXPORTWORKSPACE hands out stay in
        % the units they were measured in whatever is chosen here.
        ProfileNormNames = ["Raw intensity", "Baseline subtracted", "Min-max (0-1)", ...
            "Percent of max", "Fold of mean", "Z-score"]
        ProfileNormCodes = ["none", "baseline", "range", "max", "mean", "zscore"]
        ProfileNormLabels = ["intensity", "intensity above baseline", ...
            "normalized intensity (0-1)", "intensity (% of max)", ...
            "intensity (fold of mean)", "intensity (z-score)"]

        % Whether the numbers a normalization subtracts and divides by are
        % taken from the one trace being scaled or from every trace on the
        % plot. Scaling each trace by itself puts sections of very different
        % brightness on one scale and throws away how they differed; scaling
        % them all by one set of numbers keeps that difference, which is what
        % is wanted whenever the sections are meant to be compared to each
        % other rather than each read for its own shape.
        ProfileScopeNames = ["Each trace", "All traces"]
        ProfileScopeCodes = ["each", "all"]

        % The same for the distance axis, which is normalized per trace
        % whatever the scope says: a line's own start and its own length are
        % the only things "from line start" and "percent of line" can mean.
        %
        % "From brain surface" is the one that needs a mark to mean anything.
        % A trace whose section has none falls back to its own line start,
        % which is what the distance axis already meant for it, and
        % RENDERPROFILEPLOT says how many did -- so an unmarked section reads
        % as unaligned rather than as aligned at a surface nobody found.
        ProfileDistanceNames = ["As measured", "From line start", ...
            "Percent of line", "From brain surface"]
        ProfileDistanceCodes = ["none", "start", "percent", "surface"]
        ProfileDistanceLabels = ["distance along line (\mum)", ...
            "distance from line start (\mum)", "distance along line (% of length)", ...
            "depth from brain surface (\mum)"]

        % Which channels the profile plot shows. "All, one plot" is what it opens
        % with, so a line reports every channel it crosses; channel 1 alone is
        % what the values files hold and the plot showed before.
        ProfileChannelsNames = ["Channel 1", "All, one plot", "All, separate"]
        ProfileChannelsCodes = ["first", "overlay", "separate"]

        % What a channel can be drawn in: a map of many colors, or a solid
        % color, which runs from black to that color. These names are what is
        % saved, joined by commas, so none of them may hold one. The first map
        % is what a channel nobody has set is drawn in.
        ColormapNames = ["gray", "bone", "hot", "parula", "turbo"]
        SolidNames = ["red", "orange", "yellow", "green", "cyan", ...
            "sky blue", "blue", "purple", "magenta", "pink"]
        SolidColors = [1 0 0; 1 0.5 0; 1 1 0; 0 1 0; 0 1 1; ...
            0.2 0.6 1; 0 0 1; 0.6 0.2 1; 1 0 1; 1 0.4 0.7]

        % Solid colors for the channels that have none of their own, in page
        % order; ASSIGNCOLORS gives them out. Green then magenta is the usual
        % two-marker fluorescence pairing and stays readable under the
        % commonest color vision deficiencies.
        AutoColors = ["green", "magenta", "cyan", "yellow", "orange", ...
            "blue", "red", "purple", "pink", "sky blue"]

        % Channels the merge adds up, from the first. With more of them the
        % colors run together into white.
        MaxMergedChannels = 4

        % Channels the Colors row has room for a list each. The Colormap menus
        % have every channel.
        MaxColorLists = 6

        % The contrast choices the Adjust Contrast window offers, and their
        % stored codes, written as parallel arrays like the others here.
        ContrastModeNames = ["Auto (percentiles)", "Fixed range"]
        ContrastModeCodes = ["percentile", "fixed"]
        ContrastScopeNames = ["Each tile", "All tiles together"]
        ContrastScopeCodes = ["each", "all"]
        ContrastRgbNames = ["Keep color balance", "Stretch each color"]
        ContrastRgbCodes = ["linked", "separate"]

        % The percentiles the Display panel opens with, which Reset in the
        % Adjust Contrast window goes back to, and the gamma it allows.
        DefaultContrastPercentiles = [0.5 99.7]
        GammaLimits = [0.1 10]

        % Shortest wait between two restretches while a slider in the Adjust
        % Contrast window is being dragged, in seconds. The slider reports far
        % more often than a grid of tiles can be restretched; the moves in
        % between are dropped, and the release always lands.
        LiveContrastInterval = 0.08

        % Background presets for the image panel, and their stored codes.
        % Light gray is the shade a uipanel uses by default, so an untouched
        % app opens on a named preset rather than reading as a custom color.
        BackgroundNames = ["White", "Light gray", "Mid gray", "Charcoal", "Black"]
        BackgroundCodes = ["white", "lightgray", "midgray", "charcoal", "black"]
        BackgroundColors = [1 1 1; 0.96 0.96 0.96; 0.50 0.50 0.50; 0.15 0.15 0.15; 0 0 0]

        % Two further entries the background list carries beyond the presets:
        % the item that opens the picker, and the one naming a color that came
        % back from it. They are codes only; their text is built where needed.
        PickBackgroundCode = "pick"
        CustomBackgroundCode = "custom"

        % Where the Help menu points. The atlas is a companion tool rather than
        % part of this app, and the tracker is where its issues are raised, so
        % both are addresses rather than anything this window renders itself.
        % The browser lives in histology_analysis, so its issues go there.
        AtlasExplorerURL = "https://dstolz.github.io/GerbilAtlasExplorer/gerbil_atlas_explorer.html"
        RepositoryURL = "https://github.com/dstolz/histology_analysis"

        % Columns of the side by side grid each section has to be placed in.
        % FITCHANNELBLOCKS sizes a section to a whole number of them, so this
        % is how closely the pictures can fill the room there is.
        BlockColumns = 100

        % Longest new-issue link worth handing to a browser. Browsers and the
        % Windows shell both stop accepting a URL somewhere above this, and
        % they truncate rather than refuse, so a longer report is opened as an
        % empty form and pasted from the clipboard instead of being cut in half.
        MaxIssueUrlLength = 8000

        % Columns the Sections table can be made to show: the catalog variable
        % each one reads, the heading it is drawn under, and the width it is
        % drawn at. Three parallel arrays rather than a struct array, matching
        % how the background and profile-layout choices are already written,
        % because the three read across in one glance here and a struct array
        % would put each column on five lines of its own.
        %
        % The list is a curated subset of the catalog rather than all of it.
        % ValuesPaths and ROILabels hold a string array per row, which a table
        % cell cannot draw at all, and the four rendition paths say nothing the
        % Images column does not already say more briefly. Widths are text so
        % that one array can carry both a pixel count and the keyword that lets
        % a column take whatever is left.
        CatalogColumnFields = ["SubjectID", "SectionID", "Hemisphere", "Stain", ...
            "AtlasPlate", "NProfiles", "Variants", "Status", "Stem", "SampleID", ...
            "Protocol", "Series", "ZPlane", "DateCode", "ImageNumber", "ROI", ...
            "NVariants", "NameParsed", "InTracker", "Measured", "Content", ...
            "Slide", "SliceID", "ImageDate", "LaserPower", "Notes", ...
            "ProcessingID", "Folder", "NSurfaceMarks", "PairingNote", ...
            "TrackerMatch"]
        CatalogColumnHeadings = ["Subject", "Section", "Hemi", "Stain", ...
            "Plate", "Prof", "Images", "Status", "Stem", "Sample", ...
            "Protocol", "Series", "ZPlane", "Date", "ImageNum", "ROI", ...
            "NImages", "Parsed", "Tracked", "Meas", "Content", ...
            "Slide", "Slice", "Acquired", "Laser", "Notes", ...
            "Processing", "Folder", "Surf", "Pairing", ...
            "TrackerRow"]
        CatalogColumnWidths = ["70", "60", "45", "70", ...
            "45", "40", "auto", "auto", "220", "70", ...
            "70", "55", "55", "70", "60", "90", ...
            "45", "50", "55", "40", "90", ...
            "50", "55", "80", "55", "auto", ...
            "80", "240", "40", "auto", ...
            "auto"]

        % Columns whose text is ordered by the size of the numbers in it, so
        % that 2B comes before 10A, by a header sort and a preset alike.
        NaturalSortColumns = ["SubjectID", "SectionID", "Slide", "ImageNumber"]

        % Entry of a filter list that stands for the sections with no value.
        NoValueLabel = "(none)"

        % The arrangement an app nobody has configured opens with: the eight
        % columns the table showed before it could be rearranged, plus ROI.
        %
        % ROI is the one addition. A section can carry several lines now, one
        % per region measured across it, and which regions those are is the
        % first thing anyone working through a stack needs to see; leaving it
        % out would have hidden the whole point of the ROI keys behind Arrange
        % Columns. NProfiles stays beside it rather than being replaced by it:
        % the two disagree whenever a line has been drawn but not yet measured,
        % and that gap is worth seeing.
        DefaultCatalogColumns = ["SubjectID", "SectionID", "Hemisphere", "Stain", ...
            "AtlasPlate", "NProfiles", "ROI", "Variants", "Status"]

        % Catalog columns the section tracker is the only source of. Named
        % when a load has to go ahead without the tracker, so what came up
        % blank is said once rather than discovered a column at a time.
        TrackerColumns = ["AtlasPlate", "Content", "Slide", "SliceID", ...
            "ImageDate", "LaserPower", "Notes", "ProcessingID"]

        % Variable the display table carries each row's section stem in, drawn
        % at zero width. It is what maps a displayed row back to a catalog row
        % after the user sorts, so it is present in every arrangement whether
        % or not the visible Stem column is.
        CatalogKeyColumn = "SectionStem"
    end

    methods
        function obj = HistologyImageBrowser(rootPath, options)
            % Construct the browser, optionally loading a dataset immediately.

            arguments
                rootPath (1,1) string = ""
                options.metadataCSV (1,1) string = ""
                options.publishedUrl (1,1) string = ""
                options.sheetUrl (1,1) string = ""
                options.sheetTab (1,1) string = ""
                options.sheetCredentials (1,1) string = ""
            end

            obj.ImageCache = containers.Map("KeyType", "char", "ValueType", "any");
            obj.PixelSizes = containers.Map("KeyType", "char", "ValueType", "double");
            obj.ChannelProfileCache = containers.Map("KeyType", "char", "ValueType", "any");

            obj.buildUI();
            obj.loadPreferences();
            obj.updateRoiEditControls();

            if rootPath ~= ""
                obj.RootPath = rootPath;
            end

            obj.useNamedSources(options);

            obj.refreshDatasetMenu();

            % Says how to start, until something is loaded.
            obj.renderProfilePlot();

            if rootPath ~= ""
                % Said before the load, whose own message comes after it. Both
                % are in the status bar's tooltip.
                if obj.UnusableFilenamePattern ~= ""
                    obj.setWarning(obj.unusablePatternMessage());
                end

                obj.onLoadData();
            else
                obj.announceStart();
            end

            if nargout == 0
                clear obj
            end
        end

        buildUI(obj)                    % Build the figure and all panels.

        buildDatasetMenu(obj)           % Build the Dataset menu on the menu bar.

        buildDisplayMenu(obj, parent)   % Mirror the Display panel onto a menu.

        syncDisplayMenu(obj)            % Make that menu agree with the panel.

        promptDisplayNumber(obj, index) % Ask for a numeric display setting.

        buildViewMenu(obj)              % Build the View menu on the menu bar.

        buildHelpMenu(obj)              % Build the Help menu on the menu bar.

        buildFilterPanel(obj, parent)   % Build the lookup and filter controls.

        buildCatalogTable(obj, parent)  % Build the results table and navigation.

        buildDisplayPanel(obj, parent)  % Build the display and overlay controls.

        buildViewPanel(obj, parent)     % Build the image tiles and profile axes.

        buildStatusBar(obj, parent)     % Build the status strip along the bottom.

        applyViewLayout(obj)            % Place the image and profile panels per the layout choice.

        onLoadData(obj)                 % Run COMBINE_VALUES_CSV and build the catalog.

        onConfigureSheet(obj)           % Point the browser at a Google Sheet tracker.

        onPrepareSheet(obj)             % Add the columns a review write needs.

        onEditFilenamePattern(obj)      % Edit the filename pattern, with a live preview.

        tf = applyFilenamePattern(obj, pattern, options)  % Adopt a filename pattern.

        [names, source] = filenamePatternSamples(obj)     % Names the preview runs on.

        refreshFilterChoices(obj)       % Repopulate filter lists from the catalog.

        applyFilters(obj)               % Filter the catalog and refresh the table.

        refreshCatalogTable(obj, stems) % Push the filtered view into the table.

        writeCatalogTable(obj)          % Put the view into the table widget, row for row.

        onCatalogDisplayChanged(obj, event)  % Follow a header sort by reordering the view.

        applyCatalogColumns(obj, columns, options)  % Adopt a column arrangement.

        onArrangeColumns(obj)           % Choose which columns show, and in what order.

        refreshReviewColumns(obj)       % Rewrite just the review columns, in place.

        onSelectionChanged(obj)         % Handle a table selection change.

        target = reviewTarget(obj)      % Tracker rows a review write would reach.

        onSetMeasured(obj, measured)    % Mark or unmark the selection as measured.

        ok = writeReview(obj, uids, updates, description)  % Send one review edit to the tracker.

        renderSelection(obj)            % Draw the selected images and profiles.

        layout = tileLayout(obj, parent, rows)  % Make the grid the tiles go in.

        drawTiles(obj, layout, rows, activeStem, options)  % Draw every tile into that grid.

        drawImageTile(obj, ax, row, tileColor, isActive, options)  % Draw one image with its overlay.

        [title, label] = tileHeading(obj, row, imagePath, page, channelName)  % What a tile's title says.

        drawRoiOverlay(obj, ax, row, tileColor) % Draw every line ROI and sampling band.

        refreshOverlays(obj)            % Redraw every tile's overlay, keeping the images.

        refreshTileOverlay(obj, ax)     % Redraw one tile's overlay, keeping its image.

        buildPlotContextMenus(obj)      % Build the right-click menus for the plots.

        attachContextMenu(obj, ax, kind)  % Give an axes and its contents a right-click menu.

        menu = buildColormapMenu(obj, parent, pagesOf)  % Add a submenu that sets channels' colormaps.

        syncColormapControls(obj)       % Show every channel's colormap in its own list.

        renderProfilePlot(obj, ax)      % Draw profiles for the current selection.

        updateProfileControls(obj)      % Enable the profile options that apply now.

        [img, imageSize, reason, centers] = loadDisplayImage(obj, imagePath, page)  % Load and cache one image.

        [img, imageSize, reason, centers] = tilePixels(obj, imagePath, channel)  % One tile's pixels, stretched.

        limits = pageContrastLimits(obj, page, raw, settings)  % Black and white for one page.

        refreshTileImages(obj)          % Restretch every tile in place.

        setContrast(obj, options)       % Change the contrast settings and redraw.

        onAdjustContrast(obj)           % Open the Adjust Contrast window.

        syncContrastDialog(obj, options)  % Make that window agree with the settings.

        P = readProfile(obj, row, key)  % Read one ROI's profile for a catalog row.

        [channels, note] = readChannelProfiles(obj, row, key, P)  % Every channel under one ROI.

        R = roiForRow(obj, row, key)    % One line ROI of a row, edited or on disk.

        geometry = initialRoiGeometry(obj, row, key)  % Geometry an edit session starts from.

        onAddRoi(obj)                   % Start a new ROI on the selected section.

        onRoiSelectionChanged(obj)      % Take a new active ROI from the dropdown.

        syncRoiSelector(obj)            % Offer the selected section's ROIs.

        onEditRoiNames(obj)             % Rename the ROI keys A, B, C ...

        onToggleEditRoi(obj, key)       % Enter or leave ROI editing.

        targeted = setRoiTarget(obj, stem, page)  % Point the ROI controls at one drawn tile.

        markRoiTarget(obj)              % Move the ROI target mark to the right tile.

        proceed = exitRoiEdit(obj, askWhenDirty) % Leave editing, offering to save first.

        attachRoiEditor(obj, ax, row)   % Put the draggable line on the edited tile.

        applyRoiEditorStyle(obj)        % Recolor the draggable line for the current state.

        onRoiEditChanged(obj, position, isFinal) % Take a new position from the drag.

        onRoiWidthChanged(obj)          % Apply a new sampling band width.

        onDrawRoi(obj)                  % Draw a new line ROI on the image.

        used = applyDrawnLine(obj, stem, key, position, width)  % Take the line just drawn.

        onMarkSurface(obj)              % Click on the image to place the surface mark.

        used = applySurfaceClick(obj, stem, key, position)  % Take the point just clicked.

        onDetectSurface(obj)            % Find the surface from the profile, and mark it.

        onClearSurface(obj)             % Take the surface mark off the edited line.

        found = detectSurface(obj, options)  % Locate the surface under the edited line.

        attachSurfaceEditor(obj, ax, row)    % Put the draggable surface mark on the tile.

        onSurfaceEditChanged(obj, position, isFinal)  % Take a dragged surface position.

        imagePath = measureImagePath(obj, row, key)  % Image a section or an ROI is measured on.

        refreshRoiOverlay(obj)          % Redraw just the edited tile's overlay.

        refreshRoiEdit(obj, stem)       % Redraw what an ROI edit changed, and nothing else.

        updateRoiPreview(obj)           % Remeasure the profile under the unsaved ROI.

        M = loadMeasureImage(obj, row)  % Load the page profiles are measured from.

        [caution, wrote] = onSaveRoiEdits(obj, options)  % Write the ROI and its profile back to disk.

        stamps = roiFileStamps(obj, row, key)   % Size and time of one ROI's files on disk.

        onRevertRoiEdits(obj)           % Go back to the ROI on disk.

        onSaveAndNext(obj)              % Save, then open the same ROI on the next section.

        onUndoLastSave(obj)             % Put back the files the last ROI save replaced.

        onRemoveRoi(obj, options)       % Move one ROI's files out of the dataset.

        forgetRoiFiles(obj, stem, key, files)  % Take files that are gone out of the catalog.

        updateRoiEditControls(obj)      % Enable the ROI controls that apply now.

        imagePath = resolveImagePath(obj, row)  % Resolve the selected rendition path.

        rows = selectedRows(obj)        % Return the catalog rows currently selected.

        onExportView(obj, target)       % Export the current view to an image file.

        name = exportViewName(obj)      % Default file name for Export View.

        onExportWorkspace(obj, variableName, scope)  % Export the selection, or every section, to a base workspace table.

        fig = onOpenInFigure(obj)       % Redraw the current view in a normal figure.

        fig = buildViewFigure(obj, rows, options)  % Compose the tiles and the plot in one figure.

        onOpenInFiji(obj)               % Open the marked section's image and ROIs in Fiji.

        loadPreferences(obj)            % Restore saved paths and display settings.

        savePreferences(obj)            % Persist paths and display settings.

        onFigureKeyPress(obj, evt)      % Match a key press to a shortcut.

        runShortcut(obj, action)        % Carry out one named shortcut.

        onShowShortcuts(obj)            % List every shortcut in a dialog.

        onReportIssue(obj, kind)        % Open a prefilled bug or feature issue.

        [title, body] = issueTemplate(obj, kind)  % Compose one issue's title and body.

        text = diagnosticsReport(obj)   % Describe the build, machine, and settings.

        function choice = confirm(obj, message, title, options, defaultOption, cancelOption)
            % Ask the user to choose one of OPTIONS; the answer, as a string.
            % Every question asked before something is written or discarded
            % goes through here, so ConfirmFcn can answer it.

            arguments
                obj
                message (1,1) string
                title (1,1) string
                options (1,:) string
                defaultOption (1,1) string
                cancelOption (1,1) string
            end

            if ~isempty(obj.ConfirmFcn)
                choice = string(obj.ConfirmFcn(message, title, options, defaultOption, cancelOption));
                return
            end

            choice = string(uiconfirm(obj.Fig, message, title, ...
                Options = options, ...
                DefaultOption = defaultOption, ...
                CancelOption = cancelOption));
        end

        function onCloseRequest(obj)
            % Record where the window sits, then close it.
            % Preferences are written from here rather than from a destructor
            % so the geometry is read while the window is still on screen. A
            % failure to write them must not leave a window that will not
            % close, so the save is allowed to fail quietly.
            %
            % An unsaved ROI edit is asked about first, and the window stays
            % when the user stays with it or its save failed. MATLAB started
            % with -batch has nobody to ask, so there it closes, and so does a
            % window whose question could not be asked at all.

            canAsk = ~isempty(obj.ConfirmFcn) || ~batchStartupOptionUsed();

            try
                stays = canAsk && obj.RoiEditStem ~= "" && obj.RoiEditDirty ...
                    && ~obj.exitRoiEdit(true);
            catch
                stays = false;
            end

            if stays
                return
            end

            try
                obj.savePreferences();
            catch
            end

            delete(obj.Fig);
        end

        function onBrowseRoot(obj)
            % Prompt for the histology root folder.
            startDir = obj.RootPath;

            if startDir == "" || ~isfolder(startDir)
                startDir = string(pwd);
            end

            selected = uigetdir(startDir, "Select histology root folder");

            if isequal(selected, 0)
                return
            end

            obj.RootPath = string(selected);
            obj.refreshDatasetMenu();
            obj.savePreferences();

            message = "Root folder set to " + obj.RootPath + ". Press Load (Ctrl+L) to read it.";

            if obj.showsAnotherRoot()
                message = message + " The sections shown are still from the previous folder.";
            end

            obj.setStatus(message);
        end

        function onBrowseMetadata(obj)
            % Prompt for the section tracker CSV.
            [f, p] = uigetfile("*.csv", "Select section tracker CSV");

            if isequal(f, 0)
                return
            end

            obj.MetadataPath = string(fullfile(p, f));
            obj.keepSource("LastMetadataPath");
            obj.refreshDatasetMenu();
            obj.savePreferences();
            obj.setStatus("Tracker CSV set to " + obj.MetadataPath + ". " + obj.sourceSetHint("csv"));
        end

        function onClearMetadata(obj)
            % Drop the tracker CSV so the next load runs without annotations.
            if obj.MetadataPath == ""
                return
            end

            obj.MetadataPath = "";
            obj.refreshDatasetMenu();
            obj.savePreferences();
            obj.setStatus("Tracker CSV cleared. " + obj.nextLoadHint());
        end

        function onSetPublishedSheet(obj)
            % Ask for the published sheet URL and check it before accepting it.
            % Everything that can be wrong with one of these -- an edit link
            % pasted instead of a published link, a tab that was unpublished,
            % the wrong tab -- looks the same from here until something tries
            % to read it, so it is read now rather than at the next load.

            answer = inputdlg( ...
                {sprintf(['Published sheet URL:\n\n' ...
                    'In the sheet: File > Share > Publish to web,\n' ...
                    'pick the Sections tab and the CSV format.'])}, ...
                "Published Sheet Tracker", [1 90], cellstr(obj.PublishedUrl));

            if isempty(answer)
                return
            end

            url = strtrim(string(answer{1}));

            if url == ""
                obj.onClearPublishedSheet();
                return
            end

            obj.setBusy("Reading the published sheet ...");

            try
                csvPath = fetch_published_tracker(url);
                cleanup = onCleanup(@() delete(csvPath));
            catch ME
                obj.setError("The published sheet was not accepted: %s", ME.message);
                uialert(obj.Fig, ME.message, "Sheet Not Read");
                return
            end

            obj.PublishedUrl = url;
            obj.keepSource("PublishedUrl");
            obj.refreshDatasetMenu();
            obj.savePreferences();
            obj.setSuccess("Published sheet set. " + obj.sourceSetHint("published"));
        end

        function onClearPublishedSheet(obj)
            % Stop reading the tracker from the sheet.
            if obj.PublishedUrl == ""
                return
            end

            obj.PublishedUrl = "";
            obj.refreshDatasetMenu();
            obj.savePreferences();
            obj.setStatus("Published sheet cleared. " + obj.nextLoadHint());
        end

        function onClearSheet(obj)
            % Stop reading the tracker from the sheet, without touching it.
            if obj.SheetUrl == ""
                return
            end

            obj.SheetUrl = "";
            obj.Tracker = [];
            obj.refreshDatasetMenu();
            obj.savePreferences();
            obj.setStatus("Sheet tracker cleared. The sheet itself was not changed. " ...
                + obj.nextLoadHint());
        end

        function [source, label] = trackerInUse(obj)
            % Which tracker source the next load reads first: "sheet",
            % "published", "csv" or "none", and what to call it on screen.
            % ONLOADDATA takes its order from here, so what the status bar
            % says about the next load and what the load does agree.

            if obj.SheetUrl ~= ""
                source = "sheet";
                label = "the Google Sheet";
            elseif obj.PublishedUrl ~= ""
                source = "published";
                label = "the published sheet";
            elseif strtrim(obj.MetadataPath) ~= ""
                source = "csv";
                label = "the tracker CSV";
            else
                source = "none";
                label = "no tracker";
            end
        end

        function text = nextLoadHint(obj)
            % Say which tracker the next load reads.
            [~, label] = obj.trackerInUse();
            text = "The next load reads " + label + ".";
        end

        function text = sourceSetHint(obj, source)
            % Say what setting SOURCE changes: the next load, or nothing yet
            % because a source that comes before it is set as well.
            [inUse, label] = obj.trackerInUse();

            if inUse == source
                text = "Load again to apply it.";
                return
            end

            text = "The next load still reads " + label + ", which comes first. " + ...
                "Clear that one under Dataset to use this one.";
        end

        function useNamedSources(obj, options)
            % Take the tracker sources named on the constructor call.
            %
            % Named on the call rather than restored from preferences, so a
            % script can point one session at a different sheet without
            % changing what the next one opens on. A saved source that would
            % be read before the one named is set aside for the session, or
            % the one named would never be read. One read after it stays, as
            % the fallback it always is.

            % A tab or a key file names the saved sheet, when there is one.
            namesSheet = options.sheetUrl ~= "" || (obj.SheetUrl ~= "" ...
                && (options.sheetTab ~= "" || options.sheetCredentials ~= ""));
            namesPublished = options.publishedUrl ~= "";
            namesCsv = options.metadataCSV ~= "";

            if (namesCsv || namesPublished) && ~namesSheet
                obj.SheetUrl = "";
                obj.SessionSources.SheetUrl = "";
            end

            if namesCsv && ~namesPublished && ~namesSheet
                obj.PublishedUrl = "";
                obj.SessionSources.PublishedUrl = "";
            end

            if namesCsv
                obj.MetadataPath = options.metadataCSV;
                obj.SessionSources.LastMetadataPath = obj.MetadataPath;
            end

            if namesPublished
                obj.PublishedUrl = options.publishedUrl;
                obj.SessionSources.PublishedUrl = obj.PublishedUrl;
            end

            if options.sheetUrl ~= ""
                obj.SheetUrl = options.sheetUrl;
                obj.SessionSources.SheetUrl = obj.SheetUrl;
            end

            if options.sheetTab ~= ""
                obj.SheetTab = options.sheetTab;
                obj.SessionSources.SheetTab = obj.SheetTab;
            end

            if options.sheetCredentials ~= ""
                obj.SheetCredentials = options.sheetCredentials;
                obj.SessionSources.SheetCredentials = obj.SheetCredentials;
            end

            obj.Tracker = [];
        end

        function keepSource(obj, name)
            % Save a tracker setting again. Choosing one from the menu is the
            % user's own choice, even when it is the one the call named.
            if isfield(obj.SessionSources, name)
                obj.SessionSources = rmfield(obj.SessionSources, name);
            end
        end

        function announceStart(obj)
            % Say what the browser opened on: last time's folder, nothing
            % yet, or saved paths that cannot be reached and a saved filename
            % pattern that cannot be used.

            notFound = obj.missingSources();
            warnings = strings(1, 0);

            if ~isempty(notFound)
                warnings(end + 1) = "Not found: " + join(notFound, "; ") ...
                    + ". Reconnect the drive, or choose again under Dataset.";
            end

            if obj.UnusableFilenamePattern ~= ""
                warnings(end + 1) = obj.unusablePatternMessage();
            end

            if ~isempty(warnings)
                obj.setWarning(join(warnings, " "));
                return
            end

            if obj.RootPath == ""
                obj.setStatus("Choose the folder that holds your sections first: " + ...
                    "Dataset > Root Folder. Then press Load (Ctrl+L).");
                return
            end

            obj.setStatus("Last folder: " + obj.RootPath + ". Press Load (Ctrl+L) to open it, " + ...
                "or choose another under Dataset > Root Folder.");
        end

        function message = unusablePatternMessage(obj)
            % Name the saved filename pattern that is not in force, and why.

            [~, why] = HistologyImageBrowser.checkFilenamePattern(obj.UnusableFilenamePattern);

            message = "The saved filename pattern cannot be used, so names are read by the " + ...
                "built-in convention: " + obj.UnusableFilenamePattern + " (" + why + "). " + ...
                "It stays saved until you set or clear it under Dataset > Filename Pattern.";
        end

        function notFound = missingSources(obj)
            % Name each configured path that is not there, as a row of text.
            % The key file only matters while there is a sheet to read with it.

            notFound = strings(1, 0);

            if obj.RootPath ~= "" && ~isfolder(obj.RootPath)
                notFound(end + 1) = "root folder " + obj.RootPath;
            end

            if obj.MetadataPath ~= "" && ~isfile(obj.MetadataPath)
                notFound(end + 1) = "tracker CSV " + obj.MetadataPath;
            end

            if obj.SheetUrl ~= "" && obj.SheetCredentials ~= "" && ~isfile(obj.SheetCredentials)
                notFound(end + 1) = "service account key file " + obj.SheetCredentials;
            end
        end

        function tf = showsAnotherRoot(obj)
            % True when the sections on screen were loaded from another folder
            % than the one now set.

            tf = height(obj.Catalog) > 0 && isfield(obj.Data, "summary") ...
                && string(obj.Data.summary.rootPath) ~= strtrim(obj.RootPath);
        end

        function tracker = sheetTracker(obj)
            % The tracker object for the configured sheet, built on demand.
            % Held between loads so a sitting spends one token request rather
            % than one per read.

            if obj.SheetUrl == ""
                tracker = [];
                return
            end

            needsNew = isempty(obj.Tracker) || ~isvalid(obj.Tracker) ...
                || obj.Tracker.SpreadsheetId ~= gsheet.spreadsheetId(obj.SheetUrl) ...
                || obj.Tracker.SheetName ~= obj.SheetTab ...
                || obj.Tracker.CredentialsPath ~= obj.SheetCredentials;

            if needsNew
                obj.Tracker = SectionTracker(obj.SheetUrl, obj.SheetCredentials, ...
                    sheetName = obj.SheetTab);
            end

            tracker = obj.Tracker;
        end

        function refreshDatasetMenu(obj)
            % Show the current selections on the Dataset menu and in the title.
            % The paths used to sit in edit fields, so the menu labels and the
            % window title are now the only place they are visible.

            if isempty(obj.RootFolderMenu) || ~isvalid(obj.RootFolderMenu)
                return
            end

            obj.RootFolderMenu.Text = "Root Folder:  " ...
                + HistologyImageBrowser.menuPathLabel(obj.RootPath, "none selected");
            obj.MetadataMenu.Text = "Tracker CSV:  " ...
                + HistologyImageBrowser.menuPathLabel(obj.MetadataPath, "none");

            if obj.MetadataPath == ""
                obj.ClearMetadataMenu.Enable = "off";
            else
                obj.ClearMetadataMenu.Enable = "on";
            end

            obj.PublishedSheetMenu.Text = "Published Sheet:  " ...
                + HistologyImageBrowser.publishedSheetLabel(obj.PublishedUrl);
            obj.ClearPublishedSheetMenu.Enable = ...
                matlab.lang.OnOffSwitchState(obj.PublishedUrl ~= "");

            obj.refreshSheetMenu();

            obj.refreshTrackerLink();

            obj.refreshWindowTitle();

            obj.refreshOpenRootButton();
        end

        function refreshWindowTitle(obj)
            % Name the root folder in the window title, after a "* " while an
            % ROI edit has unsaved changes. Every change of the title after
            % the window is built comes through here.

            if isempty(obj.Fig) || ~isvalid(obj.Fig)
                return
            end

            title = "Histology Image Browser";

            if obj.RootPath ~= ""
                title = title + "  -  " + obj.RootPath;
            end

            if obj.RoiEditStem ~= "" && obj.RoiEditDirty
                title = "* " + title;
            end

            obj.Fig.Name = title;
        end

        function refreshOpenRootButton(obj)
            % Enable Open Root only when there is a root to open, and name it.

            if isempty(obj.OpenRootButton) || ~isvalid(obj.OpenRootButton)
                return
            end

            if obj.RootPath == ""
                obj.OpenRootButton.Enable = "off";
                obj.OpenRootButton.Tooltip = "Open the dataset's root folder in the " + ...
                    "file browser. Choose one under Dataset > Root Folder first.";
                return
            end

            obj.OpenRootButton.Enable = "on";
            obj.OpenRootButton.Tooltip = "Open the dataset's root folder in the " + ...
                "file browser:" + newline + obj.RootPath;
        end

        function refreshTrackerLink(obj)
            % Show, above the search field, a link to whichever tracker source
            % is in play: the sheet read over the API first, then the published
            % copy, then a local CSV, matching the order ONLOADDATA reads them
            % in. Hidden when none is set, since there is nothing to link to.

            if isempty(obj.TrackerLinkLabel) || ~isvalid(obj.TrackerLinkLabel)
                return
            end

            if obj.SheetUrl ~= ""
                obj.TrackerLinkLabel.Text = "Tracker: Google Sheet, " ...
                    + obj.SheetTab + " tab";
                obj.TrackerLinkLabel.Tooltip = "Open the sheet in your browser.";
                obj.TrackerLinkLabel.Visible = "on";
            elseif obj.PublishedUrl ~= ""
                obj.TrackerLinkLabel.Text = "Tracker: published sheet " ...
                    + HistologyImageBrowser.publishedSheetLabel(obj.PublishedUrl);
                obj.TrackerLinkLabel.Tooltip = "Open the published sheet in your browser.";
                obj.TrackerLinkLabel.Visible = "on";
            elseif obj.MetadataPath ~= ""
                obj.TrackerLinkLabel.Text = "Tracker: " ...
                    + HistologyImageBrowser.menuPathLabel(obj.MetadataPath, "none");
                obj.TrackerLinkLabel.Tooltip = "Open the tracker CSV: " + obj.MetadataPath;
                obj.TrackerLinkLabel.Visible = "on";
            else
                obj.TrackerLinkLabel.Text = "";
                obj.TrackerLinkLabel.Visible = "off";
            end
        end

        function onOpenTrackerLink(obj)
            % Open whichever tracker source the link above the search field is
            % currently showing: either sheet in a browser, or the local tracker
            % CSV in whatever application handles CSVs.
            %
            % The order matches REFRESHTRACKERLINK, which in turn matches the
            % one ONLOADDATA reads them in, so the link always opens the source
            % the catalog on screen was actually annotated from.

            if obj.SheetUrl ~= ""
                obj.openExternalLink(obj.sheetEditUrl(), "the tracker sheet");
                return
            end

            if obj.PublishedUrl ~= ""
                obj.openExternalLink(obj.PublishedUrl, "the published sheet");
                return
            end

            if obj.MetadataPath == ""
                return
            end

            if ~isfile(obj.MetadataPath)
                obj.setError("Tracker CSV does not exist: %s", obj.MetadataPath);
                uialert(obj.Fig, "The tracker CSV does not exist: " + obj.MetadataPath, ...
                    "Invalid Tracker CSV");
                return
            end

            if ispc
                winopen(obj.MetadataPath);
            elseif ismac
                system("open """ + obj.MetadataPath + """ &");
            else
                system("xdg-open """ + obj.MetadataPath + """ &");
            end
        end

        function url = sheetEditUrl(obj)
            % A browsable address for the configured sheet. SheetUrl accepts a
            % bare spreadsheet ID as well as a pasted edit URL, and an ID on its
            % own is not something a browser can open, so one is built back up
            % into the canonical address. A reference neither form recognizes is
            % handed over as typed rather than refused here, which leaves the
            % browser to report it.

            url = strtrim(obj.SheetUrl);

            if startsWith(lower(url), "http")
                return
            end

            try
                url = "https://docs.google.com/spreadsheets/d/" ...
                    + gsheet.spreadsheetId(url) + "/edit";
            catch
            end
        end

        function refreshSheetMenu(obj)
            % Label the sheet submenu with what it is pointed at, and offer the
            % actions that only mean something once it is.

            if isempty(obj.SheetMenu) || ~isvalid(obj.SheetMenu)
                return
            end

            configured = obj.SheetUrl ~= "";

            if configured
                obj.SheetMenu.Text = "Google Sheet Tracker:  " + obj.SheetTab;
            else
                obj.SheetMenu.Text = "Google Sheet Tracker:  (none)";
            end

            % Preparing the sheet writes to it, which needs a key file even
            % though naming the spreadsheet does not.
            readyToWrite = configured && obj.SheetCredentials ~= "";

            obj.SheetPrepareMenu.Enable = matlab.lang.OnOffSwitchState(readyToWrite);
            obj.SheetClearMenu.Enable = matlab.lang.OnOffSwitchState(configured);
        end

        function onResetFilters(obj)
            % Clear every filter and show the whole catalog.
            obj.SearchField.Value = "";
            obj.SubjectList.Value = {};
            obj.HemisphereList.Value = {};
            obj.StainList.Value = {};
            obj.PlateList.Value = {};
            obj.ProfileOnlyCheck.Value = false;
            obj.ShowDropDown.Value = "all";
            obj.SortDropDown.Value = "section";

            % A header sort is an ordering the user asked for just as the
            % filters are, so Reset clears it too. APPLYFILTERS would only
            % notice the preset moving, which it has not when the preset was
            % already "section".
            obj.CatalogSortColumn = "";

            obj.applyFilters();
        end

        function onStepSelection(obj, step)
            % Move the selection one row up or down for quick browsing.
            if height(obj.View) == 0
                return
            end

            if isempty(obj.Selection)
                nextRow = 1;
            else
                nextRow = min(max(obj.Selection(1) + step, 1), height(obj.View));
            end

            obj.CatalogTable.Selection = nextRow;
            obj.onSelectionChanged();
        end

        function onSelectAll(obj)
            % Select every row currently passing the filters.
            if height(obj.View) == 0
                return
            end

            % Row selections must be given as a row vector.
            obj.CatalogTable.Selection = 1:height(obj.View);
            obj.onSelectionChanged();
        end

        function onDisplayOptionChanged(obj)
            % Redraw after a display or overlay option changes, as cheaply as
            % that particular change allows.
            %
            % RENDERSELECTION tears the tiled layout down and builds it again,
            % which rereads every image and restretches every pixel. A new
            % variant, colormap, tile cap, or background is worth that, and so
            % is putting the channels side by side. A new contrast, gamma or
            % channel is not: the same sections stay in the same tiles, so
            % REFRESHTILEIMAGES gives the pictures new pixels where they
            % stand, which is also what keeps the zoom while channels are
            % compared. And switching
            % the sampling band on changes no pixel at all, so only the
            % overlay graphics are redrawn.
            %
            % Which one happened is worked out by comparing the settings that
            % decide the pixels against the ones the tiles were last drawn
            % from, rather than by giving each control a callback of its own.
            % Every route into this function -- the Display panel, the Display
            % menu, the context menus, the keyboard shortcuts, and the Adjust
            % Contrast window -- would have had to be taught the split, and
            % the state comparison cannot be bypassed by a caller that forgets.
            %
            % The overlays are redrawn after a restretch as well. One call can
            % carry a contrast change and an overlay change together, and the
            % restretch on its own would leave the overlay as it was.

            % The merge offers other colormaps than a channel on its own does.
            obj.syncColormapControls();

            obj.savePreferences();

            if ~obj.channelsSplit()
                obj.SingleChannel = obj.ChannelDropDown.Value;
            end

            if obj.displayRenderKey() == obj.RenderKey
                obj.refreshOverlays();
                obj.syncContrastControls();
                return
            end

            if obj.tileRenderKey() == obj.RenderTilesKey
                obj.refreshTileImages();
                obj.refreshOverlays();
                obj.syncContrastControls();
                obj.syncContrastDialog();
                return
            end

            % The selection has not moved, so the new tiles open on the part
            % of each section the old ones were zoomed to.
            views = obj.zoomedViews();
            obj.renderSelection();
            obj.restoreViews(views);
        end

        function views = zoomedViews(obj)
            % Where each drawn section is zoomed to, one entry per section
            % that is not showing the whole of its image.

            views = struct(Stem = {}, ImageSize = {}, XLim = {}, YLim = {});

            if isempty(obj.ImageLayout) || ~isvalid(obj.ImageLayout)
                return
            end

            stems = obj.drawnStems();

            for iStem = 1:numel(stems)
                % One of its tiles speaks for a section; they are linked.
                ax = obj.tileAxes(stems(iStem));
                imageSize = HistologyImageBrowser.tileStamp(ax, "ImageSize", []);

                if isempty(imageSize)
                    continue
                end

                if isequal(ax.XLim, [1 imageSize(2)]) && isequal(ax.YLim, [1 imageSize(1)])
                    continue
                end

                views(end + 1) = struct(Stem = stems(iStem), ImageSize = imageSize, ...
                    XLim = ax.XLim, YLim = ax.YLim); %#ok<AGROW>
            end
        end

        function restoreViews(obj, views)
            % Zoom each section's tiles to where ZOOMEDVIEWS found them. A
            % section now drawn from an image of another size is left whole,
            % because the same limits would be another place in it.

            for iView = 1:numel(views)
                V = views(iView);

                % A view narrower than the image would leave a gap between
                % channels that are side by side.
                if obj.channelsSplit()
                    V.XLim = HistologyImageBrowser.widenView(V.XLim, V.YLim, V.ImageSize);
                end

                tiles = obj.sectionTiles(V.Stem);
                same = arrayfun(@(ax) isequal(V.ImageSize, ...
                    HistologyImageBrowser.tileStamp(ax, "ImageSize", [])), tiles);
                tiles = tiles(same);

                % The whole image is recorded as the view to go back to, on
                % every tile before any is moved: they are linked, so moving
                % the first moves the rest.
                for iTile = 1:numel(tiles)
                    zoom(tiles(iTile), "reset");
                end

                for iTile = 1:numel(tiles)
                    tiles(iTile).XLim = V.XLim;
                    tiles(iTile).YLim = V.YLim;
                end
            end
        end

        function key = displayRenderKey(obj)
            % Summarize everything the drawn pixels depend on as one string:
            % which tiles there are, which channel is in them, then how those
            % pixels are stretched. Split up because the last two can change
            % without the tiles having to be rebuilt.
            key = obj.channelRenderKey() + "|" + obj.contrastRenderKey();
        end

        function key = channelRenderKey(obj)
            % Summarize which tiles there are and the channel read into them.
            key = obj.tileRenderKey() + "|" + string(obj.ChannelDropDown.Value);
        end

        function key = contrastRenderKey(obj)
            % Summarize how the drawn pixels are stretched as one string.
            % Numbers are written to ten significant figures rather than
            % through STRING, which keeps five: two black points dragged a
            % fraction apart would otherwise compare equal, and the release of
            % a slider would leave the tiles at the last frame of the drag.
            S = obj.contrastSettings();

            % The ranges in key order, so two structs holding the same
            % ranges give the same key whichever order they were set in.
            keys = sort(string(fieldnames(S.Ranges)))';
            ranges = "none";

            for iKey = 1:numel(keys)
                ranges(iKey) = keys(iKey) + "=" + sprintf("%.10g,", S.Ranges.(keys(iKey)));
            end

            key = join([S.Mode, sprintf("%.10g,", S.Percentiles), ...
                join(ranges, ";"), S.Scope, S.Rgb, ...
                sprintf("%.10g", S.Gamma), ...
                string(jsonencode(orderfields(S.Channels)))], "|");
        end

        function key = tileRenderKey(obj)
            % Summarize which tiles there are and which files they show.
            %
            % Whether the channels are side by side is part of it, because
            % that decides how many tiles there are. Which single channel is
            % shown is not: CHANNELRENDERKEY adds it, and a change of that
            % alone is drawn into the tiles already there.
            %
            % The selection is part of it because the tiles are drawn from it,
            % and the tile cap is part of it because it decides how many of
            % them there are. The profile layout is deliberately left out: it
            % is handled by ONLAYOUTOPTIONCHANGED, which already redraws the
            % tiles whenever a layout change has to bring them back, and
            % including it would make every band toggle after a resize of the
            % profile split pay for a full redraw it does not need.

            % A dropdown with no ItemsData reports a char row, and the
            % background is a triplet, so every value is converted to string
            % first and only then laid out flat. Indexing
            % the raw value instead would take a char row apart letter by
            % letter, which still compares correctly but reads as nonsense the
            % first time anyone prints the key while debugging.
            settings = { ...
                obj.VariantDropDown.Value, ...
                obj.channelsSplit(), ...
                obj.Colormaps, ...
                obj.MaxTilesField.Value, ...
                obj.ImageBackground};

            parts = strings(1, numel(settings) + 1);

            for iSetting = 1:numel(settings)
                value = string(settings{iSetting});
                parts(iSetting) = join(value(:)', ",");
            end

            rows = obj.selectedRows();

            if height(rows) > 0
                parts(end) = join(string(rows.Stem), ",");
            end

            key = join(parts, "|");
        end

        function chooseFromMenu(obj, control, value)
            % Take a choice made on the Display menu.
            %
            % The panel control is written first and then asked to run its own
            % callback, so choosing from the menu and choosing from the panel
            % are the same act. Nothing here knows which callback belongs to
            % which control, which is what keeps the two from drifting apart.

            control.Value = value;

            callback = control.ValueChangedFcn;

            if isempty(callback)
                obj.syncDisplayMenu();
                return
            end

            % The callbacks all end in a sync of their own, so the menu is
            % already up to date by the time this returns.
            callback(control, []);
        end

        function onColormapChanged(obj, page)
            % Take a new colormap for one channel from its own list.
            obj.setColormap(page, string(obj.ColormapDropDowns(page).Value));
        end

        function setColormap(obj, page, name)
            % Draw one channel in a colormap, and tie it to the stain now on
            % screen. The other channels are written down as they are drawn
            % now, so giving the first one a colormap never moves the rest.

            arguments
                obj
                page (1,1) double
                name (1,1) string
            end

            nPages = max([numel(obj.Colormaps), obj.listedChannels(), page]);
            names = arrayfun(@(p) obj.pageColormap(p), 1:nPages);
            names(page) = name;
            obj.Colormaps = names;

            obj.rememberStainColormap();
            obj.onDisplayOptionChanged();
        end

        function name = pageColormap(obj, page)
            % Name of the colormap one channel is drawn in. A channel past the
            % end of the list takes the first one's, which is how sessions
            % before each channel had its own saved it -- except a solid
            % color, which says whose channel it is and is no other one's.

            if page <= numel(obj.Colormaps)
                name = obj.Colormaps(page);
                return
            end

            name = obj.Colormaps(1);

            if HistologyImageBrowser.isSolidColor(name)
                name = HistologyImageBrowser.ColormapNames(1);
            end
        end

        function [items, names] = colormapChoices(obj, page)
            % What one channel can be drawn in, as its list on the Colors row
            % and the Colormap menus offer it: the text of each choice, and
            % the name SETCOLORMAP takes for it.
            %
            % The merge adds solid colors up, so a map of many colors would
            % change nothing there. One "auto" choice stands in for all of
            % them, and says which color the channel is given without one of
            % its own. The map it has when it is drawn alone is left as it is.

            solids = HistologyImageBrowser.SolidNames;

            if ~isequal(obj.ChannelDropDown.Value, "merge")
                names = [HistologyImageBrowser.ColormapNames, solids];
                items = names;
                return
            end

            map = obj.pageColormap(page);

            if HistologyImageBrowser.isSolidColor(map)
                map = HistologyImageBrowser.ColormapNames(1);
            end

            names = [map, solids];
            items = ["auto (" + obj.channelColorNames(page, page) + ")", solids];
        end

        function names = channelColorNames(obj, pages, unset)
            % Name of the color each channel goes by (CHANNELCOLORS). UNSET is
            % a channel to take as having no solid color of its own, which
            % answers with the one it would be given instead.

            arguments
                obj
                pages (1,:) double
                unset (1,:) double = zeros(1, 0)
            end

            nPages = max([obj.listedChannels(), pages]);
            maps = arrayfun(@(page) obj.pageColormap(page), 1:nPages);
            maps(unset) = HistologyImageBrowser.ColormapNames(1);

            names = HistologyImageBrowser.assignColors(maps);
            names = names(pages);
        end

        function colors = channelColors(obj, pages)
            % Color each channel goes by wherever channels are told apart by
            % color, one row per page: in the merge, and darkened by
            % CHANNELPLOTCOLORS in the Adjust Contrast window's histogram and
            % in the profile plot. It is the solid color the channel is drawn
            % in, so a channel given another one is in it everywhere.
            colors = HistologyImageBrowser.solidColor(obj.channelColorNames(pages));
        end

        function colors = channelPlotColors(obj, pages)
            % CHANNELCOLORS for a white plot, on which the colors that glow on
            % a black tile would wash out.
            colors = 0.75 * obj.channelColors(pages);
        end

        function cmap = tileColormap(obj, page)
            % Colors a tile is drawn in. PAGE is the channel it is fixed to,
            % or NaN to follow the Channel list.

            if isnan(page)
                page = obj.markedPage();
            end

            % The merge is in color already, so what its axes holds is unseen.
            if isnan(page)
                page = 1;
            end

            name = obj.pageColormap(page);

            if HistologyImageBrowser.isSolidColor(name)
                cmap = HistologyImageBrowser.colorRamp(HistologyImageBrowser.solidColor(name));
            else
                cmap = feval(char(name), 256);
            end
        end

        function page = markedPage(obj)
            % Channel the contrast controls act on: the one shown, or side by
            % side the one last clicked, which is the one with the ROI
            % handles. NaN for the merge, which shows several at once.

            page = NaN;

            if obj.channelsSplit()
                page = obj.handlePage(obj.listedChannels());
            elseif isnumeric(obj.ChannelDropDown.Value)
                page = double(obj.ChannelDropDown.Value);
            end
        end

        function pages = clickedPages(obj)
            % Channels in the tile last right-clicked, for its menu to act on:
            % the one it is fixed to or the Channel list has it show, or every
            % one the merge adds up.

            pages = HistologyImageBrowser.tilePage(obj.ContextAxes);

            if isnan(pages)
                pages = obj.markedPage();
            end

            if isnan(pages)
                pages = obj.listedChannels();
                pages = pages(1:min(end, HistologyImageBrowser.MaxMergedChannels));
            end
        end

        function S = contrastSettings(obj)
            % Everything that decides how a page is stretched, as the one
            % struct CONTRASTLIMITS, APPLYCONTRAST and the Adjust Contrast
            % window read. CHANNELSETTINGS picks one channel's out of it.

            S = struct( ...
                Mode = obj.ContrastMode, ...
                Percentiles = obj.ContrastPercentiles, ...
                Ranges = obj.ContrastRanges, ...
                Scope = obj.ContrastScope, ...
                Rgb = obj.ContrastRgb, ...
                Gamma = obj.DisplayGamma, ...
                Channels = obj.ContrastChannels);
        end

        function [key, channels] = contrastChannel(obj)
            % Channel the panel's percentile fields act on, as SETCONTRAST
            % takes it: the one shown, side by side the one last clicked, and
            % "all" for a merge or with no tile on screen. Also returns
            % TILECHANNELS of the marked tile.

            key = "all";
            channels = struct(Key = {}, Name = {}, Color = {}, Page = {}, Plane = {});

            if ~obj.showImages()
                return
            end

            channels = obj.markedChannels();

            if isempty(channels)
                return
            end

            chosen = channels;
            page = obj.markedPage();

            if ~isnan(page)
                chosen = channels([channels.Page] == page);

                % The section has fewer channels than the one clicked before.
                if isempty(chosen)
                    chosen = channels(1);
                end
            end

            keys = unique(arrayfun(@(c) HistologyImageBrowser.contrastKey(c.Key), chosen));

            if isscalar(keys)
                key = keys;
            end
        end

        function useContrastSettings(obj, S)
            % Put a whole set of contrast settings in force, without drawing.
            % For settings DECODECONTRAST has already checked, and for a
            % caller that redraws afterwards, which is also what brings the
            % Display panel along: restoring a stain's contrast just before
            % the tiles are drawn for it, or the saved contrast before
            % anything is.

            obj.ContrastMode = S.Mode;
            obj.ContrastPercentiles = S.Percentiles;
            obj.ContrastRanges = S.Ranges;
            obj.ContrastScope = S.Scope;
            obj.ContrastRgb = S.Rgb;
            obj.DisplayGamma = S.Gamma;
            obj.ContrastChannels = S.Channels;
        end

        function text = describeContrast(obj)
            % Say in a few words how the tiles are stretched, for the status
            % bar and for the tooltip of the Contrast button: channel by
            % channel for the marked tile once any has settings of its own. A
            % channel on screen that is set to a fixed range and has none is
            % named, because each tile stretches it by the percentiles while
            % the others hold still.

            S = obj.contrastSettings();
            [~, channels] = obj.contrastChannel();

            if isempty(fieldnames(S.Channels)) || isempty(channels)
                note = "";

                % With no range at all the text says auto, which is all of it.
                if ~isempty(fieldnames(S.Ranges))
                    note = obj.autoStretchNote(S);
                end

                text = HistologyImageBrowser.describeSettings(S, note ~= "");

                if note ~= ""
                    text = text + "; " + note;
                end

                return
            end

            keys = [channels.Key];
            owners = arrayfun(@(k) HistologyImageBrowser.contrastKey(k), keys);
            shown = unique(owners, "stable");
            parts = strings(1, numel(shown));
            saidAuto = strings(1, 0);

            for iKey = 1:numel(shown)
                C = HistologyImageBrowser.channelSettings(S, shown(iKey));

                % Only the ranges that draw this channel.
                others = setdiff(string(fieldnames(C.Ranges)), keys(owners == shown(iKey)));
                C.Ranges = rmfield(C.Ranges, others);
                parts(iKey) = HistologyImageBrowser.describeSettings(C);

                if isempty(fieldnames(C.Ranges))
                    saidAuto = [saidAuto, keys(owners == shown(iKey))]; %#ok<AGROW>
                end

                if ~isscalar(shown)
                    parts(iKey) = HistologyImageBrowser.channelKeyName(shown(iKey)) ...
                        + ": " + parts(iKey);
                end
            end

            note = obj.autoStretchNote(S, saidAuto);
            text = join([parts, note(note ~= "")], "; ");
        end

        function syncContrastControls(obj)
            % Bring the percentile fields, and the menu item that mirrors
            % them, to the channel they now act on.
            obj.updateContrastControls();
            obj.syncDisplayMenu();
        end

        function note = autoStretchNote(obj, S, saidAuto)
            % Which channels on screen are set to a fixed range and have none,
            % and what they are stretched by instead; "" when there are none.
            % PAGECONTRASTLIMITS stretches exactly these by the percentiles,
            % so they do not share a scale the way the rest do. SAIDAUTO names
            % the channels a caller has already said that of.

            arguments
                obj
                S (1,1) struct
                saidAuto (1,:) string = strings(1, 0)
            end

            note = "";

            modes = S.Mode;

            for key = string(fieldnames(S.Channels))'
                modes(end + 1) = HistologyImageBrowser.channelSettings(S, key).Mode; %#ok<AGROW>
            end

            if ~any(modes == "fixed")
                return
            end

            stems = obj.drawnStems();

            if isempty(stems) || ~obj.showImages()
                return
            end

            keys = strings(1, 0);

            for iStem = 1:numel(stems)
                row = obj.rowForStem(stems(iStem));

                if height(row) ~= 1
                    continue
                end

                channels = obj.tileChannels(obj.resolveImagePath(row), S);

                for iChannel = 1:numel(channels)
                    keys(end + 1) = channels(iChannel).Key; %#ok<AGROW>
                end
            end

            keys = unique(keys, "stable");
            keys = keys(~ismember(keys, saidAuto));
            autoTexts = strings(1, numel(keys));

            for iKey = 1:numel(keys)
                own = HistologyImageBrowser.channelSettings(S, keys(iKey));
                hasRange = isfield(S.Ranges, keys(iKey)) ...
                    && HistologyImageBrowser.isContrastRange(S.Ranges.(keys(iKey)));

                if own.Mode == "fixed" && ~hasRange
                    autoTexts(iKey) = HistologyImageBrowser.percentileText(own);
                end
            end

            keys = keys(autoTexts ~= "");
            autoTexts = autoTexts(autoTexts ~= "");

            if isempty(keys)
                return
            end

            % Channels with percentiles of their own are said apart.
            [groups, ~, groupOf] = unique(autoTexts, "stable");
            notes = strings(1, numel(groups));

            for iGroup = 1:numel(groups)
                names = arrayfun(@(key) HistologyImageBrowser.channelKeyName(key), ...
                    keys(groupOf == iGroup));

                if isscalar(names)
                    notes(iGroup) = names + " has no fixed range and is auto-stretched, ";
                else
                    notes(iGroup) = join(names, " and ") ...
                        + " have no fixed range and are auto-stretched, ";
                end
            end

            note = join(notes + groups, "; ");
        end

        function updateContrastControls(obj)
            % Show the percentiles of the channel the fields act on
            % (CONTRASTCHANNEL), or for all channels those of the first, and
            % grey them while that channel has a fixed range. With several
            % channels the label before them says which one that is.
            % They still hold the percentiles, ready for a return to Auto, but
            % a field that could be typed into while changing nothing would be
            % the one place on the panel that lied about the picture. The
            % Display menu's percentile item follows them, through the Enable
            % state SYNCDISPLAYMENU mirrors.

            if isempty(obj.LowPercentileField) || ~isvalid(obj.LowPercentileField)
                return
            end

            [key, channels] = obj.contrastChannel();
            S = obj.contrastSettings();
            where = "";

            if ~isempty(channels)
                if key == "all"
                    S = HistologyImageBrowser.channelSettings(S, channels(1).Key);
                else
                    S = HistologyImageBrowser.channelSettings(S, key);
                end
            end

            whose = "";

            if numel(obj.listedChannels()) > 1
                whose = "All";

                if key ~= "all"
                    where = " in " + HistologyImageBrowser.channelKeyName(key);
                    whose = replace(HistologyImageBrowser.channelKeyName(key), "channel", "Ch");
                end
            end

            obj.PercentileLabel.Text = whose;

            state = matlab.lang.OnOffSwitchState(S.Mode ~= "fixed");
            obj.LowPercentileField.Value = S.Percentiles(1);
            obj.HighPercentileField.Value = S.Percentiles(2);
            obj.LowPercentileField.Enable = state;
            obj.HighPercentileField.Enable = state;
            obj.LowPercentileField.Tooltip = "Percentile drawn as black" + where + ". " + ...
                "Not in use while Contrast... holds a fixed range.";
            obj.HighPercentileField.Tooltip = "Percentile drawn as white" + where + ". " + ...
                "Not in use while Contrast... holds a fixed range.";

            if isempty(obj.ContrastButton) || ~isvalid(obj.ContrastButton)
                return
            end

            obj.ContrastButton.Tooltip = "Black and white points, gamma, and how " + ...
                "composites are stretched, in a window that stays on top. Now: " + ...
                obj.describeContrast() + "." + obj.shortcutHint("adjustContrast");

            % The toolbar's Contrast tool carries the same tooltip, and not
            % every caller syncs the Display menu, which would bring it along.
            obj.syncToolbar();
        end

        function pages = displayPages(obj, imagePath)
            % Pages of one file a section draws: the channel chosen, every
            % page when they are side by side, or for the merge every page up
            % to MAXMERGEDCHANNELS.
            % The tiles draw them, and the pooled contrast and the Adjust
            % Contrast window's histogram measure them, so all three take the
            % same pages from the same file.

            channel = obj.ChannelDropDown.Value;

            if isnumeric(channel)
                pages = double(channel);
                return
            end

            pages = 1:HistologyImageBrowser.countPages(imagePath);

            if ~obj.channelsSplit()
                pages = pages(1:min(end, HistologyImageBrowser.MaxMergedChannels));
            end
        end

        function tf = channelsSplit(obj)
            % True when each section's channels are drawn side by side, a tile
            % to a channel, rather than one tile to a section.
            tf = isequal(obj.ChannelDropDown.Value, "split");
        end

        function pages = listedChannels(obj)
            % Channels the Channel list offers one at a time.
            data = obj.ChannelDropDown.ItemsData;
            pages = [data{cellfun(@isnumeric, data)}];
        end

        function fitImageTiles(obj)
            % Fit the side by side channels to the panel as it is now. Runs
            % after they are drawn and whenever the panel changes size.

            if ~isvalid(obj) || isempty(obj.ImageLayout) || ~isvalid(obj.ImageLayout)
                return
            end

            HistologyImageBrowser.fitChannelBlocks(obj.ImageLayout, ...
                obj.ImagePanel.InnerPosition(3:4));
        end

        function pages = channelChoices(obj)
            % Channels the arrows step through: those the Channel list offers
            % that the drawn files really have. The list is made when the
            % selection moves, so after a change of rendition it can name
            % pages the new files lack.

            pages = obj.listedChannels();
            stems = obj.drawnStems();
            nPages = 1;

            for iStem = 1:numel(stems)
                imagePath = obj.resolveImagePath(obj.rowForStem(stems(iStem)));

                % A raw .czi is not counted, because opening one is slow; the
                % list is taken at its word for it.
                if endsWith(lower(imagePath), ".czi")
                    return
                end

                nPages = max(nPages, HistologyImageBrowser.countPages(imagePath));
            end

            pages = pages(pages <= nPages);
        end

        function onStepChannel(obj, step)
            % Show the next or the previous channel in the same tiles, at the
            % same zoom, wrapping at the ends. The merge is not one of the
            % stops, so two channels alternate; stepping from it, or from the
            % side by side view, starts at the first channel or the last.

            pages = obj.channelChoices();

            if numel(pages) < 2
                obj.setStatus("There is only one channel to show here.");
                return
            end

            at = [];

            if isnumeric(obj.ChannelDropDown.Value)
                at = find(pages == obj.ChannelDropDown.Value, 1);
            end

            if ~isempty(at)
                next = pages(mod(at - 1 + step, numel(pages)) + 1);
            elseif step > 0
                next = pages(1);
            else
                next = pages(end);
            end

            obj.chooseFromMenu(obj.ChannelDropDown, next);
            obj.setStatus("Showing %s.", obj.channelLabel(next));
        end

        function onToggleChannelSplit(obj)
            % Put every channel side by side, or go back to the one shown
            % before that.

            control = obj.ChannelDropDown;

            if obj.channelsSplit()
                offered = any(cellfun(@(v) isequal(v, obj.SingleChannel), control.ItemsData));

                if offered
                    obj.chooseFromMenu(control, obj.SingleChannel);
                else
                    obj.chooseFromMenu(control, control.ItemsData{1});
                end

                return
            end

            if numel(obj.channelChoices()) < 2 || numel(control.ItemsData) < 2
                obj.setStatus("There is only one channel to show here.");
                return
            end

            obj.chooseFromMenu(control, "split");
        end

        function channels = tileChannels(obj, imagePath, settings)
            % The channels one tile is drawn from, each with the key its
            % fixed range is kept under: the page chosen, or every page of the
            % merge, and for an RGB page its three colors when they are
            % stretched separately, or the page as one when they are kept in
            % balance. The Adjust Contrast window draws a histogram for each
            % and lets each be given a range of its own; SETCONTRAST takes
            % them as "all channels".
            %
            % Returns a struct array with fields Key (CHANNELKEYS), Name (as
            % the Channel dropdown names it), Color (to draw its histogram
            % in), Page, and Plane: the color of an RGB page, or 0 for the
            % whole page.

            arguments
                obj
                imagePath (1,1) string
                settings (1,1) struct = obj.contrastSettings()
            end

            channels = struct(Key = {}, Name = {}, Color = {}, Page = {}, Plane = {});

            if imagePath == ""
                return
            end

            % Several pages are told apart by color, whether they are merged
            % in one tile or side by side. One on its own is in color when it
            % is drawn in a solid one, and gray under a map of many colors.
            several = ~isnumeric(obj.ChannelDropDown.Value);
            gray = [0.30 0.30 0.30];
            colors = [0.85 0.10 0.10; 0.10 0.60 0.10; 0.10 0.25 0.90];
            names = ["Red", "Green", "Blue"];

            for page = obj.displayPages(imagePath)
                raw = obj.loadDisplayImage(imagePath, page);

                if isempty(raw)
                    continue
                end

                nPlanes = size(raw, 3);
                keys = HistologyImageBrowser.channelKeys(page, nPlanes, settings.Rgb);

                if nPlanes == 3 && settings.Rgb == "separate"
                    for iPlane = 1:3
                        channels(end + 1) = struct(Key = keys(iPlane), Name = names(iPlane), ...
                            Color = colors(iPlane, :), Page = page, Plane = iPlane); %#ok<AGROW>
                    end
                elseif nPlanes == 3
                    channels(end + 1) = struct(Key = keys, Name = "RGB, colors together", ...
                        Color = gray, Page = page, Plane = 0); %#ok<AGROW>
                elseif several || HistologyImageBrowser.isSolidColor(obj.pageColormap(page))
                    channels(end + 1) = struct(Key = keys, Name = obj.channelLabel(page), ...
                        Color = obj.channelPlotColors(page), Page = page, Plane = 0); %#ok<AGROW>
                else
                    channels(end + 1) = struct(Key = keys, Name = obj.channelLabel(page), ...
                        Color = gray, Page = page, Plane = 0); %#ok<AGROW>
                end

                % TILEPIXELS draws an RGB page as it is and stops there: a
                % file that is already in color has nothing left to merge.
                if nPlanes == 3
                    break
                end
            end
        end

        function channels = markedChannels(obj, settings)
            % TILECHANNELS of the marked tile, the one the ROI controls and
            % the Adjust Contrast window's histogram are on, or none.

            arguments
                obj
                settings (1,1) struct = obj.contrastSettings()
            end

            imagePath = "";
            row = obj.rowForStem(obj.activeRoiStem());

            if height(row) == 1
                imagePath = obj.resolveImagePath(row);
            end

            channels = obj.tileChannels(imagePath, settings);
        end

        function label = channelLabel(obj, page)
            % What the Channel dropdown calls one page, which names the
            % channel after its stain when the stain label splits into one
            % name per page: "Ch 2 (PV)" rather than "Channel 2".

            label = sprintf("Channel %d", page);

            items = string(obj.ChannelDropDown.Items);
            data = obj.ChannelDropDown.ItemsData;

            if ~iscell(data)
                return
            end

            for iItem = 1:min(numel(data), numel(items))
                if isequal(data{iItem}, page)
                    label = items(iItem);
                    return
                end
            end
        end

        function closeContrastWindow(obj)
            % Close the Adjust Contrast window, and let go of what it held.
            % Also what the window's own close button and the browser's
            % closing both come to, so the window never outlives the browser
            % it adjusts.

            ui = obj.ContrastUi;

            if isfield(ui, "Listener") && ~isempty(ui.Listener) && isvalid(ui.Listener)
                delete(ui.Listener);
            end

            if ~isempty(obj.ContrastWindow) && isvalid(obj.ContrastWindow)
                delete(obj.ContrastWindow);
            end

            obj.ContrastWindow = [];
            obj.ContrastUi = struct();
        end

        function onImageBackgroundChanged(obj)
            % Take a background preset, or open the picker for any other color.
            code = string(obj.BackgroundDropDown.Value);

            if code == HistologyImageBrowser.PickBackgroundCode
                obj.pickImageBackground();
                return
            end

            % The entry naming the custom color already in use is there to be
            % read rather than chosen, and selecting it changes nothing.
            if code == HistologyImageBrowser.CustomBackgroundCode
                return
            end

            obj.setImageBackground(HistologyImageBrowser.backgroundColor(code));
        end

        function pickImageBackground(obj)
            % Choose any background color from the system color picker.
            % Cancelling leaves the current color alone, so the dropdown is put
            % back to what it said before the picker opened.

            try
                picked = uisetcolor(obj.ImageBackground, "Image Panel Background");
            catch ME
                obj.setError("Color picker failed: %s", ME.message);
                obj.syncBackgroundControls();
                return
            end

            if ~isnumeric(picked) || numel(picked) ~= 3
                obj.syncBackgroundControls();
                return
            end

            obj.setImageBackground(picked);
        end

        function setImageBackground(obj, color)
            % Apply a new background color and remember it for next time.
            obj.ImageBackground = min(max(double(color(:)'), 0), 1);
            obj.applyImageBackground();

            % Tiles carry the color themselves, and the text drawn on a blank
            % tile is picked to stay legible against it, so the redraw is what
            % actually makes a dark background readable.
            obj.onDisplayOptionChanged();
        end

        function applyImageBackground(obj)
            % Push the chosen color onto the panel and every tile already drawn.

            if isempty(obj.ImagePanel) || ~isvalid(obj.ImagePanel)
                return
            end

            obj.ImagePanel.BackgroundColor = obj.ImageBackground;

            % The panel title sits on that same color, so it has to move with
            % it or it disappears into a dark background.
            obj.ImagePanel.ForegroundColor = obj.tileTextColor();

            obj.syncBackgroundControls();

            if isempty(obj.ImageLayout) || ~isvalid(obj.ImageLayout)
                return
            end

            tiles = findobj(obj.ImageLayout, "Type", "axes");

            for iTile = 1:numel(tiles)
                tiles(iTile).Color = obj.ImageBackground;
            end
        end

        function onToggleDataColumn(obj)
            % Flip the lookup and catalog column in or out of view.
            obj.DataColumnHidden = ~obj.DataColumnHidden;
            obj.applyPanelVisibility();
            obj.reportPanelVisibility("Data column", obj.DataColumnHidden, "toggleDataColumn");
        end

        function onToggleDisplayRow(obj)
            % Flip the display and overlay controls above the tiles in or out
            % of view.
            obj.DisplayRowHidden = ~obj.DisplayRowHidden;
            obj.applyPanelVisibility();
            obj.reportPanelVisibility("Display row", obj.DisplayRowHidden, "toggleDisplayRow");
        end

        function onToggleAllPanels(obj)
            % Give the image tiles the whole window, or put everything back.
            % Anything still on screen means the next press hides, so one key
            % always clears the window whatever was hidden piecemeal before it.
            hide = ~obj.DataColumnHidden || ~obj.DisplayRowHidden;

            obj.DataColumnHidden = hide;
            obj.DisplayRowHidden = hide;
            obj.applyPanelVisibility();
            obj.reportPanelVisibility("Data column and display row", hide, "toggleAllPanels");
        end

        function reportPanelVisibility(obj, name, hidden, action)
            % Say what a toggle just did, and name the key that undoes it.
            % The panels are off screen exactly when this matters, so the
            % status bar is the only place left to say it.

            if ~hidden
                obj.setStatus("%s shown.", name);
                return
            end

            key = strtrim(erase(HistologyImageBrowser.shortcutHint(action), ["(", ")"]));

            if key == ""
                obj.setStatus("%s hidden. The View menu brings it back.", name);
            else
                obj.setStatus("%s hidden. %s, or the View menu, brings it back.", name, key);
            end
        end

        function applyPanelVisibility(obj)
            % Collapse the browse column and the display row to nothing, or
            % give them their room back. Only the grid tracks change size; the
            % panels and every control in them stay built, so hiding them costs
            % nothing to undo and loses no filter, selection, or setting.

            if obj.DataColumnHidden
                obj.ContentGrid.ColumnWidth = {0, "1x"};
                obj.ContentGrid.ColumnSpacing = 0;
            else
                obj.ContentGrid.ColumnWidth = {obj.BrowseColumnWidth, "1x"};
                obj.ContentGrid.ColumnSpacing = 8;
            end

            if obj.DisplayRowHidden
                obj.ViewColumnGrid.RowHeight = {0, "1x"};
                obj.ViewColumnGrid.RowSpacing = 0;
            else
                obj.ViewColumnGrid.RowHeight = {"fit", "1x"};
                obj.ViewColumnGrid.RowSpacing = 6;
            end

            % A check reads as "this is on screen now", so the marks follow
            % what is shown rather than what is hidden.
            obj.DataColumnMenu.Checked = matlab.lang.OnOffSwitchState(~obj.DataColumnHidden);
            obj.DisplayRowMenu.Checked = matlab.lang.OnOffSwitchState(~obj.DisplayRowHidden);
            obj.AllPanelsMenu.Checked = matlab.lang.OnOffSwitchState( ...
                ~obj.DataColumnHidden && ~obj.DisplayRowHidden);

            % The toolbar's two panel switches say the same.
            obj.syncToolbar();
        end

        function noteTextEntry(obj, field)
            % Record that the caret was put in FIELD without a click, so
            % KEYTARGETISTEXTENTRY answers for it as it does after one. The
            % next click anywhere moves CurrentObject on by itself.

            try
                obj.Fig.CurrentObject = field;
            catch
            end
        end

        function tf = keyTargetIsTextEntry(obj)
            % True when the last thing clicked was somewhere text is typed.
            %
            % A uifigure hands every key press to WINDOWKEYPRESSFCN even while
            % an edit field has the caret, so the few shortcuts whose keys mean
            % something inside a field -- Ctrl+A, Ctrl+Z, Ctrl+Home, Ctrl+End --
            % have to know when to stand aside. CurrentObject is what a click
            % last landed on, which is how focus gets into a field in the first
            % place; it does not follow Tab, so it is used only to decline keys
            % the field wants, never to enable anything.

            tf = false;

            try
                target = obj.Fig.CurrentObject;
            catch
                return
            end

            if isempty(target) || ~isvalid(target)
                return
            end

            textEntry = ["matlab.ui.control.EditField", ...
                "matlab.ui.control.NumericEditField", ...
                "matlab.ui.control.TextArea", ...
                "matlab.ui.control.Spinner"];

            tf = ismember(string(class(target)), textEntry);

            if tf
                return
            end

            % A dropdown accepts typing only when it is editable, and the
            % catalog table is read only, so neither is listed outright.
            if isa(target, "matlab.ui.control.DropDown")
                tf = strcmp(string(target.Editable), "on");
            end
        end

        function syncBackgroundControls(obj)
            % Rebuild the background list around the color now in use, and fill
            % the dropdown with that color so it doubles as the swatch.

            if isempty(obj.BackgroundDropDown) || ~isvalid(obj.BackgroundDropDown)
                return
            end

            [names, codes, value] = obj.backgroundItems();

            % Items, ItemsData, and Value are set together because the list
            % length changes as a custom color comes and goes, and each of the
            % three on its own would disagree with the other two.
            set(obj.BackgroundDropDown, ...
                Items = names, ...
                ItemsData = num2cell(codes), ...
                Value = value);

            obj.BackgroundDropDown.BackgroundColor = obj.ImageBackground;
            obj.BackgroundDropDown.FontColor = obj.tileTextColor();

            % The menu carries the same list, and it is this function rather
            % than a value change that grows and shrinks the custom entry.
            obj.syncDisplayMenu();
        end

        function [names, codes, value] = backgroundItems(obj)
            % Build the background list: the presets, the custom color in use
            % when there is one, and the entry that opens the picker.
            %
            % The picker entry has to stay separate from the color it produced,
            % because a dropdown reports nothing when the value it already
            % holds is chosen again -- with one shared entry, a custom color
            % could never be adjusted a second time.

            names = HistologyImageBrowser.BackgroundNames;
            codes = HistologyImageBrowser.BackgroundCodes;

            value = HistologyImageBrowser.backgroundCode(obj.ImageBackground);

            if value == HistologyImageBrowser.CustomBackgroundCode
                names(end + 1) = sprintf("Custom  %.2f %.2f %.2f", obj.ImageBackground);
                codes(end + 1) = HistologyImageBrowser.CustomBackgroundCode;
            end

            names(end + 1) = "Choose color...";
            codes(end + 1) = HistologyImageBrowser.PickBackgroundCode;
        end

        function color = tileTextColor(obj)
            % Text color that stays legible on the current background.
            if HistologyImageBrowser.isDarkColor(obj.ImageBackground)
                color = [0.93 0.93 0.93];
            else
                color = [0.15 0.15 0.15];
            end
        end

        function color = tileAlertColor(obj)
            % Color for "could not read this" text on the current background.
            if HistologyImageBrowser.isDarkColor(obj.ImageBackground)
                color = [1.00 0.55 0.55];
            else
                color = [0.60 0.20 0.20];
            end
        end

        function stains = selectedStains(obj)
            % Distinct stains among the selected sections, ignoring blanks.
            stains = strings(0, 1);

            rows = obj.selectedRows();

            if isempty(rows) || height(rows) == 0
                return
            end

            stains = unique(strtrim(string(rows.Stain)));
            stains = stains(stains ~= "");
        end

        function names = stainColormap(obj, stain)
            % Colormaps last chosen for one stain's channels, or empty when it
            % has none.
            names = strings(1, 0);

            index = find(obj.ColormapStains == string(stain), 1);

            if isempty(index)
                return
            end

            names = split(obj.ColormapChoices(index), ",")';
        end

        function rememberStainColormap(obj)
            % Tie the channels' colormaps now to the stain they are showing.
            % Only a single stain selection settles which stain a colormap
            % belongs to, so a mixed selection records nothing rather than
            % overwriting the choice made for every stain it holds.

            stains = obj.selectedStains();

            if numel(stains) ~= 1
                return
            end

            name = join(obj.Colormaps, ",");
            index = find(obj.ColormapStains == stains, 1);

            if isempty(index)
                obj.ColormapStains(end + 1, 1) = stains;
                obj.ColormapChoices(end + 1, 1) = name;
                return
            end

            obj.ColormapChoices(index) = name;
        end

        function applyStainColormap(obj)
            % Show each channel in the colormap this stain last had there.
            % A mixed selection is left alone for the same reason it records
            % nothing: no one stain owns what is on screen.

            stains = obj.selectedStains();

            if numel(stains) ~= 1
                return
            end

            names = obj.stainColormap(stains);

            if isempty(names) || ~all(HistologyImageBrowser.isColormap(names))
                return
            end

            obj.Colormaps = names;
            obj.syncColormapControls();

            % Set behind the lists' back, so nothing else will tell the menus
            % that the checked colormaps moved.
            obj.syncDisplayMenu();
        end

        function rememberStainContrast(obj)
            % Tie the contrast now in force to the stain it is showing.
            % The same rule as the colormap: only a selection of one stain
            % settles whose contrast it is, so a mixed one records nothing
            % rather than overwriting what was set for each of its stains.

            stains = obj.selectedStains();

            if numel(stains) ~= 1
                return
            end

            text = HistologyImageBrowser.encodeContrast(obj.contrastSettings());
            index = find(obj.ContrastStains == stains, 1);

            if isempty(index)
                obj.ContrastStains(end + 1, 1) = stains;
                obj.ContrastStainSettings(end + 1, 1) = text;
                return
            end

            obj.ContrastStainSettings(index) = text;
        end

        function applyStainContrast(obj)
            % Bring back the contrast this stain was last shown with.
            % A stain with none remembered keeps the contrast on screen, and a
            % mixed selection is left alone, as the colormap is. Nothing is
            % drawn here; the caller draws the tiles once, after.

            stains = obj.selectedStains();

            if numel(stains) ~= 1
                return
            end

            index = find(obj.ContrastStains == stains, 1);

            if isempty(index)
                return
            end

            S = HistologyImageBrowser.decodeContrast(obj.ContrastStainSettings(index), ...
                obj.contrastSettings());
            obj.useContrastSettings(S);
        end

        function text = contrastStainNote(obj)
            % Say whose contrast this is, for the foot of the Adjust Contrast
            % window, so a setting that comes back on its own when a stain is
            % selected is never a surprise.

            stains = obj.selectedStains();
            rows = obj.selectedRows();

            if isscalar(stains)
                text = "Remembered for " + stains + " and brought back when it is selected.";
            elseif isempty(rows) || height(rows) == 0
                text = "Contrast is remembered for each stain.";
            elseif isempty(stains)
                text = "Not remembered for a stain: these sections have none.";
            else
                text = sprintf("Not remembered for a stain: these sections are of %d stains.", ...
                    numel(stains));
            end

            % The window's Method can say Fixed range for a channel that has
            % none, so that one is named here.
            note = obj.autoStretchNote(obj.contrastSettings());

            if note ~= ""
                text = upper(extractBefore(note, 2)) + extractAfter(note, 1) + ". " + text;
            end
        end

        function onLayoutOptionChanged(obj)
            % Rearrange the view after the profile placement or size changes.
            obj.savePreferences();
            obj.applyViewLayout();

            % APPLYVIEWLAYOUT decides whether the profile size still applies,
            % so the menu is told after it has run rather than before.
            obj.syncDisplayMenu();

            % Tiles are not drawn while the image panel is hidden, so coming
            % back to a layout that shows them needs a full redraw.
            if obj.showImages()
                if isempty(obj.ImageLayout) || ~isvalid(obj.ImageLayout)
                    obj.renderSelection();
                    return
                end
            elseif ~isempty(obj.ImageLayout) && isvalid(obj.ImageLayout)
                % A layout that hides the tiles drops them rather than parking
                % them in a panel nobody can see. Each tile holds a decoded
                % page, so leaving them there made "Profiles only" go on
                % costing the memory of the view it had stopped showing until
                % the selection happened to move.
                delete(obj.ImageLayout);
            end

            obj.renderProfilePlot();
        end

        function code = profileLayout(obj)
            % Return the active layout code, falling back before the UI exists.
            code = "bottom";

            if ~isempty(obj.ProfileLayoutDropDown) && isvalid(obj.ProfileLayoutDropDown)
                code = string(obj.ProfileLayoutDropDown.Value);
            end
        end

        function tf = showProfile(obj)
            % True when the current layout gives the profile plot room.
            tf = obj.profileLayout() ~= "hidden";
        end

        function tf = showImages(obj)
            % True when the current layout gives the image tiles room.
            tf = obj.profileLayout() ~= "only";
        end

        function share = profileShare(obj)
            % Fraction of a split view the profile plot takes, from Size %.
            % Kept off both edges so neither half of the split collapses.
            % APPLYVIEWLAYOUT and ONOPENINFIGURE both split by it, so the
            % figure opens in the proportions the browser shows.
            share = 1 / 3;

            if isempty(obj.ProfileSizeField) || ~isvalid(obj.ProfileSizeField)
                return
            end

            value = obj.ProfileSizeField.Value;

            if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value)
                return
            end

            share = min(max(value / 100, 0.05), 0.95);
        end

        function onSurfaceOverlayChanged(obj)
            % Redraw after the brain surface switch, which is the one overlay
            % option drawn in two places.
            %
            % Every other overlay is a graphic on a tile, so ONDISPLAY-
            % OPTIONCHANGED's cheap path -- REFRESHOVERLAYS, which replaces the
            % tagged objects on each tile and leaves the pictures standing --
            % is the whole redraw they need. The surface marks are also ruled
            % across the profile plot, and nothing REFRESHOVERLAYS does reaches
            % that, so the plot is redrawn here as well.
            %
            % Here rather than inside REFRESHOVERLAYS, because that runs for
            % every overlay switch and the other four have nothing to say about
            % the plot: redrawing it there would make a sampling band toggle
            % reread every selected section's profile to change nothing.

            obj.onDisplayOptionChanged();

            if ~obj.showProfile()
                return
            end

            % A change of settings large enough to have gone down
            % ONDISPLAYOPTIONCHANGED's expensive path has already redrawn the
            % plot, and this redraws it a second time. That costs one wasted
            % redraw in a case a click on this checkbox cannot produce, and the
            % alternative is a second copy of the render-key comparison here to
            % detect it.
            obj.renderProfilePlot();
        end

        function onProfileOptionChanged(obj)
            % Redraw the profile plot after a normalization or channel choice.
            %
            % Only the profile plot. Neither choice touches a pixel of a tile:
            % one rescales the numbers on the way to the axes and the other
            % picks which channels' numbers they are. So this does not
            % go through ONDISPLAYOPTIONCHANGED, whose work is to decide
            % whether the images have to be read and stretched again: there is
            % no setting here it could answer that question "yes" for.

            obj.savePreferences();
            obj.updateProfileControls();
            obj.syncDisplayMenu();

            if ~obj.showProfile()
                return
            end

            obj.renderProfilePlot();
        end

        function code = profileNorm(obj)
            % Active intensity normalization code.
            code = obj.profileOption(obj.ProfileNormDropDown, "none");
        end

        function code = profileScope(obj)
            % Active code for what a normalization is measured over.
            code = obj.profileOption(obj.ProfileScopeDropDown, "each");
        end

        function code = profileDistance(obj)
            % Active distance normalization code.
            code = obj.profileOption(obj.ProfileDistanceDropDown, "none");
        end

        function code = profileChannels(obj)
            % Active code for which channels the profile plot shows.
            code = obj.profileOption(obj.ProfileChannelsDropDown, "overlay");
        end

        function code = profileOption(~, control, fallback)
            % Read one profile dropdown's stored code, falling back to the
            % setting that changes nothing when the control is not there yet.
            % PROFILELAYOUT guards itself the same way and for the same
            % reason: the view is laid out while the window is still being
            % built, and a plot drawn then must not depend on the order the
            % panels happen to be created in.

            code = fallback;

            if ~isempty(control) && isvalid(control)
                code = string(control.Value);
            end
        end

        function tf = isEditingRow(obj, row)
            % True when this catalog row is the one being edited.
            tf = obj.RoiEditStem ~= "" && height(row) == 1 ...
                && string(row.Stem) == obj.RoiEditStem;
        end

        function tf = isEditedStemSelected(obj)
            % True when the section being edited is still selected.
            %
            % ISEDITINGROW answers for one row, which is the question a tile
            % asks. A selection holding several rows needs this weaker one, or
            % adding a second section to the selection would end an edit whose
            % own tile is still on screen.

            tf = false;

            if obj.RoiEditStem == ""
                return
            end

            rows = obj.selectedRows();

            if height(rows) == 0
                return
            end

            tf = any(string(rows.Stem) == obj.RoiEditStem);
        end

        function tf = isEditingRoi(obj, row, key)
            % True when this row's named ROI is the one being edited.
            % Only one ROI of one section is ever open at a time, so this is
            % what tells the overlay which line on a tile carries the handles
            % and which are simply drawn.
            tf = obj.isEditingRow(row) && string(key) == obj.RoiEditKey;
        end

        function keys = roiKeysForRow(obj, row)
            % Every ROI one section holds, in the order they are offered.
            %
            % An ROI being added is included before anything of it exists on
            % disk, because until it is saved the edit session is the only
            % place it lives, and it still has to be drawn and named.

            keys = strings(0, 1);

            if height(row) ~= 1
                return
            end

            if ismember("RoiKeys", string(row.Properties.VariableNames))
                keys = string(row.RoiKeys{1});
                keys = keys(:);
            end

            if obj.RoiEditKey ~= "" && obj.isEditingRow(row) ...
                    && ~ismember(obj.RoiEditKey, keys)
                keys(end + 1, 1) = obj.RoiEditKey;
            end
        end

        function E = roiEntry(obj, row, key)
            % The two sidecars of one ROI, either of which may be absent.
            %
            % Returns
            %   E: Struct with fields key, name, roiPath, and valuesPath. The
            %      paths are "" when that file has not been written yet.

            E = struct( ...
                "key", string(key), ...
                "name", obj.roiName(key), ...
                "roiPath", "", ...
                "valuesPath", "");

            if height(row) ~= 1
                return
            end

            varNames = string(row.Properties.VariableNames);

            if ~all(ismember(["RoiKeys", "RoiPaths", "RoiValues"], varNames))
                return
            end

            index = find(string(row.RoiKeys{1}) == E.key, 1);

            if isempty(index)
                return
            end

            roiPaths = string(row.RoiPaths{1});
            valuesPaths = string(row.RoiValues{1});

            if index <= numel(roiPaths)
                E.roiPath = roiPaths(index);
            end

            if index <= numel(valuesPaths)
                E.valuesPath = valuesPaths(index);
            end
        end

        function key = activeRoiKey(obj, row)
            % Which ROI of a section the edit controls act on right now.
            %
            % The key last chosen wins when the section has it, so moving
            % between sections stays on one region. Otherwise the section's
            % first ROI is taken, and a section with no ROI at all answers "A"
            % so that drawing on it has somewhere to put the result.

            keys = obj.roiKeysForRow(row);

            if obj.ActiveRoiKey ~= "" && ismember(obj.ActiveRoiKey, keys)
                key = obj.ActiveRoiKey;
                return
            end

            if isempty(keys)
                key = "A";
                return
            end

            key = keys(1);
        end

        function name = roiName(obj, key)
            % What one ROI key is called on screen, which is the key itself
            % until somebody names it.

            name = string(key);

            index = find(obj.RoiNameKeys == name, 1);

            if isempty(index) || obj.RoiNameLabels(index) == ""
                return
            end

            name = obj.RoiNameLabels(index);
        end

        function setRoiName(obj, key, name)
            % Name one ROI key, or clear the name by passing "".
            % Clearing removes the pair outright rather than storing a blank,
            % so the naming dialog and the saved preference hold only names
            % somebody actually chose.

            key = strtrim(string(key));
            name = strtrim(string(name));

            if key == ""
                return
            end

            index = find(obj.RoiNameKeys == key, 1);

            if name == "" || name == key
                if ~isempty(index)
                    obj.RoiNameKeys(index) = [];
                    obj.RoiNameLabels(index) = [];
                end

                return
            end

            if isempty(index)
                obj.RoiNameKeys(end + 1, 1) = key;
                obj.RoiNameLabels(end + 1, 1) = name;
                return
            end

            obj.RoiNameLabels(index) = name;
        end

        function text = describeRoiList(obj, row)
            % Name the ROIs one section holds, for the panel and the table.

            keys = obj.roiKeysForRow(row);

            if isempty(keys)
                text = "";
                return
            end

            names = arrayfun(@(k) obj.roiName(k), keys);
            text = join(names, ", ");
        end

        function text = roiListText(obj, rows)
            % DESCRIBEROILIST down a whole view, for the Sections table.
            %
            % CATALOGDISPLAYTABLE is static, so that APPLYFILTERS can build a
            % table for a view it has not adopted yet, and what an ROI key is
            % called is a setting of this browser rather than anything in the
            % catalog. This is where the two meet: the names are rendered here
            % and handed over already drawn.

            text = strings(height(rows), 1);

            for iRow = 1:height(rows)
                text(iRow) = obj.describeRoiList(rows(iRow, :));
            end
        end

        function pixelSize = roiEditPixelSize(obj)
            % Pixel size of the image the edited profile is measured from, or
            % would be: with no edit open it is the section the ROI buttons
            % act on. NaN when the image carries no calibration, in which case
            % distances are only ever reported in pixels.
            pixelSize = NaN;

            if obj.RoiEditStem ~= ""
                row = obj.editedRow();
            else
                row = obj.rowForStem(obj.activeRoiStem());
            end

            if height(row) ~= 1
                return
            end

            imagePath = obj.measureImagePath(row);

            if imagePath == ""
                return
            end

            % Reading the page sets this already; only an edit that has not
            % measured anything yet has to go back to the file header.
            if isfinite(obj.MeasurePixelSize) ...
                    && obj.MeasureKey == HistologyImageBrowser.measureKey(imagePath)
                pixelSize = obj.MeasurePixelSize;
                return
            end

            C = imagej_pixel_size(imagePath);

            if C.isCalibrated
                pixelSize = C.pixelSize;
            end
        end

        function text = describeRoiWidth(obj, width)
            % State a band width in pixels and, when the image is calibrated,
            % in microns as well. The macro's band is specified in microns and
            % this field is in pixels, so both are always shown together.
            text = sprintf("%g px", width);

            pixelSize = obj.roiEditPixelSize();

            if ~isfinite(pixelSize) || pixelSize <= 0
                return
            end

            % Spelled "um" rather than with the micron sign, which does not
            % survive every console and font this text is shown in.
            text = text + sprintf(" (%.0f um)", width * pixelSize);
        end

        function text = describeSurface(obj, R)
            % Say where the brain surface mark sits on a line, in the units
            % anyone reading the tile can check it in.
            %
            % Pixels because that is what the mark is stored in and what the
            % overlay is drawn in, microns beside them wherever the page is
            % calibrated, and a percentage of the line because that is the one
            % of the three that can be compared between two sections whose
            % lines are different lengths.
            %
            % Parameters
            %   R: Struct with x1, y1, x2, y2 and surface -- ROIFORROW's return
            %      or the ROI edit geometry, which carry the same fields.

            text = "not marked";

            if ~isfield(R, "surface") || ~isscalar(R.surface) || ~isfinite(R.surface)
                return
            end

            text = sprintf("at %.0f px", R.surface);

            pixelSize = obj.roiEditPixelSize();

            if isfinite(pixelSize) && pixelSize > 0
                % Spelled "um" rather than with the micron sign, which does not
                % survive every console and font this text is shown in.
                text = text + sprintf(" (%.0f um)", R.surface * pixelSize);
            end

            lineLength = hypot(double(R.x2) - double(R.x1), double(R.y2) - double(R.y1));

            if isfinite(lineLength) && lineLength > 0
                text = text + sprintf(", %.0f%% along the line", ...
                    100 * R.surface / lineLength);
            end
        end

        function row = editedRow(obj)
            % Return the row being edited, or an empty table when idle.
            % The catalog answers when the view no longer holds the section, so
            % an open edit can always be saved.
            row = obj.rowForStem(obj.RoiEditStem);

            if height(row) == 1 || obj.RoiEditStem == "" || height(obj.Catalog) == 0
                return
            end

            index = find(string(obj.Catalog.Stem) == obj.RoiEditStem, 1);

            if ~isempty(index)
                row = obj.Catalog(index, :);
            end
        end

        function row = rowForStem(obj, stem)
            % Row of the filtered view a section stem names, or an empty table.
            %
            % The view rather than the catalog, because a tile is only ever
            % drawn from a row that is in the view, and every other reader of
            % a row -- the overlay, the profile, the save -- looks there too.

            row = obj.View([], :);

            if stem == "" || height(obj.View) == 0
                return
            end

            index = find(string(obj.View.Stem) == stem, 1);

            if isempty(index)
                return
            end

            row = obj.View(index, :);
        end

        function ax = tileAxes(obj, stem)
            % Tile currently showing one section, or [] when it is not drawn.
            % With the channels side by side, it is the one of the section's
            % tiles that carries the ROI handles.

            ax = [];
            tiles = obj.sectionTiles(stem);

            if isempty(tiles)
                return
            end

            holds = arrayfun(@(tile) ...
                HistologyImageBrowser.tileStamp(tile, "Handles", false), tiles);
            index = find(holds, 1);

            if isempty(index)
                index = 1;
            end

            ax = tiles(index);
        end

        function tiles = sectionTiles(obj, stem)
            % Every tile showing one section, in channel order: one, or one
            % per channel when they are side by side.
            %
            % The stem DRAWIMAGETILE stamps on each axes is what picks the
            % right tiles out of several: FINDOBJ returns them newest first,
            % so their order says nothing about which section they show.

            tiles = gobjects(1, 0);

            if stem == "" || isempty(obj.ImagePanel) || ~isvalid(obj.ImagePanel)
                return
            end

            candidates = findobj(obj.ImagePanel, Type = "axes");
            candidates = flip(candidates(:)');

            if isempty(candidates)
                return
            end

            tiles = candidates(arrayfun( ...
                @(ax) HistologyImageBrowser.tileStem(ax) == stem, candidates));

            [~, order] = sort(arrayfun( ...
                @(ax) HistologyImageBrowser.tilePage(ax), tiles));
            tiles = tiles(order);
        end

        function page = handlePage(obj, pages)
            % Which of a section's side by side channels carries the ROI
            % handles: the one last clicked, or the first.

            page = pages(1);

            if any(pages == obj.RoiTargetPage)
                page = obj.RoiTargetPage;
            end
        end

        function stem = activeRoiStem(obj)
            % Section the ROI controls act on, or "" when none is selected.
            %
            % An edit already open owns the line whichever tile it sits on.
            % Otherwise the tile the user last clicked takes it, and failing
            % that the first drawn tile does. ONTOGGLEEDITROI, ONDRAWROI and
            % ONOPENFOLDER all ask here rather than each reaching for the first
            % selected row, which is what lets the tile say which section is
            % next before a button is pressed instead of the user finding out
            % by pressing one.
            %
            % The answer is always a section that is drawn, never merely one
            % that is selected: a stem beyond the Max tiles cap, or one left
            % over from a selection that has moved on, is ignored rather than
            % named. That makes ROITARGETSTEM self-healing, so nothing has to
            % remember to clear it.

            stem = obj.RoiEditStem;

            if stem ~= ""
                return
            end

            stems = obj.drawnStems();

            if isempty(stems)
                return
            end

            if obj.RoiTargetStem ~= "" && any(stems == obj.RoiTargetStem)
                stem = obj.RoiTargetStem;
                return
            end

            stem = stems(1);
        end

        function stems = drawnStems(obj)
            % Sections RENDERSELECTION would draw a tile for, in tile order.
            %
            % The selection truncated to the Max tiles cap, which is the same
            % arithmetic RENDERSELECTION and ONOPENINFIGURE do. Read off the
            % table rather than off the tiles themselves, so it answers the
            % same way in a layout that draws no tiles at all -- the ROI hint
            % has to name a section there too.

            stems = strings(0, 1);

            rows = obj.selectedRows();

            if isempty(rows) || height(rows) == 0
                return
            end

            nDrawn = min(height(rows), obj.maxTiles());

            stems = string(rows.Stem(1:nDrawn));
        end

        function n = maxTiles(obj)
            % Most tiles the view will draw at once, as a whole number.
            % One while the field is still being built, so a caller running
            % before the panel exists sees the cap it always had a floor of.

            n = 1;

            if isempty(obj.MaxTilesField) || ~isvalid(obj.MaxTilesField)
                return
            end

            n = max(1, round(obj.MaxTilesField.Value));
        end

        function onOpenFolder(obj)
            % Reveal the folder holding the image of the marked section.
            %
            % Through ACTIVEROISTEM rather than off the first selected row, so
            % a right-click on the sixth tile opens the sixth section's folder.
            % With nothing clicked the two are the same section anyway.

            row = obj.rowForStem(obj.activeRoiStem());

            if height(row) ~= 1
                obj.setWarning("Select a section first.");
                uialert(obj.Fig, "Select a section first.", "Nothing Selected");
                return
            end

            folder = row.Folder(1);

            if folder == "" || ~isfolder(folder)
                obj.setError("Folder is missing for this entry: %s", folder);
                uialert(obj.Fig, "No folder is available for this entry.", "Folder Missing");
                return
            end

            HistologyImageBrowser.openInFileBrowser(folder);
        end

        function onOpenRootFolder(obj)
            % Reveal the dataset's root folder, the one every section in the
            % catalog was scanned from. ONOPENFOLDER is the per-section version.

            folder = obj.RootPath;

            if folder == ""
                obj.setWarning("No root folder is set. Choose one under Dataset > Root Folder.");
                return
            end

            if ~isfolder(folder)
                obj.setError("The root folder could not be found: %s", folder);
                uialert(obj.Fig, "The root folder could not be found:" + newline + folder, ...
                    "Folder Missing");
                return
            end

            HistologyImageBrowser.openInFileBrowser(folder);
            obj.setStatus("Opened the root folder %s", folder);
        end

        function onOpenAtlasExplorer(obj)
            % Open the gerbil atlas explorer in the default browser.
            obj.openExternalLink(HistologyImageBrowser.AtlasExplorerURL, ...
                "the gerbil atlas explorer");
        end

        function opened = openExternalLink(obj, url, description)
            % Hand a URL to the default browser, reporting a refusal rather
            % than throwing.
            %
            % The system browser is asked for by name: the atlas explorer needs
            % a current engine, and nobody is signed in to GitHub inside
            % MATLAB's own browser. A release that will not honor "-browser"
            % falls back to whatever it will open rather than opening nothing.

            opened = true;

            try
                web(url, "-browser");
                return
            catch ME
                reason = ME.message;
            end

            try
                web(url);
            catch
                opened = false;
                obj.setError("Could not open %s: %s", description, reason);
                uialert(obj.Fig, ...
                    "Could not open a browser for:" + newline + url, ...
                    "Browser Failed");
            end
        end

        function setStatus(obj, varargin)
            % Report ordinary progress on the status bar.
            obj.pushStatus("info", varargin{:});
        end

        function setBusy(obj, varargin)
            % Report work that is under way and has not finished yet.
            obj.pushStatus("busy", varargin{:});
        end

        function setSuccess(obj, varargin)
            % Report work that finished cleanly.
            obj.pushStatus("success", varargin{:});
        end

        function setWarning(obj, varargin)
            % Report something the user should notice but that did not stop the work.
            obj.pushStatus("warning", varargin{:});
        end

        function setError(obj, varargin)
            % Report work that failed.
            obj.pushStatus("error", varargin{:});
        end

        function pushStatus(obj, level, varargin)
            % Write one message to the status bar and flush it to the screen.
            % Dialogs come and go, so the bar keeps the last few messages in its
            % tooltip and holds the most recent one until something replaces it.

            if isempty(obj.StatusLabel) || ~isvalid(obj.StatusLabel)
                return
            end

            % A lone argument is taken verbatim, so a message holding a file
            % path with a backslash or a percent sign survives intact.
            if numel(varargin) == 1
                message = string(varargin{1});
            else
                message = string(sprintf(varargin{:}));
            end

            style = HistologyImageBrowser.statusStyle(level);
            obj.StatusLevel = style.level;

            obj.StatusLabel.Text = message;
            obj.StatusLabel.FontColor = style.text;
            obj.StatusLabel.FontWeight = style.weight;

            if ~isempty(obj.StatusLamp) && isvalid(obj.StatusLamp)
                obj.StatusLamp.Text = style.glyph;
                obj.StatusLamp.FontColor = style.lamp;
            end

            if ~isempty(obj.StatusBar) && isvalid(obj.StatusBar)
                obj.StatusBar.BackgroundColor = style.background;
            end

            stamp = string(datetime("now", Format = "HH:mm:ss"));

            if ~isempty(obj.StatusDetail) && isvalid(obj.StatusDetail)
                obj.StatusDetail.Text = stamp;
            end

            obj.StatusHistory(end + 1, 1) = stamp + "  " + upper(style.level) + "  " + message;

            if numel(obj.StatusHistory) > obj.MaxStatusHistory
                obj.StatusHistory = obj.StatusHistory(end - obj.MaxStatusHistory + 1:end);
            end

            % Newest first, so the tooltip opens on what just happened.
            obj.StatusLabel.Tooltip = join(flipud(obj.StatusHistory), newline);

            % A busy message is usually followed immediately by more work, so it
            % may be coalesced; anything the user has to act on is flushed.
            if style.level == "busy" || style.level == "info"
                drawnow limitrate
            else
                drawnow
            end
        end
    end

    methods (Static)
        summary = missingMetadata(row)  % Name the annotations a section lacks.

        bindings = keyBindings()        % Every keyboard shortcut, in one table.

        style = roiStateStyle(state, tileColor)  % Aesthetics for one ROI save state.

        function key = measureKey(imagePath)
            % Name one state of an image file: its path, size and time of
            % change. A projection exported again under the same name is a
            % different image, so the path alone does not say which pixels a
            % cached page holds.

            arguments
                imagePath (1,1) string
            end

            key = imagePath;
            info = dir(imagePath);

            if isscalar(info)
                key = key + "|" + sprintf("%d|%.10f", info.bytes, info.datenum);
            end
        end

        function [level, text] = issueOutcome(kind, fitsLink, copied, savedPath)
            % What to say once the issue form has been opened.
            %
            % Parameters
            %   kind: "bug" or "feature".
            %   fitsLink: True when the link carried the report to the form.
            %   copied: True when the report reached the clipboard.
            %   savedPath: File the report was written to, or "" when none was.

            level = "warning";

            if ~fitsLink
                text = "The report is too long for a link";

                if copied
                    text = text + ", so paste it from the clipboard into the issue.";
                elseif savedPath ~= ""
                    text = text + " and could not be copied. It was saved to " ...
                        + savedPath + "; copy it from there into the issue.";
                else
                    text = text + " and could be neither copied nor saved, so describe " ...
                        + "the problem in the issue by hand.";
                end

                return
            end

            level = "success";
            text = "Opened a new " + kind + " issue.";

            if copied
                text = text + " A copy of the report is on your clipboard.";
            end
        end

        function openInFileBrowser(folder)
            % Show a folder in the platform's file browser. Shared by Open
            % Folder (one section's folder) and Open Root (the dataset's).
            if ispc
                winopen(folder);
            elseif ismac
                system("open """ + folder + """ &");
            else
                system("xdg-open """ + folder + """ &");
            end
        end

        function point = surfacePoint(R)
            % Image coordinates of the brain surface mark on a line ROI, or []
            % when the line carries no mark.
            %
            % The mark is stored as a distance from the line's start rather
            % than as a point, because that is what survives the far end of the
            % line being dragged. Everything that draws it -- the tick on the
            % tile, the draggable handle, the exported columns -- turns it back
            % into a point here rather than each doing the arithmetic itself.
            %
            % Parameters
            %   R: Struct with x1, y1, x2, y2 and surface, as ROIFORROW and the
            %      ROI edit geometry both carry.

            point = [];

            if ~isfield(R, "surface") || ~isscalar(R.surface) || ~isfinite(R.surface)
                return
            end

            delta = [double(R.x2) - double(R.x1), double(R.y2) - double(R.y1)];
            lineLength = hypot(delta(1), delta(2));

            if ~isfinite(lineLength) || lineLength <= 0
                return
            end

            % Clamped rather than refused, so a mark left over from a longer
            % line lands on the end of the shorter one instead of floating off
            % past it. The stroke says the line is unsaved either way.
            offset = min(max(double(R.surface), 0), lineLength);

            point = [double(R.x1), double(R.y1)] + offset * delta / lineLength;
        end

        function offset = projectOntoLine(R, point)
            % Distance from a line's start to the foot of a point's
            % perpendicular, clamped to the line. This is what turns a click or
            % a drag anywhere near the line into a surface offset, so the mark
            % can never end up somewhere the profile was not measured.
            %
            % Returns NaN for a line with no length, which has no offsets.

            offset = NaN;

            delta = [double(R.x2) - double(R.x1), double(R.y2) - double(R.y1)];
            lineLength = hypot(delta(1), delta(2));

            if ~isfinite(lineLength) || lineLength <= 0
                return
            end

            unit = delta / lineLength;
            fromStart = [double(point(1)) - double(R.x1), double(point(2)) - double(R.y1)];

            offset = min(max(dot(fromStart, unit), 0), lineLength);
        end

        [tf, message] = checkFilenamePattern(pattern)  % Judge a candidate pattern.

        pattern = tokenListPattern(delimiter, names)   % Compile a token list into one.

        T = filenamePatternPreview(names, pattern)     % What a pattern extracts, tabulated.

        [display, widths] = catalogDisplayTable(rows, columns, options)  % Table the Sections widget shows.

        idx = catalogSortOrder(display, heading, direction)     % Order one column sort gives.

        N = normalizeProfiles(profiles, options)  % Rescale profiles for plotting.

        names = channelNames(stain, nPages)       % What an image's channels are called.

        fitChannelBlocks(layout, area)            % Close the gaps between side by side channels.

        limits = contrastLimits(raw, settings, page)  % Black and white points for one page.

        img = applyContrast(raw, limits, gamma)   % Stretch a page through them.

        [S, ok] = decodeContrast(value, fallback)  % Contrast settings from their saved form.

        function tf = isContrastRange(range)
            % True for a black and white point that enclose something: two
            % finite numbers, the white above the black.
            tf = isnumeric(range) && numel(range) == 2 && all(isfinite(range)) ...
                && range(2) > range(1);
        end

        function keys = channelKeys(page, nPlanes, rgb)
            % Names the fixed ranges of one page are kept under, one per row
            % CONTRASTLIMITS gives it: "ch" and the page number for a page of
            % one channel; "rgb" for an RGB page whose colors are kept in
            % balance; "red", "green" and "blue" for one whose colors are
            % stretched separately. An RGB page is not named by its page
            % number, because a composite and the first page of the stack it
            % was made from are different pictures in different units.

            if nPlanes == 3 && rgb == "separate"
                keys = ["red", "green", "blue"];
            elseif nPlanes == 3
                keys = "rgb";
            else
                keys = "ch" + page;
            end
        end

        function tf = isChannelKey(key)
            % True for a name CHANNELKEYS can give, and so for a field a
            % saved range may be kept under.
            tf = (isstring(key) || ischar(key)) && isscalar(string(key)) ...
                && ~isempty(regexp(string(key), "^(ch[1-9]\d*|rgb|red|green|blue)$", "once"));
        end

        function text = percentileText(S)
            % The percentiles in words, with what they are measured over.
            text = sprintf("%g to %g percentile", S.Percentiles);

            if S.Scope == "all"
                text = text + " over all tiles together";
            else
                text = text + " of each tile";
            end
        end

        function name = channelKeyName(key)
            % A channel key in words, for the status bar: "channel 2", "RGB".
            name = string(key);

            if startsWith(name, "ch")
                name = "channel " + extractAfter(name, "ch");
            elseif name == "rgb"
                name = "RGB";
            end
        end

        function key = contrastKey(channel)
            % Key a channel's method, percentiles, scope and gamma are kept
            % under in ContrastChannels. A page of one channel is its own;
            % the colors of a composite are one picture and share "rgb", and
            % only their ranges are kept color by color.

            key = string(channel);

            if ismember(key, ["red", "green", "blue"])
                key = "rgb";
            end
        end

        function S = channelSettings(S, channel)
            % CONTRASTSETTINGS as they apply to one channel: its own where it
            % has them, and the ones for all channels where it does not.
            %
            % Parameters
            %   S: CONTRASTSETTINGS's struct.
            %   channel: A key from CHANNELKEYS.

            key = HistologyImageBrowser.contrastKey(channel);

            if ~isfield(S.Channels, key)
                return
            end

            own = S.Channels.(key);

            for name = string(fieldnames(own))'
                S.(name) = own.(name);
            end
        end

        function text = describeSettings(S, nameRanges)
            % One set of contrast settings in a few words. A single range goes
            % without its channel's name unless NAMERANGES is true, for a
            % caller with something to say about another channel.

            arguments
                S (1,1) struct
                nameRanges (1,1) logical = false
            end

            keys = string(fieldnames(S.Ranges))';

            if S.Mode == "fixed" && isscalar(keys) && ~nameRanges
                text = sprintf("fixed range %g to %g", S.Ranges.(keys));
            elseif S.Mode == "fixed" && ~isempty(keys)
                ranges = strings(1, numel(keys));

                for iKey = 1:numel(keys)
                    ranges(iKey) = HistologyImageBrowser.channelKeyName(keys(iKey)) ...
                        + sprintf(" %g to %g", S.Ranges.(keys(iKey)));
                end

                text = "fixed ranges, " + join(ranges, ", ");
            else
                text = "auto, " + HistologyImageBrowser.percentileText(S);

                if S.Rgb == "separate"
                    text = text + ", RGB colors stretched separately";
                end
            end

            if S.Gamma ~= 1
                text = text + sprintf(", gamma %.2f", S.Gamma);
            end
        end

        function limits = fixedLimits(settings, page, nPlanes)
            % The fixed range of each channel of one page, one row per
            % channel as CONTRASTLIMITS gives them, and NaN for a channel
            % that has none or when the percentiles are in force. The rows
            % that come back NaN are the ones the percentiles still decide.

            keys = HistologyImageBrowser.channelKeys(page, nPlanes, settings.Rgb);
            limits = NaN(numel(keys), 2);

            if settings.Mode ~= "fixed"
                return
            end

            for iKey = 1:numel(keys)
                if ~isfield(settings.Ranges, keys(iKey))
                    continue
                end

                range = settings.Ranges.(keys(iKey));

                if HistologyImageBrowser.isContrastRange(range)
                    limits(iKey, :) = double(range(:)');
                end
            end
        end

        function text = encodeContrast(S)
            % Contrast settings as one line of JSON, the form they are saved
            % in, for the session and for each stain. Text rather than the
            % struct itself, so what the preferences hold stays a plain value
            % and a bug report can print it; DECODECONTRAST reads it back.
            text = string(jsonencode(struct( ...
                Mode = S.Mode, ...
                Percentiles = S.Percentiles, ...
                Ranges = S.Ranges, ...
                Scope = S.Scope, ...
                Rgb = S.Rgb, ...
                Gamma = S.Gamma, ...
                Channels = S.Channels)));
        end

        function stem = tileStem(ax)
            % Section a tile was drawn for, or "" for an axes that is not one.
            % DRAWIMAGETILE stamps it, so anything holding an axes can ask
            % which section it belongs to without knowing the tile order.

            stem = "";

            if isempty(ax) || ~isvalid(ax) || ~isstruct(ax.UserData) ...
                    || ~isfield(ax.UserData, "Stem")
                return
            end

            stem = string(ax.UserData.Stem);
        end

        function value = tileStamp(ax, field, fallback)
            % One field of the stamp DRAWIMAGETILE leaves on a tile.

            value = fallback;

            if ~isempty(ax) && isvalid(ax) && isstruct(ax.UserData) ...
                    && isfield(ax.UserData, field)
                value = ax.UserData.(field);
            end
        end

        function page = tilePage(ax)
            % Channel a side by side tile is fixed to, or NaN for a tile that
            % shows whatever the Channel list says.
            page = HistologyImageBrowser.tileStamp(ax, "Page", NaN);
        end

        function placeScaleBar(ax)
            % Size a tile's scale bar to the part of the image in view, and put
            % it in the bottom right corner of that. DRAWSCALEBAR makes the bar
            % and has this called again whenever the limits change.

            bar = findobj(ax, Type = "patch", Tag = "scaleBar");
            label = findobj(ax, Type = "text", Tag = "scaleBar");

            if ~isscalar(bar) || ~isscalar(label)
                return
            end

            pixelSize = HistologyImageBrowser.tileStamp(ax, "PixelSize", NaN);
            [microns, name] = HistologyImageBrowser.scaleBarLength(diff(ax.XLim) * pixelSize);

            % The tiles draw y downward, so the bottom is the upper limit.
            unit = min(diff(ax.XLim), diff(ax.YLim));
            right = ax.XLim(2) - 0.03 * unit;
            bottom = ax.YLim(2) - 0.03 * unit;
            left = right - microns / pixelSize;
            top = bottom - 0.015 * unit;

            set(bar, XData = [left right right left], YData = [top top bottom bottom]);
            set(label, Position = [right, top - 0.015 * unit, 0], String = name);
        end

        function [microns, name] = scaleBarLength(viewMicrons)
            % The longest 1, 2 or 5 times a power of ten that takes up at most
            % a quarter of a view this many microns wide, and how to write it.

            limit = viewMicrons / 4;
            decade = 10 ^ floor(log10(limit));
            steps = [1 2 5] * decade;
            microns = max([decade, steps(steps <= limit * (1 + 1e-9))]);

            if microns >= 1000
                name = sprintf("%g mm", microns / 1000);
            else
                name = sprintf("%g %sm", microns, char(181));
            end
        end

        function xlim = widenView(xlim, ylim, imageSize)
            % Widen a view that is narrower for its height than the image is,
            % about its middle and without leaving the image.

            width = diff(ylim) * imageSize(2) / imageSize(1);

            % Rounding aside, so a view of the image's own shape is kept.
            if diff(xlim) >= 0.99 * width
                return
            end

            xlim = mean(xlim) + [-0.5 0.5] * width;
            xlim = xlim + max(0, 1 - xlim(1)) - max(0, xlim(2) - imageSize(2));
        end

        function nPages = countPages(imagePath)
            % Pages, which are channels, in an image file. One for anything
            % but a TIFF, and for a file that cannot be read.

            nPages = 1;

            [~, ~, ext] = fileparts(imagePath);

            if ~ismember(lower(string(ext)), [".tif", ".tiff"])
                return
            end

            try
                nPages = max(1, numel(imfinfo(imagePath)));
            catch
                nPages = 1;
            end
        end

        function colors = tileColors(n)
            % One distinguishable color per tile, all legible on a dark image.
            %
            % A tile's color is the only thing tying a picture to its trace in
            % the profile plot, so the three places that draw them --
            % RENDERSELECTION, RENDERPROFILEPLOT and ONOPENINFIGURE -- all come
            % here instead of each calling LINES or TURBO for itself.
            %
            % Both of those maps run dark at their ends: LINES opens on a navy
            % and TURBO on a near-black violet. That color is not only the
            % frame; it strokes the ROI across the section and now titles the
            % tile from inside it, and sections are usually near-black
            % fluorescence, so a navy line on one is not a line anyone can see.
            % Hue is what identifies a tile, so hue is the one thing left
            % alone: every color is lifted to at least MINVALUE and has its
            % saturation capped, which keeps the set as separable as it was
            % while none of it can sink into the background.

            arguments
                n (1,1) double
            end

            n = max(round(n), 1);

            if n <= 7
                colors = lines(n);
            else
                colors = turbo(n);
            end

            minValue = 0.78;
            maxSaturation = 0.85;

            hsv = rgb2hsv(colors);
            hsv(:, 2) = min(hsv(:, 2), maxSaturation);
            hsv(:, 3) = max(hsv(:, 3), minValue);

            colors = hsv2rgb(hsv);
        end

        function tf = isColormap(names)
            % True for each name a channel can be drawn in.
            tf = ismember(names, [HistologyImageBrowser.ColormapNames, ...
                HistologyImageBrowser.SolidNames]);
        end

        function tf = isSolidColor(names)
            % True for each colormap that runs from black to one color.
            tf = ismember(names, HistologyImageBrowser.SolidNames);
        end

        function colors = solidColor(names)
            % The solid colors of these names, one row each.
            [~, index] = ismember(names, HistologyImageBrowser.SolidNames);
            colors = HistologyImageBrowser.SolidColors(index, :);
        end

        function cmap = colorRamp(color)
            % Colormap that runs from black to one color.
            cmap = linspace(0, 1, 256)' .* color;
        end

        function names = assignColors(maps)
            % One solid color for each channel of an image, from the colormaps
            % the channels are drawn in (MAPS, in page order).
            %
            % A solid color is its channel's own. Every other channel is given
            % the one of AUTOCOLORS for its place, or when another channel was
            % given that, the first that none has. So two channels left alone
            % are green and magenta, and making the second one green turns the
            % first magenta rather than both green.

            auto = HistologyImageBrowser.AutoColors;
            inPlace = auto(mod((1:numel(maps)) - 1, numel(auto)) + 1);

            names = maps;
            unset = ~HistologyImageBrowser.isSolidColor(maps);
            keeps = unset & ~ismember(inPlace, maps(~unset));
            names(keeps) = inPlace(keeps);

            for page = find(unset & ~keeps)
                free = setdiff(auto, names, "stable");

                if isempty(free)
                    free = inPlace(page);
                end

                names(page) = free(1);
            end
        end

        function color = tileColor(ax, fallback)
            % Color a tile's frame and overlay were drawn in.
            % An axes drawn before the stamp existed, or one that is not a
            % tile, falls back to the first tile color rather than to nothing,
            % because every caller is about to draw with it.

            arguments
                ax
                fallback (1,3) double = HistologyImageBrowser.tileColors(1)
            end

            color = fallback;

            if isempty(ax) || ~isvalid(ax) || ~isstruct(ax.UserData) ...
                    || ~isfield(ax.UserData, "TileColor")
                return
            end

            candidate = ax.UserData.TileColor;

            if isnumeric(candidate) && numel(candidate) == 3
                color = double(candidate(:))';
            end
        end

        function markTile(ax, isActive)
            % Say on one tile whether it is the section the ROI controls act
            % on, without redrawing anything else about it.
            %
            % The whole mark is here rather than split between DRAWIMAGETILE
            % and MARKROITARGET, because the two have to agree exactly: a tile
            % drawn active and a tile marked active later must be the same
            % picture, or moving the target would leave two tiles looking
            % subtly different from each other and from the panel.
            %
            % Two channels carry it. The frame weight is the one thing
            % readable from across a grid of twelve sections and the one that
            % survives the figure being printed in grey; the label states it in
            % words for anyone who cannot tell two stroke widths apart. The
            % active label inverts its plate -- the tile's own color filled in,
            % with dark text on it -- which reads at a glance and does not
            % depend on remembering which of two colors means what.
            %
            % Parameters
            %   isActive: True for the tile the ROI controls act on.
            %
            % See also DRAWIMAGETILE, MARKROITARGET, ACTIVEROISTEM.

            arguments
                ax
                isActive (1,1) logical
            end

            if isempty(ax) || ~isvalid(ax)
                return
            end

            if isActive
                ax.LineWidth = 3;
            else
                ax.LineWidth = 1.5;
            end

            label = findobj(ax, Tag = "tileTitle");

            if numel(label) ~= 1
                return
            end

            % PLACE_TITLE keeps the unmarked wording here, because the marked
            % wording cannot be turned back into it by trimming a suffix
            % without this code and that code sharing a literal.
            base = string(label.UserData);

            if ~isscalar(base) || ismissing(base) || strlength(base) == 0
                % A label from somewhere that did not record its plain wording.
                % Rewriting it would risk stacking one suffix on another, so the
                % frame weight set above carries the mark by itself.
                return
            end

            if isActive
                label.String = base + "  (ROI target)";
                label.BackgroundColor = HistologyImageBrowser.tileColor(ax);
                label.Color = [0.06 0.06 0.06];
                label.FontWeight = "bold";
                return
            end

            label.String = base;
            label.BackgroundColor = [0.09 0.09 0.09];
            label.Color = HistologyImageBrowser.tileColor(ax);
            label.FontWeight = "normal";
        end

        function root = repositoryRoot()
            % Folder the app was loaded from, which is the git checkout when
            % there is one. Methods live one level down, in the class folder,
            % so the root is two steps up from this file.

            root = string(fileparts(fileparts(mfilename("fullpath"))));
        end

        function key = nextRoiKey(usedKeys, roiPaths)
            % Name the next ROI a section gains: the first letter it is not
            % already using. Letters rather than numbers, because the label
            % goes into a filename beside the section's own name, where "_B_"
            % cannot be mistaken for part of the section, slide, or z index
            % that surround it.
            %
            % A letter is also in use when one of the section's .roi files is
            % named for it. MACRO_Batch_LineMeasure writes every line as
            % "_proj_roi.roi", the file key A is saved to, even when its
            % profile files the ROI under a region such as ACx, so the keys
            % alone would offer A and the save would overwrite that line.
            %
            % Parameters
            %   usedKeys: Keys the section already has.
            %   roiPaths: The section's .roi files, "" where an ROI has none.

            arguments
                usedKeys string
                roiPaths string = strings(0, 1)
            end

            usedKeys = usedKeys(:);
            roiPaths = roiPaths(roiPaths ~= "");
            taken = usedKeys;

            for iPath = 1:numel(roiPaths)
                info = parse_histology_filename(roiPaths(iPath));
                taken(end + 1, 1) = histology_roi_key(info.roi); %#ok<AGROW>
            end

            letters = string(char((double('A'):double('Z'))'));

            % Whatever the case, since Windows gives "_b_" and "_B_" one file.
            free = letters(~ismember(letters, upper(taken)));

            if isempty(free)
                % Twenty-six lines across one section is far past what the
                % study measures, so this only has to be unique, not pretty.
                key = "R" + string(numel(usedKeys) + 1);
                return
            end

            key = free(1);
        end

        function label = shortcutLabel(binding)
            % Render one binding the way a menu names a shortcut, e.g.
            % "Ctrl+Shift+R". Modifiers are always written in the same order,
            % whatever order the key event happened to report them in.

            names = ["control", "alt", "shift"];
            shown = ["Ctrl", "Alt", "Shift"];

            parts = shown(ismember(names, binding.Modifier));
            parts(end + 1) = HistologyImageBrowser.keyLabel(binding.Key);

            label = strjoin(parts, "+");
        end

        function hint = shortcutHint(action)
            % Name the key that runs an action, parenthesized for a menu item
            % or the tail of a tooltip. It is read out of the binding table so
            % a control cannot advertise a shortcut that was renamed or
            % dropped, and it comes back empty when the action has no key.

            bindings = HistologyImageBrowser.keyBindings();
            match = bindings(string({bindings.Action}) == string(action));

            if isempty(match)
                hint = "";
                return
            end

            hint = "  (" + HistologyImageBrowser.shortcutLabel(match(1)) + ")";
        end

        function label = keyLabel(key)
            % Name one key the way a keyboard does rather than the way a key
            % press event does.

            known = ["uparrow", "downarrow", "leftarrow", "rightarrow", "escape"];
            shown = ["Up", "Down", "Left", "Right", "Esc"];

            index = find(known == string(key), 1);

            if ~isempty(index)
                label = shown(index);
                return
            end

            % Function keys and single characters both read best in capitals,
            % and every other key name is already a word.
            label = upper(string(key));

            if strlength(label) > 2 && ~startsWith(label, "F")
                label = extractBefore(label, 2) + lower(extractAfter(label, 1));
            end
        end

        function label = menuPathLabel(path, emptyText)
            % Shorten a path enough to sit on a menu item without pushing the
            % menu across the screen. The full root path stays in the window
            % title, so only the tail has to be recognizable here.

            path = strtrim(string(path));

            if path == ""
                label = "(" + string(emptyText) + ")";
                return
            end

            parts = split(path, ["\", "/"]);
            parts(parts == "") = [];

            if numel(parts) > 2
                label = "..." + filesep + join(parts(end-1:end), filesep);
            else
                label = path;
            end
        end

        function marks = measuredMarks(measured)
            % Render the measured flag as a column that stays narrow: a tick
            % for a section that has been measured and a blank for one that has
            % not. Shared by CATALOGDISPLAYTABLE, which draws the column on a
            % full refresh, and REFRESHREVIEWCOLUMNS, which rewrites it in
            % place after a review is written to the tracker, so the two cannot
            % render the same flag differently.

            measured = logical(measured(:));

            marks = strings(numel(measured), 1);
            marks(measured) = char(10003);
        end

        function label = publishedSheetLabel(url)
            % Name the published sheet on the menu without the key. A published
            % URL is a hundred characters of document key and query string,
            % none of it readable, and a menu item that wide would push the
            % menu off the screen. The gid is the one part that distinguishes
            % one published tab from another, so that is what is shown; the
            % whole URL is in the dialog that sets it.

            url = strtrim(string(url));

            if url == ""
                label = "(none)";
                return
            end

            gid = regexp(url, "gid=(\d+)", "tokens", "once");

            if isempty(gid)
                label = "set";
                return
            end

            label = "set (gid " + string(gid{1}) + ")";
        end

        function color = backgroundColor(code)
            % Resolve a background preset code to its RGB triplet.
            % "custom" has no fixed color, so it falls back to the default
            % rather than returning something the caller has to check for.

            index = find(HistologyImageBrowser.BackgroundCodes == string(code), 1);

            if isempty(index) || index > size(HistologyImageBrowser.BackgroundColors, 1)
                color = HistologyImageBrowser.BackgroundColors(2, :);
                return
            end

            color = HistologyImageBrowser.BackgroundColors(index, :);
        end

        function code = backgroundCode(color)
            % Name the preset a color matches, or "custom" when it matches none.

            code = "custom";

            if ~isnumeric(color) || numel(color) ~= 3
                return
            end

            presets = HistologyImageBrowser.BackgroundColors;
            distance = max(abs(presets - double(color(:)')), [], 2);
            index = find(distance < 0.01, 1);

            if isempty(index)
                return
            end

            code = HistologyImageBrowser.BackgroundCodes(index);
        end

        function tf = isDarkColor(color)
            % True when text on this color has to be light to stay readable.
            % Weighted for perceived brightness rather than a plain mean, so a
            % saturated green does not read as darker than it looks.

            tf = false;

            if ~isnumeric(color) || numel(color) ~= 3
                return
            end

            color = double(color(:)');
            tf = (0.2126 * color(1) + 0.7152 * color(2) + 0.0722 * color(3)) < 0.45;
        end

        function style = statusStyle(level)
            % Resolve the lamp glyph, colors, and weight for one severity.

            level = string(level);
            index = find(HistologyImageBrowser.StatusLevels == level, 1);

            if isempty(index)
                level = "info";
                index = 1;
            end

            style = struct( ...
                level = level, ...
                glyph = HistologyImageBrowser.StatusGlyphs(index), ...
                weight = "normal", ...
                lamp = [0.45 0.45 0.45], ...
                text = [0.15 0.15 0.15], ...
                background = [0.94 0.94 0.94]);

            switch level
                case "busy"
                    style.lamp = [0.00 0.45 0.74];
                    style.background = [0.90 0.94 0.98];

                case "success"
                    style.lamp = [0.16 0.55 0.24];
                    style.background = [0.90 0.96 0.90];

                case "warning"
                    style.lamp = [0.85 0.55 0.05];
                    style.text = [0.45 0.30 0.00];
                    style.background = [1.00 0.96 0.85];

                case "error"
                    style.lamp = [0.75 0.10 0.10];
                    style.text = [0.60 0.05 0.05];
                    style.weight = "bold";
                    style.background = [1.00 0.90 0.90];
            end
        end
    end
end
