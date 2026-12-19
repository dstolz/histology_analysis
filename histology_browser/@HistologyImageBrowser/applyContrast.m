function img = applyContrast(raw, limits, gamma)
%APPLYCONTRAST Map a page through its black and white points and a gamma.
% Linear between the two points, clipped outside them, and then bent by the
% gamma: out = in .^ gamma on the 0-1 scale. That is the convention of MATLAB's
% IMADJUST and of ImageJ's Process > Math > Gamma, so a gamma below 1 lifts the
% dim end of the range, where faint staining sits, without moving black or
% white.
%
% Display only. Nothing a profile is measured from ever comes through here;
% LOADMEASUREIMAGE reads the page as it is on disk.
%
% Parameters
%   raw: H-by-W or H-by-W-by-3 page, any numeric class, or a vector of
%       intensities, which is how the Adjust Contrast window draws the curve.
%   limits: [black white] from CONTRASTLIMITS. One row applies to every plane;
%       one row per plane applies to each plane its own.
%   gamma: Positive; 1 leaves the linear stretch as it is.
%
% Returns
%   img: double, the size of RAW, in [0 1]. A plane whose points do not
%       enclose anything -- equal, reversed, or not finite -- comes back black
%       rather than as NaN, which is what a blank page drew as before.
%
% See also CONTRASTLIMITS, TILEPIXELS.

arguments
    raw {mustBeNumeric}
    limits (:,2) double
    gamma (1,1) double {mustBePositive} = 1
end

img = double(raw);

nPlanes = size(img, 3);

for iPlane = 1:nPlanes
    row = min(iPlane, size(limits, 1));
    black = limits(row, 1);
    white = limits(row, 2);

    if ~(white > black)
        img(:, :, iPlane) = 0;
        continue
    end

    img(:, :, iPlane) = (img(:, :, iPlane) - black) / (white - black);
end

% MAX returns the other argument where one is NaN, so a missing pixel comes out
% black here rather than surviving into the picture.
img = min(max(img, 0), 1);

if gamma ~= 1
    img = img .^ gamma;
end

end
