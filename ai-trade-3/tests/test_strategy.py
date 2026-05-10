import unittest

import pandas as pd

from ai.strategy import EmaTrendStrategy, Signal


class EmaTrendStrategyTests(unittest.TestCase):
    def test_buy_signal_when_buy_criteria_are_met(self):
        closes = [100.0]
        for index in range(120):
            closes.append(closes[-1] + ([2.0, -1.0][index % 2]))
        rates = pd.DataFrame({"close": closes})

        result = EmaTrendStrategy().evaluate(rates)

        self.assertEqual(result.signal, Signal.BUY)
        self.assertGreater(result.ema_20, result.ema_50)
        self.assertEqual(result.reason, "buy_criteria_met")

    def test_sell_signal_when_sell_criteria_are_met(self):
        closes = [200.0]
        for index in range(120):
            closes.append(closes[-1] + ([-2.0, 1.0][index % 2]))
        rates = pd.DataFrame({"close": closes})

        result = EmaTrendStrategy().evaluate(rates)

        self.assertEqual(result.signal, Signal.SELL)
        self.assertLess(result.ema_20, result.ema_50)
        self.assertEqual(result.reason, "sell_criteria_met")

    def test_hold_signal_for_empty_rates(self):
        rates = pd.DataFrame()

        result = EmaTrendStrategy().evaluate(rates)

        self.assertEqual(result.signal, Signal.HOLD)

    def test_hold_signal_until_enough_closed_bars_exist(self):
        rates = pd.DataFrame({"close": list(range(1, 50))})

        result = EmaTrendStrategy().evaluate(rates)

        self.assertEqual(result.signal, Signal.HOLD)
        self.assertEqual(result.reason, "not_enough_closed_bars")

    def test_hold_signal_when_ema_gap_is_too_small(self):
        rates = pd.DataFrame({"close": [100.0] * 100})

        result = EmaTrendStrategy().evaluate(rates)

        self.assertEqual(result.signal, Signal.HOLD)
        self.assertEqual(result.reason, "ema_gap_too_small")

    def test_hold_signal_when_alignment_is_not_confirmed(self):
        rates = pd.DataFrame(
            {"close": [100] * 70 + [200, 1, 200, 1, 200, 1, 200]}
        )

        result = EmaTrendStrategy(confirmation_bars=5, min_ema_gap_pct=0).evaluate(rates)

        self.assertEqual(result.signal, Signal.HOLD)
        self.assertEqual(result.reason, "ema_alignment_not_confirmed")

    def test_hold_signal_when_rsi_is_too_hot_for_buy(self):
        rates = pd.DataFrame({"close": list(range(1, 101))})

        result = EmaTrendStrategy(buy_rsi_max=60, min_signal_score=5).evaluate(rates)

        self.assertEqual(result.signal, Signal.HOLD)
        self.assertEqual(result.reason, "buy_rsi_out_of_range")


if __name__ == "__main__":
    unittest.main()
