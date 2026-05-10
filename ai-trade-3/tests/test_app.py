import unittest

import pandas as pd

from ai.app import SignalService
from ai.market_data import MarketDataResult
from ai.strategy import Signal, StrategyResult


class FakeMarketData:
    def fetch_rates(self):
        return MarketDataResult(pd.DataFrame({"close": [1]}))


class FakeStrategy:
    def __init__(self, signal: Signal):
        self.signal = signal

    def evaluate(self, rates):
        return StrategyResult(self.signal, 1.0, 1.0)


class RecordingWriter:
    def __init__(self):
        self.signals = []

    def write(self, signal: Signal) -> None:
        self.signals.append(signal)


class SignalServiceTests(unittest.TestCase):
    def test_tick_suppresses_repeated_same_direction_signal(self):
        writer = RecordingWriter()
        service = SignalService(
            market_data=FakeMarketData(),
            strategy=FakeStrategy(Signal.BUY),
            writer=writer,
            last_signal=Signal.BUY,
        )

        signal = service.tick(cooldown_ticks=3)

        self.assertEqual(signal, Signal.HOLD)
        self.assertEqual(writer.signals, [Signal.HOLD])
        self.assertEqual(service.cooldown, 3)

    def test_cooldown_writes_hold_to_avoid_duplicate_entries(self):
        writer = RecordingWriter()
        service = SignalService(
            market_data=FakeMarketData(),
            strategy=FakeStrategy(Signal.SELL),
            writer=writer,
            last_signal=Signal.SELL,
            cooldown=1,
        )

        signal = service.tick(cooldown_ticks=3)

        self.assertEqual(signal, Signal.HOLD)
        self.assertEqual(writer.signals, [Signal.HOLD])


if __name__ == "__main__":
    unittest.main()
