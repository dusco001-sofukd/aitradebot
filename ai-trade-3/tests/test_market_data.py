import unittest
from unittest.mock import patch

from ai.config import Settings
from ai.market_data import MT5MarketData


class FakeMT5Client:
    def __init__(self, initialize_result=True, rates=None, last_error=(0, "ok")):
        self.initialize_result = initialize_result
        self.rates = rates
        self.last_error_result = last_error
        self.initialize_calls = []
        self.copy_rates_calls = []
        self.shutdown_calls = 0

    def initialize(self, path, timeout):
        self.initialize_calls.append({"path": path, "timeout": timeout})
        return self.initialize_result

    def copy_rates_from_pos(self, symbol, timeframe, start_pos, count):
        self.copy_rates_calls.append(
            {
                "symbol": symbol,
                "timeframe": timeframe,
                "start_pos": start_pos,
                "count": count,
            }
        )
        return self.rates

    def shutdown(self):
        self.shutdown_calls += 1

    def last_error(self):
        return self.last_error_result


class MT5MarketDataTests(unittest.TestCase):
    def test_fetch_rates_returns_error_when_mt5_package_is_unavailable(self):
        with patch(
            "ai.market_data._load_default_mt5_client",
            side_effect=ImportError("No module named 'MetaTrader5'"),
        ):
            result = MT5MarketData(Settings()).fetch_rates()

        self.assertFalse(result.ok)
        self.assertTrue(result.rates.empty)
        self.assertIn("MT5 import failed", result.error)

    def test_fetch_rates_returns_error_when_mt5_initialize_fails(self):
        client = FakeMT5Client(
            initialize_result=False,
            last_error=(100, "terminal unavailable"),
        )
        settings = Settings(mt5_path="terminal.exe", mt5_timeout_ms=2500)

        result = MT5MarketData(settings, mt5_client=client).fetch_rates()

        self.assertFalse(result.ok)
        self.assertTrue(result.rates.empty)
        self.assertIn("MT5 init failed", result.error)
        self.assertEqual(
            client.initialize_calls,
            [{"path": "terminal.exe", "timeout": 2500}],
        )
        self.assertEqual(client.copy_rates_calls, [])
        self.assertEqual(client.shutdown_calls, 0)

    def test_fetch_rates_shuts_down_and_returns_error_when_rates_are_none(self):
        client = FakeMT5Client(rates=None, last_error=(200, "no history"))

        result = MT5MarketData(Settings(), mt5_client=client).fetch_rates()

        self.assertFalse(result.ok)
        self.assertTrue(result.rates.empty)
        self.assertIn("No rates returned from MT5", result.error)
        self.assertEqual(client.shutdown_calls, 1)

    def test_fetch_rates_returns_error_when_rates_are_empty(self):
        client = FakeMT5Client(rates=[])

        result = MT5MarketData(Settings(), mt5_client=client).fetch_rates()

        self.assertFalse(result.ok)
        self.assertTrue(result.rates.empty)
        self.assertIn("No rates for symbol", result.error)
        self.assertEqual(client.shutdown_calls, 1)

    def test_fetch_rates_returns_dataframe_for_successful_mt5_response(self):
        rates = [
            {"time": 1, "open": 10.0, "high": 11.0, "low": 9.0, "close": 10.5},
            {"time": 2, "open": 10.5, "high": 12.0, "low": 10.0, "close": 11.5},
        ]
        client = FakeMT5Client(rates=rates)
        settings = Settings(symbol="EURUSD", timeframe=5, bars=2)

        result = MT5MarketData(settings, mt5_client=client).fetch_rates()

        self.assertTrue(result.ok)
        self.assertIsNone(result.error)
        self.assertEqual(result.rates["close"].tolist(), [10.5, 11.5])
        self.assertEqual(
            client.copy_rates_calls,
            [
                {
                    "symbol": "EURUSD",
                    "timeframe": 5,
                    "start_pos": 0,
                    "count": 2,
                }
            ],
        )
        self.assertEqual(client.shutdown_calls, 1)


if __name__ == "__main__":
    unittest.main()
