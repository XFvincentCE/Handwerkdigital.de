"""
Ebene 3 - WO: Fibonacci-Einstieg mit Konfluenz aus Volumenprofil und Oeffnungspreisen.

Regeln (aus dem Video, wo noetig eindeutig gemacht):
  Impuls:    letztes bestaetigtes Swing-Tief L (Pivot, k Tage links/rechts)
             bis zum hoechsten Kurs H danach. Mindestgroesse: min_atr * ATR.
  Einstieg:  Limit-Order am 0,618-Retracement  E = H - 0,618 * (H - L)
  Stop:      1,0-Level = L
  Management (negative Fib-Erweiterungen ueber H):
             -0,27 -> Stop auf Einstieg (Break Even)
             -0,62 -> 50 % schliessen
             -1,0  -> restliche 50 % schliessen
  Ungueltig: Kurs erreicht L, bevor der Einstieg ausgefuehrt wurde.
  Konfluenz: mindestens ein Level im Bereich 0,5-0,786 des Impulses:
             - Value Area High/Low und Point of Control des Vorjahres,
               Vorquartals und Vormonats
             - Eroeffnungskurs von Jahr, Quartal, Monat, Woche
  Short:     spiegelbildlich.

Annahmen fuer die Simulation (konservativ):
  - Werden in derselben Kerze Stop und Ziel beruehrt, zaehlt zuerst der Stop.
  - In der Einstiegskerze wird nur der Stop geprueft, keine Ziele.
  - Maximale Haltedauer: max_hold Handelstage, dann Ausstieg zum Schlusskurs.
"""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np
import pandas as pd

ENTRY, BE, TP1, TP2 = 0.618, 0.27, 0.62, 1.0
BOX = (0.5, 0.786)


# ----------------------------------------------------------------------------
# Objektive Levels
# ----------------------------------------------------------------------------
def value_area(prices: np.ndarray, volume: np.ndarray, bin_size: float, va: float = 0.70):
    """Volumenprofil: Point of Control und Value Area (70 %)."""
    lo = np.floor(prices.min() / bin_size) * bin_size
    idx = ((prices - lo) / bin_size).astype(int)
    hist = np.bincount(idx, weights=volume)
    poc = int(hist.argmax())
    a = b = poc
    total, acc = hist.sum(), hist[poc]
    while acc < va * total:
        up = hist[b + 1] if b + 1 < len(hist) else -1
        dn = hist[a - 1] if a - 1 >= 0 else -1
        if up >= dn:
            b += 1
            acc += up
        else:
            a -= 1
            acc += dn
    centre = lambda i: lo + (i + 0.5) * bin_size
    return centre(b), centre(a), centre(poc)  # VAH, VAL, POC


def profile_levels(df: pd.DataFrame, freq: str, bin_size: float) -> pd.DataFrame:
    """VAH/VAL/POC je abgeschlossener Periode, gueltig ab der FOLGENDEN Periode."""
    # Bei reinen Schlusskursen: Zeit-am-Preis-Profil; mit Volumen: Volumenprofil.
    tp = (df.high + df.low + df.close) / 3
    rows = {}
    for p, g in df.groupby(df.index.to_period(freq)):
        if len(g) < 3:
            continue
        rows[p + 1] = value_area(tp.loc[g.index].values, df.volume.loc[g.index].values, bin_size)
    lv = pd.DataFrame(rows, index=["vah", "val", "poc"]).T
    per = df.index.to_period(freq)
    return lv.reindex(per).set_axis(df.index).add_prefix(f"{freq}_")


def opening_levels(df: pd.DataFrame) -> pd.DataFrame:
    out = pd.DataFrame(index=df.index)
    for name, freq in (("open_Y", "Y"), ("open_Q", "Q"), ("open_M", "M"), ("open_W", "W")):
        per = df.index.to_period(freq)
        out[name] = df.open.groupby(per).transform("first")
    return out


def all_levels(df: pd.DataFrame, bin_size: float = 0.0010) -> pd.DataFrame:
    parts = [profile_levels(df, f, bin_size) for f in ("Y", "Q", "M")]
    parts.append(opening_levels(df))
    return pd.concat(parts, axis=1)


# ----------------------------------------------------------------------------
# Trade-Simulation
# ----------------------------------------------------------------------------
@dataclass
class Params:
    k: int = 5                # Pivot-Bestaetigung (Tage links/rechts)
    min_atr: float = 3.0      # Mindestgroesse des Impulses in ATR
    confluence: bool = True
    max_hold: int = 120
    cost: float = 0.00015     # Spread + Slippage pro Round-Turn (1,5 Pips)


def atr(df: pd.DataFrame, n: int = 14) -> pd.Series:
    pc = df.close.shift()
    tr = pd.concat([df.high - df.low, (df.high - pc).abs(), (df.low - pc).abs()], axis=1).max(axis=1)
    return tr.rolling(n).mean()


def pivots(series: np.ndarray, k: int, kind: str) -> np.ndarray:
    """Pivot an Index i, bestaetigt erst bei i+k. Rueckgabe: bool je Index."""
    n = len(series)
    piv = np.zeros(n, bool)
    for i in range(k, n - k):
        w = series[i - k:i + k + 1]
        if (kind == "low" and series[i] == w.min()) or (kind == "high" and series[i] == w.max()):
            piv[i] = True
    return piv


