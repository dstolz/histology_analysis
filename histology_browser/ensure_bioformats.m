function ensure_bioformats()
%ENSURE_BIOFORMATS Put Bio-Formats on the path, looking in the usual places.
%   ensure_bioformats()
%
% The MATLAB path is easily lost — a startup.m calling RESTOREDEFAULTPATH is
% enough — and losing it turns every .czi that read yesterday into an
% unreadable file. So look beside this toolbox before giving up.
%
% The toolbox is a folder inside the histology_analysis checkout, so a bfmatlab
% checked out next to that repository sits two levels up rather than one.
%
% Raises HistologyImageBrowser:BioFormatsMissing when it is in none of them.
%
% See also MAKE_CZI_PROJECTIONS, HISTOLOGYIMAGEBROWSER.

if exist("bfGetReader", "file") == 2
    return
end

toolboxRoot = fileparts(mfilename("fullpath"));
repositoryRoot = fileparts(toolboxRoot);

candidates = [ ...
    string(getenv("BFMATLAB_PATH")), ...
    string(fullfile(toolboxRoot, "bfmatlab")), ...
    string(fullfile(repositoryRoot, "bfmatlab")), ...
    string(fullfile(fileparts(repositoryRoot), "bfmatlab")), ...
    string(fullfile(userpath, "bfmatlab"))];

for iCandidate = 1:numel(candidates)
    candidate = candidates(iCandidate);

    if candidate ~= "" && isfile(fullfile(candidate, "bfGetReader.m"))
        addpath(char(candidate));
        return
    end
end

error("HistologyImageBrowser:BioFormatsMissing", ...
    "reading .czi needs the Bio-Formats bfmatlab folder on the MATLAB path. " + ...
    "Add it with addpath, put it beside this toolbox or the " + ...
    "histology_analysis checkout, or point the " + ...
    "BFMATLAB_PATH environment variable at it.")

end
