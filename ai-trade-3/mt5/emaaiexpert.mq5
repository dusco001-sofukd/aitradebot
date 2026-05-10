#include <Trade/Trade.mqh>

input double Lots = 0.10;
input int StopLossPoints = 500;
input int TakeProfitPoints = 1000;
input int MaxSpreadPoints = 50;
input int SlippagePoints = 30;
input ulong MagicNumber = 260508;
input int FastEmaPeriod = 20;
input int SlowEmaPeriod = 50;
input int RsiPeriod = 14;
input int AdxPeriod = 14;
input int ConfirmationBars = 5;
input double MinEmaGapPct = 0.0015;
input double MinMomentumPct = 0.0010;
input double MinAdx = 22.0;
input double BuyRsiMin = 54.0;
input double BuyRsiMax = 66.0;
input double SellRsiMin = 34.0;
input double SellRsiMax = 46.0;
input int MinSecondsBetweenTrades = 1800;

CTrade Trade;
int FastHandle = INVALID_HANDLE;
int SlowHandle = INVALID_HANDLE;
int RsiHandle = INVALID_HANDLE;
int AdxHandle = INVALID_HANDLE;
datetime LastBarTime = 0;
datetime LastTradeTime = 0;
int LastSignal = 0;

bool NewBar()
{
   datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime == 0 || barTime == LastBarTime) return false;
   LastBarTime = barTime;
   return true;
}

double FixedLots()
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(minLot <= 0.0 || maxLot <= 0.0 || stepLot <= 0.0) return 0.0;
   double lot = MathMax(minLot, MathMin(Lots, maxLot));
   lot = minLot + MathFloor((lot - minLot) / stepLot) * stepLot;
   return NormalizeDouble(lot, 2);
}

int PositionSide()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      long type = PositionGetInteger(POSITION_TYPE);
      if(type == POSITION_TYPE_BUY) return 1;
      if(type == POSITION_TYPE_SELL) return -1;
   }
   return 0;
}

void CloseMine()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;
      Trade.PositionClose(ticket);
   }
}

int BuildSignal()
{
   double fast[];
   double slow[];
   double rsi[];
   double close[];
   double adx[];
   int bars = ConfirmationBars + 1;
   if(bars < 3) bars = 3;
   ArrayResize(fast, bars);
   ArrayResize(slow, bars);
   ArrayResize(rsi, bars);
   ArrayResize(close, bars);
   ArrayResize(adx, bars);
   ArraySetAsSeries(fast, true);
   ArraySetAsSeries(slow, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(adx, true);
   if(CopyBuffer(FastHandle, 0, 1, bars, fast) < bars) return 0;
   if(CopyBuffer(SlowHandle, 0, 1, bars, slow) < bars) return 0;
   if(CopyBuffer(RsiHandle, 0, 1, bars, rsi) < bars) return 0;
   if(CopyBuffer(AdxHandle, 0, 1, bars, adx) < bars) return 0;
   if(CopyClose(_Symbol, _Period, 1, bars, close) < bars) return 0;
   if(close[0] <= 0.0) return 0;
   double gap = MathAbs(fast[0] - slow[0]) / MathAbs(close[0]);
   if(gap < MinEmaGapPct) return 0;
   if(adx[0] < MinAdx) return 0;

   bool buyTrend = true;
   bool sellTrend = true;
   for(int i = 0; i < ConfirmationBars; i++)
   {
      if(fast[i] <= slow[i]) buyTrend = false;
      if(fast[i] >= slow[i]) sellTrend = false;
   }

   double momentum = close[0] - close[ConfirmationBars];
   double momentumPct = MathAbs(momentum) / MathAbs(close[0]);
   if(momentumPct < MinMomentumPct) return 0;

   if(buyTrend && close[0] > fast[0] && momentum > 0.0 && rsi[0] >= BuyRsiMin && rsi[0] <= BuyRsiMax) return 1;
   if(sellTrend && close[0] < fast[0] && momentum < 0.0 && rsi[0] >= SellRsiMin && rsi[0] <= SellRsiMax) return -1;
   return 0;
}

void TradeSignal(int signal)
{
   if(signal == 0)
   {
      LastSignal = 0;
      return;
   }
   if(signal == LastSignal) return;
   int side = PositionSide();
   if(side == signal)
   {
      LastSignal = signal;
      return;
   }
   datetime now = TimeCurrent();
   if(LastTradeTime > 0 && now - LastTradeTime < MinSecondsBetweenTrades) return;
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(point <= 0.0 || ask <= 0.0 || bid <= 0.0) return;
   if(MaxSpreadPoints > 0 && (ask - bid) / point > MaxSpreadPoints) return;
   double lot = FixedLots();
   if(lot <= 0.0) return;
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   Trade.SetDeviationInPoints(SlippagePoints);
   if(side != 0 && side != signal) CloseMine();
   bool ok = false;
   if(signal == 1)
   {
      double sl = StopLossPoints > 0 ? NormalizeDouble(ask - StopLossPoints * point, digits) : 0.0;
      double tp = TakeProfitPoints > 0 ? NormalizeDouble(ask + TakeProfitPoints * point, digits) : 0.0;
      ok = Trade.Buy(lot, _Symbol, 0.0, sl, tp, "ema ai buy");
   }
   if(signal == -1)
   {
      double sl = StopLossPoints > 0 ? NormalizeDouble(bid + StopLossPoints * point, digits) : 0.0;
      double tp = TakeProfitPoints > 0 ? NormalizeDouble(bid - TakeProfitPoints * point, digits) : 0.0;
      ok = Trade.Sell(lot, _Symbol, 0.0, sl, tp, "ema ai sell");
   }
   if(ok)
   {
      LastSignal = signal;
      LastTradeTime = now;
   }
}

int OnInit()
{
   Trade.SetExpertMagicNumber(MagicNumber);
   FastHandle = iMA(_Symbol, _Period, FastEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   SlowHandle = iMA(_Symbol, _Period, SlowEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   RsiHandle = iRSI(_Symbol, _Period, RsiPeriod, PRICE_CLOSE);
   AdxHandle = iADX(_Symbol, _Period, AdxPeriod);
   if(FastHandle == INVALID_HANDLE || SlowHandle == INVALID_HANDLE || RsiHandle == INVALID_HANDLE || AdxHandle == INVALID_HANDLE) return INIT_FAILED;
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(FastHandle != INVALID_HANDLE) IndicatorRelease(FastHandle);
   if(SlowHandle != INVALID_HANDLE) IndicatorRelease(SlowHandle);
   if(RsiHandle != INVALID_HANDLE) IndicatorRelease(RsiHandle);
   if(AdxHandle != INVALID_HANDLE) IndicatorRelease(AdxHandle);
}

void OnTick()
{
   if(!NewBar()) return;
   TradeSignal(BuildSignal());
}
