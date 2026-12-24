classdef HistdbClientTest < matlab.unittest.TestCase
    %HISTDBCLIENTTEST histdb with the lab database client: records reach the outbox and are sent once.
    %
    %   Needs the lab database client (the submodule
    %   external/CarasLabDB-client, MATLAB R2024b or later); skipped without
    %   it, and in a run that keeps it off (HISTDB_NO_CLIENT=1). Everything runs against labclient.FakeBackend in a temporary
    %   preference store, a fake vault and a temporary client folder, so no
    %   server is needed and nothing of the user's is touched.

    properties
        Fake
        Restore = {}
        Top = ""
    end

    methods (TestClassSetup)
        function needTheClient(tc)
            old = string(getenv("HISTDB_NO_CLIENT"));
            tc.assumeNotEqual(old, "1", ...
                "This run keeps the lab database client off (HISTDB_NO_CLIENT=1).");
            setenv("HISTDB_NO_CLIENT", "");
            tc.addTeardown(@() setenv("HISTDB_NO_CLIENT", char(old)));
            tc.assumeTrue(histdb.available(Refresh = true), ...
                "The lab database client is not usable here (submodule not checked out, or MATLAB older than R2024b).");
        end
    end

    methods (TestMethodSetup)
        function isolate(tc)
            fallback = histdb_test_fallback();   % histdb.backfill looks there too
            tc.addTeardown(@() delete(fallback));
            [tc.Fake, tc.Restore, tc.Top] = histdb_test_client();
            tc.addTeardown(@() tc.cleanUp());
        end
    end

    methods
        function cleanUp(tc)
            for k = numel(tc.Restore):-1:1
                tc.Restore{k} = [];
            end
            if isfolder(tc.Top); rmdir(tc.Top, "s"); end
        end

        function f = writeFile(tc, rel, text)
            f = string(fullfile(tc.Top, rel));
            if ~isfolder(fileparts(f)); mkdir(fileparts(f)); end
            fid = fopen(f, "w");
            fwrite(fid, uint8(char(text)));
            fclose(fid);
        end

        function run = oneRun(tc, opts)
            arguments
                tc
                opts.Subject (1,1) string = ""
            end
            in = tc.writeFile("SUBJ-1/s1/s1_values.csv", "1,2");
            out = tc.writeFile("analysis/out.csv", "x,y");
            run = histdb.Run("histology_analysis/test_step", Parameters = struct("a", 1), ...
                SubjectId = opts.Subject);
            run.input(in, Kind = "values");
            run.output(out, Kind = "test_output");
        end

        function run = writeAgain(tc, text)
            %WRITEAGAIN One run that overwrites analysis/out.csv with TEXT in place, as an analysis run again does.
            out = string(fullfile(tc.Top, "analysis", "out.csv"));
            run = histdb.Run("histology_analysis/test_step");
            run.willWrite(out);
            tc.writeFile("analysis/out.csv", text);
            run.output(out, Kind = "test_output");
            run.finish();
        end

        function n = presentAt(tc)
            %PRESENTAT The artifact rows at analysis/out.csv that are not recorded replaced.
            A = tc.Fake.Artifacts(tc.Fake.Artifacts.relative_path == "analysis/out.csv", :);
            replaced = tc.Fake.Dispositions.artifact_id(tc.Fake.Dispositions.disposition == "replaced");
            n = A.artifact_id(~ismember(A.artifact_id, replaced));
        end
    end

    methods (Test)
        function aCombinedTableLeadsBackToTheProfileItWasMadeFrom(tc)
            stem = "SUBJ-ID-1174IHC_ECM26A260608S1_1A_L_WFA-PV_Z3_260616_1";
            data = string(fullfile(tc.Top, "SUBJ-1", "s1"));
            values = string(fullfile(data, stem + "_values.csv"));
            edit = histdb.Run("histology_analysis/roi_edit");
            write_values_csv(values, (0:9)', (1:10)');
            edit.output(values, Kind = "roi_profile");
            edit.finish();
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(edit.RunId), "done");

            out = string(fullfile(tc.Top, "analysis", "combined.csv"));
            mkdir(fileparts(out));
            combine_values_csv(data, outCSV = out);
            d = dir(fullfile(fileparts(out), ".provenance", "*.json"));
            tc.assertNumElements(d, 1);
            rec = jsondecode(fileread(fullfile(d.folder, d.name)));
            tc.verifyEqual(labclient.Outbox.stateOf(string(rec.run_id)), "pending", "kept in the outbox");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(string(rec.run_id)), "done");

            made = jsondecode(fileread(edit.SidecarFile));
            E = tc.Fake.Inputs;
            tc.verifyTrue(any(lower(E.event_id) == lower(string(rec.run_id)) & ...
                lower(E.artifact_id) == lower(string(made.outputs.artifact_id))), ...
                "the combine is an analysis with an input edge to the profile it read");
        end

        function anOverwrittenFileIsRecordedReplaced(tc)
            r1 = tc.writeAgain("first");
            labclient.Sync.flush(Budget = 10);
            r2 = tc.writeAgain("second, longer");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(r1.RunId), "done");
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "done");
            rec1 = jsondecode(fileread(r1.SidecarFile));
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(string(rec2.outputs.replaces_artifact_id), string(rec1.outputs.artifact_id));
            tc.verifyEqual(string(rec2.outputs.replaces_run_id), r1.RunId);
            D = tc.Fake.Dispositions;
            tc.verifyEqual(string(D.artifact_id(D.disposition == "replaced")), string(rec1.outputs.artifact_id));
            tc.verifyEqual(tc.presentAt(), string(rec2.outputs.artifact_id), "only the second file is present");
        end

        function anOverwrittenFileWithNoEarlierRecordHasNoReplaces(tc)
            tc.writeFile("analysis/out.csv", "written before histdb kept records");
            run = tc.writeAgain("new bytes");
            rec = jsondecode(fileread(run.SidecarFile));
            tc.verifyTrue(isfield(rec.outputs, "replaces_sha256") && strlength(string(rec.outputs.replaces_sha256)) > 0);
            tc.verifyEqual(string(rec.outputs.replaces_artifact_id), "");
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyEqual(string(b.record.outputs(1).replaces), "");
            tc.verifyEmpty(b.after);
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done", "sent as before");
        end

        function theSameBytesWrittenAgainReplaceNothing(tc)
            r1 = tc.writeAgain("same");
            r2 = tc.writeAgain("same");
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(string(rec2.outputs.replaces_artifact_id), "");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(r1.RunId), "done");
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "done");
            tc.verifyNumElements(tc.presentAt(), 1);
        end

        function aChainOfThreeRunsLeavesOneFilePresent(tc)
            r1 = tc.writeAgain("one");
            r2 = tc.writeAgain("two!");
            r3 = tc.writeAgain("three!!");
            labclient.Sync.flush(Budget = 20);
            for r = [r1 r2 r3]
                tc.verifyEqual(labclient.Outbox.stateOf(r.RunId), "done");
            end
            rec3 = jsondecode(fileread(r3.SidecarFile));
            tc.verifyEqual(tc.presentAt(), string(rec3.outputs.artifact_id));
            tc.verifyEqual(nnz(tc.Fake.Dispositions.disposition == "replaced"), 2);
        end

        function anEarlierFileInTheDatabaseIsReplacedWhateverTheOutboxHolds(tc)
            r1 = tc.writeAgain("first");
            labclient.Sync.flush(Budget = 10);
            tc.Restore{end + 1} = labclient.DB.useTemporary();   % an outbox that never held the first record
            tc.verifyEqual(labclient.Outbox.stateOf(r1.RunId), "");
            r2 = tc.writeAgain("second, longer");
            [b, ~] = labclient.Outbox.read(r2.RunId);
            rec1 = jsondecode(fileread(r1.SidecarFile));
            tc.verifyEqual(string(b.record.outputs(1).replaces), string(rec1.outputs.artifact_id));
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "done");
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(tc.presentAt(), string(rec2.outputs.artifact_id));
            D = tc.Fake.Dispositions;
            tc.verifyEqual(string(D.artifact_id(D.disposition == "replaced")), string(rec1.outputs.artifact_id));
        end

        function anEarlierFileTheDatabaseLacksIsSkippedNotFailed(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            tc.writeAgain("first");          % kept on disk only, never sent
            s.Enabled = true;
            labclient.Settings.save(s);
            r2 = tc.writeAgain("second, longer");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "done", "not held, not failed");
            tc.verifyEqual(nnz(tc.Fake.Dispositions.disposition == "replaced"), 0);
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(tc.presentAt(), string(rec2.outputs.artifact_id));
        end

        function theEarlierRecordIsFoundUnderAnotherDrivePrefix(tc)
            r1 = tc.writeAgain("first");
            labclient.Sync.flush(Budget = 10);
            rec1 = jsondecode(fileread(r1.SidecarFile));
            other = rec1;
            other.outputs.path = "Z:\\share\\" + upper(extractAfter(string(rec1.outputs.path), strlength(tc.Top) + 1));
            fid = fopen(r1.SidecarFile, "w");
            fwrite(fid, uint8(char(jsonencode(other, PrettyPrint = true))));
            fclose(fid);
            r2 = tc.writeAgain("second, longer");
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(string(rec2.outputs.replaces_artifact_id), string(rec1.outputs.artifact_id));
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(tc.presentAt(), string(rec2.outputs.artifact_id));
        end

        function theSameRecordFileGivesTheSameBundleWhateverTheOutboxHolds(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            r1 = tc.writeAgain("first");
            r2 = tc.writeAgain("second, longer");
            s.Enabled = true;
            labclient.Settings.save(s);
            tc.verifyEqual(statusOf(r2.SidecarFile), "added");
            before = labclient.Outbox.read(r2.RunId);
            tc.verifyEqual(statusOf(r1.SidecarFile), "added");
            tc.verifyEqual(statusOf(r2.SidecarFile), "unchanged", "the same bundle: one digest");
            tc.verifyEqual(labclient.Outbox.read(r2.RunId), before);
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(r1.RunId), "done");
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "done");
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(tc.presentAt(), string(rec2.outputs.artifact_id));
        end

        function theTwoRecordsSentInOneFlushArriveInOrder(tc)
            r1 = tc.writeAgain("first");
            r2 = tc.writeAgain("second, longer");
            tc.verifyEqual(labclient.Outbox.stateOf(r1.RunId), "pending");
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "pending");
            labclient.Sync.flush(Budget = 20);
            tc.verifyEqual(labclient.Outbox.stateOf(r1.RunId), "done");
            tc.verifyEqual(labclient.Outbox.stateOf(r2.RunId), "done");
            rec1 = jsondecode(fileread(r1.SidecarFile));
            rec2 = jsondecode(fileread(r2.SidecarFile));
            tc.verifyEqual(tc.presentAt(), string(rec2.outputs.artifact_id));
            D = tc.Fake.Dispositions;
            tc.verifyEqual(string(D.artifact_id(D.disposition == "replaced")), string(rec1.outputs.artifact_id));
        end

        function theClientIsLoadedAndTheProgramRegistered(tc)
            [ok, why] = histdb.available();
            tc.verifyTrue(ok);
            tc.verifyEqual(why, "");
            run = tc.oneRun();
            run.finish();
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId, Tool = "histology_analysis"), "pending");
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyEqual(string(b.tool), "histology_analysis");
        end

        function aRunIsQueuedAndSentOnce(tc)
            run = tc.oneRun();
            run.finish();
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "pending");
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyTrue(labclient.Bundles.isSealed(b), "every file's SHA-256 is known: sealed");
            tc.verifyEqual(b.record.event.event_type, "analysis");
            tc.verifyEqual(string(b.record.event.detail.pipeline_name), "histology_analysis/test_step");

            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
            ids = string({tc.Fake.Events.event_id});
            tc.verifyEqual(nnz(ids == run.RunId), 1);
            tc.verifyTrue(any(tc.Fake.Artifacts.produced_by_event_id == run.RunId));
        end

        function aRecordForOneSubjectIsSentForIt(tc)
            run = tc.oneRun(Subject = "SUBJ-1");
            run.finish();
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
            e = tc.Fake.Events(string({tc.Fake.Events.event_id}) == run.RunId);
            tc.verifyEqual(string(e.subject_id), "SUBJ-1");
        end

        function aSubjectTheDatabaseLacksHoldsTheRecord(tc)
            run = tc.oneRun(Subject = "SUBJ-ID-404");
            run.finish();
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "held");
        end

        function backfillQueuesWhatWasKeptWhileOffAndOnlyOnce(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            run = tc.oneRun();
            run.finish();
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "", "the database was off: kept on disk only");

            s.Enabled = true;
            labclient.Settings.save(s);
            r = histdb.backfill(tc.Top);
            tc.verifyEqual([r.found r.queued r.already r.failed], [1 1 0 0]);
            r = histdb.backfill(tc.Top);
            tc.verifyEqual([r.found r.queued r.already], [1 0 1]);

            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
        end

        function theSameRecordQueuedTwiceIsOneRecord(tc)
            run = tc.oneRun();
            file = run.finish();
            [kept, status] = histdb.recordAnalysis(file);
            tc.verifyTrue(kept, "the record is in the outbox");
            tc.verifyEqual(status, "unchanged");
        end

        function anUnreachableServerLeavesItWaiting(tc)
            tc.Fake.Reachable = false;
            run = tc.oneRun();
            t = tic;
            run.finish();
            tc.verifyLessThan(toc(t), 3, "finishing a run never waits for the server");
            labclient.Sync.flush(Budget = 2);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "pending");
        end

        function theSameBytesAgainAreOneFileAndWhatFollowsReplacesIt(tc)
            r1 = tc.writeAgain("same");
            r2 = tc.writeAgain("same");
            r3 = tc.writeAgain("other bytes");
            rec1 = jsondecode(fileread(r1.SidecarFile));
            rec2 = jsondecode(fileread(r2.SidecarFile));
            rec3 = jsondecode(fileread(r3.SidecarFile));
            tc.verifyEqual(string(rec2.outputs.artifact_id), string(rec1.outputs.artifact_id), ...
                "the same bytes at the same place are the file the first run registered");
            tc.verifyEqual(string(rec3.outputs.replaces_artifact_id), string(rec1.outputs.artifact_id), ...
                "what is replaced is the artifact the database holds");
            labclient.Sync.flush(Budget = 20);
            for r = [r1 r2 r3]
                tc.verifyEqual(labclient.Outbox.stateOf(r.RunId), "done");
            end
            tc.verifyEqual(tc.presentAt(), string(rec3.outputs.artifact_id), "one file present at the path");
            D = tc.Fake.Dispositions;
            tc.verifyEqual(string(D.artifact_id(D.disposition == "replaced")), string(rec1.outputs.artifact_id));
        end

        function ofTwoEarlierRecordsOfTheSameBytesTheFirstIsTheOneReplaced(tc)
            % records written before a rerun of the same bytes shared its artifact: each has an id of its own
            r1 = tc.writeAgain("same");
            labclient.Sync.flush(Budget = 10);
            r2 = tc.writeAgain("same");
            rec1 = jsondecode(fileread(r1.SidecarFile));
            rec2 = jsondecode(fileread(r2.SidecarFile));
            rec2.outputs.artifact_id = char(labclient.Bundles.newId());
            fid = fopen(r2.SidecarFile, "w");
            fwrite(fid, uint8(char(jsonencode(rec2, PrettyPrint = true))));
            fclose(fid);
            r3 = tc.writeAgain("other bytes");
            rec3 = jsondecode(fileread(r3.SidecarFile));
            tc.verifyEqual(string(rec3.outputs.replaces_artifact_id), string(rec1.outputs.artifact_id), ...
                "the first record of those bytes is the one whose artifact the database holds");
            tc.verifyEqual(string(rec3.outputs.replaces_run_id), r1.RunId);
        end

        function aRunIsRecordedForTheLoginItWasMadeUnder(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            run = tc.oneRun();
            file = run.finish();            % made as jdoe, kept on disk only
            rec = jsondecode(fileread(file));
            tc.verifyEqual(string(rec.db_username), "jdoe");

            s.Enabled = true;
            s.Username = "asmith";          % another person queues it
            labclient.Settings.save(s);
            labclient.Secrets.setFake(labclient.Settings.load(), tc.Fake.Password);
            r = histdb.backfill(tc.Top);
            tc.verifyEqual(r.queued, 1);
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyEqual(string(b.captured_by.db_username), "jdoe", "the record says whose run it is");
            labclient.Sync.flush(Budget = 10);
            tc.verifyNotEqual(labclient.Outbox.stateOf(run.RunId), "done", "not sent as the other person's work");
            tc.verifyFalse(any(string({tc.Fake.Events.event_id}) == run.RunId));
        end

        function backfillLeavesOutAnotherUsersRunsThatNameNoLogin(tc)
            old = string(getenv("USERNAME"));
            setenv("USERNAME", "tester");
            tc.addTeardown(@() setenv("USERNAME", char(old)));
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            run = tc.oneRun();
            file = run.finish();
            rec = jsondecode(fileread(file));
            rec.db_username = '';           % as a run made without the client, by someone else
            rec.os_user = 'someone_else';
            fid = fopen(file, "w");
            fwrite(fid, uint8(char(jsonencode(rec, PrettyPrint = true))));
            fclose(fid);
            s.Enabled = true;
            labclient.Settings.save(s);

            r = histdb.backfill(tc.Top);
            tc.verifyEqual([r.found r.queued r.others], [1 0 1]);
            tc.verifySubstring(r.message, "left out");
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "");
            r = histdb.backfill(tc.Top, Others = true);
            tc.verifyEqual([r.queued r.others], [1 0]);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "pending");
        end

        function theRecordIsTheSameWhereverItsFileIsReadFrom(tc)
            run = tc.oneRun();
            file = run.finish();
            [~, name, ext] = fileparts(file);
            elsewhere = fullfile(tc.Top, "elsewhere");
            mkdir(elsewhere);
            copy = string(fullfile(elsewhere, name + ext));
            copyfile(file, copy);
            tc.verifyEqual(statusOf(copy), "unchanged", "the same record under another folder: one digest");
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifySubstring(string(b.record.event.attributes_json), name + ext);
            tc.verifyFalse(contains(string(b.record.event.attributes_json), "elsewhere"));
        end

        function theEventCarriesTheWholeRecordAndItsFile(tc)
            run = tc.oneRun();
            file = run.finish();
            rec = jsondecode(fileread(file));
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyEqual(string(b.record.event.detail.parameters_json), string(fileread(file)), ...
                "the parameters are the record, as its file holds it");
            own = b.record.outputs(string({b.record.outputs.artifact_id}) == string(rec.record_artifact_id));
            tc.assertNumElements(own, 1, "the record's file is an output of its event");
            tc.verifyEqual(string(own.path), string(file));
            tc.verifyEqual(string(own.role), "report");
            tc.verifyEqual(string(own.kind), "run_record");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
            A = tc.Fake.Artifacts;
            tc.verifyTrue(any(lower(string(A.artifact_id)) == lower(string(rec.record_artifact_id))), ...
                "the record's file is registered in the database");
        end

        function anInputIsLinkedWhenItsProducerArrivesLater(tc)
            s = labclient.Settings.load();
            s.Enabled = false;                       % the producer's record is kept on disk only
            labclient.Settings.save(s);
            made = tc.writeFile("SUBJ-1/s2/p_values.csv", "5,6");
            producer = histdb.Run("histology_analysis/roi_edit");
            producer.output(made, Kind = "roi_profile");
            rec1 = jsondecode(fileread(producer.finish()));
            s.Enabled = true;
            labclient.Settings.save(s);

            consumer = histdb.Run("histology_analysis/test_step");
            consumer.input(made, Kind = "line_profile");
            consumer.output(tc.writeFile("analysis/from_p.csv", "p"));
            consumer.finish();
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(consumer.RunId), "done", "sent before its input's producer");

            r = histdb.backfill(tc.Top);
            tc.verifyEqual(r.queued, 1, "the producer's record, kept now");
            labclient.Sync.flush(Budget = 20);
            labclient.Sync.flush(Budget = 20);
            tc.verifyEqual(labclient.Outbox.stateOf(producer.RunId), "done");
            E = tc.Fake.Inputs;
            tc.verifyTrue(any(lower(E.event_id) == lower(consumer.RunId) & ...
                lower(E.artifact_id) == lower(string(rec1.outputs(1).artifact_id))), ...
                "the input is linked to the file its producer wrote, though the producer arrived later");
        end

        function aRecordThatCannotBeKeptIsALineInTheLogAndNoError(tc)
            bad = tc.writeFile("analysis/.provenance/not-a-record.json", "{ this is not JSON");
            lastwarn("");
            [kept, status, why] = histdb.recordAnalysis(bad);   % never an error
            tc.verifyFalse(kept);
            tc.verifyEqual(status, "failed");
            tc.verifyNotEqual(why, "");
            [msg, id] = lastwarn();
            tc.verifyEqual(string(id), "histdb:NotRecorded");
            tc.verifyTrue(startsWith(string(msg), "Lab database: the run was not recorded ("), ...
                "one line in the log, in the guide's words");
        end

        function flushSendsWhatWaitsAndNothingWhileARunIsGoing(tc)
            run = tc.oneRun();
            run.finish();
            busy = histdb.suspend();
            res = histdb.flush(Budget = 5);
            tc.verifyEqual(res.sent, 0);
            tc.verifySubstring(res.message, "Nothing was sent");
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "pending");
            clear busy
            res = histdb.flush(Budget = 10);
            tc.verifyEqual(res.sent, 1);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
        end

        function theSenderStartsWithoutAWindow(tc)
            % The client makes no timer while a test sends by hand, so what is
            % looked at is whether it was asked to start one.
            tc.verifyFalse(startsTheSender(@() histdb.capturing()), "asking whether records are kept starts nothing");
            tc.verifyTrue(startsTheSender(@() histdb.start()), "start is the client's own");
            run = tc.oneRun();
            tc.verifyTrue(startsTheSender(@() run.finish()), "a script that kept a record has no window to send it");
        end

        function theImageBrowserShowsTheLampAndTheDatabaseWindow(tc)
            app = HistologyImageBrowser();
            tc.addTeardown(@() delete(app.Fig));
            tc.verifyNumElements(findall(app.Fig, "Tag", "LabClientLamp"), 1, "the lamp is in the status bar");
            menu = findall(app.Fig, "Tag", "LabDatabaseMenu");
            tc.verifyNumElements(menu, 1, "Help > Lab Database...");
            tc.verifyTrue(startsWith(string(menu.Text), "Lab Database..."));
            for tag = ["LabDatabaseHelpMenu", "LabDatabaseLampHelpMenu", "LabDatabaseWindowHelpMenu"]
                tc.verifyNumElements(findall(app.Fig, "Tag", tag), 1, "Help > " + tag);
            end
            keys = HistologyImageBrowser.keyBindings();
            tc.verifyTrue(any(arrayfun(@(b) b.Action == "labDatabase" && b.Key == "d" ...
                && isequal(b.Modifier, ["control", "shift"]), keys)), ...
                "Ctrl+Shift+D opens the Database window, as in every lab program");
            tc.verifyTrue(any(arrayfun(@(b) b.Action == "toggleDataColumn" && b.Key == "l" ...
                && isequal(b.Modifier, ["control", "shift"]), keys)), "the data column is Ctrl+Shift+L");
        end

        function helpOpensTheClientsPagesAndThisProgramsOwn(tc)
            seen = containers.Map();                  % the addresses asked for, in place of a browser
            restore = labclient.Help.useBrowser(@(u) noteAddress(seen, u));
            tc.addTeardown(@() delete(restore));

            histdb.openHelp("lamp");
            tc.verifyEqual(keys(seen), {char(labclient.Help.url("lamp"))});
            tc.verifySubstring(labclient.Help.url("lamp"), "#the-lamp");
            remove(seen, keys(seen));

            histdb.openHelp("database_window");
            tc.verifyEqual(keys(seen), {char(labclient.Help.url("database_window"))});
            tc.verifySubstring(labclient.Help.url("database_window"), "#the-database-window");
            remove(seen, keys(seen));

            histdb.openHelp("page", Browser = @(u) noteAddress(seen, u));
            tc.verifyEqual(keys(seen), {'https://github.com/dstolz/histology_analysis/wiki/Lab-Database'});
        end

        function nothingIsSentFromTheStartOfARunToItsEnd(tc)
            tc.assertFalse(labclient.Sync.suspended());
            waiting = tc.oneRun();
            waiting.finish();
            tc.verifyFalse(labclient.Sync.suspended(), "a finished run holds nothing");

            run = tc.oneRun();
            tc.verifyTrue(labclient.Sync.suspended());
            res = histdb.flush(Budget = 5);
            tc.verifyEqual(res.sent, 0);
            labclient.Sync.tick();
            tc.verifyEqual(labclient.Outbox.stateOf(waiting.RunId), "pending", "the timer sends nothing either");
            run.finish();
            tc.verifyFalse(labclient.Sync.suspended());

            batch = histdb.suspend();                 % a batch's own hold around its run
            run = tc.oneRun();
            run.fail(MException("test:boom", "boom"));
            tc.verifyTrue(labclient.Sync.suspended(), "the run gives back its own hold, not the batch's");
            clear batch
            tc.verifyFalse(labclient.Sync.suspended());

            run = tc.oneRun();                        % left by an error, never finished
            tc.verifyTrue(labclient.Sync.suspended());
            clear run
            tc.verifyFalse(labclient.Sync.suspended());
        end

        function theRecordIsTheSameWhenItsFolderIsReachedByAnotherPath(tc)
            run = tc.oneRun();
            file = run.finish();
            [~, name, ext] = fileparts(file);
            copy = string(fullfile(tc.Top, name + ext));
            copyfile(file, copy);
            aged = java.io.File(char(copy));
            aged.setLastModified(1.6e12);             % another time than the original's
            movefile(fullfile(tc.Top, "analysis"), fullfile(tc.Top, "moved"));
            tc.verifyEqual(statusOf(copy), "unchanged", "one digest, though the original is nowhere here");
            moved = string(fullfile(tc.Top, "moved", ".provenance", name + ext));
            tc.verifyEqual(statusOf(moved), "unchanged");

            rec = jsondecode(fileread(copy));
            [b, ~] = labclient.Outbox.read(run.RunId);
            own = b.record.outputs(string({b.record.outputs.artifact_id}) == string(rec.record_artifact_id));
            tc.assertNumElements(own, 1);
            tc.verifyEqual(own.path, file);
            tc.verifyEqual(own.sha256, labclient.fileSha256(copy));
            d = dir(copy);
            tc.verifyEqual(own.bytes, double(d.bytes));
        end

        function aRecordThatDoesNotSayWhereItWasPutIsKeptAsItAlwaysWas(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            run = tc.oneRun();
            file = run.finish();
            rec = jsondecode(fileread(file));         % as records were written before these members were
            rec = rmfield(rec, ["record_file", "removed"]);
            rec.outputs = {rmfield(rec.outputs, "not_hashed")};
            rec.inputs = {rmfield(rec.inputs, ["not_hashed", "changed_since_read"])};
            fid = fopen(file, "w");
            fwrite(fid, unicode2native(jsonencode(rec, PrettyPrint = true), "UTF-8"));
            fclose(fid);
            s.Enabled = true;
            labclient.Settings.save(s);

            r = histdb.backfill(tc.Top);
            tc.verifyEqual([r.found r.queued r.failed], [1 1 0]);
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyTrue(labclient.Bundles.isSealed(b));
            own = b.record.outputs(string({b.record.outputs.artifact_id}) == string(rec.record_artifact_id));
            tc.assertNumElements(own, 1, "its file is beside the outputs here: it is an output");
            there = labclient.Bundles.snapshot(file);
            tc.verifyEqual(own.path, file);
            tc.verifyEqual(own.bytes, there.bytes);
            tc.verifyEqual(own.mtime, there.mtime, "the time of the file on disk, as before");
            tc.verifyEqual(statusOf(file), "unchanged");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
        end

        function backfillFindsARecordKeptWithTheBackups(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            copy = tc.writeFile("SUBJ-1/s1/.roi_backup/a.roi.20260101T000000.bak", "r");
            run = histdb.Run("histology_analysis/roi_remove");   % a removal: the backups are its only files
            run.output(copy, Kind = "roi_backup");
            file = run.finish();
            tc.verifyEqual(string(fileparts(file)), ...
                string(fullfile(tc.Top, "SUBJ-1", "s1", ".roi_backup", ".provenance")));
            s.Enabled = true;
            labclient.Settings.save(s);

            r = histdb.backfill(tc.Top);
            tc.verifyEqual([r.found r.queued r.failed], [1 1 0]);
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
        end

        function aRunWithAMissingOutputIsStillSent(tc)
            run = tc.oneRun();
            missing = string(fullfile(tc.Top, "analysis", "never_written.csv"));
            run.output(missing, Kind = "test_output");
            tc.verifyWarning(@() run.finish(), "histdb:Provenance");
            [b, ~] = labclient.Outbox.read(run.RunId);
            tc.verifyTrue(labclient.Bundles.isSealed(b), "every output it names can be hashed");
            tc.verifyFalse(any(string({b.record.outputs.path}) == missing));
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
        end

        function backfillSaysTheRecordsAreSentWhileMatlabStaysOpen(tc)
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            run = tc.oneRun();
            run.finish();
            s.Enabled = true;
            labclient.Settings.save(s);

            top = tc.Top;
            said = string(evalc("histdb.backfill(top);"));
            tc.verifySubstring(said, "Looking for provenance records under " + top);
            tc.verifySubstring(said, "1 put in the outbox now");
            tc.verifySubstring(said, "while this MATLAB stays open");
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "pending");

            r = histdb.backfill(top);
            tc.verifyFalse(contains(r.message, "stays open"), "nothing was put there this time");
        end

        function aFileThatCouldNotBeHashedHereIsHashedByTheClient(tc)
            % as a run records an output another program held when the run ended
            s = labclient.Settings.load();
            s.Enabled = false;
            labclient.Settings.save(s);
            run = tc.oneRun();
            file = run.finish();
            rec = jsondecode(fileread(file));
            rec.outputs.sha256 = '';
            rec.outputs.not_hashed = 'it was locked';
            fid = fopen(file, "w");
            fwrite(fid, unicode2native(jsonencode(rec, PrettyPrint = true), "UTF-8"));
            fclose(fid);
            s.Enabled = true;
            labclient.Settings.save(s);
            tc.verifyEqual(statusOf(file), "added");
            labclient.Sync.flush(Budget = 10);
            tc.verifyEqual(labclient.Outbox.stateOf(run.RunId), "done");
        end
    end
end


function tf = startsTheSender(fcn)
%STARTSTHESENDER True when calling FCN calls the client's Sync.start, by the profiler's list of what ran.
profile('clear');
profile('on');
off = onCleanup(@() profile('off'));
fcn();
ran = profile('info').FunctionTable;
clear off
files = string({ran.FileName});
names = string({ran.FunctionName});
tf = any(endsWith(files, "Sync.m") & endsWith(names, "start"));
end

function status = noteAddress(seen, url)
%NOTEADDRESS Stand in for the web browser: keep URL as a key of the map SEEN.
seen(char(url)) = true;
status = 0;
end

function status = statusOf(file)
%STATUSOF What histdb.recordAnalysis answered for FILE: "added", "unchanged", ...
[~, status] = histdb.recordAnalysis(file);
end
