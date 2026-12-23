function [d, masked] = compare_values(op, a, b)
%COMPARE_VALUES Measure one profile against another, depth by depth.
% B is the reference. A ratio, a log2 ratio, and a percent change say
% something only about a positive reference: over a negative one, which is
% what a z-score or a subtracted baseline leaves, a rise comes out as a
% fall. A normalized difference stays between -1 and 1 only while neither
% side is negative. The depths where the operation has no answer come back
% NaN, which is already what a depth a section never reached comes back as
% and is already left out of the plot and the export.
%
% MASKED marks the depths both sides measured and the operation has no
% answer for, so that they can be counted apart from the unmeasured ones.

switch op

    case "difference"
        d = a - b;

    case "ratio"
        d = a ./ b;
        d(~(b > 0)) = NaN;

    case "log2 ratio"
        ratio = a ./ b;
        ratio(~(b > 0) | ~(ratio > 0)) = NaN;
        d = log2(ratio);

    case "% change"
        d = 100 * (a - b) ./ b;
        d(~(b > 0)) = NaN;

    otherwise
        total = a + b;
        d = (a - b) ./ total;
        d(a < 0 | b < 0) = NaN;

end

d(~isfinite(d)) = NaN;
masked = isfinite(a) & isfinite(b) & isnan(d);

end
