function u = osUser()
%OSUSER The operating-system user running MATLAB: USERNAME (Windows), else USER (macOS, Linux); "" when neither is set.
u = string(getenv("USERNAME"));
if u == ""
    u = string(getenv("USER"));
end
end
