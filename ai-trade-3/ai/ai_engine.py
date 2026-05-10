import MetaTrader5 as mt5
import pandas as pd

try:
    from .strategy import EmaTrendStrategy
except ImportError:
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from ai.strategy import EmaTrendStrategy

SYMBOL = "XAUUSD"
TIMEFRAME = mt5.TIMEFRAME_M5
BARS = 500


def generate_features(df):
    return EmaTrendStrategy().add_features(df)


def generate_signal(df):
    result = EmaTrendStrategy().evaluate(df)

    print(f"EMA20: {result.ema_20}")
    print(f"EMA50: {result.ema_50}")
    print(f"REASON: {result.reason}")

    if result.signal.name == "BUY":
        print("BUY SIGNAL")
    elif result.signal.name == "SELL":
        print("SELL SIGNAL")

    return int(result.signal)


def get_signal():
    print("Initializing MT5...")

    if not mt5.initialize():
        print("MT5 init FAILED")
        return 0

    print("Fetching data...")

    rates = mt5.copy_rates_from_pos(SYMBOL, TIMEFRAME, 0, BARS)

    mt5.shutdown()

    if rates is None:
        print("Rates = None")
        return 0

    if len(rates) == 0:
        print("No rates received")
        return 0

    df = pd.DataFrame(rates)

    signal = generate_signal(df)

    print("FINAL SIGNAL:", signal)

    return signal
