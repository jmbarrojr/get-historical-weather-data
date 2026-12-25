function [cache,isTrusted] = readWeatherCache(spec)
%READWEATHERCACHE Read the weather cache, or start an empty one.
%
%   [cache,isTrusted] = readWeatherCache(spec)
%
% isTrusted is false when the file is damaged or in the format used before
% December 2026, which did not record the place or model. The file itself is
% not changed here; writeWeatherCache backs it up before replacing it.
%
% OIST 2026

cache = emptyWeatherCache(spec);
isTrusted = true;
if ~isfile(spec.CacheFile)
    return
end

try
    stored = load(spec.CacheFile);
    isTrusted = isfield(stored,'cacheVersion') && stored.cacheVersion == 2 && ...
        istable(stored.cache) && isequal(varfun(@class,stored.cache, ...
        OutputFormat="cell"),varfun(@class,cache,OutputFormat="cell")) && ...
        isequal(stored.cache.Properties.VariableNames,cache.Properties.VariableNames);
    reason = "has no record of its location and model";
catch ME
    isTrusted = false;
    reason = "could not be read (" + ME.message + ")";
end
if isTrusted
    cache = stored.cache;
else
    warning('getHistoricalWeatherData:CacheNotUsed', ...
        'Weather cache %s %s. It will be backed up and rebuilt.', ...
        spec.CacheFile,reason)
end
end
