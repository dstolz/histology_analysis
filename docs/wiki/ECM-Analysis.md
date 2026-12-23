# ECM Analysis

`ECM_Analysis/` turns the profiles exported from the [Histology Browser](Histology-Browser) into
group comparisons. There are two paths:

- **Interactive, in MATLAB:** `ecm_prepare_analysis_data` aligns, smooths and grids the profiles.
  `ECMBrowser` then plots them by group, with filtering, normalization, comparisons and export.
- **Statistics, in R:** `ecm_export_for_r` writes flat CSVs, and `ecm_analysis.R` fits
  mixed-effects models and writes an HTML report.

`ECM_Analysis/S_ECManalysis.m` is a worked example of the whole chain for the GM6001 project.

## Step 1: Get a table of profiles

In the browser, select the sections you want and choose **Dataset > Export Selection to
Workspace...**. The default variable name is `histology`. Save it:

```matlab
save("histology_profiles.mat", "histology")
```

**Adding experiment metadata (optional).** For the GM6001 project sheet, use
`ecm_attach_project_info`:

```matlab
histology = ecm_attach_project_info(histology, "ECM Projects - GM6001.csv", ...
    SaveTo = "D:/Data/histology_full.mat");
```

It adds `Treatment` (`GM6001`, `Vehicle`, `Control L` or `Control R`), `Infusion1h`,
`Infusion3h`, `CannulaDist`, `Condition`, `Sex`, `LeftCannulaPlate`, `RightCannulaPlate`,
`InfusionQuality`, `GM6001Molarity_uM_` and `IncludeInAnalysis`.

- The sheet must give each subject and hemisphere once. A subject listed twice, or with drug and
  vehicle on the same side, is an error.
- A subject with no infused side whose `Condition` is not `Control` gets a missing `Treatment`,
  and a warning names it.
- A subject with only one recognized infusion side has no row for its other hemisphere: those
  sections get the sheet's columns missing, and a warning names them. The same goes for a section
  of a subject in the sheet whose `Hemisphere` is not `L` or `R`.
- Case and spaces around `Control` do not matter for `Treatment` and `CannulaDist`. `Condition`
  is kept as typed, and a warning names spellings other than `Control` and `Trained`, because
  `ecm_analysis.R` reads only those two.
- Sections of subjects that are not in the sheet are kept, with the sheet's columns missing, and
  are printed.
- The rows come back sorted by `SubjectID` and `Hemisphere`.
- `ControlCannulaPlate` (default 30) is the plate a control's `CannulaDist` is measured from.
  `InputFiles` names the files the table was loaded from, for the provenance record.

For other metadata, join your own columns by `SubjectID` and `Hemisphere` with `outerjoin`.

## Step 2: Prepare the data

```matlab
A = ecm_prepare_analysis_data(histology, ...
    fileVar = "ImagePath", ...
    groupVars = ["SubjectID", "AtlasPlate", "Treatment"], ...
    smoothingMethod = "gaussian", smoothingWindow = 25, ...
    sourceFiles = "D:/Data/histology_full.mat");
```

For each profile, this:

1. drops non-finite samples;
2. smooths with `smoothdata`;
3. finds the cortical surface and re-expresses distance as **depth from the surface**;
4. trims to `depthRange`;
5. optionally normalizes;
6. finds the peak;
7. interpolates everything onto a common depth grid.

> **The browser's surface mark is used where there is one.** `ecm_prepare_analysis_data` reads
> the `SurfaceOffset` and `RoiLength` columns of the browser export and places the mark on the
> profile's distance axis (`ecm_surface_distance`). Only a section with no mark has its surface
> detected with `surfaceMode`. `A.peaks.SurfaceMethod` says which happened for each section. A
> mark before the start of its line or past its end is not used: `A.diagnostics` says so, and the
> section is treated as unmarked.

