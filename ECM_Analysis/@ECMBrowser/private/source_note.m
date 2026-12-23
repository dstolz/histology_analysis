function note = source_note(data)
%SOURCE_NOTE Say that the record of a save cannot name the files the sections came from.

note = "";

if isempty(source_files(data))
    note = " | the source files are not known, so its record does not name them: " + ...
        "give ecm_prepare_analysis_data sourceFiles = the file the sections were loaded from";
end

end
