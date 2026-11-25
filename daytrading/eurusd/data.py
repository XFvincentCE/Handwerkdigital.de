"""Daten laden (FRED, kostenlos, ohne API-Key) mit lokalem Cache."""
from __future__ import annotations

import io
import os
import urllib.request

import pandas as pd

CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache")

# Monatliche Makroreihen (OECD-Daten ueber FRED)
MACRO_SERIES = {
    "us_3m": "IR3TIB01USM156N",      # US 3-Monats-Zins
    "us_10y": "IRLTLT01USM156N",     # US 10-jaehrige Rendite
    "de_10y": "IRLTLT01DEM156N",     # Deutschland 10-jaehrige Rendite
    "us_cpi": "CPIAUCSL",            # US Verbraucherpreise
    "ez_cpi": "CP0000EZ19M086NEST",  # Eurozone HVPI
    "us_unemp": "UNRATE",            # US Arbeitslosenquote
}


def fred(series_id: str, refresh: bool = False) -> pd.Series:
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, f"{series_id}.csv")
    if refresh or not os.path.exists(path):
        url = f"https://fred.stlouisfed.org/graph/fredgraph.csv?id={series_id}"
        with urllib.request.urlopen(url, timeout=60) as r:
            raw = r.read().decode()
        with open(path, "w") as f:
            f.write(raw)
    df = pd.read_csv(path)
    s = pd.to_numeric(df.iloc[:, 1], errors="coerce")
    s.index = pd.to_datetime(df.iloc[:, 0])
    s.name = series_id
    return s.dropna()


# Monatliche Reihen der EZB (aktueller als die OECD-Kopien auf FRED)
ECB_SERIES = {
    "ez_3m": "FM/M.U2.EUR.RT.MM.EURIBOR3MD_.HSTA",   # 3-Monats-Euribor
    "ez_unemp": "LFSI/M.I9.S.UNEHRT.TOTAL0.15_74.T",  # Eurozone Arbeitslosenquote
}


def ecb(key: str, refresh: bool = False) -> pd.Series:
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, key.replace("/", "_") + ".csv")
    if refresh or not os.path.exists(path):
        url = f"https://data-api.ecb.europa.eu/service/data/{key}?format=csvdata"
        with urllib.request.urlopen(url, timeout=60) as r:
            raw = r.read().decode()
        with open(path, "w") as f:
            f.write(raw)
    df = pd.read_csv(path, usecols=["TIME_PERIOD", "OBS_VALUE"])
    s = pd.to_numeric(df.OBS_VALUE, errors="coerce")
    s.index = pd.to_datetime(df.TIME_PERIOD)
    s.name = key
    return s.dropna()


def eurusd_daily(refresh: bool = False) -> pd.DataFrame:
    """EUR/USD Tageskurs (FRED DEXUSEU, 12 Uhr New York) - nur Schlusskurse."""
    s = fred("DEXUSEU", refresh)
    df = pd.DataFrame({"close": s})
    # Ohne Intraday-Daten: Eroeffnung = Vortagesschluss, Hoch/Tief = Spanne dazwischen.
    # Das unterschaetzt die echte Tagesspanne (weniger Beruehrungen von Levels).
    df["open"] = df.close.shift().fillna(df.close)
    df["high"] = df[["open", "close"]].max(axis=1)
    df["low"] = df[["open", "close"]].min(axis=1)
    df["volume"] = 1.0
    return df[["open", "high", "low", "close", "volume"]]


def load_ohlc_csv(path: str) -> pd.DataFrame:
    """Eigene OHLC-Tagesdaten, z.B. TradingView-Export (time,open,high,low,close,Volume)."""
    df = pd.read_csv(path)
    df.columns = [c.strip().lower() for c in df.columns]
    t = df["time"] if "time" in df else df[df.columns[0]]
    idx = pd.to_datetime(t, unit="s") if pd.api.types.is_numeric_dtype(t) else pd.to_datetime(t)
    out = pd.DataFrame(index=pd.DatetimeIndex(idx).tz_localize(None).normalize())
    for c in ("open", "high", "low", "close"):
        out[c] = df[c].astype(float).values
    out["volume"] = df["volume"].astype(float).values if "volume" in df else 1.0
    return out.sort_index()


def macro_monthly(refresh: bool = False) -> pd.DataFrame:
    cols = {k: fred(v, refresh).resample("MS").last() for k, v in MACRO_SERIES.items()}
    cols.update({k: ecb(v, refresh).resample("MS").last() for k, v in ECB_SERIES.items()})
    return pd.DataFrame(cols)
