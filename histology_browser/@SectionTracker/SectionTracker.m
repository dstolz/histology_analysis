classdef SectionTracker < handle
    %SECTIONTRACKER Read and write the section tracker held in a Google Sheet.
    %
    %   tracker = SectionTracker(sheetUrl, credentialsPath)
    %   tracker = SectionTracker(sheetUrl, credentialsPath, sheetName = "Sections")
    %
    % The tracker is a tab in a spreadsheet several people edit by hand. That
    % single fact shapes everything here.
    %
    % Rows are addressed by what is in them, never by where they are. A sheet
    % row number is true only until somebody sorts the tab, deletes a filtered
    % row, or inserts above it, and none of those leave a trace this app could
    % notice. So a write is never aimed at a row index carried over from an
    % earlier read: UPDATEROWS re-reads the tab, resolves the criteria against
    % what is there now, writes, and then reads back to confirm that every value
    % is in the row it was meant for, wherever that row now sits. Values that
    % landed anywhere else are an error, and the cells they went over are put
    % back where that can be done without guessing.
    %
    % What a failed write did is in the error identifier:
    % SectionTracker:WriteUnconfirmed means the write was sent and what it did
    % is not known, SectionTracker:WriteMisplaced and
    % SectionTracker:UidWriteFailed that it did not go as intended. Any other
    % error means nothing was written.
    %
    % Two columns exist to make that possible. Row UID gives every row a name
    % of its own that survives sorting, so a row stays findable even when the
    % human-meaningful columns are edited. Last Updated records when this code
    % last touched the row, so a value that changed on its own is visibly
    % distinct from one this app wrote. ENSURESCHEMA creates both and fills in
    % identifiers for rows that predate them.
    %
    % Reading needs only the Viewer role on the sheet. Writing needs Editor.
    %
    % Example
    %   tracker = SectionTracker(url, "C:\keys\histology-sheets.json");
    %   tracker.ensureSchema();
    %   idx = tracker.findRows({"Hemisphere", "L"});
    %   tracker.updateRows( ...
    %       {"Image Filename", "SUBJ-ID-896_2A_L_DAPI_Z1_250408_1"}, ...
    %       {"Notes", "Profile remeasured"});
    %
    % See also COMBINE_VALUES_CSV, HISTOLOGYIMAGEBROWSER, GSHEET.GETVALUES.

    properties
        SpreadsheetId string = ""   % Spreadsheet ID, never a full URL.
        SheetName string = "Sections"
        CredentialsPath string = "" % Service account JSON key file.

        Table table = table()       % Last read of the tab, one row per entry.
        SheetRows double = []       % Sheet row number of each Table row.
        ColumnNames string = strings(0, 1)
        ColumnIndex double = []     % Sheet column number of each named column.
        HeaderRow double = NaN      % Sheet row the header was found on.

        % Rightmost column the tab actually uses, named or not. New columns go
        % beyond this rather than beyond the last named one, because a column
        % whose header is blank still holds somebody's data.
        LastColumn double = NaN
        FetchedAt datetime = NaT

        % Header problems that do not stop a read but do lose information, so
        % they are carried out rather than warned about into an empty console.
        Warnings string = strings(0, 1)

        % Sheets API entry points, bound to this spreadsheet. Held as a struct
        % of handles so a test can drive the whole class against an in-memory
        % grid without a network or a key file.
        Transport struct = struct()
    end

    properties (SetAccess = private)
        % The whole tab as last read, text only: values, firstRow, firstColumn.
        % Table leaves out unnamed columns and blank rows, and a write that
        % went astray may have landed in one of those.
        Grid struct = struct()
    end

    properties (Constant)
        % The column already used to join the tracker to images on disk.
        KeyColumn = "Image Filename"

        % Columns this class creates. Named here rather than inline because
        % ENSURESCHEMA creates them, UPDATEROWS writes them, and READ has to
        % recognize them when they already exist.
        %
        % The first two are bookkeeping and are never written by hand. Measured
        % is different: it is created here for convenience, but what goes in it
        % is a judgement someone makes while reviewing a section, so it is an
        % ordinary writable column.
        UidColumn = "Row UID"
        UpdatedColumn = "Last Updated"
        MeasuredColumn = "Measured"

        % Timestamps go in as text in UTC, which sorts correctly as text and
        % cannot be re-read as a different instant by a spreadsheet carrying a
        % different locale than the machine that wrote it.
        TimestampFormat = "uuuu-MM-dd'T'HH:mm:ss'Z'"
    end

    methods
        % Declared here because their bodies live in separate files in this
        % class folder, which is how MATLAB is told they are methods at all.
        % The private block below does the same for the ones it holds.

        read(obj)                       % Read the tab into Table.

        report = ensureSchema(obj, options)  % Add the columns a write needs.

        T = metadataTable(obj, options) % The tab as COMBINE_VALUES_CSV takes it.

        idx = findRows(obj, criteria)   % Rows matching column and value pairs.

        report = updateRows(obj, criteria, updates, options)  % Write by criteria.

        report = updateByUid(obj, uids, updates, options)     % Write by Row UID.

        function obj = SectionTracker(sheetReference, credentialsPath, options)
            %SECTIONTRACKER Point the tracker at one tab of one spreadsheet.
            %
            % Parameters
            %   sheetReference: Spreadsheet URL or bare ID.
            %   credentialsPath: Path to the service account JSON key file.
            %   options.sheetName: Tab holding the tracker.

            arguments
                sheetReference (1,1) string = ""
                credentialsPath (1,1) string = ""
                options.sheetName (1,1) string = "Sections"
            end

            if sheetReference ~= ""
                obj.SpreadsheetId = gsheet.spreadsheetId(sheetReference);
            end

            obj.CredentialsPath = credentialsPath;
            obj.SheetName = options.sheetName;
            obj.Transport = obj.liveTransport();
        end

        function tf = isConfigured(obj)
            %ISCONFIGURED True when a read could be attempted.

            tf = obj.SpreadsheetId ~= "" && obj.CredentialsPath ~= "";
        end

        function tf = hasData(obj)
            %HASDATA True when a read has returned rows.

            tf = height(obj.Table) > 0;
        end

        function transport = liveTransport(obj)
            %LIVETRANSPORT Bind the Sheets API calls to this spreadsheet.
            % The spreadsheet and key file are captured here so the rest of the
            % class names ranges and nothing else.

            transport = struct( ...
                getValues = @(range) gsheet.getValues( ...
                    obj.CredentialsPath, obj.SpreadsheetId, range), ...
                getCells = @(range) gsheet.getCells( ...
                    obj.CredentialsPath, obj.SpreadsheetId, range), ...
                updateValues = @(updates) gsheet.updateValues( ...
                    obj.CredentialsPath, obj.SpreadsheetId, updates), ...
                sheetInfo = @() gsheet.sheetInfo( ...
                    obj.CredentialsPath, obj.SpreadsheetId, obj.SheetName), ...
                appendColumns = @(sheetId, n) gsheet.appendColumns( ...
                    obj.CredentialsPath, obj.SpreadsheetId, sheetId, n));
        end

        function column = columnNumber(obj, columnName)
            %COLUMNNUMBER Sheet column holding one named tracker column.
            % Errors rather than returning empty, because every caller of this
            % is about to build a range and a silent miss would write into the
            % wrong column.

            match = find_column(obj.ColumnNames, columnName);

            if isempty(match)
                error("SectionTracker:NoSuchColumn", ...
                    "The '%s' tab has no column named '%s'. It has: %s.", ...
                    obj.SheetName, columnName, strjoin(obj.ColumnNames, ", "))
            end

            column = obj.ColumnIndex(match);
        end

        function tf = hasColumn(obj, columnName)
            %HASCOLUMN True when the tab carries a column of that name.

            tf = ~isempty(find_column(obj.ColumnNames, columnName));
        end

        function values = column(obj, columnName)
            %COLUMN One column of the last read, as text.

            match = find_column(obj.ColumnNames, columnName);

            if isempty(match)
                values = strings(height(obj.Table), 1);
                return
            end

            values = string(obj.Table.(char(obj.ColumnNames(match))));
        end

        function name = canonicalColumn(obj, columnName)
            %CANONICALCOLUMN The spelling a column has in Table.
            % Callers name columns in whatever case reads well; the table is
            % indexed by exact name. This is where the two meet, so nothing
            % downstream has to search case-insensitively.

            match = find_column(obj.ColumnNames, columnName);

            if isempty(match)
                error("SectionTracker:NoSuchColumn", ...
                    "The '%s' tab has no column named '%s'. It has: %s.", ...
                    obj.SheetName, columnName, strjoin(obj.ColumnNames, ", "))
            end

            name = obj.ColumnNames(match);
        end
    end

    methods (Access = private)
        % Defined in their own files. Private because each one is only correct
        % immediately after a read, and enforcing that is the whole reason the
        % public writes are the two that read first.
        report = applyUpdates(obj, uids, updates, options)
        originals = readOriginals(obj)
        shortfall = sendCells(obj, updates)
        outcome = recoverCells(obj, written, originals)
        rows = rowsForUids(obj, uids)
        uids = requireUids(obj, rows)
    end

    methods (Static)
        function uid = newUid(n)
            %NEWUID Mint row identifiers that no sort or edit can invalidate.
            % A timestamp prefix makes the order rows were first seen readable
            % at a glance in the sheet; the random tail is what actually keeps
            % them distinct, including across two machines writing at once. It
            % comes from Java rather than from RANDI, which starts every MATLAB
            % session with the same sequence and would repeat the identifiers
            % of an earlier one, and which belongs to the user's own code.

            arguments
                n (1,1) double {mustBeInteger, mustBePositive} = 1
            end

            stamp = string(datetime("now", TimeZone = "UTC"), "uuuuMMdd");
            uid = strings(n, 1);

            for iUid = 1:n
                random = string(char(java.util.UUID.randomUUID().toString()));
                uid(iUid) = "SEC-" + stamp + "-" + upper(erase(random, "-"));
            end
        end

        function stamp = timestamp()
            %TIMESTAMP The current instant in the form written to the sheet.

            stamp = string(datetime("now", TimeZone = "UTC"), ...
                SectionTracker.TimestampFormat);
        end

        function names = consumedColumns()
            %CONSUMEDCOLUMNS Columns the browser and the exports read by name.
            % A tab without one of them still loads, with that field blank for
            % every section, so READ says which are absent.

            names = ["Atlas Plate #", "Content", "Slide #", "Slice ID", ...
                "Image Date", "Laser power", "Notes", "Processing ID"];
        end

        function names = canonicalHeader(names)
            %CANONICALHEADER The spelling the rest of the code gives a header.
            % Headers are typed by hand, and the code that reads the table
            % matches them exactly. Case and stray spaces are never meant as
            % distinctions, so a header that differs from a known one only in
            % those takes the known spelling. Any other header is left as it is
            % apart from surrounding space.

            names = string(names);
            names(ismissing(names)) = "";
            names = strtrim(replace(names, string(char(160)), " "));

            if isempty(names)
                return
            end

            folded = lower(regexprep(names, "\s+", " "));
            known = [SectionTracker.KeyColumn, SectionTracker.provisionedColumns(), ...
                SectionTracker.consumedColumns(), "Hemisphere"];

            for iName = 1:numel(known)
                names(folded == lower(known(iName))) = known(iName);
            end
        end

        function names = provisionedColumns()
            %PROVISIONEDCOLUMNS Columns ENSURESCHEMA adds when they are absent.
            % A static rather than a constant, so the three names have one
            % definition each and this list cannot fall out of step with them.

            names = [SectionTracker.UidColumn, ...
                SectionTracker.UpdatedColumn, ...
                SectionTracker.MeasuredColumn];
        end

        function tf = isMeasured(value)
            %ISMEASURED Read a Measured cell as a yes or a no.
            % The browser writes "yes", but the column is in a spreadsheet that
            % people type into, so the other obvious ways of saying yes are
            % accepted too. Anything else, blank included, is no.

            value = lower(strtrim(string(value)));
            tf = ismember(value, ["yes", "y", "true", "1", "x", "done"]);
        end

        function text = measuredText(tf)
            %MEASUREDTEXT What to write into a Measured cell.
            % Clearing the flag leaves the cell empty rather than writing "no",
            % because the rows nobody has reviewed yet are blank and a reviewed
            % row that came back negative should read the same as those.

            arguments
                tf (1,1) logical
            end

            if tf
                text = "yes";
            else
                text = "";
            end
        end
    end
end

function match = find_column(names, columnName)
%FIND_COLUMN Position of a named column, however the caller spells it.

match = find(strcmpi(names, SectionTracker.canonicalHeader(columnName)), 1);

end
