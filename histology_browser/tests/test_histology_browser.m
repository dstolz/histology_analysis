function varargout = test_histology_browser(rootPath, options)
% test_histology_browser
%   test_histology_browser()
%   nFailed = test_histology_browser()
%   [nFailed, nSkipped] = test_histology_browser()
%   test_histology_browser(rootPath, metadataCSV = trackerPath)
%
% Smoke test for the histology browser and its helper functions. The filename
% parser and ROI decoder are checked against synthetic inputs, so they run
% anywhere. The catalog and GUI checks run against the dataset folder supplied
% or, when none is, against one MAKE_TEST_DATASET writes to a temp folder and
% this deletes on the way out, so they run anywhere too.
%
% Driving the browser reads and writes its saved preferences, so the run
% snapshots the whole preference group before the first check, empties it for
% the length of the run, and puts it back on the way out. That cannot protect a run from another MATLAB writing the
% same preference file at the same time, and PREFDIR is fixed at startup: give
% concurrent runs a preference directory of their own by launching them with
% MATLAB_PREFDIR set to a folder that exists, since a path that does not is
% ignored and the real preferences are used instead.
%
% Nothing here reaches the network. No saved tracker is in force during the run,
% and the download itself is checked against a stand-in fetch, so the suite runs
% offline and gives the same answer every time. The checks that crop or save an
% ROI keep provenance records, so the lab database client is isolated for the
% length of the run (histdb.isolate) and none of them reaches a person's outbox.
%
% Parameters
%   rootPath: Optional histology root folder to exercise the GUI against.
%       A synthetic dataset is generated for the run when it is omitted.
%   options.metadataCSV: Optional section tracker CSV.
%
% Returns
%   nFailed: How many checks failed, when asked for.
%   nSkipped: How many checks were skipped, when asked for. A check is skipped
%       when the installation lacks what it needs, or when a dataset passed in
%       lacks the data it needs.

arguments
    rootPath (1,1) string = ""
    options.metadataCSV (1,1) string = ""
end

% Add the repo root, which holds +histdb, the browser folder (this file lives in
% its tests/, one level down) so the browser and its helpers resolve regardless
% of where it is checked out, and this folder so the dataset generator and the
% shared test fixtures beside this file resolve with them.
addpath(fileparts(fileparts(fileparts(mfilename("fullpath")))));
addpath(fileparts(fileparts(mfilename("fullpath"))));
addpath(fileparts(mfilename("fullpath")));

% Held for the whole run. Inside run_histology_tests it nests in the runner's
% own, and hands back what was in use before.
isolated = histdb.isolate(); %#ok<NASGU>  Released on the way out.

% Snapshotted before the first check rather than before the GUI ones, because
% the browser saves its preferences whenever it loads, redraws, or closes, and
% the published-sheet check builds one. Without this a run would leave the
% user's own root folder, colormaps, ROI band width, and window geometry set
% to whatever these checks needed.
restorePreferences = preserve_preferences(); %#ok<NASGU>  Restores on the way out.

% Emptied once the group is safe, so every check starts from the browser's
% defaults. A saved tracker, published or read with a key file, is read by every
% browser these checks build, which sends each of their loads to the network:
% minutes of waiting when it answers, and an unrelated check failing on an empty
% catalog when it does not. A saved filename pattern would read the synthetic
% names wrongly in the same way. What the published sheet path itself does is
% checked against a stand-in fetch instead.
clear_preferences();

% On the generated dataset, data a check cannot find is a failure, not a skip.
synthetic_run(rootPath == "");

tally = [0 0];  % Checks failed, checks skipped.

tally = tally + run_case("filename parser", @check_filename_parser);
tally = tally + run_case("ROI keys", @check_roi_keys);
tally = tally + run_case("multi-ROI catalog", @check_multi_roi_catalog);
tally = tally + run_case("macro ROI pairing", @check_macro_roi_pairing);
tally = tally + run_case("ImageJ ROI decoder", @check_roi_decoder);
tally = tally + run_case("ImageJ ROI encoder", @check_roi_encoder);
tally = tally + run_case("line profile measurement", @check_profile_measurement);
tally = tally + run_case("profile normalization", @check_profile_normalization);
tally = tally + run_case("contrast and gamma arithmetic", @check_contrast_math);
tally = tally + run_case("brain surface detection", @check_surface_detection);
tally = tally + run_case("image background level", @check_image_background);
tally = tally + run_case("brain surface sidecar", @check_surface_mark_files);
tally = tally + run_case("crop to an ROI", @check_roi_crop);
tally = tally + run_case("missing metadata labels", @check_missing_metadata);
tally = tally + run_case("published sheet URLs", @check_published_url);
tally = tally + run_case("published sheet settings", @check_published_settings);
tally = tally + run_case("tracker table joins without a CSV", @check_metadata_table_option);
tally = tally + run_case("sheet tracker settings", @check_sheet_settings);
tally = tally + run_case("review writes to the tracker", @check_review_writes);
tally = tally + run_case("review target follows the selection", @check_review_target);

% With nothing to point at, the catalog and GUI checks run against a dataset
% generated for this run rather than being skipped, so the browser is covered
% on any machine instead of only on the one holding the real data.
if rootPath == ""
    [rootPath, options.metadataCSV] = make_test_dataset(string(tempname));
    dropDataset = onCleanup(@() rmdir(rootPath, "s"));

    fprintf("- Generated a synthetic dataset in %s\n", rootPath);
end

if ~isfolder(rootPath)
    fprintf("- Skipping catalog and GUI checks (%s is not a folder).\n", rootPath);
else
    tally = tally + run_case("image catalog", @() check_catalog(rootPath, options.metadataCSV));
    tally = tally + run_case("browser GUI", @() check_gui(rootPath, options.metadataCSV));
    tally = tally + run_case("profiles of every channel", ...
        @() check_profile_channels(rootPath, options.metadataCSV));
    tally = tally + run_case("channels side by side, and stepping through them", ...
        @() check_channel_views(rootPath, options.metadataCSV));
    tally = tally + run_case("contrast of one channel, side by side", ...
        @() check_split_contrast(rootPath, options.metadataCSV));
    tally = tally + run_case("a colormap for each channel", ...
        @() check_channel_colormaps(rootPath, options.metadataCSV));
    tally = tally + run_case("export to workspace", ...
        @() check_workspace_export(rootPath, options.metadataCSV));
    tally = tally + run_case("ROI edit grid", ...
        @() check_roi_edit_grid(rootPath, options.metadataCSV));
    tally = tally + run_case("adding an ROI keeps the ones on disk", ...
        @check_add_roi_keeps_files);
    tally = tally + run_case("editing one ROI of two leaves the other alone", ...
        @check_roi_scope);
    tally = tally + run_case("brain surface marking", ...
        @() check_surface_marking(rootPath, options.metadataCSV));
    tally = tally + run_case("custom filename pattern", ...
        @() check_filename_pattern(rootPath));
    tally = tally + run_case("incremental overlay redraw", ...
        @() check_incremental_redraw(rootPath, options.metadataCSV));
    tally = tally + run_case("scale bar", @check_scale_bar);
    tally = tally + run_case("plot context menus", ...
        @() check_plot_context_menus(rootPath, options.metadataCSV));
    tally = tally + run_case("contrast on composites, and the Adjust Contrast window", ...
        @() check_contrast_window(rootPath, options.metadataCSV));
    tally = tally + run_case("sections table sorting and columns", ...
        @() check_catalog_table(rootPath, options.metadataCSV));
    tally = tally + run_case("load without the published tracker", ...
        @() check_tracker_download_failure(rootPath, options.metadataCSV));
end

nFailed = tally(1);
nSkipped = tally(2);

if nFailed == 0 && nSkipped == 0
    fprintf("All checks passed.\n");
elseif nFailed == 0
    fprintf("All checks passed; %d skipped.\n", nSkipped);
elseif nSkipped == 0
    fprintf(2, "%d check(s) failed.\n", nFailed);
else
    fprintf(2, "%d check(s) failed; %d skipped.\n", nFailed, nSkipped);
end

% Handed back only when asked for, so a run from the command line still
% prints nothing but the checks.
if nargout > 0
    varargout{1} = nFailed;
end

if nargout > 1
    varargout{2} = nSkipped;
end

end

function outcome = run_case(name, fcn)
%RUN_CASE Run one check and report the outcome as [failed, skipped].

outcome = [0 0];

try
    fcn();
    fprintf("PASS  %s\n", name);
catch ME
    if ME.identifier == "test_histology_browser:Skip"
        outcome = [0 1];
        fprintf("SKIP  %s: %s\n", name, ME.message);
    else
        outcome = [1 0];
        fprintf(2, "FAIL  %s: %s\n", name, ME.message);
    end
end

end

function skip_check(reason)
%SKIP_CHECK Leave a check without passing or failing it.

error("test_histology_browser:Skip", "%s", reason);

end

function require_data(found, missing)
%REQUIRE_DATA Go on only when the dataset holds what a check needs.
% The generated dataset holds all of it, so there its absence is a failure.

if found
    return
end

assert(~synthetic_run(), "The synthetic dataset has %s", missing);
skip_check("The dataset has " + missing);

end

function tf = synthetic_run(value)
%SYNTHETIC_RUN Whether this run is on the dataset it generated, set once per run.

persistent flag

if nargin > 0
    flag = value;
end

tf = isequal(flag, true);

end

function skipped = run_part(skipped, name, fcn)
%RUN_PART Run one part of a check, noting a skip so that the later parts still run.

try
    fcn();
catch ME
    if ME.identifier ~= "test_histology_browser:Skip"
        rethrow(ME);
    end

    skipped(end + 1, 1) = name + ": " + ME.message;
end

end

function skip_parts(skipped)
%SKIP_PARTS Report a check as skipped when any part of it was.

if ~isempty(skipped)
    skip_check(join(skipped, "; "));
end

end

function restorer = preserve_preferences()
%PRESERVE_PREFERENCES Put the browser's saved preferences back after the run.
% Returns the cleanup object that does it, so the group is restored however the
% checks end, including when one of them throws.

group = char(HistologyImageBrowser.PrefGroup);
saved = struct();

if ispref(group)
    saved = getpref(group);
end

restorer = onCleanup(@() restore_preferences(group, saved));

end

function restore_preferences(group, saved)
%RESTORE_PREFERENCES Put the snapshot back and drop anything the run invented.
% The saved values are written before anything is removed, so a failure partway
% through leaves the group holding too much rather than holding nothing: the
% user's settings are worth more than a tidy group.

names = fieldnames(saved);

if isempty(names)
    % Nothing was there to begin with, so there is nothing to lose by
    % removing the group the run created.
    if ispref(group)
        rmpref(group);
    end

    return
end

setpref(group, names, struct2cell(saved));

invented = setdiff(fieldnames(getpref(group)), names);

if ~isempty(invented)
    rmpref(group, invented);
end

end

function clear_preferences()
%CLEAR_PREFERENCES Empty the browser's preference group for the length of a run.
% Only safe to call once PRESERVE_PREFERENCES has snapshotted the group, which
% is what puts the user's settings back on the way out.

group = char(HistologyImageBrowser.PrefGroup);

if ispref(group)
    rmpref(group);
end

end

function check_published_url()
%CHECK_PUBLISHED_URL A published link is recognized, and an edit link is not.
% The download itself needs a network and a published sheet, so what is checked
% here is everything around it: which URLs are accepted, how they are rewritten,
% and that a reply which is not CSV is caught rather than handed to READTABLE
% to fail somewhere baffling. A file:// URL stands in for the server, which
% WEBREAD reads exactly as it reads an http one.

published = "https://docs.google.com/spreadsheets/d/e/2PACX-abc/pub" + ...
    "?gid=1084786865&single=true&output=csv";

% The single most likely thing to be pasted is the ordinary edit URL. It names
% the right document and will never work, so it has to be named for what it is.
assert_fails(@() fetch_published_tracker( ...
    "https://docs.google.com/spreadsheets/d/1yz6v2yP/edit?gid=108#gid=108"), ...
    "fetch_published_tracker:NotPublished", "An edit URL was accepted");

assert_fails(@() fetch_published_tracker(""), ...
    "fetch_published_tracker:NoUrl", "An empty URL was accepted");

% Whatever format the Publish to web dialog was left on, the tab is asked for
% as CSV: someone who took the default gets a link serving a web page, and it
% names the right document and tab, so it is rewritten rather than refused.
asked = strings(0, 1);
record = @(url, ~) collect(url);

for candidate = [ ...
        "https://docs.google.com/spreadsheets/d/e/2PACX-abc/pubhtml?gid=108&single=true"; ...
        "https://docs.google.com/spreadsheets/d/e/2PACX-abc/pub?gid=108&single=true&output=html"; ...
        "https://docs.google.com/spreadsheets/d/e/2PACX-abc/pub?gid=108&single=true&output=csv"]'

    downloaded = fetch_published_tracker(candidate, fetch = @(u, t) fake_reply(u, t, record));
    delete(downloaded);
end

assert(all(contains(asked, "output=csv")), ...
    "A link was fetched in a format other than CSV: %s", strjoin(asked, " "));
assert(~any(contains(asked, "pubhtml")), "A web page link was fetched as-is");
assert(~any(contains(asked, "output=html")), "A link kept its non-CSV format");
assert(all(contains(asked, "gid=108")), "Rewriting the link lost which tab it names");

% An anchor is for the browser and means nothing to the server, and the publish
% dialog's link can carry one.
downloaded = fetch_published_tracker(published + "#gid=1084786865", ...
    fetch = @(u, t) fake_reply(u, t, record));
delete(downloaded);
assert(~any(contains(asked, "#")), "An anchor was sent to the server");

% A tab that is no longer published still answers, with a web page saying so.
% Handing that to READTABLE would fail a long way from the cause.
assert_fails(@() fetch_published_tracker(published, ...
    fetch = @(~,~) "<!DOCTYPE html><html><body>Sorry, unable to open the file.</body></html>"), ...
    "fetch_published_tracker:NotCsv", "A web page was accepted as the tracker");

assert_fails(@() fetch_published_tracker(published, fetch = @(~,~) "   "), ...
    "fetch_published_tracker:EmptySheet", "An empty reply was accepted");

% A refused download is reported as one rather than escaping as whatever
% WEBREAD happened to raise.
assert_fails(@() fetch_published_tracker(published, ...
    fetch = @(~,~) error("MATLAB:webservices:HTTP404StatusCodeError", "Not Found")), ...
    "fetch_published_tracker:DownloadFailed", "A failed download was not reported");

% The real thing. A published tab keeps the rows above its header, exactly as
% the exported CSV did, so the header search COMBINE_VALUES_CSV already does
% finds it in the same way.
downloaded = fetch_published_tracker(published, fetch = @(~,~) sample_sheet());
removeDownload = onCleanup(@() delete(downloaded));

assert(isfile(downloaded), "Nothing was written to disk");

lines = readlines(downloaded);
headerLine = find(contains(lines, "Image Filename"), 1, "first");
assert(headerLine == 3, "The header landed on line %d rather than 3", headerLine);

T = readtable(downloaded, detectImportOptions(downloaded, ...
    NumHeaderLines = headerLine - 1, VariableNamingRule = "preserve"));

assert(height(T) == 2, "The downloaded CSV has %d rows rather than 2", height(T));
assert(string(T.("Atlas Plate #")(1)) == "42", "A column did not survive the download");

% The Notes column is full of commas, and a quoted field holding one has to
% stay a single field.
assert(string(T.Notes(1)) == "994 um band, left ACx", ...
    "A quoted field was split on its comma: '%s'", string(T.Notes(1)));

% Notes also carry micrometre and degree signs, which would be mangled if the
% download were written out in the machine's own locale rather than as UTF-8.
assert(isequal(double(char(string(T.Notes(2)))), [181 109 32 97 116 32 51 48 176]), ...
    "Non-ASCII characters did not survive being written to disk");

    function collect(url)
        %COLLECT Remember which URL the download was asked for.

        asked(end+1) = string(url);
    end

end

function text = fake_reply(url, timeout, record)
%FAKE_REPLY Stand in for the server, noting what was asked for.

assert(timeout > 0, "The download was given no time to complete");

record(url);
text = sample_sheet();

end

function text = sample_sheet()
%SAMPLE_SHEET A published Sections tab, shaped like the real one.
% Two rows above the header, a quoted field holding commas, and the non-ASCII
% characters that turn up in tracker notes.

