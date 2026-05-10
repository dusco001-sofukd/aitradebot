import os
import time
import unittest

from ai.bridge import SignalWriter
from ai.config import load_settings
from ai.market_data import MT5MarketData
from ai.strategy import Signal


RUN_MT5_TESTS = os.getenv("RUN_MT5_TESTS") == "1"
MT5_SIGNAL_STEP_SECONDS = float(os.getenv("MT5_SIGNAL_STEP_SECONDS", "1.5"))


@unittest.skipUnless(RUN_MT5_TESTS, "set RUN_MT5_TESTS=1 or run test.py --mt5")
class MT5IntegrationTests(unittest.TestCase):
    def test_real_mt5_fetches_rates(self):
        settings = load_settings()

        result = MT5MarketData(settings).fetch_rates()

        self.assertTrue(result.ok, result.error)
        self.assertFalse(result.rates.empty)
        self.assertIn("close", result.rates.columns)

    def test_real_signal_file_cycles_for_mt5_common_files(self):
        settings = load_settings()
        writer = SignalWriter(settings.signal_file, settings.mirror_signal_file)
        signal_steps = [Signal.BUY, Signal.HOLD, Signal.SELL, Signal.HOLD]

        for signal in signal_steps:
            with self.subTest(signal=signal.name):
                writer.write(signal)
                expected = f"{int(signal)}\r\n".encode("ascii")

                print(
                    f"MT5_SIGNAL_STEP signal={int(signal)} "
                    f"file={settings.signal_file}",
                    flush=True,
                )
                self.assertEqual(settings.signal_file.read_bytes(), expected)
                if settings.mirror_signal_file is not None:
                    self.assertEqual(settings.mirror_signal_file.read_bytes(), expected)

                time.sleep(MT5_SIGNAL_STEP_SECONDS)


if __name__ == "__main__":
    unittest.main()
