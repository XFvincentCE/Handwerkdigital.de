"""
Ebene 2 - WANN: Saisonalitaet nach Kalendermonat.

Regeln aus dem Video:
  Long-Fenster:  Trefferquote >= 65 %, Sharpe >= 1, Statistik nimmt nicht ab
  Short-Fenster: Trefferquote <= 35 %, Sharpe <= -1, Statistik nimmt nicht ab

Umsetzung ohne Blick in die Zukunft: Fuer das Jahr Y werden die Statistiken
nur aus den Jahren VOR Y berechnet (bis zu 20 Jahre, mindestens 10).
"Nimmt nicht ab" = Trefferquote der letzten 5 Jahre ist nicht schlechter als
die ueber den ganzen Zeitraum.
Sharpe = Mittelwert / Standardabweichung der Monatsrenditen * Wurzel(12).
"""
from __future__ import annotations

import numpy as np
import pandas as pd

MIN_WIN, MIN_SHARPE = 0.65, 1.0


def monthly_returns(fx_daily: pd.Series) -> pd.DataFrame:
    m = np.log(fx_daily.resample("ME").last()).diff().dropna()
    return pd.DataFrame({"jahr": m.index.year, "monat": m.index.month, "r": m.values}, index=m.index)


def month_stats(r: pd.Series) -> tuple[float, float]:
    win = (r > 0).mean()
    sharpe = r.mean() / r.std() * np.sqrt(12) if r.std() > 0 else 0.0
    return win, sharpe


def classify(hist: pd.Series) -> int:
    """hist: Renditen eines Kalendermonats in den Vorjahren (chronologisch)."""
    if len(hist) < 10:
        return 0
    win, sh = month_stats(hist)
    win5 = (hist.iloc[-5:] > 0).mean()
    if win >= MIN_WIN and sh >= MIN_SHARPE and win5 >= win:
        return 1
    if win <= 1 - MIN_WIN and sh <= -MIN_SHARPE and win5 <= win:
        return -1
    return 0


def walk_forward_signals(mr: pd.DataFrame, lookback: int = 20) -> pd.DataFrame:
    """Signal je (Jahr, Monat), nur aus frueheren Jahren berechnet."""
    out = []
    for y in sorted(mr.jahr.unique()):
        past = mr[(mr.jahr < y) & (mr.jahr >= y - lookback)]
        for mo in range(1, 13):
            sig = classify(past[past.monat == mo].r)
            out.append({"jahr": y, "monat": mo, "signal": sig})
    return pd.DataFrame(out)


def full_sample_table(mr: pd.DataFrame) -> pd.DataFrame:
    """Statistik je Monat ueber den gesamten Zeitraum (Rueckblick, wie im Video)."""
    rows = []
    for mo, g in mr.groupby("monat"):
        win, sh = month_stats(g.r)
        rows.append({"Monat": mo, "Jahre": len(g), "Ø Rendite": f"{g.r.mean():+.2%}",
                     "Treffer": f"{win:.0%}", "Treffer 5J": f"{(g.r.iloc[-5:] > 0).mean():.0%}",
                     "Sharpe": round(sh, 2), "Signal": classify(g.r)})
    return pd.DataFrame(rows).set_index("Monat")


def evaluate(mr: pd.DataFrame, sig: pd.DataFrame) -> dict:
    d = mr.merge(sig, on=["jahr", "monat"])
    d = d[d.signal != 0]
    if d.empty:
        return {"Signale": 0}
    pnl = d.signal * d.r
    return {"Signale": len(d), "Treffer": f"{(pnl > 0).mean():.0%}",
            "Ø je Signal": f"{pnl.mean():+.2%}", "Summe": f"{pnl.sum():+.1%}"}


def random_false_positives(mr: pd.DataFrame, n_sims: int = 200, seed: int = 0) -> float:
    """Wie viele Monate erfuellen die Regeln bei reinen Zufallsdaten (gleiche Volatilitaet)?"""
    rng = np.random.default_rng(seed)
    years = mr.jahr.nunique()
    vol = mr.r.std()
    hits = 0
    for _ in range(n_sims):
        for _mo in range(12):
            hits += classify(pd.Series(rng.normal(0, vol, years))) != 0
    return hits / n_sims