text = join([ ...
    "Section tracker,,"; ...
    ",,"; ...
    "Image Filename,Notes,Atlas Plate #"; ...
    "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1," + ...
        """994 um band, left ACx"",42"; ...
    "SUBJ-ID-1174IHC_ECM26A260608S1_1B_R_WFA-PV_Z3_260616_1," + ...
        string(char(181)) + "m at 30" + string(char(176)) + ",43"], newline);

end

function assert_fails(fcn, identifier, message)
%ASSERT_FAILS Check that a call fails, and fails for the stated reason.

try
    fcn();
catch ME
    assert(ME.identifier == string(identifier), ...
        "%s (failed with %s rather than %s)", message, ME.identifier, identifier);
    return
end

error("%s (the call succeeded)", message);

end

function check_published_settings()
%CHECK_PUBLISHED_SETTINGS The menu says whether a published sheet is set.
% Builds a browser, which loads and saves the whole preference group rather
% than the one value this is about, so it runs inside the snapshot the caller
% takes before the first check. It leaves no sheet set, which is how the rest
% of the run wants it.

app = HistologyImageBrowser();
cleanup = onCleanup(@() delete(app.Fig));

app.PublishedUrl = "";
app.refreshDatasetMenu();

assert(contains(app.PublishedSheetMenu.Text, "(none)"), ...
    "The menu did not start out empty: %s", app.PublishedSheetMenu.Text);
assert(app.ClearPublishedSheetMenu.Enable == "off", ...
    "Clearing was offered with no sheet set");

app.PublishedUrl = "https://docs.google.com/spreadsheets/d/e/2PACX-abc/pub" + ...
    "?gid=1084786865&single=true&output=csv";
app.refreshDatasetMenu();

% A published URL is a hundred unreadable characters, so the menu names the one
% part that tells two published tabs apart rather than all of it.
assert(contains(app.PublishedSheetMenu.Text, "1084786865"), ...
    "The menu does not name the tab: %s", app.PublishedSheetMenu.Text);
assert(strlength(app.PublishedSheetMenu.Text) < 60, ...
    "The menu label is too wide to sit on a menu: %s", app.PublishedSheetMenu.Text);
assert(app.ClearPublishedSheetMenu.Enable == "on", ...
    "Clearing a set sheet was not offered");

app.onClearPublishedSheet();
assert(app.PublishedUrl == "", "Clearing left the sheet set");
assert(contains(app.PublishedSheetMenu.Text, "(none)"), "The menu still names a sheet");

end

function saved = snapshot_published_pref()
%SNAPSHOT_PUBLISHED_PREF Record the published sheet preference as it stands.
% Closing the browser saves preferences, so a check that sets one would
% otherwise leave its scratch value behind as the real configuration.

group = char(HistologyImageBrowser.PrefGroup);

saved = struct(group = group, existed = ispref(group, "PublishedUrl"), value = "");

if saved.existed
    saved.value = getpref(group, "PublishedUrl");
end

end

function restore_published_pref(saved)
%RESTORE_PUBLISHED_PREF Put the published sheet preference back as it was.

if saved.existed
    setpref(saved.group, "PublishedUrl", saved.value);
elseif ispref(saved.group, "PublishedUrl")
    rmpref(saved.group, "PublishedUrl");
end

end

function check_metadata_table_option()
%CHECK_METADATA_TABLE_OPTION A tracker already in memory annotates a dataset.
% This is the path a tracker read from Google Sheets takes. It has to land in
% exactly the same place the CSV did, so the check is that the columns come out
% on the combined table the same way.

stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1";

root = string(tempname);
mkdir(root);
cleanup = onCleanup(@() rmdir(root, "s"));

write_values_csv(fullfile(root, stem + "_values.csv"), (0:9)', rand(10, 1));

tracker = table( ...
    stem, "42", "Left ACx", ...
    VariableNames = ["Image Filename", "Atlas Plate #", "Notes"]);

S = combine_values_csv(root, metadataTable = tracker);

assert(S.metadata.hasMetadata, "The in-memory tracker was not used");
assert(S.metadata.source == "table", ...
    "The tracker source was reported as '%s' rather than 'table'", S.metadata.source);
assert(height(S.combined) == 10, ...
    "Combined %d rows rather than 10", height(S.combined));

vars = string(S.combined.Properties.VariableNames);
assert(ismember("Atlas Plate #", vars), "A tracker column did not reach the combined table");
assert(all(S.combined.("Notes") == "Left ACx"), "A tracker value was not carried across");

% A tracker with no key column cannot be joined, and saying so beats producing
% a catalog that silently has no metadata on it.
try
    combine_values_csv(root, metadataTable = table("x", VariableNames = "Something Else"));
    error("A tracker with no Image Filename column was accepted");
catch ME
    assert(ME.identifier == "combine_values_csv:MissingImageFilenameColumn", ...
        "Wrong error for a tracker with no key column: %s", ME.identifier);
end

end

function check_sheet_settings()
%CHECK_SHEET_SETTINGS The sheet menu reflects what is configured.
% No network is touched: building a tracker object and labelling the menu are
% both offline, and they are what breaks when the wiring is wrong.

% Closing the browser saves preferences, so this check would otherwise leave
% its scratch settings behind as the real configuration. They are put back
% however the check ends.
saved = snapshot_sheet_prefs();
restorePrefs = onCleanup(@() restore_sheet_prefs(saved));

app = HistologyImageBrowser();
cleanup = onCleanup(@() delete(app.Fig));

% Whatever was configured on this machine is beside the point here, so the
% starting state is set rather than assumed.
app.SheetUrl = "";
app.SheetTab = "Sections";
app.SheetCredentials = "";
app.Tracker = [];
app.refreshDatasetMenu();

assert(contains(app.SheetMenu.Text, "(none)"), ...
    "The sheet menu did not start out empty");
assert(app.SheetPrepareMenu.Enable == "off", ...
    "Preparing the sheet was offered with no sheet configured");
assert(isempty(app.sheetTracker()), "A tracker was built with no sheet configured");

app.SheetUrl = "https://docs.google.com/spreadsheets/d/1yz6v2yP/edit?gid=108";
app.refreshDatasetMenu();

% Naming the spreadsheet is enough to read it once a key file is named too,
% but writing is only offered when there is a key file to write with.
assert(app.SheetClearMenu.Enable == "on", "Clearing a configured sheet was not offered");
assert(app.SheetPrepareMenu.Enable == "off", ...
    "Preparing the sheet was offered without a key file");

app.SheetCredentials = "definitely-not-a-real-key.json";
app.refreshDatasetMenu();

assert(app.SheetPrepareMenu.Enable == "on", ...
    "Preparing the sheet was not offered once a key file was named");
assert(contains(app.SheetMenu.Text, "Sections"), ...
    "The sheet menu does not name the tab: %s", app.SheetMenu.Text);

tracker = app.sheetTracker();
assert(tracker.SpreadsheetId == "1yz6v2yP", ...
    "The spreadsheet ID was not taken from the URL");

% The same object comes back until something about the configuration changes.
assert(tracker == app.sheetTracker(), "A second tracker was built needlessly");

app.SheetTab = "Other";
assert(app.sheetTracker().SheetName == "Other", ...
    "The tracker was not rebuilt after the tab changed");

app.onClearSheet();
assert(app.SheetUrl == "", "Clearing the sheet left it configured");
assert(contains(app.SheetMenu.Text, "(none)"), "The menu still names a sheet");

end

function check_review_writes()
%CHECK_REVIEW_WRITES Marking a section reaches the sheet and the table.
% The whole point of a review write is that it changes two things: the
% tracker, and what the person doing the reviewing is looking at. A write that
% reached the sheet but left the table showing the old value would look like it
% had not worked.

[app, state, cleanup] = review_fixture(); %#ok<ASGLU>

% The second section in the fixture, selected as it would be by clicking it.
app.CatalogTable.Selection = 2;
app.onSelectionChanged();

app.onSetMeasured(true);

grid = state("grid");
row = find(strtrim(grid(:, 4)) == "SUBJ-ID-896_2A_R_WFA-PV-DAPI_Z3_250408_1");

assert(strtrim(grid(row, 11)) == "yes", "The flag did not reach the sheet");
assert(strtrim(grid(row, 10)) ~= "", "The write was not stamped");
assert(app.View.Measured(2), "The catalog still says the section is unmeasured");
assert(app.CatalogTable.Data.Meas(2) ~= "", "The table still shows the section unmarked");

% Nothing else was touched.
assert(~any(app.View.Measured([1 3])), "Sections that were not selected were marked");

% Working through a stack of sections means the selection must not jump back to
% the top after every mark.
assert(isequal(app.CatalogTable.Selection, 2), ...
    "The selection moved when the table was refreshed");

% Several sections at once is the ordinary case for a stack from one slide.
app.CatalogTable.Selection = [1 3];
app.onSelectionChanged();
app.onSetMeasured(true);

% The fourth section has no tracker row and so can never be marked; the first
% three are the ones a write reaches.
assert(all(app.View.Measured(1:3)), "Marking a multiple selection missed a section");
assert(~app.View.Measured(4), "A section with no tracker row was marked");

% The keyboard toggle clears only once there is nothing left to mark, which is
% what makes it safe to press repeatedly down a stack. It has to reckon that
% against the sections it can actually write to: counting the fourth would
% leave it forever trying to mark a section it can never reach.
app.onSelectAll();
app.runShortcut("toggleMeasured");
assert(~any(app.View.Measured), "The toggle did not clear an all-measured selection");

app.runShortcut("toggleMeasured");
assert(all(app.View.Measured(1:3)), "The toggle did not mark an unmeasured selection");

end

function check_review_target()
%CHECK_REVIEW_TARGET A review write reaches the sections it can, and says why not.

[app, state, cleanup] = review_fixture(); %#ok<ASGLU>

app.CatalogTable.Selection = 3;
app.onSelectionChanged();

target = app.reviewTarget();
assert(target.writable, "Reviewing was not offered for a tracker row");
assert(isequal(target.writableRows, 3), "The write would not reach the selected section");

% The fourth fixture row has no tracker identifier, standing for a section the
% tracker has no row for.
app.CatalogTable.Selection = 4;
app.onSelectionChanged();

target = app.reviewTarget();
assert(~target.writable, "Reviewing was offered for a section with no tracker row");
assert(contains(target.reason, "no row in the tracker"), ...
    "The reason does not say why: %s", target.reason);

% Pressing the key anyway writes nothing, and says why on the status bar.
app.onSetMeasured(true);
assert(~app.View.Measured(4), "A section with no tracker row was marked");
assert(contains(app.StatusLabel.Text, "no row in the tracker"), ...
    "The status bar does not say why nothing was written: %s", app.StatusLabel.Text);

% A mixed selection writes what it can and says what it skipped.
app.CatalogTable.Selection = [1 4];
app.onSelectionChanged();

target = app.reviewTarget();
assert(target.writable, "A selection with one writable section was refused entirely");
assert(contains(target.reason, "skipped"), ...
    "The reason does not warn that a section will be skipped: %s", target.reason);

app.onSetMeasured(true);
assert(app.View.Measured(1), "The writable section of a mixed selection was not marked");

grid = state("grid");
assert(sum(strtrim(grid(:, 11)) == "yes") == 1, "More rows were written than expected");

end

function [app, state, cleanup] = review_fixture()
%REVIEW_FIXTURE A browser holding a catalog that maps onto the fake sheet.
% The catalog is built by hand rather than by loading a dataset, because what
% is under test is the path from a selection to a tracker write, and no images
% on disk are needed to exercise it.

saved = snapshot_sheet_prefs();
restorePrefs = onCleanup(@() restore_sheet_prefs(saved));

[tracker, state] = fake_section_tracker();
tracker.ensureSchema();
tracker.read();

app = HistologyImageBrowser();
closeApp = onCleanup(@() delete(app.Fig));

% Matched to the fake tracker so SHEETTRACKER hands back that one rather than
% building a live one against a spreadsheet that does not exist.
app.SheetUrl = "fake-spreadsheet";
app.SheetTab = "Sections";
app.SheetCredentials = "fake-key.json";
app.Tracker = tracker;

% Built by the real cataloger against an empty folder, so the join that puts a
% tracker row's identifier onto a catalog row is the one under test rather than
% something arranged by hand to look like its output.
root = string(tempname);
mkdir(root);
removeRoot = onCleanup(@() rmdir(root, "s"));

app.Catalog = build_histology_image_catalog(root, ...
    metadataTable = tracker.metadataTable(), includeMissing = true);

assert(height(app.Catalog) == 4, ...
    "The fixture catalog has %d rows rather than 4", height(app.Catalog));
assert(all(app.Catalog.TrackerUid ~= ""), ...
    "The catalog did not carry the tracker identifiers across");

% The last row stands for a section the tracker has no row for, which is the
% state a write has to refuse rather than guess at.
app.Catalog.TrackerUid(4) = "";
app.Catalog.InTracker(4) = false;

app.View = app.Catalog;

% Measured is not in the default arrangement, because it says nothing at all
% until a sheet tracker is configured. Reviewing is exactly the sitting that
% wants it, so the fixture asks for it the way a reviewer would, and the checks
% below can then read the column off the table. Not persisted: the arrangement
% is a property of this fixture, not a choice the person running the tests made.
app.applyCatalogColumns( ...
    [HistologyImageBrowser.DefaultCatalogColumns, "Measured"], persist = false);

app.refreshCatalogTable();

cleanup = onCleanup(@() release(restorePrefs, closeApp, removeRoot));

end

function release(varargin)
%RELEASE Hold several cleanup objects until the caller's own one is destroyed.

clear varargin

end

function saved = snapshot_sheet_prefs()
%SNAPSHOT_SHEET_PREFS Record the sheet preferences as they stand.

group = char(HistologyImageBrowser.PrefGroup);
names = ["SheetUrl", "SheetTab", "SheetCredentials"];

saved = struct(group = group, names = names, values = {cell(size(names))}, ...
    existed = false(size(names)));

for iName = 1:numel(names)
    saved.existed(iName) = ispref(group, char(names(iName)));

    if saved.existed(iName)
        saved.values{iName} = getpref(group, char(names(iName)));
    end
end

end

function restore_sheet_prefs(saved)
%RESTORE_SHEET_PREFS Put the sheet preferences back as they were.

for iName = 1:numel(saved.names)
    name = char(saved.names(iName));

    if saved.existed(iName)
        setpref(saved.group, name, saved.values{iName});
    elseif ispref(saved.group, name)
        rmpref(saved.group, name);
    end
end

end

function check_filename_parser()
%CHECK_FILENAME_PARSER Verify every naming variant reduces to one stem.

base = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1";

cases = [ ...
    base + ".czi",                   "raw",       ""; ...
    base + "_proj.tif",              "proj",      ""; ...
    base + "_mid.tif",               "mid",       ""; ...
    base + "_composite.png",         "composite", ""; ...
    base + "_proj_roi.roi",          "proj",      ""; ...
    base + "_proj_values.csv",       "proj",      ""; ...
    base + "_proj_ACxvalues.csv",    "proj",      "ACx"; ...
    base + "_proj_ACx_values.csv",   "proj",      "ACx"];

for iCase = 1:size(cases, 1)
    info = parse_histology_filename(cases(iCase, 1));

    assert(info.isValid, "Failed to parse %s", cases(iCase, 1));
    assert(info.stem == base, "Wrong stem for %s: %s", cases(iCase, 1), info.stem);
    assert(info.variant == cases(iCase, 2), "Wrong variant for %s", cases(iCase, 1));
    assert(info.roi == cases(iCase, 3), "Wrong ROI label for %s", cases(iCase, 1));
end

assert(info.SubjectID == "SUBJ-ID-1174", "Wrong SubjectID");
assert(info.SectionID == "1A", "Wrong SectionID");
assert(info.Hemisphere == "L", "Wrong Hemisphere");
assert(info.Stain == "WFA-PV", "Wrong Stain");

% A name that does not follow the convention must report failure, not raise.
bad = parse_histology_filename("not_a_histology_name.tif");
assert(~bad.isValid, "Malformed name was accepted");

end

function check_roi_keys()
%CHECK_ROI_KEYS An ROI must be keyed by the label in its filenames.
% This is what ties a .roi file to the values.csv beside it once a section can
% hold more than one of each, and what lets a dataset measured before that was
% possible keep working: the macro's unlabelled pair is the section's ROI A.

assert(histology_roi_key("") == "A", "An unlabelled sidecar was not filed under A");
assert(histology_roi_key("   ") == "A", "A blank label was not filed under A");
assert(histology_roi_key(missing) == "A", "A missing label was not filed under A");
assert(histology_roi_key("B") == "B", "A lettered label was renamed");
assert(histology_roi_key("  ACx  ") == "ACx", "A label written by hand was not kept");

base = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1";

cases = [ ...
    base + "_proj_roi.roi",      ""; ...
    base + "_proj_B_roi.roi",    "B"; ...
    base + "_proj_ACx_roi.roi",  "ACx"];

for iCase = 1:size(cases, 1)
    info = parse_histology_filename(cases(iCase, 1));

    assert(info.isValid, "Failed to parse %s", cases(iCase, 1));
    assert(info.stem == base, "Wrong stem for %s: %s", cases(iCase, 1), info.stem);
    assert(info.variant == "proj", "Wrong variant for %s", cases(iCase, 1));
    assert(info.roi == cases(iCase, 2), "Wrong ROI label for %s: %s", ...
        cases(iCase, 1), info.roi);
end

% A new ROI takes the first letter its section is not already using, so the
% keys stay short and a gap left by a deleted ROI is filled rather than
% skipped.
assert(HistologyImageBrowser.nextRoiKey(strings(0, 1)) == "A", ...
    "The first ROI of a section was not A");
assert(HistologyImageBrowser.nextRoiKey(["A"; "B"]) == "C", ...
    "The third ROI of a section was not C");
% A section whose line the macro measured is filed under its region, but its
% .roi is the unlabelled file that A would be written to, so A is not free.
assert(HistologyImageBrowser.nextRoiKey("ACx", "C:/d/sec_proj_roi.roi") == "B", ...
    "A new ROI took the key whose .roi file a region-named ROI holds");
assert(HistologyImageBrowser.nextRoiKey("ACx", "C:/d/sec_proj_ACx_roi.roi") == "A", ...
    "A was passed over though no ROI holds its .roi file");
assert(HistologyImageBrowser.nextRoiKey("ACx", "") == "A", ...
    "A was passed over for an ROI that has no .roi file");
assert(HistologyImageBrowser.nextRoiKey(["A"; "b"]) == "C", ...
    "A key differing only in case was offered, which is the same file on Windows");
assert(HistologyImageBrowser.nextRoiKey(["A"; "C"]) == "B", ...
    "A gap in the letters was not filled");

end

function check_multi_roi_catalog()
%CHECK_MULTI_ROI_CATALOG A section's ROI sidecars must pair up by their label.
% Every file is synthetic, so this runs without a dataset: what it checks is
% that .roi and values.csv files land on the same ROI when they share a label
% and on different ROIs when they do not.

root = string(fullfile(tempdir, "histology_multi_roi_test"));

if isfolder(root)
    rmdir(root, "s");
end

base = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1";
folder = fullfile(root, base);
mkdir(folder);

cleanup = onCleanup(@() rmdir(root, "s"));

geometry = struct("x1", 40, "y1", 90, "x2", 210, "y2", 100, "width", 40);

% ROI A is written the way MACRO_Batch_LineMeasure writes it, with no label at
% all. ROI B carries its key in both filenames. ROI C has a line but was never
% measured, which is still an ROI.
write_line_roi(fullfile(folder, base + "_proj_roi.roi"), geometry);
write_values_csv(fullfile(folder, base + "_proj_values.csv"), (0:9)', ones(10, 1));

write_line_roi(fullfile(folder, base + "_proj_B_roi.roi"), geometry);
write_values_csv(fullfile(folder, base + "_proj_B_values.csv"), (0:9)', 2 * ones(10, 1));

write_line_roi(fullfile(folder, base + "_proj_C_roi.roi"), geometry);

C = build_histology_image_catalog(root);

assert(height(C) == 1, "Expected one section, got %d", height(C));
assert(isequal(C.RoiKeys{1}, ["A"; "B"; "C"]), ...
    "The section's ROIs were not keyed A, B, C: %s", join(C.RoiKeys{1}', ", "));
assert(C.NRois == 3, "Wrong ROI count: %g", C.NRois);
assert(C.ROI == "A, B, C", "The ROI column did not name every ROI: %s", C.ROI);

assert(all(C.RoiPaths{1} ~= ""), "An ROI lost its .roi file");
assert(endsWith(C.RoiValues{1}(1), "_proj_values.csv"), ...
    "A took the wrong values file: %s", C.RoiValues{1}(1));
assert(endsWith(C.RoiPaths{1}(2), "_proj_B_roi.roi"), ...
    "B took the wrong .roi file: %s", C.RoiPaths{1}(2));
assert(endsWith(C.RoiValues{1}(2), "_proj_B_values.csv"), ...
    "B took the wrong values file: %s", C.RoiValues{1}(2));

% An ROI with no profile must be reported as having none rather than
% borrowing one from the ROI beside it.
assert(C.RoiValues{1}(3) == "", "C was given a values file it does not have");
assert(C.NProfiles == 2, "Wrong profile count: %g", C.NProfiles);

end

function check_macro_roi_pairing()
%CHECK_MACRO_ROI_PAIRING One line measured by the Fiji macro must stay one ROI.
% MACRO_Batch_LineMeasure names the values file after the region it was run
% for but always writes the .roi as "<base>_roi.roi", so the two sidecars of a
% single line disagree about their label. Reading them literally would split
% that line into an ROI with no profile and an ROI with no geometry, which is
% what every section measured so far would look like.

root = string(fullfile(tempdir, "histology_macro_pairing_test"));

if isfolder(root)
    rmdir(root, "s");
end

base = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1";
folder = fullfile(root, base);
mkdir(folder);

cleanup = onCleanup(@() rmdir(root, "s"));

write_line_roi(fullfile(folder, base + "_proj_roi.roi"), ...
    struct("x1", 40, "y1", 90, "x2", 210, "y2", 100, "width", 40));
write_values_csv(fullfile(folder, base + "_proj_ACxvalues.csv"), (0:9)', ones(10, 1));

C = build_histology_image_catalog(root);

assert(height(C) == 1, "Expected one section, got %d", height(C));
assert(C.NRois == 1, "One measured line was read as %g ROIs", C.NRois);
assert(C.RoiKeys{1} == "ACx", "The line was not keyed by its profile: %s", C.RoiKeys{1});
assert(C.RoiPaths{1} ~= "" && C.RoiValues{1} ~= "", ...
    "The line lost one of its two sidecars");

% A .roi that carries a label of its own is never reassigned, because the
% label already says which ROI it belongs to.
write_line_roi(fullfile(folder, base + "_proj_B_roi.roi"), ...
    struct("x1", 40, "y1", 170, "x2", 210, "y2", 180, "width", 40));

C = build_histology_image_catalog(root);

assert(isequal(C.RoiKeys{1}, ["B"; "ACx"]), ...
    "A labelled .roi was not kept apart: %s", join(C.RoiKeys{1}', ", "));

end

function check_missing_metadata()
%CHECK_MISSING_METADATA Verify absent plate or profile data is named, not hidden.

full = table("SUBJ-ID-1174", 12, 3, VariableNames = ["SubjectID", "AtlasPlate", "NProfiles"]);
assert(HistologyImageBrowser.missingMetadata(full) == "", ...
    "A fully annotated section was reported as missing metadata");

noPlate = full;
noPlate.AtlasPlate = NaN;
assert(HistologyImageBrowser.missingMetadata(noPlate) == "no atlas plate", ...
    "A missing atlas plate was not reported");

noProfile = full;
noProfile.NProfiles = 0;
assert(HistologyImageBrowser.missingMetadata(noProfile) == "no profile", ...
    "A missing profile was not reported");

neither = noPlate;
neither.NProfiles = 0;
assert(HistologyImageBrowser.missingMetadata(neither) == "no atlas plate, no profile", ...
    "Both missing annotations were not reported together");

end

function check_roi_decoder()
%CHECK_ROI_DECODER Decode a synthetic straight line ROI written to disk.

expected = struct("x1", 189, "y1", 1563, "x2", 1302, "y2", 2022, "width", 600);

roiPath = fullfile(tempdir, "test_line_roi.roi");
write_line_roi(roiPath, expected);
cleanup = onCleanup(@() delete(roiPath));

R = read_imagej_roi(string(roiPath));

assert(R.isValid, "ROI did not decode: %s", R.message);
assert(R.isLine, "ROI was not reported as a line");

% Coordinates come back 1-based, so each is one greater than what was written.
assert(R.x1 == expected.x1 + 1, "Wrong x1: %g", R.x1);
assert(R.y1 == expected.y1 + 1, "Wrong y1: %g", R.y1);
assert(R.x2 == expected.x2 + 1, "Wrong x2: %g", R.x2);
assert(R.y2 == expected.y2 + 1, "Wrong y2: %g", R.y2);
assert(R.strokeWidth == expected.width, "Wrong stroke width: %g", R.strokeWidth);

expectedLength = hypot(expected.x2 - expected.x1, expected.y2 - expected.y1);
assert(abs(R.length - expectedLength) < 1e-6, "Wrong line length: %g", R.length);

missing = read_imagej_roi(fullfile(tempdir, "does_not_exist.roi"));
assert(~missing.isValid, "A missing ROI file was reported as valid");

end

function check_roi_encoder()
%CHECK_ROI_ENCODER Write a line ROI and read the same numbers back out.
% The encoder is what lets a moved line go back to Fiji, so what matters is
% that the round trip is exact and that re-saving an existing ROI keeps the
% fields this toolbox does not manage.

roiPath = fullfile(tempdir, "test_written_roi.roi");
cleanup = onCleanup(@() delete(roiPath));

geometry = struct("x1", 190, "y1", 1564, "x2", 1303, "y2", 2023, "strokeWidth", 994);
write_imagej_roi(string(roiPath), geometry, name = "written_roi");

R = read_imagej_roi(string(roiPath));

assert(R.isValid, "Written ROI did not decode: %s", R.message);
assert(R.isLine, "Written ROI was not a line");
assert(R.x1 == geometry.x1 && R.y1 == geometry.y1, "Start point did not round trip");
assert(R.x2 == geometry.x2 && R.y2 == geometry.y2, "End point did not round trip");
assert(R.strokeWidth == geometry.strokeWidth, "Stroke width did not round trip");
assert(R.name == "written_roi", "ROI name did not round trip: %s", R.name);

% Re-saving with the first file as the template must keep its name while the
% geometry moves, which is what an edit in the browser does.
movedPath = fullfile(tempdir, "test_written_roi_moved.roi");
cleanupMoved = onCleanup(@() delete(movedPath));

moved = geometry;
moved.x2 = geometry.x2 - 100;
moved.strokeWidth = 600;
write_imagej_roi(string(movedPath), moved, template = string(roiPath));

M = read_imagej_roi(string(movedPath));

assert(M.x2 == moved.x2, "Template save did not move the end point");
assert(M.strokeWidth == 600, "Template save did not update the stroke width");
assert(M.name == "written_roi", "Template save did not keep the ROI name");

% Sub-pixel endpoints have to survive as written, since a dragged line is only
% snapped to whole pixels by the browser, not by the format.
fine = struct("x1", 10.5, "y1", 20.25, "x2", 300, "y2", 44, "strokeWidth", 17);
write_imagej_roi(string(movedPath), fine, name = "fine_roi");
F = read_imagej_roi(string(movedPath));

assert(abs(F.x1 - fine.x1) < 1e-4 && abs(F.y1 - fine.y1) < 1e-4, ...
    "Sub-pixel endpoints were not preserved");

end

function check_profile_measurement()
%CHECK_PROFILE_MEASUREMENT Measure a synthetic image with a known answer.
% A horizontal line over a vertical ramp averages to the value at its center
% whatever width it is given, so the band average can be checked exactly.

nRows = 201;
nCols = 301;
img = repmat((1:nRows)', 1, nCols);

roi = struct("x1", 51, "y1", 101, "x2", 251, "y2", 101, "strokeWidth", 41);
P = measure_line_profile(img, roi);

assert(P.hasData, "Nothing was measured: %s", P.message);
assert(P.nSamples == 201, "Expected one sample per pixel, got %d", P.nSamples);
assert(max(abs(P.intensity - 101)) < 1e-9, ...
    "A band centered on a ramp did not average to its middle: %g", max(abs(P.intensity - 101)));

% Uncalibrated pixel data has to report distance in pixels, one per sample.
assert(abs(P.distance(2) - 1) < 1e-9, "Distance was not one pixel per sample");

% A supplied pixel size scales the distance axis and nothing else.
scaled = measure_line_profile(img, roi, pixelSize = 1.6572864);
assert(abs(scaled.distance(2) - 1.6572864) < 1e-9, "Pixel size did not scale the distance axis");
assert(isequal(scaled.intensity, P.intensity), "Pixel size changed the intensities");

% A diagonal line over the same ramp rises linearly, which catches a band
% built off the wrong normal direction.
diagonal = struct("x1", 51, "y1", 51, "x2", 151, "y2", 151, "strokeWidth", 21);
D = measure_line_profile(img, diagonal);
expected = linspace(51, 151, D.nSamples)';

assert(max(abs(D.intensity - expected)) < 1e-6, ...
    "A diagonal band did not follow the ramp: %g", max(abs(D.intensity - expected)));

check_values_csv_round_trip(P);

end

function check_profile_normalization()
%CHECK_PROFILE_NORMALIZATION The rescalings NORMALIZEPROFILES offers.
% Static, so the arithmetic is checked on any machine whether or not the GUI
% checks run, and against numbers whose right answer can be written down.

profiles = struct( ...
    distance = {(10:10:50)'; (100:100:300)'}, ...
    intensity = {(1:5)'; [4; 6; 8]});

% Nothing chosen must return the samples unchanged, and label the axes the way
% the plot has always labelled them.
N = HistologyImageBrowser.normalizeProfiles(profiles);
assert(isequal(N.profiles(1).intensity, (1:5)'), "Raw intensities were rescaled");
assert(isequal(N.profiles(1).distance, (10:10:50)'), "Raw distances were rescaled");
assert(contains(N.yLabel, "intensity"), "The intensity axis lost its label: %s", N.yLabel);

% Per trace, each is scaled by its own range; pooled, both are scaled by the
% range of the two together, which is the difference the scope exists for.
N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "range");
assert(isequal(N.profiles(1).intensity, [0; 0.25; 0.5; 0.75; 1]), ...
    "Per-trace min-max did not map the first trace onto 0-1");
assert(isequal(N.profiles(2).intensity, [0; 0.5; 1]), ...
    "Per-trace min-max did not map the second trace onto 0-1");

N = HistologyImageBrowser.normalizeProfiles(profiles, ...
    Normalization = "range", Scope = "all");
assert(isequal(N.profiles(1).intensity, (0:4)' / 7), ...
    "Pooled min-max did not scale the first trace by the pooled range");
assert(abs(max(N.profiles(2).intensity) - 1) < 1e-12, ...
    "Pooled min-max did not put the brightest sample of the plot at one");
assert(min(N.profiles(1).intensity) < min(N.profiles(2).intensity), ...
    "Pooled min-max lost the offset between the two traces");

% The rest of the intensity mappings, each against its own definition.
N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "baseline");
assert(isequal(N.profiles(2).intensity, [0; 2; 4]), "Baseline was not subtracted");

N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "max");
assert(isequal(N.profiles(2).intensity, 100 * [4; 6; 8] / 8), ...
    "Percent of max did not put the peak at 100");

N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "mean");
assert(abs(mean(N.profiles(1).intensity) - 1) < 1e-12, ...
    "Fold of mean did not put the mean at one");

N = HistologyImageBrowser.normalizeProfiles(profiles, Normalization = "zscore");
assert(abs(mean(N.profiles(1).intensity)) < 1e-12, "Z-score did not center the trace");
assert(abs(std(N.profiles(1).intensity) - 1) < 1e-12, "Z-score did not scale to unit SD");

% Distance is normalized per trace whatever the scope says, so two lines of
% very different length both run 0 to 100.
N = HistologyImageBrowser.normalizeProfiles(profiles, Distance = "percent", Scope = "all");
assert(isequal(N.profiles(1).distance, (0:25:100)'), ...
    "Percent of line did not map the first line onto 0-100");
assert(isequal(N.profiles(2).distance, [0; 50; 100]), ...
    "Percent of line did not map the second line onto 0-100");
assert(contains(N.xLabel, "%"), "The distance axis was not relabelled: %s", N.xLabel);

N = HistologyImageBrowser.normalizeProfiles(profiles, Distance = "start");
assert(isequal(N.profiles(1).distance, (0:10:40)'), "Distances did not start at zero");

% The two axes are independent.
N = HistologyImageBrowser.normalizeProfiles(profiles, ...
    Normalization = "zscore", Distance = "percent");
assert(abs(mean(N.profiles(2).intensity)) < 1e-12, ...
    "Normalizing the distance axis disturbed the intensity axis");
assert(isequal(N.profiles(2).distance, [0; 50; 100]), ...
    "Normalizing the intensity axis disturbed the distance axis");

check_surface_normalization();
check_degenerate_normalization();
check_stale_normalization_code();

end

function check_degenerate_normalization()
%CHECK_DEGENERATE_NORMALIZATION A trace with no range must survive being scaled.
% Dividing by its zero range would return a column of NaN, which draws as
% nothing and reads on screen exactly like a section whose values file is
% missing -- the one outcome a normalization must not produce.

flat = struct(distance = (1:4)', intensity = [7; 7; 7; 7]);

N = HistologyImageBrowser.normalizeProfiles(flat, Normalization = "range");
assert(all(isfinite(N.profiles(1).intensity)), "A flat trace was scaled into non-finite values");
assert(all(N.profiles(1).intensity == 0), "A flat trace did not land on its own baseline");

N = HistologyImageBrowser.normalizeProfiles(flat, Normalization = "zscore");
assert(all(isfinite(N.profiles(1).intensity)), "A flat trace z-scored into non-finite values");

point = struct(distance = 5, intensity = 3);

N = HistologyImageBrowser.normalizeProfiles(point, Distance = "percent");
assert(all(isfinite(N.profiles(1).distance)), ...
    "A single-sample trace has no length, and dividing by it was not guarded");

end

function check_stale_normalization_code()
%CHECK_STALE_NORMALIZATION_CODE A code this release does not offer is dropped.
% Preferences carry these, and a preference file can be hand-edited or written
% by a release that offered a normalization since withdrawn.

profiles = struct(distance = (1:3)', intensity = [2; 4; 6]);

N = HistologyImageBrowser.normalizeProfiles(profiles, ...
    Normalization = "logarithmic", Distance = "furlongs", Scope = "sometimes");

assert(N.normalization == "none", "An unknown normalization was not dropped");
assert(N.distance == "none", "An unknown distance mapping was not dropped");
assert(N.scope == "each", "An unknown scope was not dropped");
assert(isequal(N.profiles(1).intensity, [2; 4; 6]), ...
    "An unknown normalization rescaled the trace anyway");

end

function check_surface_detection()
%CHECK_SURFACE_DETECTION The background-to-signal step DETECT_BRAIN_SURFACE finds.
% Built rather than measured, so the answer can be written down: the profile
% steps out of background at a known sample, and the crossing has to come back
% there whichever way round the line was drawn.

nSamples = 300;
edgeSample = 101;
pixelSize = 2;

distance = (0:nSamples - 1)' * pixelSize;
intensity = synthetic_section_profile(nSamples, edgeSample);

S = detect_brain_surface(distance, intensity);

assert(S.found, "No surface was found in a profile with an obvious edge: %s", S.message);
assert(S.direction == "forward", "The background end was misread as %s", S.direction);
assert(abs(S.index - edgeSample) <= 5, ...
    "The crossing came back at sample %.1f rather than near %d", S.index, edgeSample);
assert(abs(S.distance - (edgeSample - 1) * pixelSize) <= 5 * pixelSize, ...
    "The crossing distance %.1f does not match its sample index", S.distance);
assert(S.confidence == "high", "A clean step was reported as low confidence");
assert(S.background < S.threshold && S.tissue > S.threshold, ...
    "The threshold did not fall between the background and tissue levels");

% Drawn the other way round, the same section has its background at the far
% end. Reading which end that is off the trace is the whole reason the search
% direction is not a convention nobody remembers to follow.
R = detect_brain_surface(distance, flipud(intensity));

assert(R.found, "No surface was found in the reversed profile: %s", R.message);
assert(R.direction == "reverse", "The reversed profile was searched from the wrong end");
assert(abs(R.index - (nSamples + 1 - edgeSample)) <= 5, ...
    "The reversed crossing came back at sample %.1f rather than near %d", ...
    R.index, nSamples + 1 - edgeSample);

% Named directions override the reading, so a caller who knows can say so.
F = detect_brain_surface(distance, flipud(intensity), direction = "forward");
assert(F.direction == "forward", "An explicit direction was not honored");

% A line that never leaves tissue has no surface on it, and saying so is the
% point: a mark guessed off a trace with no edge in it would be worse than
% none, because nothing downstream could tell the two apart.
inside = detect_brain_surface(distance, 200 - 0.2 * (0:nSamples - 1)');
assert(~inside.found, "A surface was invented in a profile with no background in it");
assert(inside.message ~= "", "Nothing was found and no reason was given");

flat = detect_brain_surface(distance, ones(nSamples, 1));
assert(~flat.found, "A surface was found in a flat profile");

% Below eight samples any answer would be decided by one or two of them.
short = detect_brain_surface((1:5)', [1; 1; 9; 9; 9]);
assert(~short.found, "A surface was found in a profile too short to hold one");

% Mismatched inputs are reported rather than thrown, because these come from a
% values file that anything on disk could have written.
ragged = detect_brain_surface((1:10)', (1:5)');
assert(~ragged.found, "Mismatched distance and intensity were not refused");

% What a cortical line actually looks like: slide, a dim rim at the pia, and
% then a slow climb to bright layers far inside. The mark belongs on the rim.
% A split between the trace's two levels puts it on the climb instead, a few
% hundred samples deep, which is the failure this shape is here to catch.
nCortex = 1300;
cortexEdge = 101;

cortex = synthetic_cortex_profile(nCortex, cortexEdge);

C = detect_brain_surface((0:nCortex - 1)', cortex, Background = 0);

assert(C.found, "No surface was found on a cortical profile: %s", C.message);
assert(C.backgroundSource == "caller", "The background passed in was not the one used");
assert(abs(C.index - cortexEdge) <= 5, ...
    "The cortical surface came back at sample %.1f rather than near %d, on the layers " + ...
    "rather than at the pia", C.index, cortexEdge);

% Measured against the slide, a line that never leaves tissue never comes down
% to background at either end, however dim one end of it is.
tissueOnly = cortex(cortexEdge + 50:end);
indoors = detect_brain_surface((0:numel(tissueOnly) - 1)', tissueOnly, Background = 0);
assert(~indoors.found, "A surface was found on a line lying wholly in tissue");
assert(contains(indoors.message, "inside tissue"), ...
    "A line lying in tissue was refused for the wrong reason: %s", indoors.message);

end

function check_image_background()
%CHECK_IMAGE_BACKGROUND The slide level IMAGE_BACKGROUND reads off the darkest
% part of an image.
% The point of averaging blocks before picking the darkest is that a noisy
% slide comes back at its mean, where a profile averaged across a band will sit,
% rather than at the low tail its darkest single pixels are. The noise is a
% fixed pattern rather than RANDN, so the check gives the same answer on every
% machine and every run.

[cols, rows] = meshgrid(1:400, 1:300);

noise = 20 * sin(7.3 * rows + 3.1 * cols) .* cos(2.9 * rows - 5.7 * cols);

img = 100 + noise;
img(:, 151:end) = img(:, 151:end) + 400;

level = image_background(img);

assert(abs(level - 100) < 3, ...
    "The slide came back at %.1f rather than near its mean of 100", level);
assert(min(img(:)) < 90, "The noise pattern is too weak to test anything");

% A background-subtracted page has a slide of zero, and must say so.
subtracted = max(img - 100, 0);
subtracted(:, 1:150) = 0;

assert(image_background(subtracted) == 0, "A zero slide did not read as zero");

% Colour planes are averaged, as MEASURE_LINE_PROFILE averages them.
rgb = cat(3, img, img, img);
assert(abs(image_background(rgb) - level) < 1e-9, "An RGB page read differently from its plane");

% Smaller than one block is not an error.
assert(image_background(magic(4)) == 1, "An image smaller than a block was not read pixel by pixel");

end

function intensity = synthetic_cortex_profile(nSamples, edgeSample)
%SYNTHETIC_CORTEX_PROFILE A line from the slide across the pia into cortex.
% Zero outside, as on a background-subtracted projection. Inside, a rim that
% fades over a dozen samples on top of layers that start dim and brighten
% slowly with depth, as far as the band reaches. The ripple is deterministic.

index = (1:nSamples)';

depth = index - edgeSample;
inside = depth >= 0;

intensity = zeros(nSamples, 1);
intensity(inside) = 20 + 230 * min(depth(inside) / 600, 1) .^ 2 + 30 * exp(-depth(inside) / 12);

intensity(inside) = intensity(inside) + 0.5 * sin(index(inside));

end

function intensity = synthetic_section_profile(nSamples, edgeSample)
%SYNTHETIC_SECTION_PROFILE A line that starts off the section and runs into it.
% Background, a step at EDGESAMPLE, then a slow falloff into the depth of the
% cortex, which is the shape these profiles actually have. The ripple stands in
% for sample noise and is deterministic, so the check gives the same answer on
% every machine and every run.

index = (1:nSamples)';

intensity = 10 * ones(nSamples, 1);

inside = index >= edgeSample;
intensity(inside) = 200 - 0.2 * (index(inside) - edgeSample);

intensity = intensity + 0.5 * sin(index);

end

function check_surface_mark_files()
%CHECK_SURFACE_MARK_FILES The sidecar a brain surface is stored in.
% The mark lives beside the .roi rather than inside it, so what is checked is
% the pairing of the two paths, the round trip, and -- the part that is easy to
% get wrong -- clearing a mark by removing the file rather than writing an
% empty one.

roiPath = string(tempname) + "_proj_roi.roi";
markPath = surface_mark_path(roiPath);

assert(markPath == erase(roiPath, ".roi") + "_surface.json", ...
    "The sidecar was not named after its ROI: %s", markPath);
assert(surface_mark_path("") == "", "A missing ROI path produced a sidecar path anyway");

cleanup = onCleanup(@() delete_if_present(markPath)); %#ok<NASGU>

% Nothing on disk yet, which has to read as "no mark" rather than as an error.
M = read_surface_mark(markPath);
assert(~M.isValid, "An absent sidecar was read as a mark");
assert(M.message ~= "", "An absent sidecar gave no reason");

geometry = struct( ...
    "x1", 100, "y1", 200, "x2", 700, "y2", 260, ...
    "surface", 123.5, ...
    "surfaceSource", "auto");

info = write_surface_mark(markPath, geometry);
assert(info.written, "The sidecar was not written");
assert(isfile(markPath), "WRITE_SURFACE_MARK reported a write but left no file");

M = read_surface_mark(markPath);
assert(M.isValid, "The written sidecar did not read back: %s", M.message);
assert(abs(M.offset - geometry.surface) < 1e-9, ...
    "The offset came back as %.6f rather than %.6f", M.offset, geometry.surface);
assert(M.x1 == geometry.x1 && M.y2 == geometry.y2, ...
    "The line the mark was made against did not survive the round trip");
assert(M.source == "auto", "The mark source came back as ""%s""", M.source);

% Clearing has to leave the section in the state it was in before it was ever
% marked, which is no file at all: a sidecar saying nothing would be a third
% state for everything downstream to distinguish.
geometry.surface = NaN;
info = write_surface_mark(markPath, geometry);

assert(~info.written, "Clearing a mark reported a write");
assert(~isfile(markPath), "Clearing a mark left the sidecar behind");

% A file that is not a mark must not throw when it is read: these sit in a data
% folder beside files written by Fiji and by hand.
fid = fopen(markPath, "w");
fprintf(fid, "not json at all");
fclose(fid);

M = read_surface_mark(markPath);
assert(~M.isValid, "A damaged sidecar was read as a mark");
assert(M.message ~= "", "A damaged sidecar gave no reason");

end

function check_roi_crop()
%CHECK_ROI_CROP Cut an image down to a line ROI's band, and turn it upright.
% Two ramps, one per page, make every pixel say where it came from: page 1
% holds 10*x and page 2 holds 10*y. So the crop can be checked for which
% pixels it took, which way it was turned, and that it was not mirrored.

folder = string(tempname);
mkdir(folder);
cleanup = onCleanup(@() rmdir(folder, "s")); %#ok<NASGU>

nRows = 120;
nCols = 200;
rampX = uint16(repmat(10 * (1:nCols), nRows, 1));
rampY = uint16(repmat(10 * (1:nRows)', 1, nCols));

pixelSize = 1.6572864;
description = sprintf("ImageJ=1.54f\nimages=2\nchannels=2\nslices=1\nunit=um\n");
imagePath = fullfile(folder, "sec_proj.tif");

imwrite(rampX, imagePath, "tif", Description = description, ...
    Resolution = 1 / pixelSize, Compression = "none");
imwrite(rampY, imagePath, "tif", WriteMode = "append", Description = description, ...
    Resolution = 1 / pixelSize, Compression = "none");

roi = struct("x1", 41, "y1", 61, "x2", 141, "y2", 61, "strokeWidth", 11, "surface", 20);

% Unrotated, the crop is the band's bounding box cut straight out: the same
% pixels, every page, in the same class and calibration.
C = crop_roi_image(imagePath, roi);

assert(C.outputPath == fullfile(folder, "sec_proj_roiCropped.tif"), ...
    "The crop was not saved beside the original with the default suffix: %s", C.outputPath);
assert(numel(imfinfo(C.outputPath)) == 2, "Not every page was cropped");

a = imread(C.outputPath, 1);
b = imread(C.outputPath, 2);

assert(isa(a, "uint16"), "The crop came back as %s rather than uint16", class(a));
assert(isequal(a, rampX(56:66, 41:141)) && isequal(b, rampY(56:66, 41:141)), ...
    "The unrotated crop is not the band's pixels unchanged");
assert(isequal(C.bounds, [41 56 101 11]), "Bounds came back as %s", mat2str(C.bounds));
assert(isequal(C.surfacePoint, [21 6]), ...
    "The surface mark landed at %s in the crop", mat2str(C.surfacePoint));

cal = imagej_pixel_size(C.outputPath);
assert(cal.isCalibrated && cal.unit == "um" && abs(cal.pixelSize - pixelSize) < 1e-6, ...
    "The crop lost the original's calibration");

% ImageJ takes an "images=" line to mean that the pages have no directories
% between them, and would read page 2 of the crop from the wrong place.
for page = reshape(imfinfo(C.outputPath), 1, [])
    lines = splitlines(string(page.ImageDescription));
    assert(~any(startsWith(lines, "images=")), "The crop's description kept its ""images="" line");
    assert(all(ismember(["unit=um", "channels=2"], lines)), ...
        "The crop's description lost its unit or channels: %s", page.ImageDescription);
end

% An existing crop is not replaced unless asked.
threw = false;

try
    crop_roi_image(imagePath, roi);
catch ME
    threw = ME.identifier == "crop_roi_image:exists";
end

assert(threw, "An existing crop was overwritten without overwrite = true");

% Rotated, the line runs down the crop from its start: row k is sample k of
% the profile, so page 1 climbs 10*x down the rows. Across, the band's upper
% edge (lower y) ends up on the right, which is a quarter turn clockwise and
% not its mirror image.
R = crop_roi_image(imagePath, roi, rotate = true, overwrite = true);

a = imread(R.outputPath, 1);
b = imread(R.outputPath, 2);

assert(isequal(size(a), [101 11]), "The rotated crop is %s", mat2str(size(a)));
assert(all(a == uint16(10 * (41:141)'), "all"), "Rows do not run along the line from its start");
assert(all(b(:, 1) == 660) && all(b(:, end) == 560), "The rotated crop is mirrored");
assert(isequal(R.surfacePoint, [6 21]), ...
    "The surface mark landed at %s in the rotated crop", mat2str(R.surfacePoint));

P = measure_line_profile(double(rampX), roi);
assert(max(abs(mean(double(a), 2) - P.intensity)) < 1e-9, ...
    "The rows of the rotated crop do not average to the measured profile");

% surfaceAt = "end" turns the line around.
E = crop_roi_image(imagePath, roi, rotate = true, surfaceAt = "end", suffix = "_end");
a = imread(E.outputPath, 1);

assert(a(1, 1) == 1410 && a(end, 1) == 410, "surfaceAt = ""end"" did not put the line's end on top");
assert(isequal(E.surfacePoint, [6 81]), ...
    "The surface mark measured from the end landed at %s", mat2str(E.surfacePoint));

% At an angle the samples are interpolated and rounded back to uint16, so the
% row means follow the profile to within half a count.
slanted = struct("x1", 30, "y1", 20, "x2", 150, "y2", 100, "strokeWidth", 7);
D = crop_roi_image(imagePath, slanted, rotate = true, suffix = "_slanted");
P = measure_line_profile(double(rampX), slanted);

assert(D.nOutside == 0, "A band inside the image reported samples outside it");
assert(max(abs(mean(double(imread(D.outputPath, 1)), 2) - P.intensity)) <= 0.5, ...
    "The rows of a slanted crop do not follow the measured profile");

% Padding past the image edge is filled and counted rather than invented;
% unrotated, it is clipped to the image instead.
edge = struct("x1", 3, "y1", 61, "x2", 50, "y2", 61, "strokeWidth", 5);
O = crop_roi_image(imagePath, edge, rotate = true, padding = 5, suffix = "_padded");
a = imread(O.outputPath, 1);

assert(isequal(size(a), [58 15]), "The padded crop is %s", mat2str(size(a)));
assert(O.nOutside == 45 && all(a(1:3, :) == 0, "all"), ...
    "Samples past the image edge were not filled: %d reported", O.nOutside);

U = crop_roi_image(imagePath, edge, padding = 5, suffix = "_clipped");
assert(isequal(U.bounds, [1 54 55 15]), "The padded crop was not clipped: %s", mat2str(U.bounds));

% A .roi path reads the same line and the sidecar's surface mark. The crop is
% checked against the image, because C's file was replaced by the rotated crop.
roiPath = fullfile(folder, "sec_proj_roi.roi");
write_imagej_roi(roiPath, roi);
write_surface_mark(surface_mark_path(roiPath), roi);

F = crop_roi_image(imagePath, roiPath, suffix = "_file");
assert(isequal(imread(F.outputPath, 1), rampX(56:66, 41:141)) && ...
    isequal(imread(F.outputPath, 2), rampY(56:66, 41:141)), ...
    "Cropping from the .roi file cut different pixels");
assert(isequal(F.surfacePoint, C.surfacePoint), "The sidecar's surface mark was not read");

end

function delete_if_present(filePath)
%DELETE_IF_PRESENT Remove a file the check may or may not have left behind.

if isfile(filePath)
    delete(filePath);
end

end

function check_surface_normalization()
%CHECK_SURFACE_NORMALIZATION Lining traces up on the brain surface they carry.
% The alignment this whole mark exists for, and the fallback that keeps it
% honest: a trace with no mark is put on its own line start and counted, rather
% than being left where it was and reading as though it had been aligned.

profiles = struct( ...
    distance = {(0:10:100)'; (0:10:100)'; (0:10:100)'}, ...
    intensity = {(1:11)'; (1:11)'; (1:11)'}, ...
    surface = {30; 70; NaN});

N = HistologyImageBrowser.normalizeProfiles(profiles, Distance = "surface");

assert(N.profiles(1).distance(1) == -30, ...
    "The first trace was not shifted onto its own surface");
assert(N.profiles(2).distance(1) == -70, ...
    "The second trace was not shifted onto its own surface");
assert(N.profiles(1).distance(4) == 0 && N.profiles(2).distance(8) == 0, ...
    "The marked surfaces did not land on zero");
assert(N.profiles(1).surface == 0 && N.profiles(2).surface == 0, ...
    "The surface marks were not moved with the axis they are on");
assert(isnan(N.profiles(3).surface), "An unmarked trace was given a surface mark");

% Unmarked falls back on the line start, which is the axis it already had.
assert(N.profiles(3).distance(1) == 0, ...
    "An unmarked trace was not put on its own line start");
assert(N.nUnmarked == 1, "Expected one unmarked trace, counted %d", N.nUnmarked);
assert(contains(N.xLabel, "surface"), "The distance axis was not relabelled: %s", N.xLabel);

% A trace built by a caller that knows nothing about surfaces has no field at
% all, which has to mean the same thing as an unmarked one rather than throw.
plain = struct(distance = (0:10:50)', intensity = (1:6)');
N = HistologyImageBrowser.normalizeProfiles(plain, Distance = "surface");

assert(N.nUnmarked == 1, "A trace with no surface field was not counted as unmarked");
assert(N.profiles(1).distance(1) == 0, "A trace with no surface field was not shifted to zero");

% Nothing but the distance axis moves, and the other mappings ignore the mark.
N = HistologyImageBrowser.normalizeProfiles(profiles, ...
    Distance = "percent", Normalization = "range");
assert(N.nUnmarked == 0, "A mapping that needs no mark counted unmarked traces");
assert(N.profiles(1).distance(end) == 100, ...
    "Percent of line stopped working once surfaces were in the traces");
assert(abs(N.profiles(1).surface - 30) < 1e-9 && abs(N.profiles(2).surface - 70) < 1e-9, ...
    "The surface marks were not put on the percent axis");

% An axis that neither starts at zero nor is 100 long, where a mark left behind
% cannot pass for one that was moved.
offset = struct(distance = (50:10:250)', intensity = (1:21)', surface = 100);
N = HistologyImageBrowser.normalizeProfiles(offset, Distance = "start");
assert(N.profiles.surface == 50, "The mark did not follow the line start");
N = HistologyImageBrowser.normalizeProfiles(offset, Distance = "percent");
assert(abs(N.profiles.surface - 25) < 1e-9, "The mark did not follow the percent axis");
N = HistologyImageBrowser.normalizeProfiles(offset);
assert(N.profiles.surface == 100, "The mark moved on an axis that did not");

end

function check_surface_marking(rootPath, metadataCSV)
%CHECK_SURFACE_MARKING Placing, moving, and clearing a brain surface in the GUI.
% Nothing is saved: this can run against the real dataset, so it stops short of
% the write exactly as CHECK_ROI_EDITING does, and leaves the edit reverted.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app)); %#ok<NASGU>

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);

require_data(~isempty(editable), ...
    "no section with a line ROI file on disk");

app.MaxTilesField.Value = 1;
app.ShowSurfaceCheck.Value = true;
app.CatalogTable.Selection = editable;
app.onSelectionChanged();

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false)); %#ok<NASGU>

assert(app.RoiEditStem == app.View.Stem(editable), "Editing did not start on the selected section");

% An ROI that came off disk keeps whatever mark it has. Opening an edit on one
% must not turn it into an unsaved change, which is what an automatic detect on
% every edit session would have done.
assert(~app.RoiEditDirty, "Opening an edit on an existing ROI marked it unsaved");

app.onClearSurface();

assert(~isfinite(app.RoiEditGeom.surface), "Clearing the mark left one behind");
assert(app.ClearSurfaceButton.Enable == "off", "Clear stayed live with nothing to clear");
assert(isempty(surface_marks(app)), "A tick was drawn for a line with no mark");

% Placed by hand, on the line, wherever the click lands. The projection is what
% makes a click near the line mean a depth along it.
G = app.RoiEditGeom;
lineLength = hypot(G.x2 - G.x1, G.y2 - G.y1);
unit = [G.x2 - G.x1, G.y2 - G.y1] / lineLength;
normal = [-unit(2), unit(1)];

target = 0.4 * lineLength;
click = [G.x1, G.y1] + target * unit + 25 * normal;

app.onSurfaceEditChanged(click, true);

assert(abs(app.RoiEditGeom.surface - target) < 1e-6, ...
    "A point 25 px off the line did not project onto it at %.1f, got %.1f", ...
    target, app.RoiEditGeom.surface);
assert(app.RoiEditDirty, "Marking the surface did not mark the edit unsaved");
assert(app.ClearSurfaceButton.Enable == "on", "Clear stayed grey with a mark to clear");

% A drag past either end stops at the end rather than running off the line,
% because the profile only exists between them.
app.onSurfaceEditChanged([G.x1, G.y1] - 500 * unit, true);
assert(app.RoiEditGeom.surface == 0, "A mark dragged past the start did not stop at it");

app.onSurfaceEditChanged([G.x2, G.y2] + 500 * unit, true);
assert(abs(app.RoiEditGeom.surface - lineLength) < 1e-6, ...
    "A mark dragged past the end did not stop at it");

app.onSurfaceEditChanged(click, true);

% The mark has to be readable off the tile and off the plot, and both follow
% the one switch.
point = HistologyImageBrowser.surfacePoint(app.RoiEditGeom);
assert(~isempty(point), "A marked line produced no surface point");
assert(abs(dot(point - [G.x1, G.y1], normal)) < 1e-6, "The surface point came off the line");

assert(~isempty(surface_marks(app)), "The marked surface was not ticked on the tile");
assert(~isempty(surface_rules(app)), "The marked surface was not ruled on the profile plot");

% The one overlay switch drawn in two places, so it has to reach both. Through
% the key rather than the callback, because RUNSHORTCUT is the route that could
% most easily have been left redrawing only the tiles.
app.runShortcut("toggleSurfaceOverlay");
assert(~app.ShowSurfaceCheck.Value, "The shortcut did not turn the marks off");
assert(isempty(surface_marks(app)), "The tick stayed on the tile with its switch off");
assert(isempty(surface_rules(app)), "The rule stayed on the plot with its switch off");

app.runShortcut("toggleSurfaceOverlay");
assert(app.ShowSurfaceCheck.Value, "The shortcut did not turn the marks back on");
assert(~isempty(surface_marks(app)), "The tick did not come back with its switch on");
assert(~isempty(surface_rules(app)), "The rule did not come back with its switch on");

% The profile the plot draws carries the mark on its own distance axis, which
% is what the alignment on that plot is done with.
P = app.readProfile(app.editedRow());
assert(P.hasData, "The edited section lost its profile");
assert(isfinite(P.surface), "The profile did not carry the brain surface mark");

expected = P.distance(1) + (app.RoiEditGeom.surface / lineLength) * ...
    (P.distance(end) - P.distance(1));
assert(abs(P.surface - expected) < 1e-6, ...
    "The mark landed at %.3f on the distance axis rather than %.3f", P.surface, expected);

% Aligning on it puts the surface at zero, which is the whole claim.
N = HistologyImageBrowser.normalizeProfiles( ...
    struct(distance = P.distance, intensity = P.intensity, surface = P.surface), ...
    Distance = "surface");
assert(abs(interp1(P.distance, N.profiles(1).distance, P.surface)) < 1e-6, ...
    "Aligning on the surface did not put it at zero");

% The plot itself has to survive the alignment, which is the one path that
% reads a field READ_TRACES has to have put on every trace.
app.ProfileDistanceDropDown.Value = "surface";
app.onProfileOptionChanged();

assert(~isempty(findobj(app.ProfileAxes, Type = "line")), ...
    "Aligning on the brain surface left the profile plot empty");

rules = surface_rules(app);
assert(~isempty(rules) && all(abs([rules.Value]) < 1e-6), ...
    "The surface rule was not drawn at zero on the axis aligned to it");

app.ProfileDistanceDropDown.Value = "none";
app.onProfileOptionChanged();

% Detection runs off the profile under the line, and either finds an edge or
% says it did not; both are acceptable against an arbitrary dataset, and
% neither may throw or leave the mark half set.
app.onDetectSurface();

if isfinite(app.RoiEditGeom.surface)
    assert(app.RoiEditGeom.surface >= 0 && app.RoiEditGeom.surface <= lineLength, ...
        "Detection put the surface off the line at %.1f", app.RoiEditGeom.surface);
    assert(app.RoiEditGeom.surfaceSource ~= "", ...
        "A placed mark was recorded with no source");
end

% Back to the file, mark and all, with nothing written.
app.onRevertRoiEdits();

assert(~app.RoiEditDirty, "Revert left the edit marked unsaved");

end

function marks = surface_marks(app)
%SURFACE_MARKS The brain surface ticks now drawn across the tiles.

marks = findobj(app.ImagePanel, Tag = "roiOverlay", UserData = "roiSurfaceMark");

end

function rules = surface_rules(app)
%SURFACE_RULES The brain surface rules now drawn on the profile plot.

rules = findobj(app.ProfileAxes, Type = "constantline");

end

function check_values_csv_round_trip(P)
%CHECK_VALUES_CSV_ROUND_TRIP The written CSV must read back as a values file.

csvPath = fullfile(tempdir, "test_values.csv");
cleanup = onCleanup(@() delete(csvPath));

write_values_csv(string(csvPath), P.distance, P.intensity);

T = readtable(csvPath);

assert(height(T) == P.nSamples, "Wrote %d rows for %d samples", height(T), P.nSamples);
assert(all(ismember(["distance_pixel_index", "intensity"], string(T.Properties.VariableNames))), ...
    "The CSV does not carry the column names the pipeline reads");
assert(max(abs(T.intensity - P.intensity)) < 1e-3, "Intensities lost too much precision");
assert(max(abs(T.distance_pixel_index - P.distance)) < 1e-3, "Distances lost too much precision");

end

function write_line_roi(roiPath, geometry)
%WRITE_LINE_ROI Write a minimal ImageJ straight line ROI file.

bytes = zeros(1, 128, "uint8");
bytes(1:4) = uint8('Iout');
bytes(5:6) = be_bytes_int16(228);       % version
bytes(7) = 3;                           % type: line

bytes(9:10) = be_bytes_int16(min(geometry.y1, geometry.y2));    % top
bytes(11:12) = be_bytes_int16(min(geometry.x1, geometry.x2));   % left
bytes(13:14) = be_bytes_int16(max(geometry.y1, geometry.y2));   % bottom
bytes(15:16) = be_bytes_int16(max(geometry.x1, geometry.x2));   % right

bytes(19:22) = be_bytes_single(geometry.x1);
bytes(23:26) = be_bytes_single(geometry.y1);
bytes(27:30) = be_bytes_single(geometry.x2);
bytes(31:34) = be_bytes_single(geometry.y2);
bytes(35:36) = be_bytes_int16(geometry.width);

fid = fopen(roiPath, "w");
assert(fid > 0, "Could not write the test ROI file");
closeFile = onCleanup(@() fclose(fid));
fwrite(fid, bytes, "uint8");

end

function b = be_bytes_int16(value)
%BE_BYTES_INT16 Big-endian bytes for a 16-bit integer.

b = fliplr(typecast(int16(value), "uint8"));

end

function b = be_bytes_single(value)
%BE_BYTES_SINGLE Big-endian bytes for a 32-bit float.

b = fliplr(typecast(single(value), "uint8"));

end

function check_catalog(rootPath, metadataCSV)
%CHECK_CATALOG Build the catalog and verify its basic invariants.

C = build_histology_image_catalog(rootPath);

assert(height(C) > 0, "Catalog is empty");
assert(all(C.Stem ~= ""), "Catalog contains a blank stem");
assert(numel(unique(C.Stem)) == height(C), "Catalog contains duplicate stems");

hasProfile = C.NProfiles > 0;

for iRow = find(hasProfile)'
    paths = C.ValuesPaths{iRow};
    assert(numel(paths) == C.NProfiles(iRow), ...
        "Profile count disagrees with the stored values paths");
    assert(all(isfile(paths)), "A recorded values path does not exist");
end

if metadataCSV ~= "" && isfile(metadataCSV)
    S = combine_values_csv(rootPath, metadataCSV = metadataCSV, continueOnError = true);
    Cm = build_histology_image_catalog(rootPath, metadataTable = S.metadata.table);

    assert(height(Cm) >= height(C), "Joining the tracker lost catalog rows");
    assert(any(Cm.InTracker), "No catalog row matched the tracker");
end

end

function check_gui(rootPath, metadataCSV)
%CHECK_GUI Launch the browser, exercise filtering, and render a selection.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

assert(height(app.Catalog) > 0, "Browser loaded an empty catalog");
assert(height(app.View) == height(app.Catalog), "Filters were active on load");
assert(~isempty(app.Selection), "Nothing was selected after loading");

skipped = strings(0, 1);

check_dataset_menu(app, rootPath, metadataCSV);
check_open_root_button(app, rootPath);
check_button_icons(app);
skipped = run_part(skipped, "toolbar", ...
    @() check_toolbar(app));

% Filtering to a single subject must narrow the view.
subject = app.Catalog.SubjectID(find(app.Catalog.SubjectID ~= "", 1));
app.SubjectList.Value = cellstr(subject);
app.applyFilters();

assert(height(app.View) > 0, "Filtering by subject removed every row");
assert(all(app.View.SubjectID == subject), "Subject filter let other subjects through");

app.onResetFilters();
assert(height(app.View) == height(app.Catalog), "Reset did not restore every row");

% Selecting several rows must draw one tile per row, up to the tile cap.
app.ProfileOnlyCheck.Value = true;
app.applyFilters();

nWanted = min(4, height(app.View));
app.MaxTilesField.Value = nWanted;
app.CatalogTable.Selection = 1:nWanted;
app.onSelectionChanged();

assert(isvalid(app.ImageLayout), "No tiled layout was created");
assert(numel(app.ImageLayout.Children) == nWanted, ...
    "Expected %d tiles, found %d", nWanted, numel(app.ImageLayout.Children));

% Export View offers a name made of what is on screen.
exportName = app.exportViewName();
shown = app.selectedRows();
assert(contains(exportName, shown.SubjectID(1)) && contains(exportName, shown.SectionID(1)), ...
    "The export name does not give the subject and section: %s", exportName);
assert(isempty(regexp(exportName, '[<>:"/\\|?*]', "once")), ...
    "The export name is not a legal file name: %s", exportName);

% The overlay must reach the image as a shaded patch.
assert(~isempty(findobj(app.ImageLayout, "Type", "patch")), ...
    "No intensity overlay was drawn");

% Profiles must come from the combiner output rather than a re-read.
rows = app.selectedRows();
P = app.readProfile(rows(1, :));
assert(P.hasData, "No profile data for a section that reports one");

skipped = run_part(skipped, "unannotated section", ...
    @() check_unannotated_section_renders(app));
skipped = run_part(skipped, "profile layouts", ...
    @() check_profile_layouts(app));
skipped = run_part(skipped, "open in figure", ...
    @() check_open_in_figure(app));
skipped = run_part(skipped, "profile normalization", ...
    @() check_profile_normalization_plot(app));
skipped = run_part(skipped, "stain colormap", ...
    @() check_stain_colormap(app));
check_roi_names(app);
skipped = run_part(skipped, "ROI editing", ...
    @() check_roi_editing(app));

skip_parts(skipped);

end

function check_roi_names(app)
%CHECK_ROI_NAMES Naming an ROI key must rename it everywhere and outlive the
% session. The names are what makes a second line across a section readable as
% a region rather than as a letter, so they have to reach the overlay and the
% legend, and they have to be there again next time the browser opens.

savedPrefs = snapshot_roi_name_prefs();
savedNames = struct(keys = app.RoiNameKeys, labels = app.RoiNameLabels);
restore = onCleanup(@() restore_roi_names(app, savedNames, savedPrefs));

% Started from no names at all, so what this checks does not depend on which
% regions the person running it happens to have named already.
app.RoiNameKeys = strings(0, 1);
app.RoiNameLabels = strings(0, 1);

% Named on a section that has the key, so the dropdown and the tile both have to
% show the name. The name is no region key of the dataset, so finding it on
% screen can only come from the renaming.
app.onResetFilters();
index = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);
assert(~isempty(index), "The dataset has no section with a line ROI to name");

select_row(app, index);
row = app.selectedRows();
keys = app.roiKeysForRow(row);
key = keys(find(arrayfun(@(k) app.roiForRow(row, k).isLine, keys), 1));
assert(isscalar(key), "The section with a .roi file has no line that reads");

app.setRoiName(key, "Layer4X");

assert(app.roiName(key) == "Layer4X", "%s was not renamed", key);
assert(app.roiName(key + "2") == key + "2", "An unnamed key stopped standing for itself");

% Written and read back, because a name belongs to the study rather than to
% one sitting with the browser.
app.savePreferences();
app.RoiNameKeys = strings(0, 1);
app.RoiNameLabels = strings(0, 1);
app.loadPreferences();

assert(app.roiName(key) == "Layer4X", "The ROI name did not survive preferences");

% The dropdown names the ROI and still carries the key, which is what says
% which files an edit would write.
app.updateRoiEditControls();
assert(any(contains(string(app.RoiSelectDropDown.Items), "Layer4X")), ...
    "The renamed ROI was not offered by name: %s", ...
    join(string(app.RoiSelectDropDown.Items), " | "));

% The tile has to carry it too, on the section that is actually on screen.
select_row(app, index);
captions = string({findobj(app.ImagePanel, Type = "text", Tag = "roiOverlay").String});

assert(any(captions == "Layer4X"), ...
    "The renamed ROI was not captioned on the tile, which has %d label(s)", numel(captions));

% Clearing a name puts the key back to standing for itself, and stores
% nothing rather than storing a blank.
app.setRoiName(key, "");

assert(app.roiName(key) == key, "Clearing a name did not restore the key");
assert(~ismember(key, app.RoiNameKeys), "A cleared name was stored as a blank");

end

function saved = snapshot_roi_name_prefs()
%SNAPSHOT_ROI_NAME_PREFS Record the saved ROI names as they stand.
% This check writes preferences to prove they survive a round trip, so it has
% to put the real ones back afterwards.

group = char(HistologyImageBrowser.PrefGroup);
names = ["RoiNameKeys", "RoiNameLabels"];

saved = struct(group = group, names = names, existed = false(size(names)), ...
    values = {cell(size(names))});

for iName = 1:numel(names)
    saved.existed(iName) = ispref(group, char(names(iName)));

    if saved.existed(iName)
        saved.values{iName} = getpref(group, char(names(iName)));
    end
end

end

function restore_roi_names(app, savedNames, savedPrefs)
%RESTORE_ROI_NAMES Put both the browser and the preferences back as they were.

app.RoiNameKeys = savedNames.keys;
app.RoiNameLabels = savedNames.labels;

for iName = 1:numel(savedPrefs.names)
    name = char(savedPrefs.names(iName));

    if savedPrefs.existed(iName)
        setpref(savedPrefs.group, name, savedPrefs.values{iName});
    elseif ispref(savedPrefs.group, name)
        rmpref(savedPrefs.group, name);
    end
end

end

function check_dataset_menu(app, rootPath, metadataCSV)
%CHECK_DATASET_MENU The Dataset menu carries the paths the load ran with.
% They are no longer shown in edit fields, so the menu labels and the window
% title are the only place the user can read them back.

assert(isvalid(app.DatasetMenu), "No Dataset menu was built");
assert(app.RootPath == rootPath, "The Dataset menu lost the root folder");
assert(contains(app.Fig.Name, rootPath), "The window title does not name the root folder");
assert(startsWith(app.RootFolderMenu.Text, "Root Folder:"), ...
    "The root folder item was not labelled: %s", app.RootFolderMenu.Text);

if metadataCSV == ""
    assert(app.ClearMetadataMenu.Enable == "off", ...
        "Clearing the tracker was offered with no tracker loaded");
    return
end

assert(app.MetadataPath == metadataCSV, "The Dataset menu lost the tracker CSV");
assert(app.ClearMetadataMenu.Enable == "on", "Clearing the loaded tracker was not offered");

end

function check_stain_colormap(app)
%CHECK_STAIN_COLORMAP The colormap chosen for a stain comes back with it.
% Which colormaps the lists offer does not matter here, only that a choice made
% while one stain is on screen is restored when that stain returns.

app.onResetFilters();

stains = unique(app.View.Stain(app.View.Stain ~= ""));

require_data(~isempty(stains), ...
    "no section with a stain");

list = app.ColormapDropDowns(1);
choices = string(list.Items);
rows = find(app.View.Stain == stains(1));

% Pick a colormap for the stain, then move the list without telling the browser,
% so only the remembered choice can put it back.
select_row(app, rows(1));
list.Value = choices(1);
app.onColormapChanged(1);

list.Value = choices(end);
select_row(app, rows(min(2, numel(rows))));

assert(string(list.Value) == choices(1), ...
    "Stain %s came back in %s rather than %s", stains(1), ...
    string(list.Value), choices(1));

require_data(numel(stains) >= 2, ...
    "fewer than two stains");

% A second stain keeps its own choice rather than inheriting the first.
other = find(app.View.Stain == stains(2), 1);

select_row(app, other);
list.Value = choices(end);
app.onColormapChanged(1);

select_row(app, rows(1));
assert(string(list.Value) == choices(1), ...
    "Stain %s lost its colormap to stain %s", stains(1), stains(2));

% A selection spanning both stains belongs to neither, so a colormap chosen
% there must leave both remembered choices alone.
app.CatalogTable.Selection = sort([rows(1) other]);
app.onSelectionChanged();
list.Value = choices(2);
app.onColormapChanged(1);

select_row(app, rows(1));
assert(string(list.Value) == choices(1), ...
    "A mixed selection overwrote the colormap remembered for %s", stains(1));

end

function select_row(app, viewRow)
%SELECT_ROW Select one row of the current view and let the browser react.

app.CatalogTable.Selection = viewRow;
app.onSelectionChanged();

end

function check_roi_editing(app)
%CHECK_ROI_EDITING Move a line ROI and confirm the preview follows it.
% Nothing is saved: this runs against the real dataset, so it stops short of
% the write and reverts to the ROI on disk before leaving.

app.onResetFilters();

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);

require_data(~isempty(editable), ...
    "no section with a line ROI file on disk");

app.MaxTilesField.Value = 1;
app.CatalogTable.Selection = editable;
app.onSelectionChanged();

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(app.RoiEditStem == app.View.Stem(editable), "Editing did not start on the selected section");
assert(~isempty(app.RoiEditor) && isvalid(app.RoiEditor), "No draggable line was attached");
assert(~app.RoiEditDirty, "An untouched ROI was reported as changed");

% The band width has to be legible on the image, not only in the panel.
assert(~isempty(findobj(app.ImagePanel, Type = "text", Tag = "roiOverlay")), ...
    "The sampling band width was not labelled on the tile");

before = app.RoiEditGeom;
app.onRoiEditChanged([before.x1, before.y1 + 25; before.x2 - 50, before.y2], true);

assert(app.RoiEditDirty, "Moving the line did not mark the edit unsaved");
assert(app.RoiEditGeom.y1 == before.y1 + 25, "The moved position was not taken");
assert(app.RoiPreview.hasData, "The moved line was not remeasured");

% What the profile panel plots must be the remeasurement, not the stale file.
P = app.readProfile(app.editedRow());
assert(P.hasData && numel(P.intensity) == app.RoiPreview.nSamples, ...
    "The plotted profile did not follow the moved line");
assert(contains(P.source, "unsaved"), "The plotted profile was not marked unsaved: %s", P.source);

app.onRevertRoiEdits();

assert(app.RoiEditGeom.y1 == before.y1, "Revert did not restore the ROI on disk");
assert(~app.RoiEditDirty, "Revert left the edit marked unsaved");

end

function check_add_roi_keeps_files()
%CHECK_ADD_ROI_KEEPS_FILES Adding an ROI must never write over another's files.
% MACRO_Batch_LineMeasure leaves "_proj_roi.roi" beside "_proj_ACxvalues.csv",
% one ROI keyed ACx whose .roi file is the unlabelled one that key A is saved
% to. Adding an ROI saves at once, so taking A there would replace the line ACx
% was measured on. This check writes, so it has a dataset of its own.

if exist("images.roi.Line", "class") ~= 8
    skip_check("images.roi.Line needs the Image Processing Toolbox");
end

[rootPath, metadataCSV] = make_test_dataset(string(tempname));
dropDataset = onCleanup(@() rmdir(rootPath, "s"));

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() delete(app));

