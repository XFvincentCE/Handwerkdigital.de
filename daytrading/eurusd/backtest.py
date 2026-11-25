"""
EUR/USD-Strategie aus dem Video: Makro (warum) + Saisonalitaet (wann) + Technik (wo).

Aufruf:
  python backtest.py                     # Daten von FRED/EZB (Tages-Schlusskurse)
  python backtest.py --ohlc eurusd.csv   # eigene OHLC-Tagesdaten (z.B. TradingView-Export)
  python backtest.py --refresh           # Daten neu herunterladen

Alle Signale werden "walk-forward" berechnet: An jedem Tag werden nur Daten
genutzt, die zu diesem Zeitpunkt wirklich bekannt waren.
"""
from __future__ import annotations

import argparse

import numpy as np
import pandas as pd

import data
import macro
import seasonality
import technical as tech


def daily_macro_bias(index: pd.DatetimeIndex, signal: pd.Series) -> pd.Series:
    """Monatssignal (berechnet am Monatsende) gilt fuer alle Tage des FOLGEMONATS."""
    s = signal.copy()
    s.index = s.index + pd.offsets.MonthBegin(1)
    return s.reindex(index.to_period("M").to_timestamp(), method=None).set_axis(index)


def daily_season_bias(index: pd.DatetimeIndex, sig: pd.DataFrame) -> pd.Series:
    key = pd.MultiIndex.from_arrays([index.year, index.month])
    m = sig.set_index(["jahr", "monat"]).signal
    return pd.Series(m.reindex(key).values, index=index)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ohlc", help="eigene OHLC-Tagesdaten als CSV")
    ap.add_argument("--refresh", action="store_true")
    ap.add_argument("--model", default="Lineare Regression", choices=list(macro.models()))
    ap.add_argument("--trades-out", default="trades_eurusd.csv")
    ap.add_argument("--plot", default="equity_eurusd.png")
    a = ap.parse_args()

    df = data.load_ohlc_csv(a.ohlc) if a.ohlc else data.eurusd_daily(a.refresh)
    df = df.loc["1999":]
    fx = df.close
    print(f"EUR/USD: {df.index[0]:%Y-%m-%d} bis {df.index[-1]:%Y-%m-%d} "
          f"({'eigene OHLC-Daten' if a.ohlc else 'FRED, nur Schlusskurse'})\n")

    # ---------------- Ebene 1: Makro ----------------
    f = macro.build_features(fx, data.macro_monthly(a.refresh))
    print("=== 1. MAKRO (warum) - Walk-Forward, Position monatlich angepasst ===")
    rows, signals = [], {}
    for name, mk in macro.models().items():
        s = macro.walk_forward(f, mk)
        signals[name] = s
        rows.append({"Modell": name, **macro.evaluate(f, s)})
    first = signals[a.model].first_valid_index()
    bh = f.rendite_1m.loc[first:].dropna()
    rows.append({"Modell": "Immer Long", "Monate": len(bh), "Rendite p.a.": f"{bh.mean() * 12:.1%}",
                 "Sharpe": round(bh.mean() / bh.std() * np.sqrt(12), 2)})
    print(pd.DataFrame(rows).set_index("Modell").fillna("").to_string())
    print(f"-> Fuer die Kombination wird '{a.model}' verwendet (vorab festgelegt, nicht das beste).")

    # ---------------- Ebene 2: Saisonalitaet ----------------
    mr = seasonality.monthly_returns(fx)
    print("\n=== 2. SAISONALITAET (wann) ===")
    print("Rueckblick ueber den ganzen Zeitraum (so wie im Video):")
    print(seasonality.full_sample_table(mr[mr.jahr < df.index[-1].year]).to_string())
    sig = seasonality.walk_forward_signals(mr)
    print("Walk-Forward (nur Vorjahre bekannt):", seasonality.evaluate(mr, sig))
    print("Zufallsdaten: Ø Monate, die die Regeln trotzdem erfuellen:",
          seasonality.random_false_positives(mr))

    # ---------------- Ebene 3: Technik + Kombination ----------------
    levels = tech.all_levels(df)
    mb = daily_macro_bias(df.index, signals[a.model]).fillna(0)
    sb = daily_season_bias(df.index, sig).fillna(0)
    both = pd.Series(2, index=df.index)

    # Volles Modell: Makro gibt Richtung, Saison bestaetigt dieselbe Richtung
    full = mb.where(sb == mb, 0)
    # Gelockert: Makro gibt Richtung, Saison darf nicht dagegen sprechen
    loose = mb.where(sb != -mb, 0)

    variants = {
        "Technik allein (ohne Konfluenz)": (both, False),
        "Technik + Konfluenz": (both, True),
        "Technik + Makro": (mb, True),
        "Technik + Makro + Saison nicht dagegen": (loose, True),
        "VOLLES MODELL (Makro + Saison + Technik)": (full, True),
    }
    print("\n=== 3. KOMBINATION mit Fibonacci-Einstieg (ab Start des Makro-Modells) ===")
    start = mb.ne(0).idxmax()
    rows, results = [], {}
    for name, (bias, conf) in variants.items():
        p = tech.Params(confluence=conf)
        t = tech.simulate(df, levels, bias.astype(int), p)
        t = t[t.datum >= start] if not t.empty else t
        results[name] = t
        rows.append({"Variante": name, **tech.stats(t)})
    print(pd.DataFrame(rows).set_index("Variante").fillna("").to_string())

    print("\nStabilitaet: Erwartung (R) je Zeitraum")
    cut = [pd.Timestamp("2012-01-01"), pd.Timestamp("2019-01-01")]
    rows = []
    for name, t in results.items():
        if t.empty:
            continue
        parts = [t[t.datum < cut[0]], t[(t.datum >= cut[0]) & (t.datum < cut[1])], t[t.datum >= cut[1]]]
        rows.append({"Variante": name, **{lab: f"{x.R.mean():+.2f} (n={len(x)})" if len(x) else "-"
                                         for lab, x in zip(["bis 2011", "2012-2018", "ab 2019"], parts)}})
    print(pd.DataFrame(rows).set_index("Variante").to_string())

    t_full = results["Technik + Makro"]
    if not t_full.empty:
        print("\nAusstiegsgruende (Technik + Makro):")
        print(t_full.grund.value_counts().to_string())
        t_full.to_csv(a.trades_out, index=False)

    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(figsize=(10, 5))
        for name, t in results.items():
            if not t.empty:
                ax.step(t.datum, t.R.cumsum(), where="post", label=f"{name} ({len(t)})", lw=1.3)
        ax.axhline(0, color="grey", lw=0.8)
        ax.set_ylabel("Kumuliert (R)")
        ax.set_title("EUR/USD - Fibonacci-Einstieg mit Makro-/Saison-Filtern (walk-forward)")
        ax.legend(fontsize=8)
        fig.tight_layout()
        fig.savefig(a.plot, dpi=110)
        print(f"\nGrafik: {a.plot}   Trades: {a.trades_out}")
    except ImportError:
        pass


if __name__ == "__main__":
    main()
