function ylabelf(varargin)

% An axes (or layout) handle may come first; otherwise the current axes is used.
target = {};
os = varargin{1};
if ~ischar(os) && ~isstring(os) && isscalar(os) && isgraphics(os)
    target = {os};
    varargin(1) = [];
end

str = sprintf(varargin{:});
ylabel(target{:}, str, Interpreter = "none");