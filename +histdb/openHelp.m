function openHelp(topic, opts)
%HISTDB.OPENHELP Help about the lab database, in the web browser.
%   histdb.openHelp()                                  % this program's "Lab database" wiki page
%   histdb.openHelp("lamp", Parent = fig)              % the client wiki: the lamp
%   histdb.openHelp("database_window", Parent = fig)   % the client wiki: the Database window
%
% The apps' Help menus call this. The lamp and the Database window are the lab
% database client's, so their help is the client's own (labclient.Help, which
% says on Parent when it cannot open the page). Without the client, and for
% "page" or a topic not named here, this program's page is opened.
%
% Browser is for the tests: status = Browser(url) is called in place of the
% web browser for this program's page (the client's pages have
% labclient.Help.useBrowser).
%
% Never an error: a page that could not be opened is one line in the log.
%
% See also HISTDB.OPENWINDOW, LABCLIENT.HELP.

arguments
    topic (1,1) string = "page"
    opts.Parent = []
    opts.Browser = []
end

try
    if ismember(topic, ["lamp", "database_window"]) && histdb.available()
        labclient.Help.open(topic, opts.Parent);
        return
    end

    url = "https://github.com/dstolz/histology_analysis/wiki/Lab-Database";
    if isempty(opts.Browser)
        status = web(char(url), "-browser");
    else
        status = opts.Browser(url);
    end
    if status ~= 0
        warning("histdb:Help", "Lab database: the help page was not opened (no web browser took %s).", url);
    end
catch ME
    warning("histdb:Help", "Lab database: the help page was not opened (%s).", ME.message);
end

end
