classdef HistoricalWeatherTest < matlab.unittest.TestCase
%HISTORICALWEATHERTEST Tests of the weather lookup with mocked API replies.
%
%   runtests("HistoricalWeatherTest")              mocked tests and live call
%   runtests("HistoricalWeatherTest",Tag="Mocked") without internet
%
% The mock returns pressure_msl = 1000 + latitude + UTC hour/100 hPa, so a
% value shows which place and hour it was computed for.
%
% OIST 2026

    properties
        Folder
        CacheFile
        Urls = strings(0,1)     % every request made
        EmptyUntil = struct()   % model -> days from this one on are null
        FailWhen = @(url,call) ""  % error identifier, or "" to answer
        Now = datetime(2024,6,20,3,0,0,TimeZone="UTC")
    end

    methods (TestClassSetup)
        function addFunctions(testCase)
            import matlab.unittest.fixtures.PathFixture
            folder = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(PathFixture(folder));
        end
    end

    methods (TestMethodSetup)
        function newCache(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            testCase.Folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            testCase.CacheFile = fullfile(testCase.Folder,"weather_cache.mat");
        end
    end

    methods (Test,TestTags="Mocked")
        function dailyValuesAndUnits(testCase)
            day = datetime(2024,1,10);
            [Tmin,Tmax,Tmean,slp,stp,Info] = testCase.daily(day);
            testCase.verifyEqual([Tmin Tmax Tmean],[15 25 20])
            testCase.verifyEqual([slp stp],[102646.23 101646.23],AbsTol=1e-6)
            testCase.verifyEqual(Info.Days.Source,"era5")
            testCase.verifyFalse(Info.Days.IsProvisional)
            testCase.verifyEqual(Info.Elevation,90)
            testCase.verifySubstring(testCase.Urls(1),"&models=era5&")
            testCase.verifySubstring(testCase.Urls(1),"&elevation=90")
            testCase.daily(day);
            testCase.verifyNumElements(testCase.Urls,1)
        end

        function missingDayIsNotCached(testCase)
            range = datetime(2024,1,10) + caldays([0 2]);
            testCase.EmptyUntil.era5 = range(2);
            slp = testCase.verifyWarning(@() testCase.pressure(range), ...
                'getHistoricalWeatherData:Unavailable');
            testCase.verifyEqual(isnan(slp),[false; false; true])
            testCase.EmptyUntil = struct();
            slp = testCase.pressure(range);
            testCase.verifyFalse(any(isnan(slp)))
            testCase.verifyNumElements(testCase.Urls,2)
            testCase.verifySubstring(testCase.Urls(2), ...
                "start_date=2024-01-12&end_date=2024-01-12")
        end

        function recentDayIsProvisionalUntilEra5HasIt(testCase)
            day = datetime(2024,6,18);
            testCase.EmptyUntil.era5 = day;
            [~,~,~,slp,~,Info] = testCase.daily(day);
            testCase.verifyFalse(isnan(slp))
            testCase.verifyEqual(Info.Days.Source,"ecmwf_ifs")
            testCase.verifyTrue(Info.Days.IsProvisional)
            testCase.daily(day);
            testCase.verifyNumElements(testCase.Urls,2)

            testCase.Now = testCase.Now + days(5);
            testCase.EmptyUntil = struct();
            [~,~,~,~,~,Info] = testCase.daily(day);
            testCase.verifyEqual(Info.Days.Source,"era5")
            testCase.verifyFalse(Info.Days.IsProvisional)
        end

        function provisionalValueSurvivesFailedRefresh(testCase)
            day = datetime(2024,6,18);
            testCase.EmptyUntil.era5 = day;
            testCase.pressure(day);
            testCase.Now = testCase.Now + days(1);
            testCase.FailWhen = @(~,~) "MATLAB:webservices:Timeout";
            slp = testCase.verifyWarning(@() testCase.pressure(day), ...
                'getHistoricalWeatherData:RequestFailed');
            testCase.verifyFalse(isnan(slp))
        end

        function changedLocationIsRequestedAgain(testCase)
            day = datetime(2024,1,10);
            home = testCase.pressure(day);
            away = testCase.pressure(day,Latitude=43.06,Longitude=141.35,Elevation=17);
            testCase.verifyEqual(away-home,100*(43.06-26.4623),AbsTol=1e-6)
            testCase.pressure(day,Elevation=82);
            testCase.verifyNumElements(testCase.Urls,3)
            testCase.verifyEqual(testCase.pressure(day),home)
            testCase.verifyNumElements(testCase.Urls,3)
        end

        function partialFailureKeepsOtherDays(testCase)
            testCase.pressure(datetime(2024,1,12));
            testCase.FailWhen = @(url,~) failFor(url,"start_date=2024-01-13");
            range = datetime(2024,1,[10 14]);
            slp = testCase.verifyWarning(@() testCase.pressure(range), ...
                'getHistoricalWeatherData:RequestFailed');
            testCase.verifyEqual(isnan(slp),logical([0 0 0 1 1]'))
            % 12 January came from the cache; 13-14 January was tried three times.
            testCase.verifyEqual(extractBetween(testCase.Urls,"start_date=","&"), ...
                ["2024-01-12"; "2024-01-10"; repmat("2024-01-13",3,1)])
        end

        function temporaryErrorIsRetriedAndRefusalIsNot(testCase)
            testCase.FailWhen = @(~,call) failFirst(call,2);
            slp = testCase.pressure(datetime(2024,1,10));
            testCase.verifyFalse(isnan(slp))
            testCase.verifyNumElements(testCase.Urls,3)

            testCase.Urls = strings(0,1);
            testCase.FailWhen = @(~,~) "MATLAB:webservices:HTTP400StatusCodeError";
            testCase.verifyWarning(@() testCase.pressure(datetime(2024,1,11)), ...
                'getHistoricalWeatherData:RequestFailed');
            testCase.verifyNumElements(testCase.Urls,1)
        end

        function zonedDatesUseSiteDay(testCase)
            % 20:00 UTC on 9 January is 05:00 on 10 January in Japan.
            zoned = datetime(2024,1,9,20,0,0,TimeZone="UTC");
            [~,~,~,~,~,Info] = testCase.daily(zoned);
            testCase.verifyEqual(Info.Days.Time,datetime(2024,1,10))
            testCase.pressure(datetime(2024,1,10));
            testCase.verifyNumElements(testCase.Urls,1)
        end

        function damagedAndOldCachesAreBackedUp(testCase)
            fid = fopen(testCase.CacheFile,'w');
            fwrite(fid,'not a mat file');
            fclose(fid);
            slp = testCase.verifyWarning(@() testCase.pressure(datetime(2024,1,10)), ...
                'getHistoricalWeatherData:CacheNotUsed');
            testCase.verifyEqual(slp,102646.23,AbsTol=1e-6)
            backup = dir(fullfile(testCase.Folder,"*_backup_*.mat"));
            testCase.verifyEqual(string(fileread(fullfile(testCase.Folder, ...
                backup.name))),"not a mat file")

            % The format before December 2026 did not record the place.
            cache = struct(Date=datetime(2024,1,10),Tmin=1,Tmax=1,Tmean=1, ...
                SeaLevelPressure=1,StationPressure=1);
            save(testCase.CacheFile,'cache')
            slp = testCase.verifyWarning(@() testCase.pressure(datetime(2024,1,10)), ...
                'getHistoricalWeatherData:CacheNotUsed');
            testCase.verifyEqual(slp,102646.23,AbsTol=1e-6)
            testCase.verifyNumElements(dir(fullfile(testCase.Folder,"*_backup_*.mat")),2)
            testCase.verifyNumElements(dir(fullfile(testCase.Folder,"*.mat")),3)
        end

        function oldCacheIsKeptWhenOffline(testCase)
            cache = struct(Date=datetime(2024,1,10));
            save(testCase.CacheFile,'cache')
            before = dir(testCase.CacheFile);
            testCase.FailWhen = @(~,~) "MATLAB:webservices:UnknownHost";
            testCase.verifyWarning(@() testCase.pressure(datetime(2024,1,10)), ...
                'getHistoricalWeatherData:Unavailable');
            testCase.verifyEqual(dir(testCase.CacheFile),before)
        end

        function hourlyInterpolationAndTimeZones(testCase)
            % 09:15 in Japan is 00:15 UTC: a quarter of the way to 01:00.
            japan = datetime(2024,1,10,9,15,0,TimeZone="Asia/Tokyo");
            utc = japan;
            utc.TimeZone = "UTC";
            Weather = testCase.hourly([japan; utc]);
            testCase.verifyEqual(Weather.SeaLevelPressure, ...
                [102646.48; 102646.48],AbsTol=1e-6)
            testCase.verifyEqual(Weather.StationPressure, ...
                [101646.48; 101646.48],AbsTol=1e-6)
            testCase.verifyEqual(Weather.OutdoorTemperature,[0.25; 0.25],AbsTol=1e-9)
            unzoned = testCase.hourly(datetime(2024,1,10,9,15,0));
            testCase.verifyEqual(unzoned.SeaLevelPressure,102646.48,AbsTol=1e-6)

            % Across midnight UTC, and exactly on the hour before a gap.
            midnight = testCase.hourly(datetime(2024,1,10,23,30,0,TimeZone="UTC"));
            testCase.verifyEqual(midnight.OutdoorTemperature,11.5,AbsTol=1e-9)
            testCase.EmptyUntil.era5 = datetime(2024,1,20);
            onHour = testCase.hourly(datetime(2024,1,19,23,0,0,TimeZone="UTC"));
            testCase.verifyEqual(onHour.OutdoorTemperature,23,AbsTol=1e-9)
        end

        function hourlyFutureAndRecentTimes(testCase)
            testCase.EmptyUntil.era5 = datetime(2024,6,15);
            times = [testCase.Now-minutes(10); testCase.Now+hours(2); NaT(TimeZone="UTC")];
            Weather = testCase.verifyWarning(@() testCase.hourly(times), ...
                'getHistoricalWeatherData:Unavailable');
            testCase.verifyEqual(isnan(Weather.SeaLevelPressure),[false; true; true])
            testCase.verifyEqual(Weather.IsProvisional,[true; false; false])
            testCase.verifyEqual(Weather.Source(1),"ecmwf_ifs")
            testCase.verifyTrue(all(ismissing(Weather.Source(2:3))))
        end
    end

    methods (Test,TestTags="Live")
        function liveValuesAgreeAcrossResolutions(testCase)
            % ERA5 at the laboratory, 1 July 2024: 1010.2 and 1000.0 hPa.
            [~,~,Tmean,slp,stp,Info] = getHistoricalWeatherData( ...
                datetime(2024,7,1),CacheFile=testCase.CacheFile);
            testCase.verifyEqual([Tmean slp stp],[27.9 101020 100000], ...
                AbsTol=[0.3 30 30])
            testCase.verifyEqual(Info.Days.Source,"era5")
            times = datetime(2024,7,1,0:23,0,0,TimeZone="Asia/Tokyo");
            Weather = getHistoricalWeatherAtTime(times, ...
                CacheFile=fullfile(testCase.Folder,"hourly.mat"));
            testCase.verifyEqual([mean(Weather.OutdoorTemperature), ...
                mean(Weather.SeaLevelPressure),mean(Weather.StationPressure)], ...
                [Tmean slp stp],AbsTol=[0.1 10 10])  % the API rounds to 0.1
        end
    end

    methods
        function varargout = daily(testCase,date,varargin)
            [varargout{1:nargout}] = getHistoricalWeatherData(date, ...
                varargin{:},CacheFile=testCase.CacheFile,Now=testCase.Now, ...
                RetryPauses=[0 0],FetchFcn=@testCase.reply);
        end

        function slp = pressure(testCase,varargin)
            [~,~,~,slp] = testCase.daily(varargin{:});
        end

        function Weather = hourly(testCase,times)
            Weather = getHistoricalWeatherAtTime(times, ...
                CacheFile=fullfile(testCase.Folder,"hourly.mat"),Now=testCase.Now, ...
                RetryPauses=[0 0],FetchFcn=@testCase.reply);
        end

        function out = reply(testCase,url)
            % Answer one request as jsondecode would, or fail as asked.
            testCase.Urls(end+1,1) = url;
            failure = testCase.FailWhen(url,numel(testCase.Urls));
            if failure ~= ""
                error(failure,'Mocked failure')
            end
            get = @(name) extractBefore(extractAfter(url,name+"=")+"&","&");
            day = (datetime(get("start_date")):caldays(1):datetime(get("end_date")))';
            isHourly = contains(url,"&hourly=");
            if isHourly
                time = reshape((day+hours(0:23))',[],1);
                format = "yyyy-MM-dd'T'HH:mm";
            else
                time = day;
                format = "yyyy-MM-dd";
            end
            pressure = 1000 + str2double(get("latitude")) + hour(time)/100;
            isNull = false(size(time));
            if isfield(testCase.EmptyUntil,get("models"))
                isNull = time >= testCase.EmptyUntil.(get("models"));
            end
            pressure(isNull) = NaN;
            data.time = cellstr(string(time,format));
            if isHourly
                data.temperature_2m = hour(time);
                data.pressure_msl = pressure;
                data.surface_pressure = pressure - 10;
                out.hourly = data;
            else
                data.temperature_2m_min = 15*ones(size(time));
                data.temperature_2m_max = 25*ones(size(time));
                data.temperature_2m_mean = 20*ones(size(time));
                data.pressure_msl_mean = pressure;
                data.surface_pressure_mean = pressure - 10;
                out.daily = data;
            end
        end
    end
end

%% NESTED FUNCTIONS
% -------------------------------------------------------------------------
function id = failFor(url,text)
% Fail the requests whose address contains text.
id = "";
if contains(url,text)
    id = "MATLAB:webservices:Timeout";
end
end

% -------------------------------------------------------------------------
function id = failFirst(call,count)
% Fail the first count requests.
id = "";
if call <= count
    id = "MATLAB:webservices:HTTP503StatusCodeError";
end
end