app.onResetFilters();

index = find(cellfun(@(k) isequal(string(k), "ACx"), app.View.RoiKeys), 1);
assert(~isempty(index), "The dataset has no section with one ROI named by region");

stem = string(app.View.Stem(index));
roiPath = string(app.View.RoiPaths{index});
valuesPath = string(app.View.RoiValues{index});
assert(endsWith(roiPath, "_proj_roi.roi"), ...
    "The region's .roi file is not the unlabelled one: %s", roiPath);

roiBytes = read_bytes(roiPath);
valuesBytes = read_bytes(valuesPath);

app.MaxTilesField.Value = 1;
select_row(app, index);
app.onAddRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(isequal(read_bytes(roiPath), roiBytes), "Add ROI overwrote the region's .roi file");
assert(isequal(read_bytes(valuesPath), valuesBytes), "Add ROI overwrote the region's values file");
assert(app.RoiEditKey == "B", "Add ROI opened %s rather than B", app.RoiEditKey);
assert(~app.RoiEditDirty, "The added ROI was not saved as it was placed");
assert(isequal(app.roiKeysForRow(app.editedRow()), ["ACx"; "B"]), ...
    "The added ROI was not listed on its section");

app.exitRoiEdit(false);

% Read back from disk, the section has to hold both, each with its own files.
C = build_histology_image_catalog(rootPath);
row = C(C.Stem == stem, :);
assert(isequal(row.RoiKeys{1}, ["B"; "ACx"]), ...
    "The section read back as %s", strjoin(row.RoiKeys{1}, ", "));
