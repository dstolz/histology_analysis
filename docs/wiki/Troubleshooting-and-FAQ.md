# Troubleshooting and FAQ

## Histology Browser

**`Unable to resolve the name HistologyImageBrowser` / the class isn't found, or `histdb` isn't
found.**
The browser needs two folders: the repository folder, and `histology_browser/` (the folder that
*contains* `@HistologyImageBrowser`, not the `@` folder itself). Or `cd` to the repository folder
and run `addpath_nogit(pwd)`.

**The window opens but nothing is listed.**
The browser doesn't load anything until you ask it to. Choose **Dataset > Root Folder**, then
**Dataset > Load Dataset** (Ctrl+L). Or pass the folder to `launch_histology_browser(root)`. If the
table is empty after a load, the status bar says why: nothing found under the folder, or filters
that hide everything (**Ctrl+Shift+R** clears them).

**A `.czi` tile says it can't be drawn.**
Showing raw `.czi` needs Bio-Formats (`bfmatlab`). Put it on the path, or place a `bfmatlab`
folder inside or next to the `histology_analysis` checkout, or set the `BFMATLAB_PATH` environment
variable. Every other rendition (`_proj`, `_mid`, `_composite`) is read with `imread` and doesn't
need it.

**Edit ROI, Draw Line, Detect and Mark Surface don't work.**
These need the Image Processing Toolbox (`images.roi.Line`, `drawline`, `images.roi.Point`,
`drawpoint`). Without it, the browser still catalogs, displays and plots. The status bar says
why an action was refused.

**Edit ROI or Draw Line says the image on screen is not the shape of the one the section is
measured on.**
Lines are drawn on the projection. Set **Image** to `Projection`.

**A line appeared that I did not mean to make.**
**Edit ROI** on a section with no ROI places a line and saves it at once. Choose **Display > ROI
Editing > Remove ROI...**.

**I saved something I did not mean to.**
**Display > ROI Editing > Undo Last Save** puts back the last save since the data was loaded.
Earlier versions are in the `.roi_backup` folder beside the files.

**Save ROI asks before writing.**
It asks when the files changed on disk since you opened the edit (Fiji, or another person), when the
ROI's own line could not be read, when the section has no projection, or when the ROI's files are
named for another rendition than the image measured. **Cancel** changes nothing.

**Add ROI says to select exactly one section.**
Adding an ROI works on one section at a time. Narrow the selection to that section.

**Saving a new ROI says the file already exists.**
A `.roi` or `*values.csv` with that name appeared after the data was loaded, for example from
Fiji. The browser won't overwrite it, and nothing was written. Load the data again to pick the
file up.

