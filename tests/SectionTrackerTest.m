classdef SectionTrackerTest < BrowserTestCase
    %SECTIONTRACKERTEST Writes to the shared tracker sheet, and what is said when one fails.
    %   Everything runs against the in-memory sheet of fake_section_tracker,
    %   whose hooks stand in for somebody editing the tab while it is being
    %   written. No test reaches the network or needs a key file of its own.
    %
    %   In the fake sheet row 4 is the header, rows 5, 6, 8 and 9 are entries,
    %   and ENSURESCHEMA puts Row UID, Last Updated and Measured in columns 9,
    %   10 and 11.
    %
    %   See also FAKE_SECTION_TRACKER, TEST_SECTION_TRACKER.

    properties (Constant)
        First = "SUBJ-ID-896_2A_L_DAPI_Z1_250408_1"           % Row 5.
        Second = "SUBJ-ID-896_2A_R_WFA-PV-DAPI_Z3_250408_1"   % Row 6.
    end

    methods (Test)
        % --- Request bodies -------------------------------------------------

        function bodyListsRowsOfCells(testCase)
            one = gsheet.updateBody(struct(range = "'S'!A1:B1", values = ["yes", "t"]));
            testCase.verifySubstring(one, '"values":[["yes","t"]]');
            testCase.verifySubstring(one, '"valueInputOption":"RAW"');

            cellBody = gsheet.updateBody(struct(range = "'S'!A1", values = "yes"));
            testCase.verifySubstring(cellBody, '"values":[["yes"]]');

            block = gsheet.updateBody(struct(range = "'S'!A1:B2", ...
                values = ["a", "b"; "c", "d"]));
            testCase.verifySubstring(block, '"values":[["a","b"],["c","d"]]');
        end

        function bodyKeepsTheTypeOfCellValues(testCase)
            body = gsheet.updateBody(struct(range = "'S'!A1:C1", ...
                values = {{20, true, 'x'}}));
            testCase.verifySubstring(body, '"values":[[20,true,"x"]]');
        end

        function bodyRefusesWhatWouldBeAltered(testCase)
            for value = {12.345678, string(missing), {NaN}, {Inf}, {[1 2]}}
                update = struct(range = "'S'!A1", values = {value{1}});
                testCase.verifyError(@() gsheet.updateBody(update), "gsheet:BadCellValue");
            end
        end

        function cellsKeepTheirTypesWhenRead(testCase)
            cells = gsheet.cellGrid(jsondecode('[["a",20,true],["b"],["c",""]]'));
            testCase.verifySize(cells, [3 3]);
            testCase.verifyEqual(cells{1, 2}, 20);
            testCase.verifyEqual(cells{1, 3}, true);
            testCase.verifyEqual(cells{2, 1}, 'b');
            testCase.verifyEmpty(cells{2, 3});
            testCase.verifyEmpty(cells{3, 2});
        end

        % --- Requests -------------------------------------------------------

        function busyReadIsTriedAgain(testCase)
            [send, sent] = SectionTrackerTest.replies([503 429 200], [NaN 7 NaN]);
            waits = containers.Map("KeyType", "double", "ValueType", "double");

            payload = gsheet.request("GET", "https://x", send = send, ...
                wait = @(s) SectionTrackerTest.note(waits, s));

            testCase.verifyEqual(double(sent.Count), 3);
            testCase.verifyEqual([waits(1), waits(2)], [1 7], ...
                "The waits were not 1 s and then the 7 s Google asked for");
            testCase.verifyEqual(payload.ok, 1);
        end

        function busyReadGivesUpAfterThreeTries(testCase)
            [send, sent] = SectionTrackerTest.replies([429 429 429 200], nan(1, 4));
            testCase.verifyError(@() gsheet.request("GET", "https://x", ...
                send = send, wait = @(~) []), "gsheet:RateLimited");
            testCase.verifyEqual(double(sent.Count), 3);
        end

        function readThatChecksAWriteWaitsLonger(testCase)
            waits = containers.Map("KeyType", "double", "ValueType", "double");
            told = containers.Map("KeyType", "double", "ValueType", "double");
            send = SectionTrackerTest.replies([429 429 200], nan(1, 3));

            gsheet.authorizedRequest("GET", "https://x", "k.json", send = send, ...
                authorize = @(~, ~) deal("t", "a@b.c"), ...
                wait = @(s) SectionTrackerTest.note(waits, s), ...
                rateWaits = [5 15], notify = @(s) SectionTrackerTest.note(told, s));

            testCase.verifyEqual([waits(1), waits(2)], [5 15]);
            testCase.verifyEqual([told(1), told(2)], [5 15], "The waits were not announced");

            % What Google asks for comes first, and another failure is not a quota.
            waits = containers.Map("KeyType", "double", "ValueType", "double");
            send = SectionTrackerTest.replies([429 503 200], [7 NaN NaN]);
            gsheet.request("GET", "https://x", send = send, rateWaits = [5 15], ...
                wait = @(s) SectionTrackerTest.note(waits, s));
            testCase.verifyEqual([waits(1), waits(2)], [7 2]);
        end

        function writeIsNeverTriedAgain(testCase)
            [send, sent] = SectionTrackerTest.replies([503 200], [NaN NaN]);
            testCase.verifyError(@() gsheet.request("POST", "https://x", ...
                body = "{}", send = send, wait = @(~) []), "gsheet:ServerError");
            testCase.verifyEqual(double(sent.Count), 1);
        end

        function refusedTokenIsReplacedOnce(testCase)
            [send, sent] = SectionTrackerTest.replies([401 200], [NaN NaN]);
            forced = containers.Map("KeyType", "double", "ValueType", "double");
            authorize = @(~, force) SectionTrackerTest.issue(forced, force);

            gsheet.authorizedRequest("GET", "https://x", "k.json", ...
                send = send, authorize = authorize);

            testCase.verifyEqual([forced(1), forced(2)], [0 1]);
            testCase.verifyEqual(double(sent.Count), 2);

            [send, sent] = SectionTrackerTest.replies([401 401 200], nan(1, 3));
            testCase.verifyError(@() gsheet.authorizedRequest("GET", "https://x", ...
                "k.json", send = send, authorize = authorize), "gsheet:Unauthorized");
            testCase.verifyEqual(double(sent.Count), 2);
        end

        function refusalsSayWhatToDoWithoutSecrets(testCase)
            message = SectionTrackerTest.messageOf(@() gsheet.request("GET", ...
                "https://sheets/SHEETID", token = "TOKEN123", account = "a@b.c", ...
                send = SectionTrackerTest.replies(403, NaN, "no TOKEN123")));
            testCase.verifySubstring(message, "a@b.c");
            testCase.verifySubstring(message, "Editor");
            testCase.verifyFalse(contains(message, ["TOKEN123", "SHEETID"]), message);

            message = SectionTrackerTest.messageOf(@() gsheet.request("GET", ...
                "https://sheets/SHEETID", send = SectionTrackerTest.replies(404, NaN)));
            testCase.verifySubstring(message, "no spreadsheet with that ID");

            message = SectionTrackerTest.messageOf(@() gsheet.request("POST", ...
                "https://token", body = "grant_type=x&assertion=SIGNED456", ...
                send = @(~) SectionTrackerTest.unanswered("failed on SIGNED456")));
            testCase.verifySubstring(message, "Could not reach Google");
            testCase.verifySubstring(message, "failed on");
            testCase.verifyFalse(contains(message, "SIGNED456"), message);
        end

        function refusedKeyIsExplained(testCase)
            reply = struct(status = 400, reason = "Bad Request", retryAfter = NaN, ...
                data = struct(error = 'invalid_grant', ...
                error_description = 'Invalid JWT Signature for SIGNED456.'));

            message = SectionTrackerTest.messageOf(@() gsheet.request("POST", ...
                "https://token", body = "grant_type=x&assertion=SIGNED456", ...
                send = @(~) reply), "gsheet:HttpError");

            testCase.verifySubstring(message, "invalid_grant: Invalid JWT Signature");
            testCase.verifySubstring(message, "clock");
            testCase.verifySubstring(message, "key has not been deleted");
            testCase.verifyFalse(contains(message, "SIGNED456"), message);
        end

        function replacedKeyFileGetsItsOwnToken(testCase)
            testCase.assumeTrue(usejava("jvm"), "Signing needs the JVM");

            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() BrowserTestCase.dropFolder(folder));
            keyFile = fullfile(folder, "key.json");
            SectionTrackerTest.writeKey(keyFile);

            calls = containers.Map("KeyType", "double", "ValueType", "double");
            send = @(~) SectionTrackerTest.grant(calls);

            [token, account] = gsheet.accessToken(keyFile, send = send);
            testCase.verifyEqual(token, "token1");
            testCase.verifyEqual(account, "x@y");
            testCase.verifyEqual(gsheet.accessToken(keyFile, send = send), "token1", ...
                "A token still good was asked for again");

            file = java.io.File(char(keyFile));
            testCase.assertTrue(file.setLastModified(file.lastModified() - 60000));
            testCase.verifyEqual(gsheet.accessToken(keyFile, send = send), "token2", ...
                "A replaced key file was served the old key's token");
        end

        % --- Identifiers ----------------------------------------------------

        function identifiersDoNotFollowTheRandomStream(testCase)
            saved = rng;
            testCase.addTeardown(@() rng(saved));

            rng("default");
            before = rng;
            first = SectionTracker.newUid(5);
            testCase.verifyEqual(rng, before, "Minting identifiers moved the random stream");

            rng("default");
            second = SectionTracker.newUid(5);
            testCase.verifyEmpty(intersect(first, second));
            testCase.verifyNumElements(unique([first; second]), 10);
        end

        function rowInsertedWhileIdentifyingIsPutRight(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            SectionTrackerTest.setCell(state, 6, 9, "");
            SectionTrackerTest.setCell(state, 9, 9, "");

            grid = state("grid");
            wanted = [grid(1:4, :); strings(1, size(grid, 2)); grid(5:end, :)];

            state("beforeWrite") = @(s) SectionTrackerTest.insertRow(s, 5);
            testCase.verifyError(@() tracker.ensureSchema(), "SectionTracker:WriteMisplaced");
            testCase.verifyEqual(state("grid"), wanted, ...
                "An identifier written over was not put back");
        end

        function rowsWithNoFilenameAreLeftAlone(testCase)
            [tracker, state] = fake_section_tracker();
            SectionTrackerTest.setCell(state, 7, 6, "FALSE");

            planned = tracker.ensureSchema(dryRun = true);
            testCase.verifyEqual(planned.uidsAssigned, 4);
            testCase.verifyEqual(planned.rowsWithoutFilename, 1);

            report = tracker.ensureSchema();
            testCase.verifyEqual(report.uidsAssigned, 4);
            testCase.verifyEqual(report.rowsWithoutFilename, 1);

            grid = state("grid");
            testCase.verifyEqual(grid(7, 9), "");
        end

        function dryRunCountsOnlyWhatIsMissing(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            SectionTrackerTest.setCell(state, 4, 11, "");
            SectionTrackerTest.setCell(state, 6, 9, "");

            planned = tracker.ensureSchema(dryRun = true);
            testCase.verifyEqual(planned.columnsAdded, "Measured");
            testCase.verifyEqual(planned.uidsAssigned, 1);
        end

        function copiedRowsAreReportedNotRewritten(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            grid = state("grid");
            SectionTrackerTest.setCell(state, 6, 9, grid(5, 9));
            before = state("grid");

            report = tracker.ensureSchema();
            testCase.verifyEqual(report.sharedUids, [testCase.First; testCase.Second]);
            testCase.verifyEqual(state("grid"), before);
        end

        function headersOverAnotherColumnAreNoticed(testCase)
            [tracker, state] = fake_section_tracker();
            state("beforeWrite") = @(s) SectionTrackerTest.insertColumn(s, 5);
            testCase.verifyError(@() tracker.ensureSchema(), "SectionTracker:WriteMisplaced");
        end

        % --- Writes to rows -------------------------------------------------

        function insertedColumnIsDetectedAndPutBack(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            grid = state("grid");
            wanted = [grid(:, 1:5), strings(size(grid, 1), 1), grid(:, 6:end)];

            % The stamp lands on Row UID and the mark on Last Updated.
            state("beforeWrite") = @(s) SectionTrackerTest.insertColumn(s, 6);

            message = SectionTrackerTest.messageOf(@() tracker.updateRows( ...
                {"Image Filename", testCase.First}, {"Measured", "yes"}), ...
                "SectionTracker:WriteMisplaced");

            testCase.verifySubstring(message, testCase.First);
            testCase.verifySubstring(message, "put back");
            testCase.verifyEqual(state("grid"), wanted);
        end

        function overwrittenNumberIsPutBackAsANumber(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            state("numberColumns") = "Atlas Plate #";
            grid = state("grid");
            wanted = grid(:, [1, 3:end]);

            % With column 2 gone, Notes lands on Atlas Plate #, which holds 20.
            state("beforeWrite") = @(s) SectionTrackerTest.dropColumn(s, 2);

            testCase.verifyError(@() tracker.updateRows( ...
                {"Image Filename", testCase.Second}, {"Notes", "x"}), ...
                "SectionTracker:WriteMisplaced");
            testCase.verifyEqual(state("grid"), wanted);

            bodies = state("bodies");
            testCase.verifySubstring(bodies(end), '"values":[[20]]');
        end

        function overwrittenFormulaIsNamedNotGuessed(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            SectionTrackerTest.setCell(state, 6, 7, "=A1");
            state("beforeWrite") = @(s) SectionTrackerTest.dropColumn(s, 2);

            message = SectionTrackerTest.messageOf(@() tracker.updateRows( ...
                {"Image Filename", testCase.Second}, {"Notes", "x"}), ...
                "SectionTracker:WriteMisplaced");
            testCase.verifySubstring(message, "Not put back: " + testCase.Second ...
                + " (Atlas Plate #, cell F6)");
        end

        function secondShiftIsNotCalledPutBack(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            SectionTrackerTest.setCell(state, 5, 6, "first note");
            SectionTrackerTest.setCell(state, 6, 6, "second note");
            writesBefore = state("writes");

            % The write for row 6 lands on First, moved there by a new row. Before
            % it is put back that row goes again, and row 6 is Second once more.
            state("beforeWrite") = @(s) SectionTrackerTest.insertRow(s, 5);
            state("beforeRestore") = @(s) SectionTrackerTest.dropRow(s, 5);

            message = SectionTrackerTest.messageOf(@() tracker.updateRows( ...
                {"Image Filename", testCase.Second}, {"Notes", "x"}), ...
                "SectionTracker:WriteMisplaced");

            testCase.verifySubstring(message, ...
                "Not put back: " + testCase.First + " (Notes, cell F6)");
            testCase.verifySubstring(message, "now " + testCase.Second ...
                + " (Notes, cell F6) and holds 'first note'");
            testCase.verifyFalse(contains(message, "Written over by mistake and put back"), message);
            testCase.verifyEqual(state("writes"), writesBefore + 2, ...
                "More was written after a restore that went astray");
        end

        function valueTheTargetAlreadyHeldIsFollowed(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            SectionTrackerTest.insertColumn(state, 12);
            SectionTrackerTest.setCell(state, 4, 12, "Comment");
            SectionTrackerTest.setCell(state, 5, 12, "keep this");

            % Measured is blank already, so it reads as meant although the blank
            % went to the comment dragged in front of it.
            state("beforeWrite") = @(s) SectionTrackerTest.swapColumns(s, 11, 12);

            message = SectionTrackerTest.messageOf(@() tracker.updateRows( ...
                {"Image Filename", testCase.First}, {"Measured", ""}), ...
                "SectionTracker:WriteMisplaced");
            testCase.verifySubstring(message, testCase.First + " (Comment, cell K5)");

            grid = state("grid");
            testCase.verifyEqual(grid(4:5, 11), ["Comment"; "keep this"]);
        end

        function columnMovedAfterTheWriteIsNoFailure(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            SectionTrackerTest.insertColumn(state, 12);
            SectionTrackerTest.setCell(state, 4, 12, "Comment");
            SectionTrackerTest.setCell(state, 5, 12, "keep this");
            writesBefore = state("writes");
            state("afterWrite") = @(s) SectionTrackerTest.swapColumns(s, 11, 12);

            tracker.updateRows({"Image Filename", testCase.First}, {"Measured", "yes"});

            grid = state("grid");
            testCase.verifyEqual(grid(5, 11:12), ["keep this", "yes"]);

            % All the columns moving together is no failure either.
            state("afterWrite") = @(s) SectionTrackerTest.insertColumn(s, 1);
            tracker.updateRows({"Image Filename", testCase.First}, {"Measured", ""});
            testCase.verifyEqual(state("writes"), writesBefore + 2, "Something was put back");
        end

        function editWhilePreparingStopsTheWrite(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            writesBefore = state("writes");
            mark = @() tracker.updateRows({"Image Filename", testCase.First}, {"Notes", "x"});

            state("beforeOriginals") = @(s) SectionTrackerTest.setCell(s, 5, 6, "typed just now");
            testCase.verifyError(mark, "SectionTracker:ChangedBeforeWrite");

            state("beforeOriginals") = @(s) SectionTrackerTest.insertRow(s, 5);
            testCase.verifyError(mark, "SectionTracker:ChangedBeforeWrite");

            grid = state("grid");
            testCase.verifyEqual(grid(6, 6), "typed just now");
            testCase.verifyEqual(state("writes"), writesBefore, "Something was written");
        end

        function cellBeingEditedIsNotPutBack(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            state("beforeOriginals") = @(s) SectionTrackerTest.setCell(s, 6, 7, "21");
            state("beforeWrite") = @(s) SectionTrackerTest.dropColumn(s, 2);

            message = SectionTrackerTest.messageOf(@() tracker.updateRows( ...
                {"Image Filename", testCase.Second}, {"Notes", "x"}), ...
                "SectionTracker:WriteMisplaced");
            testCase.verifySubstring(message, "Not put back: " + testCase.Second ...
                + " (Atlas Plate #, cell F6), which was being edited");

            grid = state("grid");
            testCase.verifyEqual(grid(6, 6), "x");
        end

        function editAfterTheCopyIsWarnedOf(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            state("beforeWrite") = @SectionTrackerTest.editThenDropColumn;

            message = SectionTrackerTest.messageOf(@() tracker.updateRows( ...
                {"Image Filename", testCase.Second}, {"Notes", "x"}), ...
                "SectionTracker:WriteMisplaced");

            % Nothing can show that the plate was changed to 21 in between.
            grid = state("grid");
            testCase.verifyEqual(grid(6, 6), "20");
            testCase.verifyNotEmpty(regexp(message, ...
                "put back to what it held at \d{4}-\d\d-\d\d \d\d:\d\d:\d\d UTC", "once"), message);
            testCase.verifySubstring(message, "if somebody was editing them");
            testCase.verifySubstring(message, "not formatting, links or formulas");
        end

        function secondWriteWaitsItsTurn(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            other = @() tracker.updateRows({"Image Filename", testCase.Second}, {"Notes", "y"});
            state("beforeWrite") = @(~) testCase.verifyError(other, "SectionTracker:Busy");

            tracker.updateRows({"Image Filename", testCase.First}, {"Notes", "x"});
            other();

            grid = state("grid");
            testCase.verifyEqual(grid(5:6, 6), ["x"; "y"]);
        end

        function longListsAreCutAndCounted(testCase)
            testCase.verifyEqual(SectionTracker.listSome(["a"; "b"], ", "), "a, b");
            testCase.verifyEqual(SectionTracker.listSome(string(1:10), ","), "1,2,3,4,5,6,7,8,9,10");
            testCase.verifyEqual(SectionTracker.listSome(string(1:12), ","), ...
                "1,2,3,4,5,6,7,8,9,10,and 2 more");
            testCase.verifyEqual(SectionTracker.listSome(strings(0, 1), ","), "");
        end

        function fakeSheetAnswersAsTheApiDoes(testCase)
            [tracker, state] = fake_section_tracker();
            part = tracker.Transport.getValues("'Sections'!D5:F6");
            testCase.verifyEqual(part.values, [testCase.First, "L"; testCase.Second, "R"], ...
                "The blank Notes column was not left out");
            testCase.verifyEqual([part.firstRow, part.firstColumn], [5 4]);

            % A plain read that Google turns away waits only briefly.
            state("busyReads") = 2;
            tracker.read();
            testCase.verifyEqual(state("waits"), [1 2]);
        end

        function shortCountIsAnError(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            state("shortfall") = 1;
            testCase.verifyError(@() tracker.updateRows( ...
                {"Image Filename", testCase.First}, {"Notes", "x"}), ...
                "SectionTracker:WriteUnconfirmed");
        end

        function numbersAndMissingAreRefused(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            before = state("grid");

            for value = {12.345678, NaN, string(missing), true}
                testCase.verifyError(@() tracker.updateRows( ...
                    {"Image Filename", testCase.First}, {"Notes", value{1}}), ...
                    "SectionTracker:BadUpdateValue");
            end

            testCase.verifyEqual(state("grid"), before);
        end

        function columnsSortedApartAreRefused(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            uids = tracker.column("Row UID");
            expected = table();
            expected.Uid = uids(1);
            expected.ImageFilename = testCase.First;

            grid = state("grid");
            grid(5:9, 1:8) = grid(9:-1:5, 1:8);
            state("grid") = grid;

            testCase.verifyError(@() tracker.updateByUid(uids(1), ...
                {"Measured", "yes"}, expected = expected), ...
                "SectionTracker:RowIdentityChanged");
            testCase.verifyEqual(state("grid"), grid);
        end

        function notesAndChangesAreListedApart(testCase)
            [tracker, state] = SectionTrackerTest.preparedSheet();
            uids = tracker.column("Row UID");
            expected = table();
            expected.Uid = uids(1:2);
            expected.MeasuredText = ["torn"; ""];
            SectionTrackerTest.setCell(state, 5, 11, "torn");
            SectionTrackerTest.setCell(state, 6, 11, "yes");
            before = state("grid");

            message = SectionTrackerTest.messageOf(@() tracker.updateByUid(uids(1:2), ...
                {"Measured", "yes"}, expected = expected), "SectionTracker:ChangedSinceLoad");

            % The note was there at the load and the yes was not.
            parts = split(string(message), string(newline) + newline);
            testCase.assertNumElements(parts, 2, message);
            testCase.verifySubstring(parts(1), "1 row(s) hold a note in Measured");
            testCase.verifySubstring(parts(1), testCase.First + ": Measured holds 'torn'");
            testCase.verifySubstring(parts(2), "1 row(s) changed since they were loaded");
            testCase.verifySubstring(parts(2), testCase.Second + ": Measured holds 'yes'");
            testCase.verifyEqual(state("grid"), before);
        end

        function headersAreMatchedWhateverTheirCase(testCase)
            [tracker, state] = fake_section_tracker();
            SectionTrackerTest.setCell(state, 4, 4, " image  FILENAME");
            SectionTrackerTest.setCell(state, 4, 7, "atlas plate #");

            T = tracker.metadataTable();
            names = string(T.Properties.VariableNames);
            testCase.verifyTrue(all(ismember(["Image Filename", "Atlas Plate #"], names)));
            testCase.verifyEqual(T.("Atlas Plate #")(2), "20");

            warnings = strjoin(tracker.Warnings, " ");
            testCase.verifySubstring(warnings, "Slide #");
            testCase.verifyFalse(contains(warnings, "Atlas Plate #"), warnings);
        end

        % --- The browser ----------------------------------------------------

        function failedCheckDoesNotSayNothingChanged(testCase)
            [app, state] = testCase.reviewBrowser();
            index = SectionTrackerTest.pick(app, testCase.First);
            state("afterWrite") = @SectionTrackerTest.failNextRead;

            app.onSetMeasured(true);

            text = string(app.StatusLabel.Text);
            testCase.verifyFalse(contains(text, "not changed"), text);
            testCase.verifySubstring(text, "could not be confirmed");
            testCase.verifySubstring(text, "Load again");
            testCase.verifyFalse(app.View.Measured(index), ...
                "An unconfirmed write was shown as made");
        end

        function lostAnswerIsUnconfirmed(testCase)
            [app, state] = testCase.reviewBrowser();
            SectionTrackerTest.pick(app, testCase.First);
            state("beforeAnswer") = @(~) error("gsheet:WriteUnconfirmed", "timed out");

            app.onSetMeasured(true);
            testCase.verifySubstring(app.StatusLabel.Text, "could not be confirmed");
        end

        function failureBeforeSendingSaysNothingChanged(testCase)
            [app, state] = testCase.reviewBrowser();
            SectionTrackerTest.pick(app, testCase.First);
            state("beforeRead") = @(~) error("gsheet:RequestFailed", "no network");
            before = state("grid");

            app.onSetMeasured(true);
            testCase.verifySubstring(app.StatusLabel.Text, "The tracker was not changed");
            testCase.verifyEqual(state("grid"), before);
        end

        function misplacedWriteLeavesTheCatalogAlone(testCase)
            [app, state] = testCase.reviewBrowser();
            index = SectionTrackerTest.pick(app, testCase.First);
            state("beforeWrite") = @(s) SectionTrackerTest.insertColumn(s, 6);

            app.onSetMeasured(true);
            testCase.verifySubstring(app.StatusLabel.Text, "wrong row");
            testCase.verifyFalse(app.View.Measured(index));
        end

        function colleaguesChangeIsAskedAbout(testCase)
            [app, state] = testCase.reviewBrowser();
            index = SectionTrackerTest.pick(app, testCase.First);
            SectionTrackerTest.setCell(state, 5, 10, "2026-01-02T03:04:05Z");
            SectionTrackerTest.setCell(state, 5, 11, "yes");
            before = state("grid");

            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) SectionTrackerTest.answer(asked, "Cancel", varargin{:});
            app.onSetMeasured(true);

            testCase.verifyEqual(double(asked.Count), 1);
            testCase.verifySubstring(asked(1), "2026-01-02T03:04:05Z");
            testCase.verifyEqual(state("grid"), before, "Cancel wrote to the sheet");

            app.ConfirmFcn = @(varargin) SectionTrackerTest.answer(asked, "Overwrite", varargin{:});
            app.onSetMeasured(true);

            grid = state("grid");
            testCase.verifyEqual(double(asked.Count), 2);
            testCase.verifyNotEqual(grid(5, 10), "2026-01-02T03:04:05Z");
            testCase.verifyTrue(app.View.Measured(index));

            % The browser's own write is what the next one is compared with.
            app.onSetMeasured(false);
            testCase.verifyEqual(double(asked.Count), 2, "It asked about its own write");
            testCase.verifyFalse(app.View.Measured(index));
        end

        function markTypedInTheSheetIsAskedAbout(testCase)
            [app, state] = testCase.reviewBrowser();
            SectionTrackerTest.pick(app, testCase.First);
            SectionTrackerTest.setCell(state, 5, 11, "yes");
            before = state("grid");

            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) SectionTrackerTest.answer(asked, "Cancel", varargin{:});
            app.onSetMeasured(true);

            testCase.verifyEqual(double(asked.Count), 1, "Only Measured differed, and it was not asked about");
            testCase.verifyTrue(startsWith(asked(1), "Mark 1 tracker row(s)"), asked(1));
            testCase.verifySubstring(asked(1), "Measured holds 'yes'");
            testCase.verifyEqual(state("grid"), before);
        end

        function noteTypedInMeasuredIsQuotedFirst(testCase)
            [app, state] = testCase.reviewBrowser();
            index = SectionTrackerTest.pick(app, testCase.First);
            SectionTrackerTest.setCell(state, 5, 11, "redo - out of focus");
            before = state("grid");

            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) SectionTrackerTest.answer(asked, "Cancel", varargin{:});
            app.onSetMeasured(true);

            testCase.verifyEqual(double(asked.Count), 1);
            testCase.verifySubstring(asked(1), "'redo - out of focus'");
            testCase.verifyEqual(state("grid"), before, "The note was written over");
            testCase.verifyFalse(app.View.Measured(index));
        end

        function noteThereAtTheLoadIsQuotedToo(testCase)
            [app, state] = testCase.reviewBrowser( ...
                @(s) SectionTrackerTest.setCell(s, 5, 11, "no, torn"));
            index = SectionTrackerTest.pick(app, testCase.First);
            testCase.verifyEqual(app.View.TrackerMeasuredText(index), "no, torn");
            testCase.verifyFalse(app.View.Measured(index));

            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) SectionTrackerTest.answer(asked, "Overwrite", varargin{:});
            app.onSetMeasured(true);

            testCase.verifyEqual(double(asked.Count), 1, "One question answers for one note");
            testCase.verifySubstring(asked(1), "'no, torn'");
            grid = state("grid");
            testCase.verifyEqual(grid(5, 11), "yes");
            testCase.verifyEqual(app.View.TrackerMeasuredText(index), "yes");

            app.onSetMeasured(false);
            testCase.verifyEqual(double(asked.Count), 1, "It asked about its own write");
        end

        function noteChangedWhileAskingIsAskedAgain(testCase)
            [app, state] = testCase.reviewBrowser();
            SectionTrackerTest.pick(app, testCase.First);
            SectionTrackerTest.setCell(state, 5, 11, "first note");

            asked = containers.Map("KeyType", "double", "ValueType", "any");
            app.ConfirmFcn = @(varargin) SectionTrackerTest.answerWhileEdited( ...
                asked, state, varargin{:});
            app.onSetMeasured(true);

            testCase.verifyEqual(double(asked.Count), 2);
            testCase.verifySubstring(asked(2), "'second note'");
            grid = state("grid");
            testCase.verifyEqual(grid(5, 11), "second note");
        end

        function whatTheCatalogCarriesMatchesTheSheet(testCase)
            % The sheet names a file, the catalog a stem, and the row was stamped
            % before the load: neither is a change.
            stamp = "2026-01-02T03:04:05Z";
            [app, state] = testCase.reviewBrowser(@(s) SectionTrackerTest.fillRow( ...
                s, testCase.First + "_proj.tif", stamp));
            index = SectionTrackerTest.pick(app, testCase.First);
            testCase.verifyEqual(app.View.TrackerFilename(index), testCase.First + "_proj.tif");
            testCase.verifyEqual(app.View.TrackerUpdated(index), stamp);

            app.ConfirmFcn = @(message, varargin) error("SectionTrackerTest:Asked", "%s", message);
            app.onSetMeasured(true);

            grid = state("grid");
            testCase.verifyEqual(grid(5, 11), "yes");
            testCase.verifyTrue(app.View.Measured(index));
        end

        function busyGoogleIsWaitedForAfterAWrite(testCase)
            [app, state] = testCase.reviewBrowser();
            index = SectionTrackerTest.pick(app, testCase.First);
            state("afterWrite") = @(s) SectionTrackerTest.keepBusy(s, 2);

            app.onSetMeasured(true);

            testCase.verifyEqual(state("waits"), [5 15]);
            testCase.verifyTrue(app.View.Measured(index), "A correct write was not confirmed");
            testCase.verifyTrue(any(contains(app.StatusHistory, "Waiting 15 s for Google")), ...
                "The status bar did not say what it was waiting for");
        end

        function rowWithoutIdentifierIsToldApart(testCase)
            app = testCase.reviewBrowser();
            first = SectionTrackerTest.pick(app, testCase.First);
            second = find(app.View.Stem == testCase.Second);
            others = setdiff(1:height(app.View), [first second]);
            app.Catalog.TrackerUid([second others]) = "";
            app.Catalog.InTracker(others) = false;
            app.View = app.Catalog;

            app.CatalogTable.Selection = 1:height(app.View);
            app.onSelectionChanged();
            target = app.reviewTarget();
            testCase.verifySubstring(target.skipped, "1 skipped (tracker row has no identifier");
            testCase.verifySubstring(target.skipped, "Prepare Sheet");
            testCase.verifySubstring(target.skipped, "load again");
            testCase.verifySubstring(target.skipped, "2 skipped (no tracker row)");

            app.CatalogTable.Selection = second;
            app.onSelectionChanged();
            target = app.reviewTarget();
            testCase.verifyFalse(target.writable);
            testCase.verifySubstring(target.reason, "Prepare Sheet");
            testCase.verifySubstring(target.reason, "load again");
        end

        function bugReportWithholdsTheKey(testCase)
            app = testCase.reviewBrowser();
            app.SheetCredentials = "C:\Users\someone\keys\lab key.json";
            app.setError("The service account key file does not exist: " + app.SheetCredentials);
            app.setError("The service account key file does not exist: /home/someone/old key.json");
            app.setError("Share the sheet with tracker@lab-1.iam.gserviceaccount.com, as Editor");

            text = app.diagnosticsReport();
            testCase.verifySubstring(text, "key file does not exist");
            testCase.verifySubstring(text, "Share the sheet with");
            testCase.verifyFalse(contains(text, ["lab key.json", "old key.json", ...
                "gserviceaccount"]), text);
        end

        function sharedRowIsWrittenOnceAndSaidSo(testCase)
            app = testCase.reviewBrowser();
            first = SectionTrackerTest.pick(app, testCase.First);
            second = find(app.View.Stem == testCase.Second);
            app.Catalog.TrackerUid(second) = app.Catalog.TrackerUid(first);
            app.Catalog.TrackerFilename(second) = app.Catalog.TrackerFilename(first);
            app.View = app.Catalog;
            app.CatalogTable.Selection = sort([first second]);
            app.onSelectionChanged();

            target = app.reviewTarget();
            testCase.verifyNumElements(target.uids, 1);
            testCase.verifyNumElements(target.writableRows, 2);

            app.onSetMeasured(true);
            testCase.verifyTrue(all(app.View.Measured([first second])));
            testCase.verifySubstring(app.StatusLabel.Text, "shared by several sections");
        end

        function ambiguousMatchIsRefused(testCase)
            [app, state] = testCase.reviewBrowser();
            first = SectionTrackerTest.pick(app, testCase.First);
            app.Catalog.TrackerMatch = repmat("exact", height(app.Catalog), 1);
            app.Catalog.TrackerMatch(first) = "ambiguous";
            app.View = app.Catalog;

            target = app.reviewTarget();
            testCase.verifyFalse(target.writable);
            testCase.verifySubstring(target.reason, "more than one tracker row");
            testCase.verifySubstring(target.reason, testCase.First);

            % Beside a section that can be written to, it is skipped and counted.
            second = find(app.View.Stem == testCase.Second);
            app.CatalogTable.Selection = sort([first second]);
            app.onSelectionChanged();
            app.onSetMeasured(true);

            testCase.verifySubstring(app.StatusLabel.Text, "Marked 1 section(s) measured");
            testCase.verifySubstring(app.StatusLabel.Text, "1 skipped");
            grid = state("grid");
            testCase.verifyEqual(sum(grid(:, 11) == "yes"), 1);
        end

        function preparingSaysToLoadAgain(testCase)
            [app, state] = testCase.reviewBrowser();
            SectionTrackerTest.setCell(state, 5, 9, "");
            app.ConfirmFcn = @(varargin) "Prepare Sheet";

            app.onPrepareSheet();
            testCase.verifySubstring(app.StatusLabel.Text, "Ctrl+L");
            grid = state("grid");
            testCase.verifyNotEqual(grid(5, 9), "");
        end

        function preparingNamesCopiedRows(testCase)
            [app, state] = testCase.reviewBrowser();
            grid = state("grid");
            SectionTrackerTest.setCell(state, 6, 9, grid(5, 9));

            app.onPrepareSheet();
            testCase.verifySubstring(app.StatusLabel.Text, "share an identifier");
            testCase.verifySubstring(app.StatusLabel.Text, testCase.Second);
        end
    end

    methods (Access = private)
        function [app, state] = reviewBrowser(testCase, edit)
            %REVIEWBROWSER A browser whose catalog was joined to the fake sheet.
            % EDIT is called with the sheet's state before the catalog is built.
            [tracker, state] = SectionTrackerTest.preparedSheet();

            if nargin > 1
                edit(state);
                tracker.read();
            end

            app = HistologyImageBrowser();
            testCase.addTeardown(@() BrowserTestCase.closeBrowser(app));
            app.SheetUrl = "fake-spreadsheet";
            app.SheetTab = "Sections";
            app.SheetCredentials = "fake-key.json";
            app.Tracker = tracker;

            root = string(tempname);
            mkdir(root);
            testCase.addTeardown(@() BrowserTestCase.dropFolder(root));

            app.Catalog = build_histology_image_catalog(root, ...
                metadataTable = tracker.metadataTable(), includeMissing = true);
            app.View = app.Catalog;
            app.refreshCatalogTable();
        end
    end

    methods (Static)
        function [tracker, state] = preparedSheet()
            [tracker, state] = fake_section_tracker();
            tracker.ensureSchema();
            tracker.read();
        end

        function index = pick(app, stem)
            %PICK Select one section, as a click on its row does.
            index = find(app.View.Stem == stem, 1);
            assert(~isempty(index), "No section %s in the view", stem);
            app.CatalogTable.Selection = index;
            app.onSelectionChanged();
        end

        function setCell(state, row, column, value)
            grid = state("grid");
            grid(row, column) = value;
            state("grid") = grid;
        end

        function insertRow(state, row)
            grid = state("grid");
            state("grid") = [grid(1:row-1, :); strings(1, size(grid, 2)); grid(row:end, :)];
        end

        function insertColumn(state, column)
            grid = state("grid");
            state("grid") = [grid(:, 1:column-1), strings(size(grid, 1), 1), grid(:, column:end)];
        end

        function dropColumn(state, column)
            grid = state("grid");
            grid(:, column) = [];
            state("grid") = grid;
        end

        function dropRow(state, row)
            grid = state("grid");
            grid(row, :) = [];
            state("grid") = grid;
        end

        function swapColumns(state, first, second)
            grid = state("grid");
            grid(:, [first second]) = grid(:, [second first]);
            state("grid") = grid;
        end

        function editThenDropColumn(state)
            %EDITTHENDROPCOLUMN Second's plate becomes 21, and then column 2 goes.
            SectionTrackerTest.setCell(state, 6, 7, "21");
            SectionTrackerTest.dropColumn(state, 2);
        end

        function fillRow(state, name, stamp)
            SectionTrackerTest.setCell(state, 5, 4, name);
            SectionTrackerTest.setCell(state, 5, 10, stamp);
        end

        function keepBusy(state, nReads)
            state("busyReads") = nReads;
        end

        function choice = answerWhileEdited(asked, state, message, varargin)
            %ANSWERWHILEEDITED Agree to the first question as somebody edits the cell.
            asked(double(asked.Count) + 1) = message;
            choice = "Cancel";

            if asked.Count == 1
                SectionTrackerTest.setCell(state, 5, 11, "second note");
                choice = "Overwrite";
            end
        end

        function failNextRead(state)
            state("beforeRead") = @(~) error("gsheet:RequestFailed", "no network");
        end

        function choice = answer(asked, choice, message, varargin)
            %ANSWER Give one answer to a question, keeping what was asked.
            asked(double(asked.Count) + 1) = message;
        end

        function note(map, value)
            map(double(map.Count) + 1) = double(value);
        end

        function [token, account] = issue(forced, force)
            SectionTrackerTest.note(forced, force);
            token = "t";
            account = "a@b.c";
        end

        function [send, sent] = replies(statuses, retryAfter, message)
            %REPLIES Stand in for Google: one status per request, in order.
            arguments
                statuses (1,:) double
                retryAfter (1,:) double
                message (1,1) string = "says Google"
            end

            sent = containers.Map("KeyType", "double", "ValueType", "double");
            send = @(~) SectionTrackerTest.nextReply(sent, statuses, retryAfter, message);
        end

        function answer = nextReply(sent, statuses, retryAfter, message)
            index = double(sent.Count) + 1;
            sent(index) = statuses(index);

            answer = struct(status = statuses(index), data = '{"ok":1}', ...
                reason = "", retryAfter = retryAfter(index));

            if statuses(index) >= 300
                answer.data = jsonencode(struct(error = struct(message = message)));
            end
        end

        function reply = unanswered(message) %#ok<STOUT>
            error("SectionTrackerTest:Unanswered", "%s", message);
        end

        function reply = grant(calls)
            SectionTrackerTest.note(calls, 1);
            token = "token" + double(calls.Count);
            reply = struct(status = 200, reason = "", retryAfter = NaN, ...
                data = jsonencode(struct(access_token = token, expires_in = 3600)));
        end

        function message = messageOf(fcn, identifier)
            %MESSAGEOF The message a call fails with, and the identifier it should have.
            arguments
                fcn (1,1) function_handle
                identifier (1,1) string = ""
            end

            message = "";

            try
                fcn();
            catch ME
                message = string(ME.message);
                assert(identifier == "" || ME.identifier == identifier, ...
                    "Failed with %s: %s", ME.identifier, ME.message);
            end

            assert(message ~= "", "The call succeeded");
        end

        function writeKey(keyFile)
            %WRITEKEY A key file in Google's form, holding a key made for the test.
            generator = java.security.KeyPairGenerator.getInstance("RSA");
            generator.initialize(2048);
            pair = generator.generateKeyPair();
            der = typecast(pair.getPrivate().getEncoded(), "uint8");
            pem = "-----BEGIN PRIVATE KEY-----" + newline ...
                + string(matlab.net.base64encode(der)) + newline ...
                + "-----END PRIVATE KEY-----" + newline;
            writelines(jsonencode(struct(type = "service_account", ...
                client_email = "x@y", private_key = pem)), keyFile);
        end
    end
end
