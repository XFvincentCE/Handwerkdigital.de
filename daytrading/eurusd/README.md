# EUR/USD: Makro + Saisonalität + Fibonacci (Strategie aus dem Video)

Drei Ebenen, alle **walk-forward** getestet (an jedem Tag nur Daten, die damals bekannt waren):

| Ebene | Datei | Umsetzung |
|---|---|---|
| Warum (Makro) | `macro.py` | Zins-, Inflations- und Arbeitslosendifferenz USA/Eurozone, Momentum, Bewertung → Richtung der nächsten 3 Monate. Modelle: lineare Regression, Ridge, logistisch, Gradient Boosting. Monatlich neu trainiert. |
| Wann (Saison) | `seasonality.py` | Kalendermonate mit Trefferquote ≥ 65 %, Sharpe ≥ 1, nicht nachlassend – nur aus Vorjahren berechnet. Plus Zufallstest. |
| Wo (Technik) | `technical.py` | Einstieg am 0,618-Retracement, Stop am 1,0-Level, Break Even bei −0,27, 50 % bei −0,62, Rest bei −1. Konfluenz: VAH/VAL/POC (Vorjahr/-quartal/-monat) oder Jahres-/Quartals-/Monats-/Wochen-Eröffnung im Bereich 0,5–0,786. |

## Starten
```bash
pip install pandas numpy scikit-learn matplotlib
python backtest.py                       # Daten von FRED + EZB (kostenlos, kein Key)
python backtest.py --ohlc eurusd_1D.csv  # besser: echte OHLC-Tagesdaten (TradingView-Export)
```

## Wichtige Annahmen
- Ohne eigene CSV gibt es nur Tages-Schlusskurse (FRED). Hoch/Tief werden dann als
  Spanne zwischen zwei Schlusskursen angenähert; das unterschätzt die echte Tagesspanne.
- Forex hat kein zentrales Volumen. Ohne Volumenspalte ist das „Volumenprofil“ ein
  Zeit-am-Preis-Profil.
- Swing-Definition (Pivot k=5 Tage, Impuls ≥ 3 ATR) und Konfluenz-Bereich sind eigene
  Festlegungen – das Video lässt das offen.
- Kosten: 1,5 Pips pro Trade. Übernachtkosten (Swap) sind nicht enthalten.
