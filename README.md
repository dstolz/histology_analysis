# See the [wiki](https://github.com/dstolz/histology_analysis/wiki)

# histology_analysis

MATLAB tools for histology image processing: interactive alignment and thresholding tools,
cortex straightening and profile extraction, crop labeling, the histology section browser,
and the ECM staining analysis app.

Extracted from [`helper_fnc`](https://github.com/dstolz/helper_fnc) so these functions can
be used without pulling in that repository's general-purpose utilities. A handful of
functions that several of the root-level tools call (`colorcet`, `use_fig`,
`use_fig_tiledlayout`, `titlef`, `ylabelf`, `parfor_progress`) are in [tools/](tools/), so the
repository works standalone.

**Documentation:** the [wiki](https://github.com/dstolz/histology_analysis/wiki) has a getting
started guide, a tour of the browser, recipes for common tasks, and troubleshooting. Its source
is in [docs/wiki/](docs/wiki/) and is published to the wiki by `.github/workflows/wiki.yml`.

## Quick start

```sh
git clone --recurse-submodules https://github.com/dstolz/histology_analysis.git c:/src/histology_analysis
```

The submodule `external/CarasLabDB-client` is the lab database client; without it (or with
`git submodule update --init` not run) everything works except sending records to the lab
database.

```matlab
cd c:/src/histology_analysis     % addpath_nogit isn't on the path yet
addpath_nogit(pwd)
```

That adds the whole repository, including `histology_browser/`, `ECM_Analysis/` and `tools/`.
The functions in the table below live at the repository root and several call helpers in
`tools/`, so use `addpath_nogit`, or add both the root and `tools/`. `make_czi_projections`
also needs `histology_browser/`.

## Histology browser

[histology_browser/](histology_browser/) is `HistologyImageBrowser`, a GUI that catalogs
histology section images, overlays the Fiji line ROI and its intensity profile on each one,
and edits the ROI, plus the ingest helpers behind it (`combine_values_csv`,
`build_histology_image_catalog`, the ImageJ `.roi` reader and writer) and the Fiji macro that
produces the measurements. See its [README](histology_browser/README.md).

It was a standalone repository, `dstolz/histology_browser`, until September 2026. Its history
came with it, so `git log -- histology_browser/` reaches back to its first commit.

## ECM Analysis app

[ECM_Analysis/](ECM_Analysis/) is a GUI (`@ECMBrowser`) plus scripts for comparing ECM
staining measurements across groups, tiling, and normalization schemes, with an R export
path (`ecm_export_for_r.m`, `ecm_analysis.R`).

**It depends on [histology_browser/](histology_browser/)** for `combine_values_csv`, which
`addpath_nogit` of the repository root already puts on the path.

## Functions

| File | Summary |
| --- | --- |
| [extract_czi_metadata.m](extract_czi_metadata.m) | Recursively extracts checklist-aligned metadata from `.czi` files into a table, with optional parallel processing and Excel export. |
| [extract_equal_area_profiles.m](extract_equal_area_profiles.m) | Samples image intensity across trapezoidal regions laid out along a curve and returns profile metrics. |
| [histologyLabeller.m](histologyLabeller.m) | Interactive montage browser for labeling image crops or paired image sets. |
| [InteractiveAffineOverlay.m](InteractiveAffineOverlay.m) | Keyboard-driven affine overlay tool for aligning a foreground image onto a background image. |
| [InteractiveRotator.m](InteractiveRotator.m) | Interactive image rotation helper used by other histology workflows. |
| [make_czi_projections.m](make_czi_projections.m) | Projects `.czi` Z stacks (max, min, mean, median, sum, std) to calibrated TIFFs, `<stem>_proj-<method>.tif`, one page per channel. |
| [organize_images_by_section_gui.m](organize_images_by_section_gui.m) | GUI that moves each `.czi` file into a folder of its own name, after asking. |
| [parabola_offset.m](parabola_offset.m) | Computes curves offset from a fitted polynomial, and their arc lengths. |
| [parseBfTiff.m](parseBfTiff.m) | Reads OME-TIFF data through Bio-Formats and returns image channels plus metadata. |
| [runImageJMacro.m](runImageJMacro.m) | Runs a Fiji/ImageJ macro from MATLAB. |
| [straightenLine.m](straightenLine.m) | Resamples an image along a polyline into a straight strip. |
| [straighten_cortex.m](straighten_cortex.m) | End-to-end cortex straightening and profile extraction pipeline for histology OME-TIFF images. |
| [straighten_cortex2.m](straighten_cortex2.m) | Like `straighten_cortex`, but straightens the whole band below the surface, for all channels. |
| [ThresholdAdjuster.m](ThresholdAdjuster.m) | Interactive threshold tuning tool with boundary overlays. |
| [T_HistologyBrainSurface.m](T_HistologyBrainSurface.m) | Script: straightens a folder of projections with `straighten_cortex2`, then plots the results by subject and depth. Its paths are hard-coded. |
| [T_Overlay.m](T_Overlay.m) | Script: overlays a gerbil atlas plate on a section with `InteractiveAffineOverlay`. Its paths are hard-coded. |
| [T_ShowSections.m](T_ShowSections.m) | Script: shows each subject's sections as left and right pairs by atlas plate. Its paths are hard-coded. |

## Dependencies

- MATLAB. Image Processing Toolbox for drawing ROIs and for most of the root tools; Curve Fitting and Parallel Computing toolboxes for the straightening tools.
- Bio-Formats (`make_czi_projections.m`, `parseBfTiff.m`, `straighten_cortex*.m`,
  `extract_czi_metadata.m`, and showing raw `.czi` files in the browser).
- MATLAB R2024b or newer with Database Toolbox, only to send records to the lab database.
- [histology_browser/](histology_browser/) on the MATLAB path for `ECM_Analysis/`.
- R, for `ECM_Analysis/ecm_analysis.R`.

## Tests

`tools\Run-Tests.ps1` runs the test suites locally, in a MATLAB on a hidden desktop. The GitHub
workflow [.github/workflows/tests.yml](.github/workflows/tests.yml) runs the same suites on
Windows and Linux for every pull request.