| Option | Default | Meaning |
|---|---|---|
| `fileVar` | first of `Stem`, `ImagePath`, `Filename`, `SourceFilePath`, `FilePath` | What identifies one profile |
| `groupVars` | `["SubjectID","AtlasPlate","Hemisphere"]` | Grouping for `A.grouped` |
| `keepVars` | `"all"` | Section columns copied onto each sample |
| `surfaceMarks` | `"prefer"` | `prefer`: align on the browser's mark, and detect with `surfaceMode` only where there is none. `only`: align on the mark, and hand unmarked sections to `surfaceFallback`. `ignore`: detect every surface. |
| `surfaceMarkVar` / `lineLengthVar` | `"SurfaceOffset"` / `"RoiLength"` | Where the mark and the line length are read from. Without `RoiLength`, the length between `RoiX1..RoiY2` is used. |
| `surfaceMode` | `"threshold"` | `threshold`: the last raw sample below `surfaceThreshold` in the search window. `fraction`: the first smoothed sample at or above min + thr·range. `gradient`: the steepest rise. `none`: no surface is detected. |
| `surfaceThreshold` | `1` | An intensity (for `threshold`) or a 0–1 fraction (for `fraction`) |
| `surfaceSearch` | `[0 500]` | Search window, measured from the first sample, in distance units |
| `surfaceFallback` | `"first"` | What to do when no surface is found: `first` (use the first sample), `none` (0), or `skip` (drop the profile) |
| `smoothingMethod` / `smoothingWindow` / `smoothingWindowUnit` | `"gaussian"` / `50` / `"samples"` | Passed to `smoothdata`. The unit can also be `"distance"`. |
| `normalizeMode` | `"none"` | `none`, `zscore`, `minmax` (per section) |
| `peakRange` / `peakSource` | `[0 Inf]` / `"smoothed"` | Where to look for the peak, and on which signal |
| `depthRange` | `[-Inf Inf]` | Depths kept |
| `binStep` | `0` | Depth bin size. `0` means the median sample spacing. |
| `errorMetric` | `"sem"` | `sem`, `std` or `ci95` for `A.grouped`, taken over the samples in each depth bin. This `ci95` is 1.96 × SEM with n = samples; the ECM Browser's `ci95` is a t interval over sections, and is the one to quote. |
| `allowMixedUnits` | `false` | Sections with different `PixelUnit` are refused, and the error names the odd ones. `true` prepares them anyway. |
| `sourceFiles` | none | The files the table was loaded from. Plots and data saved from the ECM Browser name them in their provenance record. |
| `profileVar` / `distanceVar` / `intensityVar` | found by name | The profile column, and the distance and intensity columns in it |
| `verbose` | `true` | Print progress |

**What comes back in `A`:**

- `A.aligned`: one row per sample.
- `A.peaks`: one row per section, with `SurfaceDistance`, `SurfaceFound`, `SurfaceMethod`, `PeakX`, `PeakY`.
- `A.grouped`: group × depth means.
- `A.grid`: depth × section matrices.
- `A.diagnostics`: per-profile `ok`, `skipped` or `error`, with a message. **Check this when
  sections seem to be missing.**
- `A.unit`: the sections' distance unit, from `PixelUnit`. It is `""` when the table has no unit,
  and `"mixed units"` when `allowMixedUnits` let different ones through.
- `A.options`: the settings used. `A.options.sourceSnapshots` keeps the size, time and SHA-256 of
  the `sourceFiles` as they were when the analysis was prepared.

Distances stay in the units they were measured in: µm for calibrated images, pixels otherwise.

