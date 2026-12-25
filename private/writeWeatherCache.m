function writeWeatherCache(cacheFile,cache,isTrusted)
%WRITEWEATHERCACHE Replace the weather cache in one step.
%
%   writeWeatherCache(cacheFile,cache,isTrusted)
%
% The table is saved to a temporary file in the same folder and then moved
% into place, so an interrupted save cannot damage the cache. When isTrusted
% is false the existing file is copied to <name>_backup_<time>.mat first.
%
% OIST 2026

[folder,name] = fileparts(cacheFile);
temporaryFile = string(tempname(folder)) + ".mat";
cacheVersion = 2;
try
    if ~isTrusted && isfile(cacheFile)
        stamp = string(datetime('now'),"yyyyMMdd_HHmmss_SSS");
        copyfile(cacheFile,fullfile(folder,name+"_backup_"+stamp+".mat"))
    end
    save(temporaryFile,'cache','cacheVersion')
    movefile(temporaryFile,cacheFile,'f')
catch ME
    if isfile(temporaryFile)
        delete(temporaryFile)
    end
    warning('getHistoricalWeatherData:CacheNotSaved', ...
        'Weather cache %s was not updated: %s',cacheFile,ME.message)
end
end
