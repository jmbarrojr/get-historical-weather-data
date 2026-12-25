function rows = getWeatherRows(times,resolution,settings)
%GETWEATHERROWS Weather at given days or hours, from the cache or Open-Meteo.
%
%   rows = getWeatherRows(times,resolution,settings)
%
% INPUTS
%   times      - column of datetimes without a zone: local days
%                (settings.TimeZone) for "daily", UTC hours for "hourly"
%   resolution - "daily" or "hourly"
%   settings   - struct from weatherSettings
%
% OUTPUT
%   rows - table, one row per time: Time, the weather values (degC and Pa),
%          Source, IsProvisional and FetchedAt (UTC). Times without data
%          have NaN values and a missing Source.
%
% Only missing days and old provisional days are requested.
%
% OIST 2026

arguments
    times (:,1) datetime
    resolution (1,1) string {mustBeMember(resolution,["daily","hourly"])}
    settings (1,1) struct
end

spec = resolutionSpec(resolution,settings);
[cache,isTrusted] = readWeatherCache(spec);

isHere = cache.Latitude == settings.Latitude & ...
    cache.Longitude == settings.Longitude & ...
    (cache.Elevation == settings.Elevation | ...
    (isnan(cache.Elevation) & isnan(settings.Elevation))) & ...
    cache.TimeZone == spec.TimeZone & ...
    cache.Model == settings.Model & ...
    (~cache.IsProvisional | cache.Source == settings.RecentModel);
rows = pickRows(cache(isHere,:),times,spec);

% DAYS TO REQUEST
now = settings.Now;
now.TimeZone = 'UTC';
now.TimeZone = '';
localNow = settings.Now;
localNow.TimeZone = spec.TimeZone;
localNow.TimeZone = '';
today = dateshift(localNow,'start','day');
days = dateshift(times,'start','day');
isMissing = ismissing(rows.Source);
isOld = rows.IsProvisional & hours(now-rows.FetchedAt) >= settings.RefreshHours;
neededDays = unique(days((isMissing | isOld) & days <= today));
if isempty(neededDays)
    return
end

% PINNED MODEL FIRST, THEN THE RECENT MODEL WHERE IT HAS NO DATA YET
[newRows,failedDays] = requestDays(neededDays,settings.Model,spec,settings,now);
if settings.RecentModel ~= ""
    coveredDays = dateshift(newRows.Time,'start','day');
    recentDays = setdiff(neededDays,[coveredDays; failedDays]);
    recentDays = recentDays(recentDays >= today-caldays(settings.RecentDays));
    recentRows = requestDays(recentDays,settings.RecentModel,spec,settings,now);
    recentRows.IsProvisional(:) = true;
    newRows = [newRows; recentRows];
end
if isempty(newRows)
    return
end

cacheHere = cache(isHere,:);
cacheHere = cacheHere(~ismember(cacheHere.Time,newRows.Time),:);
cacheHere = sortrows([cacheHere; newRows],"Time");
writeWeatherCache(spec.CacheFile,[cache(~isHere,:); cacheHere],isTrusted)
rows = pickRows(cacheHere,times,spec);
end

%% NESTED FUNCTIONS
% -------------------------------------------------------------------------
function spec = resolutionSpec(resolution,settings)
% Open-Meteo names, table names, scale to degC and Pa, and cache file.
folder = fileparts(fileparts(mfilename('fullpath')));
spec.Resolution = resolution;
switch resolution
    case "daily"
        spec.ApiNames = ["temperature_2m_min","temperature_2m_max", ...
            "temperature_2m_mean","pressure_msl_mean","surface_pressure_mean"];
        spec.ValueNames = ["Tmin","Tmax","Tmean", ...
            "SeaLevelPressure","StationPressure"];
        spec.Scale = [1 1 1 100 100];
        spec.TimeZone = settings.TimeZone;
        spec.TimeFormat = "yyyy-MM-dd";
        spec.MaxGapDays = 0;
        spec.CacheFile = fullfile(folder,"weather_cache.mat");
    case "hourly"
        spec.ApiNames = ["temperature_2m","pressure_msl","surface_pressure"];
        spec.ValueNames = ["Temperature","SeaLevelPressure","StationPressure"];
        spec.Scale = [1 100 100];
        spec.TimeZone = "GMT";
        spec.TimeFormat = "yyyy-MM-dd'T'HH:mm";
        % Runs are days apart: bridge short gaps instead of one request each.
        spec.MaxGapDays = 7;
        spec.CacheFile = fullfile(folder,"weather_hourly_cache.mat");
