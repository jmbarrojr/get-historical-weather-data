# get-historical-weather-data

Fetch historical daily weather data directly into MATLAB — no manual downloads, no spreadsheets,
no fuss. One function call returns temperature and pressure records for any date range you need.

## How it works

`getHistoricalWeatherData` queries the free [Open-Meteo Archive API](https://open-meteo.com/en/docs/historical-weather-api)
and returns daily min, max, and mean temperature, along with sea-level and station pressure.
`getHistoricalWeatherAtTime` interpolates hourly temperature and pressure to given times.
Results are cached locally so repeated calls for the same dates are instant.

- **Place.** The default is the OIST-TC laboratory (26.4623, 127.8314, 90 m). Pass `Latitude`, `Longitude`,
  `Elevation` and `TimeZone` for another site; each site is cached separately.
- **Source.** Values come from ERA5 (`models=era5`), which is about 5-7 days behind. Days it does not cover yet
  come from ECMWF IFS and are marked provisional; they are requested again until ERA5 has them. Today's value
  includes forecast hours. Pass `RecentModel=""` to use ERA5 only.
- **Missing data.** Failed requests are repeated after a pause. Days without data are `NaN`, with a warning,
  and are never cached.
- **Time zones.** A datetime with a time zone is converted to site time. One without is taken as site time.
- **Cache.** `weather_cache.mat` (daily) and `weather_hourly_cache.mat` sit next to the functions. A damaged file,
  or one from before December 2026 that does not record the place, is backed up and rebuilt.

These are outdoor model values, not laboratory measurements: use a logged value when there is one, and never
use the outdoor temperature as a fluid temperature.

## Usage

```matlab
[Tmin, Tmax, Tmean, seaLevelPressure, stationPressure, Info] = getHistoricalWeatherData(Date)
```

| Output | Units | Description |
|---|---|---|
| `Tmin` | °C | Daily minimum temperature |
| `Tmax` | °C | Daily maximum temperature |
| `Tmean` | °C | Daily mean temperature |
| `seaLevelPressure` | Pa | Daily mean sea-level pressure |
| `stationPressure` | Pa | Daily mean pressure at the site elevation |
| `Info` | | Place, model, and the source and fetch time of each day |

### Single day or date range

```matlab
[Tmin, Tmax, Tmean, SLP, STP] = getHistoricalWeatherData(datetime('2020-05-30'));
[Tmin, Tmax, Tmean, SLP, STP] = getHistoricalWeatherData([datetime('2020-05-30') datetime('2021-05-30')]);
```

### At the time of a run

```matlab
runTime = datetime(2025,10,23,11,4,56,TimeZone="Asia/Tokyo");
Weather = getHistoricalWeatherAtTime(runTime)
```

All options are listed in `private/weatherSettings.m`.

## Tests

```matlab
runtests("tests/HistoricalWeatherTest.m")                % includes one live call
runtests("tests/HistoricalWeatherTest.m",Tag="Mocked")   % without internet
```

## Requirements

- MATLAB R2021a or later (tested in R2026b)
- Internet access for dates not yet in the local cache


## Download
You can either clone the repository, download the release as zip file, or visit
[![View get-historical-weather-data on File Exchange](https://www.mathworks.com/matlabcentral/images/matlab-file-exchange.svg)](https://www.mathworks.com/matlabcentral/fileexchange/93465-get-historical-weather-data)
