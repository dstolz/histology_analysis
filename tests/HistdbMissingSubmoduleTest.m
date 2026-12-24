classdef HistdbMissingSubmoduleTest < matlab.unittest.TestCase
    %HISTDBMISSINGSUBMODULETEST A clone whose submodule is not checked out: recording is off, nothing else changes.
    %
    %   The state every existing clone is in after a pull. The real folder is
    %   never touched: +histdb, ECM_Analysis, tools and histology_code_version are copied to a
    %   temporary program folder that has no external/, the client and this
    %   checkout are taken off the MATLAB path for the test (restored after),
    %   and the door is used as it is (HISTDB_NO_CLIENT is not set). Skipped in
    %   a run that sets it.

    properties
        Top string
        SavedPath string
        OldNoClient string
    end

    methods (TestMethodSetup)
        function remember(tc)
            tc.SavedPath = string(path);
            tc.OldNoClient = string(getenv("HISTDB_NO_CLIENT"));
            tc.assumeNotEqual(tc.OldNoClient, "1", ...
                "This run keeps the lab database client off (HISTDB_NO_CLIENT=1).");
            tc.addTeardown(@() tc.restore());
            tc.Top = string(tempname);
            mkdir(tc.Top);
        end
    end

    methods
        function restore(tc)
            path(char(tc.SavedPath));
            setenv("HISTDB_NO_CLIENT", char(tc.OldNoClient));
            clear functions
            histdb.available(Refresh = true);
            if isfolder(tc.Top); rmdir(tc.Top, "s"); end
        end
    end

    methods (Test)
        function withoutTheSubmoduleOnlyRecordingIsOff(tc)
            % reference: the real checkout, no client at all
            setenv("HISTDB_NO_CLIENT", "1");
            histdb.available(Refresh = true);
            [H, projectFile] = ecm_test_fixture(fullfile(tc.Top, "project"));
            mat = fullfile(tc.Top, "analysis", "full.mat");
            mkdir(fileparts(mat));
            ecm_attach_project_info(H, projectFile, SaveTo = mat);
            refDir = fullfile(tc.Top, "ref");
            ref = [];
            evalc("ref = ecm_export_for_r(mat, refDir);");
            refProfiles = string(fileread(ref.profiles));
            refSections = string(fileread(ref.sections));

            % a program folder with no external/
            prog = fullfile(tc.Top, "program");
            repo = fileparts(fileparts(mfilename("fullpath")));
            mkdir(prog);
            copyfile(fullfile(repo, "+histdb"), fullfile(prog, "+histdb"));
            copyfile(fullfile(repo, "ECM_Analysis"), fullfile(prog, "ECM_Analysis"));
            copyfile(fullfile(repo, "tools"), fullfile(prog, "tools"));
            copyfile(fullfile(repo, "histology_browser", "histology_code_version.m"), prog);
            tc.verifyFalse(isfolder(fullfile(prog, "external")));

            % the client and this checkout off the path
            for p = reshape(string(strsplit(path, pathsep)), 1, [])
                if p == "" || startsWith(p, matlabroot); continue; end
                if isfolder(fullfile(p, "+labclient")) || startsWith(p, string(repo), IgnoreCase = true)
                    rmpath(char(p));
                end
            end
            addpath(fullfile(prog, "ECM_Analysis"), fullfile(prog, "tools"), prog);
            setenv("HISTDB_NO_CLIENT", "");
            clear functions
            tc.verifyEqual(string(which("histdb.available")), string(fullfile(prog, "+histdb", "available.m")));
            tc.verifyEqual(exist("labclient.Api", "class"), 0);

            lastwarn("");
            [ok, why] = histdb.available(Refresh = true);
            tc.verifyFalse(ok);
            tc.verifySubstring(why, "git submodule update --init");
            tc.verifyFalse(histdb.capturing());

            outDir = fullfile(tc.Top, "got");
            got = [];
            evalc("got = ecm_export_for_r(mat, outDir);");
            tc.verifyEqual(string(fileread(got.profiles)), refProfiles, "profiles CSV, byte for byte");
            tc.verifyEqual(string(fileread(got.sections)), refSections, "sections CSV, byte for byte");
            tc.verifyNumElements(dir(fullfile(outDir, ".provenance", "*.json")), 1, "the provenance record is still written");
            tc.verifyEqual(string(lastwarn()), "", "nothing warned");

            r = histdb.backfill(tc.Top);
            tc.verifyEqual(r.queued, 0);
            tc.verifyFalse(isempty(histdb.suspend()));
            evalc("histdb.openWindow()");
            tc.verifyEqual(string(lastwarn()), "", "nothing warned");

            % the client's help is not here: this program's page instead (never a real browser)
            % (built-in functions only: this file's folder is off the path here)
            asked = evalc('histdb.openHelp("lamp", Browser = @(u) 0 * fprintf("%s", u));');
            tc.verifyEqual(string(asked), "https://github.com/dstolz/histology_analysis/wiki/Lab-Database");
            tc.verifyEqual(string(lastwarn()), "", "nothing warned");
        end
    end
end
