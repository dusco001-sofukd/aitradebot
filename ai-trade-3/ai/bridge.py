from pathlib import Path

from .strategy import Signal


class SignalWriteError(RuntimeError):
    """Raised when the signal file cannot be updated."""


class SignalWriter:
    def __init__(self, signal_file: Path, mirror_signal_file: Path | None = None):
        self.signal_file = signal_file
        self.mirror_signal_file = mirror_signal_file

    def write(self, signal: Signal) -> None:
        self._write_file(self.signal_file, signal)

        if self.mirror_signal_file is not None:
            self._write_file(self.mirror_signal_file, signal)

    def _write_file(self, signal_file: Path, signal: Signal) -> None:
        target = signal_file.expanduser()
        temp_file = target.with_name(f"{target.name}.tmp")

        try:
            try:
                target.parent.mkdir(parents=True, exist_ok=True)
            except FileExistsError:
                pass
            payload = f"{int(signal)}\r\n".encode("ascii")
            temp_file.write_bytes(payload)
            try:
                temp_file.replace(target)
            except PermissionError:
                target.write_bytes(payload)
                try:
                    temp_file.unlink()
                except OSError:
                    pass
        except (OSError, ValueError) as exc:
            raise SignalWriteError(f"Failed to write signal file {target}: {exc}") from exc
