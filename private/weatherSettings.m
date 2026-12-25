function settings = weatherSettings(settings)
%WEATHERSETTINGS Location, model, cache and retry settings of the weather lookup.
%
%   settings = weatherSettings(Name=Value) returns the defaults below with
%   the given values replaced. getHistoricalWeatherData and
%   getHistoricalWeatherAtTime accept the same names.
%
% Location (default: OIST-TC laboratory)
%   Latitude, Longitude - [deg]
%   Elevation    - height used for temperature and station pressure [m].
%                  NaN lets Open-Meteo use its terrain model.
%   TimeZone     - zone of the local day and of times without a zone
% Data source
%   Model        - pinned Open-Meteo model (ERA5 lags about 5-7 days)
%   RecentModel  - model for recent days that Model does not cover yet;
%                  "" turns it off. Its values are marked provisional.
%   RecentDays   - age limit for using RecentModel [days]
%   RefreshHours - age after which a provisional value is requested again [h]
% Requests and cache
%   Timeout      - time limit of one request [s]
%   RetryPauses  - pause before each repeated request [s]
%   CacheFile    - "" uses the default file next to the functions
%   FetchFcn, Now - replacements for the web request and the clock (tests)
%
% OIST 2026

arguments
    settings.Latitude (1,1) double {mustBeInRange(settings.Latitude,-90,90)} = 26.4623
    settings.Longitude (1,1) double {mustBeInRange(settings.Longitude,-180,180)} = 127.8314
    settings.Elevation (1,1) double = 90
    settings.TimeZone (1,1) string = "Asia/Tokyo"
    settings.Model (1,1) string {mustBeNonzeroLengthText} = "era5"
    settings.RecentModel (1,1) string = "ecmwf_ifs"
    settings.RecentDays (1,1) double {mustBeNonnegative} = 30
    settings.RefreshHours (1,1) double {mustBeNonnegative} = 6
    settings.Timeout (1,1) double {mustBePositive} = 30
    settings.RetryPauses double {mustBeNonnegative} = [2 5]
    settings.CacheFile (1,1) string = ""
    settings.FetchFcn = []
    settings.Now (1,1) datetime = datetime('now',TimeZone='UTC')
end

if isempty(settings.FetchFcn)
    webOptions = weboptions(Timeout=settings.Timeout,ContentType="json");
    settings.FetchFcn = @(url) webread(url,webOptions);
end
if isempty(settings.Now.TimeZone)
    settings.Now.TimeZone = settings.TimeZone;
end
end