Every section in the table is prepared, whatever `IncludeInAnalysis` says, and the ECM Browser
draws them all until you filter. The status line counts those marked `FALSE`.
`S_ECManalysis.m` filters on `IncludeInAnalysis = TRUE`. The R script, by default, models every
section (see [Statistics in R](#statistics-in-r)).

## Step 3: Explore in the ECM Browser

```matlab
B = launch_ecm_browser(A);
```

![ECM Browser layout](images/ecm-browser-layout.png)

*Schematic generated from `@ECMBrowser/buildUI.m`; not a screenshot. Plate numbers and curves are
illustrative.*

The window's title names the first `sourceFiles` entry and the number of sections. It opens
colored by `Treatment`, tiled by `AtlasPlate`, with **Pair within** set to subject and plate.
Where the dataset lacks a field, the next likely one is used.

### ① Control panel

Seven collapsible sections run down the left side. A closed section shows a one-line summary of
its settings.

| Section | Controls |
|---|---|
| **Signal & scale** | **Signal**: `smoothed` or `raw`. **Normalize**: `none`, `z-score`, `min-max`, `peak = 1`, `area = 1`, `subtract baseline`, `% of baseline`. **Scope**: which sections share one normalization (`per section`, `per group`, `per group in plot`, `within plot`, `across plots`). **Ref. min / Ref. max**: the depth window the normalization is computed from. |
| **Compare** | **Compare**: `none`, `difference`, `ratio`, `log2 ratio`, `% change`, `normalized difference`. **Compare by**: the field. Nothing is compared until you pick one. **Reference**: a level, `(each vs. the rest)`, or `(every pair)`. It opens on Vehicle, Control, Sham or Left when the field has one. **Pair within**: fields sections must share to be compared, such as subject and plate. |
| **Plot** | **Show**: `sections`, `group mean`, `peak summary`, `metric summary`. **Metric**, for metric summary (see below). **Error band**: `sem`, `std`, `ci95`, `bootstrap 95%`, `none`. **Sections behind the mean**. **Color by**. **Marker by** and **Line style by**: further fields whose values pick the marker or the line style within each color group; sections that differ on them are drawn and averaged apart. A metric summary sets the **Marker by** values side by side within the group's slot. The peak and metric summaries draw no curves, so **Line style by** does not apply to them. Line styles and markers repeat only when more values are in view than there are styles (4 line styles, 12 markers); the status line says so. **Depth min / max**. |
| **Split** | **Tile by**: one or more fields, giving one tile per combination (up to 64). |
| **Filter** | Pick a field, its values, and `keep` or `drop`, then combine conditions with `all (AND)` or `any (OR)`. The standing conditions are listed, with **Remove** and **Clear all**. |
| **Layout** | **Legend** placement, **Tile spacing**, **Padding**, **Tick labels**, **Link axes**, **Transpose axes**, **Label depth/intensity too**. Tick labels are thinned only while **Link axes** is on. The value axis is always named for a metric, a normalization or a comparison. |
| **Configurations** | **Save** keeps the panel as it is under an automatic name. Pick a name and press **Load** to restore it, or **Delete** to remove it; **Delete all...** removes every one, after asking. They persist between sessions. Anything the dataset lacks is named in the status line, and a comparison whose reference is missing is turned off. Colors chosen by right-click are not saved; use **Copy code**. |

Ctrl+click to pick several values in **Pair within**, **Tile by** and the filter's value list. The
depth fields carry the unit in their label.

**Metrics** for `metric summary`, one value per section, computed on the curve as displayed:
`mean`, `median`, `integral`, `peak height`, `peak depth`, `peak1 - peak2 (height)`,
`peak1 to peak2 (depth)`, `FWHM`, `centroid depth`, `range (max - min)`, `variance`,
`std. dev.`, `coeff. of variation`, `slope`.

### ② Toolbar

| Button | Does |
|---|---|
| **Copy plot** / **Copy vector** | Clipboard image, or vector graphics |
| **Save plot...** | PNG, TIFF, JPEG, PDF, EPS, SVG or `.fig`, chosen by extension |
| **Export bundle...** | The plot (PDF and PNG), the samples, sections and group means (CSV), the summary and the commands, all from one view and under one name (see below) |
| **Copy data** | The drawn profiles, one column per section |
| **Copy summary** | A written account of every setting behind the view, with the number of sections per group and every caveat |
| **Copy code** | The commands that rebuild this view, ready to paste into a script. They start with `B.resetView()`, so they give the same view whatever was shown before. |
| **To workspace** | The numbers behind the plot, as the variable `ECMview` (or a numbered name if that is taken) |
| **Pop out** | Redraw the view in an ordinary figure |
| **Reset** | Clear the filters and the comparison, and restore the full depth range and unnormalized intensities. Color by, Marker by, Line style by and Tile by are left alone. |

The menus hold the same actions. **Plot** copies, saves, exports the bundle and pops out.
**Data** copies the profiles, summary or commands, sends the view to the workspace, and saves data
as CSV or tab-separated `.txt` in four layouts:

| Layout | One row per |
|---|---|
| `wide` (profiles, one column per section) | depth. Columns are named by subject, plate, section, hemisphere and ROI. |
| `long` (profiles, one row per sample) | sample, with every field the sections can be split or filtered by. A field named like one of its own columns is written as `Section_1`, `Value_1` and so on. |
| `sections` | section, with its peak and the current metric. `Coverage` is the fraction of the depth window the section measured. |
| `groups` (group means, error bands and counts) | depth of each mean, as drawn: `Tile`, `Group`, depth, `Mean`, `Lo`, `Hi`, `N`, `ErrorBand`. In the metric summary there is one row per mean, with `Metric` in place of the depth. |

A name with no extension is saved as `.csv`. From a `sections` or `peak summary` view, `groups`
holds the means that Show = `group mean` would draw, divided by **Line style by** too.

**Export options** sets the image resolution (150, 300, 600 or 1200 dpi) and the background
(white, or transparent for vector formats).

**Export bundle** writes seven files from the name you give: `.pdf`, `.png`, `_long.csv`,
`_sections.csv`, `_groups.csv`, `_summary.txt` and `_view.m`. Files already under these names are
replaced. A file that cannot be written is named in the status line; the others are kept.

Saved plots, data and bundles keep a provenance record that names the `sourceFiles` as they were
when the analysis was prepared. Without `sourceFiles` the record names no input, and the status
line says so. See [Lab database](Lab-Database).

### ③ Plot grid

Click a curve or point for a data tip. Beneath the X and Y it names **Subject ID** where the dataset
has one; the **Data tips** menu ticks which other fields to show (`B.setDataTips(["SubjectID" "AtlasPlate"])`
from a script). A curve of one section names that section's value; a group mean names the value its
sections share, or how many different ones there are.

Right-click a curve, point or band to change that group's color, line style or marker. With a
**Marker by** or **Line style by** field set, the menu also offers each of that field's values, so
which hemisphere is dashed is still your choice. The legend lists those values in gray under the
color groups.

### ④ Status line

Shows how many sections are drawn, the number of tiles and groups, and any caveats:

- sections left out because the normalization could not be taken from the reference window;
- means with fewer than two sections, which have no error band, and a bootstrap band that
  failed;
- sections with no value of the metric, or covering less than 95% of the depth window;
- under a comparison: no field picked, sections with no match, comparisons undefined at every
  depth, compared depths left blank, and fields matched on beyond **Pair within**;
- sections marked `IncludeInAnalysis = FALSE` that are drawn (until you filter on that field);
- sections in different depth units, a blank unit beside a real one included;
- more values in view than there are markers or line styles;
- sections that were skipped or failed in preparation (see `A.diagnostics`);
- tiles past the 64th that are not drawn.

### How normalization and comparison work

- **Normalization** is one map, `(y − center) / scale`. It is computed from the *smoothed* signal
  within the Ref. window, pooled over the sections in each Scope pool. Only sections that pass
  the filters count. A section it cannot be computed for is left out of the plot, the means and
  the exports.
- **Comparisons** first group sections into matches: sections that share the **Pair within**
  fields, the tile, the color, the marker and the line style. Within a match, each side is
  averaged across its sections at
  each depth, and then the operation is applied (for example `a - b`). A section with no value in
  a **Pair within** or **Tile by** field is not matched. Ratio, log2 ratio and % change are blank
  where the reference is not positive (log2 ratio also where either side is not positive).
  Normalized difference is blank where either side is negative or both are zero.
- **ci95** is a t interval for the mean (n − 1 degrees of freedom).
- **Bootstrap 95%** resamples whole sections (2000 resamples, percentile interval) from a fixed
  seed, so the same view always has the same band. It needs no toolbox. The summary names the
  number of resamples and the seed, and says when no band could be drawn.
- Every error band needs at least two sections.

### Driving the browser from code

Everything in the panel can be set from the command line. The easiest way to get the commands is
**Copy code**, which gives you exactly the calls for the current view.

```matlab
B.setComparison("difference", "Treatment", reference = "Vehicle", within = "AtlasPlate");
B.setTiling("AtlasPlate");
B.setFilter("Condition", "Trained");
B.setFilter("AtlasPlate", ["28" "29" "30"]);      % values are given as text
B.setFilter("Treatment", none = true);           % keep no value: an empty view
B.setFilter("Treatment");                        % no condition on Treatment again
B.setNormalization("% of baseline", [800 1500]);
B.setNormalization("% of baseline", [800 Inf]);   % either end can be open
B.DepthMinField.Value = 0; B.DepthMaxField.Value = 2000;
B.refresh();

B.savePlot("figure.pdf");
B.saveData("profiles.csv", Layout = "long");
B.saveData("means.csv", Layout = "groups");
[written, failed] = B.exportBundle("figure2");
text = B.summaryText();                          % what Copy summary copies
v = B.viewData();                                % struct: depth, values, sections, metric, ...
dropped = B.applySettings(v.settings);           % put a view back; names what was left out
B.setGroupStyle("Treatment", "GM6001", Color = [0.8 0.2 0.1], LineStyle = "--");

B.MarkerDropDown.Value = "Hemisphere";          % Marker by
B.LineStyleDropDown.Value = "Hemisphere";       % Line style by
B.refresh();
B.setGroupStyle("Hemisphere", "Right", Marker = "s", LineStyle = ":");
```

After setting a control's `.Value` directly, call `B.refresh()`. `B.resetView()` puts the browser
back to the view it opened on. Figures already popped out keep their colors and styles.

## Statistics in R

```matlab
out = ecm_export_for_r("D:/Data/histology_full.mat", "D:/Data");
```

This writes two flat CSVs from the first table in the `.mat` file:

- `<name> - profiles.csv`: one row per sample.
- `<name> - sections.csv`: one row per section.

`<name>` is the `.mat` file's name without a trailing ` - full`, so
`ECM Projects - GM6001 - full.mat` gives `ECM Projects - GM6001`. `BaseName` sets it instead.
`SectionRow`, the last column of both files, is the row of the table; it tells apart several ROIs
under one `Stem`. `ecm_analysis.R` takes one profile per section and stops, naming the sections,
when a `Stem` has more than one. Keep one row per `Stem` in the table (`ROIKey` names the ROI),
save it and export again.

Both carry `SurfaceDistance`: the browser's surface mark on the `Distance` axis, placed the same
way `ecm_prepare_analysis_data` places it. It is `NaN` for a section with no mark. A table with
no `SurfaceOffset` column is refused, because R would have nothing to align on.

`ecm_analysis.R` reads the GM6001 names. To write those from a file called something else, pass
`BaseName = "ECM Projects - GM6001"`, or edit the names in the script.

`ecm_analysis.R` then fits, among others:

- a `lmer` model of peak intensity by treatment, with subject/hemisphere random effects and
  atlas-plate or cannula-distance covariates;
- a spline depth-profile model;
- deep-band models.

It writes `R_figures/ECM_GM6001_report.html` plus PNG figures.

> **The R script is project-specific.** It hard-codes `DATA_DIR <- "D:/GM6001_HISTOLOGY"` and the
> GM6001 file names and treatment levels (`Vehicle`, `GM6001`, `Control L`, `Control R`). It
> aligns on `SurfaceDistance` and does not detect the surface; sections without a mark are left
> out and listed in the report's QC. Its smoothing constants are set independently of the MATLAB
> call:
> - a 25-sample moving average for the peaks;
> - 25 µm depth bins.
>
> Keep them in sync by hand.
>
> **By default the script models every section, whatever `IncludeInAnalysis` says**, and its QC
> warns when some are not `TRUE`. Set `INCLUDE_ONLY <- TRUE` at the top to keep only those marked
> `TRUE`, as the MATLAB figures in `S_ECManalysis.m` do.
>
> It stops unless `PixelUnit` is microns for every section. An export without that column is
> taken to be in microns, and the report says so. The QC lists every section left out, with the
> reason, and the drug side of each trained animal. No model has a hemisphere term, so
> GM6001 − Vehicle is separate from a left/right difference only as far as the drug side is
> balanced across animals.

Required packages: `readr`, `dplyr`, `tidyr`, `ggplot2`, `scales`, `lme4`, `lmerTest`, `emmeans`,
plus `splines` from base R.
