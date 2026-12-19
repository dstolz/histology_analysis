# CLAUDE.md

MATLAB tools for histology image processing (see README.md): the histology section browser
(`histology_browser/`), the ECM staining analysis (`ECM_Analysis/`), and root-level tools. The
wiki pages are in `docs/wiki/` and are published to the GitHub wiki by `.github/workflows/wiki.yml`;
edit them there, never on the wiki itself.

## Lab database

This program records to the lab database through the submodule
`external/CarasLabDB-client` (https://github.com/dstolz/CarasLabDB-client).
Before changing anything about it, read `external/CarasLabDB-client/INTEGRATING.md`.

- The server repository `CarasLabDB` is never used here: not as a submodule,
  not as a path, not as a copy, not as a folder to look for. Do not add it.
- All calls to the client are in the package `+histdb`. Its name in the database is
  `histology_analysis`. No other code here names `labclient`.
- No SQL, table names or connection code in this repository.
- Recording never raises an error, opens a dialog or waits for the server, and
  nothing is sent while a run or an acquisition is going.
- Never edit files under `external/CarasLabDB-client`. A missing feature is a
  pull request there; then move the submodule.
- Run `python external/CarasLabDB-client/tools/check_integration.py .` before
  you finish.
- The door, the lamp, the menu entry, the wording and the records follow
  "One shape for every program" in `INTEGRATING.md`, so every lab program
  looks and reads alike.

How it is built here:

- `histdb.available` loads the client with `useLabClient(14)` and registers the tool; it is false
  (with a sentence, its second output) when the submodule is not checked out, MATLAB is older than
  R2024b, or `HISTDB_NO_CLIENT=1`. Everything else in `histdb` does nothing when it says false.
- The door has the guide's names: `available`, `start`, `suspend`, `flush`, `lamp`, `openWindow`,
  `recordAnalysis` (this program's record<What>) and `isolate`. None of them throws; what one
  could not do is one line in the log, `Lab database: the run was not recorded (<reason>).`
- `histdb.Run` writes a provenance record (`histology-provenance/1`) beside the outputs whether or
  not the client is here; `histdb.recordAnalysis` turns a record file into an analysis event in the
  outbox, and `histdb.backfill` keeps records that were written while the client was off. A
  preview (`batch_detect_brain_surface(..., DryRun = true)`) has no run and no record.
- Both `addpath_nogit.m` files keep the submodule out of the path; do not `genpath` the repository
  without that exclusion.
- The lamp (`histdb.lamp`) is at the right end of the status bar of both apps, in a 190 px
  column, and **Help ▸ Lab Database...** opens the Database window in both (neither has a File
  menu). In the histology browser Ctrl+Shift+D opens it too; its data column is Ctrl+Shift+L. The
  ECM Browser has no keyboard shortcuts.
- The wiki page is `docs/wiki/Lab-Database.md`, "Lab database", with the guide's sections in
  the guide's order.
- The sender starts with the lamp and when a
  run's record goes to the outbox (`histdb.start`). An output with the bytes an earlier record
  names for that file takes that record's `artifact_id`; `earlierOutput` returns the earliest
  record of the bytes, the one whose artifact the database holds.
- A record names the login it was made under (`db_username`, `person_id`, `person_email`), and
  `histdb.recordAnalysis` records it for that login. Everything in the bundle's record comes from the
  record file, never from the computer that keeps it (its digest must be the same everywhere).
- The event follows the client's rules as `ephys_analysis` (`pipeline/LabCapture.m`) does:
  `parameters_json` is the record file's text; an input carries the `artifact_id` an earlier
  record beside it gave the file (by SHA-256, or size and time when unhashed), else its SHA-256;
  the record's own file is an output (`report` / `run_record`, `record_artifact_id`) when it is
  beside the outputs; files are hashed in MATLAB up to `labclient.Hasher.limitBytes`
  (`Run.hashLimitBytes`), larger outputs by the client out of process (started at once), and a
  larger output rewritten at its place with the same size is hashed when the old hash is known.
- The analyses must give the same results with and without the client (`HistdbInvarianceTest`).

## Tests

`tools\Run-Tests.ps1` runs the suites in MATLAB on a hidden desktop (`-Visible` to watch,
`-WithoutClient` for HISTDB_NO_CLIENT=1). Tests use the client's `FakeBackend` and temporary
stores (`tests/histdb_test_client.m`), never a real server or the user's settings.
`run_histology_tests` holds `histdb.isolate()` for the whole run, so a test that runs an analysis
or opens an app cannot use them either.
