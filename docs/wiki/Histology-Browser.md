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

If more than one tracker source is given, the order of preference is **Sheets API**, then
**published sheet**, then **CSV**. Only the first one set is used. See
[Section Tracker](Section-Tracker).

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

- **Search box.** Space-separated terms, and a row must match *every* term. It searches subject,
  section, stain and notes. Ctrl+F jumps here.
- **Subject / Hemisphere / Stain / Atlas plate lists.** Multi-select lists. Select none to
  include everything.
- **Only with profiles.** Hides sections that have no `*values.csv` yet.
- **Sort by.** `Subject, section`, `Atlas plate`, `Stain`, or `Status`.
- **Reset.** Clears every filter (Ctrl+Shift+R).
- **Open Root.** Opens the dataset's root folder (the one chosen under **Dataset > Root
  Folder**) in the file browser. Its tooltip shows the path. **Open Folder** above the Sections
  panel opens a single section's folder instead.
- **Tracker link** (above the search box). Appears when a tracker is configured and opens it.

### 2 · Sections: the catalog

This is one row per section. The default columns are Subject, Section, Hemi, Stain, Plate, Prof
(number of profiles), ROI, Images (renditions found), and Status. **Columns...** lets you choose
from all the fields the catalog carries. Columns are sortable by clicking the header, and your
choice is remembered.

**Status** is one of:

| Status | Meaning |
|---|---|
| `image + profile` | At least one profile was found. |
| `image only` | No profile yet. |
| `unparsed name` | The filename doesn't match the naming convention (see [Filename convention](Data-Layout-and-File-Formats#filename-convention)). |
| `no image` | A tracker row with no image on disk. |

Select one row to see it large. Shift- or Ctrl-click to compare several side by side, up to
**Max tiles** (default 12). The buttons in the row above the panel:

- **Load**: scan the root folder and build the catalog, as **Dataset > Load Dataset** does (Ctrl+L)
- **Up and down arrows**: the previous and the next section (Ctrl+Up / Ctrl+Down)
- **Select All** (Ctrl+A)
- **Open Folder** (Ctrl+Shift+F)
- **Columns...**: which columns the table shows, and in what order