def simulate(df: pd.DataFrame, levels: pd.DataFrame, bias: pd.Series, p: Params) -> pd.DataFrame:
    """bias: je Tag +1 (nur Long erlaubt), -1 (nur Short), 2 (beides), 0 (nichts)."""
    o, h, l, c = (df[x].values for x in ("open", "high", "low", "close"))
    a = atr(df).values
    lv = levels.values
    piv_lo, piv_hi = pivots(l, p.k, "low"), pivots(h, p.k, "high")
    dates = df.index
    trades = []

    for side in (1, -1):
        piv = piv_lo if side == 1 else piv_hi
        anchor = None     # Index des Swing-Punkts L (bzw. H bei Short)
        ext = None        # Extrem des Impulses H (bzw. L bei Short)
        ext_i = None
        i = p.k
        while i < len(df):
            # neues Swing-Tief wird am Tag i bestaetigt (Pivot bei i-k)
            j = i - p.k
            if piv[j]:
                anchor = j
                seg = h[j:i + 1] if side == 1 else l[j:i + 1]
                ext_i = j + (int(np.argmax(seg)) if side == 1 else int(np.argmin(seg)))
                ext = seg.max() if side == 1 else seg.min()
            if anchor is None:
                i += 1
                continue

            start = l[anchor] if side == 1 else h[anchor]
            rng = (ext - start) * side
            entry = ext - side * ENTRY * rng

            # Einstieg nur an einem Tag NACH dem Extrem, wenn Kurs das Limit erreicht
            # Nur ein FRISCHES Erreichen zaehlt: Tag oeffnet noch vor dem Level und laeuft hinein.
            # (Lag der Kurs schon dahinter, waere der Fuellkurs unklar -> kein Trade.)
            touched = (o[i] > entry >= l[i]) if side == 1 else (o[i] < entry <= h[i])
            beyond_stop = (l[i] <= start) if side == 1 else (h[i] >= start)
            valid = rng > 0 and not np.isnan(a[i]) and rng >= p.min_atr * a[i] and i > ext_i

            if valid and touched and bias.iloc[i] in (side, 2):
                ok = True
                if p.confluence:
                    box_a = ext - side * BOX[0] * rng
                    box_b = ext - side * BOX[1] * rng
                    lo_b, hi_b = min(box_a, box_b), max(box_a, box_b)
                    row = lv[i]
                    ok = bool(np.any((row >= lo_b) & (row <= hi_b)))
                if ok:
                    fill = entry  # Limit-Order wird genau am Level ausgefuehrt
                    t = _manage(o, h, l, c, i, side, fill, start, ext, rng, p)
                    t.update(datum=dates[i], seite="Long" if side == 1 else "Short",
                             einstieg=fill, stop=start, impuls=rng)
                    trades.append(t)
                    i = t.pop("_exit_i") + 1
                    anchor = None
                    continue

            # Setup ungueltig, wenn der Stop-Bereich erreicht wird
            if beyond_stop and i > anchor:
                anchor = None
            else:
                # Impuls verlaengert sich (neues Hoch/Tief) -> Fib neu ziehen
                if (side == 1 and h[i] > ext) or (side == -1 and l[i] < ext):
                    ext, ext_i = (h[i], i) if side == 1 else (l[i], i)
            i += 1

    out = pd.DataFrame(trades)
    return out.sort_values("datum").reset_index(drop=True) if not out.empty else out


def _manage(o, h, l, c, i, side, entry, stop, ext, rng, p: Params) -> dict:
    risk = (entry - stop) * side
    be_lvl = ext + side * BE * rng
    tp1 = ext + side * TP1 * rng
    tp2 = ext + side * TP2 * rng
    open_frac, pnl, be_done, tp1_done, reason = 1.0, 0.0, False, False, "Zeit"
    last = min(i + p.max_hold, len(c) - 1)
    k = i
    for k in range(i, last + 1):
        lo_hit = (l[k] <= stop) if side == 1 else (h[k] >= stop)
        if lo_hit:
            px = (min(stop, o[k]) if side == 1 else max(stop, o[k])) if k > i else stop
            pnl += open_frac * (px - entry) * side
            open_frac = 0
            reason = "Break Even" if be_done else "Stop"
            if tp1_done:
                reason = "TP1 + " + reason
            break
        if k == i:
            continue  # in der Einstiegskerze nur Stop pruefen
        hi_px = h[k] if side == 1 else l[k]
        if (hi_px - be_lvl) * side >= 0 and not be_done:
            stop, be_done = entry, True
        if (hi_px - tp1) * side >= 0 and not tp1_done:
            pnl += 0.5 * (tp1 - entry) * side
            open_frac, tp1_done = 0.5, True
        if (hi_px - tp2) * side >= 0:
            pnl += open_frac * (tp2 - entry) * side
            open_frac, reason = 0, "TP2"
            break
    if open_frac > 0:
        pnl += open_frac * (c[k] - entry) * side
        reason = ("TP1 + " if tp1_done else "") + "Zeit"
    pnl -= p.cost
    return {"ausstieg_datum": None, "grund": reason, "R": pnl / risk, "pips": pnl * 1e4,
            "risiko_pips": risk * 1e4, "_exit_i": k}


def stats(t: pd.DataFrame) -> dict:
    if t.empty:
        return {"Trades": 0}
    r = t.R
    wins, losses = r[r > 0], r[r <= 0]
    pf = wins.sum() / -losses.sum() if losses.sum() < 0 else np.inf
    eq = r.cumsum()
    return {"Trades": len(t), "Trefferquote": f"{(r > 0).mean():.0%}",
            "Erwartung (R)": round(r.mean(), 2), "Summe (R)": round(r.sum(), 1),
            "Profit-Faktor": round(pf, 2), "Max DD (R)": round((eq - eq.cummax()).min(), 1)}
