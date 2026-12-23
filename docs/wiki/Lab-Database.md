# Lab database

Every analysis run keeps a record of what it read, what it wrote, and the code and settings
that produced it. This record is the run's **provenance**. It is saved as a small file next to
the run's outputs, so it is there whether or not the lab database is set up, reachable, or even
installed. When it is, the same record also goes to the lab database
(its client is [CarasLabDB-client](https://github.com/dstolz/CarasLabDB-client)), the lab's shared log of what happened
to every animal and file.

**Nothing an analysis computes or writes depends on the database.** Results are the same
whatever the database's state. A database that is off, unreachable or missing never slows
an analysis down or stops it. The tests check this (see [Testing](#testing) below).

## What is recorded

These runs keep a provenance record:

| Run | Recorded as | Inputs | Outputs |
|---|---|---|---|
| `histdb.saveTracked` (used by `S_ECManalysis` to save the browser export) | `histology_analysis/browser_export` | the values, ROI and surface files of the table's rows | the `.mat` |
| `ecm_attach_project_info(..., SaveTo=)` | `histology_analysis/ecm_attach_project` | the project sheet CSV, `InputFiles` | the saved `full.mat` |
| `ecm_export_for_r` | `histology_analysis/ecm_export_for_r` | the `full.mat` | the profiles and sections CSVs |
| `batch_detect_brain_surface` (not with `DryRun = true`) | `histology_analysis/batch_detect_brain_surface` | the ROI files and images | the surface marks it wrote, the report CSV |
| Saving an ROI edit in the browser | `histology_analysis/roi_edit` | the image measured | the `.roi`, values and surface files |
| ECM Browser **Save plot** / **Save data** | `histology_analysis/ecm_browser_plot` / `_data` | `sourceFiles` of the analysis | the file saved |
| `crop_roi_image` | `histology_analysis/crop_roi_image` | the image, and the `.roi` file and its surface sidecar when the line is given as a file | the crop |
| `make_czi_projections` (not with `DryRun = true`), one per `.czi` | `histology_analysis/make_czi_projections` | the `.czi` | the projections written |
| `combine_values_csv(..., outCSV=)` | `histology_analysis/combine_values_csv` | the values files in the table, the tracker CSV | the combined CSV |

`combine_values_csv` keeps a record only when it writes a file (`outCSV`); the browser's own
combine on **Load** writes none. A combine that stopped before the last file (cancelled, or
an unreadable file with `continueOnError = false`) is recorded as failed, with how many files
the table holds. A crop given its line as a struct keeps the line in the record's
`parameters`, since there is no `.roi` file to name.

A preview is not recorded: `batch_detect_brain_surface(..., DryRun = true)` writes no mark and
keeps no record, and `make_czi_projections(..., DryRun = true)` writes no projection and keeps none. The tests keep nothing in your outbox (see [Testing](#testing)).

Each record is a JSON file in a `.provenance` folder next to the run's first output:
`<folder>\.provenance\<time>_<step>_<id>.json`. Its format is `histology-provenance/1`. A
run with no outputs, or whose output folder can't be written, keeps its record in this
computer's folder for application data:

| Platform | Folder |
|---|---|
| Windows | `%LOCALAPPDATA%\histology_analysis\provenance` |
| macOS | `~/Library/Application Support/histology_analysis/provenance` |
| Linux | `$XDG_DATA_HOME/histology_analysis/provenance`, else `~/.local/share/histology_analysis/provenance` |

Only when none of these can be found is it the temporary folder's
`histology_analysis/provenance`. `histdb.backfill` looks in both.

A record holds:

- `run_id`: becomes the event's id in the database.
- `pipeline_name` and `subject_id`: the subject is set when the run is about one subject.
- `code_version`: the commit, with `-dirty` when there are uncommitted changes.
- `matlab_release`, `host`, `os_user` (the computer's name and the operating-system user, on
  Windows, macOS and Linux alike).
- `db_username`, `person_id`, `person_email`: the database login and person set up on the
  computer that made the run (empty without the client). The run is recorded for that person,
  whoever puts the record in an outbox.
- `started_at`, `finished_at`, `status` and `error`.
- `parameters`: the settings the run used. For an ECM Browser export, these are the view, as
  **Copy code** would write it.
- `record_artifact_id`: the id of the record's own file in the database.
- `inputs` and `outputs`: each file's path, size, time, SHA-256 and `artifact_id`.
  - An input that an earlier record in the `.provenance` folder beside it names as it is now
    (the same SHA-256, or, when it was not hashed, the same size and time) has that record's
    `artifact_id`, so the database links the input to the run that wrote it whichever of the
    two records reaches it first. Any other input has none: nothing is guessed.
  - An output that overwrote a file also has `replaces_sha256`, the hash of the bytes it
    replaced. When the earlier run's record (found by file name and SHA-256, or size and time)
    is in the same `.provenance` folder, it also has `replaces_artifact_id` and
    `replaces_run_id`, so the database records the earlier file as replaced and keeps one
    present file at the path. Without that record nothing is guessed.
  - An output that holds the same bytes an earlier record names for that file has that
    record's `artifact_id`: it is the same file, and the database registers a file's bytes
    once. When several earlier records name the bytes, the first one is used.

Files are hashed as the lab database client hashes them: up to its **HashInProcessMB**
(256 MB unless set otherwise in the Database window) in MATLAB, when the run ends. A larger
output is recorded without its SHA-256, and the client hashes it in a separate process once
the record is kept, so no run waits for it. A larger file that a run writes again at its place
with the size it had is hashed in MATLAB after all, when the hash of the version before is
known: only its bytes say whether it is the same file or a new one that replaces it. A larger
input is recorded without its SHA-256 unless an earlier record names it as it is.

In the lab database each record is one analysis event, recorded by the same rules as the lab's
other programs record theirs:

- its parameters are the whole record, the JSON text of its file;
- its inputs are linked by `artifact_id` where the record has one, else by SHA-256 (when the
  database has that file at that place); any other input is listed in the event as
  unresolved;
- its outputs are the files the run wrote and the record's own file (role `report`, kind
  `run_record`), when the record is in the `.provenance` folder beside them. A record kept in
  the folder for application data is not under a storage root, so its file is not registered.

## When it is sent

Each run's record is kept on this computer, in this program's outbox (`histology_analysis`),
when the run ends. A timer of the client sends what waits, one record at a time, when the
server answers. The timer starts when the histology browser or the ECM Browser opens, and when
a run's record is kept, so a script with no window sends too (`histdb.start()` starts it by
hand; `histdb.flush()` sends at once, after a run). Nothing is sent while
`batch_detect_brain_surface` or `make_czi_projections` runs.

Work done while the database was off can be recorded afterwards, from the records on disk:
`histdb.backfill("D:/GM6001_HISTOLOGY")` puts every record the outbox doesn't hold yet into it.
Running it twice is harmless, from this computer or another: the database writes a record once.

## Turning it on

Set up the database in the Database window, where you enter the server, your login and the
storage roots. Every lab program on the computer shares that setup, one password and one
sender. Open the window from the lamp at the right end of the status bar of the histology
browser or the ECM Browser, from **Help ▸ Lab Database...** in either, with Ctrl+Shift+D in
the histology browser (the key every lab program gives it; the data column is Ctrl+Shift+L
there), or with `histdb.openWindow()`. From then on, each run's record is also kept for the
lab database. The lamp shows the state and how many records wait or need you.

## Records that need you

A held record waits in the outbox, and the lamp says "need you", until a person acts on it in
the Database window. Nothing is lost meanwhile.

- **Storage roots.** A file is registered in the database by its path below a storage root
  (the lab NAS). A record whose files are under no root mapped on this computer is held until
  you map the root.
- **Whose runs.** A record made with the client is recorded for the login it was made under.
  Kept under another login, it is held until that person sends it, or you choose
  **Send as me**. A record made without the client names only the operating-system user.
  `histdb.backfill` keeps yours and leaves out other users' (it says how many);
  `histdb.backfill(folder, Others = true)` keeps those too, as your work.
- **A subject the database does not know** holds its record until it is assigned.

## Working without the client

The client is the submodule `external/CarasLabDB-client` (`git clone --recurse-submodules`,
or `git submodule update --init` in an existing clone). It needs MATLAB R2024b or later with
Database Toolbox. Without it the lamp's place holds a grey button, **Database: not
available**, whose tooltip and click say why, and **Help ▸ Lab Database...** says the same.
The analyses work the same, and each run still keeps its provenance record beside its outputs;
`histdb.backfill` sends those once the client works.

## For developers

The `histdb` package is the only code that talks to the database; its name there is
`histology_analysis`. The client's `INTEGRATING.md`, "One shape for every program", says how
the door, the lamp, the menu entry and the records are to look in every lab program.

- `histdb.available()` loads the client from the submodule and says whether it can be used;
  `[ok, why] = histdb.available()` gives the reason when not: the submodule is not checked
  out, MATLAB is older than R2024b, or another program in the same MATLAB already loaded an
  older client. Programs used together in one MATLAB should have their submodules on the same
  client commit.
- The door has the guide's names: `histdb.start(Parent=)` (the sender), `histdb.suspend()`
  (the pause for a run), `histdb.flush(Budget=)` (send now, after a run, never during one),
  `histdb.lamp(grid, Row=, Column=, Parent=)`, `histdb.openWindow(Parent=)` (the Database
  window), `histdb.recordAnalysis(file)` (this program's one kind of event: it keeps a run's
  provenance record in the outbox as an analysis event, and returns whether it was kept) and
  `histdb.isolate()` (for tests). None of them raises an error; what one could not do is one
  line in the log, `Lab database: the run was not recorded (<reason>).`
- `histdb.Run` makes a run's provenance record and calls `histdb.recordAnalysis` when the run
  finishes; `histdb.backfill` keeps the records left on disk. `histdb.capturing()` is the
  client's answer to whether records are kept here (`labclient.Sync.enabled`).
- The tool's name is `histology_analysis`, the repository's name.

### Testing

`tools\Run-Tests.ps1` runs the test suites in a MATLAB on a hidden desktop, so test windows
never come over yours. Add `-Visible` to watch a run. It exits with 0 when everything passes
and 1 when something fails. The run holds `histdb.isolate()`, so no test reads this computer's
database settings, puts a record in your outbox or starts your sender.

```powershell
tools\Run-Tests.ps1                         # every suite
tools\Run-Tests.ps1 HistdbRunTest           # one suite
tools\Run-Tests.ps1 -WithoutClient          # as on a computer without the client
```

`HistdbInvarianceTest` runs the ECM pipeline with no client, with the database off, with the
server unreachable and with it answering. It checks that the tables, the CSVs for R and the
prepared analysis are the same every time. `HistdbClientTest` checks that records reach the
outbox and are sent once, that a record that cannot be kept costs only a line in the log, and
that an analysis has an input edge to the file it read. `HistdbMissingSubmoduleTest` checks
that a missing submodule turns recording off with a sentence. They use the client's fake
server, so no database is needed. `-WithoutClient` sets `HISTDB_NO_CLIENT=1`, which only the
tests use: it makes `histdb.available()` false, as on a computer without the client.
