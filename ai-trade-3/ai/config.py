from dataclasses import dataclass
import os
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
APPDATA = Path(os.getenv("APPDATA", Path.home() / "AppData" / "Roaming"))
MT5_COMMON_FILES = (
    APPDATA
    / "MetaQuotes"
    / "Terminal"
    / "Common"
    / "Files"
)


@dataclass(frozen=True)
class Settings:
    symbol: str = "XAUUSD"
    timeframe: int = 5
    bars: int = 500
    mt5_path: str = r"C:\Program Files\MetaTrader 5 FOREX.com US\terminal64.exe"
    mt5_timeout_ms: int = 10000
    signal_file: Path = MT5_COMMON_FILES / "signal.txt"
    mirror_signal_file: Path = PROJECT_ROOT / "bridge" / "signal.txt"
    cooldown_ticks: int = 6
    poll_seconds: float = 10.0
    ema_fast_period: int = 20
    ema_slow_period: int = 50
    min_trade_bars: int = 60
    confirmation_bars: int = 5
    min_ema_gap_pct: float = 0.001
    use_closed_bars: bool = True
    rsi_period: int = 14
    min_signal_score: int = 4
    min_momentum_pct: float = 0.0008
    buy_rsi_min: float = 54.0
    buy_rsi_max: float = 69.0
    sell_rsi_min: float = 31.0
    sell_rsi_max: float = 46.0


def _path_from_env(name: str, default: Path) -> Path:
    value = os.getenv(name)
    if value is None or value.strip() == "":
        return default
    return Path(value).expanduser()


def _optional_path_from_env(name: str, default: Path | None) -> Path | None:
    value = os.getenv(name)
    if value is None:
        return default
    if value.strip().lower() in {"", "none", "false", "0"}:
        return None
    return Path(value).expanduser()


def _bool_from_env(name: str, default: bool) -> bool:
    value = os.getenv(name)
    if value is None:
        return default
    return value.strip().lower() not in {"0", "false", "no", "off"}


def load_settings() -> Settings:
    """Load runtime settings from environment variables."""
    return Settings(
        symbol=os.getenv("TRADE_SYMBOL", Settings.symbol),
        timeframe=int(os.getenv("TRADE_TIMEFRAME", str(Settings.timeframe))),
        bars=int(os.getenv("TRADE_BARS", str(Settings.bars))),
        mt5_path=os.getenv("MT5_TERMINAL_PATH", Settings.mt5_path),
        mt5_timeout_ms=int(os.getenv("MT5_TIMEOUT_MS", str(Settings.mt5_timeout_ms))),
        signal_file=_path_from_env("SIGNAL_FILE", Settings.signal_file),
        mirror_signal_file=_optional_path_from_env(
            "MIRROR_SIGNAL_FILE",
            Settings.mirror_signal_file,
        ),
        cooldown_ticks=int(os.getenv("COOLDOWN_TICKS", str(Settings.cooldown_ticks))),
        poll_seconds=float(os.getenv("POLL_SECONDS", str(Settings.poll_seconds))),
        ema_fast_period=int(os.getenv("EMA_FAST_PERIOD", str(Settings.ema_fast_period))),
        ema_slow_period=int(os.getenv("EMA_SLOW_PERIOD", str(Settings.ema_slow_period))),
        min_trade_bars=int(os.getenv("MIN_TRADE_BARS", str(Settings.min_trade_bars))),
        confirmation_bars=int(
            os.getenv("CONFIRMATION_BARS", str(Settings.confirmation_bars))
        ),
        min_ema_gap_pct=float(
            os.getenv("MIN_EMA_GAP_PCT", str(Settings.min_ema_gap_pct))
        ),
        use_closed_bars=_bool_from_env("USE_CLOSED_BARS", Settings.use_closed_bars),
        rsi_period=int(os.getenv("RSI_PERIOD", str(Settings.rsi_period))),
        min_signal_score=int(
            os.getenv("MIN_SIGNAL_SCORE", str(Settings.min_signal_score))
        ),
        min_momentum_pct=float(
            os.getenv("MIN_MOMENTUM_PCT", str(Settings.min_momentum_pct))
        ),
        buy_rsi_min=float(os.getenv("BUY_RSI_MIN", str(Settings.buy_rsi_min))),
        buy_rsi_max=float(os.getenv("BUY_RSI_MAX", str(Settings.buy_rsi_max))),
        sell_rsi_min=float(os.getenv("SELL_RSI_MIN", str(Settings.sell_rsi_min))),
        sell_rsi_max=float(os.getenv("SELL_RSI_MAX", str(Settings.sell_rsi_max))),
    )
