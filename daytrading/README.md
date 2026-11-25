# ORB-Backtest (ES / MES)

Opening Range Breakout auf 5-Minuten-Daten mit 15-Minuten-Range.
Die genauen Regeln stehen oben in `backtest_orb.py`.

## Daten besorgen (TradingView)
1. Chart `ES1!` oder `MES1!`, Zeiteinheit **5 Minuten**, nur reguläre Handelszeit (RTH).
2. So weit zurückscrollen wie möglich (mehr Daten = aussagekräftiger).
3. Menü → „Chartdaten exportieren“ → Zeitformat **UNIX-Zeitstempel**.
4. Datei hier als z. B. `es_5m.csv` ablegen.

Andere Quellen (NinjaTrader, Interactive Brokers, Databento …) gehen auch:
nötig sind die Spalten `time, open, high, low, close`.
Zeitstempel ohne Zeitzone: mit `--tz Europe/Berlin` angeben, falls nicht New Yorker Zeit.

## Starten
```bash
pip install pandas numpy matplotlib
python backtest_orb.py es_5m.csv                       # Standard: Stop andere Range-Seite, Ziel 2R
python backtest_orb.py es_5m.csv --stop mid --target 1.5
python backtest_orb.py es_5m.csv --cost 0.75           # höhere Kosten testen
python backtest_orb.py --demo                          # Funktionstest mit Zufallsdaten
```

Ausgabe: Vergleichstabelle aller Filter-Kombinationen (VWAP, RSI, Range-Breite),
Stabilitätscheck (1. vs. 2. Hälfte), `trades.csv` und `equity.png`.

## Bewerten
- Mindestens 100 Trades, besser 300+.
- Erwartung nach Kosten > 0 **in beiden Hälften**, Profit-Faktor > 1,3.
- Nicht so lange Parameter drehen, bis es passt (Overfitting).