assert(row.RoiPaths{1}(2) == roiPath && row.RoiValues{1}(2) == valuesPath, ...
    "The region lost its files to the added ROI");
assert(all(row.RoiPaths{1} ~= "") && all(row.RoiValues{1} ~= ""), ...
    "An ROI read back without one of its files");

% A file that appeared after the load, as when Fiji is run with the browser
% open, is on nobody's list, so the save itself has to refuse it.
latePath = replace(roiPath, "_proj_roi.roi", "_proj_C_roi.roi");
copyfile(roiPath, latePath);

app.onAddRoi();

assert(app.RoiEditKey == "C", "Add ROI opened %s rather than C", app.RoiEditKey);
assert(isequal(read_bytes(latePath), roiBytes), ...
    "Saving a new ROI overwrote a .roi file the browser had not loaded");
assert(~isfile(replace(roiPath, "_proj_roi.roi", "_proj_C_values.csv")), ...
    "A refused save wrote its values file");
assert(app.RoiEditDirty, "A refused save was reported as saved");

app.exitRoiEdit(false);

end

function bytes = read_bytes(path)
%READ_BYTES A file's exact contents, to tell whether anything wrote to it.

fid = fopen(path, "r");
assert(fid >= 0, "Could not open %s", path);
closeFile = onCleanup(@() fclose(fid));
bytes = fread(fid, inf, "*uint8");

end

function check_roi_scope()
%CHECK_ROI_SCOPE An edit must reach the chosen ROI and no other.
% What is checked is that the browser knows which of a section's ROIs the
% handles are on, so that the one being dragged is the only one whose profile
% stops being the file on disk, and that nothing is written until it is saved.
% No section of the synthetic dataset has two ROIs, so this has a dataset of its
% own with a second one added.

if exist("images.roi.Line", "class") ~= 8
    skip_check("images.roi.Line needs the Image Processing Toolbox");
end

[rootPath, metadataCSV] = make_test_dataset(string(tempname));
dropDataset = onCleanup(@() rmdir(rootPath, "s"));

C = build_histology_image_catalog(rootPath);
index = find(cellfun(@(k) isequal(string(k), "A"), C.RoiKeys), 1);
assert(~isempty(index), "The dataset has no section whose one ROI is A");

stem = string(C.Stem(index));
roiPath = string(C.RoiPaths{index});
assert(endsWith(roiPath, "_proj_roi.roi"), "A's .roi file is not the unlabelled one: %s", roiPath);

secondRoi = replace(roiPath, "_proj_roi.roi", "_proj_B_roi.roi");
secondValues = replace(roiPath, "_proj_roi.roi", "_proj_B_values.csv");
second = struct("x1", 40, "y1", 40, "x2", 60, "y2", 70, "strokeWidth", 24);

write_imagej_roi(secondRoi, second);
measured = measure_line_profile(string(C.ProjPath(index)), second);
assert(measured.hasData, "The second ROI could not be measured: %s", measured.message);
write_values_csv(secondValues, measured.distance, measured.intensity);

files = [roiPath, string(C.RoiValues{index}), secondRoi, secondValues];
bytes = arrayfun(@(f) read_bytes(f), files, UniformOutput = false);

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

app.onResetFilters();
app.MaxTilesField.Value = 1;
select_row(app, find(string(app.View.Stem) == stem, 1));

row = app.selectedRows();
keys = app.roiKeysForRow(row);
assert(numel(keys) >= 2, "The section has %d ROI(s) rather than two", numel(keys));

before = app.readProfile(row, keys(1));
assert(before.hasData, "ROI %s has no profile", keys(1));

% With two ROIs on the section, moving one must leave the other reading from
% its own file.
app.RoiSelectDropDown.Value = keys(2);
app.onRoiSelectionChanged();

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(app.RoiEditKey == keys(2), ...
    "Editing opened %s rather than %s", app.RoiEditKey, keys(2));

edited = app.RoiEditGeom;
assert(isequal([edited.x1 edited.y1 edited.x2 edited.y2], [40 40 60 70]), ...
    "Editing %s opened on another line", keys(2));
app.onRoiEditChanged([edited.x1, edited.y1 + 15; edited.x2, edited.y2], true);

moved = app.readProfile(app.editedRow(), keys(2));
untouched = app.readProfile(app.editedRow(), keys(1));

assert(contains(moved.source, "unsaved"), ...
    "The edit did not reach the chosen ROI: %s", moved.source);
assert(~contains(untouched.source, "unsaved"), ...
    "Editing one ROI disturbed another: %s", untouched.source);
assert(isequal(untouched.distance, before.distance) ...
    && isequal(untouched.intensity, before.intensity), ...
    "Editing one ROI changed another's profile");

for iFile = 1:numel(files)
    assert(isequal(read_bytes(files(iFile)), bytes{iFile}), ...
        "An unsaved edit wrote to %s", files(iFile));
end

app.onRevertRoiEdits();

assert(~app.RoiEditDirty && app.RoiEditGeom.y1 == 40, "Revert did not restore the edited ROI");

end

function check_profile_layouts(app)
%CHECK_PROFILE_LAYOUTS Every profile placement must rearrange the view grid.

app.onResetFilters();
app.ProfileOnlyCheck.Value = true;
app.applyFilters();

require_data(height(app.View) > 0, ...
    "no section with a profile");

app.MaxTilesField.Value = 1;
app.CatalogTable.Selection = 1;
app.onSelectionChanged();

originalLayout = app.ProfileLayoutDropDown.Value;
restore = onCleanup(@() set_layout(app, originalLayout));

% Side placements split the view by column, stacked ones by row.
set_layout(app, "right");
assert(numel(app.ViewGrid.ColumnWidth) == 2, "Right layout did not split by column");
assert(app.ProfilePanel.Layout.Column == 2, "Profiles did not move to the right");
assert(app.ImagePanel.Layout.Column == 1, "Images did not stay on the left");

set_layout(app, "left");
assert(app.ProfilePanel.Layout.Column == 1, "Profiles did not move to the left");
assert(app.ImagePanel.Layout.Column == 2, "Images did not move to the right");

set_layout(app, "top");
assert(numel(app.ViewGrid.RowHeight) == 2, "Top layout did not split by row");
assert(app.ProfilePanel.Layout.Row == 1, "Profiles did not move above the images");
assert(app.ImagePanel.Layout.Row == 2, "Images did not move below the profiles");

% The size control only splits a view that shows both panels.
set_layout(app, "hidden");
assert(app.ProfilePanel.Visible == "off", "Profiles stayed visible when hidden");
assert(app.ImagePanel.Visible == "on", "Images were hidden along with the profiles");
assert(app.ProfileSizeField.Enable == "off", "Size stayed enabled with one panel");

set_layout(app, "only");
assert(app.ImagePanel.Visible == "off", "Images stayed visible in profiles-only");
assert(app.ProfilePanel.Visible == "on", "Profiles were hidden in profiles-only");
assert(isempty(app.ImageLayout) || ~isvalid(app.ImageLayout), ...
    "Tiles were drawn even though the image panel is hidden");

% Coming back must redraw the tiles that profiles-only skipped.
set_layout(app, "bottom");
assert(isvalid(app.ImageLayout), "Tiles were not redrawn when the images came back");
assert(app.ProfileSizeField.Enable == "on", "Size stayed disabled with a split view");

% Size changes the split without disturbing which cell each panel is in.
app.ProfileSizeField.Value = 60;
app.onLayoutOptionChanged();
assert(app.ProfilePanel.Layout.Row == 2, "Resizing moved the profile panel");
assert(numel(app.ViewGrid.RowHeight) == 2, "Resizing collapsed the split");

end

function check_open_root_button(app, rootPath)
%CHECK_OPEN_ROOT_BUTTON Open Root is live once a root is set, and names it.
% It is not pushed: that would open a file browser window on the desktop of
% whoever runs the suite, and the opening itself is the same call Open Folder
% has always made.

assert(isvalid(app.OpenRootButton), "The Look Up panel has no Open Root button");
assert(app.OpenRootButton.Enable == "on", "Open Root is greyed out with a root folder set");
assert(contains(string(app.OpenRootButton.Tooltip), rootPath), ...
    "The Open Root tooltip does not name the root: %s", app.OpenRootButton.Tooltip);
assert(contains(func2str(app.OpenRootButton.ButtonPushedFcn), "onOpenRootFolder"), ...
    "The Open Root button does not open the root folder: %s", ...
    func2str(app.OpenRootButton.ButtonPushedFcn));

end

function check_button_icons(app)
%CHECK_BUTTON_ICONS Every button on the panels shows an icon, and the file is there.
% A missing icon file is no error to BROWSER_ICON, which hands back no icon so
% the window still opens, so this is the one place a lost or misnamed file shows.

buttons = [findall(app.ContentGrid, "Type", "uibutton"); ...
    findall(app.ContentGrid, "Type", "uistatebutton")];
assert(numel(buttons) >= 20, "Found only %d buttons on the panels", numel(buttons));

for iButton = 1:numel(buttons)
    B = buttons(iButton);
    icon = string(B.Icon);
    assert(icon ~= "" && isfile(icon), "The ""%s"" button has no icon", ...
        strjoin([string(B.Text), string(B.Tooltip)], " / "));
end

% The two arrows are the only buttons with no words, so their tooltips say
% which way they go.
assert(startsWith(string(app.PreviousButton.Tooltip), "Previous section"), ...
    "The up arrow does not say what it is: %s", app.PreviousButton.Tooltip);
assert(startsWith(string(app.NextButton.Tooltip), "Next section"), ...
    "The down arrow does not say what it is: %s", app.NextButton.Tooltip);

end

function check_toolbar(app)
%CHECK_TOOLBAR The toolbar stands for the panels' controls and follows them.
% Each tool must show what its control shows, whichever of the two is used, and
% a tool standing for a greyed button must be greyed with it.

assert(~isempty(app.Toolbar) && isvalid(app.Toolbar), "The window has no toolbar");

tools = app.Toolbar.Children;
assert(numel(tools) >= 25, "The toolbar has only %d tools", numel(tools));

for iTool = 1:numel(tools)
    assert(~isempty(tools(iTool).Icon), "A toolbar tool has no icon: %s", tools(iTool).Tooltip);
    assert(strlength(string(tools(iTool).Tooltip)) > 0, "A toolbar tool has no tooltip");
end

% A switch follows its checkbox when the checkbox is changed some other way...
tool = mirror_tool(app, app.ShowRoiCheck);
assert(startsWith(string(tool.Tooltip), "Line ROI: "), ...
    "The Line ROI switch is not named in its tooltip: %s", tool.Tooltip);

was = app.ShowRoiCheck.Value;
app.runShortcut("toggleRoiOverlay");
assert(tool.State == matlab.lang.OnOffSwitchState(~was), ...
    "The Line ROI switch did not follow Ctrl+1");

% ...and a click on the switch is a click on the checkbox.
tool.State = matlab.lang.OnOffSwitchState(was);
tool.ClickedCallback(tool, []);
assert(app.ShowRoiCheck.Value == was, "Clicking the Line ROI switch did not change the overlay");
assert(tool.State == matlab.lang.OnOffSwitchState(was), "The Line ROI switch shows the wrong state");

% A panel switch hides its panel, and the View menu says so too.
tool = panel_tool(app, "panel-left");
tool.State = "off";
tool.ClickedCallback(tool, []);
assert(app.DataColumnHidden, "The data column switch did not hide the data column");
assert(app.DataColumnMenu.Checked == "off", "The View menu missed the data column going");

app.onToggleDataColumn();
assert(tool.State == "on", "The data column switch did not follow the View menu");

% The Contrast tool says how the tiles are stretched now, as its button does.
tool = mirror_tool(app, app.ContrastButton);
assert(string(tool.Tooltip) == "Contrast: " + string(app.ContrastButton.Tooltip), ...
    "The Contrast tool's tooltip is not its button's: %s", tool.Tooltip);

% Save stands for a button that is grey until an edit starts.
save = mirror_tool(app, app.SaveRoiButton);
assert(save.Enable == app.SaveRoiButton.Enable, "The Save tool is not greyed with Save ROI");

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);

require_data(~isempty(editable), ...
    "no section with a line ROI file on disk");

app.CatalogTable.Selection = editable;
app.onSelectionChanged();

% The pencil starts and finishes an edit the way the Edit ROI button does.
edit = mirror_tool(app, app.EditRoiButton);
edit.State = "on";
edit.ClickedCallback(edit, []);
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(app.RoiEditStem == app.View.Stem(editable), "The pencil did not start an ROI edit");
assert(app.EditRoiButton.Value, "The pencil left the Edit ROI button up");
assert(save.Enable == "on", "The Save tool stayed grey through an edit");

edit.State = "off";
edit.ClickedCallback(edit, []);
assert(app.RoiEditStem == "", "The pencil did not finish the edit");
assert(save.Enable == "off", "The Save tool stayed live after the edit");

end

function tool = mirror_tool(app, control)
%MIRROR_TOOL The toolbar tool that stands for one panel control.

M = app.ToolbarMirrors;
match = arrayfun(@(m) isa(m.Control, "handle") && m.Control == control, M);
assert(nnz(match) == 1, "No single toolbar tool stands for that control");
tool = M(match).Tool;

end

function tool = panel_tool(app, icon)
%PANEL_TOOL The toolbar switch that shows or hides one panel, by its icon.

M = app.ToolbarMirrors;
match = [M.Kind] == "panel" & [M.Name] == icon;
assert(nnz(match) == 1, "No toolbar switch has the %s icon", icon);
tool = M(match).Tool;

end

function check_open_in_figure(app)
%CHECK_OPEN_IN_FIGURE Open in Figure redraws the whole view, profiles included.
% It once drew the tiles and nothing else, so the profile plot never reached
% the figure, and under "Profiles only" the figure showed the pictures the
% layout had hidden instead of the plot it was showing.

app.onResetFilters();
app.ProfileOnlyCheck.Value = true;
app.applyFilters();

require_data(height(app.View) > 0, ...
    "no section with a profile");

nWanted = min(2, height(app.View));
app.MaxTilesField.Value = nWanted;
app.CatalogTable.Selection = 1:nWanted;
app.onSelectionChanged();

originalLayout = app.ProfileLayoutDropDown.Value;
restore = onCleanup(@() set_layout(app, originalLayout)); %#ok<NASGU>

for layout = ["bottom", "top", "left", "right", "hidden", "only"]
    set_layout(app, layout);

    nTraces = numel(profile_traces(app));

    fig = app.onOpenInFigure();
    closeFig = onCleanup(@() close_if_open(fig)); %#ok<NASGU>  Replaced, so closed, each pass.

    assert(~isempty(fig) && isvalid(fig), "Open in Figure opened nothing under %s", layout);

    [tiles, plotAxes] = figure_axes(fig);

    if layout == "only"
        assert(isempty(tiles), "Profiles only opened %d image tile(s)", numel(tiles));
    else
        assert(numel(tiles) == nWanted, "%s: expected %d tiles in the figure, found %d", ...
            layout, nWanted, numel(tiles));
    end

    if layout == "hidden"
        assert(isempty(plotAxes), "Hidden profiles still reached the figure");
        continue
    end

    assert(isscalar(plotAxes), "%s: expected one profile plot in the figure, found %d", ...
        layout, numel(plotAxes));

    assert(nTraces > 0, "%s: the browser drew no profile to carry over", layout);
    assert(numel(findobj(plotAxes, "Type", "line")) == nTraces, ...
        "%s: the figure's plot has %d trace(s), the browser's %d", layout, ...
        numel(findobj(plotAxes, "Type", "line")), nTraces);

    % Drawing the figure's copy must leave the browser's own plot alone.
    assert(numel(profile_traces(app)) == nTraces, ...
        "%s: opening the figure changed the browser's profile plot", layout);

    if layout ~= "only"
        check_figure_split(layout, tiles(1), plotAxes);
    end

    % Exporting from this window is what it is for, and EXPORTGRAPHICS refuses
    % a figure split into more than one panel.
    exported = string(tempname) + ".png";
    removeExport = onCleanup(@() delete_if_present(exported)); %#ok<NASGU>
    exportgraphics(fig, exported, Resolution = 50);
    assert(isfile(exported), "%s: exportgraphics wrote nothing from the figure", layout);
end

end

function [tiles, plotAxes] = figure_axes(fig)
%FIGURE_AXES Sort the axes of an opened figure into image tiles and the plot.
% ONOPENINFIGURE tags the plot's axes; every other axes is an image tile.

allAxes = findobj(fig, "Type", "axes");
isPlot = arrayfun(@(ax) string(ax.Tag) == "profilePlot", allAxes);

tiles = allAxes(~isPlot);
plotAxes = allAxes(isPlot);

end

function check_figure_split(layout, tile, plotAxes)
%CHECK_FIGURE_SPLIT The plot sits on the side of the tiles the layout puts it.
% Read off the tiles of the layout holding both, rather than off positions on
% screen, which depend on a window size and a renderer.

outer = plotAxes.Parent;
inner = tile.Parent;

assert(isa(outer, "matlab.graphics.layout.TiledChartLayout") && isequal(inner.Parent, outer), ...
    "%s: the plot and the tiles do not share one layout", layout);

if ismember(layout, ["left", "right"])
    assert(outer.GridSize(1) == 1, "%s: the figure is not split side by side", layout);
else
    assert(outer.GridSize(2) == 1, "%s: the figure is not split top to bottom", layout);
end

if ismember(layout, ["top", "left"])
    placed = plotAxes.Layout.Tile < inner.Layout.Tile;
else
    placed = plotAxes.Layout.Tile > inner.Layout.Tile;
end

assert(placed, "The figure's profile plot is not %s the tiles", layout);

end

function close_browser(app)
%CLOSE_BROWSER Close a check's browser, whatever state the check left it in.
% An ROI edit still open is dropped first: closing the window on an unsaved one
% may ask what to do with it, and nobody is there to answer. A window that will
% not close is taken down without its close request.

if ~isvalid(app) || ~isvalid(app.Fig)
    return
end

try
    app.exitRoiEdit(false);
    close(app.Fig);
catch
    if isvalid(app.Fig)
        delete(app.Fig);
    end
end

end

function close_if_open(fig)
%CLOSE_IF_OPEN Close a figure the check opened, unless it is already gone.

if ~isempty(fig) && isvalid(fig)
    close(fig);
end

end

function set_layout(app, code)
%SET_LAYOUT Choose a profile layout the way the dropdown callback would.

app.ProfileLayoutDropDown.Value = code;
app.onLayoutOptionChanged();

end

function check_profile_normalization_plot(app)
%CHECK_PROFILE_NORMALIZATION_PLOT The normalization dropdowns rescale the plot.
% The arithmetic is checked against written-down answers in
% CHECK_PROFILE_NORMALIZATION; what is checked here is that the panel reaches
% it, that the axes are relabelled with it, and that it stops there -- the
% tiles must come through a normalization untouched, because it rescales
% numbers on the way to the profile axes and has nothing to say about a pixel.

app.onResetFilters();
app.ProfileOnlyCheck.Value = true;
app.applyFilters();

require_data(height(app.View) > 0, ...
    "no section with a profile");

% The saved layout this app opened with may not show the profile plot at all,
% so the check puts it back on screen rather than depending on a preference.
originalLayout = app.ProfileLayoutDropDown.Value;
restoreLayout = onCleanup(@() set_layout(app, originalLayout));
set_layout(app, "bottom");

restoreNormalization = onCleanup(@() set_normalization(app, "none", "none", "each"));
set_normalization(app, "none", "none", "each");

app.MaxTilesField.Value = min(2, height(app.View));
app.CatalogTable.Selection = 1:app.MaxTilesField.Value;
app.onSelectionChanged();

require_data(~isempty(profile_traces(app)), ...
    "no profile trace for the selected sections");

layoutBefore = app.ImageLayout;

set_normalization(app, "range", "none", "each");

assert(isequal(app.ImageLayout, layoutBefore) && isvalid(app.ImageLayout), ...
    "Normalizing the profile plot redrew the image tiles");

traces = profile_traces(app);
assert(~isempty(traces), "Normalizing emptied the profile plot");

for iTrace = 1:numel(traces)
    y = traces(iTrace).YData;

    assert(min(y) >= -1e-9 && max(y) <= 1 + 1e-9, ...
        "A min-max normalized trace left the 0-1 range");
    assert(abs(max(y) - 1) < 1e-9, ...
        "A trace scaled by its own range did not reach one");
end

assert(contains(string(app.ProfileAxes.YLabel.String), "normalized"), ...
    "The intensity axis was not relabelled: %s", string(app.ProfileAxes.YLabel.String));

% Scope qualifies the normalization beside it, so it is offered only while one
% is in force -- and the menu has to say the same thing the panel does.
assert(app.ProfileScopeDropDown.Enable == "on", ...
    "The scope was greyed out while a normalization was in force");

set_normalization(app, "none", "none", "each");

assert(app.ProfileScopeDropDown.Enable == "off", ...
    "The scope stayed available with the intensity axis left raw");
assert(display_menu_item(app, "Normalize Over").Enable == "off", ...
    "The Display menu still offered a scope the panel had greyed out");

% The distance axis is independent of the intensity one, and every line runs
% the whole 0 to 100 whatever its own length was.
set_normalization(app, "none", "percent", "each");

traces = profile_traces(app);

for iTrace = 1:numel(traces)
    x = traces(iTrace).XData;

    assert(abs(min(x)) < 1e-9 && abs(max(x) - 100) < 1e-9, ...
        "A trace was not mapped onto 0-100 percent of its own line");
end

assert(contains(string(app.ProfileAxes.XLabel.String), "%"), ...
    "The distance axis was not relabelled: %s", string(app.ProfileAxes.XLabel.String));

% Pooled scaling has to keep the traces apart, which per-trace scaling is what
% throws away. With one section on screen there is nothing to compare, so the
% claim is only made when the selection actually holds two.
if numel(traces) > 1
    set_normalization(app, "none", "none", "each");
    rawPeaks = arrayfun(@(h) max(h.YData), profile_traces(app));

    set_normalization(app, "range", "none", "all");
    peaks = arrayfun(@(h) max(h.YData), profile_traces(app));

    assert(abs(max(peaks) - 1) < 1e-9, ...
        "Pooled min-max did not put the brightest sample of the plot at one");

    % Pooled scaling is one affine map applied to every trace, so two sections
    % measured to different peaks must still land on different peaks. Two that
    % happened to reach the same one are scaled alike by either scope and have
    % nothing to say about the difference between them.
    if max(rawPeaks) - min(rawPeaks) > 1e-9
        assert(any(peaks < 1 - 1e-9), ...
            "Pooled min-max scaled every trace to its own peak, as per-trace would");
    end
end

end

function set_normalization(app, norm, distance, scope)
%SET_NORMALIZATION Choose the three profile options the way the dropdowns do.

app.ProfileNormDropDown.Value = norm;
app.ProfileDistanceDropDown.Value = distance;
app.ProfileScopeDropDown.Value = scope;
app.onProfileOptionChanged();

end

function traces = profile_traces(app)
%PROFILE_TRACES The lines now drawn on the profile axes.

traces = findobj(app.ProfileAxes, "Type", "line");

end

function check_unannotated_section_renders(app)
%CHECK_UNANNOTATED_SECTION_RENDERS A section without a plate or profile must
% still be drawn, with the gap stated rather than the tile left out.

app.onResetFilters();

bare = find(isnan(app.View.AtlasPlate) | app.View.NProfiles == 0, 1);

require_data(~isempty(bare), ...
    "no section without an atlas plate or a profile");

app.MaxTilesField.Value = 1;
app.CatalogTable.Selection = bare;
app.onSelectionChanged();

assert(isvalid(app.ImageLayout), "No tile was drawn for an unannotated section");
assert(numel(app.ImageLayout.Children) == 1, ...
    "An unannotated section was not drawn as a tile");

notes = findobj(app.ImageLayout, "Type", "text");
noteText = "";

for iNote = 1:numel(notes)
    noteText = noteText + " " + join(string(notes(iNote).String), " ");
end

assert(contains(noteText, "no atlas plate") || contains(noteText, "no profile"), ...
    "The missing metadata was not labelled on the tile");
assert(contains(string(app.StatusLabel.Text), "issing"), ...
    "The status line did not mention the missing metadata: %s", app.StatusLabel.Text);

end

function check_profile_channels(rootPath, metadataCSV)
%CHECK_PROFILE_CHANNELS A line reports every channel, on one plot or an axes each.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app)); %#ok<NASGU>

assert(isequal(HistologyImageBrowser.channelNames("WFA-PV", 2), ["Ch 1 (WFA)", "Ch 2 (PV)"]), ...
    "A two-part stain did not name two channels");
assert(isequal(HistologyImageBrowser.channelNames("WFA-PV", 3), "Channel " + (1:3)), ...
    "A stain with the wrong number of parts named channels");

set_layout(app, "bottom");
set_normalization(app, "none", "none", "each");
set_channels(app, "overlay");

app.onResetFilters();
app.MaxTilesField.Value = 2;
measured = find(app.View.Stain == "WFA-PV" & app.View.NProfiles == 1 & app.View.NRois == 1);
assert(numel(measured) > 1, "The dataset lacks two measured two-channel sections");

% -- One section: a color per channel --------------------------------------
app.CatalogTable.Selection = measured(1);
app.onSelectionChanged();
row = app.selectedRows();

traces = flip(profile_traces(app));
assert(numel(traces) == 2, "One line over two channels drew %d trace(s)", numel(traces));
assert(contains(traces(1).DisplayName, "WFA") && contains(traces(2).DisplayName, "PV"), ...
    "The traces do not name their channels: %s, %s", traces.DisplayName);
assert(isequal(vertcat(traces.Color), app.channelPlotColors(1:2)), ...
    "The channels of one section are not in the channels' colors");
assert(app.StatusLevel ~= "busy", "The status bar was left busy");

% Channel 1 is the values file and channel 2 is that line on page 2.
P = app.readProfile(row);
R = app.roiForRow(row);
direct = measure_line_profile(app.measureImagePath(row), R, page = 2);
assert(isequal(traces(1).YData(:), P.intensity(:)), "Channel 1 is not the values file's profile");
assert(max(abs(traces(2).YData(:) - direct.intensity)) < 1e-9, ...
    "Channel 2 is not what the second page measures under the line");
assert(isequal(traces(2).XData([1 end]), traces(1).XData([1 end])), ...
    "The two channels do not span the same distance");

% -- An axes each ----------------------------------------------------------
layoutBefore = app.ImageLayout;
set_channels(app, "separate");

plots = channel_axes(app);
assert(numel(plots) == 2, "Two channels got %d axes", numel(plots));
assert(plots(1) == app.ProfileAxes, "The first axes is not the plot's own");
assert(contains(string(plots(1).Title.String), "WFA") && contains(string(plots(2).Title.String), "PV"), ...
    "The axes are not titled with their channels");
assert(all(arrayfun(@(ax) isscalar(findobj(ax, Type = "line")), plots)), ...
    "Each axes should hold its own channel's trace alone");
assert(isequal(plots(1).XLim, plots(2).XLim), "The channels' distance axes differ");
assert(isequal(plots(2).ContextMenu, app.ProfileContextMenu), "A channel's axes raised no menu");
assert(isequal(app.ImageLayout, layoutBefore), "Choosing channels redrew the image tiles");

% Both ways out of the window carry every axes.
for layout = ["bottom", "only"]
    set_layout(app, layout);
    fig = app.onOpenInFigure();
    closeFig = onCleanup(@() close_if_open(fig)); %#ok<NASGU>
    assert(isscalar(findobj(fig, Tag = "profilePlot")) ...
        && isscalar(findobj(fig, Tag = "profileChannelPlot")), ...
        "%s: the figure does not have an axes per channel", layout);
    assert(numel(channel_axes(app)) == 2, "%s: the figure took the browser's axes", layout);
end

exported = string(tempname) + ".png";
removeExport = onCleanup(@() delete_if_present(exported)); %#ok<NASGU>
exportgraphics(app.ProfileLayout, exported, Resolution = 50);
assert(isfile(exported), "The profile plot could not be exported");
set_layout(app, "bottom");

% -- Several sections: the color goes back to the tile ---------------------
set_channels(app, "overlay");
assert(isscalar(channel_axes(app)), "The second axes stayed when the channels were put together");
assert(string(app.ProfileAxes.Title.String) == "", "The channel title stayed on the shared plot");

app.CatalogTable.Selection = measured(1:2)';
app.onSelectionChanged();

traces = flip(profile_traces(app));
colors = HistologyImageBrowser.tileColors(2);
assert(numel(traces) == 4, "Two sections of two channels drew %d trace(s)", numel(traces));
assert(isequal(vertcat(traces.Color), colors([1 1 2 2], :)), "The traces are not in their tiles' colors");
assert(isequal(string({traces.LineStyle}), ["-", "--", "-", "--"]), ...
    "The strokes do not tell the channels apart");
assert(numel(app.ProfileAxes.Legend.String) == 2, "The legend does not name each section once");
assert(contains(string(app.ProfileAxes.Title.String), "dashed: Ch 2 (PV)"), ...
    "The plot does not say which stroke is channel 2: %s", string(app.ProfileAxes.Title.String));

% Pooled, each channel reaches one by itself, so a dim stain is not flattened.
set_normalization(app, "range", "none", "all");
traces = flip(profile_traces(app));
peaks = arrayfun(@(h) max(h.YData), traces);
assert(abs(max(peaks([1 3])) - 1) < 1e-9 && abs(max(peaks([2 4])) - 1) < 1e-9, ...
    "All traces did not pool each channel on its own");
