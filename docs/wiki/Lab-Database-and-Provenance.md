# Lab Database and Provenance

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
| `batch_detect_brain_surface` | `histology_analysis/batch_detect_brain_surface` | the ROI files and images | the surface marks it wrote, the report CSV |
| Saving an ROI edit in the browser | `histology_analysis/roi_edit` | the image measured | the `.roi`, values and surface files |
| ECM Browser **Save plot** / **Save data** | `histology_analysis/ecm_browser_plot` / `_data` | `sourceFiles` of the analysis | the file saved |

Each record is a JSON file in a `.provenance` folder next to the run's first output:
`<folder>\.provenance\<time>_<step>_<id>.json`. Its format is `histology-provenance/1`. A
run with no outputs, or whose output folder can't be written, keeps its record in
`%LOCALAPPDATA%\histology_analysis\provenance`.

A record holds:

- `run_id`: becomes the event's id in the database.
- `pipeline_name` and `subject_id`: the subject is set when the run is about one subject.
- `code_version`: the commit, with `-dirty` when there are uncommitted changes.
- `matlab_release`, `host`, `os_user`.
- `db_username`, `person_id`, `person_email`: the database login and person set up on the
  computer that made the run (empty without the client). The run is recorded for that person,
  whoever puts the record in an outbox.
- `started_at`, `finished_at`, `status` and `error`.
- `parameters`: the settings the run used. For an ECM Browser export, these are the view, as
  **Copy code** would write it.
- `inputs` and `outputs`: each file's path, size, time and SHA-256. An output that
  overwrote a file also has `replaces_sha256`, the hash of the bytes it replaced. When the earlier run's record (found by file name and SHA-256) is in the same `.provenance` folder, it also has
  `replaces_artifact_id` and `replaces_run_id`, so the database records the earlier file as
  replaced and keeps one present file at the path. Without that record nothing is guessed.
  An output that holds the same bytes an earlier record names for that file has that record's
  `artifact_id`: it is the same file, and the database registers a file's bytes once. When
  several earlier records name the bytes, the first one is used.

## Sending records to the lab database

The `histdb` package is the only code that talks to the database. It uses the client every lab
toolbox on a computer shares, held here as the submodule `external/CarasLabDB-client`
(`git clone --recurse-submodules`, or `git submodule update --init` in an existing clone). All
toolboxes on a computer share one setup, one password and one sender; this program's records
wait in its own outbox, named `histology_analysis`.

- **Loading the client.** `histdb.available()` loads it from the submodule and says whether it
  can be used; `[ok, why] = histdb.available()` gives the reason when not: the submodule is not
  checked out, MATLAB is older than R2024b (the client also needs Database Toolbox), or another
  program in the same MATLAB already loaded an older client. Programs used together in one
  MATLAB should have their submodules on the same client commit.
- **Turning it on.** Set up the database in the shared Database window, where you enter the
  server, your login and the storage roots. Open it from the lamp at the right of the status
  bar of the histology browser or the ECM Browser, from **Help ▸ Lab Database...** (histology
  browser) or **Data ▸ Lab Database...** (ECM Browser), or with `histdb.openWindow()`. From
  then on, each run's record also goes to the outbox.
- **Sending.** A timer of the client sends what waits, one record at a time, when the server
  answers. It starts when one of the two windows opens, and when a run puts a record in the
  outbox, so a script with no window sends too (`histdb.start()` starts it by hand). Nothing
  is sent while `batch_detect_brain_surface` runs. The lamp shows the state and how many
  records wait or need you.
- **Runs made before that.** Records kept while the database was off, or before the client
  could be used, are still on disk. `histdb.backfill("D:/GM6001_HISTOLOGY")` puts every one
  the outbox doesn't hold yet into it. Running it twice is harmless, from this computer or
  another: the database writes a record once.
- **Whose runs.** A record made with the client is recorded for the login it was made under.
  Queued from another login, it waits in the outbox until that person sends it, or you choose
  **Send as me** in the Database window. A record made without the client names only the
  Windows user. `histdb.backfill` queues yours and leaves out other users' (it says how many);
  `histdb.backfill(folder, Others = true)` queues those too, as your work.
- **Storage roots.** A file is registered in the database by its path below a storage root
  (the lab NAS). A record whose files are under no root mapped on this computer waits in the
  outbox until you map the root in the Database window.

## Testing

`tools\Run-Tests.ps1` runs the test suites in a MATLAB on a hidden desktop, so test windows
never come over yours. Add `-Visible` to watch a run. It exits with 0 when everything passes
and 1 when something fails.

```powershell
tools\Run-Tests.ps1                         # every suite
tools\Run-Tests.ps1 HistdbRunTest           # one suite
tools\Run-Tests.ps1 -WithoutClient          # as on a computer without the client
```

`HistdbInvarianceTest` runs the ECM pipeline with no client, with the database off, with the
server unreachable and with it answering. It checks that the tables, the CSVs for R and the
prepared analysis are the same every time. `HistdbClientTest` checks that records reach the
outbox and are sent once. Both use the client's fake server, so no database is needed.
