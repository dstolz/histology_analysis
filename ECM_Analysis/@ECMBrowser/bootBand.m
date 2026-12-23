function [lo, hi] = bootBand(obj, M)
    %BOOTBAND A bootstrap interval for one group's mean at each depth.
    % The sections are what was sampled, so a resample draws whole
    % sections and is read at every depth at once. Resampling depth by
    % depth would put a different pretend group behind each point and
    % return a band narrower and smoother than the sections it came
    % from -- the profiles are one measurement down a section, not a
    % row of independent ones.
    %
    % The interval is the percentile one: it is read straight off the
    % resampled means, which is what the band is drawn to show and what
    % a methods line can state in a clause.
    %
    % The resamples come from a stream of their own, started from
    % BOOTSEED each time. A view drawn again, popped out, or saved then
    % has the band it had on screen, and the random numbers of whoever
    % is working in the session are left where they were. A failure
    % leaves out the band, not the plot, and BANDNOTE says why.

    nDepth = size(M, 1);
    [lo, hi] = deal(nan(nDepth, 1));

    % A section with nothing to give is not one of those sampled.
    M = M(:, any(isfinite(M), 1));
    nSection = size(M, 2);

    if nSection < 2
        return
    end

    try
        stream = RandStream("mt19937ar", "Seed", obj.BootSeed);
        picks = randi(stream, nSection, obj.BootReps, nSection);

        % How many times each section was drawn in each resample, which
        % turns the resampled means into two matrix products.
        resample = repmat((1:obj.BootReps)', nSection, 1);
        times = accumarray([picks(:), resample], 1, [nSection, obj.BootReps]);

        held = isfinite(M);
        M(~held) = 0;
        means = (M * times) ./ (double(held) * times);

        lo = row_percentile(means, 2.5);
        hi = row_percentile(means, 97.5);
    catch ME
        [lo, hi] = deal(nan(nDepth, 1));
        obj.Shortfall.BootError = string(ME.message);
    end

end

function q = row_percentile(V, p)
%ROW_PERCENTILE The P-th percentile of each row, over the values it holds.
% The K sorted values of a row are its 100 * (i - 0.5) / K percentiles, with
% a straight line between neighbors, which is how PRCTILE places them.

ranked = sort(V, 2);        % NaN goes last
k = max(sum(~isnan(V), 2), 1);

at = min(max(p / 100 * k + 0.5, 1), k);
below = floor(at);
above = min(below + 1, k);

row = (1:size(V, 1))';
low = ranked(sub2ind(size(V), row, below));
high = ranked(sub2ind(size(V), row, above));

q = low + (at - below) .* (high - low);

end
