# Histology Browser

`HistologyImageBrowser` catalogs every section image under a root folder. It shows each section
with its line ROIs and their intensity profiles, and lets you correct ROIs, mark the brain
surface, and record review status.

```matlab
launch_histology_browser()                                   % last folder; then Dataset > Load Dataset
launch_histology_browser(root)                               % load now, no tracker
launch_histology_browser(root, metadataCSV = csvPath)        % tracker from a CSV export
launch_histology_browser(root, publishedUrl = pubUrl)        % tracker from a published Google Sheet
launch_histology_browser(root, sheetUrl = url, ...
    sheetCredentials = keyJson, sheetTab = "Sections")      % tracker over the Sheets API (read + write)
app = launch_histology_browser(...)                          % keep a handle to the app
```

If more than one tracker source is set, the order of preference is **Sheets API**, then
**published sheet**, then **CSV**. The first one that can be read is used: a source that fails is
named on the status bar and the next one is tried. A source named on the launch call is used for
that session and not saved. See [Section Tracker](Section-Tracker).

Until a dataset is loaded, the plot area says how to start.

## The window

![Browser window layout](images/browser-layout.png)

*Schematic generated from `@HistologyImageBrowser/build*.m`; not a screenshot. Tile captions use
sections from the synthetic test dataset, and the image content and traces are illustrative.*

The left **data column** (1–2) is for finding sections. The right side (3–5) is for looking at
them. You can hide either part: **View > Show/Hide Data Column** (Ctrl+Shift+L),
**Show/Hide Display Row** (Ctrl+Shift+P), or both at once (Ctrl+H).

### Toolbar

The row of icons along the top repeats the controls you use most, so they stay in reach even
with both panels hidden. Hold the pointer over an icon to see its name, what it does and its
shortcut. From left to right:

| Group | Tools |
|---|---|
| **Dataset** | Choose the root folder; Load Dataset (Ctrl+L) |
| **Sections** | First, previous, next and last section; Select All; Reset filters; mark the selection **Measured** (Ctrl+M) |
| **Line ROI** | Edit ROI (stays pressed while you edit); Draw Line; Add ROI; Save ROI; Revert; Detect, Mark and Clear the brain surface |
| **Drawing** | Previous and next channel (Ctrl+Shift+K / Ctrl+K); channels side by side (Ctrl+J): pressed means on; Contrast... (Ctrl+Shift+C); then the overlays Line ROI, Sampling band, Shade ROI, Band grid, Brain surface, Scale bar: pressed means drawn |
| **Panels** | Data column, Display row: pressed means on screen |
| **Output** | Open in Figure, Export View, Export Data..., Open in Fiji, Open Folder |
| **Help** | Keyboard shortcuts (F1) |

Each tool does exactly what the button, switch or menu item of the same name does, and is greyed
out whenever that control is.

### 1 · Look Up: find sections

- **Search box.** Type words and press Enter. A section must match *every* word. It searches the
  file stem, subject, section, hemisphere, stain, content, ROI keys and names, atlas plate,
  slide, slice ID, image date, processing ID, status and notes. Ctrl+F jumps here.
- **Subject / Hemisphere / Stain / Atlas plate lists.** Ctrl-click to add or remove one. With none
  selected, everything is shown. **(none)** lists the sections with no value, including an atlas
  plate that is not a number.
