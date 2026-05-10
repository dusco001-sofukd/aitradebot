import argparse
import time

from .bridge import SignalWriter
from .config import load_settings
from .strategy import Signal


SIGNALS = {
    "-1": Signal.SELL,
    "0": Signal.HOLD,
    "1": Signal.BUY,
}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Cycle MT5 signal.txt values for visual EA bridge testing."
    )
    parser.add_argument(
        "--sequence",
        default="1,0,-1,0",
        help="Comma-separated signal sequence using -1, 0, and 1.",
    )
    parser.add_argument(
        "--seconds",
        type=float,
        default=5.0,
        help="Seconds to hold each signal value.",
    )
    parser.add_argument(
        "--repeat",
        type=int,
        default=3,
        help="Number of times to repeat the sequence.",
    )
    return parser


def parse_sequence(raw_sequence: str) -> list[Signal]:
    sequence: list[Signal] = []
    for raw_value in raw_sequence.split(","):
        value = raw_value.strip()
        if value not in SIGNALS:
            raise ValueError(f"invalid signal {value!r}; expected -1, 0, or 1")
        sequence.append(SIGNALS[value])

    if not sequence:
        raise ValueError("sequence must include at least one signal")

    return sequence


def main() -> int:
    args = build_parser().parse_args()
    settings = load_settings()
    writer = SignalWriter(settings.signal_file, settings.mirror_signal_file)
    sequence = parse_sequence(args.sequence)

    print(f"Writing MT5 signal file: {settings.signal_file}", flush=True)
    if settings.mirror_signal_file is not None:
        print(f"Mirroring signal file: {settings.mirror_signal_file}", flush=True)

    for cycle in range(1, args.repeat + 1):
        for signal in sequence:
            writer.write(signal)
            print(
                f"MT5_SIGNAL_CYCLE repeat={cycle} signal={int(signal)}",
                flush=True,
            )
            time.sleep(args.seconds)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