**Many sections show `unparsed name`.**
Their file names don't follow the built-in convention. They're still browsable, but they have no
subject, stain, and so on to filter by. Describe your convention under **Dataset > Filename
Pattern**; see [Use your own filename convention](Recipes#use-your-own-filename-convention).
A saved pattern that cannot be used is named, with the reason, in a warning when the
browser starts. It stays saved until you set or clear a pattern.

**Tracker columns (plate, notes) are blank for some sections.**
The tracker's `Image Filename` value must match the image's file name stem, or be the start of it
up to a `_`. Check for typos, for sections missing from the tracker, and for two rows that match
the same image (then neither is used). Add the **TrackerRow** column, or choose **Show > Pairing or
tracker notes**. The export's `InTracker` column shows which ones matched.

**A region's line or profile isn't listed, or the status bar mentions pairing notes.**
Add the **Pairing** column. It names files that were left out or could not be paired. See
[Several ROIs on one section](Data-Layout-and-File-Formats#several-rois-on-one-section).

**The status bar says values file(s) were left out of the combined data, or have no tracker row.**
A file with other columns than `distance_pixel_index,intensity`, or with no samples, or a second copy
of one profile, is not combined. When the preferred copy of a profile is empty or cannot be read,
the next copy is combined and the diagnostics say so. A file that no tracker row, or several rows,
match is combined with blank tracker columns. A custom **Filename Pattern** is used here too.

**Ctrl+M doesn't mark anything as measured.**
Writing back needs the **Sheets API** tracker. The CSV and published-sheet routes are read-only.
The status bar says which requirement is missing:

- a sheet;
- a key file;
- a selection;
- a tracker row of its own for the section (several matching rows are refused);
- `Row UID`s. To add them, run **Prepare Sheet for Writing...**, then load again.

If the key has only Viewer access, reading works and the write fails. Share the sheet with the
service account as **Editor**.

**The published-sheet link is refused.**
You probably pasted the sheet's normal `/edit` URL. Use the link from **File > Share > Publish to
web**, for the tracker tab, in CSV format. See
[Section Tracker](Section-Tracker#option-b-published-sheet-read-only-no-credentials).

**A tracker edit I just made isn't showing.**
Google caches the published copy for a few minutes. Reload the dataset a little later, or use the
Sheets API route, which is always current.

**`SectionTracker:WriteMisplaced` ("Change May Be In The Wrong Row").**
Someone sorted, inserted, deleted or moved rows or columns in the sheet while the browser was
writing. The write had already been sent. The message names the sections it was meant for, what
could be put back, and what could not, with each such cell. Check them in the sheet (**File >
Version history** shows what changed), then load again.

**`SectionTracker:WriteUnconfirmed` ("Change Not Confirmed").**
The write was sent but could not be checked. Load again and see what the sheet holds.

**The browser says the tracker changed since it was loaded, or asks to replace notes in
`Measured`.**
Someone changed that row's review, or `Measured` holds a note. The question quotes it.
**Overwrite** replaces it; **Cancel** leaves the sheet as it is. Load again to see it.

**`Google refused the request (400): invalid_grant`.**
Check that the computer's clock is right and that the key has not been deleted or replaced.

**Detect won't place a surface.**
It refuses traces that don't show a clear background-to-tissue step. Examples are a line lying
entirely in tissue, tissue at both ends, or a trace that only slopes. Draw the line so it
**starts outside the section**, or place the mark by hand with **Mark Surface**
(Ctrl+Shift+B).

**A trace is flat at zero after normalizing.**
That trace has no range. With **Min-max** a flat trace maps to 0. That is deliberate, so the
trace stays visible instead of disappearing as NaN.

**The window opens off-screen or at a strange size.**
A saved position on a monitor that's no longer attached is discarded automatically. To reset
every saved setting, run `rmpref("HistologyImageBrowser")` and reopen the browser.

**Shortcuts don't fire while I type in the search box.**
That's by design for `Ctrl+A`, `Ctrl+Z`, `Ctrl+Home`, `Ctrl+End`, `Ctrl+Left` and `Ctrl+Right`:
they go to the text field when it was clicked last. Click a table row or a tile first.

## ECM Analysis

**`ECMBrowser:NothingToBrowse`.**
No profile survived preparation. Look at `A.diagnostics`. Its `Status` (`ok`, `skipped`, `error`)
and `Message` columns say why each profile was dropped. Common causes:

- `surfaceFallback = "skip"` combined with no surface found;
- empty profiles;
- a `depthRange` that excludes everything.

**Sections are missing from the ECM plot.**
Check, in order:

1. the **Filter** section;
2. the status line, which reports "skipped or failed, see A.diagnostics";
3. whether the field you tile or color by has more than 25 distinct values. Fields like that
   aren't offered for grouping.

**`bootstrap 95%` shows no band.**
A group needs at least two sections; the status line says so. No toolbox is needed.

**"Nothing to compare".**
Comparisons only pair sections that share every **Pair within** field, plus the tile, the color,
the marker and the line style. A section with no value in a **Pair within** or **Tile by** field is
not matched. Loosen **Pair within**, or check that both levels exist within each match.

**The surface in the ECM app doesn't match the mark I placed in the browser.**
`ecm_prepare_analysis_data` aligns on your mark by default (`surfaceMarks = "prefer"`) and detects
a surface only where there is none. Check `A.peaks.SurfaceMethod`: `mark` used yours. Otherwise the
table was exported before you saved the mark (export again), the data was prepared with
`surfaceMarks = "ignore"`, or the mark could not be used; see `A.diagnostics`.

**The R script can't find my data.**
`ecm_analysis.R` hard-codes `DATA_DIR <- "D:/GM6001_HISTOLOGY"` and the GM6001 CSV names.
`ecm_export_for_r` writes those names for the GM6001 `.mat` file, or with
`BaseName = "ECM Projects - GM6001"`. Edit `DATA_DIR`.

## Image processing tools

**`Undefined function 'colorcet'`, `'use_fig'` or `'parfor_progress'`.**
These are in this repository's `tools/` folder. `cd` to the repository folder and run
`addpath_nogit(pwd)`, which adds it.

**`Undefined function 'bfopen'` / `'bfGetReader'`.**
Install Bio-Formats for MATLAB and add `bfmatlab` to the path.

### Known issues in the older tools

These are documented here so they don't surprise you. They are all confirmed in the current code.

- **`straighten_cortex`**: the help example passes an options struct, but the function takes
  name-value arguments.
- **`addpath_nogit`**: it skips any folder whose path contains `.git`, including `.github`, and
  the lab database client under `external/`.

## Reporting a problem

In the browser, choose **Help > Report a Bug...** or **Help > Request a Feature...**. This opens
a prefilled GitHub issue on
[dstolz/histology_analysis](https://github.com/dstolz/histology_analysis/issues). A bug report
includes:

- the checked-out commit;
- the MATLAB release;
- whether the Image Processing Toolbox is installed;
- the window layout;
- what is loaded;
- the saved preferences;
- recent status messages.

**Review the text before submitting, because the tracker is public.** Links to the section tracker,
and preferences whose names look like secrets, are withheld automatically. So are the key file's
path and the service account's address in the recent status messages. Nothing is sent from
MATLAB; you submit the issue yourself on GitHub.
