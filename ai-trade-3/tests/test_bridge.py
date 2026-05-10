import tempfile
import unittest
from pathlib import Path

from ai.bridge import SignalWriteError, SignalWriter
from ai.strategy import Signal


class SignalWriterTests(unittest.TestCase):
    def test_write_creates_parent_directory_and_signal_file(self):
        workspace_temp = Path.cwd() / "data" / "test-temp"
        workspace_temp.mkdir(parents=True, exist_ok=True)

        with tempfile.TemporaryDirectory(dir=workspace_temp) as temp_dir:
            signal_file = Path(temp_dir) / "bridge" / "signal.txt"

            SignalWriter(signal_file).write(Signal.SELL)

            self.assertEqual(signal_file.read_bytes(), b"-1\r\n")

    def test_write_replaces_existing_signal_file(self):
        workspace_temp = Path.cwd() / "data" / "test-temp"
        workspace_temp.mkdir(parents=True, exist_ok=True)

        with tempfile.TemporaryDirectory(dir=workspace_temp) as temp_dir:
            signal_file = Path(temp_dir) / "bridge" / "signal.txt"
            signal_file.parent.mkdir(parents=True, exist_ok=True)
            signal_file.write_text("stale", encoding="ascii")

            SignalWriter(signal_file).write(Signal.BUY)

            self.assertEqual(signal_file.read_bytes(), b"1\r\n")

    def test_write_error_includes_target_path(self):
        signal_file = Path("\0") / "signal.txt"

        with self.assertRaises(SignalWriteError) as context:
            SignalWriter(signal_file).write(Signal.HOLD)

        self.assertIn("Failed to write signal file", str(context.exception))


if __name__ == "__main__":
    unittest.main()
