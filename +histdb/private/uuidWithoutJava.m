function id = uuidWithoutJava()
%UUIDWITHOUTJAVA A version 4 uuid, lowercase, from a private random stream.
%   For a MATLAB with no Java (newId). The stream is seeded from the clock,
%   this process, this computer and a counter, as the lab database client's
%   is. MATLAB's global random stream, which an analysis may be drawing from,
%   is never touched.
persistent stream count
if isempty(stream)
    count = 0;
    pid = 0;
    try
        pid = double(feature('getpid'));
    catch
    end
    t = posixtime(datetime("now", "TimeZone", "UTC"));
    seed = mod(floor(t * 1e6) + pid * 7919 + sum(double(char(hostName()))) * 104729, 2^32 - 1);
    stream = RandStream("threefry", "Seed", seed);
end
count = count + 1;
stream.Substream = count;
b = randi(stream, [0 255], 1, 16);
b(7) = bitor(bitand(b(7), 15), 64);    % version 4
b(9) = bitor(bitand(b(9), 63), 128);   % variant 10
h = lower(reshape(dec2hex(b, 2)', 1, []));
id = string([h(1:8) '-' h(9:12) '-' h(13:16) '-' h(17:20) '-' h(21:32)]);
end
