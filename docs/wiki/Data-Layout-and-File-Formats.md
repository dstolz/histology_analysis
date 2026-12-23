# Data Layout and File Formats

The browser doesn't need a database or an index file. It scans a **root folder** recursively and
builds its catalog from what it finds there. This page describes what it looks for.

## What goes in the root folder

For each acquisition, the browser recognizes:

| File | Written by | Role |
|---|---|---|
| `<stem>.czi` | microscope | Raw rendition. Displaying it needs Bio-Formats. |
| `<stem>_proj.tif` | your export | Projection. This is the default rendition and the one profiles are measured from. |
| `<stem>_proj-max.tif`, `_proj-sum.tif`, ... | [`make_czi_projections`](Image-Processing-Tools#make_czi_projections) | Projection that names its method. The browser leaves it out of the catalog. |
| `<stem>_mid.tif` | your export | Mid-plane rendition (optional). |
| `<stem>_composite.png` | your export | Composite rendition (optional). |
| `<stem>_proj_roi.roi` | Fiji macro or browser | The line ROI, in ImageJ's binary `.roi` format. |
| `<stem>_proj_values.csv` | Fiji macro or browser | The intensity profile measured along that line. |
| `<stem>_proj_roi_surface.json` | browser, `batch_detect_brain_surface` | Where the brain surface sits on that line (optional). |
| `.roi_backup/<file name>.<yyyymmddTHHMMSS>.bak` | browser | Versions replaced by a save or an undo, and the files of removed ROIs. The browser and the combine do not list them. To restore one, move it out and take the time and `.bak` off its name. |
| `.provenance/` | browser and functions that write files | Records of how the files beside them were made; see [Lab database](Lab-Database). |
| `<name>_roiCropped.tif` | `crop_roi_image` | A crop to a line's band, with the extension of the image it was cut from. Not cataloged. |

Any of the three exported renditions can be `.tif`, `.tiff` or `.png`; the scan looks for all
three extensions.

A folder per subject, and optionally a folder per section inside it, is typical. Only the file
names matter, though; the folder structure doesn't. The synthetic dataset from
`make_test_dataset` shows a realistic layout:

```
<root>/
├── Trackers - Sections.csv
├── SUBJ-ID-1174/
│   ├── SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1/
│   │   ├── SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_proj.tif
│   │   ├── SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_mid.tif
│   │   ├── SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_composite.png
│   │   ├── SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_proj_roi.roi
│   │   └── SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_proj_ACxvalues.csv
│   └── ...
└── SUBJ-ID-2087/
    └── ...
```

## Filename convention

The built-in convention is:

```
SUBJ-ID-<n><SampleID>_<Section>_<Hemi>_<Stain>_<Z>_<Date>_<ImageNumber>
```

For example, `SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1` parses as:

| Field | Value |
|---|---|
| SubjectID | `SUBJ-ID-1174` |
| SampleID | `IHC_ECM26A260608S1` |
| SectionID | `1A` |
| Hemisphere | `L` |
| Stain | `WFA-PV` |
| ZPlane | `Z3` |
| DateCode | `260616` |
| ImageNumber | `1` |

The name is parsed from the right, so `SampleID` may itself contain underscores. An ROI label may
follow `_proj`, `_mid` or `_composite`.

**Names that don't match are still cataloged and browsable.** They show `unparsed name` in the
Status column, and the status bar counts them.

### Using a different naming scheme

Use **Dataset > Filename Pattern** in the browser. You can describe your scheme as either:

- **a regular expression with named tokens**, for example
  `^(?<SubjectID>[^_]+)_(?<SectionID>[^_]+)_(?:[^_]+)_(?<Stain>[^_]+)$`. An unnamed `(?:...)`
  group skips a field.
- **a token list**: a delimiter plus field names in order, with `-` for a field to ignore.

A live preview shows what your pattern extracts from the files in the loaded dataset. Click
**Apply**, then load the dataset again. These
tokens become catalog columns: `SubjectID`, `SampleID`, `SectionID`, `Hemisphere`, `Stain`,
`ZPlane`, `DateCode`, `ImageNumber`, `Protocol`, `Series`. Other token names are parsed and
previewed, but not cataloged. Tokens named exactly `stem`, `roi`, `variant` or `isValid` are
refused, because the parser uses those names; `ROI` is fine. End a pattern with `$`, so that a
field such as `mid` inside a name is not taken for a rendition marker.

The `_proj`, `_mid`, `_composite`, `_roi` and `_values` suffixes are stripped before your pattern
runs, and you can't change them. Rendition discovery depends on them.

From a script:

```matlab
info = parse_histology_filename(name, pattern = "^(?<SubjectID>[^_]+)_...");
C = build_histology_image_catalog(root, filenamePattern = "^(?<SubjectID>[^_]+)_...");
S = combine_values_csv(root, filenamePattern = "^(?<SubjectID>[^_]+)_...");
```

## Several ROIs on one section

A section can carry more than one line, one per region measured. The two sidecars of a line are
tied together by a label in their filenames:

```
<stem>_proj_roi.roi        <stem>_proj_values.csv        first ROI  (key A)
<stem>_proj_B_roi.roi      <stem>_proj_B_values.csv      second ROI (key B)
<stem>_proj_C_roi.roi      <stem>_proj_C_values.csv      third ROI  (key C)
```

- The first ROI has **no label**. That keeps datasets measured before multi-ROI support readable
  unchanged.
- **Keys are letters.** To give them meaningful names (A = `ACx`, B = `S1`), use **Name ROIs...**
  in the browser. Names are stored as a MATLAB preference, so no file is renamed.
- **The Fiji macro names both files after the region.** The values suffix `_ACx_values` gives
  `_proj_ACx_values.csv` and `_proj_ACx_roi.roi`; the suffix must end in `values`.
- **Mismatched names are paired when there is no doubt.** Older runs of the macro wrote every line
  as `_proj_roi.roi`. An unlabelled `.roi` that has no profile of its own is paired with a profile
  that has no `.roi` of its own, if there is exactly one such profile. So `_proj_roi.roi` beside
  `_proj_ACxvalues.csv` reads as one ROI keyed `ACx`. **Add ROI** on that section starts at `B`,
  because `_proj_roi.roi` is the file key `A` would use. With several such profiles the line is
  given to none of them.
- **One key, one pair.** When two files claim the same key, the projection's file is used, then,
  among files of one rendition, the one whose label matches, then the one in the section's own
  folder. The others are not counted as profiles.
- **The two files of an ROI share one rendition and label.** When one is missing, the browser
  names it after the one that is there (`_mid_roi.roi` gets `_mid_values.csv`). A new ROI on a
  section with no projection is named for the image measured. A second ROI on a raw image keeps
  the `_proj_B_` name, and the browser says so.
- Files left out or not paired are named in the catalog's `PairingNote` (the **Pairing** column).

## `*values.csv`: the profile

```
distance_pixel_index,intensity
0.0000,112.4
...
```

This is one row per sample along the line. The first column is in **calibrated units** (µm) when
the image is calibrated, despite its name. Metric units in the image are converted to µm. An image
whose only scale is a default 72, 96, 150 or 300 dpi tag is treated as uncalibrated. The browser's
`write_values_csv` writes this header. The two columns must be exactly these: the combine reports a
file with other columns and leaves it out.

The file holds **channel 1** only. The browser measures the other channels from the projection when
it plots or exports them (see
[Profiles](Histology-Browser#5--profiles-intensity-along-each-line)).

## `*_roi_surface.json`: the brain surface mark

This file is written when you **Save ROI** with a surface mark on the line, when the browser places
a new line and finds a surface on it, and by `batch_detect_brain_surface`:

```json
{
  "version": 1,
  "surfaceOffsetPx": 143.2,
  "x1": 512.0, "y1": 88.0, "x2": 640.5, "y2": 1320.0,
  "source": "auto",
  "written": "2026-09-01 14:03:22"
}
```

- `surfaceOffsetPx` is the distance **in pixels from the line's start point** to the surface.
- `source` is `auto` (from **Detect**) or `manual` (placed or dragged by hand).
- The endpoints are the line the mark was placed against. A mark whose endpoints differ from the
  `.roi` by more than a pixel belongs to an earlier line: it is not used, and the file is left on
  disk.
- Clearing a mark and saving **removes** the file rather than writing an empty one. The old
  version is kept in `.roi_backup`.

*(The numeric values above are placeholders showing the shape of the file.)*

## The section tracker

This is a spreadsheet with one row per section image. It is joined onto the catalog through its
`Image Filename` column. The columns the browser reads are listed on the
[Section Tracker](Section-Tracker#columns-the-browser-uses) page.

## What the browser and the export write

The catalog has these columns besides the name fields: `NSurfaceMarks` (**Surf**), how many ROIs
have a surface mark file; `PairingNote` (**Pairing**); `TrackerMatch` (**TrackerRow**), `exact`,
`prefix`, `ambiguous` or empty; `TrackerShare`, how many sections share the tracker row;
`TrackerMeasuredText`, the tracker's `Measured` cell as typed; and `AtlasPlateText`, the plate as
typed (`AtlasPlate` is NaN when that is not a plain number).

The columns of the exported table and CSV files are listed on the
[Histology Browser](Histology-Browser#exporting) page.
