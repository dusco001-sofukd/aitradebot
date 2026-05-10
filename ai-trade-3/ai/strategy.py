from dataclasses import dataclass
from enum import IntEnum

import pandas as pd


class Signal(IntEnum):
    SELL = -1
    HOLD = 0
    BUY = 1


@dataclass(frozen=True)
class StrategyResult:
    signal: Signal
    ema_20: float
    ema_50: float
    reason: str = ""
    score: int = 0
    rsi: float = 50.0


@dataclass(frozen=True)
class EmaTrendStrategy:
    fast_period: int = 20
    slow_period: int = 50
    min_bars: int = 60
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

    def add_features(self, rates: pd.DataFrame) -> pd.DataFrame:
        data = rates.copy()
        data["close"] = pd.to_numeric(data["close"], errors="coerce")
        data = data.dropna(subset=["close"])
        data["ema_20"] = data["close"].ewm(span=self.fast_period).mean()
        data["ema_50"] = data["close"].ewm(span=self.slow_period).mean()
        delta = data["close"].diff()
        gain = delta.clip(lower=0.0)
        loss = -delta.clip(upper=0.0)
        avg_gain = gain.ewm(alpha=1 / self.rsi_period, adjust=False).mean()
        avg_loss = loss.ewm(alpha=1 / self.rsi_period, adjust=False).mean()
        relative_strength = avg_gain / avg_loss.replace(0.0, pd.NA)
        data["rsi"] = 100.0 - (100.0 / (1.0 + relative_strength))
        data.loc[avg_loss == 0.0, "rsi"] = 100.0
        data.loc[avg_gain == 0.0, "rsi"] = 0.0
        data.loc[(avg_gain == 0.0) & (avg_loss == 0.0), "rsi"] = 50.0
        data["momentum"] = data["close"].diff(self.confirmation_bars)
        return data

    def evaluate(self, rates: pd.DataFrame) -> StrategyResult:
        if rates.empty:
            return StrategyResult(Signal.HOLD, 0.0, 0.0, "no_rates")

        if "close" not in rates.columns:
            return StrategyResult(Signal.HOLD, 0.0, 0.0, "missing_close")

        usable_rates = rates.iloc[:-1] if self.use_closed_bars and len(rates) > 1 else rates
        required_bars = max(
            self.min_bars,
            self.slow_period,
            self.confirmation_bars,
            self.rsi_period + self.confirmation_bars,
        )
        if len(usable_rates) < required_bars:
            return StrategyResult(Signal.HOLD, 0.0, 0.0, "not_enough_closed_bars")

        featured = self.add_features(usable_rates)
        if len(featured) < required_bars:
            return StrategyResult(Signal.HOLD, 0.0, 0.0, "not_enough_valid_bars")

        last = featured.iloc[-1]
        ema_20 = float(last["ema_20"])
        ema_50 = float(last["ema_50"])
        close = float(last["close"])
        rsi = float(last["rsi"])
        ema_gap_pct = abs(ema_20 - ema_50) / abs(close) if close != 0 else 0.0

        if ema_gap_pct < self.min_ema_gap_pct:
            return StrategyResult(Signal.HOLD, ema_20, ema_50, "ema_gap_too_small", rsi=rsi)

        confirmation = featured.tail(self.confirmation_bars)
        confirmed_buy = (confirmation["ema_20"] > confirmation["ema_50"]).all()
        confirmed_sell = (confirmation["ema_20"] < confirmation["ema_50"]).all()
        fast_slope = ema_20 - float(featured["ema_20"].iloc[-self.confirmation_bars])
        momentum = float(last["momentum"]) if pd.notna(last["momentum"]) else 0.0
        momentum_pct = abs(momentum) / abs(close) if close != 0 else 0.0

        if not confirmed_buy and not confirmed_sell:
            return StrategyResult(
                Signal.HOLD,
                ema_20,
                ema_50,
                "ema_alignment_not_confirmed",
                rsi=rsi,
            )

        if momentum_pct < self.min_momentum_pct:
            return StrategyResult(
                Signal.HOLD,
                ema_20,
                ema_50,
                "momentum_too_small",
                rsi=rsi,
            )

        if confirmed_buy and not (self.buy_rsi_min <= rsi <= self.buy_rsi_max):
            return StrategyResult(
                Signal.HOLD,
                ema_20,
                ema_50,
                "buy_rsi_out_of_range",
                rsi=rsi,
            )

        if confirmed_sell and not (self.sell_rsi_min <= rsi <= self.sell_rsi_max):
            return StrategyResult(
                Signal.HOLD,
                ema_20,
                ema_50,
                "sell_rsi_out_of_range",
                rsi=rsi,
            )

        buy_score = 0
        sell_score = 0

        if confirmed_buy:
            buy_score += 1
        if close > ema_20 > ema_50:
            buy_score += 1
        if fast_slope > 0.0:
            buy_score += 1
        if momentum > 0.0:
            buy_score += 1
        if self.buy_rsi_min <= rsi <= self.buy_rsi_max:
            buy_score += 1

        if confirmed_sell:
            sell_score += 1
        if close < ema_20 < ema_50:
            sell_score += 1
        if fast_slope < 0.0:
            sell_score += 1
        if momentum < 0.0:
            sell_score += 1
        if self.sell_rsi_min <= rsi <= self.sell_rsi_max:
            sell_score += 1

        if buy_score >= self.min_signal_score and buy_score > sell_score:
            return StrategyResult(Signal.BUY, ema_20, ema_50, "buy_criteria_met", buy_score, rsi)

        if sell_score >= self.min_signal_score and sell_score > buy_score:
            return StrategyResult(Signal.SELL, ema_20, ema_50, "sell_criteria_met", sell_score, rsi)

        return StrategyResult(
            Signal.HOLD,
            ema_20,
            ema_50,
            "signal_score_too_low",
            max(buy_score, sell_score),
            rsi,
        )
