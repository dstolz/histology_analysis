# Recipes

Step-by-step instructions for common tasks. Each recipe assumes the repository is on the path
([Getting Started](Getting-Started)).

**Browsing and reviewing**
- [Try everything without real data](#try-everything-without-real-data)
- [Measure a new batch and review it](#measure-a-new-batch-and-review-it)
- [Compare profiles for one stain across a subject's sections](#compare-profiles-for-one-stain-across-a-subjects-sections)
- [Fix a badly drawn line](#fix-a-badly-drawn-line)
- [Measure a second region on the same section](#measure-a-second-region-on-the-same-section)
- [Align profiles to the brain surface](#align-profiles-to-the-brain-surface)
- [Find sections that still need work](#find-sections-that-still-need-work)

**Section tracker**
- [Connect the Google Sheet without credentials](#connect-the-google-sheet-without-credentials)
- [Mark sections measured](#mark-sections-measured)
- [Use your own filename convention](#use-your-own-filename-convention)

**Getting results out**
- [Make a figure of several sections](#make-a-figure-of-several-sections)
- [Get profiles into MATLAB and plot them yourself](#get-profiles-into-matlab-and-plot-them-yourself)
- [Crop a section to its ROI](#crop-a-section-to-its-roi)
- [Compare treatment groups in the ECM Browser](#compare-treatment-groups-in-the-ecm-browser)
- [Save an ECM view so you can rebuild it later](#save-an-ecm-view-so-you-can-rebuild-it-later)
- [Run the R statistics](#run-the-r-statistics)

**Other tools**
- [Pull acquisition settings from CZI files into Excel](#pull-acquisition-settings-from-czi-files-into-excel)
- [Overlay an atlas plate on a section](#overlay-an-atlas-plate-on-a-section)

---

## Try everything without real data

```matlab
[root, trackerCsv] = make_test_dataset();
app = launch_histology_browser(root, metadataCSV = trackerCsv);
```

This is a small synthetic dataset: two subjects, both hemispheres, two stains, and three
deliberately unfinished sections. Anything you save goes into the temp folder `root`, so
experiment freely.

---

## Measure a new batch and review it

1. **Export projections.** Make sure each section has a `<stem>_proj.tif` in the data folder.
2. **Open the browser on the folder:**
   ```matlab
   launch_histology_browser("D:/MyHistology/", metadataCSV = "D:/MyHistology/Trackers - Sections.csv")
   ```
3. **Draw a line on each section.** Under **Show**, choose **No ROI yet**, and step through with
   **Ctrl+Down**. Press **Ctrl+D** (Draw Line) and drag the line out. A new line is saved as soon
   as you release. (**Ctrl+E**, Edit ROI, also works: it places a line across the image and saves
   it at once, so drag it into place and press **Ctrl+S**.) Do not leave a placed line where it
   landed: it is exported like any measurement.
4. **Review each line.** Set **Show** back to **All sections**. For each section:
   - check that the line crosses the region you meant;
   - check the **surface (auto)** tick. To change it, see
     [Align profiles to the brain surface](#align-profiles-to-the-brain-surface).

You can also draw the lines in Fiji with `histology_browser/fiji/MACRO_Batch_LineMeasure.ijm`
(**Plugins > Macros > Run...**), on the `_proj.tif` files. Then load the folder. A line drawn in
Fiji has no surface mark until you add one.

Draw lines starting **outside** the tissue. That gives the surface detector a background-to-tissue
step to find, and gives every profile the same orientation.

---

## Compare profiles for one stain across a subject's sections

1. In **Look Up**, click the subject under **Subject** and the stain under **Stain**. Ctrl-click
   to pick several.
2. Press **Ctrl+A** to select every section that passes the filters.
3. Each section gets a tile and a colored trace. The colors match, so you can tell which trace
   belongs to which picture.
4. To compare shapes rather than brightness, set **Normalize** to `Min-max (0-1)` over
   `Each trace`. To keep brightness differences, use `All traces`.
5. If there are more sections than **Max tiles** (12), raise it or narrow the filter.

---

## Fix a badly drawn line

1. Select the section. If several are on screen, **click its tile** so it becomes the
   **(ROI target)**.
2. Press **Ctrl+E** (Edit ROI). The line turns gold and shows `ROI FROM FILE`.
3. Fix the line, in one of two ways:
   - **Drag** an end point or the line itself. It turns dashed orange-red and shows
     `UNSAVED EDITS`.
   - **Redraw it from scratch:** set **Width px** if needed, press **Ctrl+D** (Draw Line), and
     drag the new line out.
4. Press **Ctrl+S** (Save ROI). This rewrites the `.roi` and **remeasures** the profile from the
   full-resolution projection. The line turns green and shows `SAVED TO DISK`. The previous
   versions of the files are kept in `.roi_backup` beside them.
5. Changed your mind before saving? Press **Ctrl+Z** (Revert). Already saved? Choose
   **Display > ROI Editing > Undo Last Save**.

To go through many sections, press **Ctrl+Shift+S** (Save and Next) instead of **Ctrl+S**: it
saves and opens the same ROI on the next section.

To take a line off a section altogether, choose **Display > ROI Editing > Remove ROI...**.

---

## Measure a second region on the same section

1. Select **exactly one** section and press **Ctrl+N** (Add ROI). A new key (`B`, then `C`, …)
   is created, a starting line for it is placed and **saved at once**, and editing starts on it.
   The new files are `<stem>_proj_B_roi.roi` and `<stem>_proj_B_values.csv`.
2. Drag the line into place, or draw over it with **Ctrl+D**, then press **Ctrl+S**.
3. Click **Name ROIs...** and give the keys meaningful names, for example `A` = `ACx` and
   `B` = `S1`. The names apply to every section and are remembered. No files are renamed.
4. **Ctrl+Shift+N** moves between a section's ROIs.

---

## Align profiles to the brain surface

1. Select a section and press **Ctrl+E** to edit its ROI.
2. Press **Ctrl+B** (Detect). A tick labelled `surface (auto)` appears where the trace steps
   from background into tissue.
   - If it's slightly off, **drag** the tick along the line.
   - If Detect refuses (for example, the line lies entirely inside tissue), press
     **Ctrl+Shift+B** and click the surface on the image.
   - If the edge genuinely can't be seen, **Clear** it. An unmarked trace is visibly unaligned,
     but a wrong mark would silently shift it.
3. Press **Ctrl+S** to save. This writes `<roi>_surface.json` beside the `.roi`. If you have not
   moved the line, only that file is written.
4. Repeat for the other sections. **Ctrl+Shift+S** saves and opens the next one. **Show > No
   surface mark** lists what is left.
5. Select them all and set **Distance** to `From brain surface`. Every trace now has its own
   surface at 0. The plot says how many traces had no mark.

Detect also runs by itself whenever you **draw a new line**.

To run the detector on every line under a folder at once, try it first without writing marks:

```matlab
T = batch_detect_brain_surface("D:/MyHistology/", DryRun = true);   % report only
T = batch_detect_brain_surface("D:/MyHistology/");                  % write the marks
```

Marks you placed by hand are kept unless you pass `Overwrite = "all"`. Both runs write their results
table to `surface_detection_<time>.csv` in the folder (`OutputCsv = ""` writes none). Load the
dataset again afterwards.

---

## Find sections that still need work

- **No ROI, no profile, or no surface mark:** choose it under **Show** in **Look Up**.
- **Not marked measured yet:** with a Sheets tracker, open **Columns...** and add **Meas**. It
  shows a tick for measured sections.
- **No atlas plate:** tiles show `plate n/a` when the tracker has no plate for a section. Choose
  **(none)** in the **Atlas plate** list to see them all. A plate typed as, say, `28-29` is
  reported on the tile as not a number.
- **Files left out, or a doubtful tracker match:** **Show > Pairing or tracker notes**, then add
  the **Pairing** and **TrackerRow** columns.
- **Name doesn't parse:** `unparsed name` in Status. See
  [Use your own filename convention](#use-your-own-filename-convention).
- **Hide sections with no profile:** tick **Only with profiles**.

---

## Connect the Google Sheet without credentials

1. In the Google Sheet, choose **File > Share > Publish to web**.
2. Choose **the tracker tab only** and **Comma-separated values (.csv)**, then click **Publish**.
3. Copy the link. In the browser, choose **Dataset > Published Sheet** and paste it. It is tested
   immediately.
4. Choose **Dataset > Load Dataset** (Ctrl+L).

Or from code:

```matlab
launch_histology_browser("D:/MyHistology/", publishedUrl = "https://docs.google.com/spreadsheets/d/e/2PACX-.../pub?gid=...&single=true&output=csv")
```

This route is **read-only**. To write back, see the next recipe. Read the privacy note on
[Section Tracker](Section-Tracker#option-b-published-sheet-read-only-no-credentials) before
publishing.

---

## Mark sections measured

This needs the **Sheets API** tracker with a key that has **Editor** access. Setup is on
[Section Tracker](Section-Tracker#option-c-reading-and-writing-over-the-sheets-api).

1. Once per spreadsheet, choose **Dataset > Google Sheet Tracker > Prepare Sheet for Writing...**
   and confirm. This adds the `Row UID`, `Last Updated` and `Measured` columns. Then load the
   dataset again (**Ctrl+L**).
2. Select the sections. A run from one slide can be selected together.
3. Press **Ctrl+M**. Pressing it again once everything selected is marked clears them.

The catalog updates in place, and the selection stays where it was. If someone changed a row's
review in the sheet since you loaded, the browser asks before overwriting it.

---

## Use your own filename convention

1. Load your folder. Sections will show `unparsed name`.
2. Open **Dataset > Filename Pattern**.
3. Write a pattern. The preview table updates as you type, using your actual files. Either:
   - a **token list**: a delimiter plus field names, with `-` for fields to skip; or
   - a **regular expression** with named tokens, for example:
     ```
     ^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?:[^_]+)_(?<Stain>[^_]+)$
     ```
4. Use the names `SubjectID`, `SampleID`, `SectionID`, `Hemisphere`, `Stain`, `ZPlane`,
   `DateCode`, `ImageNumber`, `Protocol`, `Series` for fields you want as catalog columns and
   filters.
5. Click **Apply**, then load the dataset again (**Ctrl+L**). The pattern is remembered.
   **Restore Default** returns to the built-in convention.

Don't include `_proj`, `_mid`, `_composite`, `_roi` or `_values` in the pattern. They are
stripped first.

---

## Make a figure of several sections

1. Select the sections and set the rendition, channel, colormap and contrast in **Display**.
2. Choose the overlays: **Ctrl+1** for the line, **Ctrl+2** for the band, **Ctrl+3** for
   shading, **Ctrl+4** for surface marks.
3. Decide where the profile plot goes (**Profiles**: `Below images`, `Right of images`, `Hidden`,
   …) and its **Size %**.
4. Get the figure out in one of two ways:
   - **Export View** (Ctrl+P) saves the tiles and the plot, as on screen, straight to an image
     file.
   - **Open in Figure** (Ctrl+O) redraws the view in a normal MATLAB figure. There you can
     adjust fonts and labels and use `exportgraphics`.

Press **Ctrl+H** to hide the side panels, which gives the tiles the whole window while you set up
the view.

---

## Get profiles into MATLAB and plot them yourself

1. Select the sections and press **Export Data...** in the Display panel, or choose
   **Dataset > Export Selection to Workspace...** (Ctrl+Shift+E). Keep the name `histology`.
2. You now have a table with **one row per ROI**. Each row's `Profile` holds a two-column table
   (`Distance`, `Intensity`), which is empty if the ROI was never measured.

```matlab
T = histology;
figure; hold on
unit = "";
for i = 1:height(T)
    P = T.Profile{i};
    if height(P) == 0, continue, end
    x = P.Distance;
    if isfinite(T.SurfaceDistance(i))                        % align to the surface mark, if any
        x = x - T.SurfaceDistance(i);
    end
    plot(x, P.Intensity, DisplayName = T.SubjectID(i) + " " + T.SectionID(i) + " " + T.ROIName(i))
    unit = P.Properties.VariableUnits{1};
end
xlabel("distance (" + unit + ")"); ylabel("intensity"); legend(Interpreter = "none")
```

`Distance` is in the unit on its own column (`T.Profile{i}.Properties.VariableUnits{1}`), and
`SurfaceDistance` is the surface mark already on that axis. `SurfaceOffset` and `RoiLength` are
**in pixels**, measured along the line. The code assumes every row is in the same unit.

To keep the export for later: `save("histology_profiles.mat", "histology")`.

For R, Python or a spreadsheet, use **Dataset > Export Profiles to File...** (Ctrl+Shift+X)
instead. It writes CSV files; see [the exported files](Histology-Browser#the-exported-files).

---

## Crop a section to its ROI

`crop_roi_image` cuts an image down to a line ROI's band (the line and its width) and saves it
beside the original as `<name>_roiCropped`, with the original's extension. Every page of a TIFF
is cropped, and the data class and calibration are kept.

```matlab
C = crop_roi_image(projPath, roiPath);                     % bounding box, pixels unchanged
C = crop_roi_image(projPath, roiPath, rotate = true);      % line runs down the crop, surface on top
C = crop_roi_image(projPath, roiPath, rotate = true, padding = 50, suffix = "_ACx_roiCropped");
```

- **Which image to pass.** Pass the image the ROI was drawn on: the projection (`_proj.tif`).
  ROI coordinates are in that image's pixels.
- **Provenance.** Each crop keeps a record of the image and ROI files it was cut from, the
  settings and the code version, in a `.provenance` folder beside it (see
  [Lab database](Lab-Database)).
- **Without rotation.** The crop is the band's bounding box, and the pixel values are the
  original ones.
- **With `rotate = true`.**
  - The band is resampled so the line runs top to bottom, one row per profile sample. Each row's
    mean is the measured profile.
  - Values are interpolated (bilinear by default) and rounded back to the image's class.
    `interpolation = "nearest"` keeps every value one that was in the image.
  - The line's start is taken as the surface end, because lines are drawn from outside the
    tissue. Use `surfaceAt = "end"` for a line drawn the other way.
  - `C.surfacePoint` gives the surface mark's position in the crop.
- **Past the image edge.** Padding that runs past the image edge is filled with `fillValue` and
  counted in `C.nOutside`. It is never extrapolated.
- **Existing files.** An existing crop is not replaced unless you pass `overwrite = true`. The
  original image is never replaced, even then; an empty `suffix` needs another `outputFolder`.
- **Surface mark.** A mark left from an earlier line is not used, with a warning.

The browser does not list files ending in `_roiCropped`.

From a **workspace export**, `MeasuredImagePath` is the image the ROIs are in:

```matlab
T = histology;
for i = find(T.RoiState ~= "none" & T.MeasuredImagePath ~= "")'
    roi = struct("x1", T.RoiX1(i), "y1", T.RoiY1(i), "x2", T.RoiX2(i), "y2", T.RoiY2(i), ...
        "strokeWidth", T.RoiWidth(i), "surface", T.SurfaceOffset(i));
    crop_roi_image(T.MeasuredImagePath(i), roi, rotate = true, suffix = "_" + T.ROIKey(i) + "_roiCropped");
end
```

The ROI key goes into the suffix so that sections with several ROIs get one file per ROI.

---

## Compare treatment groups in the ECM Browser

1. **Export** the sections to the workspace
   ([Get profiles into MATLAB](#get-profiles-into-matlab-and-plot-them-yourself)) and join your group labels, for example a
   `Treatment` column matched on `SubjectID` and `Hemisphere` with `outerjoin`.
2. **Prepare and launch:**
   ```matlab
   A = ecm_prepare_analysis_data(histology, fileVar = "ImagePath", ...
           groupVars = ["SubjectID", "AtlasPlate", "Treatment"], smoothingWindow = 25);
   B = launch_ecm_browser(A);
   ```
3. **Plot the groups.** In **Plot**, set **Show** to `group mean` and **Color by** to
   `Treatment`. Choose an **Error band**.
4. **Split by plate.** In **Split**, select `AtlasPlate` under **Tile by**.
5. **Look at the difference directly.** Open **Compare** and set:
   - **Compare** to `difference`;
   - **Compare by** to `Treatment`;
   - **Reference** to `Vehicle`;
   - **Pair within** to `SubjectID` and `AtlasPlate`, so only matched sections are compared.
6. **Restrict the data** with **Filter**, for example keep `IncludeInAnalysis = TRUE`.
7. Read the **status line** for how many sections and comparisons went in. If sections are
   missing, check `A.diagnostics`.

---

## Save an ECM view so you can rebuild it later

- **Same session or later:** in **Configurations**, click **Save**. The view is stored under an
  automatic name and survives restarts. Pick a name and click **Load** to restore it, or
  **Delete** to remove it. Per-group colors aren't included.
- **In a script:** click **Copy code** in the toolbar and paste into your analysis script. It
  starts with `B.resetView()`, then makes the calls that rebuild this view. `S_ECManalysis.m` has
  examples.
- **In a methods section:** click **Copy summary** for a plain-language account of every setting.
- **As files:** click **Export bundle...** for the plot, the data behind it, the summary and the
  commands, under one name.

---

## Run the R statistics

1. **Save** the joined table: `save("D:/Data/histology_full.mat", "histology")`.
2. **Export** the CSVs, under the names the R script reads:
   ```matlab
   ecm_export_for_r("D:/Data/histology_full.mat", "D:/Data", BaseName = "ECM Projects - GM6001")
   ```
3. **Edit** `ECM_Analysis/ecm_analysis.R`:
   - set `DATA_DIR` to your folder;
   - set `INCLUDE_ONLY` to `TRUE` to analyze only the sections with `IncludeInAnalysis = TRUE`;
   - check that the file names, treatment levels and the alignment/smoothing constants match
     your MATLAB settings.
4. **Install** the packages if needed:
   ```r
   install.packages(c("readr", "dplyr", "tidyr", "ggplot2", "scales", "lme4", "lmerTest", "emmeans"))
   ```
5. **Run it:** `source("ECM_Analysis/ecm_analysis.R")`. The report is written to
   `<DATA_DIR>/R_figures/ECM_GM6001_report.html`.

The script was written for the GM6001 project; see the caveats on
[ECM Analysis](ECM-Analysis#statistics-in-r).

---

## Pull acquisition settings from CZI files into Excel

```matlab
T = extract_czi_metadata("D:/Scans", UseParallel = true, OutputXlsx = "D:/Scans/czi_metadata.xlsx");
```

You get one row per file: pixel size, objective, laser power, detector gain, pinhole, Z range,
and so on. Use `FileNameRegex = "WFA"` to limit it to matching files. This needs Bio-Formats on
the path.

---

## Overlay an atlas plate on a section

```matlab
ia = InteractiveAffineOverlay("GerbilAtlas_Plate_30.tif", "section_composite.png", scale = 1);
```

1. **Rotate** with `,` and `.`, **scale** with `=` and `-`, and **move** with the arrow keys.
   Hold **Ctrl** for fine steps and **Shift** for coarse ones.
2. **Flip** with `h` or `v` if the section is mirrored.
3. When the outline fits, press `t` to save the transform, or `w` to save a screenshot.

**Help > Gerbil Atlas Explorer** in the browser opens the online atlas, for choosing which plate
to try.
