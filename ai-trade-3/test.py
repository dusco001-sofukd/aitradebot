import argparse
import os
import sys
import unittest


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Run project tests.")
    parser.add_argument(
        "--mt5",
        action="store_true",
        help="Include tests that connect to a real MetaTrader 5 terminal.",
    )
    return parser


def main() -> int:
    args = build_parser().parse_args()
    if args.mt5:
        os.environ["RUN_MT5_TESTS"] = "1"

    suite = unittest.defaultTestLoader.discover("tests")
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    return 0 if result.wasSuccessful() else 1


if __name__ == "__main__":
    raise SystemExit(main())
