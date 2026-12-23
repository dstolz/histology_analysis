# Section Tracker

The section tracker is a spreadsheet with one row per section image. It holds what the file name
can't: the atlas plate, slide, notes, laser power, and whether the section has been measured.
The browser joins it onto the catalog by file name.

## Three ways to connect it

| Source | Setup | Always current? | Can the browser write to it? | Launch option |
|---|---|---|---|---|
| **CSV export** | None | No, it's a snapshot | No | `metadataCSV = "path/to/Trackers - Sections.csv"` |
| **Published Google Sheet** | One click in Sheets | Yes (Google caches for a few minutes) | No | `publishedUrl = "https://docs.google.com/.../pub?gid=...&single=true&output=csv"` |
| **Google Sheets API** | Service account key | Yes | **Yes**: Measured | `sheetUrl = "...", sheetCredentials = "key.json"` |

When several are set, the browser tries the Sheets API first, then the published sheet, then the
CSV, and uses the first it can read. If a source cannot be read, the load goes on with the next one
and says so; the others stay configured as fallbacks. The status bar tells you which one a load
used. Without the Google Sheet, reviews cannot be written.

You can also set each source from the **Dataset** menu instead of the launch call. A source named
in the launch call is used for that session and not saved; choose it under **Dataset** to keep it.

## Columns the browser uses

The header row is **searched for**, so title or blank rows above it are fine.

| Tracker column | Catalog / export column |
|---|---|
| `Image Filename` | the join key; see below |
| `Atlas Plate #` | `AtlasPlate` (numeric) |
| `Content` | `Content` |
| `Hemisphere` | `Hemisphere`, only when the file name does not give one |
| `Slide #` | `Slide` |
| `Slice ID` | `SliceID` |
| `Image Date` | `ImageDate` |
| `Laser power` | `LaserPower` |
| `Processing ID` | `ProcessingID` |
| `Notes` | `Notes` (also searched by the Look Up box) |
| `Row UID`, `Last Updated`, `Measured` | added by **Prepare Sheet for Writing**; see below |

**How rows are matched.** The value in `Image Filename`, for example
`SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1_proj.tif`, is matched to the catalog by
filename stem. An exact match wins. Without one, a tracker entry that is the start of the image's
name, up to a `_`, matches. If two rows match an image, neither is used: its tracker columns stay
blank and the load says so. Several images can share one row. Add the **TrackerRow** column to see
how each section matched. Writing uses the stricter `Row UID`.

## Option A: CSV export

In Google Sheets: **File > Download > Comma-separated values**, on the tracker tab. Then:

```matlab
launch_histology_browser(root, metadataCSV = "D:/Data/Trackers - Sections.csv")
```

or use **Dataset > Tracker CSV:**. Export again whenever the sheet changes.

## Option B: Published sheet (read-only, no credentials)

1. In the sheet: **File > Share > Publish to web**.
2. Choose **the tracker tab** (not "Entire document") and **Comma-separated values (.csv)**.
   Click **Publish**.
3. Paste the link into **Dataset > Published Sheet**. The link is test-downloaded immediately,
   so a bad link is reported while the dialog is still open.

Keep **"Automatically republish when changes are made"** checked, which is the default.

> **Privacy.** Publishing exposes **that one tab** to anyone who has the link. The link isn't
> indexed or guessable, but it isn't access-controlled either. **Do not** set the whole file to
> "anyone with the link can view" instead: that would expose every tab, including subject
> records.

An ordinary `/edit` link is refused, and the browser says what to paste instead.

## Option C: Reading and writing over the Sheets API

Only this route lets the browser write the Measured flag back.

> **Before starting.** This needs a Google Cloud **service account key**. Creating a Cloud
> project under a `umd.edu` account is blocked by organization policy. Unless that changes, or
> you get a key from a project outside that policy, use Option B.

### One-time setup

