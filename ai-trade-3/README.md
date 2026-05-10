# AI Trade Signal Service

Python service that reads MT5 rates, evaluates an EMA trend strategy, and writes a numeric signal to MT5's shared file folder:

```text
C:\Users\danie\AppData\Roaming\MetaQuotes\Terminal\Common\Files\signal.txt
```

It also mirrors the same value to `bridge/signal.txt` for local debugging.

Signals:

- `1`: buy
- `0`: hold
- `-1`: sell

Buy and sell signals are emitted only when the strategy gates pass:

- enough closed candles are available
- EMA20 and EMA50 are separated by at least the configured minimum gap
- EMA alignment is confirmed for the configured number of candles
- recent momentum is large enough relative to price
- the signal score is high enough across trend direction, price location, EMA slope, momentum, and RSI

By default the current forming candle is ignored so trades are based on closed bars.
Repeated same-direction signals and cooldown ticks write `0` (`HOLD`) so one
strategy setup does not become multiple file-bridge entries.

Run one evaluation:

```powershell
.\.venv\Scripts\python.exe -m ai.run --once
```

Run continuously:

```powershell
.\.venv\Scripts\python.exe -m ai.run
```

Run tests:

```powershell
.\.venv\Scripts\python.exe test.py
```

Run tests against a real MT5 terminal:

```powershell
.\.venv\Scripts\python.exe test.py --mt5
```

The MT5 test initializes the configured terminal, pulls rates for `TRADE_SYMBOL`,
and cycles `signal.txt` through `1`, `0`, `-1`, and `0` in MT5's common files
folder. To verify the MQL side can read those changes, compile and run
`mt5/SignalBridgeSmokeTest.mq5` inside MT5 while the Python MT5 test is running.
The Experts log should print reads like:

```text
SIGNAL_BRIDGE_SMOKE_TEST_READ raw='1' signal=1
SIGNAL_BRIDGE_SMOKE_TEST_READ raw='0' signal=0
SIGNAL_BRIDGE_SMOKE_TEST_READ raw='-1' signal=-1
```

Use `MT5_SIGNAL_STEP_SECONDS` to slow the Python-side signal cycle down if MT5
does not get enough time to poll each value.

Useful environment overrides:

- `TRADE_SYMBOL`
- `TRADE_BARS`
- `MT5_TERMINAL_PATH`
- `MT5_TIMEOUT_MS`
- `SIGNAL_FILE`
- `MIRROR_SIGNAL_FILE`
- `COOLDOWN_TICKS`
- `POLL_SECONDS`
- `EMA_FAST_PERIOD`
- `EMA_SLOW_PERIOD`
- `MIN_TRADE_BARS`
- `CONFIRMATION_BARS`
- `MIN_EMA_GAP_PCT`
- `USE_CLOSED_BARS`
- `RSI_PERIOD`
- `MIN_SIGNAL_SCORE`
- `MIN_MOMENTUM_PCT`
- `BUY_RSI_MIN`
- `BUY_RSI_MAX`
- `SELL_RSI_MIN`
- `SELL_RSI_MAX`

In MQL5, read the shared signal file with `FILE_COMMON`:

```mql5
int handle = FileOpen(
   "signal.txt",
   FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ | FILE_SHARE_WRITE
);
if(handle == INVALID_HANDLE)
{
   Print("Can't read signal file. error=", GetLastError());
   return;
}

string raw = FileReadString(handle);
FileClose(handle);

int signal = (int)StringToInteger(raw);
```

`mt5/SignalReaderExample.mq5` is a complete EA example. It reads the Python signal,
opens buy/sell trades only for non-zero signals, avoids duplicate entries in the
same direction, and closes the managed opposite position before flipping. By
default it polls on the timer only, handles each unchanged buy/sell signal once,
waits at least 300 seconds between new entries, and manages open positions with
break-even and trailing-stop logic.

The EA defaults to live order attempts with `AllowLiveTrading=true`. MT5 still
requires Algo Trading to be enabled in the terminal and for the EA. Set
`AllowLiveTrading=false` to print would-trade messages without sending orders.
Use `MaxSpreadPoints`, `SlippagePoints`, `Lots`, `StopLossPoints`, and
`TakeProfitPoints` to tune execution risk for the attached symbol. Use
`TradeOncePerSignal`, `MinSecondsBetweenTrades`, and `ProcessOnTickEvents` to tune
how aggressively the EA responds to repeated signals. Use `ManagePositionStops`,
`BreakEvenStartPoints`, `BreakEvenLockPoints`, `TrailingStartPoints`,
`TrailingDistancePoints`, and `TrailingStepPoints` to lock in favorable moves
instead of waiting for the original stop loss or take profit.

## MT5 Strategy Tester

Use `mt5/EmaTrendBacktestEA.mq5` for Strategy Tester backtests. It contains the
EMA/RSI strategy directly in MQL5, so the tester does not need Python or
`signal.txt` while replaying historical candles.

To run it:

1. Copy `mt5/EmaTrendBacktestEA.mq5` into your MT5 `MQL5/Experts` folder.
2. Open MetaEditor, compile `EmaTrendBacktestEA.mq5`, and fix any broker-specific
   symbol settings if MetaEditor reports them.
3. In MT5, open View > Strategy Tester.
4. Pick Expert: `EmaTrendBacktestEA`, Symbol: `XAUUSD` or your broker's gold
   symbol, Timeframe: `M5`.
5. Turn on Algo Trading, choose a date range, and click Start.

The EA exposes the same conservative strategy inputs as Python, including
`ConfirmationBars`, `MinEmaGapPct`, `MinSignalScore`, `MinMomentumPct`, and the
RSI bands. It also includes spread, stop loss, take profit, break-even, trailing
stop, and trade cooldown inputs for tester optimization.
