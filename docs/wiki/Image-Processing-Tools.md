# Image Processing Tools

These are standalone functions and interactive helpers at the repository root. Except for
`make_czi_projections`, they predate the browser and are independent of it.

Several of these call helpers that are in the repository's `tools/` folder: `use_fig`,
`use_fig_tiledlayout`, `titlef`, `ylabelf`, `colorcet` and `parfor_progress`.
`addpath_nogit(pwd)`, run in the repository folder, adds them with everything else. A plain
`addpath` of the repository root does not.

| Tool | Kind | Needs | Summary |
|---|---|---|---|
| [`extract_czi_metadata`](#extract_czi_metadata) | function | Bio-Formats | CZI acquisition metadata into a table / Excel |
| [`make_czi_projections`](#make_czi_projections) | function | Bio-Formats, `histology_browser/` on the path | Project `.czi` Z stacks to calibrated TIFFs |
| [`InteractiveAffineOverlay`](#interactiveaffineoverlay) | interactive class | IPT, R2022b+ | Align an image (e.g. an atlas plate) over a section with the keyboard |
| [`InteractiveRotator`](#interactiverotator) | interactive class | IPT | Rotate and flip an image until it's upright |
| [`ThresholdAdjuster`](#thresholdadjuster) | interactive class | IPT | Tune a threshold while watching the boundaries it produces |
| [`histologyLabeller`](#histologylabeller) | interactive class | IPT | Label image crops page by page in a montage |
| [`organize_images_by_section_gui`](#organize_images_by_section_gui) | GUI | — | Move each `X.czi` into its own `X/` folder |
| [`straightenLine`](#straightenline) | function | Parallel Computing Toolbox | Resample an image along a polyline into a straight strip |
| [`extract_equal_area_profiles`](#extract_equal_area_profiles) | function | IPT | Metrics inside equal-width trapezoids along a curve |
| [`parabola_offset`](#parabola_offset) | function | Curve Fitting Toolbox | Offset curves parallel to a fitted polynomial |
| [`straighten_cortex`, `straighten_cortex2`](#straighten_cortex-and-straighten_cortex2) | pipelines | many; see below | Older interactive cortex straightening pipelines |
| [`parseBfTiff`](#parsebftiff) | function | Bio-Formats | Read an OME-TIFF's planes and metadata |
| `runImageJMacro` | function | Fiji | Run a Fiji macro headless |
| `addpath_nogit` | function | — | Add a folder tree to the path, skipping `.git` |

IPT = Image Processing Toolbox.

---

## extract_czi_metadata

This reads acquisition settings from every `.czi` under a folder, or from one file, into a table
with one row per file. The fields include:

- pixel size;
- objective and NA;
- laser wavelength and power;
- detector gain, offset and voltage;
- pinhole, averaging, and Z range;
- an `Error` column.

```matlab
T = extract_czi_metadata("D:/Scans");                                  % whole tree
T = extract_czi_metadata("D:/Scans", FileNameRegex = "WFA", ...
        UseParallel = true, OutputXlsx = "D:/Scans/wfa_metadata.xlsx");
```

| Option | Default |
|---|---|
| `Verbose` | `true` |
| `FileNameRegex` | `""` (case-insensitive; ignored for a single file) |
| `UseParallel` | `false` (falls back to serial if no pool starts) |
| `OutputXlsx` | `""` (must end in `.xlsx`; the folder must exist) |

Values that have one entry per channel are **de-duplicated**. Two channels with the same gain
show one value, so don't read those columns as channel-aligned.

## make_czi_projections

This projects each `.czi` Z stack along Z and writes one TIFF per method, with one page per
channel in the `.czi`'s channel order. Give it one file or a folder, which it searches
recursively.

```matlab
T = make_czi_projections("D:/Scans", DryRun = true);               % what would be read and written
T = make_czi_projections("D:/Scans");                              % <stem>_proj-max.tif beside each .czi
T = make_czi_projections("D:/Scans", Method = ["max", "sum"], Planes = [2 4]);
```

| Option | Default |
|---|---|
| `Method` | `"max"`; any of `"max"`, `"min"`, `"mean"`, `"median"`, `"sum"`, `"std"` |
| `Planes` | `[]` (all), or `[first last]`, counted from 1 |
| `Channels` | `[]` (all), or a list, counted from 1 |
| `OutputDir` | `""` (beside each `.czi`) |
| `Overwrite` | `false`: a projection that is already there is skipped |
| `DryRun` | `false`; `true` writes nothing and keeps no record |
| `MedianBlockMB` | `256`; the memory one block of the median may take |

**Every file names its method**: `<stem>_proj-max.tif`, `<stem>_proj-sum.tif`, and so on. The
function never writes `<stem>_proj.tif`, even with `Overwrite = true`, because saved ROIs and
profiles were measured from those files.

> **`_proj.tif` doesn't say which projection it is.** The ones exported with the Fiji macro
> `MACRO_Batch_genComposites` for GM6001 are **sums** (32-bit). The archived NIHL ECM ones are
> **maxima** (8-bit). Compare a new projection only with images made by the same method.

The browser doesn't list the `_proj-<method>` files, and they don't add sections to its catalog.
To view and measure one there, copy it to `<stem>_proj.tif` for a section that has none.

| Method | Pixels |
|---|---|
| `max`, `min`, `median` | the `.czi`'s own bit depth |
| `mean`, `sum`, `std` | 32-bit floating point, so a sum can't saturate |

The median of an even number of planes is the mean of the middle two, rounded in an integer
image. `std` divides by N − 1, as ImageJ does. Nothing else is done to the pixels: no
background subtraction, contrast stretching or rescaling.

The pixel size is written where `imagej_pixel_size` and ImageJ read it. If the `.czi` has none,
the file has none either, and its status says `uncalibrated`.

The result `T` has one row per `.czi` and method: `Source`, `Method`, `Output`, `NPlanes`,
`NChannels`, `Status` (`written`, `would write`, `skipped` or `failed`) and `Reason`. A bad file
is a `failed` row, and the batch goes on. A `Planes` range or channel that a stack doesn't have
is never clipped: it is a `failed` row in a folder, and an error for a single file.

Tiles are stitched by Bio-Formats, as in Fiji. The slide's label and overview pictures are
ignored. A file is skipped, with the reason, when it isn't one Z stack:

- it has several scenes, or tiles that didn't stitch;
- it has time points, angles, phases or illuminations;
- it has a single plane;
- another `.czi` of the same name would write the same file in `OutputDir`.

Each `.czi` that is projected keeps a provenance record; see [Lab database](Lab-Database).

## InteractiveAffineOverlay

This overlays a foreground image, typically an atlas outline, on a background section. You then
translate, rotate, scale and flip it with the keyboard. Pure-black foreground pixels, or the
foreground's alpha channel, are transparent.

```matlab
ia = InteractiveAffineOverlay("GerbilAtlas_Plate_30.tif", "section.png", scale = 1, thetaDeg = 90);
```

| Key | Action | Ctrl (fine) | Shift (coarse) |
|---|---|---|---|
| Arrow keys | Move 50 px | 10 px | ×5 |
| `,` / `.` | Rotate −/+ 5° | 1° | ×2 |
| `=` or numpad `+` / `-` | Scale ×/÷ 1.2 | 1.025 | step^1.5 |
| `h` / `v` | Flip horizontal / vertical | | |
| `[` / `]` | Lower/raise the upper color limit by 10 | 2 | ×2 |
| `i` | Toggle the position readout | | |
| `m` | Pick a colormap | | |
| `r` | Reset | | |
| `t` | Save the transform (`tx, ty, scale, thetaDeg, flipH, flipV`) to a `.mat` | | |
| `w` | Save a screenshot | | |
| `o` | Save the object to a `.mat` | | |
| `?` | Print this list | | |

Other options: `transBaseStep`, `rotBaseStep`, `scaleBaseStep`, `clim` (default `[0 100]`),
`bgColormap` (default `'bone'`), `ax` (draw into existing axes), `showInfo`.

## InteractiveRotator

```matlab
rot = InteractiveRotator(img);
rot.start();                 % blocks until Enter
out = rot.accept();          % rotated/flipped image; also rot.Angle, rot.Flipped
```

| Key | Action |
|---|---|
| ← / → | Rotate −/+ 1° (Shift 5°, Ctrl 0.1°) |
| ↑ / ↓ | Rotate ±90° |
| `h` / `v` | Flip |
| `r` | Reset |
| Enter | Accept |

Press Enter to finish. Closing the window instead makes `accept()` fail.

## ThresholdAdjuster

This shows an image with the boundaries of `image > threshold` drawn on it. You adjust the
threshold with the arrow keys. The constructor **blocks until you press Enter**.

```matlab
adj = ThresholdAdjuster(img);          % starts at Otsu's threshold
t   = adj.ThresholdOriginal;           % in the image's own units
tn  = adj.Threshold;                   % normalized 0–1
```

| Key | Action |
|---|---|
| ↑ or → | +0.01 |
| ↓ or ← | −0.01 |
| Shift + arrow | step 0.1 |
| Ctrl + arrow | step 0.001 |
| Enter | Finish |

## histologyLabeller

This cuts crops around a list of points, or takes a stack of crops, and pages through them in a
montage so you can assign each one an integer label.

```matlab
L = histologyLabeller(img, XY, ImgB = img2, nUp = 36, halfWidth = 15, halfHeight = 15);
L.showMontage();
% ... label ...
labels = L.subimageLabel;              % one per crop; 0 = unlabelled
```

| Input | Action |
|---|---|
| `0`–`9` | Choose the active label |
| Left-click a tile | Assign the active label |
| Right-click a tile | Assign 0 |
| Enter / Shift+Enter | Next / previous page |
| `q` / `w` | Show image A / image B |
| `=` / `-` | More / less contrast saturation |
| Ctrl + `=` / `-` | Gamma ± 0.05 |
| `g` `m` `n` `z` `d` | Toggle filters: Gaussian, median, non-local means, Wiener, difference-of-Gaussians |
| `c` | Toggle the center marker |
| `t` | Print a count per label |
| `r` | Reset contrast, gamma and filters |
| `?` | Print this list |

Points whose crop leaves the image are dropped. `XY` and `subimageLabel` then hold the remaining
points, so `subimageLabel(i)` belongs to `XY(i,:)`, and the number dropped is printed. Images
must be grayscale, and `ImgB` must cover every kept point.

## organize_images_by_section_gui

```matlab
organize_images_by_section_gui("D:/Scans")
```

This lists the subfolders with their `.czi` counts. Select rows and click **Process**. It asks
before moving. Each `X.czi` is then **moved** into a new subfolder `X/`. A file already in a
folder of its own name is left where it is, and one whose destination already exists is skipped.
The summary is printed in the Command Window.

## straightenLine

```matlab
S = straightenLine(I, x, y, width = 30, align = "top");   % S is width × numel(x) × channels
```

At each point of the polyline `(x, y)` (row vectors), this samples `width` pixels along the
perpendicular. `align` sets where the polyline sits in the output strip: `"center"` (the
default), `"top"` (the polyline is the top edge), or `"bottom"` (the polyline is the bottom
edge). Samples outside the image count as 0. It starts a parallel pool.

## extract_equal_area_profiles

```matlab
[M, d] = extract_equal_area_profiles(I, x, y, height = 5, segmentSpacing = 20, ...
                                     metrics = {'mean'}, visualize = true);
```

This resamples the curve `(x, y)` every `segmentSpacing` pixels. Between each pair of consecutive
points it builds a trapezoid of the given `height` and applies each metric to the pixels inside.
`approach` places the trapezoid centered on the curve (`"middle"`) or to one side (`"above"`,
`"below"`). The last segment may be shorter than the rest, since it covers only the length left
over. A trapezoid that leaves the image is measured on the pixels inside it.

## parabola_offset

```matlab
f = fit(x(:), y(:), "poly2");
[xo, yo, L] = parabola_offset(f, [min(x) max(x)], 0:-100:-500);
```

This returns curves offset from the fit by each distance in the third argument, each resampled to
`n` points (default 200) evenly spaced in arc length, plus their arc lengths.

## straighten_cortex and straighten_cortex2

These are older end-to-end pipelines for one OME-TIFF:

1. rotate interactively (`InteractiveRotator`);
2. threshold interactively (`ThresholdAdjuster`);
3. click a reference point on the surface;
4. fit the cortical surface with a polynomial;
5. extract profiles at fixed depths (`straighten_cortex`) or straighten the whole band
   (`straighten_cortex2`, output `M.data` is depth × position × channel).

```matlab
M = straighten_cortex2("section.ome.tiff", surfaceWindow = [-2000 4000], ...
                       profileWidth = 1000, polyOrder = 4);
```

Options are **name-value arguments**. The `straighten_cortex` help text shows a struct being
passed, which doesn't work.

Before trusting distances from these two:

- `straighten_cortex2` applies `surfaceWindow` in image pixels, measured from the reference
  point, not in µm.
- The resolution both read from the file (`GlobalXResolution`, `GlobalYResolution`) may not be
  µm per pixel, so check the units of `M.x` and `M.y`.
- The last equal-area segment of a profile may be shorter than the rest.

These pipelines need:

- Bio-Formats;
- the Image Processing, Curve Fitting and Parallel Computing toolboxes.

For new work, the [Histology Browser](Histology-Browser) plus [ECM Analysis](ECM-Analysis) path
is the maintained one. See [Troubleshooting and FAQ](Troubleshooting-and-FAQ#known-issues-in-the-older-tools)
for known issues.

## parseBfTiff

```matlab
[img, info, xy_res, nChannels] = parseBfTiff("sample.ome.tiff");
```

`xy_res` is `[GlobalXResolution, GlobalYResolution]` from the file's metadata. Every plane
(Z × C × T) is counted as a channel.
