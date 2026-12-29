function found = detectSurface(obj, options)
%DETECTSURFACE Find the brain surface under the edited line and mark it.
% The profile under the line is what the surface is read off, so this runs
% after UPDATEROIPREVIEW rather than beside it: DETECT_BRAIN_SURFACE looks for
% the step from background into tissue in the measured trace, and there is
% nothing to look at until the trace exists. A trace measured under another
% position of the line is never read: the line is measured again first, and when
% that cannot be done no mark is placed. Background is the slide, read off
% the darkest part of the page the trace was measured from.
%
% What was read is kept with the mark, for the provenance record of a save that
% writes the mark alone.
%
% Called from two places with two different tempers. Creating a line -- drawing
% one, or having one placed across the middle of a section that never had one
% -- asks quietly, because a guess offered unbidden should not push a message
% the user was reading off the status bar, and should not overwrite a mark that
% is already there. The Detect button asks loudly and overwrites, because
% pressing it is a request for exactly that.
%
% Nothing is written to disk here. The mark lands on the edit geometry like any
% other change, turns the ROI dirty, and goes out with Save ROI, so a surface
% the detector got wrong costs a drag rather than a file.
%
% Parameters
%   options.Announce: Report the outcome on the status bar. Off for the
%       automatic pass, which has a message of its own to leave standing.
%   options.Overwrite: Replace a mark that is already on the line. Off for the
%       automatic pass, which is offering a starting point rather than an
%       opinion about one the user has already placed.
%
% Returns
%   found: True when a surface was located and marked.
%
% See also DETECT_BRAIN_SURFACE, ONDETECTSURFACE, ONDRAWROI, ONTOGGLEEDITROI.

arguments
    obj
    options.Announce (1,1) logical = true
    options.Overwrite (1,1) logical = true
end

found = false;

if obj.RoiEditStem == ""
    if options.Announce
        obj.setWarning("Edit a line ROI before detecting its brain surface.");
    end

    return
end

geometry = obj.RoiEditGeom;

if ~options.Overwrite && isfield(geometry, "surface") && isfinite(geometry.surface)
    return
end

% The values file is the profile of the line in the .roi file and of no other.
row = obj.editedRow();
entry = obj.roiEntry(row, obj.RoiEditKey);
isMeasured = isfield(obj.RoiPreview, "hasData") && obj.RoiPreview.hasData;

if ~profile_fits_line(obj.RoiPreview, geometry) ...
        && (isMeasured || ~line_is_on_disk(geometry, entry.roiPath))
    obj.updateRoiPreview();
    isMeasured = profile_fits_line(obj.RoiPreview, geometry);

    if ~isMeasured
        if options.Announce
            obj.setWarning("The line on %s could not be measured where it is now, so its " ...
                + "brain surface was not looked for.", obj.RoiEditStem);
        end

        return
    end
end

readFrom = struct("valuesPath", "", "values", [], "imagePath", "", "image", []);

if ~isMeasured && entry.valuesPath ~= ""
    readFrom.valuesPath = entry.valuesPath;
    readFrom.values = histdb.fingerprint(entry.valuesPath);
end

% The ROI being edited, named rather than left to the default: the mark this
% finds is written into RoiEditGeom, so reading any other ROI's profile would
% put a depth measured on one line onto another.
P = obj.readProfile(row, obj.RoiEditKey);

if ~P.hasData
    if options.Announce
        obj.setWarning("No profile under the line for %s, so its surface cannot be found.", ...
            obj.RoiEditStem);
    end

    return
end

[background, M] = measure_background(obj, row, isMeasured);
S = detect_brain_surface(P.distance, P.intensity, Background = background);

if isMeasured
    readFrom.imagePath = obj.RoiPreview.imagePath;
    readFrom.image = obj.RoiPreview.fingerprint;
elseif M.hasImage
    readFrom.imagePath = M.imagePath;
    readFrom.image = M.fingerprint;
end

if ~S.found
    if options.Announce
        obj.setWarning("Could not find a brain surface for %s: %s", obj.RoiEditStem, S.message);
    end

    return
end

% The detector answers in the profile's own distance units, which are microns
% wherever the page carries a calibration. The mark is stored in pixels along
% the line, so it is converted through the fraction of the trace the crossing
% sits at rather than by dividing out a pixel size that may not exist.
lineLength = hypot(geometry.x2 - geometry.x1, geometry.y2 - geometry.y1);

geometry.surface = S.fraction * lineLength;
geometry.surfaceSource = "auto";
geometry.surfaceReadFrom = readFrom;

obj.RoiEditGeom = geometry;
obj.RoiEditDirty = true;
obj.RoiSavedStem = "";

found = true;

if options.Announce
    message = sprintf("Marked the brain surface for %s %s. %s", ...
        obj.RoiEditStem, obj.describeSurface(geometry), confidence_note(S));
    note = other_image_note(obj);

    if note == ""
        obj.setStatus(message);
    else
        obj.setWarning(message + " " + note);
    end
end

end

function [level, M] = measure_background(obj, row, isMeasured)
%MEASURE_BACKGROUND The slide level of the page the profile was measured from.
% The darkest part of that page, so the step is measured against the slide the
% section lies on rather than against the dimmest stretch of the trace, which
% for a line drawn inside tissue is only dim tissue. The page is the one the
% preview was just measured from and is already in memory. A values file whose
% own image is gone has no such page, and another one is not read in its place.
% Without one, NaN hands the choice back to DETECT_BRAIN_SURFACE, which reads the
% background off the trace instead.

level = NaN;

M = struct("hasImage", false);

if ~isMeasured
    [~, ownIsMissing] = edited_roi_image(obj, row);

    if ownIsMissing
        return
    end
end

M = obj.loadMeasureImage(row);

if M.hasImage
    level = image_background(M.img);
end

end

function note = confidence_note(S)
%CONFIDENCE_NOTE Say how much the step it found is worth trusting.
% A weak edge is still marked -- the marker is there to be dragged -- but it is
% said out loud, because a mark placed on a trace with barely an edge in it
% looks exactly like one placed on an obvious one.

if S.confidence == "high"
    note = "Drag its marker to correct it.";
    return
end

note = S.message + " Check it before saving.";

end
