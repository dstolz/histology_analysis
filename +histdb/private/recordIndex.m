function t = recordIndex(folder, listed, changed)
%RECORDINDEX The outputs the provenance records in a .provenance folder name, each record read once.
%   t = recordIndex(folder)            % list the folder, read the records that are new or changed
%   t = recordIndex(folder, listed)    % within one run: a list a few seconds old is used as it is
%   recordIndex(folder, [], true)      % a record was written there: the next call lists it again
%
% T is a struct of columns, one row per output with an artifact id: name (the
% file's name in lower case), sha256, bytes, mtime, artifact_id, run_id and
% when (the run's finished_at as an instant, in seconds; Inf when it cannot be
% read, so that such a record is never taken for the earliest).
%
% What a record says is kept for this MATLAB under the record file's name,
% size and time, so a folder with hundreds of records is read once and not at
% every lookup. LISTED (a containers.Map the run holds) says when that run
% last listed each folder; every run lists a folder anew at first.

persistent known

keepSeconds = 5;   % how long one run uses a list without looking at the folder again

if isempty(known)
    known = containers.Map("KeyType", "char", "ValueType", "any");
end
key = char(folder);

if isKey(known, key)
    entry = known(key);
else
    entry = struct("files", strings(0, 1), "stamp", zeros(0, 2), "parts", {cell(0, 1)}, ...
        "all", noOutputs(), "fresh", false);
end

if nargin > 2 && changed
    entry.fresh = false;
    known(key) = entry; %#ok<NASGU> (a handle: the next call sees it)
    t = entry.all;
    return
end

inRun = nargin > 1 && isa(listed, "containers.Map");
if inRun && entry.fresh && isKey(listed, key) && toc(listed(key)) < keepSeconds
    t = entry.all;
    return
end

d = dir(fullfile(folder, "*.json"));
names = reshape(string({d.name}), [], 1);
stamp = [reshape(double([d.bytes]), [], 1), reshape(double([d.datenum]), [], 1)];

if ~(isequal(names, entry.files) && isequal(stamp, entry.stamp))
    parts = cell(numel(names), 1);
    [seen, at] = ismember(names, entry.files);
    for k = 1:numel(names)
        if seen(k) && isequal(stamp(k, :), entry.stamp(at(k), :))
            parts{k} = entry.parts{at(k)};
            continue
        end
        [parts{k}, wasRead] = outputsOf(string(fullfile(folder, names(k))));
        if ~wasRead
            stamp(k, :) = NaN;   % locked just now, say: read again next time
        end
    end
    entry.files = names;
    entry.stamp = stamp;
    entry.parts = parts;
    entry.all = joined(parts);
end

entry.fresh = true;
known(key) = entry;
if inRun
    listed(key) = tic; %#ok<NASGU> (a handle the run holds)
end
t = entry.all;
end

function [t, wasRead] = outputsOf(file)
%OUTPUTSOF The outputs the record FILE names; none for a file that is not a record. WASREAD is false when it could not be opened.
t = noOutputs();
wasRead = true;
try
    text = readTextUtf8(file);
catch
    wasRead = false;
    return
end
try
    rec = jsondecode(text);
    if ~isstruct(rec) || ~isfield(rec, "outputs") || isempty(rec.outputs)
        return
    end
    runId = string(rec.run_id);
    when = instant(string(rec.finished_at));
    outs = rec.outputs;
    if ~iscell(outs); outs = num2cell(outs); end
catch
    return   % not a record of ours
end
for k = 1:numel(outs)
    f = outs{k};
    try
        [~, n, x] = fileparts(string(f.path));
        id = memberText(f, "artifact_id");
        if id == ""; continue; end
        bytes = NaN;
        if isfield(f, "bytes") && isscalar(f.bytes); bytes = double(f.bytes); end
        one = struct("name", lower(n + x), "sha256", memberText(f, "sha256"), "bytes", bytes, ...
            "mtime", memberText(f, "mtime"), "artifact_id", id, "run_id", runId, "when", when);
    catch
        continue
    end
    for m = reshape(string(fieldnames(t)), 1, [])
        t.(m)(end + 1, 1) = one.(m);
    end
end
end

function t = joined(parts)
%JOINED The outputs of every record, in one struct of columns.
t = noOutputs();
if isempty(parts); return; end
P = vertcat(parts{:});
for m = reshape(string(fieldnames(t)), 1, [])
    t.(m) = vertcat(P.(m));
end
end

function t = noOutputs()
none = strings(0, 1);
t = struct("name", none, "sha256", none, "bytes", zeros(0, 1), "mtime", none, ...
    "artifact_id", none, "run_id", none, "when", zeros(0, 1));
end

function s = instant(text)
%INSTANT A record's time (timeText) in seconds since 1970 UTC, whatever offset it is written with; Inf when it is not such a time.
s = Inf;
v = regexp(char(text), ['^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2}\.?\d*)' ...
    '(Z|[+-]\d{2}:?\d{2})$'], "tokens", "once");
if numel(v) ~= 7; return; end
n = str2double(v(1:6));
zone = strrep(char(v{7}), ':', '');
offset = 0;
if zone(1) ~= 'Z'
    offset = (str2double(zone(2:3)) * 60 + str2double(zone(4:5))) * 60;
    if zone(1) == '-'; offset = -offset; end
end
s = posixtime(datetime(n(1), n(2), n(3), n(4), n(5), n(6), "TimeZone", "UTC")) - offset;
if isnan(s); s = Inf; end
end

function t = memberText(f, name)
%MEMBERTEXT The member NAME of a decoded file description as one string; "" when it is missing or null.
t = "";
if isfield(f, name) && ~isempty(f.(name))
    t = string(f.(name));
end
end
