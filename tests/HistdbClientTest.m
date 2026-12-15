classdef HistdbClientTest < matlab.unittest.TestCase
    %HISTDBCLIENTTEST histdb with the lab database client: records reach the outbox and are sent once.
    %
    %   Needs the lab database client (the submodule
    %   external/CarasLabDB-client, MATLAB R2024b or later); skipped without
    %   it. Everything runs against labclient.FakeBackend in a temporary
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
            setenv("HISTDB_NO_CLIENT", "");
            tc.addTeardown(@() setenv("HISTDB_NO_CLIENT", char(old)));
            tc.assumeTrue(histdb.available(Refresh = true), ...
                "The lab database client is not usable here (submodule not checked out, or MATLAB older than R2024b).");
        end
    end

    methods (TestMethodSetup)
        function isolate(tc)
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
            tc.verifyEqual(histdb.enqueue(r2.SidecarFile), "added");
            before = labclient.Outbox.read(r2.RunId);
            tc.verifyEqual(histdb.enqueue(r1.SidecarFile), "added");
            tc.verifyEqual(histdb.enqueue(r2.SidecarFile), "unchanged", "the same bundle: one digest");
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
            tc.verifyEqual(histdb.enqueue(file), "unchanged");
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
    end
end
