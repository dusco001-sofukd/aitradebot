import argparse
import logging
import sys
from pathlib import Path

if __package__ in {None, ""}:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from ai.app import run_loop, run_once
    from ai.config import load_settings
else:
    from .app import run_loop, run_once
    from .config import load_settings


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Fetch MT5 rates, evaluate the strategy, and write signal.txt."
    )
    parser.add_argument(
        "--once",
        action="store_true",
        help="Run one evaluation and exit instead of polling forever.",
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Enable debug logging.",
    )
    return parser


def main() -> int:
    args = build_parser().parse_args()
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )

    settings = load_settings()
    if args.once:
        signal = run_once(settings)
        print(f"signal={int(signal)} file={settings.signal_file}")
    else:
        logging.info("Writing MT5 signal file to %s", settings.signal_file)
        if settings.mirror_signal_file is not None:
            logging.info("Mirroring signal file to %s", settings.mirror_signal_file)
        run_loop(settings)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
