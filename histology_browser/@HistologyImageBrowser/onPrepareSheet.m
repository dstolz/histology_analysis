function onPrepareSheet(obj)
%ONPREPARESHEET Add the columns that let the browser write to the tracker.
% This is the only action in the browser that changes the shape of a document
% other people maintain, so it says exactly what it will do and waits to be
% told to go ahead. What it does is additive: up to three columns on the right,
% and an identifier in each row that names a section and has none. No existing
% cell is touched.
%
% See also SECTIONTRACKER/ENSURESCHEMA, HISTOLOGYIMAGEBROWSER/ONCONFIGURESHEET.

tracker = obj.sheetTracker();

if isempty(tracker)
    obj.setWarning("No sheet is configured.");
    return
end

if obj.SheetCredentials == ""
    obj.setError("Writing to the sheet needs a service account key file.");
    uialert(obj.Fig, ...
        "Choose a service account key file under Dataset > Google Sheet " + ...
        "Tracker > Configure before preparing the sheet.", "No Key File");
    return
end

obj.setBusy("Checking the '%s' tab ...", obj.SheetTab);

try
    planned = tracker.ensureSchema(dryRun = true);
catch ME
    obj.setError("Could not read the sheet: %s", ME.message);
    uialert(obj.Fig, ME.message, "Sheet Not Read");
    return
end

if isempty(planned.columnsAdded) && planned.uidsAssigned == 0
    text = "The '" + obj.SheetTab + "' tab is already prepared; nothing to change.";
    left = describe_left_alone(planned);

    if isempty(planned.sharedUids)
        obj.setSuccess("%s", strjoin([text, left], " "));
    else
        obj.setWarning("%s", strjoin([text, left], " "));
    end

    return
end

choice = obj.confirm(describe_plan(obj.SheetTab, planned), ...
    "Prepare Sheet for Writing", ["Prepare Sheet", "Cancel"], "Cancel", "Cancel");

if choice ~= "Prepare Sheet"
    obj.setStatus("The sheet was left as it was.");
    return
end

obj.setBusy("Preparing the '%s' tab ...", obj.SheetTab);

tracker.WaitFcn = @(seconds) obj.setBusy( ...
    "Waiting %g s for Google before checking the change ...", seconds);
stopTelling = onCleanup(@() stop_telling(tracker)); %#ok<NASGU>

try
    report = tracker.ensureSchema();
catch ME
    text = describe_failure(ME);
    obj.setError("%s", text);
    uialert(obj.Fig, text, "Sheet Not Prepared");
    return
end

obj.refreshDatasetMenu();

obj.pushStatus("success", "%s", describe_result(obj.SheetTab, report));

end

function stop_telling(tracker)
%STOP_TELLING Stop the tracker writing to the status bar.

if isvalid(tracker)
    tracker.WaitFcn = [];
end

end

function text = describe_plan(sheetTab, planned)
%DESCRIBE_PLAN Say what is about to change, before anything does.

parts = "Change the '" + sheetTab + "' tab? This will:";

if ~isempty(planned.columnsAdded)
    parts(end+1) = "  - Add " + strjoin("'" + planned.columnsAdded(:)' + "'", " and ") ...
        + " as new columns on the right.";
end

if planned.uidsAssigned > 0
    parts(end+1) = "  - Give an identifier to " + planned.uidsAssigned + " row(s).";
end

parts(end+1) = "";

for note = describe_left_alone(planned)
    parts(end+1) = note; %#ok<AGROW>
end

parts(end+1) = "No existing cell is changed. Google Sheets keeps version " + ...
    "history, so this can be undone from File > Version history.";

text = strjoin(parts, newline);

end

function text = describe_result(sheetTab, report)
%DESCRIBE_RESULT Say what actually changed.

parts = strings(1, 0);

if ~isempty(report.columnsAdded)
    parts(end+1) = "added " + strjoin(report.columnsAdded(:)', " and ");
end

if report.uidsAssigned > 0
    parts(end+1) = "identified " + report.uidsAssigned + " row(s)";
end

if isempty(parts)
    text = "The '" + sheetTab + "' tab needed no changes.";
    return
end

text = "Prepared the '" + sheetTab + "' tab: " + strjoin(parts, ", ") + ".";

% The catalog in memory was joined before the identifiers existed, so nothing
% in it can be reviewed until it is loaded again.
text = strjoin([text, "Load again (Ctrl+L) before reviewing.", ...
    describe_left_alone(report)], " ");

end

function notes = describe_left_alone(report)
%DESCRIBE_LEFT_ALONE What in the tab was found and is not changed here.

notes = strings(1, 0);

if report.rowsWithoutFilename > 0
    notes(end+1) = report.rowsWithoutFilename + ...
        " row(s) have no Image Filename and are left alone.";
end

if ~isempty(report.sharedUids)
    notes(end+1) = numel(report.sharedUids) + " row(s) share an identifier, " ...
        + "usually because a row was copied, and cannot be written to: " ...
        + SectionTracker.listSome(report.sharedUids, ", ", ...
            "Rows that share an identifier:") ...
        + ". Clear the Row UID of each copy, then run this again.";
end

end

function text = describe_failure(ME)
%DESCRIBE_FAILURE Say what is known about a preparation that did not finish.
% Columns are added before identifiers are, so a failure at the second step
% leaves the first one done.

switch ME.identifier
    case "SectionTracker:WriteUnconfirmed"
        text = "Changes were sent to the sheet but could not be confirmed. " ...
            + "Run this again to see what is left to do. " + ME.message;

    case {'SectionTracker:WriteMisplaced', 'SectionTracker:UidWriteFailed'}
        text = "Preparing the sheet went wrong partway. " + ME.message;

    otherwise
        text = "Preparing the sheet stopped before it was finished: " + ME.message;
end

end
