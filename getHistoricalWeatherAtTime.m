function [Weather,Info] = getHistoricalWeatherAtTime(Time,varargin)
%GETHISTORICALWEATHERATTIME Outdoor weather at given times, from hourly data.
%
%   Weather = getHistoricalWeatherAtTime(Time)
%   [Weather,Info] = getHistoricalWeatherAtTime(Time,Name=Value)
%
% INPUT
%   Time - datetimes, for example run acquisition times. A time without a
%          time zone is taken as site time (Asia/Tokyo by default), whatever
%          the time zone of the computer.
%
% OUTPUTS
%   Weather - table, one row per time, interpolated linearly between hours:
%             Time (in the site time zone), OutdoorTemperature [degC],
%             SeaLevelPressure [Pa], StationPressure at Info.Elevation [Pa],
%             Source and IsProvisional
%   Info    - struct: DataType, Latitude, Longitude, Elevation [m],
%             TimeZone, Model and FetchedAt (UTC, oldest hour used per row)
%
% These are model values for outdoors, not laboratory measurements. Use a
% logged value when there is one, and never use the outdoor temperature as
% the fluid temperature. Sources and options are those of
% getHistoricalWeatherData. Times without data, or later than now, are NaN,
% with a warning.
%
% EXAMPLE
%   runTime = datetime(2025,10,23,11,4,56,TimeZone="Asia/Tokyo");
%   Weather = getHistoricalWeatherAtTime(runTime)
%
% OIST 2026
%
% see also: getHistoricalWeatherData

settings = weatherSettings(varargin{:});

if ~isa(Time,'datetime')
    error('Time input must be datetime')
end
Time = Time(:);
if isempty(Time.TimeZone)
    Time.TimeZone = settings.TimeZone;
end
siteTime = Time;
siteTime.TimeZone = settings.TimeZone;
utcTime = Time;
utcTime.TimeZone = 'UTC';
isUsable = ~isnat(Time) & Time <= settings.Now;
utcTime.TimeZone = '';

% HOURS BEFORE AND AFTER EACH TIME (the same hour for a time on the hour)
hourBefore = dateshift(utcTime(isUsable),'start','hour');
weight = hours(utcTime(isUsable)-hourBefore);
hourAfter = hourBefore + hours(weight > 0);
hourRows = getWeatherRows(unique([hourBefore; hourAfter]),"hourly",settings);
[~,indexBefore] = ismember(hourBefore,hourRows.Time);
[~,indexAfter] = ismember(hourAfter,hourRows.Time);
before = hourRows(indexBefore,:);
after = hourRows(indexAfter,:);

% LINEAR INTERPOLATION
valueNames = ["Temperature","SeaLevelPressure","StationPressure"];
values = nan(numel(Time),numel(valueNames));
values(isUsable,:) = (1-weight).*before{:,valueNames} + ...
    weight.*after{:,valueNames};
source = repmat(string(missing),numel(Time),1);
usedSource = before.Source;
isMixed = before.Source ~= after.Source;
usedSource(isMixed) = before.Source(isMixed) + "+" + after.Source(isMixed);
source(isUsable) = usedSource;
isProvisional = false(numel(Time),1);
isProvisional(isUsable) = before.IsProvisional | after.IsProvisional;
fetchedAt = NaT(numel(Time),1);
fetchedAt(isUsable) = min(before.FetchedAt,after.FetchedAt);

isMissing = any(isnan(values),2);
source(isMissing) = missing;
Weather = table(siteTime,values(:,1),values(:,2),values(:,3),source, ...
    isProvisional & ~isMissing,VariableNames=["Time","OutdoorTemperature", ...
    "SeaLevelPressure","StationPressure","Source","IsProvisional"]);
Weather.Properties.VariableUnits = ["","degC","Pa","Pa","",""];
Info = struct( ...
    DataType="outdoor weather model, hourly values (not a laboratory measurement)", ...
    Latitude=settings.Latitude,Longitude=settings.Longitude, ...
    Elevation=settings.Elevation,TimeZone=settings.TimeZone, ...
    Model=settings.Model,FetchedAt=fetchedAt);

if any(isMissing)
    warning('getHistoricalWeatherData:Unavailable', ...
        'No hourly weather data for %d of %d times; returning NaN.', ...
        sum(isMissing),numel(isMissing))
end
end