set_normalization(app, "none", "none", "each");

% -- Channel 1 alone is the plot as it was ---------------------------------
set_channels(app, "first");
traces = flip(profile_traces(app));
assert(numel(traces) == 2 && all(string({traces.LineStyle}) == "-"), ...
    "Channel 1 alone did not draw one solid trace per section");

% -- A moved line is measured where it is ----------------------------------
set_channels(app, "overlay");
app.CatalogTable.Selection = measured(1);
app.onSelectionChanged();
app.EditRoiButton.Value = true;
app.onToggleEditRoi();
G = app.RoiEditGeom;
app.onRoiEditChanged([G.x1 + 6, G.y1; G.x2 + 6, G.y2], true);

moved = measure_line_profile(app.measureImagePath(row), app.RoiEditGeom, page = 2);
traces = flip(profile_traces(app));
assert(numel(traces) == 2 && max(abs(traces(2).YData(:) - moved.intensity)) < 1e-9, ...
    "Channel 2 was not remeasured under the moved line");
app.onRevertRoiEdits();
app.exitRoiEdit(false);

% -- The export carries them -----------------------------------------------
varName = "test_histology_channels";
dropVariable = onCleanup(@() evalin("base", "clear " + varName)); %#ok<NASGU>
app.onExportWorkspace(varName);
T = evalin("base", varName);
S = T.ChannelProfiles{1};
assert(T.NChannels(1) == 2 && isequal(unique(S.Channel), [1; 2]), "The export lacks a channel");
assert(max(abs(S.Intensity(S.Channel == 2) - direct.intensity)) < 1e-9, ...
    "The export's channel 2 is not the one measured");

% -- A values file with no line says why it is alone -----------------------
row.RoiPaths{1}(:) = "";
[channels, note] = app.readChannelProfiles(row);
assert(isscalar(channels) && note ~= "", "A profile without a line did not say it is channel 1 only");

% -- The controls fit the panel at the opening width -----------------------
app.Fig.Position(3:4) = [1500 880];
drawnow
row = app.ProfileDistanceDropDown.Parent;
right = sum(app.ProfileDistanceDropDown.Position([1 3]));
fprintf("- Profiles row: controls end at %.0f of %.0f px\n", right, row.InnerPosition(3));
assert(right <= row.InnerPosition(3), "The Profiles row runs off the panel");

end

function set_channels(app, code)
%SET_CHANNELS Choose the plotted channels the way the dropdown does.

app.ProfileChannelsDropDown.Value = code;
app.onProfileOptionChanged();

end

function plots = channel_axes(app)
%CHANNEL_AXES The axes of the profile plot, channel 1's first.

plots = flip(findobj(app.ProfileLayout.Children, "flat", Type = "axes"));

end

function check_channel_views(rootPath, metadataCSV)
%CHECK_CHANNEL_VIEWS Channels are compared at one place: one after another in the
% same tile, or side by side in tiles that zoom and pan as one.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app)); %#ok<NASGU>

app.Fig.Position(3:4) = [1500 880];
set_layout(app, "bottom");
reset_contrast(app);
app.onResetFilters();
app.VariantDropDown.Value = "proj";
app.MaxTilesField.Value = 12;

check_section_buttons_on_top(app);

pairs = find(app.View.Stain == "WFA-PV" & app.View.NProfiles == 1 & app.View.NRois == 1);
assert(numel(pairs) > 1, "The dataset lacks two measured two-channel sections");

app.CatalogTable.Selection = pairs(1);
app.onSelectionChanged();
imagePath = app.resolveImagePath(app.selectedRows());

% -- Stepping keeps the tile, the zoom and the position --------------------
picture = tile_pictures(app);
ax = ancestor(picture, "axes");
layout = app.ImageLayout;
whole = {ax.XLim, ax.YLim};
place = {whole{1}(2) * [0.25 0.5], whole{2}(2) * [0.30 0.55]};
ax.XLim = place{1};
ax.YLim = place{2};

app.NextChannelButton.ButtonPushedFcn(app.NextChannelButton, []);
assert(isequal(app.ChannelDropDown.Value, 2), "The right arrow did not show channel 2");
check_restretched_in_place(app, layout, picture, "Stepping to channel 2");
assert(isequal({ax.XLim, ax.YLim}, place), "Stepping to channel 2 moved the view");
assert(isequal(picture.CData, app.tilePixels(imagePath, 2)), "The tile does not show channel 2");
assert(~isequal(picture.CData, app.tilePixels(imagePath, 1)), "The two channels are one picture");
assert(contains(app.StatusLabel.Text, "Ch 2 (PV)"), "The status does not name the channel: %s", ...
    app.StatusLabel.Text);

press_key(app, "k", "control");
assert(isequal(app.ChannelDropDown.Value, 1), "Ctrl+K did not wrap to channel 1");
press_key(app, "k", ["shift", "control"]);
assert(isequal(app.ChannelDropDown.Value, 2), "Ctrl+Shift+K did not wrap to the last channel");

% The merge has colors where a channel has none, and still goes in the same tile.
app.chooseFromMenu(app.ChannelDropDown, "merge");
assert(size(picture.CData, 3) == 3, "The merge was not drawn in color");
app.runShortcut("nextChannel");
assert(isequal(app.ChannelDropDown.Value, 1) && ismatrix(picture.CData), ...
    "Stepping from the merge did not show channel 1");
check_restretched_in_place(app, layout, picture, "The merge");
assert(isequal({ax.XLim, ax.YLim}, place), "The merge moved the view");

% -- Side by side: a tile per channel, at the same place, moving together --
app.chooseFromMenu(app.ChannelDropDown, 2);
press_key(app, "j", "control");
tiles = app.sectionTiles(app.View.Stem(pairs(1)));

assert(app.channelsSplit() && numel(tiles) == 2, "Ctrl+J drew %d tile(s) for two channels", numel(tiles));
assert(tiles(1).Layout.Tile == 1 && tiles(2).Layout.Tile == 2, "The channels are out of order");
check_channels_touch(tiles, app.ImagePanel.InnerPosition(3:4), "Side by side");
assert(panel_tool(app, "side-by-side").State == "on", "The toolbar switch does not show the view");

for page = 1:2
    picture = findobj(tiles(page), Tag = "tilePicture");
    title = findobj(tiles(page), Tag = "tileTitle");
    names = ["Ch 1 (WFA)", "Ch 2 (PV)"];
    assert(isequal(picture.CData, app.tilePixels(imagePath, page)), "Tile %d is not channel %d", page, page);
    assert(endsWith(string(title.String), names(page)), "Tile %d is titled %s", page, title.String);
    assert(isequal({tiles(page).XLim, tiles(page).YLim}, place), ...
        "Channel %d did not open where the single tile was zoomed to", page);
end

for page = 1:2
    tiles(page).XLim = place{1} + 5 * page;
    tiles(page).YLim = place{2} * (1 + page / 20);
    drawnow
    assert(isequal(tiles(1).XLim, tiles(2).XLim) && isequal(tiles(1).YLim, tiles(2).YLim), ...
        "Moving channel %d left the other behind", page);
end

% Restore View goes to the whole image, not to where the tiles opened.
zoom(tiles(1), "out");
drawnow
assert(isequal({tiles(2).XLim, tiles(2).YLim}, whole), "Zooming out did not show the whole of both channels");

% Contrast is still a restretch in place, each channel by its own range.
layout = app.ImageLayout;
pictures = tile_pictures(app);
app.setContrast(Mode = "fixed", Range = [0 50], Channel = "ch2");
check_restretched_in_place(app, layout, pictures, "A contrast change");
picture = findobj(tiles(2), Tag = "tilePicture");
assert(isequal(picture.CData, app.tilePixels(imagePath, 2)), "Channel 2 did not take its range");
reset_contrast(app);

check_split_roi_edit(app, tiles);

% Back to the channel shown before.
app.runShortcut("toggleChannelSplit");
assert(isequal(app.ChannelDropDown.Value, 2) && isscalar(tile_pictures(app)), ...
    "Switching side by side off did not go back to channel 2");

% -- Several sections: each moves on its own -------------------------------
app.runShortcut("toggleChannelSplit");
app.CatalogTable.Selection = pairs(1:2)';
app.onSelectionChanged();
first = app.sectionTiles(app.View.Stem(pairs(1)));
second = app.sectionTiles(app.View.Stem(pairs(2)));
assert(numel(first) == 2 && numel(second) == 2, "Two sections were not given a tile per channel");

grid = app.ImageLayout.GridSize ./ [1 HistologyImageBrowser.BlockColumns];

for tiles = {first, second}
    assert(isequal(tiles{1}(1).Parent, tiles{1}(2).Parent), "A section's channels were drawn apart");
    check_channels_touch(tiles{1}, flip(flip(app.ImagePanel.InnerPosition(3:4)) ./ grid), "Two sections");
end

spot = first(1).Parent.Layout;
assert(spot.Tile + spot.TileSpan(2) < second(1).Parent.Layout.Tile, "The two sections run into each other");

% The channels stay together when the panel takes another shape.
set_layout(app, "right");
check_channels_touch(first, [], "Profiles on the right");
app.Fig.Position(3:4) = [1250 940];
check_channels_touch(second, [], "A resized window");
app.Fig.Position(3:4) = [1500 880];
set_layout(app, "bottom");
check_channels_touch(first, [], "Profiles back below");

before = second(1).XLim;
first(2).XLim = place{1};
drawnow
assert(isequal(first(1).XLim, place{1}) && isequal(second(1).XLim, before), ...
    "Zooming one section moved another");

fig = app.onOpenInFigure();
closeFig = onCleanup(@() close_if_open(fig)); %#ok<NASGU>
assert(numel(findobj(fig, Tag = "tilePicture")) == 4, "The figure does not hold every channel");

for shape = {[560 420], [1300 600], [600 900]}
    fig.Position(3:4) = shape{1};

    for stem = string(app.View.Stem(pairs(1:2)))'
        tiles = findobj(fig, Type = "axes");
        tiles = flip(tiles(arrayfun(@(ax) HistologyImageBrowser.tileStem(ax) == stem, tiles)));
        check_channels_touch(tiles', [], sprintf("A figure of %d by %d", shape{1}));
    end
end

% -- One channel: nothing to step to, and no empty split -------------------
single = find(app.View.NProfiles == 0 & app.View.Stain == "WFA-PV", 1);
app.CatalogTable.Selection = single;
app.onSelectionChanged();
assert(app.NextChannelButton.Enable == "off" && isequal(app.ChannelDropDown.Value, 1), ...
    "A one-channel section still offers others");
app.runShortcut("nextChannel");
app.runShortcut("toggleChannelSplit");
assert(isequal(app.ChannelDropDown.Value, 1), "A one-channel section changed channel");

% -- The controls fit the panel at the opening width -----------------------
drawnow
row = app.MaxTilesField.Parent;
right = sum(app.MaxTilesField.Position([1 3]));
fprintf("- Image row: controls end at %.0f of %.0f px\n", right, row.InnerPosition(3));
assert(right <= row.InnerPosition(3), "The Image row runs off the panel");

end

function check_channels_touch(tiles, area, what)
%CHECK_CHANNELS_TOUCH Each channel's picture starts where the one before it ends.
% With AREA, the room the section has in pixels, the pictures also have to fill
% it one way or the other: closing the gap must not cost the size.

drawnow
pause(0.5)
drawnow

% A resized window lays its tiles out in its own time, which on a busy machine
% is longer than that.
began = tic;
[boxes, joined, slack] = channel_boxes(tiles);

while ~joined && toc(began) < 10
    pause(0.05)
    drawnow
    [boxes, joined, slack] = channel_boxes(tiles);
end

gaps = boxes(2:end, 1) - sum(boxes(1:end - 1, [1 3]), 2);
fprintf("- %s: gap %.2f px between pictures of %.0f by %.0f px\n", what, max(gaps), boxes(1, 3:4));

% Up to SLACK is MATLAB's rounding, and has black behind it.
assert(all(abs(gaps) < slack), "%s: %.2f px between the channels", what, max(abs(gaps)));
assert(joined, "%s: the join has nothing behind it", what);
assert(all(abs(diff(boxes(:, 2))) <= 1), "%s: the channels are not level", what);

if ~isempty(area)
    filled = [sum(boxes(:, 3)), boxes(1, 4)] ./ area;
    assert(max(filled) > 0.93, "%s: the pictures fill only %.0f%% of their room", what, 100 * max(filled));
end

end

function [boxes, joined, slack] = channel_boxes(tiles)
%CHANNEL_BOXES Where each channel's picture is drawn, whether the backing that
% shows through the join is right behind them all, and how wide a join can be.
% MATLAB moves a picture's top and bottom edges inward to whole pixels, or to half
% ones on some screens. That takes up to two off its height, one at each edge, and
% as much off its width as its shape makes of that, which is SLACK. The backing is
% two pictures wide and rounded too, which takes up to that much off either end.

boxes = zeros(numel(tiles), 4);

for iTile = 1:numel(tiles)
    boxes(iTile, :) = tile_box(tiles(iTile));
end

slack = 2 * boxes(1, 3) / boxes(1, 4) + 0.1;
behind = tile_box(findall(tiles(1).Parent, Tag = "channelBacking"));
joined = all(abs([behind(1), sum(behind([1 3]))] - [boxes(1, 1), sum(boxes(end, [1 3]))]) < slack) ...
    && abs(behind(4) - boxes(1, 4)) < 2;

end

function box = tile_box(ax)
%TILE_BOX Where a tile's picture is drawn among its section's, in pixels.

units = ax.Units;
ax.Units = "pixels";
box = tightPosition(ax);
ax.Units = units;

end

function check_channel_colormaps(rootPath, metadataCSV)
%CHECK_CHANNEL_COLORMAPS Each channel has a colormap of its own, set from its own
% list, from the channel's own tile, and remembered with the stain.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

app.onResetFilters();
app.VariantDropDown.Value = "proj";
app.ColormapStains = strings(0, 1);
app.ColormapChoices = strings(0, 1);
app.Colormaps = "gray";
pairs = find(app.View.Stain == "WFA-PV" & app.View.NProfiles == 1);
select_row(app, pairs(1));
app.chooseFromMenu(app.ChannelDropDown, 1);

% -- A list sets its own channel, and only that one ------------------------
lists = app.ColormapDropDowns;
assert(numel(lists) == 2 && all([lists.Visible]), "Two channels have %d lists", numel(lists));
assert(isequal(string({app.ColormapLabels.Text}), ["Ch 1 (WFA)", "Ch 2 (PV)"]), ...
    "The lists do not name their channels: %s", join(string({app.ColormapLabels.Text}), ", "));

app.chooseFromMenu(lists(1), "green");
assert(isequal(app.Colormaps, ["green", "gray"]), "Channel 1's colormap moved channel 2's: %s", ...
    join(app.Colormaps));

layout = app.ImageLayout;
picture = tile_pictures(app);
app.runShortcut("nextChannel");
check_restretched_in_place(app, layout, picture, "Stepping between colormaps");
ax = ancestor(picture, "axes");
assert(lists(1).Value == "green" && lists(2).Value == "gray" && isequal(ax.Colormap, gray(256)), ...
    "Channel 2 was drawn in channel 1's colormap");

% Channel 2 is on screen, and channel 1's list still sets channel 1.
app.chooseFromMenu(lists(2), "magenta");
app.chooseFromMenu(lists(1), "sky blue");
assert(isequal(app.ChannelDropDown.Value, 2) && isequal(app.Colormaps, ["sky blue", "magenta"]), ...
    "Setting the channel off screen gave %s", join(app.Colormaps, ", "));
app.chooseFromMenu(lists(1), "green");
app.runShortcut("previousChannel");
ax = ancestor(tile_pictures(app), "axes");
assert(lists(1).Value == "green" && all(ax.Colormap(:, [1 3]) == 0, "all"), ...
    "Channel 1 did not keep its colormap");

% -- Side by side, each tile has its own, whichever was clicked ------------
app.runShortcut("toggleChannelSplit");
stem = app.View.Stem(pairs(1));
tiles = app.sectionTiles(stem);
assert(isequal(tiles(1).Colormap, app.tileColormap(1)) && isequal(tiles(2).Colormap, app.tileColormap(2)) ...
    && ~isequal(tiles(1).Colormap, tiles(2).Colormap), "The channels are not in their own colormaps");

app.chooseFromMenu(lists(2), "hot");
assert(isequal(app.Colormaps, ["green", "hot"]), "Channel 2's list set %s", join(app.Colormaps, ", "));
tiles = app.sectionTiles(stem);
tiles(2).ButtonDownFcn(tiles(2), []);
app.chooseFromMenu(lists(1), "blue");
assert(isequal(app.Colormaps, ["blue", "hot"]), "With channel 2 clicked, channel 1's list set %s", ...
    join(app.Colormaps, ", "));

% -- A right-click is about the tile it is on, not the one clicked before --
tiles = app.sectionTiles(stem);
menu = app.TileContextMenu;
menu.ContextMenuOpeningFcn(menu, struct(ContextObject = tiles(1)));
item = context_menu_item(menu, "Colormap");
assert(contains(item.Text, "Ch 1") && findobj(item.Children, Text = "blue").Checked == "on", ...
    "The menu does not show the colormap of the channel under the pointer: %s", item.Text);
choice = findobj(item.Children, Text = "bone");
choice.MenuSelectedFcn(choice, []);
tiles = app.sectionTiles(stem);
assert(isequal(app.Colormaps, ["bone", "hot"]) && isequal(tiles(1).Colormap, bone(256)), ...
    "The menu did not set the clicked channel: %s", join(app.Colormaps));

fig = app.onOpenInFigure();
closeFig = onCleanup(@() close_if_open(fig));
inFigure = findobj(fig, Type = "axes");
inFigure = inFigure(arrayfun(@(ax) HistologyImageBrowser.tilePage(ax) == 2, inFigure));
assert(isequal(inFigure.Colormap, hot(256)), "The figure did not take channel 2's colormap");
clear closeFig

% -- The merge offers solid colors, and leaves the maps as they were -------
app.chooseFromMenu(app.ChannelDropDown, "merge");
offered = string(lists(2).ItemsData);
assert(isequal(offered, ["hot", HistologyImageBrowser.SolidNames]) && lists(2).Value == "hot", ...
    "The merge offered %s", join(offered, ", "));
app.chooseFromMenu(app.ChannelDropDown, 1);
assert(isequal(string(lists(2).ItemsData), ...
    [HistologyImageBrowser.ColormapNames, HistologyImageBrowser.SolidNames]) ...
    && isequal(app.Colormaps, ["bone", "hot"]), "The colormaps did not come back after the merge");

% -- Remembered with the stain, and between sessions -----------------------
other = find(app.View.Stain ~= "WFA-PV" & app.View.Stain ~= "", 1);

if ~isempty(other)
    select_row(app, other);
    app.chooseFromMenu(lists(1), "parula");
    select_row(app, pairs(end));
    assert(isequal(app.Colormaps(1:2), ["bone", "hot"]), "The stain came back in %s", join(app.Colormaps));
end

clear closeApp
again = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeAgain = onCleanup(@() close_browser(again)); %#ok<NASGU>
assert(isequal(again.Colormaps(1:2), ["bone", "hot"]) ...
    && isequal(again.stainColormap("WFA-PV"), again.Colormaps), "The next session lost the colormaps");

% One name, as older sessions saved it, is every channel's.
setpref(char(again.PrefGroup), "Colormap", "turbo");
again.loadPreferences();
assert(isequal(again.Colormaps, "turbo") && again.pageColormap(2) == "turbo", ...
    "A colormap saved before the channels had their own was not read");

% A view narrower than the picture is widened, inside it, so no gap opens.
xlim = HistologyImageBrowser.widenView([1 11], [1 101], [200 100]);
assert(isequal(xlim, [1 51]), "The narrow view became %s", mat2str(xlim));
assert(isequal(HistologyImageBrowser.widenView([10 90], [1 101], [200 100]), [10 90]), ...
    "A view wide enough was changed");

end

function check_split_roi_edit(app, tiles)
%CHECK_SPLIT_ROI_EDIT One tile has the handles, and every tile has the line.

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false)); %#ok<NASGU>

assert(isequal(app.RoiEditor.Parent, tiles(1)), "The handles did not open on the first channel");
assert(~shows_edited_line(app, tiles(1)) && shows_edited_line(app, tiles(2)), ...
    "The line being edited is not drawn once on each channel");

G = app.RoiEditGeom;
app.onRoiEditChanged([G.x1 + 6, G.y1; G.x2 + 6, G.y2], false);
assert(shows_edited_line(app, tiles(2)), "The other channel's line did not follow the drag");
app.onRoiEditChanged([G.x1 + 6, G.y1; G.x2 + 6, G.y2], true);

% A click on the other channel takes the handles there, and the edit with them.
tiles(2).ButtonDownFcn(tiles(2), []);
assert(isequal(app.RoiEditor.Parent, tiles(2)), "Clicking channel 2 did not bring the handles");
assert(app.RoiEditDirty && app.RoiEditGeom.x1 == G.x1 + 6, "Moving the handles lost the edit");
assert(shows_edited_line(app, tiles(1)) && ~shows_edited_line(app, tiles(2)), ...
    "The line did not change places with the handles");

app.onRevertRoiEdits();
assert(isequal(app.RoiEditor.Parent, tiles(2)), "Reverting moved the handles");

end

function tf = shows_edited_line(app, ax)
%SHOWS_EDITED_LINE True when a tile's overlay draws the line being edited.

G = app.RoiEditGeom;
lines = findobj(ax, Type = "line", Tag = "roiOverlay");
tf = any(arrayfun(@(h) isequal(h.XData, [G.x1 G.x2]) && isequal(h.YData, [G.y1 G.y2]), lines));

end

function check_section_buttons_on_top(app)
%CHECK_SECTION_BUTTONS_ON_TOP The section buttons sit above the Sections panel.

drawnow
panel = ancestor(app.CatalogTable, "uipanel");
top = getpixelposition(panel, true);
buttons = [app.LoadButton, app.PreviousButton, app.NextButton, app.SelectAllButton, ...
    app.OpenFolderButton, app.ArrangeColumnsButton];

for button = buttons
    at = getpixelposition(button, true);
    assert(at(2) >= top(2) + top(4), "The %s button is not above the Sections panel", ...
        strjoin([string(button.Text), string(button.Tooltip)], " / "));
    assert(at(1) + at(3) <= top(1) + top(3), "The %s button runs past the column", button.Text);
end

end

function press_key(app, key, modifier)
%PRESS_KEY Send the window one key press.

app.onFigureKeyPress(struct(Key = key, Modifier = {cellstr(modifier)}));

end

function check_workspace_export(rootPath, metadataCSV)
%CHECK_WORKSPACE_EXPORT The selected sections must land in the base workspace.
% The variable name is handed in rather than typed, because the prompt the menu
% raises would wait forever in a batch run. Everything after the name is the
% same code path the menu item and the shortcut take.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close(app.Fig));

% The export has to be reachable, not merely callable, so the menu item and the
% key it advertises are checked alongside the table it produces.
assert(isvalid(app.ExportWorkspaceMenu), "The Dataset menu offers no workspace export");

hint = HistologyImageBrowser.shortcutHint("exportWorkspace");
assert(hint ~= "", "The workspace export has no keyboard shortcut");
assert(contains(string(app.ExportWorkspaceMenu.Text), hint), ...
    "The menu item does not name its shortcut: %s", app.ExportWorkspaceMenu.Text);

% The Display panel's Export Data button is the same export as the menu item.
% It is not pushed here: with no name handed in it asks for one, and that
% prompt would wait forever in a batch run. What is checked is that it is on
% the panel and goes where the menu item goes.
assert(isvalid(app.ExportDataButton) && app.ExportDataButton.Visible == "on", ...
    "The Display panel has no Export Data button");
assert(startsWith(string(app.ExportDataButton.Text), "Export Data"), ...
    "The Export Data button is labelled %s", app.ExportDataButton.Text);
assert(contains(func2str(app.ExportDataButton.ButtonPushedFcn), "onExportWorkspace()"), ...
    "The Export Data button does not run the workspace export: %s", ...
    func2str(app.ExportDataButton.ButtonPushedFcn));
assert(contains(string(app.ExportDataButton.Tooltip), hint), ...
    "The Export Data button does not name its shortcut: %s", app.ExportDataButton.Tooltip);

app.onResetFilters();

% A measured section and an unmeasured one together, because the empty profile
% is the case that has to come back as an empty table rather than as an error.
measured = find(app.View.NProfiles > 0, 1);
bare = find(app.View.NProfiles == 0, 1);

assert(~isempty(measured), "The dataset holds no measured section to export");

app.CatalogTable.Selection = unique([measured, bare]);
app.onSelectionChanged();

varName = "test_histology_export";
dropVariable = onCleanup(@() evalin("base", "clear " + varName));

app.onExportWorkspace(varName);

assert(ismember(varName, string(evalin("base", "who"))), ...
    "Nothing was assigned into the base workspace");

T = evalin("base", varName);
rows = app.selectedRows();

assert(istable(T), "The export was not a table");

% One row per ROI, not per section. A section measured across two regions has
% two sets of coordinates and two profiles, and there is no honest way to put
% them both on one row -- nor to pick one of them and call it the section's.
[expectedStems, expectedKeys] = expected_export_rows(app, rows);

assert(height(T) == numel(expectedStems), ...
    "Exported %d rows for the %d ROI(s) of %d selected sections", ...
    height(T), numel(expectedStems), height(rows));
assert(isequal(string(T.Stem), expectedStems), ...
    "The exported rows are not the sections that were selected");
assert(isequal(string(T.ROIKey), expectedKeys), ...
    "The exported rows are not the ROIs those sections carry");

wanted = ["SubjectID", "SampleID", "SectionID", "Hemisphere", "Stain", "ZPlane", ...
    "DateCode", "ImageNumber", "Protocol", "Series", "NameParsed", ...
    "Folder", "ImagePath", "RoiPath", "ValuesPaths", "AtlasPlate", "Status", "Notes", ...
    "ROIKey", "ROIName", ...
    "RoiState", "RoiX1", "RoiY1", "RoiX2", "RoiY2", "RoiWidth", "RoiLength", ...
    "SurfaceOffset", "SurfaceX", "SurfaceY", "SurfaceSource", ...
    "PixelSize", "PixelUnit", "ROILabel", "Profile"];

absent = wanted(~ismember(wanted, string(T.Properties.VariableNames)));
assert(isempty(absent), "The export is missing columns: %s", strjoin(absent, ", "));

for iRow = 1:height(T)
    source = rows(string(rows.Stem) == T.Stem(iRow), :);
    check_exported_row(app, T, source(1, :), T.ROIKey(iRow), iRow);
end

% Calibration is what makes a pixel coordinate mean something, so at least the
% measured section has to carry the pixel size its image was written with.
calibrated = isfinite(T.PixelSize);
assert(any(calibrated), "No section reported the pixel size its image carries");
assert(all(T.PixelUnit(calibrated) ~= "pixel"), ...
    "A calibrated section reported its pixel size in pixels");

% A second export over the same name has to say it replaced something rather
% than fail or quietly double up.
app.onExportWorkspace(varName);

assert(app.StatusLevel == "warning", ...
    "Overwriting an existing variable was not flagged: %s", app.StatusLevel);
assert(contains(string(app.StatusLabel.Text), "replacing"), ...
    "The status bar did not report the replacement: %s", app.StatusLabel.Text);

check_export_without_selection(app);
check_export_all(app);

end

function check_export_all(app)
%CHECK_EXPORT_ALL The whole-dataset export must ignore filters and selection.
% A search that matches nothing and a single highlighted row are the two ways a
% selection export would come out short, so both are set before exporting.

assert(isvalid(app.ExportAllWorkspaceMenu), ...
    "The Dataset menu offers no export of all data");

varName = "test_histology_export_all";
dropVariable = onCleanup(@() evalin("base", "clear " + varName));

app.onResetFilters();
app.CatalogTable.Selection = 1;
app.onSelectionChanged();

app.onExportWorkspace(varName, "all");

T = evalin("base", varName);
[expectedStems, expectedKeys] = expected_export_rows(app, app.Catalog);

assert(isequal(string(T.Stem), expectedStems) && isequal(string(T.ROIKey), expectedKeys), ...
    "Exporting all data did not cover every ROI of the catalog (%d rows, expected %d)", ...
    height(T), numel(expectedStems));
assert(ismember("Profile", string(T.Properties.VariableNames)), ...
    "Exporting all data left the profiles out");

end

function [stems, keys] = expected_export_rows(app, rows)
%EXPECTED_EXPORT_ROWS The section and ROI of every row the export should hold.
% Built from the browser's own idea of which ROIs a section carries, so this
% says the export must cover all of them rather than restating the loop that
% produces it. A section with none still owes one row, which is where an
% unmeasured section shows up.

stems = strings(0, 1);
keys = strings(0, 1);

for iRow = 1:height(rows)
    rowKeys = app.roiKeysForRow(rows(iRow, :));

    if isempty(rowKeys)
        rowKeys = app.activeRoiKey(rows(iRow, :));
    end

    stems = [stems; repmat(string(rows.Stem(iRow)), numel(rowKeys), 1)]; %#ok<AGROW>
    keys = [keys; string(rowKeys(:))];                                   %#ok<AGROW>
end

end

function check_exported_row(app, T, row, key, iRow)
%CHECK_EXPORTED_ROW One exported row must agree with what the browser shows.
% ROIFORROW and READPROFILE are asked again rather than the files being read,
% because they are what the tiles and the profile plot are drawn from and the
% export is supposed to hand over exactly that. They are asked for the row's
% own ROI rather than for the section's default one, which is the whole point:
% an export that read the default would pass this check while quietly holding
% the wrong ROI's numbers.

R = app.roiForRow(row, key);
P = app.readProfile(row, key);
S = T.Profile{iRow};

assert(istable(S), "Row %d packed its profile as something other than a table", iRow);
assert(isequal(string(S.Properties.VariableNames), ["Distance", "Intensity"]), ...
    "Row %d packed its profile under the wrong column names", iRow);

units = string(S.Properties.VariableUnits);
expected = T.PixelUnit(iRow);
if P.hasData, expected = P.unit; end
assert(units(1) == expected, ...
    "Row %d measured its distance in %s but reported %s", iRow, expected, units(1));

assert(T.RoiState(iRow) == R.state, ...
    "Row %d exported ROI state %s rather than %s", iRow, T.RoiState(iRow), R.state);

if R.isValid && R.isLine
    assert(T.RoiX1(iRow) == R.x1 && T.RoiY1(iRow) == R.y1 ...
        && T.RoiX2(iRow) == R.x2 && T.RoiY2(iRow) == R.y2, ...
        "Row %d did not export the pixel coordinates the browser draws", iRow);
    assert(T.RoiWidth(iRow) == R.strokeWidth, "Row %d exported the wrong band width", iRow);
    assert(abs(T.RoiLength(iRow) - hypot(R.x2 - R.x1, R.y2 - R.y1)) < 1e-9, ...
        "Row %d exported the wrong line length", iRow);

    % The brain surface belongs to this ROI, not to the section: each line
    % crosses it at its own depth, so an export reading the section's default
    % ROI would put one line's mark on another line's row.
    assert(isequaln(T.SurfaceOffset(iRow), R.surface), ...
        "Row %d exported the brain surface of a different ROI", iRow);