1. In the [Google Cloud console](https://console.cloud.google.com), create or pick a project and
   enable the **Google Sheets API**.
2. Go to **IAM & Admin > Service Accounts** and create a service account. It needs no project
   roles.
3. On that account, choose **Keys > Add key > Create new key > JSON**. Save the file **outside
   the repository**. Anyone holding it has the account's access.
4. **Share the spreadsheet** with the account's `client_email`: **Viewer** to read, **Editor**
   to write.
5. In the browser, open **Dataset > Google Sheet Tracker > Configure...** and enter the
   spreadsheet URL, the tab name (default `Sections`), and the key file. **Test Connection**
   checks that the tab can be read. It does not check write access.

### Enabling write-back

Choose **Dataset > Google Sheet Tracker > Prepare Sheet for Writing...**. It tells you what it
will add and waits for your confirmation. It only **adds** columns and never changes existing
cells. You can undo it from the sheet's version history. Load the dataset again (**Ctrl+L**)
afterwards. Rows with no `Image Filename` get no identifier. Rows that share one, usually because a
row was copied, are listed: clear the copy's `Row UID` and prepare again.

| Column | Purpose |
|---|---|
| `Row UID` | A stable ID for each row that survives sorting, filtering and edits. Managed by the browser; don't edit by hand. |
| `Last Updated` | UTC timestamp of the browser's last write to the row. Managed by the browser. |
| `Measured` | `yes` or blank. You set it in the browser with **Ctrl+M**. `y`, `true`, `1`, `x` and `done` also read as yes. Other text, `no` and `FALSE` included, is treated as a note, and the browser asks before replacing it. |

### How writes stay safe

- **Rows are found by `Row UID`, never by row number.** Row numbers change when someone sorts or
  inserts rows.
- **Every write to a row reads the tab twice first**, and is not sent if the rows or cells to be
  written changed in between (`SectionTracker:ChangedBeforeWrite`). It then reads the tab back and
  checks what each row holds and that the columns have not moved. If values landed in the wrong
  cells you get `SectionTracker:WriteMisplaced`: the cells written over are put back once to what
  they held at the time given (UTC), checked by row identity, and any that could not be are named.
  Only values are put back, not formatting, links or formulas. `SectionTracker:WriteUnconfirmed`
  means the write was sent but could not be confirmed: load again. A script that passes
  `verify = false` gets one read before the write and no check after it.
- **The browser asks before overwriting** a review changed in the sheet since you loaded, and any
  text in `Measured` other than a yes. The question quotes the text.
- **Writes stop, rather than guess,** when:
  - criteria match nothing, or not the number of rows you said with `expected`;
  - a UID is missing or duplicated;
  - the row now belongs to another `Image Filename`;
  - you try to write to `Row UID`, `Last Updated`, or a column that doesn't exist;
  - the value is a number. Pass text;
  - another write is still going (`SectionTracker:Busy`).
- **Sections that cannot be written to are skipped:** those with no tracker row, those whose row
  has no identifier (run **Prepare Sheet for Writing**, then load again), and those several rows
  match. The status bar says how many and why.

### From the command line

```matlab
tracker = SectionTracker(url, "C:/keys/histology-sheets.json");
tracker.ensureSchema();                                  % safe to run any time

idx = tracker.findRows({"Hemisphere", "L", "Content", "DAPI"});
disp(tracker.Table(idx, :))

tracker.updateRows( ...
    {"Image Filename", "SUBJ-ID-896_2A_L_DAPI_Z1_250408_1"}, ...
    {"Notes", "Profile remeasured"}, expected = 1);
```

`findRows` also accepts a function handle as the criterion:
`tracker.findRows({"Atlas Plate #", @(v) str2double(v) > 20})`.

### Notes

- **Tokens.** Access tokens last an hour and are cached in memory.
- **JVM.** Signing uses Java (`java.security`), so MATLAB must not be started with `-nojvm`. The
  GUI needs the JVM anyway.
- **Waiting for Google.** When Google's per-minute limit is reached while a write is being
  checked, the browser waits 5 and then 15 seconds, or as long as Google asks if that is no more
  than 30. The status bar says so.
- **Everything arrives as text**, from the CSV too. An atlas plate that is not a plain number is
  kept as text and not used as a plate.
