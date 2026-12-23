function tf = profile_fits_line(profile, geometry)
%PROFILE_FITS_LINE True when a measured profile was measured under this line.
%
% Parameters
%   profile: The browser's RoiPreview. UPDATEROIPREVIEW keeps the endpoints and
%       the width it measured in its field measuredLine.
%   geometry: Line to compare them with, as RoiEditGeom holds it.

tf = isfield(profile, "hasData") && profile.hasData ...
    && isfield(profile, "measuredLine") ...
    && isequal(profile.measuredLine, ...
        [geometry.x1, geometry.y1, geometry.x2, geometry.y2, geometry.strokeWidth]);

end
