# histology_browser

MATLAB tools for browsing histology sections and the cortical line profiles measured from
them in Fiji. The centerpiece is `HistologyImageBrowser`, a GUI that catalogs every image
rendition under a histology root folder, filters them by subject / hemisphere / stain /
plate, and overlays every Fiji line ROI on a section, named for the region it measures,
along with its intensity profile.

Extracted from [`helper_fnc`](https://github.com/dstolz/helper_fnc) so the browser and its ingest helpers can
be used without pulling in that repository's general-purpose utilities.

This folder is part of [`histology_analysis`](../README.md). It was a standalone repository,
`dstolz/histology_browser`, until September 2026; its history came with it, so
`git log -- histology_browser/` reaches back to its first commit.

## Quick start

```matlab
cd('c:\src\histology_analysis')
addpath_nogit(pwd)                           % this folder and the rest of histology_analysis

% Open on the last folder used, then use Dataset > Load Dataset:
launch_histology_browser()

% Or load a dataset immediately:
launch_histology_browser("D:/GM6001_HISTOLOGY/", ...
    metadataCSV = "D:/GM6001_HISTOLOGY/Trackers - Sections.csv")

% Or read the tracker straight from the published Google Sheet:
launch_histology_browser("D:/GM6001_HISTOLOGY/", ...
    publishedUrl = "https://docs.google.com/spreadsheets/d/e/2PACX-.../pub?gid=1084786865&single=true&output=csv")

% Or read it over the Sheets API, which can also write back:
launch_histology_browser("D:/GM6001_HISTOLOGY/", ...
    sheetUrl = "https://docs.google.com/spreadsheets/d/1yz6.../edit", ...
    sheetCredentials = "C:/keys/histology-sheets.json")
```

When only the browser is wanted, two folders are needed: this one, and the repository folder,
which holds the `+histdb` package the browser calls:

```matlab
addpath('c:\src\histology_analysis', 'c:\src\histology_analysis\histology_browser')
```

The `@HistologyImageBrowser` class folder is resolved by its parent directory, which must be
the folder added to the path — not the class folder itself.

## What it expects on disk

The browser reads the output of the Fiji batch line-measure workflow. Under the root folder
it discovers, per acquisition:

- image renditions — raw `.czi` plus the `_proj`, `_mid`, and `_composite` exports;
- one `.roi` sidecar per measured line, in ImageJ's binary ROI format;
- one `*values.csv` profile file per measured line;
- optionally a `*_roi_surface.json` per line, written by this browser, holding where the
  brain surface sits on it — see **Marking the brain surface**.

Filenames are expected to follow

```
SUBJ-ID-<n><SampleID>_<Section>_<Hemi>_<Stain>_<Z>_<Date>_<ImageNumber>
```

Names that do not match are still cataloged and browsable — `parse_histology_filename`
reports the mismatch through an `isValid` flag instead of raising, and the browser counts
unparsed names in its status bar.

`fiji/MACRO_Batch_LineMeasure.ijm` is the macro that produces the `.roi` and `*values.csv`
sidecars. It runs inside Fiji/ImageJ, not MATLAB, and is included here so the two halves of
the workflow stay together.

### Several ROIs on one section

A section can carry more than one line, one per region measured across it. The two sidecars
of a line are tied together by the label in their filenames:

```
<stem>_proj_roi.roi        <stem>_proj_values.csv        the section's first line
<stem>_proj_B_roi.roi      <stem>_proj_B_values.csv      the second, and so on
```

Each line is filed under a **key** — `A`, `B`, `C` … — taken from that label. The macro
writes the first line's sidecars without a label at all, so an unlabelled pair is key `A`
and a dataset measured before any of this existed reads back unchanged, as sections with one
ROI each.

The macro names both files after the region it was run for: the suffix `_ACx_values` gives
`_proj_ACx_values.csv` and `_proj_ACx_roi.roi`. Earlier versions always wrote the ROI as
`<base>_roi.roi`, which left the two halves of one line disagreeing — `_proj_roi.roi` beside
`_proj_ACxvalues.csv`. Such an unlabelled `.roi` is given to the one profile that has no `.roi`
of its own; when several have none it is left unpaired. That section reads as one ROI keyed
`ACx`, and because its line lives in the file key `A` would use, **Add ROI** passes over `A`
there and starts at `B`. Files left out or not paired are named in the catalog's `PairingNote`
column. A `_mid` sidecar never takes the place of the projection's.

Keys are only ever letters, so `Name ROIs…` in the display panel says what they measure —
`A` is `ACx`, `B` is `S1`. Those names are what the overlay caption, the profile legend, the
ROI dropdown, and the catalog's ROIs column show, on every section at once. They are stored
as a MATLAB preference, so they carry over between sessions, and nothing on disk is renamed:
the keys in the filenames stay as they are.

An optional section tracker is joined onto the catalog by image filename stem, supplying
annotations the filenames do not carry. It can come from a CSV export (`metadataCSV`) or
from the published copy of the Google Sheet it is maintained in (`publishedUrl`), or over the
Sheets API from the sheet itself (`sheetUrl`) — see below.

The three are read in that reverse order of preference: `sheetUrl` first, then
`publishedUrl`, then `metadataCSV`, and the first one that can be read is used: a source that
fails is named on the status bar and the next one set is tried. Setting a better source
therefore does not mean clearing the others, which stay configured as fallbacks. A source named
on the launch call is used for that session, ahead of a saved one, and is not saved.
Which one a load actually used is named on the status bar, and the tracker link above the
search field opens it.

Pick by what the sitting needs. The published copy is the least trouble to set up and needs
no credentials; the Sheets API is the only one that can write a review back, and needs a
Google Cloud project to issue the key — see [Reading the tracker over the Sheets
API](#reading-the-tracker-over-the-sheets-api) for the caveat on that.

## Reading the tracker from a published Google Sheet

The tracker is a tab in a Google Sheet. Pointing the browser at it directly means no
exporting a CSV by hand every time somebody edits it.

### Publishing the tab

In the sheet, **File → Share → Publish to web**. Choose the **Sections** tab (not "Entire
document") and the **Comma-separated values (.csv)** format, then Publish. Paste the link
it gives you into **Dataset → Published Sheet** in the browser.

That link is checked as soon as it is set — it is downloaded there and then rather than at
the next load, so a link that will not work says so while you are still looking at the
dialog that set it.

### What publishing does and does not do

Publishing exposes **that one tab** to anyone who has the link. The rest of the workbook
stays private, and the link is not indexed or guessable, but it is not access-controlled
either. Do not take the shortcut of setting the whole file to "anyone with the link can
view" to achieve the same thing — that would expose every other tab, including the
subject records.

Leave **"Automatically republish when changes are made"** checked, which is the default.
Edits then reach the published copy on their own. Google caches it, so an edit made in the
last few minutes may not be in what the browser downloads; for the usual rhythm of editing
the tracker and reloading later, that is invisible.

### Read-only

This route is one-way. A published sheet serves its contents and accepts nothing back, so
the browser reads the tracker and never writes to it. Writing goes through the Sheets API
instead, which is the next section.

### Notes

- The published CSV keeps the blank and title rows above the header, exactly as the
  exported CSV did, so the header is searched for rather than assumed to be row 1.
- The download is written to a temporary file as UTF-8 and deleted after the load, so
  micrometre and degree signs in the Notes column survive the round trip.
- A link that serves the tab as a web page is accepted and asked for as CSV instead. An
  ordinary `/edit` link is refused, with a message saying what to paste instead — it is
  the most likely thing to be pasted and would never work.
- Naming a published sheet takes precedence over naming a tracker CSV.

## Reading the tracker over the Sheets API

The tracker is a tab in a spreadsheet several people edit. Reading it directly means the
browser shows what the sheet says now rather than what it said when somebody last exported
it, and it makes writing back possible. Both directions go through `SectionTracker`.

> **Before starting:** this route needs a service account key, and issuing one needs a
> Google Cloud project. Creating a Cloud project under a `umd.edu` account is blocked by
> organization policy, so unless that policy has changed or the key comes from a project
> outside it, the published-sheet route above is the one that will work. The code is here
> and tested either way; only the credential is gated.

### One-time setup

The sheet is private, so this needs a service account: a Google identity that belongs to a
program rather than a person, authenticating with a key file instead of a browser prompt.
Nothing about the spreadsheet's sharing changes except that one more address can see it.

1. In the [Google Cloud console](https://console.cloud.google.com), create a project (or
   pick an existing one) and enable the **Google Sheets API** for it.
2. Under **IAM & Admin → Service Accounts**, create a service account. It needs no project
   roles — its access comes entirely from what the spreadsheet is shared with.
3. On that account, **Keys → Add key → Create new key → JSON**. Save the file somewhere
   outside this repository; the private key inside it grants whatever access the account
   has, to anyone holding the file.
4. Copy the account's `client_email` (it looks like
   `something@project.iam.gserviceaccount.com`) and share the spreadsheet with it:
   **Viewer** to read, **Editor** to write back.
5. In the browser, **Dataset → Google Sheet Tracker → Configure**, and give it the
   spreadsheet URL, the tab name, and the key file. **Test Connection** reads the tab and
   reports what it found. It does not check write access.

### Writing back

Writing needs three columns the browser maintains, added by **Dataset → Google Sheet Tracker →
Prepare Sheet for Writing**. It says what it will change and waits to be told to go ahead.
All are additive; no existing cell is touched, and Google Sheets version history can undo
it. Load again afterwards. Rows with no `Image Filename` get no identifier, and rows that share
one are listed.

| Column | Why it exists |
|---|---|
| `Row UID` | Names a row in a way that survives sorting, filtering, and edits to every other column. |
| `Last Updated` | UTC ISO 8601 timestamp of the last write this code made to the row, so a value that changed on its own is distinguishable from one the browser wrote. |
| `Measured` | Whether the section has been measured. `yes` or blank. |

`Row UID` and `Last Updated` are bookkeeping and are never writable by hand — `updateRows` refuses them. `Measured` is an ordinary column that happens to be created here; it holds a judgement someone makes while reviewing, so it is written like any other.

### Reviewing sections

**Ctrl+M** writes the measured flag to the tracker for whatever is selected. It acts on
the whole selection, so a stack of sections from one slide can be marked in one go, and
it toggles: it marks until everything selected is marked, and only then starts clearing,
so it is safe to press repeatedly down a stack.

The `Meas` column, added to the catalog table with **Columns...**, shows a tick for measured
sections, so what is still outstanding is visible while working. A successful write updates the table in
place without moving the selection.

Sections the tracker has no row for, or that several rows match, are skipped rather than
refusing the whole write. A review changed in the sheet since the load, or a note typed in
Measured, is quoted and asked about before it is overwritten.
When nothing selected can be written to, the status bar names the reason instead: no
sheet, no key file, no selection, or rows with no `Row UID` yet.

Rows are found by `Row UID`, which the catalog carries across during the join. That
matters because the read-side join tolerates a tracker entry being a *prefix* of an
image name — fine for reading, too loose to write through.

From MATLAB:

```matlab
tracker = SectionTracker(url, "C:/keys/histology-sheets.json");
tracker.ensureSchema();                       % idempotent; safe to run any time

idx = tracker.findRows({"Hemisphere", "L", "Content", "DAPI"});
disp(tracker.Table(idx, :))

tracker.updateRows( ...
    {"Image Filename", "SUBJ-ID-896_2A_L_DAPI_Z1_250408_1"}, ...
    {"Notes", "Profile remeasured"}, expected = 1);
```

**Rows are addressed by what is in them, never by where they are.** A sheet row number is
true only until somebody sorts the tab, deletes a filtered row, or inserts above it, and
none of those leave a trace this code could notice. So `updateRows` re-reads the tab,
resolves the criteria against what is there now, reads the cells once more as entered, writes
only if nothing changed in between, and then reads back and checks what each row holds and that
the columns have not moved.

That last step is there because the Sheets API has no conditional write: between resolving a
row and writing to it there is a window nothing can close. It cannot be prevented, but it can
be *noticed*, which is the difference between a problem someone can go and fix and one nobody
knows about. A row that moves inside that window raises `SectionTracker:WriteMisplaced`: the
cells written over are put back once, checked by row identity, and any that could not be are
named. Only values are put back, not formatting, links or formulas.
`SectionTracker:WriteUnconfirmed` means the write was sent but could not be confirmed.

Several other things stop a write rather than guessing:

- criteria that match nothing, or a different number of rows than `expected`;
- a `Row UID` whose row has since been deleted, or that two rows now share (which is what
  copying a row does);
- a matched row that has no `Row UID` yet;
- a row that now belongs to another `Image Filename`;
- the rows or cells to be written changing between the two reads
  (`SectionTracker:ChangedBeforeWrite`);
- a write started while another is still going (`SectionTracker:Busy`);
- a value that is a number (pass text);
- writing to `Row UID` or `Last Updated` by hand, or to a column the tab does not have.

### Notes

- Reading needs Viewer on the sheet; writing needs Editor. The scope requested is
  `auth/spreadsheets`, and the account can only reach spreadsheets explicitly shared with it.
- Tokens last an hour and are cached in memory, so a sitting costs one token request rather
  than one per read.
- Every cell arrives as text, which is what the CSV path gave most columns anyway; the
  columns read as numbers are converted where they are used.
- The header row is searched for rather than assumed to be row 1, so the blank and title rows
  above it are fine, exactly as they were in the exported CSV.
- Signing the service account assertion uses `java.security`, so MATLAB must have its JVM
  (it does unless started with `-nojvm`, which the GUI needs anyway).

## Contents

| File | Role |
|---|---|
| `launch_histology_browser.m` | Entry point; constructs the browser. |
| `@HistologyImageBrowser/` | The GUI class — catalog, filters, image tiles, profile plot, ROI editor. |
| `fetch_published_tracker.m` | Download the section tracker from a published Google Sheet as a CSV. |
| `@SectionTracker/` | The section tracker as held in a Google Sheet: read it, address rows by content, write back. |
| `+gsheet/` | Sheets API v4 transport — service account auth, values read/write, A1 notation. |
| `combine_values_csv.m` | Ingests every `*values.csv` under a root into one structured dataset, with per-file diagnostics. A profile with no tracker row is kept with blank tracker columns; a second copy of a profile is combined once. When the preferred copy is empty or cannot be read, the next is combined. |
| `build_histology_image_catalog.m` | One row per section: all renditions, every ROI paired with its profile, and joined tracker metadata. |
| `parse_histology_filename.m` | Non-raising filename parser, used by the catalog and by `combine_values_csv`. |
| `match_tracker_row.m` | Finds the tracker row for an image: exact, prefix, ambiguous or none. |
| `rank_sidecar_copies.m` | Ranks copies of one image, line or profile; the catalog and `combine_values_csv` both use it. |
| `tracker_image_stem.m` | Reduces a tracker's Image Filename entry to the stem it is matched on, whatever its extension. |
| `histology_roi_key.m` | Reduce a sidecar's filename label to the ROI key its section files it under. |
| `read_imagej_roi.m` / `write_imagej_roi.m` | Decode and encode ImageJ's binary `.roi` format. |
| `detect_brain_surface.m` | Find where a line profile steps out of background into tissue. |
| `image_background.m` | The slide level of an image, read off its darkest regions, for `detect_brain_surface`. |
| `batch_detect_brain_surface.m` | Run surface detection over every line ROI under a folder and write the sidecars. |
| `read_surface_mark.m` / `write_surface_mark.m` / `surface_mark_path.m` | The brain surface sidecar beside a `.roi`. |
| `measure_line_profile.m` | Measure a banded line profile from an image, matching the Fiji macro. |
| `crop_roi_image.m` | Crop an image to a line ROI's band and save it as `<name>_roiCropped`, optionally turned so the surface is at the top. |
| `write_values_csv.m` | Write a measured profile back out in the macro's `*values.csv` format. |
| `write_roi_set.m` | Write one ROI's `.roi`, values and surface files as a unit, with backups. |
| `replace_roi_files.m` | Replace or remove an ROI's files as a unit, with backups. |
| `replace_export_files.m` | Put the files of one export in their places as a set, or leave the earlier ones. |
| `read_file_bytes.m` | Read a file's exact bytes. |
| `profiles_long_table.m` | Take the exported table apart into the flat tables of the CSV export. |
| `histology_code_version.m` | The version of the code, for provenance records. |
| `imagej_pixel_size.m` | Recover spatial calibration from a TIFF's ImageJ header. Metric units become µm; a bare 72, 96, 150 or 300 dpi tag counts as uncalibrated. |
| `addpath_nogit.m` | Add a folder tree to the MATLAB path, skipping `.git`. |
| `tests/test_histology_browser.m` | Smoke test; see below. |
| `tests/make_test_dataset.m` | Writes the synthetic dataset the smoke test runs against. |
| `tests/test_section_tracker.m` | Checks for the sheet tracker, against an in-memory sheet. |
| `tests/fake_section_tracker.m` | The in-memory sheet the tracker tests drive the tracker against. |

## Requirements

**Base MATLAB** covers the entire UI and the ingest path — App Designer components,
`imread`/`imfinfo`, `readtable`/`writetable`, `getpref`/`setpref`.

**Image Processing Toolbox** is needed for the ROI workflow:

| Used for | Function | Site |
|---|---|---|
| Dragging the line ROI | `images.roi.Line` | `@HistologyImageBrowser/attachRoiEditor.m` |
| Drawing a new line ROI | `drawline` | `@HistologyImageBrowser/onDrawRoi.m` |
| Dragging the brain surface mark | `images.roi.Point` | `@HistologyImageBrowser/attachSurfaceEditor.m` |
| Clicking the brain surface onto the line | `drawpoint` | `@HistologyImageBrowser/onMarkSurface.m` |
| Downsampling for display | `imresize` | `@HistologyImageBrowser/loadDisplayImage.m` |

All five are guarded by `exist` checks, so without the toolbox the browser still opens,
catalogs, displays, and plots — only ROI drawing/editing, placing a brain surface, and
display downsampling are lost. `detect_brain_surface` and `image_background` are base
MATLAB and need none of it — the percentile is taken by sorting rather than from `prctile`
— so a surface can be found from a profile on a machine with no toolbox at all.

**Bio-Formats** (`bfmatlab`) is optional and needed only to display raw `.czi`; every other
rendition reads through `imread`. It does not have to be on the MATLAB path — when it is not,
the browser looks for a `bfmatlab` folder inside this toolbox, beside it, beside the
`histology_analysis` checkout that holds it, in `userpath`, and at `BFMATLAB_PATH`, and adds
the first one it finds. Only when none of those exist does a
`.czi` tile refuse to draw, and it then says so on the tile. Reads go through `bfGetReader`
and pull the single requested channel rather than the whole file.

## Tests

```matlab
test_histology_browser()                       % generates a dataset and checks everything
test_histology_browser("D:/GM6001_HISTOLOGY/") % checks the same things against real data
test_section_tracker()                         % the Google Sheets tracker
run_histology_tests()                          % every suite in the repository (tools/)
```

The repository's own `tests/` folder holds the `matlab.unittest` classes, among them
`SectionTrackerTest.m` and the browser's `Browser*Test.m`. GitHub runs all the suites on Windows
and Linux for every pull request and push to `main`; on Windows, `tools\Run-Tests.ps1` runs them
locally on a hidden desktop.

`test_histology_browser` checks the filename parser, ROI keying, how a section's ROI sidecars
are paired into ROIs, the ROI encode/decode round trip, profile measurement, the values-CSV
round trip, and the brain surface detector and its sidecar against synthetic inputs, then
builds a catalog and drives a live browser through filtering, selection, ROI naming, the ROI
add / edit / save / revert cycle, and marking a brain surface. The surface detector is
checked against a profile built with its edge at a known sample, drawn both ways round, and
against the traces it has to refuse — a line entirely inside tissue, one that only slopes,
and a flat one.

With no argument the catalog and GUI checks run against a dataset `make_test_dataset` writes
to a temp folder and the test deletes afterwards, so the whole suite runs on a machine that
has no histology data on it. Given a real root folder it runs those same checks against that
instead of generating anything. Either way the browser's saved preferences are snapshotted,
emptied for the run and put back, because driving the GUI writes them; a filename pattern you
have saved is not in force during the run.

The generated dataset is a miniature of what the Fiji workflow leaves on disk — two subjects,
both hemispheres, two stains over a range of atlas plates, multi-page calibrated projections
with their `.roi` and `*values.csv` sidecars, a section tracker CSV, and a few deliberately
unfinished sections. It is deterministic and about 220 KB.

`test_section_tracker` needs no credentials, no key file, and no network: the tracker is
driven against an in-memory sheet, which is what makes the checks that matter testable at
all. What happens to a write when somebody reorders the tab underneath it is not something to
go and try against the real tracker. The two pieces that cannot be reached that way — the
RSA-SHA256 assertion and the shapes a values reply decodes to — are checked against a
throwaway key generated for the purpose and against real `jsondecode` output.

## Menus

`Dataset` picks the root folder, the filename pattern and the tracker — a CSV export, the
published Google Sheet, or the sheet itself under **Google Sheet Tracker** — loads them, marks the
selection measured, and exports the selection or every section to the workspace or to CSV files.
When more than one tracker is set, the sheet is preferred over the published copy, and the
published copy over the CSV.
`View` collapses the data column and the display row, separately or together, to give the
image tiles the window.

**Ctrl+M** writes the measured flag for the selected sections back to the tracker's
sheet — see [Reviewing sections](#reviewing-sections). It needs the Sheets API route; the
CSV and the published sheet are both read-only.

`Display` mirrors every control in the Display panel, so collapsing the display row costs
reach rather than capability. The panel keeps the state; each menu item writes to the control
it mirrors and then runs that control's own callback, so a menu choice and a click go down
the same path, and `syncDisplayMenu` pushes the panel's state back the other way. Dropdowns
become checked submenus, checkboxes become checked items, and the numeric settings (contrast
percentiles, max tiles, profile size, ROI band width) become items that prompt for a value
and show it in their own label. **Adjust Contrast...** opens the window described under
[Adjusting the contrast](#adjusting-the-contrast). **ROI Editing** also holds **Save and Next**,
**Undo Last Save** and **Remove ROI...**. Anything that already has a keyboard
shortcut routes through `runShortcut`, so menu, key, and button converge on one
implementation.

`Help` holds the keyboard shortcut list, the Lab Database window, three help entries about the
lab database (**Lab Database Help**, **Help: the lamp** and **Help: the Database window**), a
link that opens the
[Gerbil Atlas Explorer](https://dstolz.github.io/GerbilAtlasExplorer/gerbil_atlas_explorer.html)
in the default browser, and the two issue items. **Report a Bug** and **Request a Feature**
open a prefilled issue on the `histology_analysis` tracker; nothing is submitted from MATLAB, the
browser lands on GitHub's new-issue form with the title and body already written and the
button still to press.

A bug report carries the things nobody types from memory: the checked-out commit (flagged
when the working tree has uncommitted changes), the MATLAB release, whether the Image
Processing Toolbox is installed, the monitor layout and window size, what is loaded, the
saved preferences, and the recent status bar messages. Because that describes the machine
and the folders being worked in, and the tracker is public, the body is shown for review and
left editable before the browser opens, preferences whose names read as secrets, and every link
to the section tracker, are withheld,
and a copy goes on the clipboard for the cases where the report is too long to travel in a
URL.

## Editing a line ROI

**Edit ROI** puts a draggable line on the tile; **Draw Line** replaces it by dragging a new
one at the width in the Width field. Changes to an ROI already on disk wait for **Save ROI**,
which rewrites the `.roi` sidecar, remeasures the `*values.csv` beside it from the full
resolution page, and writes or removes the brain surface mark.

A **new** line is saved as soon as it is placed: **Add ROI**, **Edit ROI** on a section with
no ROI yet, and **Draw Line** on an ROI still being added all create its `.roi`,
`*values.csv` and surface mark on the spot, without a prompt. Dragging it afterwards is an
ordinary unsaved edit.

**Save ROI** changes the `.roi`, the values file and the surface mark together or not at all, and
copies the versions it replaces to `.roi_backup` beside them. With nothing changed it writes
nothing, and when only the surface mark changed it writes only the mark. An ROI is measured on the
image its files are named for. It asks first when the files changed on disk since the edit opened,
when the ROI's own line could not be read, when a new ROI is on a section with no projection, or
when the image the ROI's files are named for is missing. In that last case it measures the image
it names, writes files named for that image, and moves the old ones to `.roi_backup`; **Undo Last
Save** does not cover this. Nothing is saved while the mouse holds the line or its mark.
**Save and Next** (`Ctrl+Shift+S`) saves and opens the same ROI on the next row, without ever making
a new line.
**Undo Last Save** puts back the files as they were before the last save since the data was loaded,
and refuses if they have changed since. **Remove ROI...** moves an ROI's files to `.roi_backup`;
nothing is deleted. The Width field shows the ROI being edited; with no edit open it is the width
for new lines, which is the only one remembered.

**Revert** goes back to the file. The stroke and the badge on the tile say where the line
stands against its file — read from disk, edited but unsaved, or just written — so an unsaved
edit is visible without the control panel in view. Leaving a section with unsaved changes,
filtering it out, loading again or closing the window asks first: Save, Discard, or Cancel to go
on editing. The window title starts with `*` meanwhile.

An edit belongs to one section, because a drag happens on one tile, but it does not require
that only one section be *selected*. With several on screen, **click the tile you want** and
the ROI controls follow it — **Edit ROI**, **Draw Line** and **Open Containing Folder** all
act on that section. Right-clicking a tile does the same before running the item picked from
its menu, so **Edit ROI** on the ninth tile of a grid edits the ninth section. Neither gesture
touches the selection: every section stays on screen, which is the whole point of having
selected a run of them.

The click is answered by whatever the pointer is over — the picture, the sampling band, the
line, the label — so it works wherever you aim on the tile.

The targeted tile says so before any button is pressed: it is framed more heavily than the
others and its label is filled in with the tile's own color and reads **(ROI target)**. The
ROI hint under the buttons names the same section in words and says a tile can be clicked to
move it, and the status bar names it again once the line lands there. With nothing clicked
the first drawn tile takes it, and a target whose section leaves the view falls back to the
first drawn tile rather than pointing at something off screen.

Clicking a tile while another section is being edited closes that edit first, with the usual
prompt if it has unsaved changes; it does not open a new edit by itself, so choosing which
tile is next and starting to drag it stay separate acts.

The geometry lives in the browser rather than in the graphics object, so an edit survives its
tile scrolling past the Max tiles cap: the draggable handle goes away, the status bar says so,
and **Save ROI** still writes.

## Marking the brain surface

A cortical profile is only comparable to another one if both are read from the same
depth, and the depth that means anything is depth below the pial surface — not distance
from wherever the line happened to be started. **Detect**, **Mark Surface** and **Clear**,
on the row under the ROI edit buttons, put that point on the line and take it off again.

### What is stored

One number: how far along the line, in pixels from its start point, the surface sits.
Distance from the start rather than a fraction of the length, because dragging the deep
end of a line should leave the surface where it was.

It goes in a small JSON file named after the `.roi` it belongs to —
`…_proj_roi.roi` gets `…_proj_roi_surface.json` — carrying the offset, the endpoints of
the line it was marked against, and whether it was detected or placed by hand. Beside the
ROI rather than inside it, because Fiji's format has no field for a point along a line and
inventing one would produce files the line-measure macro could no longer open. The catalog
scan looks for images, `.roi` and `*values.csv`, so the sidecar is invisible to it and
cannot turn up as a stray section.

Clearing a mark deletes that file rather than writing an empty one, so a section either
has a surface beside its ROI or does not, and nothing downstream has to tell an absent
sidecar from a blank one. It is written or removed on **Save ROI**, or as a new line is placed.
Moving the line's start keeps the mark on its image point; a mark that falls off the line is
cleared. A sidecar that cannot be read, or that belongs to an earlier line, is not shown and is
left on disk.

### Finding it automatically

A line drawn across a section starts on the slide, climbs sharply where the band reaches
the pia — often to a bright rim that dips again just inside — and then rises slowly
through the layers to the bright ones in the middle. The surface is the sharp climb, and
`detect_brain_surface` finds it by measuring the trace against two levels:

- **Background** is the slide, read off the image rather than the trace. `image_background`
  averages the page in 16-pixel blocks and takes the median of the darkest 2% of them.
  Blocks rather than pixels, because the darkest single pixels of a noisy slide are its low
  tail, well under the level a band-averaged profile sits at. On a background-subtracted
  projection it is 0.
- **Tissue** is the bright end of the trace, its 99th percentile.

The trace is walked in from whichever end comes down to background until it rises 5% of
the way from one to the other and stays there for 2% of its length — which is what keeps
a speck of debris on the slide from taking the mark. The mark goes **halfway up that
climb**, halfway to the top of the rim within 3% of the line past it, interpolated between
the two samples that straddle the level.

That replaced an Otsu split of the trace, which put the mark on the slow rise instead:
layer 1 is dim, the split fell between it and the bright layers, and the mark landed
about 200 px inside the brain. Against 20 hand-placed marks the half-way point is a median
9 px (≈15 µm) from where they were put, and never more than about 40 px, the worst being
lines whose wide band meets a curved surface obliquely and climbs slowly.

Measured against the slide, a line lying entirely inside tissue never comes down to
background at either end, and is refused. A climb also has to be steep to be believed: at
its steepest it must be on course to cover the whole background-to-tissue range within half
the profile, so a trace that only slopes is refused too. When no image is at hand the
background is taken from the darkest samples of the trace, which is right for a line
started off the section; the steepness test is then what refuses one that was not. A
climb within about three noise sigmas is marked but reported as low confidence, because a
weak step is still the best estimate the trace supports and the marker is there to be
dragged.

This runs on its own **when a line is created** — drawn with **Draw Line**, or placed
across the middle of a section that never had one — and on demand from **Detect**. It does
not run when an edit opens on an ROI that already has a file behind it: a guess made there
would turn a section nobody has touched into one with unsaved changes.

To detect the surface on every existing ROI at once, `batch_detect_brain_surface(root)`
measures and detects each one exactly as **Detect** does and writes its sidecar. By
default it fills in missing marks and replaces earlier automatic ones, but keeps marks
placed by hand (`Overwrite = "all"` replaces those too, `"none"` only fills gaps);
`DryRun = true` writes no mark, only the results table. `ProgressFcn` is called before each ROI;
an error in it stops the batch, and the marks written by then stay. It prints progress per ROI and
returns, and writes to a CSV, where each surface sits measured from the line's top point. A mark made on
an earlier line is not used. The table flags it (`PreviousIsStale`), and one placed by hand is
left for you unless `Overwrite = "all"`.

### Correcting it

The mark is a draggable handle on the line, so a detection that landed a little off is a
drag rather than a dialog; the handle slides along the line whatever the mouse does,
because a point off the line has no depth along the profile. **Mark Surface** takes one
from a click for a line that has no mark at all, and projects it onto the line the same
way. **Clear** takes it off, which is the right answer for a section whose edge cannot be
told from its background — an unmarked trace is visibly unaligned on the plot, where a
wrong mark would quietly move a section somewhere it never was.

The tile ticks the band across at the mark, on every tile rather than only the one being
edited, and labels it `surface (auto)` while it is still the detector's answer — so a grid
of sections says at a glance which of them have been checked over. **Brain surface**
(`Ctrl+4`) switches the ticks and the rules on the profile plot on and off together.

### Using it

**Distance → From brain surface** on the profile plot shifts each trace so its own mark
sits at zero, which is what lines two sections up by cortical depth. A trace with no mark
falls back to its own line start — the axis it already had — and the plot says how many
did, so an unmarked section reads as unaligned rather than as aligned at a surface nobody
found.

**Export to Workspace** carries the mark out beside the geometry, as `SurfaceOffset` along
the line, `SurfaceDistance` on the profile's own distance axis, the `SurfaceX`/`SurfaceY` it
lands on, and `SurfaceSource` saying whether it was
detected or placed by hand. `SurfaceNote` says why a mark that is there was not used. That is what an alignment done at the command line works from.
`ecm_prepare_analysis_data` aligns each profile on that mark by default and falls back to
detecting the surface only for sections with none (`surfaceMarks = "prefer"`); `"only"` skips
detection entirely, and `"ignore"` restores detection for every section. Its `A.peaks` and
`A.diagnostics` record in `SurfaceMethod` how each surface was placed.

## Every channel under a line

The `*values.csv` files hold channel 1, because that is what the Fiji macro profiles and what the
ECM analysis reads. `readChannelProfiles` takes channel 1 from there and measures every other page
of the projection under the same line with `measure_line_profile`, putting them on channel 1's
distance axis. An ROI of another rendition beside a projection has channel 1 only. Nothing is
written to disk. The measurements are kept per image and line, and the
pages of the last section read are kept too, so a redraw reads nothing and a dragged line rereads
nothing.

**Channels** on the Profiles row chooses between channel 1, every channel on one plot, and an axes
per channel. Color stands for the section wherever there are several to match to their tiles. With
one section on a shared plot it stands for the channel instead, in the color the merge gives it;
with several, the stroke is the channel and markers tell a section's ROIs apart. `style_traces` in
`renderProfilePlot` is the one place that decides this. The workspace export carries the same
profiles in `ChannelProfiles`, with `ChannelNote` saying why other channels are missing or in
doubt, and **Export Profiles to File...** writes them to CSV files.

## Normalizing the profile plot

The Profiles row of the Display panel rescales the profile plot without touching the data
behind it. **Normalize** puts the intensity axis through one of

| Choice | What each sample becomes |
|---|---|
| Raw intensity | the measured value, unchanged |
| Baseline subtracted | `y - min`, which moves the trace without stretching it |
| Min-max (0-1) | `(y - min) / (max - min)` |
| Percent of max | `100 * y / max` |
| Fold of mean | `y / mean` |
| Z-score | `(y - mean) / sd` |

and **over** decides where the `min`, `max`, `mean` and `sd` in that column come from. *Each
trace* takes them from the trace being scaled, which puts sections of very different
brightness on one scale and, in doing so, throws away how they differed. *All traces* takes
one set from every sample of the same stain (the channel number where the stain is not known),
which keeps that difference — the honest choice when
the sections are meant to be compared to each other rather than each read for its own shape.
The control greys out with the intensity axis left raw, because there is then nothing for it
to be measured over.

**Distance** rescales the other axis, independently: *From line start* subtracts each line's
own first sample, *Percent of line* runs every line from 0 to 100 whatever its length,
which is what lines two profiles up by relative depth rather than by microns, and *From
brain surface* puts each trace's own surface mark at zero — see **Marking the brain
surface**. All three are per trace whatever **over** says, because a line's own start, its
own length, and its own surface are the only things they can mean.

Every one of these changes the picture and none of them changes the data. The rescaling
happens in `normalizeProfiles` on the copy `renderProfilePlot` is about to draw, so the
`*values.csv` files, a remeasured ROI, the CSV files and the table **Export to Workspace** hands out all
stay in the units they were measured in. The axis labels follow the choice, so a plot that is
no longer in intensity units says so. Degenerate traces are left alone rather than divided by
zero: a flat trace under **Min-max** lands on zero — true, and visible — instead of becoming
a column of `NaN` that would draw as nothing and read as a missing file.

The normalizations also redraw only the profile plot. They rescale numbers on the way to one
axes and have nothing to say about a pixel in a tile, so `onProfileOptionChanged` goes
straight to `renderProfilePlot` rather than through the render-key comparison described under
**Redrawing only what changed**.

## Adjusting the contrast

The two fields on the Display panel set each tile's black and white points as percentiles of
its own pixels, so a dim section and a bright one both fill the screen. They act on the channel
shown, side by side on the one last clicked, or on every channel of a merge, and the label before
them says which. **Contrast...** beside
them opens a window for what those two numbers cannot do. **Display > Adjust Contrast...**, a
tile's right-click menu and `Ctrl+Shift+C` open it too; that is the key Fiji uses for its
Brightness/Contrast window.

- **Channel** is what every control below it is for: one channel, leaving the others as they are
  drawn, or all of them. Side by side, clicking a channel chooses it here, and choosing it here is
  the same as clicking it.
- **Black** and **White** fix a range, in image units, the same in every tile, so sections can be
  compared by eye. The first move starts from the range the marked tile is showing.
- **Gamma** bends the curve between black and white, `out = in ^ gamma` as in `imadjust` and
  ImageJ. Below 1 lifts faint staining, above 1 sinks it.
- **Measured on** says where the percentiles are taken. `Each tile` takes them from that tile
  alone. `All tiles together` pools every tile on screen, which keeps the order of brightness
  across sections and still ignores the outliers a fixed range has to be set around.
- **RGB images** says how a composite is stretched. `Keep color balance` stretches the three
  colors together, by percentiles of the brightest color at each pixel, so the balance the
  file was exported with stays. `Stretch each color` uses each color's own percentiles, which
  brings up a stain that was exported dim.

The window is a `uifigure` with `WindowStyle = "alwaysontop"`, and it is not modal: the browser
keeps working underneath it, and it closes with the browser. Its histogram is of the marked
tile, so clicking another tile shows that tile's. The counts are on a log scale, because a
section is mostly slide. The black and white points that tile is drawn with are drawn over
them, and so is the transfer curve, dashed. Each channel's counts are in the color it goes by (see
**A colormap for each channel**), and the strip under the axis holds the color every intensity of
the chosen channel is drawn in, through its colormap. While a slider is being dragged, the tiles are
restretched at most every `LiveContrastInterval` seconds; the setting is saved when the slider
is let go.

Composites used to ignore the percentiles: an RGB file was scaled by its peak and drawn as it
was, so the contrast fields did nothing on the `Composite` rendition. Every rendition now goes
through the same two static functions, `contrastLimits` (where the points are) and
`applyContrast` (the stretch and the gamma). The tiles, **Open in Figure** and the histogram
all take their pixels from `tilePixels`, and **Export View** exports the figure
`buildViewFigure` composes from them and the profile plot (or the one half shown), so what is
shown and what is exported cannot drift apart.

Contrast and gamma are display settings. The profiles, the `*values.csv` files and every
measurement read the original pixels.

### Each channel has its own

`ContrastMode`, `ContrastPercentiles`, `ContrastScope` and `DisplayGamma` are for all channels.
`ContrastChannels` holds what single channels do differently: a struct whose field names are channel
keys, each with any of `Mode`, `Percentiles`, `Scope` and `Gamma`. `channelSettings` lays a
channel's own over the ones for all, and everything that stretches a page or describes the stretch
goes through it. `setContrast(..., Channel = "ch2")` writes one channel's, and with `"all"` (the
default) it writes the ones for all channels and drops that setting from each channel's own. These
settings used to be global, so a change made with channel 2 chosen moved channel 1 as well. The
colors of a composite share one set, under `rgb`; only their ranges are kept color by color.

A fixed range belongs to one channel. `ContrastRanges` is a struct whose field names are channel
keys (`channelKeys`): `ch1`, `ch2` and so on for the pages of a stack, `rgb` for a composite
kept in balance, and `red`, `green` and `blue` for one stretched color by color. The channels
of one section are different stains of unrelated brightness, so one range for all of them left
the dimmer one black. A composite has keys of its own, apart from the stack's, because an 8-bit
RGB file and a 16-bit page are not in the same units, and a range set on one would draw the
other black or white.

`fixedLimits` gives a page the ranges its channels have, and `contrastLimits` measures the
percentiles only for the channels that have none. That keeps a slider drag under a fixed range
from sorting every tile's pixels on every frame. `pageContrastLimits` lays the fixed ranges over
the pooled percentiles in the same way under `All tiles together`.

`tileChannels` lists a tile's channels with their keys, names and colors. The window's
**Channel** list, the histogram's series, and "all channels" in `setContrast` all come from
it. A channel switched to a fixed range with none of its own starts at the points the marked tile
draws it with; the other channels stay on their percentiles, in every tile.
Switching a composite between `Keep color balance` and `Stretch each color` under a fixed range
carries the range across. Each color takes the `rgb` range, which draws the same picture. Going
back, `rgb` takes the span from the lowest black to the highest white, which keeps every color's
range inside it.

### Remembered for each stain

`rememberStainContrast` and `applyStainContrast` follow the rule the colormaps have always had.
When the selection is all one stain, each contrast change is recorded for that stain, and
selecting that stain again brings it back before the tiles are drawn. A stain with nothing
recorded keeps the contrast on screen. A selection of several stains is no stain's, so it
records nothing and restores nothing. The settings are kept as the JSON `encodeContrast`
writes, in `ContrastStains` and `ContrastStainSettings`, and saved as two string arrays. The
contrast in force is saved as one more such line, under `Contrast`. All of them come back through
`decodeContrast`, which checks every value on its own, so a stale value is replaced and the rest
are kept. A stain whose saved line cannot be read at all is dropped.

## Keyboard shortcuts

uifigure menus ignore the `Accelerator` property, so every shortcut is bound on the figure
itself. `@HistologyImageBrowser/keyBindings.m` is the single table naming the keys; the menu
labels, the button tooltips, and the **Help > Keyboard Shortcuts** dialog (`F1`) are all
rendered from it, so a shortcut cannot be advertised in one place and bound in another.

| Keys | Action |
|---|---|
| `Ctrl+Down` / `Ctrl+Right` | Next section |
| `Ctrl+Up` / `Ctrl+Left` | Previous section |
| `Ctrl+Home` / `Ctrl+End` | First / last section |
| `Ctrl+A` | Select every section passing the filters |
| `Ctrl+F` | Jump to the search box |
| `Ctrl+Shift+R` | Clear every filter |
| `Ctrl+L` | Load the dataset |
| `Ctrl+Shift+E` | Export the selected sections to the workspace |
| `Ctrl+Shift+X` | Export the selected sections' profiles to CSV files |
| `Ctrl+M` | Mark the selected sections measured, or clear them if all are |
| `Ctrl+N` | Add another ROI to this section |
| `Ctrl+Shift+N` | Move to this section's next ROI |
| `Ctrl+E` | Start or finish editing the chosen ROI of the marked section |
| `Ctrl+D` | Draw a new line over the marked section |
| `Ctrl+S` | Save the ROI and remeasure its profile |
| `Ctrl+Z` | Discard unsaved ROI changes |
| `Ctrl+B` | Find the brain surface in the profile and mark it |
| `Ctrl+Shift+B` | Click on the image to mark the brain surface |
| `Esc` | Leave ROI editing; while a line or point is being placed, cancel the placement only |
| `Ctrl+Shift+S` | Save the ROI and edit the same one on the next section |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+3` / `Ctrl+4` | Line ROI / sampling band / intensity shading / brain surface marks on or off |
| `Ctrl+K` / `Ctrl+Shift+K` | Next / previous channel, at the same zoom |
| `Ctrl+J` | Put the channels side by side, or go back to one |
| `Ctrl+Shift+C` | Open the contrast and gamma window |
| `Ctrl+Shift+L` / `Ctrl+Shift+P` | Hide or show the data column / the display row |
| `Ctrl+H` | Hide or show both together |
| `Ctrl+O` | Redraw the view in a normal figure |
| `Ctrl+Shift+O` | Open the marked section's image and ROIs in Fiji |
| `Ctrl+P` | Export the view to an image file, named after the subject, section and channel shown |
| `Ctrl+Shift+F` | Open the folder holding the marked section's image |
| `F1` | Show the shortcut list |
| `Ctrl+Shift+D` | Open the Database window of the lab database |

While a dataset is loading only `Esc` does anything, and while a line or a point is being placed
no shortcut runs. While you drag a line or its surface mark, no shortcut works; the save keys say
to release the mouse first.

Apart from `Esc` and `F1`, every shortcut carries a modifier. Bare letters are not bound: a uifigure hands key presses
to `WindowKeyPressFcn` whether or not an edit field has the caret, so typing into the search
box would have fired them. The few chords that also mean something inside a text field —
`Ctrl+A`, `Ctrl+Z`, `Ctrl+Home`, `Ctrl+End`, `Ctrl+Left`, `Ctrl+Right` — stand aside when a
field was the last thing clicked.

Shortcuts run the same callbacks the buttons and menus do, so the guards those already carry
(nothing selected, nothing loaded, no Image Processing Toolbox) report through the status bar
exactly as they do for a click, and `Ctrl+S` / `Ctrl+Z` stay behind the same `Enable` state
the Save and Revert buttons show.

## Preferences

Window and display settings persist under the MATLAB preference group
`HistologyImageBrowser`. That is a name rather than a path, so settings saved before this
code moved out of `helper_fnc` carry over unchanged. The published sheet URL is saved
there too, and restored without being fetched — opening the browser should not wait on the
network to find out something the next load will report anyway.

A saved folder, tracker CSV or key file that cannot be reached is kept, and named on the status
bar when the browser opens.

The sheet settings persist there too: the spreadsheet, the tab, and the *path* to the key
file. The key file is named rather than read, so nothing secret is written to the preference
store.

The window reopens at the size and position it was closed at, and reopens maximized if it
was closed maximized. A saved position that no longer lands on an attached monitor is
dropped, so unplugging a second display cannot strand the window off screen.

## Naming conventions other than the built-in one

The convention under **What it expects on disk** is one lab's. **Dataset > Filename Pattern**
describes a different one,
and the table under the editor shows what the pattern pulls out of the filenames in the
loaded dataset, redrawn on every keystroke, so a pattern that matches nothing is obvious
while it is being written rather than after a load. With nothing loaded the preview falls
back to worked examples, two of them in other conventions.

A scheme can be written either way:

- **a regular expression** whose named tokens become the parsed fields —
  `^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?:[^_]+)_(?<Stain>[^_]+)$` — where an unnamed
  `(?:...)` group is how a field is parsed past and ignored;
- **a token list**, a delimiter plus the field names in order, with `-` marking a field to
  ignore. It compiles into a pattern of exactly the form above, which is then what is
  stored, so nothing downstream has to know which of the two it was written in.

Tokens named `SubjectID`, `SampleID`, `SectionID`, `Hemisphere`, `Stain`, `ZPlane`,
`DateCode`, `ImageNumber`, `Protocol` or `Series` become catalog columns; any other token is
parsed and shown in the preview but is not cataloged, because the filters, the sort order,
and the results table all name the columns they work on.

The `_proj`, `_mid`, `_composite`, `_roi` and `_values` suffixes are stripped before the
pattern runs and are not customizable. They are written by `fiji/MACRO_Batch_LineMeasure.ijm`
rather than by whoever named the acquisition, and rendition discovery, the ROI sidecar
lookup, and the ROI labels read off values filenames all depend on exactly those strings.

The pattern persists with the other preferences and is re-validated on the way back in. One
that no longer works gives way to the built-in convention rather than failing on the next load;
it is named on the status bar and stays saved until you set or clear the pattern.
**Restore Default**, then **Apply**, clears it. With no pattern set — the state
a fresh install is in — `parse_histology_filename` runs the built-in convention exactly as it
always did; `parse_histology_filename(name, pattern = ...)` and
`build_histology_image_catalog(root, filenamePattern = ...)` and
`combine_values_csv(root, filenamePattern = ...)` take one from a script.

## Reading a tile

Each tile is framed, labelled and has its ROI stroked in one color, and the profile plot
reuses it for that section's trace, so a picture can be matched to its curve without counting
positions. Those colors come from `HistologyImageBrowser.tileColors`, which takes MATLAB's
`lines` and `turbo` maps and lifts the dark end of them: both open on a near-black color, and
sections are usually near-black fluorescence, so a navy frame or a navy ROI line on one is
not a line anyone can see. Only brightness and saturation move — hue is what identifies the
tile, so the set stays as separable as it was.

The label sits inside the axes box, along the top left, on an opaque plate. A MATLAB title
sits outside the box and takes a strip of the window with it, which on a grid of a dozen
sections is a strip taken a dozen times out of the pictures. The plate is what keeps the
label readable either way round: over a dark section it disappears and only the color reads,
and over a bright brightfield one it is what the color reads against. The ROI state badge
sits in the opposite corner so the two share the top edge without ever colliding.

## The scale bar

**Scale bar** on the Overlays row, on by default, draws a labelled bar at the bottom right of
every image. `placeScaleBar` picks the longest 1, 2 or 5 times a power of ten that fits a quarter
of the width in view, and runs again whenever the axes limits change, so the bar stays in its
corner and stays a round number through a zoom or a pan. **Export View** and **Open in Figure**
include it.

`tilePixelSize` settles the scale. It believes only a unit ImageJ wrote in the TIFF, not a bare
resolution tag, which most programs fill with a print density. A tile's axes are in the pixels of
the image the section is measured on, so an image of another size counts its own pixel size by how
many of its pixels go into one of those. An image with no unit, such as a composite PNG, takes the
measured image's scale, provided the two have the same shape. A `.czi` is asked through
Bio-Formats. With no scale from any of these there is no bar.

## Right-click on a plot

Every image tile and the profile plot carry a context menu, and it comes up from whatever
the pointer is over — the picture, the line ROI and its start marker, the sampling band, the
intensity shading, the band grid, the state badge, the tile title, or a profile trace — not
only from bare axes.

A tile's menu names the section it came up on at the top, then offers the rendition, the
channel (and **Next Channel**), the colormap, the panel background, **Adjust Contrast...**, the
overlay switches, **Edit ROI**, **Draw Line**, **Open Containing Folder**, **Open in Fiji**, **Open in
Figure** and **Export View**. The four per-tile items act on the tile that was actually
right-clicked rather than on the first selected row: they point the ROI controls at that
section — the same thing a plain left-click on the tile does — and then run the same action
the button and the keyboard shortcut run. **Adjust Contrast...** marks the clicked tile the
same way, so the window opens on that tile's histogram, except while an ROI is being edited:
then it leaves the mark where it is rather than raise the unsaved-ROI question.
The selection is left alone, so the other sections stay on screen; an earlier version narrowed
the selection to the clicked row instead, which blew that tile up to full screen in the act of
asking to edit it. The profile plot's menu carries where the plot sits, which channels it shows, and the three
normalizations that rescale its axes — the settings whose subject is that plot and nothing
else — plus the same two output items. It takes no left-click handler, because it draws every
selected section at once and no one section of it is "this one".

Nothing in these menus is a second implementation of anything. Each item writes the control
in the Display panel that it mirrors and then runs that control's own callback, or goes
through the shortcut table, so a right-click, a click on the panel, a pick from the
**Display** menu, and a key press are one code path — and the check marks follow the panel
because the items register with the same mirror list the Display menu uses.

## Redrawing only what changed

Switching an overlay on or off — **Line ROI**, **Sampling band**, **Shade ROI**,
**Band grid**, **Scale bar** — replaces just the graphics drawn over each image. The tiled layout, the
images, their contrast stretch, and the axes around them are all left standing, and an ROI
being dragged keeps the very handle the mouse is holding. On a nine-tile view a sampling
band toggle went from about 0.82 s to about 0.17 s that way, a little under five times
faster.

Editing an ROI takes the same cheap path. Opening a session, drawing a line, dragging one,
marking a brain surface on it, saving, reverting and closing all change the same three
things — the draggable handles, the overlay on the one tile the line belongs to, and the
profile plot beside it — and not one of them changes a pixel of any image, so
`refreshRoiEdit` updates that tile in place and the rest of the grid keeps the pictures it
already has. Dragging the surface mark is cheaper still: it moves a point along a line the
profile was already measured under, so nothing is remeasured at all, on every mouse move as
well as at the end of the drag. It falls back to a full redraw only when
there is no tile to update: the layout may not have been built yet, or the section may have
failed to read and be showing a placeholder, which has no image coordinates to put a line in.

A contrast change keeps the layout too. The percentiles, the fixed range, the gamma, the
scope and the RGB mode change what each picture's pixels map to, not which pictures there are
or where they sit, so `refreshTileImages` restretches each tile's `CData` in place and the
overlays are redrawn on top. That is what lets the Adjust Contrast sliders preview while they
are dragged. A change of channel takes the same path, and keeping the axes is what keeps the zoom
and the position while channels are compared. The render key is split in three for this:
`tileRenderKey` names the tiles, `channelRenderKey` adds the channel in them and
`contrastRenderKey` says how they are stretched, and when the first has not changed, the tiles
get new pixels. A tile whose pixels come back a different size, for example a file that was
rewritten meanwhile, or whose file lacks the new channel, sends the whole view back through
`renderSelection`, with the zoom kept.

Changes that alter which files are shown or the set of tiles — the rendition, putting the
channels side by side, the colormap, **Max tiles**, and the background — still rebuild the whole
layout. `zoomedViews` and `restoreViews` carry each section's zoom across when the size of its
tile's frame has not changed, which includes a rendition of another size but the same shape.

Side by side is the `split` choice of the Channel list. `tileLayout` makes a fixed grid for it and
`drawTiles` draws one tile per page, links each section's tiles with `linkaxes`, and stamps the
page on each, so `refreshTileImages` knows which page a tile is fixed to. `sectionTiles` returns
all of a section's tiles, and `tileAxes` the one that carries the ROI handles.

A section's channels meet with no gap between them. A picture keeps its shape, so in a tile wider
than it is it leaves a gap either side, whatever the layout's `TileSpacing`. `drawTiles` therefore
puts each section's channels in a layout of their own, and `fitChannelBlocks` gives that layout
just the width its pictures fill, out of the `BlockColumns` columns `tileLayout` makes for each
section. It runs again whenever the panel changes size. MATLAB also moves a picture's edges inward to
whole or half pixels, which can leave two channels a few pixels apart, so `drawTiles` puts a black
axes behind them: a sliver of it doesn't show, where the background would be a white line.

## A colormap for each channel

`Colormaps` holds one colormap name per page, and `setColormap(page, name)` is what every control
calls. The other pages are written down as they are drawn at that moment, so setting the first
never moves the rest. A page past the end of the list takes the first one's colormap, unless that is
a solid color, which is one channel's own; then it is gray. The names are saved joined by commas,
for the session under `Colormap` and for each stain in `ColormapChoices`. A single name, as older
sessions saved it, is read by the same rule.

A name is one of `ColormapNames`, the maps of many colors, or of `SolidNames`, which run from black
to the color in the same place in `SolidColors`. A color added to those two lists is offered
everywhere. A name may hold a space but no comma.

A channel has one color wherever channels are told apart by color, and `channelColors(pages)` is
where it comes from: the merge (`tilePixels`) and the fill of the channel's list take it as it is,
and the contrast window's histogram (`tileChannels`) and the profile traces (`style_traces`) take it
darkened for a white plot, from `channelPlotColors`. A solid colormap is its channel's color.
`assignColors` gives every other channel the one of `AutoColors` for its place, or, when another
channel was given that one, the first that none has. Before this, the merge, the histogram and the
traces had fixed colors, and a channel changed to magenta kept a green histogram.

`syncColormapControls` keeps the Colors row: a label and a list for each channel of the selection,
up to `MaxColorLists`, added the first time a selection needs them. The Colormap submenus are built by
`buildColormapMenu` for the channels its caller names. The Display menu's has all of them, and a
tile's has the one that tile shows, or on a merge each one it adds up. The lists and the menus
both offer `colormapChoices(page)`. In the merge that is the solid colors and an `auto` entry, since a
map of many colors would change nothing there.

Every display control shares one callback, so which of the three happened is settled
by comparing the settings in force against the ones the tiles on screen were drawn from,
rather than by trusting each control to route itself.