else
    assert(isnan(T.RoiX1(iRow)) && isnan(T.RoiLength(iRow)), ...
        "Row %d invented geometry for a section with no line", iRow);
end

if P.hasData
    assert(height(S) == numel(P.intensity), ...
        "Row %d packed %d samples for a profile of %d", iRow, height(S), numel(P.intensity));
    assert(isequal(S.Intensity, P.intensity(:)), "Row %d exported the wrong intensities", iRow);
    assert(isequal(S.Distance, P.distance(:)), "Row %d exported the wrong distances", iRow);
    assert(T.NSamples(iRow) == height(S), "Row %d miscounted its samples", iRow);
    return
end

assert(height(S) == 0, "Row %d invented samples for a section that has no profile", iRow);

end

function check_export_without_selection(app)
%CHECK_EXPORT_WITHOUT_SELECTION An empty selection must be refused, not exported.
% Through the status bar rather than through an error, so the refusal reads the
% same way as every other thing this window declines to do.

app.CatalogTable.Selection = [];
app.onSelectionChanged();

varName = "test_histology_export_nothing";
app.onExportWorkspace(varName);

assert(app.StatusLevel == "warning", ...
    "Exporting nothing was not reported as a warning: %s", app.StatusLevel);
assert(~ismember(varName, string(evalin("base", "who"))), ...
    "An empty selection still assigned a variable");

end

function check_roi_edit_grid(rootPath, metadataCSV)
%CHECK_ROI_EDIT_GRID The optional grid rules the band, and turns with the line.
% The option exists to judge alignment, so the check that matters is the one on
% direction: on a line that points at neither axis, every rule has to run along
% the line or square across it, and none of them along x or y. A grid that had
% been drawn in the axes' frame would look right on a level line and would fail
% here, which is the whole point of measuring the diagonal case.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);

require_data(~isempty(editable), ...
    "no section with a line ROI file on disk");

app.MaxTilesField.Value = 1;
app.CatalogTable.Selection = editable;
app.onSelectionChanged();

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(app.RoiEditStem == app.View.Stem(editable), "Editing did not start on the selected section");

% Swing the line onto a diagonal about its own midpoint, so it stays over the
% section it was drawn on whatever dataset this runs against.
G = app.RoiEditGeom;
midpoint = [(G.x1 + G.x2) / 2, (G.y1 + G.y2) / 2];
arm = 0.35 * hypot(G.x2 - G.x1, G.y2 - G.y1) * [cosd(30), sind(30)];

app.onRoiEditChanged([midpoint - arm; midpoint + arm], true);

app.ShowBandGridCheck.Value = false;
app.onDisplayOptionChanged();

assert(isempty(band_grid_rules(app)), "The grid was drawn with its option switched off");

app.ShowBandGridCheck.Value = true;
app.onDisplayOptionChanged();

rules = band_grid_rules(app);
assert(~isempty(rules), "The grid was not drawn with its option switched on");

% Read the frame back off the geometry the overlay was drawn from, because
% ONROIEDITCHANGED snaps the endpoints to whole pixels.
G = app.RoiEditGeom;
unit = [G.x2 - G.x1, G.y2 - G.y1] / hypot(G.x2 - G.x1, G.y2 - G.y1);
normal = [-unit(2), unit(1)];

assert(min(abs(unit)) > 0.05, "The line under test came out axis aligned: %s", mat2str(unit, 3));

nAlong = 0;
nAcross = 0;

for iRule = 1:size(rules, 1)
    direction = rules(iRule, 3:4) - rules(iRule, 1:2);
    direction = direction / hypot(direction(1), direction(2));

    assert(min(abs(direction)) > 0.05, ...
        "A grid rule was drawn axis aligned: %s", mat2str(direction, 3));

    if abs(dot(direction, unit)) > 0.999
        nAlong = nAlong + 1;
    elseif abs(dot(direction, normal)) > 0.999
        nAcross = nAcross + 1;
    else
        error("A grid rule ran neither along the line nor across it: %s", mat2str(direction, 3));
    end
end

assert(nAlong > 0 && nAcross > 0, ...
    "Expected rules both along the line and across it, found %d and %d", nAlong, nAcross);

% Bounded by the band it rules, so it cannot wash over the rest of the tile.
lineLength = hypot(G.x2 - G.x1, G.y2 - G.y1);
ends = [rules(:, 1:2); rules(:, 3:4)] - [G.x1, G.y1];

assert(all(ends * unit' >= -1e-6 & ends * unit' <= lineLength + 1e-6), ...
    "The grid ran past the ends of the band");
assert(all(abs(ends * normal') <= G.strokeWidth / 2 + 1e-6), ...
    "The grid ran outside the width of the band");

% The menu mirrors the checkbox, and this is the one mirrored toggle with no
% shortcut behind it, so it has to reach the checkbox on its own.
item = display_menu_item(app, "Band Grid");
assert(item.Checked == "on", "The Display menu did not follow the checkbox");

item.MenuSelectedFcn(item, struct());

assert(~app.ShowBandGridCheck.Value, "The Display menu item did not turn the grid off");
assert(item.Checked == "off", "The Display menu item did not clear its own check mark");
assert(isempty(band_grid_rules(app)), "The grid stayed on the tile after the menu turned it off");

item.MenuSelectedFcn(item, struct());

assert(app.ShowBandGridCheck.Value, "The Display menu item did not turn the grid back on");

% The question the grid answers -- is this band square to the boundary -- is
% asked of a saved line as often as of one being dragged, so leaving the edit
% has to leave the rules on the tile.
stem = app.RoiEditStem;
app.EditRoiButton.Value = false;
app.exitRoiEdit(false);
app.refreshRoiEdit(stem);
clear leaveEdit

assert(app.RoiEditStem == "", "The edit session did not end");
assert(~isempty(band_grid_rules(app)), "The grid was dropped when the edit ended");

% The rules are interior ones, so they follow the band they rule: with the
% band overlay off there is no outline to bound them and no grid either.
app.ShowBandCheck.Value = false;
app.onDisplayOptionChanged();

assert(isempty(band_grid_rules(app)), "The grid outlived the band it rules");

app.ShowBandCheck.Value = true;
app.onDisplayOptionChanged();

assert(~isempty(band_grid_rules(app)), "The grid did not come back with the band");

end

function item = display_menu_item(app, label)
%DISPLAY_MENU_ITEM Find the Display menu item that mirrors one panel control.

labels = string({app.DisplayMirrors.Label});
index = find(labels == label, 1);

assert(~isempty(index), "The Display menu has no ""%s"" item", label);

item = app.DisplayMirrors(index).Menu;

end

function rules = band_grid_rules(app)
%BAND_GRID_RULES Collect every drawn grid segment as an [x1 y1 x2 y2] row.
% The grid shares the overlay tag with the line and the band, because that tag
% is what a drag deletes and redraws, so it is picked out by its UserData.

rules = zeros(0, 4);

grids = findobj(app.ImagePanel, Tag = "roiOverlay");

for iGrid = 1:numel(grids)
    if ~isequal(grids(iGrid).UserData, "roiBandGrid")
        continue
    end

    faces = grids(iGrid).Faces;
    vertices = grids(iGrid).Vertices;

    rules = [rules; vertices(faces(:, 1), :), vertices(faces(:, 2), :)]; %#ok<AGROW>
end

end

function check_scale_bar()
%CHECK_SCALE_BAR Every calibrated image has a bar of the length it says.
% On a dataset of its own, because one of its images has its calibration taken
% away here.

[rootPath, metadataCSV] = make_test_dataset(string(tempname));
dropDataset = onCleanup(@() rmdir(rootPath, "s"));

% The arithmetic first: 1, 2 or 5 times a power of ten, within a quarter.
micro = string(char(181)) + "m";
views = [4000, 3999, 8000, 100, 4];
lengths = [1000, 500, 2000, 20, 1];
names = ["1 mm", "500 " + micro, "2 mm", "20 " + micro, "1 " + micro];

for iView = 1:numel(views)
    [microns, name] = HistologyImageBrowser.scaleBarLength(views(iView));
    assert(abs(microns - lengths(iView)) < 1e-9 && name == names(iView), ...
        "A view of %g um got a bar of %g, labelled %s", views(iView), microns, name);
end

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

assert(app.ShowScaleBarCheck.Value, "The scale bar is not on by default");

% Its checkbox shares a full row with the output buttons, which must still fit
% at the width the window first opens at.
app.Fig.Position(3) = 1500;
drawnow
row = getpixelposition(app.FijiButton.Parent, true);
last = getpixelposition(app.FijiButton, true);
assert(sum(last([1 3])) <= sum(row([1 3])) + 1, ...
    "Open in Fiji runs %g px past the end of its row", sum(last([1 3])) - sum(row([1 3])));

pixelSize = 994 / 24;
composites = find(app.View.CompositePath ~= "" & app.View.ProjPath ~= "");

app.VariantDropDown.Value = "proj";
app.MaxTilesField.Value = 12;
app.CatalogTable.Selection = composites(1:2)';
app.onSelectionChanged();
drawnow

tiles = scale_bar_tiles(app);
assert(numel(tiles) == 2, "Expected 2 tiles, found %d", numel(tiles));
arrayfun(@(ax) check_bar(ax, pixelSize), tiles);

% Zooming in shortens it and keeps it in the corner of what is in view, and an
% overlay redraw leaves one bar, not two.
before = bar_microns(tiles(1));
tiles(1).XLim = [40 60];
tiles(1).YLim = [30 45];
drawnow
check_bar(tiles(1), pixelSize);
assert(bar_microns(tiles(1)) < before, "The bar did not follow the zoom");

app.refreshOverlays();
check_bar(tiles(1), pixelSize);

% Off and on, from the checkbox, the menu and the toolbar, with the picture
% left standing.
picture = findobj(tiles(1), Tag = "tilePicture");
item = display_menu_item(app, "Scale Bar");
item.MenuSelectedFcn(item, struct());
assert(~app.ShowScaleBarCheck.Value && item.Checked == "off", ...
    "The Display menu item did not turn the scale bar off");
assert(isempty(findobj(app.ImagePanel, Tag = "scaleBar")), "The scale bar stayed when switched off");
assert(~getpref(char(app.PrefGroup), "ShowScaleBar"), "The switch was not remembered");

tool = mirror_tool(app, app.ShowScaleBarCheck);
assert(tool.State == "off", "The toolbar switch did not follow the menu");
tool.State = "on";
tool.ClickedCallback(tool, []);
assert(isvalid(picture), "Switching the scale bar redrew the picture");
check_bar(tiles(1), pixelSize);

% One on every channel side by side, and a linked zoom reaches them all.
app.CatalogTable.Selection = composites(1);
app.onSelectionChanged();
app.onToggleChannelSplit();
drawnow

tiles = scale_bar_tiles(app);
assert(numel(tiles) == 2, "Expected a tile per channel, found %d", numel(tiles));
tiles(1).XLim = [40 60];
tiles(1).YLim = [30 45];
drawnow
arrayfun(@(ax) check_bar(ax, pixelSize), tiles);
app.onToggleChannelSplit();

% A window of its own has them too.
fig = app.onOpenInFigure();
closeFig = onCleanup(@() close(fig));
assert(numel(findobj(fig, Type = "patch", Tag = "scaleBar")) == 1, ...
    "Open in Figure left the scale bar out");

% A composite PNG has no calibration and takes the projection's.
app.VariantDropDown.Value = "composite";
app.onDisplayOptionChanged();
drawnow
check_bar(scale_bar_tiles(app), pixelSize);

% A print density is not a calibration, whatever it would convert to.
row = app.View(composites(1), :);
imwrite(zeros(96, 128, "uint16"), row.ProjPath, "tif", Resolution = 72);
app.onLoadData();
app.VariantDropDown.Value = "proj";
app.CatalogTable.Selection = find(app.View.Stem == row.Stem);
app.onSelectionChanged();
drawnow
assert(isscalar(scale_bar_tiles(app)), "The uncalibrated image was not drawn");
assert(isempty(findobj(app.ImagePanel, Tag = "scaleBar")), ...
    "An uncalibrated image was given a scale bar");

end

function tiles = scale_bar_tiles(app)
%SCALE_BAR_TILES The axes on screen that have a picture on them.

pictures = findobj(app.ImagePanel, Tag = "tilePicture");
tiles = arrayfun(@(picture) ancestor(picture, "axes"), pictures);

end

function microns = bar_microns(ax)
%BAR_MICRONS Length the bar's label gives.

label = findobj(ax, Type = "text", Tag = "scaleBar");
assert(isscalar(label), "Expected one scale bar label, found %d", numel(label));

parts = split(string(label.String), " ");
microns = double(parts(1)) * (1 + 999 * (parts(2) == "mm"));

end

function check_bar(ax, pixelSize)
%CHECK_BAR One bar, as long as its label says, at the bottom right of the view.

bar = findobj(ax, Type = "patch", Tag = "scaleBar");
assert(isscalar(bar), "Expected one scale bar, found %d", numel(bar));

drawn = (max(bar.XData) - min(bar.XData)) * pixelSize;
assert(abs(drawn - bar_microns(ax)) < 1e-6 * drawn, ...
    "The bar is %g um long and says %g", drawn, bar_microns(ax));
assert(drawn <= diff(ax.XLim) * pixelSize / 4 * (1 + 1e-6), "The bar is over a quarter of the view");

assert(max(bar.XData) < ax.XLim(2) && max(bar.XData) > ax.XLim(2) - 0.1 * diff(ax.XLim), ...
    "The bar is not at the right of the view");
assert(ax.YDir == "reverse" && max(bar.YData) < ax.YLim(2) ...
    && max(bar.YData) > ax.YLim(2) - 0.1 * diff(ax.YLim), "The bar is not at the bottom of the view");

end

function check_filename_pattern(rootPath)
%CHECK_FILENAME_PATTERN A custom naming scheme reaches the catalog and persists.
% Covers the whole path a lab with different filenames takes: the parser
% option, the two ways a scheme can be written, the table the dialog previews,
% the catalog build, and the preference round trip. The dialog itself is left
% out on purpose. It waits on a modal window, which in a batch run is a hang
% rather than a failure, and that is why the pattern is adopted through a
% method that takes it as an argument.

builtin = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_proj.tif";

% An unset pattern must leave the parser doing literally what it did before.
assert(isequal(parse_histology_filename(builtin), ...
    parse_histology_filename(builtin, pattern = "")), ...
    "An empty pattern changed the built-in parse");

% A name in another convention: unparsable by default, parsable with a pattern,
% and still stripped of the marker the Fiji macro wrote.
foreign = "M12_slide3_CTX_DAPI_proj.tif";

assert(~parse_histology_filename(foreign).isValid, ...
    "A foreign name matched the built-in convention");

pattern = "^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?:[^_]+)_(?<Stain>[^_]+)$";
info = parse_histology_filename(foreign, pattern = pattern);

assert(info.isValid, "The custom pattern did not match");
assert(info.SubjectID == "M12", "Wrong SubjectID: %s", info.SubjectID);
assert(info.SectionID == "slide3", "Wrong SectionID: %s", info.SectionID);
assert(info.Stain == "DAPI", "Wrong Stain: %s", info.Stain);
assert(info.variant == "proj", "The variant marker was not stripped before the pattern");
assert(info.SampleID == "", "A component the pattern does not name was filled anyway");

% The token list is a second way to write the same thing, so it has to parse
% the same name the same way.
tokens = HistologyImageBrowser.tokenListPattern("_", ["SubjectID", "SectionID", "-", "Stain"]);
fromTokens = parse_histology_filename(foreign, pattern = tokens);

assert(fromTokens.isValid, "The token list pattern did not match: %s", tokens);
assert(fromTokens.SubjectID == info.SubjectID && fromTokens.Stain == info.Stain, ...
    "The token list and the regular expression disagreed");

% A token outside the known components is extracted rather than dropped.
extra = parse_histology_filename("M12_slide3_CTX_DAPI", ...
    pattern = "^(?<SubjectID>[^_]+)_[^_]+_(?<Region>[^_]+)_[^_]+$");

assert(extra.isValid, "A pattern naming an unknown token did not match");
assert(extra.Region == "CTX", "A token outside the known components was lost");

check_filename_pattern_validation();
check_filename_pattern_preview(pattern);
check_filename_pattern_catalog(rootPath);
check_filename_pattern_settings(rootPath);

end

function check_filename_pattern_validation()
%CHECK_FILENAME_PATTERN_VALIDATION Only a usable pattern gets past the gate.

assert(HistologyImageBrowser.checkFilenamePattern(""), ...
    "The built-in convention was rejected");
assert(HistologyImageBrowser.checkFilenamePattern("^(?<SubjectID>.+)$"), ...
    "A valid pattern was rejected");

% REGEXP does not raise on an unclosed group, it silently stops reading the
% pattern there, so a malformed one has to be caught by asking which tokens
% MATLAB actually took out of it.
[usable, why] = HistologyImageBrowser.checkFilenamePattern("^(?<SubjectID>.+$");
assert(~usable, "A malformed pattern was accepted");
assert(why ~= "", "A rejected pattern came back without a reason");

assert(~HistologyImageBrowser.checkFilenamePattern("^.+$"), ...
    "A pattern that names no tokens was accepted");

% A lookbehind assertion opens with the same three characters a named token
% does, and naming nothing is exactly what it does.
assert(~HistologyImageBrowser.checkFilenamePattern("^(?<=x).+$"), ...
    "A lookbehind was mistaken for a named token");

end

function check_filename_pattern_preview(pattern)
%CHECK_FILENAME_PATTERN_PREVIEW The dialog table says which names matched.

names = ["M12_slide3_CTX_DAPI_proj.tif"; "nothing_like_it.tif"];
T = HistologyImageBrowser.filenamePatternPreview(names, pattern);

assert(height(T) == numel(names), "The preview lost a name");
assert(all(ismember(["Name", "Match", "Stem"], string(T.Properties.VariableNames))), ...
    "The preview is missing one of its fixed columns");
assert(T.Match(1) == "yes" && T.Match(2) == "no", ...
    "The preview did not report which names matched");
assert(ismember("Stain", string(T.Properties.VariableNames)), ...
    "The preview has no column for a token the pattern names");
assert(T.Stem(1) == "M12_slide3_CTX_DAPI", ...
    "The preview did not show the stem the pattern is matched against");

% Clearing the table between keystrokes must keep its shape rather than leave
% something a uitable cannot render.
empty = HistologyImageBrowser.filenamePatternPreview(strings(0, 1));
assert(height(empty) == 0 && width(empty) == 3, ...
    "An empty preview lost its fixed columns");

end

function check_filename_pattern_catalog(rootPath)
%CHECK_FILENAME_PATTERN_CATALOG The pattern reaches the catalog build itself.
% The convention written out as a pattern has to catalog the dataset the way
% the convention does. That is the check that the pattern is carried all the
% way down rather than accepted at the top and quietly dropped.

C = build_histology_image_catalog(rootPath);
P = build_histology_image_catalog(rootPath, ...
    filenamePattern = HistologyImageBrowser.DefaultFilenamePattern);

assert(height(P) == height(C), "The pattern changed how many sections were found");
assert(all(P.NameParsed), "The pattern failed on a name the convention parses");
assert(isequal(P.SubjectID, C.SubjectID), "The pattern lost the subject");
assert(isequal(P.SectionID, C.SectionID), "The pattern lost the section");
assert(isequal(P.Hemisphere, C.Hemisphere), "The pattern lost the hemisphere");
assert(isequal(P.Stain, C.Stain), "The pattern lost the stain");

% A pattern that matches nothing has to leave a browsable catalog of stems,
% which is what an unparsed name has always degraded to.
none = build_histology_image_catalog(rootPath, filenamePattern = "^(?<Nope>zzz)$");

assert(height(none) == height(C), "A pattern that matches nothing lost the images");
assert(~any(none.NameParsed), "A pattern that matches nothing reported a parse");
assert(all(none.Stem ~= ""), "A pattern that matches nothing blanked the stems");

end

function check_filename_pattern_settings(rootPath)
%CHECK_FILENAME_PATTERN_SETTINGS The browser adopts, refuses, and remembers one.
% Built without a root folder so the dataset is not loaded a second time; the
% catalog is handed over afterwards to check the preview reads real filenames
% when there are some.

app = HistologyImageBrowser();
closeApp = onCleanup(@() close(app.Fig));

assert(isvalid(app.FilenamePatternMenu), "The Dataset menu has no filename pattern item");

% A pattern is a saved preference, so a browser built here inherits whatever
% the preference file holds. The check starts by putting it back to the
% built-in convention rather than by assuming it is already there.
assert(app.applyFilenamePattern(""), "The built-in convention was refused");
assert(app.FilenamePattern == "", "Clearing the pattern left one in place");
assert(contains(app.FilenamePatternMenu.Text, "built-in"), ...
    "The Dataset menu does not name the built-in convention: %s", app.FilenamePatternMenu.Text);

% Nothing is loaded, so the preview has to fall back to examples rather than to
% an empty table that would read as a pattern matching nothing.
[names, source] = app.filenamePatternSamples();
assert(source == "examples", "An unloaded browser claimed to preview a dataset");
assert(~isempty(names), "The fallback preview had nothing in it");

pattern = "^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?:[^_]+)_(?<Stain>[^_]+)$";

assert(app.applyFilenamePattern(pattern), "A valid pattern was refused");
assert(app.FilenamePattern == pattern, "The pattern was not kept");
assert(contains(app.FilenamePatternMenu.Text, "custom"), ...
    "The Dataset menu still claims the built-in convention: %s", app.FilenamePatternMenu.Text);

% A pattern that cannot be used must be refused without disturbing the one in
% force: losing a working pattern to a typo is worse than the typo.
assert(~app.applyFilenamePattern("^(?<Broken>.+$"), "An unusable pattern was accepted");
assert(app.FilenamePattern == pattern, "A refused pattern replaced the working one");

saved = getpref(char(HistologyImageBrowser.PrefGroup), "FilenamePattern");
assert(string(saved) == pattern, "The pattern was not written to preferences");

app.FilenamePattern = "";
app.loadPreferences();
assert(app.FilenamePattern == pattern, "The saved pattern did not come back");

% Restoring the default is a choice like any other and has to be persisted as
% one, rather than leaving the last custom pattern in the preference file.
assert(app.applyFilenamePattern(""), "Restoring the built-in convention was refused");
assert(app.FilenamePattern == "", "Restoring the default left the custom pattern in place");
assert(contains(app.FilenamePatternMenu.Text, "built-in"), ...
    "The Dataset menu did not go back to the built-in convention");

% With a catalog in hand the preview must run on the names that are in it, and
% on filenames rather than on the stems they were reduced to.
app.Catalog = build_histology_image_catalog(rootPath);
[names, source] = app.filenamePatternSamples();

assert(source == "dataset", "A loaded catalog was not previewed");
assert(numel(names) == min(height(app.Catalog), HistologyImageBrowser.MaxPatternPreviewNames), ...
    "The preview did not offer one name per section");
assert(all(contains(names, ".")), "The preview offered stems rather than filenames");
assert(any(endsWith(names, "_proj.tif")), ...
    "The preview offered no name carrying the marker it has to explain");

end

function check_incremental_redraw(rootPath, metadataCSV)
%CHECK_INCREMENTAL_REDRAW An overlay toggle reuses the tiles; a pixel change
%rebuilds them.
% The whole point of the split is that switching the sampling band on does not
% reread and restretch every image, so the check is on identity rather than on
% appearance: the tiled layout and the drawn image objects have to be the same
% handles afterwards. A colormap change is measured the same way in the other
% direction, because a test that only proved the cheap path was taken would
% pass just as well if every change had quietly become cheap and wrong.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

nWanted = min(3, height(app.View));
app.MaxTilesField.Value = nWanted;
app.CatalogTable.Selection = 1:nWanted;
app.onSelectionChanged();

assert(isvalid(app.ImageLayout), "No tiled layout was drawn to reuse");

layout = app.ImageLayout;
images = findall(app.ImageLayout, Type = "image");

assert(~isempty(images), "No image was drawn to reuse");

app.ShowBandCheck.Value = true;
app.ColorByIntensityCheck.Value = true;
app.onDisplayOptionChanged();

nBefore = numel(overlay_objects(app));

assert(nBefore > 0, "Nothing was drawn on the tiles for a toggle to remove");

app.ShowBandCheck.Value = false;
app.onDisplayOptionChanged();

assert(isvalid(layout) && isequal(app.ImageLayout, layout), ...
    "Toggling the sampling band rebuilt the tiled layout");
assert(all(isvalid(images)), "Toggling the sampling band redrew the images");
assert(numel(overlay_objects(app)) < nBefore, ...
    "Turning the sampling band off changed nothing on the tiles");

app.ShowBandCheck.Value = true;
app.onDisplayOptionChanged();

assert(all(isvalid(images)), "Restoring the sampling band redrew the images");
assert(numel(overlay_objects(app)) == nBefore, ...
    "The sampling band did not come back the way it went");

% A colormap change alters the pixels, so it has to take the expensive path.
list = app.ColormapDropDowns(1);
choices = string(list.Items);
list.Value = choices(find(choices ~= string(list.Value), 1));
app.onColormapChanged(1);

assert(~any(isvalid(images)), "Changing the colormap reused the images already drawn");
assert(isvalid(app.ImageLayout), "Changing the colormap left the view with no tiles");

skipped = strings(0, 1);

skipped = run_part(skipped, "editor survives a toggle", ...
    @() check_editor_survives_toggle(app));
skipped = run_part(skipped, "ROI edit keeps images", ...
    @() check_roi_edit_keeps_images(app));
skipped = run_part(skipped, "ROI target mark", ...
    @() check_active_tile_is_marked(app));

skip_parts(skipped);

end

function check_contrast_math()
%CHECK_CONTRAST_MATH The stretch behind every tile, on arrays whose answers are
% known: percentiles and a fixed range put black and white where they say, a
% fixed range belongs to one channel, gamma bends the middle and leaves the
% ends alone, an RGB composite keeps its color balance unless it is asked to
% stretch each color, and the saved form of the settings comes back checked.

auto = struct(Mode = "percentile", Percentiles = [0 100], Ranges = struct(), ...
    Scope = "each", Rgb = "linked", Gamma = 1, Channels = struct());

ramp = 0:100;

L = HistologyImageBrowser.contrastLimits(ramp, auto);
assert(isequal(L, [0 100]), "The extremes of 0..100 came back as %s", mat2str(L));

img = HistologyImageBrowser.applyContrast(ramp, L, 1);
assert(max(abs(img - ramp / 100)) < 1e-12, "A full range stretch was not linear");

% Below 1, gamma lifts the middle and leaves black and white alone.
lifted = HistologyImageBrowser.applyContrast(ramp, L, 0.5);
assert(abs(lifted(51) - sqrt(0.5)) < 1e-12, ...
    "Gamma 0.5 put the midpoint at %g rather than %g", lifted(51), sqrt(0.5));
assert(lifted(1) == 0 && lifted(end) == 1, "Gamma moved black or white");

% A fixed range is taken as given for its own channel, and clips outside it.
fixed = auto;
fixed.Mode = "fixed";
fixed.Ranges = struct(ch1 = [20 80]);

L = HistologyImageBrowser.contrastLimits(ramp, fixed, 1);
assert(isequal(L, [20 80]), "A fixed range came back as %s", mat2str(L));

img = HistologyImageBrowser.applyContrast(ramp, L, 1);
assert(img(1) == 0 && img(21) == 0 && img(51) == 0.5 && img(81) == 1 && img(end) == 1, ...
    "A fixed range of 20 to 80 did not map 0, 20, 50, 80 and 100 to 0, 0, 0.5, 1 and 1");

% Another channel has none of its own, so the percentiles still draw it.
assert(isequal(HistologyImageBrowser.contrastLimits(ramp, fixed, 2), [0 100]), ...
    "A range set for channel 1 was used for channel 2");

% Fixed with no range to use falls back to the percentiles rather than
% drawing every tile black.
fixed.Ranges = struct();
assert(isequal(HistologyImageBrowser.contrastLimits(ramp, fixed), [0 100]), ...
    "Fixed mode with no range did not fall back to the percentiles");

% A composite's range is never taken for a page of one channel: the two are
% not in the same units.
fixed.Ranges = struct(rgb = [0 50]);
assert(isequal(HistologyImageBrowser.contrastLimits(ramp, fixed, 1), [0 100]), ...
    "A composite's range was used for a page of one channel");

% A page with nothing to stretch comes out black rather than NaN.
flat = 7 * ones(4);
img = HistologyImageBrowser.applyContrast(flat, ...
    HistologyImageBrowser.contrastLimits(flat, auto), 1);
assert(all(img(:) == 0), "A flat page did not come out black");

% A composite whose red runs the ramp, green half of it, and blue nothing.
rgb = cat(3, ramp, ramp / 2, zeros(size(ramp)));

L = HistologyImageBrowser.contrastLimits(rgb, auto);
assert(isequal(size(L), [1 2]), "A composite kept in balance got more than one pair of points");

img = HistologyImageBrowser.applyContrast(rgb, L, 1);
assert(max(abs(img(:, :, 2) - img(:, :, 1) / 2)) < 1e-12, ...
    "Keeping the balance changed the ratio of green to red");

% Measured on the brightest color of each pixel. Pooling the three planes
% would count blue's empty one, and put the median well below red's.
half = auto;
half.Percentiles = [0 50];
L = HistologyImageBrowser.contrastLimits(rgb, half);
assert(L(2) == 50, "The balanced white point was not taken from the brightest color: %g", L(2));

separate = auto;
separate.Rgb = "separate";

L = HistologyImageBrowser.contrastLimits(rgb, separate);
assert(isequal(size(L), [3 2]), "Each color of a composite did not get points of its own");

img = HistologyImageBrowser.applyContrast(rgb, L, 1);
assert(max(img(:, :, 2)) == 1, "Stretching each color left green short of white");
assert(all(img(:, :, 3) == 0, "all"), "An empty color came out other than black");

% Under a fixed range, a composite in balance has one range, kept as "rgb",
% and one stretched color by color has one per color; a color with none of
% its own is measured as before.
fixedRgb = auto;
fixedRgb.Mode = "fixed";
fixedRgb.Ranges = struct(rgb = [0 50], green = [0 25]);

assert(isequal(HistologyImageBrowser.contrastLimits(rgb, fixedRgb), [0 50]), ...
    "A composite in balance did not take its one fixed range");

fixedRgb.Rgb = "separate";
L = HistologyImageBrowser.contrastLimits(rgb, fixedRgb);

assert(isequal(L, [0 100; 0 25; 0 0]), ...
    "Each color did not take its own fixed range, or its percentiles without one: %s", mat2str(L));

% The names the ranges are kept under.
assert(HistologyImageBrowser.channelKeys(2, 1, "linked") == "ch2" ...
    && HistologyImageBrowser.channelKeys(1, 3, "linked") == "rgb" ...
    && isequal(HistologyImageBrowser.channelKeys(1, 3, "separate"), ["red", "green", "blue"]), ...
    "A page's channels were not named as expected");

% The saved form comes back as it went.
S = fixedRgb;
S.Percentiles = [1 99];
S.Scope = "all";
S.Gamma = 0.7;
S.Channels = struct(ch2 = struct(Percentiles = [2 98], Gamma = 0.5), rgb = struct(Mode = "fixed"));

[back, ok] = HistologyImageBrowser.decodeContrast(HistologyImageBrowser.encodeContrast(S), auto);

assert(ok && isequaln(back, S), "Contrast settings did not survive their saved form");

% Each bad value is dropped on its own, for the fallback's.
bad = "{""Mode"":""sideways"",""Percentiles"":[5,500]," + ...
    """Ranges"":{""ch1"":[5,5],""rgb"":[10,200],""bogus"":[1,2]}," + ...
    """Scope"":""all"",""Rgb"":""separate"",""Gamma"":1000}";
[back, ok] = HistologyImageBrowser.decodeContrast(bad, auto);

assert(ok && back.Mode == "percentile" && isequal(back.Percentiles, [0 100]) ...
    && back.Gamma == 1, "A bad saved contrast setting was taken");
assert(isequal(fieldnames(back.Ranges), {'rgb'}) && isequal(back.Ranges.rgb, [10 200]), ...
    "The saved ranges were not checked one by one");
assert(back.Scope == "all" && back.Rgb == "separate", ...
    "A bad saved contrast setting took the good ones with it");

% What one channel has of its own is checked the same way, and the rest of it is
% what all channels have.
back = HistologyImageBrowser.decodeContrast("{""Gamma"":2,""Channels"":{" + ...
    """ch1"":{""Mode"":""fixed"",""Gamma"":1000}," + ...
    """ch2"":{""Percentiles"":[5,500],""Gamma"":0.5,""Rgb"":""separate""}," + ...
    """red"":{""Gamma"":3},""bogus"":{""Gamma"":3},""ch3"":7}}", auto);
assert(isequal(back.Channels, struct(ch1 = struct(Mode = "percentile"), ch2 = struct(Gamma = 0.5))), ...
    "The channels' own settings were not checked one by one: %s", jsonencode(back.Channels));
one = HistologyImageBrowser.channelSettings(back, "ch1");
two = HistologyImageBrowser.channelSettings(back, "ch2");
assert(one.Gamma == 2 && two.Gamma == 0.5 && isequal(two.Percentiles, [0 100]), ...
    "A channel's settings were not its own over those for all channels");

% Fixed with nothing to be fixed to is not fixed.
back = HistologyImageBrowser.decodeContrast("{""Mode"":""fixed"",""Ranges"":{""ch1"":[9,3]}}", auto);
assert(back.Mode == "percentile", "A fixed mode with no usable range was kept");

% And what cannot be read at all leaves the fallback alone.
for unreadable = ["", "{not json", "[1,2]"]
    [back, ok] = HistologyImageBrowser.decodeContrast(unreadable, auto);
    assert(~ok && isequal(back, auto), "Unreadable saved contrast ""%s"" was taken", unreadable);
end

end

function check_contrast_window(rootPath, metadataCSV)
%CHECK_CONTRAST_WINDOW Contrast reaches a composite, restretches the tiles in
% place, and the Adjust Contrast window drives it.
% The composite is the case that used to fail: an RGB file was drawn exactly as
% it was written, so neither percentile on the Display panel changed a pixel of
% it. Every change here is also checked to leave the tiled layout and the
% pictures in it standing, because a contrast change now restretches in place
% rather than rebuilding the grid, which is what lets the window's sliders
% preview while they are dragged.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_if_open(app.Fig));

% From the defaults rather than whatever the person running this left set. The
% suite puts the saved preferences back when it finishes.
reset_contrast(app);

app.onResetFilters();
composites = find(app.View.CompositePath ~= "");

assert(numel(composites) >= 2, "The dataset has fewer than two composites to check");

app.VariantDropDown.Value = "composite";
app.MaxTilesField.Value = 12;
app.CatalogTable.Selection = composites(1:2)';
app.onSelectionChanged();

pictures = tile_pictures(app);

assert(numel(pictures) == 2, "Expected two composite tiles, found %d", numel(pictures));
assert(all(arrayfun(@(p) size(p.CData, 3) == 3, pictures)), "A composite was not drawn in color");

layout = app.ImageLayout;
before = {pictures.CData};

% The fault itself: narrowing the percentiles did nothing to a composite.
app.LowPercentileField.Value = 30;
app.HighPercentileField.Value = 70;
app.HighPercentileField.ValueChangedFcn(app.HighPercentileField, []);

check_restretched_in_place(app, layout, pictures, "Narrowing the percentiles");
assert(~isequal(before, {pictures.CData}), "Narrowing the percentiles changed nothing on a composite");

% A fixed range of the file's own 0 to 255 draws it exactly as it was written.
% Set for all channels of the marked tile, which for a composite kept in
% balance is the one: its colors together.
app.setContrast(Mode = "fixed", Range = [0 255]);
check_restretched_in_place(app, layout, pictures, "A fixed range");

assert(isequal(app.ContrastRanges, struct(rgb = [0 255])), ...
    "A composite's fixed range was not kept as its colors' together");

row = app.rowForStem(HistologyImageBrowser.tileStem(ancestor(pictures(1), "axes")));
written = double(imread(row.CompositePath)) / 255;

assert(max(abs(pictures(1).CData - written), [], "all") < 1e-12, ...
    "A fixed range of 0 to 255 did not draw the composite as it was written");

% The percentiles choose nothing under a fixed range, and say so.
assert(app.LowPercentileField.Enable == "off" && app.HighPercentileField.Enable == "off", ...
    "The percentile fields stayed live under a fixed range");
assert(display_menu_item(app, "Contrast Percentiles").Enable == "off", ...
    "The Display menu still offered the percentiles under a fixed range");

% Gamma below 1 lifts the picture and leaves black and white where they were.
linear = pictures(1).CData;
app.setContrast(Gamma = 0.5);
lifted = pictures(1).CData;

assert(mean(lifted, "all") > mean(linear, "all"), "Gamma 0.5 did not brighten the composite");
assert(all(lifted(linear == 0) == 0) && all(lifted(linear == 1) == 1), ...
    "Gamma moved black or white");

check_contrast_scope(app);
check_contrast_dialog(app);
check_contrast_prefs(app);
check_contrast_channels(app);
check_contrast_per_stain(app);

% The window goes when the browser does, rather than staying on top of
% everything with nothing behind it.
app.runShortcut("adjustContrast");
win = app.ContrastWindow;
close(app.Fig);

assert(~isvalid(win), "The Adjust Contrast window outlived the browser");

end

function check_contrast_scope(app)
%CHECK_CONTRAST_SCOPE Pooled over every tile, a dimmer section stays dimmer.
% The mid plane is written at 0.7 of the projection, and a section without one
% falls back to its projection, so asking for the mid plane of one of each puts
% a dim tile beside a bright one. Measured on its own, each tile is stretched
% to the full range and the two come out about as bright as each other; pooled,
% they share one stretch and the dim one keeps its 0.7.

reset_contrast(app);
app.onResetFilters();

dim = find(app.View.MidPath ~= "", 1);
bright = find(app.View.MidPath == "" & app.View.ProjPath ~= "" ...
    & app.View.NProfiles > 0, 1);

assert(~isempty(dim) && ~isempty(bright), "The dataset lacks a mid plane to set beside a projection");

app.VariantDropDown.Value = "mid";
app.CatalogTable.Selection = sort([dim bright]);
app.onSelectionChanged();
app.ChannelDropDown.Value = 1;
app.onDisplayOptionChanged();

pictures = tile_pictures(app);
dimPicture = picture_for(pictures, app.View.Stem(dim));
brightPicture = picture_for(pictures, app.View.Stem(bright));

each = mean(dimPicture.CData, "all") / mean(brightPicture.CData, "all");

app.setContrast(Scope = "all");
pooled = mean(dimPicture.CData, "all") / mean(brightPicture.CData, "all");

assert(each > 0.85, "Measured on its own, the dim tile was not stretched up (%.2f of the bright one)", each);
assert(pooled < 0.8, "Pooled over both tiles, the dim one did not stay dimmer (%.2f of the bright one)", pooled);

% A figure opened from the view is stretched by the same pooled points.
fig = app.onOpenInFigure();
closeFigure = onCleanup(@() close_if_open(fig)); %#ok<NASGU>  Closes it on the way out.

copies = findall(fig, Type = "image", Tag = "tilePicture");
copy = picture_for(copies, app.View.Stem(dim));

assert(isequal(copy.CData, dimPicture.CData), ...
    "Open in Figure drew the dim tile differently from the browser");

end

function check_contrast_dialog(app)
%CHECK_CONTRAST_DIALOG The Adjust Contrast window opens on top, follows the
% settings, and changes them through its own controls.

assert(any(arrayfun(@(b) b.Action == "adjustContrast" && b.Key == "c" ...
    && isequal(b.Modifier, ["control", "shift"]), HistologyImageBrowser.keyBindings())), ...
    "Ctrl+Shift+C is not bound to the Adjust Contrast window");

app.onFigureKeyPress(struct(Key = "c", Modifier = {{"control", "shift"}}));
win = app.ContrastWindow;

assert(~isempty(win) && isvalid(win), "Ctrl+Shift+C opened no window");
assert(win.WindowStyle == "alwaysontop", "The Adjust Contrast window does not stay on top");

% Asked for again, the one window comes forward rather than a second opening.
app.runShortcut("adjustContrast");
assert(isequal(app.ContrastWindow, win), "Asking again replaced the window");
assert(isscalar(findall(groot, Type = "figure", Tag = "HistologyContrastWindow")), ...
    "Asking again opened a second window");

% Reachable from the menu and from the tile, not only from the key.
assert(~isempty(findobj(app.DisplayMenu, "-regexp", "Text", "^Adjust Contrast")), ...
    "The Display menu has no Adjust Contrast item");
context_menu_item(app.TileContextMenu, "Adjust Contrast");

ui = app.ContrastUi;
assert(~isempty(findobj(ui.Axes, Type = "area")), "The window drew no histogram");

% A percentile typed into the Display panel shows up in the window.
app.LowPercentileField.Value = 5;
app.LowPercentileField.ValueChangedFcn(app.LowPercentileField, []);
assert(ui.LowField.Value == 5, "The window did not follow a percentile set on the panel");

% Gamma typed into the window reaches the settings, and its slider follows.
ui.GammaField.Value = 2;
ui.GammaField.ValueChangedFcn(ui.GammaField, []);

key = app.ContrastUi.Channel;
now = @() HistologyImageBrowser.channelSettings(app.contrastSettings(), key);
assert(now().Gamma == 2, "Gamma typed into the window was not taken");
assert(abs(ui.GammaSlider.Value - 1) < 1e-9, "The gamma slider did not follow the field");

% Dragging a level previews on the tiles without saving anything; the release
% is what fixes the range. The first move from Auto fixes the range at the
% picture as it stands, with only the dragged point moved. These tiles are one
% channel each, so the window has that one channel to set.
group = char(HistologyImageBrowser.PrefGroup);
savedContrast = getpref(group, "Contrast");

assert(key == "ch1" && ui.ChannelDropDown.Enable == "off", ...
    "One channel on screen was offered as %s, with a choice", key);

shown = app.ContrastUi.ShownRange;
newWhite = mean(shown);
picture = tile_pictures(app);
picture = picture(1);
preview = picture.CData;

pause(2 * HistologyImageBrowser.LiveContrastInterval);
ui.WhiteSlider.ValueChangingFcn(ui.WhiteSlider, struct(Value = newWhite));

assert(now().Mode == "fixed", "Dragging White did not switch to a fixed range");
assert(~isequal(preview, picture.CData), "Dragging White did not preview on the tiles");
assert(isequal(getpref(group, "Contrast"), savedContrast), "A drag saved its range before the release");

ui.WhiteSlider.Value = newWhite;
ui.WhiteSlider.ValueChangedFcn(ui.WhiteSlider, []);

range = app.ContrastRanges.(key);

assert(abs(range(1) - shown(1)) < 1e-9 && abs(range(2) - newWhite) < 1e-9, ...
    "Moving White put the range at %s rather than %s", mat2str(range), ...
    mat2str([shown(1) newWhite]));
assert(getpref(group, "Contrast") == HistologyImageBrowser.encodeContrast(app.contrastSettings()), ...
    "The released range was not saved");
assert(ui.ModeDropDown.Value == "fixed" && ui.LowField.Enable == "off", ...
    "The window did not show the fixed range it had just set");

% Auto goes back to the percentiles and keeps the range for later.
ui.AutoButton.ButtonPushedFcn(ui.AutoButton, []);
assert(now().Mode == "percentile", "Auto did not go back to the percentiles");
assert(isfield(app.ContrastRanges, key), "Auto threw the fixed range away");

% The histogram follows the marked tile.
stems = app.drawnStems();
app.setRoiTarget(stems(2));
label = findobj(app.tileAxes(stems(2)), Tag = "tileTitle");
assert(contains(ui.Header.Text, string(label.UserData)), ...
    "The histogram did not move to the tile that was clicked: %s", ui.Header.Text);

% Reset puts everything back as the browser opens.
ui.ResetButton.ButtonPushedFcn(ui.ResetButton, []);
assert(now().Mode == "percentile" && isempty(fieldnames(app.ContrastRanges)) ...
    && now().Gamma == 1 && now().Scope == "each" && app.ContrastRgb == "linked" ...
    && isequal([app.LowPercentileField.Value, app.HighPercentileField.Value], ...
        HistologyImageBrowser.DefaultContrastPercentiles), ...
    "Reset did not go back to the defaults");

% Its own Close button closes it and leaves the settings alone.
ui.CloseButton.ButtonPushedFcn(ui.CloseButton, []);
assert(~isvalid(win) && isempty(app.ContrastWindow), "Close left the window open");

end

function check_contrast_prefs(app)
%CHECK_CONTRAST_PREFS The contrast outlives the session, and a stale saved value
% is dropped on its own without taking the others with it.

app.setContrast(Mode = "fixed", Range = [100 3000], Scope = "all", Rgb = "separate", Gamma = 0.7);
ranges = app.ContrastRanges;

assert(~isempty(fieldnames(ranges)), "A fixed range set for all channels set none");

reset_contrast_properties(app);
app.loadPreferences();

assert(app.ContrastMode == "fixed" && isequal(app.ContrastRanges, ranges) ...
    && app.ContrastScope == "all" && app.ContrastRgb == "separate" ...
    && abs(app.DisplayGamma - 0.7) < 1e-12, "The contrast did not survive preferences");

% One bad value costs that value alone.
group = char(HistologyImageBrowser.PrefGroup);
setpref(group, "Contrast", "{""Mode"":""sideways"",""Ranges"":{""ch1"":[5,5],""ch9"":[1,2]," + ...
    """bogus"":[1,2]},""Scope"":""all"",""Rgb"":""separate"",""Gamma"":1000}");

