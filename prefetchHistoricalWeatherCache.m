function prefetchHistoricalWeatherCache(yearsBack)
% prefetchHistoricalWeatherCache Preloads Open-Meteo weather cache for a date range.
%
%   prefetchHistoricalWeatherCache()
%   prefetchHistoricalWeatherCache(yearsBack)
%
% Default yearsBack = 8. Only missing days and old provisional days are
% requested, so later calls are quick.

if nargin < 1
    yearsBack = 8;
end

if ~isscalar(yearsBack) || yearsBack <= 0
    error('yearsBack must be a positive scalar')
end

endDate = dateshift(datetime('now',TimeZone='Asia/Tokyo'),'start','day') - caldays(1);
startDate = endDate - calyears(yearsBack);

try
    % Days without data are reported by getHistoricalWeatherData.
    getHistoricalWeatherData([startDate, endDate]);
catch ME
    warning('Weather cache prefetch failed: %s', ME.message)
end
end
