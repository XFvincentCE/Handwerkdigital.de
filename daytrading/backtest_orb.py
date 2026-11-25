"""
Opening Range Breakout (ORB) Backtest fuer ES / MES auf 5-Minuten-Daten.

Regeln (Zeiten in New Yorker Zeit, 9:30 NY = 15:30 DE):
  - Opening Range = Hoch/Tief von 9:30-9:45 (erste 15 Minuten)
  - Signal: 5m-Kerze SCHLIESST ueber OR-Hoch (Long) bzw. unter OR-Tief (Short)
  - Einstieg: Eroeffnung der NAECHSTEN Kerze (kein Blick in die Zukunft)
  - Stop: andere Seite der Range ("full") oder Mitte der Range ("mid")
  - Ziel: R-Vielfaches des Risikos
  - Zeitausstieg: spaetestens Schluss der Kerze vor EXIT_TIME
  - Max. 1 Trade pro Tag
  - Werden Stop und Ziel in derselben Kerze beruehrt -> Stop (konservativ)

Optionale Filter:
  - vwap:  Long nur ueber VWAP, Short nur darunter (Wert bei Signal-Kerze)
  - rsi:   Long nur wenn RSI(14) auf 15m > 50, Short nur < 50
           (letzte ABGESCHLOSSENE 15m-Kerze)
  - width: OR-Breite zwischen 0.5x und 1.5x des Durchschnitts der letzten 14 Tage

Aufruf:
  python backtest_orb.py daten.csv
  python backtest_orb.py daten.csv --stop mid --target 1.5
  python backtest_orb.py --demo        (Zufallsdaten, nur zum Funktionstest!)

CSV-Format: Spalten time/datetime/date, open, high, low, close (Volume optional).
TradingView-Export ("Chartdaten exportieren") funktioniert direkt.
Zeitstempel mit Zeitzone oder Unix-Sekunden werden nach New York umgerechnet.
Zeitstempel ohne Zeitzone werden als --tz interpretiert (Standard: America/New_York).
"""

from __future__ import annotations

import argparse
import itertools
import sys
from dataclasses import dataclass

import numpy as np
import pandas as pd

NY = "America/New_York"
POINT_VALUE = {"MES": 5.0, "ES": 50.0}
TICK = 0.25


# ----------------------------------------------------------------------------
# Daten laden
# ----------------------------------------------------------------------------
def load_csv(path: str, tz: str) -> pd.DataFrame:
    df = pd.read_csv(path)
    df.columns = [c.strip().lower() for c in df.columns]
    tcol = next((c for c in ("time", "datetime", "date", "timestamp") if c in df.columns), None)
    if tcol is None:
        sys.exit(f"Keine Zeitspalte gefunden. Spalten: {list(df.columns)}")
    t = df[tcol]
    if np.issubdtype(t.dtype, np.number):
        idx = pd.to_datetime(t, unit="s", utc=True)
    else:
        idx = pd.to_datetime(t, utc=False, format="mixed")
        if idx.dt.tz is None:
            idx = idx.dt.tz_localize(tz)
    df.index = pd.DatetimeIndex(idx).tz_convert(NY)
    df = df[["open", "high", "low", "close"]].astype(float).sort_index()
    df = df[~df.index.duplicated()]
    return df


def demo_data(days: int = 500, seed: int = 1) -> pd.DataFrame:
    """Zufallsbewegung (Random Walk) - hat per Definition KEINEN Vorteil."""
    rng = np.random.default_rng(seed)
    dates = pd.bdate_range("2023-01-02", periods=days, tz=NY)
    frames, price = [], 4000.0
    for d in dates:
        idx = pd.date_range(d + pd.Timedelta("9h30min"), periods=78, freq="5min")
        vol = rng.uniform(0.8, 2.0)
        ret = rng.normal(0, vol, 78)
        close = price + np.cumsum(ret)
        open_ = np.r_[price, close[:-1]]
        hi = np.maximum(open_, close) + np.abs(rng.normal(0, vol * 0.6, 78))
        lo = np.minimum(open_, close) - np.abs(rng.normal(0, vol * 0.6, 78))
        r = lambda x: np.round(x / TICK) * TICK
        frames.append(pd.DataFrame({"open": r(open_), "high": r(hi), "low": r(lo), "close": r(close)}, index=idx))
        price = close[-1] + rng.normal(0, 5)
    return pd.concat(frames)


