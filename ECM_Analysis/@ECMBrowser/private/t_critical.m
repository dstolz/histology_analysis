function t = t_critical(df)
%T_CRITICAL The two-sided 95% point of Student's t at each of DF.
% From the incomplete beta function, which MATLAB itself has, rather than
% from TINV, which belongs to the Statistics and Machine Learning Toolbox.
% The chance of a t further out than T is the regularized incomplete beta
% function of DF / (DF + T^2) at DF/2 and 1/2, so the point is found by
% inverting it at 0.05. NaN where there is no degree of freedom.

t = nan(size(df));
usable = df >= 1;

if ~any(usable)
    return
end

nu = df(usable);
x = betaincinv(0.05, nu / 2, 0.5);
t(usable) = sqrt(nu .* (1 - x) ./ x);

end
