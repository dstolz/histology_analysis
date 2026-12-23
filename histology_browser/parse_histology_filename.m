function info = parse_histology_filename(filename, options)
% parse_histology_filename
%   info = parse_histology_filename(filename)
%   info = parse_histology_filename(filename, pattern = "^(?<SubjectID>\w+)_...")
%
% Parse the metadata encoded in a histology image or values filename. This is
% the only parser: the catalog and COMBINE_VALUES_CSV both read names through
% it. Failures are reported through an isValid flag rather than raised, so
% browsing tools can list files whose names do not follow the convention
% instead of aborting.
%
% Recognized pattern (parsed from the right so SampleID may contain "_"):
%   SUBJ-ID-<n><SampleID>_<Section>_<Hemi>_<Stain>_<Z>_<Date>_<ImageNumber>
%
% Recognized trailing variant markers: _proj, _mid, _composite, and the
% _values / _proj_<ROI>values / _roi / _proj_<ROI>_roi suffixes written by the
% Fiji line-measure macro and by the browser's own ROI editor. The projections
% MAKE_CZI_PROJECTIONS writes name their method, _proj-max, _proj-sum and so on,
% and so do sidecars measured from one of them (_proj-max_values). The ROI label
% may follow any of these markers and may hold any characters. A name ending in
% _roiCropped, as CROP_ROI_IMAGE writes, is reported as a crop.
%
% Only .tif, .tiff, .png, .czi, .roi and .csv are taken off as extensions, so
% a stem with a dot in it ("Z2.5") reads the same with and without one.
%
% A lab whose names follow a different convention supplies its own scheme
% through pattern: a regular expression whose named tokens (?<Name>...) become
% fields of the result, which is the one form MATLAB already turns into named
% fields for free through REGEXP(..., "names"). A pattern replaces the
% convention above rather than extending it, so only the tokens it names are
% filled and an unnamed group (?:...) is how a field is skipped. The built-in
% convention stays the default and an empty pattern selects it, so nothing
% changes for anyone who does not set one.
%
% The variant markers are stripped before the pattern is applied and are never
% part of it. They are written by fiji/MACRO_BATCH_LINEMEASURE.IJM, not by
% whoever named the acquisition, and the catalog's rendition columns, its ROI
% sidecar lookup, and the ROI labels it reads off values files all depend on
% exactly those strings. Letting a pattern redefine them would let the parser
% drift from the macro that writes the files it is reading, which is a way to
% break rendition discovery rather than a way to describe a naming scheme.
%
% Parameters
%   filename: Image, ROI, or values filename, with or without a path and
%       extension.
%   options.pattern: Named-capture regular expression applied to the stem.
%       Empty (the default) selects the built-in convention above. A token
%       named isValid, stem, variant or roi is ignored, because those
%       fields belong to the parser. Case counts: ROI is an ordinary token.
%
% Returns
%   info: Struct with fields
%      - isValid: True when the stem matched the expected pattern.
%      - stem: Base name with extension and variant markers removed.
%      - variant: One of raw, proj, mid, composite, or crop, or proj-<method>
%        (max, min, mean, median, sum, std) for a projection that names its
%        method.
%      - roi: ROI label recovered from a values or .roi filename, when
%        present. A section's first ROI carries no label, so this is "" for
%        it; HISTOLOGY_ROI_KEY turns that into the key it is filed under.
%      - SubjectID, SampleID, SectionID, Hemisphere, Stain, ZPlane,
%        DateCode, ImageNumber, Protocol, Series: Parsed name components.
%      A custom pattern leaves every one of those it does not name empty, and
%      adds one field per named token it introduces beyond the list.
%
% See also BUILD_HISTOLOGY_IMAGE_CATALOG, COMBINE_VALUES_CSV,
% HISTOLOGYIMAGEBROWSER.

arguments
    filename (1,1) string
    options.pattern (1,1) string = ""
end

info = initialize_info();

[~, baseName, ext] = fileparts(filename);

if baseName == ""
    return
end

% Anything else after a dot is part of the name.
if ~ismember(lower(ext), [".tif", ".tiff", ".png", ".czi", ".roi", ".csv"])
    baseName = baseName + ext;
