from dataclasses import dataclass
from typing import Any

import pandas as pd

from .config import Settings


@dataclass(frozen=True)
class MarketDataResult:
    rates: pd.DataFrame
    error: str | None = None

    @property
    def ok(self) -> bool:
        return self.error is None


def _load_default_mt5_client() -> Any:
    import MetaTrader5 as mt5

    return mt5


class MT5MarketData:
    def __init__(self, settings: Settings, mt5_client: Any | None = None):
        self.settings = settings
        self.mt5 = mt5_client

    def fetch_rates(self) -> MarketDataResult:
        if self.mt5 is None:
            try:
                self.mt5 = _load_default_mt5_client()
            except ImportError as exc:
                return MarketDataResult(
                    rates=pd.DataFrame(),
                    error=f"MT5 import failed: {exc}",
                )

        if not self.mt5.initialize(
            path=self.settings.mt5_path,
            timeout=self.settings.mt5_timeout_ms,
        ):
            return MarketDataResult(
                rates=pd.DataFrame(),
                error=f"MT5 init failed: {self.mt5.last_error()}",
            )

        try:
            rates = self.mt5.copy_rates_from_pos(
                self.settings.symbol,
                self.settings.timeframe,
                0,
                self.settings.bars,
            )
        finally:
            self.mt5.shutdown()

        if rates is None:
            return MarketDataResult(
                rates=pd.DataFrame(),
                error=f"No rates returned from MT5: {self.mt5.last_error()}",
            )

        if len(rates) == 0:
            return MarketDataResult(
                rates=pd.DataFrame(),
                error=f"No rates for symbol {self.settings.symbol}",
            )

        return MarketDataResult(rates=pd.DataFrame(rates))