reset_contrast_properties(app);
app.loadPreferences();

assert(app.ContrastMode == "percentile" && isequal(fieldnames(app.ContrastRanges), {'ch9'}) ...
    && app.DisplayGamma == 1, "A stale contrast preference was taken");
assert(app.ContrastScope == "all" && app.ContrastRgb == "separate", ...
    "A stale contrast preference took the good ones with it");

% And one that cannot be read at all changes nothing.
setpref(group, "Contrast", "{not json");

reset_contrast_properties(app);
app.loadPreferences();

assert(app.ContrastMode == "percentile" && isempty(fieldnames(app.ContrastRanges)) ...
    && app.ContrastScope == "each" && app.DisplayGamma == 1, ...
    "An unreadable contrast preference changed the contrast");

reset_contrast(app);

end

function check_contrast_channels(app)
%CHECK_CONTRAST_CHANNELS Each channel keeps a fixed range of its own.
% A merge's channels are different stains of unrelated brightness, so moving
% one channel's range has to leave the other exactly as it was, and the range
% has to follow the channel when it is shown on its own. A composite's colors
% get a range each in the same way once they are stretched separately.

reset_contrast(app);
app.onResetFilters();

row = find(app.View.Stain == "WFA-PV" & app.View.ProjPath ~= "" & app.View.NProfiles > 0, 1);
assert(~isempty(row), "The dataset has no two-channel projection to merge");

app.VariantDropDown.Value = "proj";
app.CatalogTable.Selection = row;
app.onSelectionChanged();
app.ChannelDropDown.Value = "merge";
app.onDisplayOptionChanged();

picture = tile_pictures(app);
assert(isscalar(picture) && size(picture.CData, 3) == 3, "The merge was not drawn as one color tile");
before = picture.CData;

app.runShortcut("adjustContrast");
ui = app.ContrastUi;

% The window offers each channel, and all of them, and starts on the first.
assert(isequal(string(ui.ChannelDropDown.ItemsData), ["all", "ch1", "ch2"]), ...
    "The window offered %s for a two-channel merge", strjoin(string(ui.ChannelDropDown.ItemsData), ", "));
assert(ui.ChannelDropDown.Value == "ch1", "The window did not start on the first channel");
assert(numel(findobj(ui.Axes, Type = "area")) == 2, "The merge did not get a histogram per channel");

% Choose the second channel and bring its white down.
ui.ChannelDropDown.Value = "ch2";
ui.ChannelDropDown.ValueChangedFcn(ui.ChannelDropDown, []);

shown = app.ContrastUi.ShownRange;
newWhite = shown(1) + 0.5 * diff(shown);

ui.WhiteField.Value = newWhite;
ui.WhiteField.ValueChangedFcn(ui.WhiteField, []);

assert(app.ContrastChannels.ch2.Mode == "fixed" ...
    && max(abs(app.ContrastRanges.ch2 - [shown(1) newWhite])) < 1e-9, ...
    "White did not set the second channel's range");
assert(app.ContrastMode == "percentile" && ~isfield(app.ContrastRanges, "ch1"), ...
    "Setting the second channel's range fixed the first as well");

% The merge draws channel 1 in green and channel 2 in magenta, so green is
% channel 1 alone and red is channel 2 alone.
after = picture.CData;

assert(isvalid(picture), "Setting one channel's range rebuilt the tile");
assert(max(abs(after(:, :, 2) - before(:, :, 2)), [], "all") < 1e-12, ...
    "Setting the second channel's range moved the first");
assert(mean(after(:, :, 1), "all") > mean(before(:, :, 1), "all"), ...
    "Lowering the second channel's white did not brighten it");
assert(contains(app.describeContrast(), "channel 1") && contains(app.describeContrast(), "channel 2"), ...
    "The status did not name both channels: %s", app.describeContrast());

% Shown on its own, the second channel is drawn by its own range too, and the
% window has only that one channel to offer.
app.ChannelDropDown.Value = 2;
app.onDisplayOptionChanged();

picture = tile_pictures(app);
raw = app.loadDisplayImage(app.resolveImagePath(app.View(row, :)), 2);
expected = HistologyImageBrowser.applyContrast(raw, app.ContrastRanges.ch2, app.DisplayGamma);

assert(max(abs(picture.CData - expected), [], "all") < 1e-12, ...
    "Channel 2 on its own was not drawn by its own range");
assert(isequal(string(ui.ChannelDropDown.ItemsData), "ch2") && ui.ChannelDropDown.Enable == "off", ...
    "One channel on screen was offered with a choice");

% All channels gives every channel the one range.
app.ChannelDropDown.Value = "merge";
app.onDisplayOptionChanged();

ui.ChannelDropDown.Value = "all";
ui.ChannelDropDown.ValueChangedFcn(ui.ChannelDropDown, []);
ui.BlackField.Value = 0;
ui.BlackField.ValueChangedFcn(ui.BlackField, []);

assert(isequal(app.ContrastRanges.ch1, app.ContrastRanges.ch2) && app.ContrastRanges.ch1(1) == 0, ...
    "All channels did not give the channels one range");

% A composite kept in balance has one range for its colors. Stretched color by
% color under a fixed range, each color starts from that range -- the same
% picture -- and can then be moved on its own.
composite = find(app.View.CompositePath ~= "", 1);

app.VariantDropDown.Value = "composite";
app.CatalogTable.Selection = composite;
app.onSelectionChanged();
app.setContrast(Mode = "fixed", Range = [0 255]);

picture = tile_pictures(app);
before = picture.CData;

app.setContrast(Rgb = "separate");

assert(all(isfield(app.ContrastRanges, ["red", "green", "blue"])), ...
    "Stretching each color under a fixed range gave the colors no range");
assert(isequal(picture.CData, before), "Stretching each color under a fixed range moved the picture");

app.setContrast(Range = [0 128], Channel = "green");
after = picture.CData;

assert(isequal(after(:, :, 1), before(:, :, 1)) && mean(after(:, :, 2), "all") > mean(before(:, :, 2), "all"), ...
    "One color's range did not move that color alone");

app.closeContrastWindow();
reset_contrast(app);

end

function check_split_contrast(rootPath, metadataCSV)
%CHECK_SPLIT_CONTRAST Side by side, a change made for channel 2 leaves channel 1
% as it is drawn, in every section and whichever control makes it.
% Two sections, because a range measured on one of them would move the other's
% channel 1, and a range left over for channel 1, because switching channel 2 to
% a fixed range used to bring it back.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app)); %#ok<NASGU>

reset_contrast(app);
app.onResetFilters();
app.VariantDropDown.Value = "proj";
app.MaxTilesField.Value = 12;

pairs = find(app.View.Stain == "WFA-PV" & app.View.NProfiles == 1 & app.View.NRois == 1);

% The generated sections are equally bright, so the second is dimmed where the
% browser reads it from: pooling the two has to have something to change.
for page = 1:2
    imagePath = app.resolveImagePath(app.View(pairs(2), :));
    app.loadDisplayImage(imagePath, page);
    cache = app.ImageCache;
    key = char(HistologyImageBrowser.measureKey(imagePath) + "|" + page);
    dimmed = cache(key);
    dimmed.img = 0.5 * dimmed.img;
    cache(key) = dimmed;
end

app.CatalogTable.Selection = pairs(1:2)';
app.onSelectionChanged();
app.chooseFromMenu(app.ChannelDropDown, "split");
app.setContrast(Range = [0 7], Channel = "ch1");

stem = app.drawnStems();
stem = stem(1);
pictures = tile_pictures(app);
pages = arrayfun(@(p) HistologyImageBrowser.tilePage(ancestor(p, "axes")), pictures);
first = pictures(pages == 1);
second = pictures(pages == 2);
assert(numel(first) == 2 && numel(second) == 2, "Two sections were not drawn side by side");

    function changes(what, change)
        layout = app.ImageLayout;
        before = {{first.CData}, {second.CData}};
        change();
        check_restretched_in_place(app, layout, pictures, what);
        assert(isequal(before{1}, {first.CData}), "%s for channel 2 changed channel 1", what);
        assert(~isequal(before{2}, {second.CData}), "%s for channel 2 changed nothing", what);
    end

    function enter(control, value)
        control.Value = value;
        control.ValueChangedFcn(control, []);
    end

% Clicking channel 2 is enough for the panel's fields and for the window.
app.setRoiTarget(stem, 2);
app.runShortcut("adjustContrast");
ui = app.ContrastUi;
assert(ui.ChannelDropDown.Value == "ch2", "The window did not open on the channel clicked");

changes("The panel's percentile", @() enter(app.LowPercentileField, 10));
assert(ui.LowField.Value == 10, "The window did not follow the panel");
changes("Gamma", @() enter(ui.GammaField, 0.5));
changes("The window's percentile", @() enter(ui.HighField, 80));
changes("Measured on", @() enter(ui.ScopeDropDown, "all"));
changes("White", @() enter(ui.WhiteField, mean(app.ContrastUi.ShownRange)));
assert(app.LowPercentileField.Enable == "off", "The panel's fields stayed live for a fixed channel");

pause(2 * HistologyImageBrowser.LiveContrastInterval);
changes("Dragging Black", @() ui.BlackSlider.ValueChangingFcn(ui.BlackSlider, ...
    struct(Value = mean(app.ContrastUi.ShownRange))));
changes("Auto", @() ui.AutoButton.ButtonPushedFcn(ui.AutoButton, []));
changes("Method", @() enter(ui.ModeDropDown, "fixed"));

% Clicking channel 1 moves the panel and the window to it, and choosing it in
% the window is the same as clicking it.
app.setRoiTarget(stem, 1);
assert(ui.ChannelDropDown.Value == "ch1" && ui.GammaField.Value == 1 ...
    && ui.ModeDropDown.Value == "percentile", "The window did not move to the channel clicked");
assert(app.LowPercentileField.Enable == "on" && app.LowPercentileField.Value ...
    == HistologyImageBrowser.DefaultContrastPercentiles(1), "The panel did not move to the channel clicked");

enter(ui.ChannelDropDown, "ch2");
assert(app.markedPage() == 2 && app.LowPercentileField.Value == 10 && ui.GammaField.Value == 0.5 ...
    && app.PercentileLabel.Text == "Ch 2", ...
    "Choosing a channel in the window did not choose it on the panel");

% It outlives the session with everything else.
channels = app.ContrastChannels;
reset_contrast_properties(app);
app.loadPreferences();
assert(isequal(app.ContrastChannels, channels), "One channel's contrast did not survive preferences");

changes("Reset", @() ui.ResetButton.ButtonPushedFcn(ui.ResetButton, []));

% All channels still reaches both.
enter(ui.ChannelDropDown, "all");
before = {pictures.CData};
enter(ui.GammaField, 2);
assert(~any(cellfun(@isequal, before, {pictures.CData})), "Gamma for all channels missed one");
assert(isempty(fieldnames(app.ContrastChannels)) || ...
    ~any(structfun(@(own) isfield(own, "Gamma"), app.ContrastChannels)), ...
    "A channel kept a gamma of its own over the one for all channels");

app.closeContrastWindow();
reset_contrast(app);

end

function check_contrast_per_stain(app)
%CHECK_CONTRAST_PER_STAIN The contrast comes back with the stain it was set for.
% The same rule as the colormap: a selection of one stain records and restores
% that stain's contrast, a stain with none keeps what is on screen, and a mixed
% selection is no stain's, so it records nothing.

reset_contrast(app);
app.onResetFilters();

wfa = find(app.View.Stain == "WFA-PV" & app.View.ProjPath ~= "", 1);
neun = find(app.View.Stain == "NeuN-DAPI" & app.View.ProjPath ~= "", 1);

assert(~isempty(wfa) && ~isempty(neun), "The dataset lacks two stains to switch between");

app.VariantDropDown.Value = "proj";

select_row(app, wfa);
app.setContrast(Gamma = 0.6, Percentiles = [2 98]);

assert(isequal(app.ContrastStains, "WFA-PV"), "The contrast was not remembered for its stain");

% A stain with nothing remembered keeps the contrast on screen.
select_row(app, neun);
assert(abs(app.DisplayGamma - 0.6) < 1e-12, "A stain with no contrast of its own changed the contrast");

app.setContrast(Gamma = 1.5);

select_row(app, wfa);
assert(abs(app.DisplayGamma - 0.6) < 1e-12 ...
    && isequal([app.LowPercentileField.Value, app.HighPercentileField.Value], [2 98]), ...
    "Selecting WFA-PV again did not bring back its contrast");

select_row(app, neun);
assert(abs(app.DisplayGamma - 1.5) < 1e-12, "Selecting NeuN-DAPI again did not bring back its contrast");

% A mixed selection keeps what is on screen and records nothing.
select_row(app, sort([wfa neun]));
assert(abs(app.DisplayGamma - 1.5) < 1e-12, "A mixed selection changed the contrast");

app.setContrast(Gamma = 3);

select_row(app, wfa);
assert(abs(app.DisplayGamma - 0.6) < 1e-12, "A mixed selection overwrote WFA-PV's contrast");
select_row(app, neun);
assert(abs(app.DisplayGamma - 1.5) < 1e-12, "A mixed selection overwrote NeuN-DAPI's contrast");

% The window says whose contrast it is.
app.runShortcut("adjustContrast");
assert(contains(app.ContrastUi.StainNote.Text, "NeuN-DAPI"), ...
    "The window did not say which stain the contrast is for: %s", app.ContrastUi.StainNote.Text);

select_row(app, sort([wfa neun]));
assert(contains(app.ContrastUi.StainNote.Text, "2 stains"), ...
    "The window did not say a mixed selection is no stain's: %s", app.ContrastUi.StainNote.Text);

app.closeContrastWindow();

% Kept for the next session.
stains = app.ContrastStains;
settings = app.ContrastStainSettings;

app.ContrastStains = strings(0, 1);
app.ContrastStainSettings = strings(0, 1);
app.loadPreferences();

assert(isequal(app.ContrastStains, stains) && isequal(app.ContrastStainSettings, settings), ...
    "The contrast for each stain did not survive preferences");

% A blank stain or an unreadable setting is dropped on its own.
group = char(HistologyImageBrowser.PrefGroup);
setpref(group, "ContrastStains", ["WFA-PV"; "NeuN-DAPI"; ""; "Iba1"]);
setpref(group, "ContrastStainSettings", [settings(1); "{not json"; settings(1); settings(2)]);

app.loadPreferences();

assert(isequal(app.ContrastStains, ["WFA-PV"; "Iba1"]), ...
    "Stale stain contrasts were kept: %s", strjoin(app.ContrastStains, ", "));

% Lists that disagree in length say nothing about which went with which.
setpref(group, "ContrastStainSettings", settings(1));
app.ContrastStains = strings(0, 1);
app.ContrastStainSettings = strings(0, 1);
app.loadPreferences();

assert(isempty(app.ContrastStains), "Stain contrasts were paired from lists of different lengths");

reset_contrast(app);

end

function reset_contrast(app)
%RESET_CONTRAST Put the browser's contrast back to what it opens with, and
% forget what was remembered for each stain, so one check cannot hand the next
% a contrast that comes back with a selection.

app.setContrast(Mode = "percentile", Range = [NaN NaN], Channel = "all", ...
    Percentiles = HistologyImageBrowser.DefaultContrastPercentiles, ...
    Scope = "each", Rgb = "linked", Gamma = 1);

app.ContrastStains = strings(0, 1);
app.ContrastStainSettings = strings(0, 1);
app.savePreferences();

end

function reset_contrast_properties(app)
%RESET_CONTRAST_PROPERTIES Clear the contrast behind the browser's back, so only
% what LOADPREFERENCES restores can set it again.

app.ContrastMode = "percentile";
app.ContrastPercentiles = HistologyImageBrowser.DefaultContrastPercentiles;
app.ContrastRanges = struct();
app.ContrastScope = "each";
app.ContrastRgb = "linked";
app.DisplayGamma = 1;
app.ContrastChannels = struct();