# ----------------------------------------------------------------------------
# Indikatoren
# ----------------------------------------------------------------------------
def rsi(series: pd.Series, n: int = 14) -> pd.Series:
    d = series.diff()
    up = d.clip(lower=0).ewm(alpha=1 / n, adjust=False).mean()
    dn = (-d.clip(upper=0)).ewm(alpha=1 / n, adjust=False).mean()
    rs = up / dn.replace(0, np.nan)
    return 100 - 100 / (1 + rs)


def add_indicators(df: pd.DataFrame) -> pd.DataFrame:
    df = df.between_time("09:30", "15:55").copy()  # nur regulaere Handelszeit (RTH)
    df["day"] = df.index.date
    # Session-VWAP (typischer Preis; ohne Volumen -> gleichgewichtet)
    tp = (df.high + df.low + df.close) / 3
    df["vwap"] = tp.groupby(df.day).transform(lambda s: s.expanding().mean())
    # RSI(14) auf 15m, nur abgeschlossene Kerzen: 15m-Kerze 9:30 ist um 9:45 fertig
    c15 = df.close.resample("15min", label="left", closed="left").last().dropna()
    r15 = rsi(c15).shift(1)  # Wert gilt erst ab Beginn der naechsten 15m-Kerze
    df["rsi15"] = r15.reindex(df.index, method="ffill")
    return df


# ----------------------------------------------------------------------------
# Backtest
# ----------------------------------------------------------------------------
@dataclass
class Params:
    stop: str = "full"          # "full" oder "mid"
    target_r: float = 2.0
    or_minutes: int = 15
    last_entry: str = "11:00"   # NY (= 17:00 DE)
    exit_time: str = "11:30"    # NY (= 17:30 DE)
    vwap: bool = False
    rsi: bool = False
    width: bool = False
    cost_pts: float = 0.5       # Slippage + Gebuehren pro Round-Turn in Punkten


def run(df: pd.DataFrame, p: Params) -> pd.DataFrame:
    or_end = (pd.Timestamp("09:30") + pd.Timedelta(minutes=p.or_minutes)).time()
    last_entry = pd.Timestamp(p.last_entry).time()
    exit_t = pd.Timestamp(p.exit_time).time()

    days = []
    for day, g in df.groupby("day", sort=True):
        o = g[g.index.time < or_end]
        if len(o) < p.or_minutes // 5:
            continue
        days.append((day, g, o.high.max(), o.low.min()))

    widths = pd.Series([h - l for _, _, h, l in days])
    avg_w = widths.shift(1).rolling(14).mean()

    trades = []
    for i, (day, g, orh, orl) in enumerate(days):
        w = orh - orl
        if w <= 0:
            continue
        if p.width:
            a = avg_w.iloc[i]
            if np.isnan(a) or not (0.5 * a <= w <= 1.5 * a):
                continue

        after = g[(g.index.time >= or_end) & (g.index.time < exit_t)]
        bars = list(after.itertuples())
        for j, b in enumerate(bars[:-1]):
            if b.Index.time() > last_entry:
                break
            side = 1 if b.close > orh else -1 if b.close < orl else 0
            if side == 0:
                continue
            if p.vwap and (b.close - b.vwap) * side <= 0:
                continue
            if p.rsi and (np.isnan(b.rsi15) or (b.rsi15 - 50) * side <= 0):
                continue

            nxt = bars[j + 1]
            entry = nxt.open
            stop = (orl if side == 1 else orh) if p.stop == "full" else (orh + orl) / 2
            risk = (entry - stop) * side
            if risk <= TICK:  # Kurs ist schon hinter dem Stop gegappt
                break
            target = entry + side * p.target_r * risk

            exit_px, reason = None, "Zeit"
            for k in bars[j + 1:]:
                hit_stop = (k.low <= stop) if side == 1 else (k.high >= stop)
                hit_tgt = (k.high >= target) if side == 1 else (k.low <= target)
                if hit_stop:
                    exit_px, reason = (min(stop, k.open) if side == 1 else max(stop, k.open)), "Stop"
                    break
                if hit_tgt:
                    exit_px, reason = target, "Ziel"
                    break
            if exit_px is None:
                exit_px = bars[-1].close

            pts = (exit_px - entry) * side - p.cost_pts
            trades.append(dict(day=day, side="Long" if side == 1 else "Short", entry=entry,
                               stop=stop, target=target, exit=exit_px, reason=reason,
                               risk_pts=risk, pts=pts, R=pts / risk))
            break  # max 1 Trade pro Tag
    return pd.DataFrame(trades)