end

[stem, info.variant, info.roi] = strip_markers(string(baseName), options.pattern);

info.stem = stem;
info = read_fields(info, stem, options.pattern);

end

function info = read_fields(info, stem, pattern)
%READ_FIELDS Fill the result from a stem, and say whether the stem matched.

% A supplied pattern stands in for the whole of the convention below, so the
% two never run together: the fields it does not name stay at their defaults
% rather than being filled by a scheme its author did not choose.
if pattern ~= ""
    info = apply_pattern(info, stem, pattern);
    return
end

parts = split(stem, "_");

if numel(parts) < 7
    return
end

samplePrefix = join(parts(1:end-6), "_");
subjectInfo = regexp(samplePrefix, "^(?<SubjectID>SUBJ-ID-[0-9]+)(?<SampleID>.*)$", "names");

if isempty(subjectInfo)
    return
end

info.SubjectID = string(subjectInfo.SubjectID);
info.SampleID = string(subjectInfo.SampleID);
info.SectionID = string(parts(end-5));
info.Hemisphere = string(parts(end-4));
info.Stain = string(parts(end-3));
info.ZPlane = string(parts(end-2));
info.DateCode = string(parts(end-1));
info.ImageNumber = string(parts(end));

sampleInfo = regexp(info.SampleID, "^(?<Protocol>.*?)\d{6}S(?<Series>\d+)$", "names");

if ~isempty(sampleInfo)
    info.Protocol = string(sampleInfo.Protocol);
    info.Series = string(sampleInfo.Series);
end

info.isValid = true;

end

function info = apply_pattern(info, stem, pattern)
%APPLY_PATTERN Fill the result from a caller-supplied named-capture pattern.
% REGEXP is forgiving enough that a malformed pattern almost always comes back
% as a plain non-match rather than as an error, which is why the browser judges
% a pattern with CHECKFILENAMEPATTERN before it ever gets here. For the cases
% REGEXP does raise on, the failure is reported against the pattern rather than
% left to surface as a bare REGEXP error from somewhere inside a catalog build:
% what is wrong is text somebody typed, and the message should say so.

try
    tokens = regexp(stem, pattern, "names", "once");
catch ME
    error("parse_histology_filename:InvalidPattern", ...
        "The filename pattern is not a usable regular expression: %s", ME.message)
end

% A pattern with no named tokens matches without extracting anything, which is
% a pattern that does not describe a naming scheme at all.
if isempty(tokens) || isempty(fieldnames(tokens))
    return
end

names = string(fieldnames(tokens));

% These fields are the parser's own. A token that took one over would replace
% the sidecar label or the stem that files are paired on.
names = names(~ismember(names, ["isValid", "stem", "variant", "roi"]));

if isempty(names)
    return
end

for iName = 1:numel(names)
    value = tokens.(names(iName));

    % A token inside an alternative branch that did not take part in the match
    % comes back as empty rather than as text, and means the same as absent.
    if isempty(value)
        value = "";
    end

    info.(names(iName)) = string(value);
end

info.isValid = true;

end

function info = initialize_info()
%INITIALIZE_INFO Build the default (unparsed) result.

info = struct( ...
    "isValid", false, ...
    "stem", "", ...
    "variant", "raw", ...
    "roi", "", ...
    "SubjectID", "", ...
    "SampleID", "", ...
    "SectionID", "", ...
    "Hemisphere", "", ...
    "Stain", "", ...
    "ZPlane", "", ...
    "DateCode", "", ...
    "ImageNumber", "", ...
    "Protocol", "", ...
    "Series", "");

end

function [stem, variant, roi] = strip_markers(stem, pattern)
%STRIP_MARKERS Remove values/variant markers and report what was found.
% Tolerates every naming convention emitted by the Fiji macros, here for _proj
% and the same for _mid and _composite:
%   <base>_proj.tif / <base>_mid.tif / <base>_composite.png
%   <base>_proj_roi.roi / <base>_proj_<ROI>_roi.roi
%   <base>_values / <base>_proj_values
%   <base>_proj_<ROI>_values / <base>_proj_<ROI>values   (macro omits the "_")
% the <base>_proj-<method> of MAKE_CZI_PROJECTIONS in place of <base>_proj, and
% the crops CROP_ROI_IMAGE writes beside an image:
%   <base>_proj_roiCropped.tif / <base>_proj_<ROI>_roiCropped.tif