end

function check_restretched_in_place(app, layout, pictures, what)
%CHECK_RESTRETCHED_IN_PLACE A contrast change kept the grid and its pictures.

assert(isvalid(layout) && isequal(app.ImageLayout, layout), "%s rebuilt the tiled layout", what);
assert(all(isvalid(pictures)), "%s redrew the pictures rather than restretching them", what);

end

function pictures = tile_pictures(app)
%TILE_PICTURES The image object on every drawn tile.

pictures = findall(app.ImageLayout, Type = "image", Tag = "tilePicture");

end

function picture = picture_for(pictures, stem)
%PICTURE_FOR The picture drawn for one section, among several.

for iPicture = 1:numel(pictures)
    if HistologyImageBrowser.tileStem(ancestor(pictures(iPicture), "axes")) == stem
        picture = pictures(iPicture);
        return
    end
end

error("No tile shows %s", stem);

end

function check_roi_edit_keeps_images(app)
%CHECK_ROI_EDIT_KEEPS_IMAGES An ROI session leaves the pictures where they are.
% Opening an edit, finishing a drag, reverting it, and closing the session all
% used to go through RENDERSELECTION, which destroys the tiled layout: with a
% grid of sections on screen that reread and restretched every one of them to
% move a line on one of them. Identity is the measure here for the same reason
% it is for an overlay toggle -- the layout and the drawn images have to be the
% same handles at the end as at the start.

if exist("images.roi.Line", "class") ~= 8
    skip_check("images.roi.Line needs the Image Processing Toolbox");
end

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);

require_data(~isempty(editable), ...
    "no section with a line ROI file on disk");

% Two tiles wherever the dataset allows it, because the section that is not
% being edited is the one with something to lose by a full redraw.
last = min(editable + 1, height(app.View));

app.MaxTilesField.Value = 2;
app.CatalogTable.Selection = editable:last;
app.onSelectionChanged();

layout = app.ImageLayout;
images = findall(app.ImageLayout, Type = "image");

assert(~isempty(images), "No image was drawn for an ROI edit to leave alone");

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false)); %#ok<NASGU>

assert(app.RoiEditStem == app.View.Stem(editable), ...
    "The edit did not open on the first selected section");
assert(~isempty(app.RoiEditor) && isvalid(app.RoiEditor), "Opening an edit attached no line");

check_tiles_intact(app, layout, images, "Opening an ROI edit");

G = app.RoiEditGeom;
app.onRoiEditChanged([G.x1 + 1, G.y1; G.x2, G.y2], true);

assert(app.RoiEditDirty, "Moving an endpoint left the edit reading as clean");

check_tiles_intact(app, layout, images, "Finishing a drag");

app.onRevertRoiEdits();

assert(~app.RoiEditDirty, "Reverting left the edit dirty");

check_tiles_intact(app, layout, images, "Reverting an ROI edit");

% Clean by now, so closing the session cannot raise the unsaved-changes prompt
% and block the run on a dialog nobody is there to answer.
app.EditRoiButton.Value = false;
app.onToggleEditRoi();

assert(app.RoiEditStem == "", "Closing the session left the edit open");

check_tiles_intact(app, layout, images, "Leaving an ROI edit");

end

function check_tiles_intact(app, layout, images, what)
%CHECK_TILES_INTACT Assert one step reused the tiles rather than rebuilding them.

assert(isvalid(layout) && isequal(app.ImageLayout, layout), ...
    "%s rebuilt the tiled layout", what);
assert(all(isvalid(images)), "%s reread and redrew the images", what);

end

function check_active_tile_is_marked(app)
%CHECK_ACTIVE_TILE_IS_MARKED The tile the ROI controls act on says so, follows
%the user's pick, and every title is written inside its axes rather than above it.
% Which section Edit ROI lands on used to be a choice the browser made on the
% user's behalf -- the first of the selected rows -- and a silent choice is one
% the user only discovers by having to undo it. So exactly one drawn tile
% carries the mark, it is the tile ACTIVEROISTEM names, and SETROITARGET can
% move both to any other tile on screen without the pictures being redrawn:
% picking which section to edit must not cost a dozen images off disk, and must
% not narrow the selection either, which is what used to blow the picked
% section up to full screen.

nWanted = min(3, height(app.View));

require_data(nWanted >= 2, ...
    "fewer than two sections");

app.MaxTilesField.Value = nWanted;
app.CatalogTable.Selection = 1:nWanted;
app.onSelectionChanged();

tiles = findall(app.ImageLayout, Type = "axes");

assert(numel(tiles) == nWanted, "Expected %d tiles, found %d", nWanted, numel(tiles));

assert(app.activeRoiStem() == app.View.Stem(1), ...
    "With nothing picked the ROI controls named a section other than the first drawn one");

check_one_tile_marked(app, string(app.View.Stem(1)));

layout = app.ImageLayout;
images = findall(app.ImageLayout, Type = "image");
selection = app.Selection;

wanted = string(app.View.Stem(nWanted));

assert(app.setRoiTarget(wanted), "The last drawn tile could not be made the ROI target");
assert(app.activeRoiStem() == wanted, ...
    "The ROI controls stayed on %s after %s was targeted", app.activeRoiStem(), wanted);

check_one_tile_marked(app, wanted);
check_tiles_intact(app, layout, images, "Moving the ROI target");

assert(isequal(app.Selection, selection), ...
    "Moving the ROI target changed the selection, which is what used to blow the tile up to full screen");

% A section with no tile on screen is declined outright rather than accepted
% and then quietly ignored, so the mark and the buttons cannot come apart.
assert(~app.setRoiTarget("not-a-section-in-this-view"), ...
    "A section with no tile on screen was accepted as the ROI target");

check_one_tile_marked(app, wanted);

% Handed back to the browser's own choice, so a later check starts where it
% expects rather than on whichever tile this one finished on.
app.RoiTargetStem = "";
app.markRoiTarget();

check_one_tile_marked(app, string(app.View.Stem(1)));

end

function check_one_tile_marked(app, wanted)
%CHECK_ONE_TILE_MARKED Exactly one drawn tile says the ROI controls act on it.

tiles = findall(app.ImageLayout, Type = "axes");

nMarked = 0;

for iTile = 1:numel(tiles)
    ax = tiles(iTile);
    label = findobj(ax, Tag = "tileTitle");

    assert(numel(label) == 1, "A tile drew %d labels inside its box", numel(label));
    assert(isempty(char(ax.Title.String)), ...
        "A tile left its label above the box as well as inside it");

    isMarked = contains(string(label.String), "ROI target");

    assert(isMarked == (HistologyImageBrowser.tileStem(ax) == wanted), ...
        "The ROI target mark is on the wrong tile: expected it on %s", wanted);

    % The frame is the half of the mark that survives being printed in grey,
    % so it has to agree with the words rather than being set once and left.
    assert((ax.LineWidth > 2) == isMarked, ...
        "A tile's frame weight disagreed with its label about being the ROI target");

    nMarked = nMarked + isMarked;
end

assert(nMarked == 1, "Expected exactly one tile marked as the ROI target, found %d", nMarked);

end

function check_editor_survives_toggle(app)
%CHECK_EDITOR_SURVIVES_TOGGLE An open ROI edit outlives an overlay toggle.
% The draggable line is the one thing on a tile the mouse may be holding, so
% the cheap path must not delete and rebuild it, and it has to come back on top
% of the shading rather than underneath it.

if exist("images.roi.Line", "class") ~= 8
    skip_check("images.roi.Line needs the Image Processing Toolbox");
end

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath), 1);

require_data(~isempty(editable), ...
    "no section with a line ROI file on disk");

app.MaxTilesField.Value = 1;
app.CatalogTable.Selection = editable;
app.onSelectionChanged();

app.EditRoiButton.Value = true;
app.onToggleEditRoi();
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(~isempty(app.RoiEditor) && isvalid(app.RoiEditor), "No draggable line was attached");

editor = app.RoiEditor;
ax = editor.Parent;

app.ShowBandCheck.Value = ~app.ShowBandCheck.Value;
app.onDisplayOptionChanged();

assert(isvalid(editor), "An overlay toggle deleted the line being dragged");
assert(isequal(app.RoiEditor, editor), "An overlay toggle rebuilt the line being dragged");
assert(isequal(editor.Parent, ax), "An overlay toggle moved the line off its tile");

% Restacking is best effort, so the order is only checked where the release
% actually parks the ROI among the axes children.
siblings = ax.Children;
position = find(arrayfun(@(h) isequal(h, editor), siblings), 1);

if ~isempty(position)
    assert(position == 1, ...
        "The line being dragged was left underneath the overlay drawn after it");
end

end

function check_plot_context_menus(rootPath, metadataCSV)
%CHECK_PLOT_CONTEXT_MENUS Every object of a plot raises the menu, and the
%per-tile items act on the tile that was clicked.
% Reaching the menu from the bare axes proves nothing on its own: the pointer
% lands on whichever object is topmost, so the image, the title, and every
% overlay graphic are checked as well. The overlay is then switched off and on,
% because those objects are deleted and recreated by the incremental redraw and
% the menu has to be handed to the new ones.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close_browser(app));

editable = find(app.View.RoiPath ~= "" & isfile(app.View.RoiPath));

if numel(editable) < 2
    editable = (1:min(2, height(app.View)))';
end

app.MaxTilesField.Value = 2;
app.CatalogTable.Selection = editable(1:2)';
app.onSelectionChanged();

menu = app.TileContextMenu;

assert(~isempty(menu) && isvalid(menu), "No tile context menu was built");
assert(isequal(menu.Parent, app.Fig), ...
    "The context menu is not parented to the figure that uses it");

check_tiles_carry_menu(app, menu);
check_profile_carries_menu(app);

% The overlay objects that come back from a toggle are new ones.
app.ShowBandCheck.Value = ~app.ShowBandCheck.Value;
app.onDisplayOptionChanged();
app.ShowBandCheck.Value = ~app.ShowBandCheck.Value;
app.onDisplayOptionChanged();

check_tiles_carry_menu(app, menu);

skipped = strings(0, 1);

skipped = run_part(skipped, "click moves the ROI target", ...
    @() check_click_moves_roi_target(app));
skipped = run_part(skipped, "menu targets the clicked tile", ...
    @() check_context_targets_clicked_tile(app, menu));
check_context_item_writes_panel(app, menu);
check_stranded_menu_is_rebuilt(app);

skip_parts(skipped);

end

function check_stranded_menu_is_rebuilt(app)
%CHECK_STRANDED_MENU_IS_REBUILT A menu found in another figure is replaced.
% MATLAB refuses to hand an object a menu from a different figure, and it
% errors rather than declining, so a menu that had come to belong elsewhere
% used to fail every redraw after it. The next redraw has to build a fresh one
% in the app figure instead.

other = figure(Visible = "off");
closeOther = onCleanup(@() close(other));

stranded = app.TileContextMenu;
stranded.Parent = other;

app.onSelectionChanged();

menu = app.TileContextMenu;

assert(isvalid(menu) && isequal(menu.Parent, app.Fig), ...
    "The redraw kept a context menu that belongs to another figure");
assert(~isvalid(stranded), "The stranded context menu was left behind");

check_tiles_carry_menu(app, menu);
check_profile_carries_menu(app);

end

function check_tiles_carry_menu(app, menu)
%CHECK_TILES_CARRY_MENU Every graphic on every tile answers both mouse buttons.
% The menu and the left-click that picks the tile ride on one walk over the
% axes and its contents, so they are checked together: an overlay object the
% walk missed would take the menu and the pick away at once, and would do it
% silently on whichever option happened to be switched on.

tiles = findall(app.ImageLayout, Type = "axes");

assert(~isempty(tiles), "No tiles were drawn to right-click");

for iTile = 1:numel(tiles)
    ax = tiles(iTile);

    assert(isequal(ax.ContextMenu, menu), "A tile axes raised no context menu");
    assert(isequal(ax.Title.ContextMenu, menu), "A tile title raised no context menu");
    assert(~isempty(ax.ButtonDownFcn), "A tile axes answered no left-click");

    % The image never receives the click itself, because DRAWIMAGETILE switches
    % its PickableParts off and the axes behind it answers instead; it still
    % has to carry the same menu, so the two cannot come apart.
    targets = [findobj(ax, Type = "image"); findobj(ax, Tag = "roiOverlay")];

    assert(~isempty(targets), "A tile drew neither an image nor an overlay");

    for iTarget = 1:numel(targets)
        assert(isequal(targets(iTarget).ContextMenu, menu), ...
            "A %s on a tile raised no context menu", targets(iTarget).Type);
        assert(~isempty(targets(iTarget).ButtonDownFcn), ...
            "A %s on a tile answered no left-click", targets(iTarget).Type);
    end
end

end

function check_profile_carries_menu(app)
%CHECK_PROFILE_CARRIES_MENU The profile axes and its traces raise their own menu.

menu = app.ProfileContextMenu;

assert(~isempty(menu) && isvalid(menu), "No profile context menu was built");
assert(isequal(app.ProfileAxes.ContextMenu, menu), "The profile axes raised no context menu");

% No left-click handler here. The plot draws every selected section at once, so
% there is no one section a click on it could be picking.
assert(isempty(app.ProfileAxes.ButtonDownFcn), ...
    "The profile axes took the tile click handler, which has no section to pick");

traces = findobj(app.ProfileAxes, Type = "line");

for iTrace = 1:numel(traces)
    assert(isequal(traces(iTrace).ContextMenu, menu), ...
        "A profile trace raised no context menu");
end

end

function check_click_moves_roi_target(app)
%CHECK_CLICK_MOVES_ROI_TARGET A left-click on a tile hands it the ROI controls.
% The click is answered by whatever graphic the pointer landed on rather than
% by the axes alone, so an overlay object is the thing clicked here: a tile
% that only answered clicks on its bare background would ignore the click
% wherever the band, the line, or the label covers the picture, which is most
% of where anyone aims.
%
% What it must not do is move the selection. Narrowing the selection to the
% clicked row is how this used to be done from the context menu, and it threw
% every other section off screen in the act of picking one of them.

rows = app.selectedRows();

require_data(height(rows) >= 2, ...
    "fewer than two selected sections");

before = app.Selection;
wanted = string(rows.Stem(2));
ax = tile_for_stem(app, wanted);

clicked = findobj(ax, Tag = "roiOverlay");

if isempty(clicked)
    clicked = ax;
end

assert(~isempty(clicked(1).ButtonDownFcn), ...
    "A %s on a tile answered no left-click", clicked(1).Type);

clicked(1).ButtonDownFcn(clicked(1), struct());

assert(app.activeRoiStem() == wanted, ...
    "Clicking a tile left the ROI controls on %s rather than on %s", ...
    app.activeRoiStem(), wanted);

assert(isequal(app.Selection, before), ...
    "Clicking a tile changed the selection, which is what blew it up to full screen");

end

function check_context_targets_clicked_tile(app, menu)
%CHECK_CONTEXT_TARGETS_CLICKED_TILE Edit ROI edits the tile under the pointer.
% With several sections on screen the panel's own Edit ROI takes the marked
% tile, which starts out as the first drawn one, so the check that matters is
% on the second tile: right-clicking it has to reach its section rather than
% the one the panel would have chosen, and has to leave the rest of the
% selection on screen while it does.

if exist("images.roi.Line", "class") ~= 8
    skip_check("images.roi.Line needs the Image Processing Toolbox");
end

rows = app.selectedRows();

require_data(height(rows) >= 2, ...
    "fewer than two selected sections");

% Handed back to the browser's own choice first, so this check exercises the
% menu moving the target rather than finding it already moved by the click
% check above.
app.RoiTargetStem = "";
app.markRoiTarget();

before = app.Selection;
wanted = string(rows.Stem(2));
ax = tile_for_stem(app, wanted);

% Clicked on an overlay graphic rather than on the axes, so the walk from the
% object the pointer landed on up to its tile is exercised too.
clicked = findobj(ax, Tag = "roiOverlay");

if isempty(clicked)
    clicked = findobj(ax, Type = "image");
end

menu.ContextMenuOpeningFcn(menu, struct(ContextObject = clicked(1)));

assert(isequal(app.ContextAxes, ax), ...
    "The right-click did not resolve to the tile the pointer was over");

heading = findobj(menu, Tag = "contextTileLabel");

assert(contains(string(heading.Text), wanted), ...
    "The menu did not name the section it came up on: %s", heading.Text);

item = context_menu_item(menu, "Edit ROI");
item.MenuSelectedFcn(item, struct());
leaveEdit = onCleanup(@() app.exitRoiEdit(false));

assert(app.RoiEditStem == wanted, ...
    "Edit ROI from the context menu started on %s rather than on the clicked %s", ...
    app.RoiEditStem, wanted);

assert(isequal(app.Selection, before), ...
    "Edit ROI from the context menu narrowed the selection, which used to make the tile full screen");

assert(numel(findall(app.ImageLayout, Type = "axes")) == numel(before), ...
    "Editing from the context menu left %d of %d sections on screen", ...
    numel(findall(app.ImageLayout, Type = "axes")), numel(before));

end

function check_context_item_writes_panel(app, menu)
%CHECK_CONTEXT_ITEM_WRITES_PANEL A context item goes through the panel control.
% Nothing about what an option means may be written twice, so the proof is that
% the panel moves: a right-click and a click on the checkbox are one path.

before = app.ShowBandCheck.Value;

item = context_menu_item(menu, "Sampling Band");
item.MenuSelectedFcn(item, struct());

assert(app.ShowBandCheck.Value ~= before, ...
    "The context menu did not move the checkbox it mirrors");

item.MenuSelectedFcn(item, struct());

assert(app.ShowBandCheck.Value == before, "The context menu could not put the band back");

% A list is mirrored as a submenu SYNCDISPLAYMENU fills in, so the items have to
% exist and picking one has to reach the list.
colormapMenu = context_menu_item(menu, "Colormap");
list = app.ColormapDropDowns(1);
choices = string(list.Items);

assert(numel(colormapMenu.Children) == numel(choices), ...
    "The Colormap submenu offered %d of %d colormaps", ...
    numel(colormapMenu.Children), numel(choices));

wanted = choices(find(choices ~= string(list.Value), 1));
child = findobj(colormapMenu.Children, Text = wanted);
child.MenuSelectedFcn(child, struct());

assert(string(list.Value) == wanted, ...
    "The context menu did not move the channel's colormap list");
assert(child.Checked == "on", "The context menu did not follow the choice it made");

end

function ax = tile_for_stem(app, stem)
%TILE_FOR_STEM Find the drawn tile belonging to one section.

tiles = findall(app.ImageLayout, Type = "axes");

for iTile = 1:numel(tiles)
    if HistologyImageBrowser.tileStem(tiles(iTile)) == stem
        ax = tiles(iTile);
        return
    end
end

error("No tile on screen was stamped with the section %s", stem);

end

function item = context_menu_item(menu, label)
%CONTEXT_MENU_ITEM Find one item of a context menu by the text it starts with.
% Matched on the start rather than the whole label, because SHORTCUTHINT adds
% the key an item advertises to the end of its text.

items = menu.Children;

for iItem = 1:numel(items)
    if startsWith(string(items(iItem).Text), label)
        item = items(iItem);
        return
    end
end

error("The context menu has no ""%s"" item", label);

end

function objects = overlay_objects(app)
%OVERLAY_OBJECTS Every graphic the ROI overlay drew on the tiles now on screen.

objects = findobj(app.ImagePanel, Tag = "roiOverlay");

end

function check_catalog_table(rootPath, metadataCSV)
%CHECK_CATALOG_TABLE A header sort still leaves the selection on its section.
% The one thing column sorting could break, and the reason it was switched off
% for so long: obj.Selection holds indices into obj.View, so a table showing
% the rows in an order of its own would make every one of those indices name
% the wrong section. Sorting cannot be driven through the widget without a
% mouse, so it is simulated by putting the widget in the state a sort leaves it
% in -- DisplayRowOrder set, DisplayDataChangedFcn fired -- which is enough to
% exercise everything downstream of the click.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() close(app.Fig)); %#ok<NASGU>

app.onResetFilters();

assert(height(app.View) > 2, "The dataset is too small to sort");
assert(all(app.CatalogTable.ColumnSortable), "Column sorting was left switched off");
assert(~isempty(app.CatalogTable.DisplayDataChangedFcn), "Nothing follows a header sort");

check_catalog_key_column(app);
check_catalog_sort(app);
check_catalog_columns(app);
check_catalog_table_prefs(app);
check_stale_catalog_prefs(app);

end

function check_catalog_key_column(app)
%CHECK_CATALOG_KEY_COLUMN Every drawn row carries its stem, out of sight.

key = HistologyImageBrowser.CatalogKeyColumn;
names = string(app.CatalogTable.Data.Properties.VariableNames);

assert(names(end) == key, "The table carries no key column");
assert(isequal(string(app.CatalogTable.Data.(key)), string(app.View.Stem)), ...
    "The key column does not hold the stems of the view");

widths = app.CatalogTable.ColumnWidth;

assert(numel(widths) == numel(names), "The widths do not describe the columns");
assert(isequal(widths{end}, 0), "The key column is drawn wide enough to see");

end

function check_catalog_sort(app)
%CHECK_CATALOG_SORT Sorting reorders the view, not just the picture of it.

key = HistologyImageBrowser.CatalogKeyColumn;

% Row 3 rather than row 1, so a selection that silently stayed where it was
% would show up here as a failure.
app.CatalogTable.Selection = 3;
app.onSelectionChanged();

selected = string(app.selectedRows().Stem);

before = app.CatalogTable.Data;

% Section is never blank in this fixture, and its heading is not its catalog
% name, so recovering it proves the heading was mapped back to a column name
% the preferences can be written in.
assert(~any(ismissing(before.Section) | before.Section == ""), ...
    "The Section column has blanks, which this check cannot sort around");

[~, order] = sortrows(before, "Section", "descend");

app.CatalogTable.DisplayRowOrder = order(:).';
feval(app.CatalogTable.DisplayDataChangedFcn, app.CatalogTable, struct());

expected = string(before.(key));
expected = expected(order);

assert(isequal(string(app.View.Stem), expected), ...
    "The view was not put in the order the table showed");
assert(isequal(string(app.CatalogTable.Data.(key)), string(app.View.Stem)), ...
    "The table data and the view came apart after a sort");
assert(isequal(string(app.CatalogTable.DisplayData.(key)), string(app.View.Stem)), ...
    "What the table displays is not the order the view holds");

% The point of all of it: an index into the table still names its section.
rows = app.selectedRows();

assert(height(rows) == 1 && string(rows.Stem) == selected, ...
    "The selection moved off %s onto another section", selected);
assert(string(app.CatalogTable.Data.(key)(app.CatalogTable.Selection)) == selected, ...
    "The highlighted row is not the section the browser thinks is selected");

assert(app.CatalogSortColumn == "SectionID", ...
    "The sort was recorded as one on %s rather than on SectionID", app.CatalogSortColumn);
assert(app.CatalogSortDirection == "descend", ...
    "The sort was recorded as %s", app.CatalogSortDirection);

% A sort the user made outlives the next filter change, which is the whole
% reason for reproducing it rather than only noting that it happened.
app.ProfileOnlyCheck.Value = true;
app.applyFilters();

assert(height(app.View) > 1, "Filtering to profiles left too little to sort");
assert(issorted(string(app.CatalogTable.Data.Section), "descend"), ...
    "The column sort did not survive a refilter");

% Reaching for the Sort by preset is asking for a different order, so the
% column sort gives way to it rather than quietly outranking it.
app.SortDropDown.Value = "plate";
app.applyFilters();

assert(app.CatalogSortColumn == "", "Choosing a Sort by preset left the column sort in force");

app.onResetFilters();

end

function check_catalog_columns(app)
%CHECK_CATALOG_COLUMNS An arrangement decides the columns and their order.

key = HistologyImageBrowser.CatalogKeyColumn;

app.CatalogTable.Selection = 2;
app.onSelectionChanged();

selected = string(app.selectedRows().Stem);

wanted = ["SectionID", "Notes", "Stain"];
app.applyCatalogColumns(wanted);

assert(isequal(app.CatalogColumns, wanted), "The arrangement was not adopted");
assert(isequal(string(app.CatalogTable.Data.Properties.VariableNames), ...
    ["Section", "Notes", "Stain", key]), ...
    "The table shows %s", strjoin(string(app.CatalogTable.Data.Properties.VariableNames), ", "));

% Only the columns changed, so the selection has nothing to follow.
assert(string(app.selectedRows().Stem) == selected, ...
    "Rearranging the columns moved the selection");
assert(string(app.CatalogTable.Data.(key)(app.CatalogTable.Selection)) == selected, ...
    "Rearranging the columns lost the highlighted row");

% An arrangement naming columns that do not exist has to leave a usable table
% rather than an empty one.
app.applyCatalogColumns(["GoneAway", "AlsoGone"]);

assert(isequal(app.CatalogColumns, HistologyImageBrowser.DefaultCatalogColumns), ...
    "An unusable arrangement was adopted rather than refused");
assert(height(app.CatalogTable.Data) == height(app.View), "The table went empty");

% Hiding the column the rows are ordered by leaves nothing on screen to explain
% the order, so the sort goes with it.
app.CatalogSortColumn = "Stain";
app.CatalogSortDirection = "ascend";
app.applyCatalogColumns(["SectionID", "Hemisphere"]);

assert(app.CatalogSortColumn == "", "A sort on a hidden column was left in force");

end

function check_catalog_table_prefs(app)
%CHECK_CATALOG_TABLE_PREFS The arrangement and the sort come back next session.

group = char(HistologyImageBrowser.PrefGroup);

wanted = ["Stain", "SectionID", "Notes"];

app.applyCatalogColumns(wanted);
app.CatalogSortColumn = "Stain";
app.CatalogSortDirection = "descend";
app.savePreferences();

assert(isequal(string(getpref(group, "CatalogColumns")), wanted), ...
    "The arrangement was not written to preferences");

% Put back without persisting, so only the saved values can restore them.
app.applyCatalogColumns(HistologyImageBrowser.DefaultCatalogColumns, persist = false);
app.CatalogSortColumn = "";

app.loadPreferences();

assert(isequal(app.CatalogColumns, wanted), "The saved arrangement did not come back");
assert(app.CatalogSortColumn == "Stain" && app.CatalogSortDirection == "descend", ...
    "The saved sort came back as %s %s", app.CatalogSortColumn, app.CatalogSortDirection);

end

function check_stale_catalog_prefs(app)
%CHECK_STALE_CATALOG_PREFS A preference that no longer makes sense is dropped.
% Both halves have to be judged together: an arrangement can name a column this
% release stopped offering, and a sort can name a column the arrangement does
% not show. Either left standing gives a table ordered by something invisible,
% or no table at all.

group = char(HistologyImageBrowser.PrefGroup);

setpref(group, "CatalogColumns", ["GoneAway", "AlsoGone"]);
setpref(group, "CatalogSortColumn", "GoneAway");
app.loadPreferences();

assert(isequal(app.CatalogColumns, HistologyImageBrowser.DefaultCatalogColumns), ...
    "A stale arrangement was restored rather than replaced by the default");
assert(app.CatalogSortColumn == "", "A sort on a column that no longer exists was restored");
assert(height(app.CatalogTable.Data) == height(app.View), "The stale arrangement emptied the table");

setpref(group, "CatalogColumns", ["SectionID", "Stain"]);
setpref(group, "CatalogSortColumn", "Notes");
app.loadPreferences();

assert(isequal(app.CatalogColumns, ["SectionID", "Stain"]), "The saved arrangement was refused");
assert(app.CatalogSortColumn == "", "A sort on a column the arrangement hides was restored");

% A direction nothing can be sorted in falls back rather than reaching SORTROWS.
setpref(group, "CatalogSortColumn", "Stain");
setpref(group, "CatalogSortDirection", "sideways");
app.loadPreferences();

assert(app.CatalogSortColumn == "Stain", "A usable sort column was dropped with its direction");
assert(app.CatalogSortDirection == "ascend", ...
    "An unusable direction was restored as %s", app.CatalogSortDirection);

% Anything that is not text at all has to be refused before it is converted.
setpref(group, "CatalogColumns", 42);
app.loadPreferences();

assert(isequal(app.CatalogColumns, HistologyImageBrowser.DefaultCatalogColumns), ...
    "A preference that is not a column list was adopted");

end

function check_tracker_download_failure(rootPath, metadataCSV)
%CHECK_TRACKER_DOWNLOAD_FAILURE A tracker that cannot be reached costs only itself.
% The images, the profiles, and the catalog built from them are all on local
% disk. A published sheet that will not download used to unwind the whole load
% and leave the browser holding a table with no variables at all, which then
% failed a long way from the cause. What is checked here is that the load goes
% ahead, that it says what it lost, and that a configured CSV is read in place
% of the download when there is one.

app = HistologyImageBrowser(rootPath, metadataCSV = metadataCSV);
closeApp = onCleanup(@() delete(app.Fig));

loaded = height(app.Catalog);
assert(loaded > 0, "The dataset did not load before the tracker was broken");

% A link to the spreadsheet rather than to a published copy of it is refused
% before anything is sent, so this is the failure a dead sheet gives without
% needing a network to produce it.
app.PublishedUrl = "https://docs.google.com/spreadsheets/d/1abcdef/edit";

% Nothing to fall back to, so the load has to go ahead on the images alone.
app.MetadataPath = "";
app.onLoadData();

assert(height(app.Catalog) == loaded, ...
    "A failed download cost the catalog: %d sections of %d", height(app.Catalog), loaded);
assert(ismember("RoiPath", string(app.View.Properties.VariableNames)), ...
    "The view came back without the catalog's variables");
assert(~any(app.Catalog.InTracker), "Sections were marked tracked with no tracker read");
assert(all(isnan(app.Catalog.AtlasPlate)), "A plate number arrived with no tracker read");

assert(app.StatusLevel == "warning", ...
    "A degraded load was reported as %s rather than a warning", app.StatusLevel);

status = string(app.StatusLabel.Text);

assert(contains(status, "without the published tracker"), ...
    "The status bar does not say the tracker was missed: %s", status);
assert(~contains(status, newline), ...
    "The download error reached the status bar with its line breaks: %s", status);
assert(contains(status, "Plate") && contains(status, "Notes"), ...
    "The status bar does not name the columns that went blank: %s", status);

require_data(metadataCSV ~= "", ...
    "no tracker CSV to fall back to");

% With a CSV configured as well, the load is worth running against it rather
% than against nothing: it is the same tracker, exported by hand.
app.MetadataPath = metadataCSV;
app.onLoadData();

assert(any(app.Catalog.InTracker), ...
    "The tracker CSV was not read in place of the download");
assert(app.StatusLevel == "warning", ...
    "A load that fell back to the CSV was reported as %s", app.StatusLevel);
assert(contains(string(app.StatusLabel.Text), "tracker CSV"), ...
    "The status bar does not say which tracker was read: %s", app.StatusLabel.Text);

end
