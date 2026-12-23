function write_plot(f, filename, background, dpi)
%WRITE_PLOT Write the figure F to a file, in the format its extension names.
% BACKGROUND is what BACKGROUNDARG gives for that format, and DPI the
% resolution of the bitmap formats.

[~, ~, ext] = fileparts(filename);

switch lower(string(ext))

    case ".fig"
        % SAVEFIG records the figure as it stands, its visibility
        % included, and the export figure is drawn out of sight: a .fig
        % saved from it as it is would open into a window nobody can see.
        f.Visible = "on";
        savefig(f, char(filename))

    case ".svg"
        % PRINT writes the SVG, and it has no background of its own to be
        % told about: the paper is the figure's color, and only if the
        % figure is also told not to have it turned white on the way out.
        if background == "none"
            set(f, Color = "none", InvertHardcopy = "off")
        end

        print(f, '-dsvg', char(filename))

    case {".pdf", ".eps"}
        exportgraphics(f, filename, ContentType = "vector", ...
            BackgroundColor = background)

    otherwise
        exportgraphics(f, filename, Resolution = dpi, ...
            BackgroundColor = background)
end

end
