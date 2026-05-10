from .config import Settings, load_settings
from .market_data import MT5MarketData, MarketDataResult


class MT5Engine:
    """Thin MT5 access layer used by the signal service."""

    def __init__(self, settings: Settings | None = None):
        self.settings = settings or load_settings()
        self.market_data = MT5MarketData(self.settings)

    def get_rates(self) -> MarketDataResult:
        return self.market_data.fetch_rates()


def fetch_rates(settings: Settings | None = None) -> MarketDataResult:
    return MT5Engine(settings).get_rates()
