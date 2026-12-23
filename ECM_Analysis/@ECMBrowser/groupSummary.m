function s = groupSummary(obj, x, M)
    %GROUPSUMMARY The mean, error band, and count of one drawn group.
    % M holds one column per section of the group, over the depths X. This
    % is the only place the numbers of a mean are worked out: DRAWGROUP
    % draws them and GROUPTABLE writes them out, so that a figure and the
    % file saved beside it hold the same ones.
    %
    % MEAN, LO, HI, and N have one row per depth, or a single row in the
    % metric summary, where a section is one number: VALUES is then that
    % number for each section and COVERAGE how much of the depth window it
    % was taken over. The Error band control means at a point exactly what
    % it means along a curve, and a bar and a band are the same arithmetic.
    %
    % LO and HI are NaN wherever no band is drawn: with fewer than two
    % sections there is no spread to take one from.

    s = struct();

    if string(obj.ShowDropDown.Value) == "metric summary"
        [s.Values, s.Coverage] = section_metrics(x, M, ...
            string(obj.MetricDropDown.Value));
        M = reshape(s.Values, 1, []);
    end

    n = sum(isfinite(M), 2);
    m = mean(M, 2, "omitnan");
    [lo, hi] = obj.bandOf(M, n, m);

    banded = n >= 2 & isfinite(m) & isfinite(lo) & isfinite(hi);
    lo(~banded) = NaN;
    hi(~banded) = NaN;

    s.Mean = m;
    s.Lo = lo;
    s.Hi = hi;
    s.N = n;

end
