function cache = emptyWeatherCache(spec)
%EMPTYWEATHERCACHE Table with the cache columns and no rows.
%
%   cache = emptyWeatherCache(spec), with spec.ValueNames the names of the
%   weather values. Every row stores the place, pinned model and time zone
%   it was requested for, the model that supplied it, and the fetch time (UTC).
%
% OIST 2026

cache = [table(NaT(0,1),VariableNames="Time"), ...
    array2table(nan(0,numel(spec.ValueNames)),VariableNames=spec.ValueNames), ...
    table(strings(0,1),false(0,1),NaT(0,1),nan(0,1),nan(0,1),nan(0,1), ...
    strings(0,1),strings(0,1),VariableNames=["Source","IsProvisional", ...
    "FetchedAt","Latitude","Longitude","Elevation","Model","TimeZone"])];
end