roi = "";
variant = "raw";

if endsWith(stem, "_roiCropped")
    stem = split_at_marker(extractBefore(stem, strlength(stem) - 10), pattern);
    variant = "crop";
    return
end

% A section may hold several line ROIs, and each one's .roi file and values
% file carry the same label between the rendition marker and the suffix. The
% label is allowed to be empty because a section's first ROI is written
% without one.
for suffix = ["values", "roi"]
    body = regexp(stem, "^(.*?)_?" + suffix + "$", "tokens", "once");

    if isempty(body)
        continue
    end

    [base, marker, label] = split_at_marker(string(body(1)), pattern);

    if marker == ""
        continue
    end

    stem = base;
    variant = marker;
    roi = label;

    return
end

if endsWith(stem, "values")
    stem = regexprep(stem, "_?values$", "");
end

if endsWith(stem, "_roi")
    stem = extractBefore(stem, strlength(stem) - 3);
end

markers = ["proj", "mid", "composite", "proj-" + projection_methods()];

for iMarker = 1:numel(markers)
    thisMarker = markers(iMarker);

    if endsWith(stem, "_" + thisMarker)
        stem = extractBefore(stem, strlength(stem) - strlength(thisMarker));
        variant = thisMarker;
        return
    end
end

end

function [base, marker, label] = split_at_marker(body, pattern)
%SPLIT_AT_MARKER Divide <base>_<marker>_<label> into its three parts.
% The words "mid" and "proj" can also be part of a sample's own name, so the
% marker is one whose base reads as a name by the scheme in force: the first,
% for the built-in convention. Another scheme may match any longer name too, so
% that its own fields can look like markers. There the last _proj_ is taken, or
% the last marker when there is no _proj_.
% When no base reads as a name, _proj_ is still taken as the marker, because it
% is the one the macro writes by default, and a name outside the scheme keeps
% its label.
% marker is "" and base is the whole body when there is nothing to divide.

base = body;
marker = "";
label = "";

named = "proj-(?:" + join(projection_methods(), "|") + ")";
expression = "_(" + named + "|proj|mid|composite)(?=_|$)";

% The macro's suffix prompt may be answered without a leading "_", which runs
% the label into the marker ("_projACx_values"). Read only for the built-in
% convention: another scheme may use words that begin with "proj". A "-" after
% it names a method, and one that is not known here is not taken for _proj.
if pattern == ""
    expression = "_((?:" + named + "|mid|composite)(?=_|$)|proj(?!-))";
end

[starts, stops, tokens] = regexp(body, expression, "start", "end", "tokens");
text = char(body);
chosen = 0;
choseProj = false;

for iMatch = 1:numel(starts)
    candidate = string(text(1:starts(iMatch) - 1));
    probe = read_fields(initialize_info(), candidate, pattern);

    if ~probe.isValid
        continue
    end

    isProj = startsWith(string(tokens{iMatch}(1)), "proj");

    if isProj || ~choseProj
        chosen = iMatch;
        choseProj = isProj;
    end

    if pattern == ""
        break
    end
end

if chosen > 0
    base = string(text(1:starts(chosen) - 1));
    marker = string(tokens{chosen}(1));
    label = regexprep(string(text(stops(chosen) + 1:end)), "^_", "");
    return
end

[start, stop, token] = regexp(body, "_(" + named + "|proj)(?=_|$)", ...
    "start", "end", "tokens", "once");

if ~isempty(start)
    base = string(text(1:start - 1));
    marker = string(token(1));
    label = regexprep(string(text(stop + 1:end)), "^_", "");
end

end

function methods = projection_methods()
%PROJECTION_METHODS The methods MAKE_CZI_PROJECTIONS names its files for.

methods = ["max", "min", "mean", "median", "sum", "std"];

end