- **Show.** Lists the sections with work left: **No ROI yet**, **No profile yet**, **No surface
  mark** (at least one of the section's ROIs has no surface mark file), or **Pairing or tracker
  notes** (files were left out, or the tracker row is not this section's alone). It starts at
  **All sections** each time the browser opens.
- **Only with profiles.** Hides sections that have no `*values.csv` yet.
- **Sort by.** `Subject, section`, `Atlas plate`, `Stain`, or `Status`.
- **Reset.** Clears every filter and the column sort (Ctrl+Shift+R).
- **Open Root.** Opens the dataset's root folder (the one chosen under **Dataset > Root
  Folder**) in the file browser. Its tooltip shows the path. **Open Folder** above the Sections
  panel opens a single section's folder instead.
- **Tracker link** (above the search box). Appears when a tracker is configured and opens it.

Sections you had selected stay selected while they pass the filters.

### 2 · Sections: the catalog

This is one row per section. The default columns are Subject, Section, Hemi, Stain, Plate, Prof
(number of profiles), ROI, Images (renditions found), and Status. **Columns...** lets you choose
from all the fields the catalog carries. Columns are sortable by clicking the header, and your
choice is remembered. Subjects, sections, slides and image numbers sort by number, so `2B` comes
before `10A`.

Three columns are worth adding with **Columns...**:

| Column | What it shows |
|---|---|
| `Surf` | How many of the section's ROIs have a surface mark file. |
| `Pairing` | Files that were left out or could not be paired, and why. |
| `TrackerRow` | How the tracker row was matched: `exact`, `prefix` or `ambiguous`, and how many sections share it. |

The `Meas` column shows a tick for sections marked measured in the tracker.

**Status** is one of the following. It ends in `pairing note` or `tracker note` when the section
has one.

| Status | Meaning |
|---|---|
| `image + profile` | At least one profile was found. |
| `image only` | No profile yet. |
| `unparsed name` | The filename doesn't match the naming convention (see [Filename convention](Data-Layout-and-File-Formats#filename-convention)). |
| `no image` | ROI or values files with no image beside them. |

Select one row to see it large. Shift- or Ctrl-click to compare several side by side, up to
**Max tiles** (default 12). The buttons in the row above the panel:

- **Load**: scan the root folder and build the catalog, as **Dataset > Load Dataset** does (Ctrl+L).
  Cancel in the progress window leaves the dataset shown before as it was.
- **Up and down arrows**: the previous and the next section (Ctrl+Up / Ctrl+Down)
- **Select All** (Ctrl+A)
- **Open Folder** (Ctrl+Shift+F)
- **Columns...**: which columns the table shows, and in what order

With the [Sheets API tracker](Section-Tracker#option-c-reading-and-writing-over-the-sheets-api),
**Ctrl+M** marks every selected section `Measured` in the tracker. Once everything selected is
marked, it clears them instead. **Dataset > Mark Selection Measured / Clear Mark** and the toolbar
do the same. Sections the tracker has no row for, whose row has no identifier, or that several rows
match, are skipped, and the status bar says how many and why. The browser asks before overwriting a
review changed in the sheet since you loaded, or a note typed in `Measured`. A row shared by several
sections is one mark for all of them, and the status bar says so.

### 3 · Display: how sections are drawn

The controls are grouped in rows, each named on the left. The groups are the same as in the
**Display** menu.

| Group | Controls |
|---|---|
| **Image** | Rendition: `Projection`, `Mid plane`, `Composite`, `Raw`. **Channel**, with an arrow either side to step through them: see [Comparing channels](#comparing-channels). **Contrast...** (Ctrl+Shift+C) opens the [Adjust Contrast window](#adjust-contrast-window); the two fields after it are the lower and upper percentile, default 0.5% and 99.7%, of the channel named before them: the one shown, or side by side the one you last clicked. On a merge they are for `All`. **Background** of the image panel. **Max tiles** (12). |
| **Colors** | A list for each channel, up to six, with the channel's name before it. Each sets what that channel is drawn in: `gray`, `bone`, `hot`, `parula` or `turbo`, or one of ten solid colors, `red`, `orange`, `yellow`, `green`, `cyan`, `sky blue`, `blue`, `purple`, `magenta` and `pink`. See [A colormap for each channel](#a-colormap-for-each-channel). |
| **Overlays** | **Line ROI** (Ctrl+1), **Sampling band** (Ctrl+2), **Shade ROI** by intensity (Ctrl+3), **Band grid**, **Brain surface** (Ctrl+4), **Scale bar** (on by default). At the right end: **Open in Figure** (Ctrl+O), **Export View** (Ctrl+P), **Export Data...** (Ctrl+Shift+E), **Open in Fiji** (Ctrl+Shift+O). |
| **Profiles** | **Position** of the profile plot (`Below images`, `Above images`, `Left of images`, `Right of images`, `Hidden`, `Profiles only`). **Size %**: the plot's share (default 33). **Channels**: `Channel 1`, `All, one plot` (default), `All, separate`. **Normalize** and **over** (`Each trace` / `All traces`). **Distance**: `As measured`, `From line start`, `Percent of line`, `From brain surface`. |
| **ROI** | **ROI** selector for sections with several ROIs. **Add ROI** (Ctrl+N). **Name ROIs...** **Edit ROI** (Ctrl+E), **Width px** (the width of the ROI being edited, or else of new lines), **Draw Line** (Ctrl+D), **Save ROI** (Ctrl+S), **Revert** (Ctrl+Z). The line below lists the section's ROIs and says what the buttons will act on. |
| **Surface** | **Detect** (Ctrl+B), **Mark Surface** (Ctrl+Shift+B), **Clear**, and where the mark sits. |

Everything in this panel is also in the **Display** menu, so you can hide the panel (Ctrl+Shift+P)
without losing any control. **Display > ROI Editing** also has **Save and Next** (Ctrl+Shift+S),
**Undo Last Save**, **Remove ROI...** and **Next ROI** (Ctrl+Shift+N).

#### Comparing channels

There are two ways to compare the channels of a section at the same place. Both need a rendition
with a page per channel (`Projection` or `Mid plane`).

- **One after another.** The arrows either side of **Channel**, or **Ctrl+K** and
  **Ctrl+Shift+K**, show the next and the previous channel in the same tile. The zoom and the
  position stay where they are. After the last channel comes the first. The merge isn't one of the
  stops, so two channels alternate.
- **Side by side.** Choose `Side by side` under **Channel**, or press **Ctrl+J**. Each channel gets
  a tile of its own, with the channel's name in the label, and the pictures meet with no gap
  between them. The tiles are locked together: zoom or pan one and the others follow. **Ctrl+J**
  again goes back to the channel you came from, at the same place.

With several sections selected, each section's channels sit together and move together, and the
sections stay independent. **Max tiles** counts sections, not channels. A line ROI is drawn on every
channel; its drag handles are on the first one, and clicking another channel moves them there.

A tile's label names the channel it shows. A section whose file lacks the chosen channel says so
on its tile instead of showing another one.

#### A colormap for each channel

Every channel (page) of an image has a colormap of its own, so WFA can be green and PV magenta.
The **Colors** row has a list for each channel, so you can set any of them at any time, without
showing that channel or clicking its tile first. The same choices are under **Display > Colormap**,
which also has any channel after the sixth, and under **Colormap** on a tile's right-click menu for
the channels that tile shows.

- **A solid color** runs from black to that color, and it is the channel's color everywhere: in its
  tile, in the merge, in the histogram of the [Adjust Contrast window](#adjust-contrast-window) and
  in the [profile plot](#5--profiles-intensity-along-each-line) of one section. The channel's list
  is filled with it.
- **`gray`, `bone`, `hot`, `parula` and `turbo`** are for looking at a channel by itself. The merge,
  the histogram and the profile plot need one color for each channel, so there such a channel is
  given one: green for the first, magenta for the second, then cyan and yellow. A color you have
  chosen for another channel is skipped, so no two channels are given the same one.

While the merge is shown, each list has the solid colors and `auto`, which names the color the
channel is given when you choose none, as in `auto (green)`. The merge adds up the first four
channels. A composite keeps the colors it was exported with.

Like the contrast, the colormaps are remembered for the stain on screen and come back when it is
selected.

#### Adjust Contrast window

Open it with **Contrast...** on the panel, **Display > Adjust Contrast...**, **Adjust
Contrast...** on a tile's right-click menu, or **Ctrl+Shift+C**, the same key as Fiji's
Brightness/Contrast. It stays on top of other windows, the browser keeps working underneath it,
and the tiles follow a slider while you drag it.

| Control | What it does |
|---|---|
| **Histogram** | Pixels of the marked tile, on a log scale. Click another tile to see its histogram. Solid lines are the black and white points that tile is drawn with; the dashed curve is how intensities map to the screen. A merge, channels side by side, or a composite stretched color by color, gets a histogram, a curve and a pair of lines for each channel, in [that channel's color](#a-colormap-for-each-channel). The channel chosen under **Channel** is drawn in front. The strip under the histogram shows the color each intensity of that channel is drawn in. |
| **Channel** | Which channel the controls below are for: one channel of a merge or of a side by side view, one color of a composite stretched color by color, or **All channels**. The other channels stay as they are. With several channels it starts on the first, or side by side on the one you last clicked. Side by side, clicking a channel chooses it here, and choosing it here is the same as clicking it. Greyed when the tile has only one. |
| **Black**, **White** | A **fixed range**, in image units, for the chosen channel, the same in every tile, so sections are compared on the same scale. The first move starts from the picture on screen. |
| **Gamma** | Applied after black and white: `out = in ^ gamma`. Below 1 brings up faint staining, above 1 pushes it down. Black and white stay put. Default 1. |
| **Method** | `Auto (percentiles)` or `Fixed range`. |
| **Percentiles** | The same two numbers as the panel. Greyed, like the panel's, while a fixed range is in force. |
| **Measured on** | `Each tile`: every section fills the range on its own. `All tiles together`: one pair of points from every tile on screen, so a dimmer section looks dimmer. |
| **RGB images** | For composites and other RGB files. `Keep color balance` (default) stretches the three colors together, with one range. `Stretch each color` stretches them separately, which brings up a dim stain, and gives each color a range of its own. |
| **Auto** / **Reset** | The chosen channel back to the percentiles, keeping its fixed range for later / back to the defaults, with no fixed range. Choose **All channels** to reset every one. |

**Each channel keeps its own contrast.** The channels of a section are different stains of unrelated
brightness, so a range, percentiles, **Measured on** or gamma set for channel 2 apply to channel 2
only: side by side, in the merge, and when it is shown on its own. A composite's contrast is kept
apart from the stack's channels, because the two are not in the same units. Its colors have a range
each when they are stretched separately, and share the rest.

A channel set to **Fixed range** that has no range of its own is drawn by its percentiles. The
status bar, the **Contrast...** button's tooltip and the foot of the window name it.

**Contrast is remembered for each stain.** When the selected sections are all one stain, the
contrast set while they are on screen is kept for that stain. Selecting sections of that stain
later brings it back, the way the colormap comes back. A stain with nothing remembered keeps
the contrast on screen. A selection of several stains is no stain's, so nothing is recorded
for it. The foot of the window says which stain the contrast is being remembered for.

Contrast and gamma change the picture only, and that includes what **Export View** and **Open in
Figure** produce. Profiles are always measured from the original pixels.

### 4 · Images: one tile per selected section

With the [channels side by side](#comparing-channels), a section has one tile per channel.

Each tile has a **color**. The frame, the ROI line, the label, and that section's trace on the
profile plot all share it, so you can match a picture to its curve at a glance.

- **Label** (top left): `<subject> <section> <hemi> <stain> | plate <n>`. The subject's
  `SUBJ-ID-` prefix is dropped. The plate reads `n/a` when the tracker has none. When a section
  lacks the chosen rendition and another is shown, the label names the one shown. With a
  multi-channel file it also names the channel.
- **Missing information** is written along the bottom of the tile: no atlas plate (or a plate
  that is not a number) and no profile.
- **Line ROI**: a circle marks the start point. The **sampling band** around it shows the width
  the profile averages over. **Shade ROI** colors the band by the intensity of the channel the
  tile shows (channel 1 on a merge or a composite), from each line's own minimum to its maximum, so
  the same color on two lines is not the same intensity.
- **ROIs and renditions.** Lines are measured on the projection. An ROI whose files are of
  another rendition (`_mid_`) is exported as measured on that one, with channel 1 only. Without a
  projection, the rendition the ROI files are named for is used, not the one on screen. A rendition
  of another shape than the projection is shown without ROIs, and its tile says why. Set **Image**
  to `Projection` to see or edit them.
- **Scale bar** (bottom right): a round length, at most a quarter of the width in view, that
  changes as you zoom. It is also in **Export View** and **Open in Figure**. The scale comes from
  the unit Fiji saved in the image. When the image has none, as a composite PNG, it comes from the
  image the section is measured on (normally the projection), provided the two have the same shape;
  they may differ in size. A `.czi` has its own.
  An image with no scale gets no bar.
- **ROI target**: the tile that ROI buttons act on has a heavier frame and a filled label ending
  in `(ROI target)`. Click any tile to make it the target. This doesn't change the selection.
- **Right-click** any part of a tile for a menu:
  - rendition, channel, colormap, background, and **Adjust Contrast...** for that tile;
  - the overlay switches;
  - **Next Channel**;
  - **Edit ROI**, **Draw Line**, **Open Containing Folder**, **Open in Fiji**,
    **Open in Figure** and **Export View**.

  The per-tile items act on the tile you clicked.

### 5 · Profiles: intensity along each line

- Distance along the line is on x, in the unit the profile was measured in: µm for a calibrated
  image, pixels for an uncalibrated one, or `unit unknown` when the values file does not fit the
  image's calibration. Intensity is on y.
- One trace per ROI and channel. With several sections selected, a trace has its tile's color.
  Above 12 names the legend is left off: point at a trace for its name.
- Right-click for the channel, placement and scaling options.

**Channels** chooses what is plotted for each line:

| Channels | Plot | Color | Stroke |
|---|---|---|---|
| `Channel 1` | the profile in the `*values.csv` | section | ROI |
| `All, one plot`, one section | every channel together | channel, as in the merge | ROI |
| `All, one plot`, several sections | every channel together; the title says which stroke is which channel | section | channel (a section's second and later ROIs get markers) |
| `All, separate` | one axes per channel, with linked distance axes | section | ROI |

Channel 1 always comes from the `*values.csv`. The other channels are measured from the
projection, under the same line and band, when they are first plotted, so the first look at a
section takes a little longer. They are remeasured when you move the line. They are **not written
to disk**: the ECM analysis still reads channel 1 only. To take them out of the browser, use
**Export Data...** (the `ChannelProfiles` column) or **Export Profiles to File...**.

Only channel 1 is shown, and the plot says why, for a profile with no `.roi` line, for an ROI of
another rendition beside a projection, and when the line and the values file disagree in length
(save the ROI again). If the `.roi` is newer than the values file, the plot says so. A moved line
that could not be measured has no profile until it is.

**Normalize** changes the plot only. The files, and the numbers from **Export to Workspace** and
**Export Profiles to File**, stay in the units they were measured in.

| Normalize | Each sample becomes |
|---|---|
| Raw intensity | unchanged |
| Baseline subtracted | `y - min` |
| Min-max (0-1) | `(y - min) / (max - min)` |
| Percent of max | `100 * y / max` |
| Fold of mean | `y / mean` |
| Z-score | `(y - mean) / sd` |

**over** decides where `min`, `max`, `mean` and `sd` come from:

- **Each trace** takes them from the trace itself. Each profile's shape becomes easy to read,
  but you lose the brightness differences between sections.
- **All traces** takes one set from every trace of the same channel, which keeps those
  differences. Channels are different stains, so each has a set of its own. With
  **All traces**, each stain is scaled by its own statistics, also when only channel 1 is shown.

The plot says how many traces have no positive maximum or mean and were not scaled.

**Distance** rescales the x axis, per trace:

- **From line start**: distance from the line's first sample.
- **Percent of line**: every line runs from 0 to 100.
- **From brain surface**: each trace's own surface mark is at 0. Traces without a mark keep
  their line-start axis, and the plot says how many there were.

### 6 · Status bar

The latest message, with a glyph for its kind and the time. It names which tracker source a load
used and reports any guard that stopped an action. For example, an action that needs a selection
tells you to select something.

## Editing line ROIs

![ROI save states](images/roi-states.png)

*How an ROI looks in each save state (from `roiStateStyle.m`; schematic, not a screenshot).*

1. **Choose the section.** Click its tile to make it the ROI target, and choose the ROI in the
   **ROI** dropdown if it has several.
2. **Edit ROI** (Ctrl+E) puts draggable handles on the line. Drag either end or the whole line.
   **Draw Line** (Ctrl+D) replaces the line with one you drag out, at the **Width px** width.
3. **A line already on disk** changes only when you press **Save ROI** (Ctrl+S). **A new line**
   (**Add ROI**, or **Edit ROI** or **Draw Line** on a section with no such ROI) is written to disk
   as soon as it is placed, `.roi`, values file and any surface mark, without a prompt. Drag it
   into place and press **Save ROI** again. **Edit ROI** on an unmeasured section therefore leaves
   a line behind even if you press Esc; take it off with **Remove ROI...**.
4. **Saving** rewrites the `.roi`, **remeasures** the `*values.csv` at full resolution, and
   writes or removes the brain-surface sidecar.
   - An ROI is measured on the image its files are named for: a `_mid_` ROI on `_mid.tif`, even
     beside a projection.
   - The files change together or not at all, and the versions they replace are copied to a
     `.roi_backup` folder beside them.
   - With nothing changed, nothing is written. If only the surface mark changed, only the mark is
     written; the line and its profile stay as they are.
   - It asks first if the files changed on disk since you opened the edit, if the ROI's own line
     could not be read, if a new ROI is on a section with no projection, or if the image the ROI's
     files are named for is missing. In that last case Save measures the image it names, writes
     files named for that image, and moves the old ones to `.roi_backup`. **Undo Last Save** does
     not cover this.
   - It also asks when no file name of the ROI can say which image was measured (a second ROI on
     a raw image).
   - It refuses, and writes nothing, when a new file name is taken or the image can't be named. A
     `.czi` can't be measured, so a moved ROI whose files are named for one can't be saved.
   - It doesn't save while you're dragging the line or its surface mark: release the mouse first.

   If the image the ROI's files are named for is missing, a changed line is measured on the image
   the section has instead. The status bar and the profile plot then say `Measured on the composite
   image, because ...`. Don't compare such a profile with those of a projection: the gray levels are
   different. An export names the image in `MeasuredImagePath`.
5. **Revert** (Ctrl+Z) returns to what's on disk. **Esc** leaves editing, and asks first if there
   are unsaved changes. While a line or a point is being placed, **Esc** cancels the placement
   only, and no other shortcut works.
6. **Unsaved edits are safe.** If you move to another section, filter the section out, load again,
   click another tile or close the window with unsaved changes, the browser asks: **Save**,
   **Discard**, or **Cancel** to go on editing. Cancel puts the selection and the filters back.
   The window title starts with `*` while there are unsaved changes.

Also in **Display > ROI Editing**:

- **Save and Next** (Ctrl+Shift+S) saves, moves one row down the table and opens the same ROI
  there. It never makes a new line: a section without that ROI is only selected.
- **Undo Last Save** puts the files back as they were before the last save since the data was
  loaded. It refuses if any of them has changed since.
- **Remove ROI...** moves the ROI's `.roi`, values file and surface mark to `.roi_backup`. Nothing
  is deleted. To get the ROI back, move the files out, take the time and `.bak` off their names,
  and load again. A file that's already gone from disk doesn't stop the removal of the others.

To measure a **second region** on the same section, select just that section and use **Add ROI**
(Ctrl+N). Ctrl+Shift+N cycles
through a section's ROIs. **Name ROIs...** gives the keys readable names, such as A = `ACx` and
B = `S1`. The names show on overlays, legends, the dropdown and the catalog.

## Marking the brain surface

Profiles are only comparable across sections when they are aligned to the pial surface. The
surface is stored as **one number per ROI**: the distance along the line from its start point,
saved in `<roi>_surface.json` beside the `.roi` (see
[File formats](Data-Layout-and-File-Formats#_roi_surfacejson-the-brain-surface-mark)).

- **Detect** (Ctrl+B) finds the step from background into tissue. Background is the slide, read
  off the darkest part of the image. It walks in from the background end until the trace rises
  clear of it and stays up, then marks the point halfway up that first climb, at the pia rather
  than in the bright layers further in.
  - It **refuses** traces that only slope, lines that lie entirely in tissue, and lines with
    tissue at both ends.
  - It flags a weak step as low confidence.
  - It runs automatically when you draw a new line.
  - It does *not* run when you open an existing ROI for editing.
- **Mark Surface** (Ctrl+Shift+B): click on the image. The point is projected onto the line.
- **Drag** the mark to adjust it. It slides along the line.
- **Clear** removes it. That is the right choice when the edge can't be told from the
  background: an unmarked trace is visibly unaligned, while a wrong mark would silently shift it.

A mark left from an earlier line is not used, and Save leaves its file as it is. The profile plot
and the export's `SurfaceNote` column say which marks need redoing. Dragging the line's start keeps
the mark on its image point; a mark that falls off the line is cleared.

Detected marks are labelled `surface (auto)` on the tile, and marks you placed or adjusted are
labelled `surface`. So a grid of tiles shows which sections you have checked. **Brain surface**
(Ctrl+4) toggles the marks.

## Exporting

| Action | Result |
|---|---|
| **Dataset > Export Selection to Workspace...** or the **Export Data...** button (Ctrl+Shift+E) | A table in the base workspace (default name `histology`), with **one row per ROI** of each selected section. |
| **Dataset > Export All Data with Profiles to Workspace...** | The same table for every section in the catalog, whatever the filters and selection (default name `histologyAll`). |
| **Dataset > Export Profiles to File...** (Ctrl+Shift+X), or **Export All Profiles to File...** | Three CSV files: `<name>_rois.csv`, `<name>_profiles.csv` and `<name>_columns.csv`. See [below](#the-exported-files). |
| **Export View** (Ctrl+P) | The current view (tiles and profile plot, at the zoom on screen), saved to a PNG, TIFF or PDF file. The offered name gives the subject, section, hemisphere and stain shown, and the channel when there are several, as in `SUBJ-ID-101_12_L_WFA-PV_ch1.png` (or `_merge`, or `_channels` side by side). With only the plot shown it ends in `_profiles`. |
| **Open in Figure** (Ctrl+O) | The current view (tiles and profile plot, placed as the **Position** and **Size %** settings place them) redrawn in an ordinary MATLAB figure, which you can edit further. |

The exported table contains:

- **Name tokens:** `Stem`, `SubjectID`, `SampleID`, `SectionID`, `Hemisphere`, `Stain`,
  `ZPlane`, `DateCode`, `ImageNumber`, `Protocol`, `Series`, `NameParsed`.
- **ROI identity:** `ROIKey` (the letter on disk) and `ROIName` (your display name).
- **Files:** `Folder`, `Variant` (the rendition actually used), `ImagePath` (the image on
  screen), `MeasuredImagePath` (the image this ROI's coordinates and profile belong to: the
  rendition its files are named for; empty when that image is missing), `RoiPath` and
  `ValuesPath` (this ROI's own files), `ValuesPaths` (all of the section's), `NProfiles`.
- **Tracker:** `Status`, `InTracker`, `AtlasPlate`, `AtlasPlateText` (the plate as typed),
  `Content`, `Slide`, `SliceID`, `ImageDate`, `LaserPower`, `ProcessingID`, `Notes`,
  `TrackerMatch`, `TrackerShare`, `PairingNote`.
- **Geometry, in pixels:** `RoiState`, `RoiX1`, `RoiY1`, `RoiX2`, `RoiY2`, `RoiWidth`,
  `RoiLength`, `SurfaceOffset`, `SurfaceX`, `SurfaceY`, `SurfaceSource`, `SurfaceNote` (why a
  mark that is there was not used), `PixelSize`, `PixelUnit`.
- **Profile:** `ROILabel`, `ProfileSource`, `NSamples`, `SurfaceDistance` (the surface mark on
  the profile's own distance axis), and `Profile`. `Profile` is a cell per row holding a
  two-column table (`Distance`, `Intensity`) of channel 1.
- **Every channel:** `NChannels`, `ChannelNote` (why other channels are missing or in doubt), and
  `ChannelProfiles`, a cell per row holding a table with one row per channel and sample
  (`Channel`, `ChannelName`, `Distance`, `Intensity`).

An unsaved edit exports as the line you see on screen. A section with no ROI still gets one row,
with NaN coordinates and `RoiState` `none`. The message at the end counts the rows with and without
a profile.

### The exported files

**Export Profiles to File...** asks for one name and adds `_rois`, `_profiles` and `_columns` to it.
It asks before replacing files of that name. The three files are replaced together; if that fails,
the earlier export is put back.

- `_rois.csv`: one row per ROI, with every column of the table above except the nested ones
  (`ValuesPaths`, `Profile`, `ChannelProfiles`).
- `_profiles.csv`: one row per sample of every channel: `Stem`, `SubjectID`, `Hemisphere`,
  `Stain`, `AtlasPlate`, `AtlasPlateText`, `ROIKey`, `ROIName`, `Channel`, `ChannelName`,
  `SampleIndex`, `Distance`, `DistanceUnit`, `SurfaceDistance`, `DistanceFromSurface`,
  `Intensity`, `RoiState`, `ChannelNote`, `SurfaceNote`, `TrackerMatch`, `TrackerShare`,
  `PairingNote`. An ROI with no profile has no row.
- `_columns.csv`: what each column of the other two is (`File`, `Column`, `Unit`, `Meaning`).

Numbers are written at full precision. An unsaved line is exported as on screen and marked in
`RoiState`.

## Menus

| Menu | What's there |
|---|---|
| **Dataset** | Root Folder, Tracker CSV, Clear Tracker CSV, Filename Pattern, Published Sheet, Clear Published Sheet, Google Sheet Tracker (Configure..., Prepare Sheet for Writing..., Clear Sheet Tracker), Mark Selection Measured / Clear Mark (Ctrl+M), Load Dataset (Ctrl+L), Export Selection to Workspace... (Ctrl+Shift+E), Export All Data with Profiles to Workspace..., Export Profiles to File... (Ctrl+Shift+X), Export All Profiles to File... |
| **Display** | Mirrors every control in the Display panel, including ROI Editing, and has Open in Figure, Export View, Export Data... and Open in Fiji |
| **View** | Show/Hide Data Column, Show/Hide Display Row, Show/Hide All |
| **Help** | Keyboard Shortcuts (F1), Gerbil Atlas Explorer, Lab Database... (Ctrl+Shift+D), Lab Database Help, Help: the lamp, Help: the Database window, Report a Bug..., Request a Feature... |

## Preferences

Window position and size, the root folder, display settings (contrast and gamma included, and the
colormaps and contrast for each stain), catalog columns and the column sort, filename pattern, ROI
names, the width for new lines, the Fiji launcher, and tracker settings (except a tracker named on
the launch call) are all remembered between sessions. The filters, **Show** and **Sort by** are
not. They are stored in the MATLAB preference group `HistologyImageBrowser`. A saved filename
pattern that can no longer be used is kept, and named on the status bar.

- The key file for the Sheets API is stored **by path only**. Its contents are never copied.
- If the saved window position is on a monitor that's no longer attached, it is discarded.

To start fresh: `rmpref("HistologyImageBrowser")`.

## Speed notes

- **Overlay toggles and ROI edits redraw only what changed.** Line, band, shading, grid, scale bar,
  dragging and saving update in place.
- **Contrast and gamma restretch the tiles in place.** Nothing is read again and the overlays
  stay put, which is what lets the Adjust Contrast sliders preview as you drag them.
- **So does stepping through the channels**, once each has been read.
- **Other pixel changes rebuild the whole grid.** That covers rendition, channels side by side,
  colormap, Max tiles and background. The zoom is kept, also between renditions of different
  size but the same shape.
- **Large selections:** keep **Max tiles** modest.
