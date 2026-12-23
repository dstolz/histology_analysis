function files = source_files(data)
%SOURCE_FILES The files an analysis was prepared from, none when it does not say.

files = strings(0, 1);

if isfield(data, "options") && isstruct(data.options) && ...
        isfield(data.options, "sourceFiles")
    files = reshape(string(data.options.sourceFiles), [], 1);
    files = files(~ismissing(files) & files ~= "");
end

end
