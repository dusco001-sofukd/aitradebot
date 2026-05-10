import os
import unittest
from unittest.mock import patch

from ai.config import Settings, load_settings


class ConfigTests(unittest.TestCase):
    def test_blank_signal_file_uses_default(self):
        with patch.dict(os.environ, {"SIGNAL_FILE": ""}, clear=False):
            settings = load_settings()

        self.assertEqual(settings.signal_file, Settings.signal_file)

    def test_blank_mirror_signal_file_disables_mirror(self):
        with patch.dict(os.environ, {"MIRROR_SIGNAL_FILE": ""}, clear=False):
            settings = load_settings()

        self.assertIsNone(settings.mirror_signal_file)

    def test_strategy_criteria_can_be_loaded_from_environment(self):
        overrides = {
            "EMA_FAST_PERIOD": "10",
            "EMA_SLOW_PERIOD": "30",
            "MIN_TRADE_BARS": "90",
            "CONFIRMATION_BARS": "4",
            "MIN_EMA_GAP_PCT": "0.001",
            "USE_CLOSED_BARS": "false",
            "RSI_PERIOD": "10",
            "MIN_SIGNAL_SCORE": "4",
            "MIN_MOMENTUM_PCT": "0.002",
            "BUY_RSI_MIN": "50",
            "BUY_RSI_MAX": "70",
            "SELL_RSI_MIN": "30",
            "SELL_RSI_MAX": "45",
        }
        with patch.dict(os.environ, overrides, clear=False):
            settings = load_settings()

        self.assertEqual(settings.ema_fast_period, 10)
        self.assertEqual(settings.ema_slow_period, 30)
        self.assertEqual(settings.min_trade_bars, 90)
        self.assertEqual(settings.confirmation_bars, 4)
        self.assertEqual(settings.min_ema_gap_pct, 0.001)
        self.assertFalse(settings.use_closed_bars)
        self.assertEqual(settings.rsi_period, 10)
        self.assertEqual(settings.min_signal_score, 4)
        self.assertEqual(settings.min_momentum_pct, 0.002)
        self.assertEqual(settings.buy_rsi_min, 50)
        self.assertEqual(settings.buy_rsi_max, 70)
        self.assertEqual(settings.sell_rsi_min, 30)
        self.assertEqual(settings.sell_rsi_max, 45)


if __name__ == "__main__":
    unittest.main()
