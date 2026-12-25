function [Tmin,Tmax,Tmean,seaLevelPressure,stationPressure,Info] = getHistoricalWeatherData(Date,varargin)
%GETHISTORICALWEATHERDATA Daily outdoor weather from the Open-Meteo archive.
%
%   [Tmin,Tmax,Tmean,seaLevelPressure,stationPressure] = getHistoricalWeatherData(Date)
%   [...,Info] = getHistoricalWeatherData(Date,Name=Value)
%
% INPUT
%   Date - one datetime, or a start and an end datetime
%          (eg: Date = [datetime('2020-05-30') datetime('2021-05-30')]).
%          A datetime with a time zone is converted to the local day of the
%          site; one without a time zone is taken as site time.
%
% OUTPUTS, one row per day
%   Tmin, Tmax, Tmean - outdoor air temperature [degC]
%   seaLevelPressure  - daily mean pressure at sea level [Pa]
%   stationPressure   - daily mean pressure at Info.Elevation [Pa]
%   Info - struct: DataType, Latitude, Longitude, Elevation [m], TimeZone,
%          Model, and the table Days with the Source, IsProvisional and
%          FetchedAt (UTC) of each day
%
% These are model values for outdoors, not laboratory measurements. Use a
% logged value when there is one, and never use the outdoor temperature as
% the fluid temperature.
%
% The values come from ERA5. Recent days that ERA5 does not cover yet come
% from ECMWF IFS and are marked provisional; today's value includes forecast
% hours. Provisional days are requested again until ERA5 has them. Days
% without data are NaN, with a warning.
%
% The default site is the OIST-TC laboratory. For another site or model, see
% the names in private/weatherSettings.m, for example
%   getHistoricalWeatherData(Date,Latitude=43.06,Longitude=141.35, ...
%       Elevation=17)
%
% Julio Barros - 2021
%
% see also: getHistoricalWeatherAtTime, prefetchHistoricalWeatherCache

settings = weatherSettings(varargin{:});

if ~isa(Date,'datetime')
    error('Date input must be datetime')
end
if isempty(Date) || numel(Date) > 2 || any(isnat(Date))
    error('Date input can only have one or two datetime values')
end
if ~isempty(Date.TimeZone)
    Date.TimeZone = settings.TimeZone;
    Date.TimeZone = '';
end
Date = dateshift(sort(Date),'start','day');
requestedDates = (Date(1):caldays(1):Date(end))';

rows = getWeatherRows(requestedDates,"daily",settings);

Tmin = rows.Tmin;
Tmax = rows.Tmax;
Tmean = rows.Tmean;
seaLevelPressure = rows.SeaLevelPressure;
stationPressure = rows.StationPressure;
Info = struct( ...
    DataType="outdoor weather model, daily values (not a laboratory measurement)", ...
    Latitude=settings.Latitude,Longitude=settings.Longitude, ...
    Elevation=settings.Elevation,TimeZone=settings.TimeZone, ...
    Model=settings.Model, ...
    Days=rows(:,["Time","Source","IsProvisional","FetchedAt"]));

missingDates = requestedDates(isnan(seaLevelPressure));
if ~isempty(missingDates)
    warning('getHistoricalWeatherData:Unavailable', ...
        'No weather data for %d of %d days (%s to %s); returning NaN.', ...
        numel(missingDates),numel(requestedDates), ...
        string(missingDates(1),"yyyy-MM-dd"),string(missingDates(end),"yyyy-MM-dd"))
end
end