With the [Sheets API tracker](Section-Tracker#option-c-reading-and-writing-over-the-sheets-api),
**Ctrl+M** marks every selected section `Measured` in the tracker. Once everything selected is
marked, it clears them instead. Sections the tracker has no row for are skipped, and the status
bar says so.

### 3 · Display: how sections are drawn

The controls are grouped in rows, each named on the left. The groups are the same as in the
**Display** menu.

| Group | Controls |
|---|---|
| **Image** | Rendition: `Projection`, `Mid plane`, `Composite`, `Raw`. **Channel**, with an arrow either side to step through them: see [Comparing channels](#comparing-channels). **Colormap** of the channel shown: `gray`, `bone`, `hot`, `parula`, `turbo`, `green`, `magenta`; see [A colormap for each channel](#a-colormap-for-each-channel). **Contrast...** (Ctrl+Shift+C) opens the [Adjust Contrast window](#adjust-contrast-window); the two fields after it are the lower and upper percentile, default 0.5% and 99.7%, of the channel **Colormap** acts on, or of every channel of a merge. **Background** of the image panel. **Max tiles** (12). |
| **Overlays** | **Line ROI** (Ctrl+1), **Sampling band** (Ctrl+2), **Shade ROI** by intensity (Ctrl+3), **Band grid**, **Brain surface** (Ctrl+4), **Scale bar** (on by default). At the right end: **Open in Figure** (Ctrl+O), **Export View** (Ctrl+P), **Export Data...** (Ctrl+Shift+E), **Open in Fiji** (Ctrl+Shift+O). |
| **Profiles** | **Position** of the profile plot (`Below images`, `Above images`, `Left of images`, `Right of images`, `Hidden`, `Profiles only`). **Size %**: the plot's share (default 33). **Channels**: `Channel 1`, `All, one plot` (default), `All, separate`. **Normalize** and **over** (`Each trace` / `All traces`). **Distance**: `As measured`, `From line start`, `Percent of line`, `From brain surface`. |
| **ROI** | **ROI** selector for sections with several ROIs. **Add ROI** (Ctrl+N). **Name ROIs...** **Edit ROI** (Ctrl+E), **Width px**, **Draw Line** (Ctrl+D), **Save ROI** (Ctrl+S), **Revert** (Ctrl+Z). The line below lists the section's ROIs and says what the buttons will act on. |
| **Surface** | **Detect** (Ctrl+B), **Mark Surface** (Ctrl+Shift+B), **Clear**, and where the mark sits. |

Everything in this panel is also in the **Display** menu, so you can hide the panel (Ctrl+Shift+P)
without losing any control.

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

#### A colormap for each channel

Every channel (page) of an image has a colormap of its own, so WFA can be green and PV magenta.

- **One channel shown:** **Colormap** sets that channel's. Step to the next one and set its.
- **Side by side:** click a channel, then choose its **Colormap**. Or right-click the channel and
  choose from **Colormap** there.

When an image has several channels, the label beside the list says which one it sets (`Ch 2 map`).
The merge has fixed colors of its own, so the list is off while it is shown. Like the contrast, the
colormaps are remembered for the stain on screen and come back when it is selected.

#### Adjust Contrast window

Open it with **Contrast...** on the panel, **Display > Adjust Contrast...**, **Adjust
Contrast...** on a tile's right-click menu, or **Ctrl+Shift+C**, the same key as Fiji's
Brightness/Contrast. It stays on top of other windows, the browser keeps working underneath it,
and the tiles follow a slider while you drag it.

| Control | What it does |
|---|---|
| **Histogram** | Pixels of the marked tile, on a log scale. Click another tile to see its histogram. Solid lines are the black and white points that tile is drawn with; the dashed curve is how intensities map to the screen. A merge, channels side by side, or a composite stretched color by color, gets a histogram, a curve and a pair of lines for each channel, in that channel's color. The channel chosen under **Channel** is drawn in front. |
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
  `SUBJ-ID-` prefix is dropped. The plate reads `n/a` when the tracker has none.
- **Line ROI**: a circle marks the start point. The **sampling band** around it shows the width
  the profile averages over.
- **Scale bar** (bottom right): a round length, at most a quarter of the width in view, that
  changes as you zoom. It is also in **Export View** and **Open in Figure**. The scale comes from
  the unit Fiji saved in the image, or from the projection when the image has none and is the same
  size in pixels, as a composite PNG is. A `.czi` has its own. An image with no scale gets no bar.
- **ROI target**: the tile that ROI buttons act on has a heavier frame and a filled label ending
  in `(ROI target)`. Click any tile to make it the target. This doesn't change the selection.
- **Right-click** any part of a tile for a menu:
  - rendition, channel, colormap, background, and **Adjust Contrast...** for that tile;
  - the overlay switches;
  - **Edit ROI**, **Draw Line**, **Open Containing Folder**, **Open in Figure** and
    **Export View**.

  The per-tile items act on the tile you clicked.

### 5 · Profiles: intensity along each line

- Distance along the line is on x (µm when the image is calibrated) and intensity is on y.
- One trace per ROI and channel. With several sections selected, a trace has its tile's color.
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
**Export Data...** (the `ChannelProfiles` column). A profile with no `.roi` line shows channel 1
only, and the plot says so.

**Normalize** changes the plot only. The files, and the numbers from **Export to Workspace**,
stay in the units they were measured in.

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
  differences. Channels are different stains, so each has a set of its own.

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
3. **Nothing is written until you press Save ROI** (Ctrl+S). Saving:
   - rewrites the `.roi`;
   - **remeasures** the `*values.csv` from the full-resolution projection;
   - writes or removes the brain-surface sidecar.
4. **Revert** (Ctrl+Z) returns to what's on disk. **Esc** leaves editing.
5. **Unsaved edits are safe.** If you move to another section with unsaved changes, the browser
   asks before discarding them.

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

Detected marks are labelled `surface (auto)` on the tile, and marks you placed or adjusted are
labelled `surface`. So a grid of tiles shows which sections you have checked. **Brain surface**
(Ctrl+4) toggles the marks.

## Exporting

| Action | Result |
|---|---|
| **Dataset > Export Selection to Workspace...** or the **Export Data...** button (Ctrl+Shift+E) | A table in the base workspace (default name `histology`), with **one row per ROI** of each selected section. |
| **Export View** (Ctrl+P) | The current tiles and plot, saved to an image file. The offered name gives the subject, section, hemisphere and stain shown, as in `SUBJ-ID-101_12_L_WFA.png`. |
| **Open in Figure** (Ctrl+O) | The current view (tiles and profile plot, placed as the **Position** and **Size %** settings place them) redrawn in an ordinary MATLAB figure, which you can edit further. |

The exported table contains:

- **Name tokens:** `Stem`, `SubjectID`, `SampleID`, `SectionID`, `Hemisphere`, `Stain`,
  `ZPlane`, `DateCode`, `ImageNumber`, `Protocol`, `Series`, `NameParsed`.
- **ROI identity:** `ROIKey` (the letter on disk) and `ROIName` (your display name).
- **Files:** `Folder`, `Variant`, `ImagePath`, `RoiPath`, `ValuesPaths`, `NProfiles`.
- **Tracker:** `Status`, `InTracker`, `AtlasPlate`, `Content`, `Slide`, `SliceID`, `ImageDate`,
  `LaserPower`, `ProcessingID`, `Notes`.
- **Geometry, in pixels:** `RoiState`, `RoiX1`, `RoiY1`, `RoiX2`, `RoiY2`, `RoiWidth`,
  `RoiLength`, `SurfaceOffset`, `SurfaceX`, `SurfaceY`, `SurfaceSource`, `PixelSize`,
  `PixelUnit`.
- **Profile:** `ROILabel`, `ProfileSource`, `NSamples`, and `Profile`. `Profile` is a cell per
  row holding a two-column table (`Distance`, `Intensity`) of channel 1.
- **Every channel:** `NChannels`, and `ChannelProfiles`, a cell per row holding a table with one
  row per channel and sample (`Channel`, `ChannelName`, `Distance`, `Intensity`).

An unsaved edit exports as the line you see on screen. A section with no ROI still gets one row,
with NaN coordinates and `RoiState` `none`.

## Menus

| Menu | What's there |
|---|---|
| **Dataset** | Root Folder, Tracker CSV, Filename Pattern, Published Sheet, Google Sheet Tracker (Configure..., Prepare Sheet for Writing..., Clear), Load Dataset (Ctrl+L), Export Selection to Workspace... (Ctrl+Shift+E) |
| **Display** | Mirrors every control in the Display panel, including ROI Editing |
| **View** | Show/Hide Data Column, Show/Hide Display Row, Show/Hide All |
| **Help** | Keyboard Shortcuts (F1), Gerbil Atlas Explorer, Report a Bug..., Request a Feature... |

## Preferences

Window position and size, display settings (contrast and gamma included, and the colormaps and
contrast for each stain), catalog columns and sort order, filename pattern, ROI names, and
tracker settings are all remembered between sessions. They are stored in the MATLAB preference
group `HistologyImageBrowser`.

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
  colormap, Max tiles and background. The zoom is kept while the image size stays the same.
- **Large selections:** keep **Max tiles** modest.
