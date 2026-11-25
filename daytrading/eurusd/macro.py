"""
Ebene 1 - WARUM: Makro-Modell fuer die EUR/USD-Richtung der naechsten 3 Monate.

Vorgehen wie im Video, aber ohne Blick in die Zukunft:
  - Monatliche Merkmale: Zinsdifferenzen, Inflationsdifferenz, Arbeitslosen-
    differenz, Momentum und Bewertung des Kurses.
  - Veroeffentlichungsverzoegerung beruecksichtigt (Daten erst nutzen, wenn
    sie real bekannt waren).
  - Walk-Forward: Jeden Monat wird das Modell NUR mit Daten trainiert, deren
    3-Monats-Ergebnis zu diesem Zeitpunkt schon feststand, und sagt dann die
    naechsten 3 Monate voraus.
"""
from __future__ import annotations

import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingRegressor
from sklearn.linear_model import LinearRegression, LogisticRegression, Ridge
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

HORIZON = 3  # Monate

# Verzoegerung in Monaten, bis ein Wert am Monatsende sicher bekannt ist
LAG = {"rates": 1, "cpi": 1, "unemp": 2}


def build_features(fx_daily: pd.Series, macro: pd.DataFrame) -> pd.DataFrame:
    fx = fx_daily.resample("MS").last()  # Schlusskurs des Monats, Index = Monatsanfang
    m = macro.reindex(fx.index)

    rates = pd.DataFrame({
        "zins3m_diff": m.us_3m - m.ez_3m,
        "zins10y_diff": m.us_10y - m.de_10y,
    }).shift(LAG["rates"])
    infl = (m.us_cpi.pct_change(12, fill_method=None) - m.ez_cpi.pct_change(12, fill_method=None)) * 100
    unemp = (m.us_unemp - m.ez_unemp).shift(LAG["unemp"])

    f = pd.DataFrame(index=fx.index)
    f["zins3m_diff"] = rates.zins3m_diff
    f["zins3m_diff_chg3"] = rates.zins3m_diff.diff(3)
    f["zins10y_diff"] = rates.zins10y_diff
    f["zins10y_diff_chg3"] = rates.zins10y_diff.diff(3)
    f["infl_diff"] = infl.shift(LAG["cpi"])
    f["infl_diff_chg3"] = f.infl_diff.diff(3)
    f["arbeitsl_diff_chg6"] = unemp.diff(6)
    lfx = np.log(fx)
    f["momentum_3m"] = lfx.diff(3)
    f["momentum_12m"] = lfx.diff(12)
    f["bewertung_5j"] = lfx - lfx.rolling(60, min_periods=36).mean()

    # Ziel: Log-Rendite der naechsten 3 Monate (nur zum Trainieren/Auswerten)
    f["ziel"] = lfx.shift(-HORIZON) - lfx
    f["rendite_1m"] = lfx.shift(-1) - lfx  # fuer die Monatsauswertung
    return f


FEATURES = ["zins3m_diff", "zins3m_diff_chg3", "zins10y_diff", "zins10y_diff_chg3",
            "infl_diff", "infl_diff_chg3", "arbeitsl_diff_chg6",
            "momentum_3m", "momentum_12m", "bewertung_5j"]


def models() -> dict:
    return {
        "Lineare Regression": lambda: make_pipeline(StandardScaler(), LinearRegression()),
        "Ridge": lambda: make_pipeline(StandardScaler(), Ridge(alpha=10.0)),
        "Logistisch": lambda: make_pipeline(StandardScaler(), LogisticRegression(C=0.1, max_iter=1000)),
        "Gradient Boosting": lambda: GradientBoostingRegressor(n_estimators=150, max_depth=2,
                                                               learning_rate=0.05, subsample=0.8,
                                                               random_state=0),
    }


def walk_forward(f: pd.DataFrame, make_model, min_train: int = 60) -> pd.Series:
    """Gibt fuer jeden Monat ein Signal (+1 Long / -1 Short / NaN) zurueck."""
    data = f.dropna(subset=FEATURES)
    signal = pd.Series(np.nan, index=f.index)
    dates = data.index
    for i, t in enumerate(dates):
        # Trainingsdaten: nur Monate, deren 3-Monats-Ziel bis t schon bekannt war
        train = data.loc[:t].iloc[:-HORIZON].dropna(subset=["ziel"])
        if len(train) < min_train:
            continue
        model = make_model()
        X, y = train[FEATURES].values, train["ziel"].values
        x_now = data.loc[[t], FEATURES].values
        if hasattr(model, "predict_proba") or "Logistic" in str(model):
            model.fit(X, (y > 0).astype(int))
            pred = model.predict_proba(x_now)[0, 1] - 0.5
        else:
            model.fit(X, y)
            pred = model.predict(x_now)[0]
        signal[t] = np.sign(pred)
    return signal


def evaluate(f: pd.DataFrame, signal: pd.Series) -> dict:
    """Haelt jeden Monat die Position des aktuellen Signals (monatlich angepasst)."""
    d = pd.DataFrame({"s": signal, "r": f.rendite_1m, "z": f.ziel}).dropna()
    pnl = d.s * d.r
    yrs = len(d) / 12
    return {
        "Monate": len(d),
        "Treffer 3M-Richtung": f"{(np.sign(d.z) == d.s).mean():.0%}",
        "Rendite p.a.": f"{pnl.sum() / yrs:.1%}",
        "Sharpe": round(pnl.mean() / pnl.std() * np.sqrt(12), 2),
        "Max DD": f"{(pnl.cumsum() - pnl.cumsum().cummax()).min():.1%}",
        "Anteil Long": f"{(d.s > 0).mean():.0%}",
    }