def stats(t: pd.DataFrame, point_value: float) -> dict:
    if t.empty:
        return dict(Trades=0)
    eq = t.R.cumsum()
    dd = (eq - eq.cummax()).min()
    wins, losses = t.R[t.R > 0], t.R[t.R <= 0]
    pf = wins.sum() / -losses.sum() if losses.sum() < 0 else np.inf
    return {
        "Trades": len(t),
        "Trefferquote": f"{len(wins) / len(t):.0%}",
        "Erwartung (R)": round(t.R.mean(), 3),
        "Summe (R)": round(t.R.sum(), 1),
        "Profit-Faktor": round(pf, 2),
        "Max DD (R)": round(dd, 1),
        "Netto $ (1 Kontr.)": round(t.pts.sum() * point_value),
    }


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("csv", nargs="?")
    ap.add_argument("--demo", action="store_true", help="Zufallsdaten statt CSV (nur Funktionstest)")
    ap.add_argument("--tz", default=NY, help="Zeitzone fuer Zeitstempel ohne Zone, z.B. Europe/Berlin")
    ap.add_argument("--contract", choices=POINT_VALUE, default="MES")
    ap.add_argument("--stop", choices=["full", "mid"], default="full")
    ap.add_argument("--target", type=float, default=2.0)
    ap.add_argument("--cost", type=float, default=0.5, help="Kosten pro Round-Turn in Punkten")
    ap.add_argument("--trades-out", default="trades.csv")
    ap.add_argument("--plot", default="equity.png")
    a = ap.parse_args()

    if a.demo:
        raw = demo_data()
        print("ACHTUNG: Zufallsdaten - Ergebnisse sind bedeutungslos, nur Funktionstest.\n")
    elif a.csv:
        raw = load_csv(a.csv, a.tz)
    else:
        ap.error("CSV-Datei angeben oder --demo")

    df = add_indicators(raw)
    pv = POINT_VALUE[a.contract]
    print(f"Daten: {df.index[0]:%Y-%m-%d} bis {df.index[-1]:%Y-%m-%d}, {df.day.nunique()} Handelstage")
    print(f"Stop={a.stop}, Ziel={a.target}R, Kosten={a.cost} Pkt/Trade, Kontrakt={a.contract}\n")

    # Alle Filter-Kombinationen vergleichen
    rows, results = [], {}
    for vw, rs, wd in itertools.product([False, True], repeat=3):
        p = Params(stop=a.stop, target_r=a.target, vwap=vw, rsi=rs, width=wd, cost_pts=a.cost)
        t = run(df, p)
        name = "+".join(n for n, on in (("VWAP", vw), ("RSI", rs), ("Breite", wd)) if on) or "Basis"
        results[name] = t
        rows.append({"Variante": name, **stats(t, pv)})
    print(pd.DataFrame(rows).set_index("Variante").to_string())

    # In-Sample / Out-of-Sample fuer die Basis-Variante und die beste Variante
    print("\nStabilitaetscheck: erste vs. zweite Haelfte des Zeitraums (Erwartung in R)")
    split = sorted(df.day.unique())[df.day.nunique() // 2]
    rows = []
    for name, t in results.items():
        if t.empty:
            continue
        a1, a2 = t[t.day < split].R, t[t.day >= split].R
        rows.append({"Variante": name, "1. Haelfte": round(a1.mean(), 3), "2. Haelfte": round(a2.mean(), 3),
                     "n1": len(a1), "n2": len(a2)})
    print(pd.DataFrame(rows).set_index("Variante").to_string())

    base = results["Basis"]
    if not base.empty:
        base.to_csv(a.trades_out, index=False)
        print(f"\nTrades der Basis-Variante gespeichert: {a.trades_out}")
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(figsize=(10, 5))
        for name, t in results.items():
            if not t.empty:
                ax.plot(pd.to_datetime(t.day), t.R.cumsum(), label=name, lw=1.2)
        ax.axhline(0, color="grey", lw=0.8)
        ax.set_ylabel("Kumuliert (R)")
        ax.set_title(f"ORB {a.contract} - Stop {a.stop}, Ziel {a.target}R, inkl. Kosten")
        ax.legend(fontsize=8)
        fig.tight_layout()
        fig.savefig(a.plot, dpi=110)
        print(f"Equity-Kurve gespeichert: {a.plot}")
    except ImportError:
        pass


if __name__ == "__main__":
    main()
