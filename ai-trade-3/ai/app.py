import logging
import time
from dataclasses import dataclass

from .bridge import SignalWriter
from .config import Settings, load_settings
from .market_data import MT5MarketData
from .strategy import EmaTrendStrategy, Signal, StrategyResult


logger = logging.getLogger(__name__)


@dataclass
class SignalService:
    market_data: MT5MarketData
    strategy: EmaTrendStrategy
    writer: SignalWriter
    last_signal: Signal | None = None
    cooldown: int = 0

    def evaluate_once(self) -> StrategyResult:
        result = self.market_data.fetch_rates()
        if not result.ok:
            logger.error(result.error)
            return StrategyResult(Signal.HOLD, 0.0, 0.0)

        strategy_result = self.strategy.evaluate(result.rates)
        logger.info(
            "EMA20=%s EMA50=%s RSI=%s score=%s signal=%s reason=%s",
            strategy_result.ema_20,
            strategy_result.ema_50,
            strategy_result.rsi,
            strategy_result.score,
            strategy_result.signal.name,
            strategy_result.reason,
        )
        return strategy_result

    def tick(self, cooldown_ticks: int) -> Signal:
        if self.cooldown > 0:
            logger.info("Cooling down. ticks_left=%s", self.cooldown)
            self.cooldown -= 1
            self.writer.write(Signal.HOLD)
            return Signal.HOLD

        result = self.evaluate_once()
        signal = result.signal

        if signal != Signal.HOLD and signal == self.last_signal:
            logger.info("Suppressing repeated signal during same setup: %s", int(signal))
            self.writer.write(Signal.HOLD)
            self.cooldown = cooldown_ticks
            return Signal.HOLD

        self.writer.write(signal)

        if signal != self.last_signal:
            logger.info("Wrote new signal: %s", int(signal))
            self.last_signal = signal
            self.cooldown = cooldown_ticks if signal != Signal.HOLD else 0
        else:
            logger.info("Refreshed unchanged signal: %s", int(signal))

        return signal


def build_service(settings: Settings | None = None) -> SignalService:
    resolved = settings or load_settings()
    return SignalService(
        market_data=MT5MarketData(resolved),
            strategy=EmaTrendStrategy(
            fast_period=resolved.ema_fast_period,
            slow_period=resolved.ema_slow_period,
            min_bars=resolved.min_trade_bars,
            confirmation_bars=resolved.confirmation_bars,
            min_ema_gap_pct=resolved.min_ema_gap_pct,
            use_closed_bars=resolved.use_closed_bars,
            rsi_period=resolved.rsi_period,
            min_signal_score=resolved.min_signal_score,
            min_momentum_pct=resolved.min_momentum_pct,
            buy_rsi_min=resolved.buy_rsi_min,
            buy_rsi_max=resolved.buy_rsi_max,
            sell_rsi_min=resolved.sell_rsi_min,
            sell_rsi_max=resolved.sell_rsi_max,
        ),
        writer=SignalWriter(resolved.signal_file, resolved.mirror_signal_file),
    )


def run_loop(settings: Settings | None = None) -> None:
    resolved = settings or load_settings()
    service = build_service(resolved)

    while True:
        service.tick(resolved.cooldown_ticks)
        time.sleep(resolved.poll_seconds)


def run_once(settings: Settings | None = None) -> Signal:
    resolved = settings or load_settings()
    service = build_service(resolved)
    return service.tick(resolved.cooldown_ticks)
