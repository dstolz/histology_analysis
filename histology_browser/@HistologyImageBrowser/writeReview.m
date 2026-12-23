function ok = writeReview(obj, uids, updates, description)
%WRITEREVIEW Send one review edit to the tracker and show the result.
% The write puts its result back into the catalog in memory as well as into
% the sheet. Without that the sheet and the table would disagree until the next
% load, and the table is what someone is reading while they work.
%
% The rows are compared with what was loaded before anything is sent. A row
% that now belongs to another section is refused. One whose review state somebody
% has changed since is asked about, and so is one whose Measured cell holds a
% note: the browser shows that section as not measured, so the question is the
% only place the note is seen before it is lost.
%
% A write that failed is reported by what is known of it: nothing was sent, it
% was sent and could not be confirmed, or it may have reached the wrong row.
% The catalog is left as it was in all three cases. Saying what a successful
% write did is left to the caller, which knows what was selected.
%
% Parameters
%   uids: Tracker identifiers of the rows to write.
%   updates: Column and value pairs, as SECTIONTRACKER/UPDATEBYUID takes them.
%   description: What is being written, for the status bar.
%
% Returns
%   ok: True when the write went through and was confirmed.
%
% See also SECTIONTRACKER/UPDATEBYUID, HISTOLOGYIMAGEBROWSER/REVIEWTARGET.

ok = false;

tracker = obj.sheetTracker();

if isempty(tracker)
    obj.setError("No sheet is configured.");
    return
end

expected = loaded_state(obj.Catalog, uids);

tracker.WaitFcn = @(seconds) obj.setBusy( ...
    "Waiting %g s for Google before checking the change ...", seconds);
stopTelling = onCleanup(@() stop_telling(tracker)); %#ok<NASGU>

while true
    obj.setBusy("Writing %s to %d tracker row(s) ...", description, numel(uids));

    try
        report = tracker.updateByUid(uids, updates, expected = expected);
        break
    catch ME
        if ~ismember(string(ME.identifier), ...
                ["SectionTracker:ChangedSinceLoad", "SectionTracker:MeasuredHoldsText"])
            report_failure(obj, ME);
            return
        end
    end

    title = "Replace Notes In Measured";

    if strcmp(ME.identifier, "SectionTracker:ChangedSinceLoad")
        title = "Tracker Changed Since Load";
    end

    choice = obj.confirm( ...
        "Mark " + numel(uids) + " tracker row(s) '" + description ...
        + "' and overwrite what they hold now?" + newline + newline ...
        + ME.message, ...
        title, ["Overwrite", "Cancel"], "Cancel", "Cancel");

    if choice ~= "Overwrite"
        obj.setWarning("The tracker was not changed. Load again (Ctrl+L) to see what it holds now.");
        return
    end

    % What was agreed to is replacing the state just shown, so that is what the
    % next try compares with. A further change in the meantime is asked about
    % again.
    expected = shown_state(tracker, expected);
end

apply_locally(obj, uids, updates, report.UpdatedAt(1));

ok = true;

end

function stop_telling(tracker)
%STOP_TELLING Stop the tracker writing to the status bar.

if isvalid(tracker)
    tracker.WaitFcn = [];
end

end

function expected = loaded_state(catalog, uids)
%LOADED_STATE What the tracker rows held when they were loaded.
% Only what the catalog carries is compared.

expected = table();
fields = string(catalog.Properties.VariableNames);

if height(catalog) == 0 || ~ismember("TrackerUid", fields)
    return
end

[found, rows] = ismember(uids(:), strtrim(string(catalog.TrackerUid)));

if ~any(found)
    return
end

rows = rows(found);
expected.Uid = reshape(uids(found), [], 1);

if ismember("TrackerFilename", fields)
    expected.ImageFilename = string(catalog.TrackerFilename(rows));
end

if ismember("TrackerMeasuredText", fields)
    expected.MeasuredText = string(catalog.TrackerMeasuredText(rows));
end

if ismember("TrackerUpdated", fields)
    expected.LastUpdated = string(catalog.TrackerUpdated(rows));
end

end

function expected = shown_state(tracker, expected)
%SHOWN_STATE The review state the tracker's last read found in those rows.
% What Measured holds has been quoted in the question, so it is also what was
% agreed to be replaced.

present = tracker.column(tracker.UidColumn);
measured = tracker.column(tracker.MeasuredColumn);
stamps = tracker.column(tracker.UpdatedColumn);
fields = string(expected.Properties.VariableNames);

expected.AgreedText = repmat(string(missing), height(expected), 1);

for iRow = 1:height(expected)
    row = find(present == expected.Uid(iRow), 1);

    if isempty(row)
        continue
    end

    expected.AgreedText(iRow) = measured(row);

    if ismember("MeasuredText", fields)
        expected.MeasuredText(iRow) = measured(row);
    end

    if ismember("LastUpdated", fields)
        expected.LastUpdated(iRow) = stamps(row);
    end
end

end

function report_failure(obj, ME)
%REPORT_FAILURE Say what is known about a write that did not go through.

switch ME.identifier
    case "SectionTracker:WriteUnconfirmed"
        title = "Change Not Confirmed";
        text = "The change was sent but could not be confirmed. Load again " ...
            + "(Ctrl+L) to see what the sheet holds. " + ME.message;

    case "SectionTracker:WriteMisplaced"
        title = "Change May Be In The Wrong Row";
        text = "The change may have reached the wrong row. " + ME.message;

    otherwise
        title = "Tracker Not Updated";
        text = "The tracker was not changed: " + ME.message;
end

obj.setError("%s", text);
uialert(obj.Fig, text, title);

end

function apply_locally(obj, uids, updates, stamp)
%APPLY_LOCALLY Mirror a successful write onto the catalog already in memory.
% Only the columns just written are touched, and the table is patched in place
% rather than rebuilt, so the selection someone is working through does not
% jump back to the top under them.

for iPair = 1:2:numel(updates)
    columnName = string(updates{iPair});
    value = string(updates{iPair + 1});

    if columnName == SectionTracker.MeasuredColumn
        assign(obj, uids, "Measured", SectionTracker.isMeasured(value));
        assign(obj, uids, "TrackerMeasuredText", value);
    end
end

% The next write compares with this one's time stamp, not with the one loaded.
if ismember("TrackerUpdated", string(obj.Catalog.Properties.VariableNames))
    assign(obj, uids, "TrackerUpdated", stamp);
end

obj.refreshReviewColumns();

end

function assign(obj, uids, columnName, value)
%ASSIGN Write one value into every catalog and view row carrying these UIDs.

obj.Catalog = assign_in(obj.Catalog, uids, columnName, value);
obj.View = assign_in(obj.View, uids, columnName, value);

end

function T = assign_in(T, uids, columnName, value)
%ASSIGN_IN Set one column of whichever rows carry these identifiers.

if height(T) == 0 || ~all(ismember(["TrackerUid", columnName], string(T.Properties.VariableNames)))
    return
end

rows = ismember(strtrim(string(T.TrackerUid)), uids);

if ~any(rows)
    return
end

T.(char(columnName))(rows) = value;

end