end
if settings.CacheFile ~= ""
    spec.CacheFile = settings.CacheFile;
end
end

% -------------------------------------------------------------------------
function rows = pickRows(cache,times,spec)
% Cache rows in the order of times, with NaN rows where there is no data.
n = numel(times);
rows = [table(times,VariableNames="Time"), ...
    array2table(nan(n,numel(spec.ValueNames)),VariableNames=spec.ValueNames), ...
    table(repmat(string(missing),n,1),false(n,1),NaT(n,1), ...
    VariableNames=["Source","IsProvisional","FetchedAt"])];
[isFound,index] = ismember(times,cache.Time);
rows(isFound,:) = cache(index(isFound),rows.Properties.VariableNames);
end

% -------------------------------------------------------------------------
function [rows,failedDays] = requestDays(days,model,spec,settings,now)
% Request blocks of days from one model and keep the complete rows.
rows = emptyWeatherCache(spec);
failedDays = NaT(0,1);
if isempty(days)
    return
end

% Dates after the UTC date can be refused, so they get their own request.
utcToday = dateshift(now,'start','day');
isNewBlock = [true; days(2:end) > days(1:end-1)+caldays(1+spec.MaxGapDays) | ...
    (days(2:end) > utcToday & days(1:end-1) <= utcToday)];
block = cumsum(isNewBlock);
for k = 1:block(end)
    blockDays = days(block == k);
    try
        rows = [rows; requestBlock(blockDays([1 end]),model,spec,settings,now)]; %#ok<AGROW>
    catch ME
        failedDays = [failedDays; blockDays]; %#ok<AGROW>
        warning('getHistoricalWeatherData:RequestFailed', ...
            'Open-Meteo request (%s, %s to %s) failed: %s',model, ...
            string(blockDays(1),"yyyy-MM-dd"),string(blockDays(end),"yyyy-MM-dd"), ...
            ME.message)
    end
end
end

% -------------------------------------------------------------------------
function rows = requestBlock(range,model,spec,settings,now)
% Request one range of days, repeating after temporary failures.
url = "https://archive-api.open-meteo.com/v1/archive" + ...
    sprintf("?latitude=%.6f&longitude=%.6f",settings.Latitude,settings.Longitude) + ...
    "&start_date=" + string(range(1),"yyyy-MM-dd") + ...
    "&end_date=" + string(range(2),"yyyy-MM-dd") + ...
    "&" + spec.Resolution + "=" + join(spec.ApiNames,",") + ...
    "&models=" + model + "&timezone=" + spec.TimeZone;
if ~isnan(settings.Elevation)
    url = url + sprintf("&elevation=%g",settings.Elevation);
end

numAttempts = numel(settings.RetryPauses) + 1;
for attempt = 1:numAttempts
    try
        reply = settings.FetchFcn(url);
        break
    catch ME
        % 4xx means a refused request, except 408 (timeout) and 429 (rate).
        isRefused = contains(ME.identifier,"HTTP4") && ...
            ~contains(ME.identifier,["HTTP408","HTTP429"]);
        if isRefused || attempt == numAttempts
            rethrow(ME)
        end
        pause(settings.RetryPauses(attempt))
    end
end

data = reply.(spec.Resolution);
time = datetime(string(data.time(:)),InputFormat=spec.TimeFormat);
n = numel(time);
values = nan(n,numel(spec.ApiNames));
for k = 1:numel(spec.ApiNames)
    values(:,k) = data.(spec.ApiNames(k))(:)*spec.Scale(k);
end
rows = [table(time,VariableNames="Time"), ...
    array2table(values,VariableNames=spec.ValueNames), ...
    table(repmat(model,n,1),false(n,1),repmat(now,n,1), ...
    repmat(settings.Latitude,n,1),repmat(settings.Longitude,n,1), ...
    repmat(settings.Elevation,n,1),repmat(settings.Model,n,1), ...
    repmat(spec.TimeZone,n,1),VariableNames=["Source","IsProvisional", ...
    "FetchedAt","Latitude","Longitude","Elevation","Model","TimeZone"])];
% A row with any missing value counts as not available.
rows = rows(~any(isnan(values),2),:);
if spec.Resolution == "hourly"
    % Later hours are forecasts; the next one is needed to interpolate to now.
    rows = rows(rows.Time <= now+hours(1),:);
end
end
