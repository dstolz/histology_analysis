function copySummary(obj)
    %COPYSUMMARY Put a written account of the view on the clipboard.
    % The account itself is SUMMARYTEXT's.

    try
        clipboard("copy", obj.summaryText())
    catch ME
        uialert(obj.Fig, ME.message, "Could not copy the summary");
        return
    end

    obj.setNotice("View summary copied to the clipboard");

end
