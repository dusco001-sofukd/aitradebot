// Self-contained EMA/RSI trend EA for MT5 Strategy Tester.
// Mirrors the Python EmaTrendStrategy so historical backtests do not need signal.txt.

#include <Trade/Trade.mqh>

input double Lots = 0.10;
input int StopLossPoints = 600;
input int TakeProfitPoints = 450;
input int MaxSpreadPoints = 80;
input int SlippagePoints = 30;
input ulong MagicNumber = 260508;

input int EmaFastPeriod = 20;
input int EmaSlowPeriod = 50;
input int MinTradeBars = 60;
input int ConfirmationBars = 5;
input double MinEmaGapPct = 0.001;
input int RsiPeriod = 14;
input int MinSignalScore = 4;
input double MinMomentumPct = 0.0008;
input double BuyRsiMin = 54.0;
input double BuyRsiMax = 69.0;
input double SellRsiMin = 31.0;
input double SellRsiMax = 46.0;

input int MinSecondsBetweenTrades = 300;
input bool TradeOnNewBarOnly = true;
input bool CloseOppositePosition = true;
input bool ManagePositionStops = true;
input int BreakEvenStartPoints = 250;
input int BreakEvenLockPoints = 30;
input int TrailingStartPoints = 350;
input int TrailingDistancePoints = 220;
input int TrailingStepPoints = 50;

CTrade trade;
int FastEmaHandle = INVALID_HANDLE;
int SlowEmaHandle = INVALID_HANDLE;
int RsiHandle = INVALID_HANDLE;
datetime LastBarTime = 0;
datetime LastTradeTime = 0;
int LastExecutedSignal = 0;

double NormalizeLots(double requestedLots)
{
   double minLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(minLots <= 0.0 || maxLots <= 0.0 || stepLots <= 0.0)
   {
      Print("EmaTrendBacktestEA invalid volume settings. min=", minLots, " max=", maxLots, " step=", stepLots);
      return 0.0;
   }

   double clippedLots = MathMax(minLots, MathMin(requestedLots, maxLots));
   double steps = MathFloor((clippedLots - minLots) / stepLots);
   double normalizedLots = minLots + (steps * stepLots);

   return NormalizeDouble(normalizedLots, 2);
}

int CurrentPositionSignal()
{
   int total = PositionsTotal();

   for(int index = total - 1; index >= 0; index--)
   {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || PositionSelectByTicket(ticket) == false)
      {
         continue;
      }

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
      {
         continue;
      }

      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
      {
         continue;
      }

      long positionType = PositionGetInteger(POSITION_TYPE);
      if(positionType == POSITION_TYPE_BUY)
      {
         return 1;
      }

      if(positionType == POSITION_TYPE_SELL)
      {
         return -1;
      }
   }

   return 0;
}

bool CloseManagedPositions()
{
   bool allClosed = true;
   int total = PositionsTotal();

   for(int index = total - 1; index >= 0; index--)
   {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || PositionSelectByTicket(ticket) == false)
      {
         continue;
      }

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
      {
         continue;
      }

      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
      {
         continue;
      }

      if(trade.PositionClose(ticket) == false)
      {
         Print("EmaTrendBacktestEA close failed. ticket=", ticket, " retcode=", trade.ResultRetcode(), " message=", trade.ResultRetcodeDescription());
         allClosed = false;
      }
   }

   return allClosed;
}

bool ShouldImproveBuyStop(double currentSl, double proposedSl, double point)
{
   if(proposedSl <= 0.0)
   {
      return false;
   }

   if(currentSl <= 0.0)
   {
      return true;
   }

   return proposedSl > currentSl + ((double)TrailingStepPoints * point);
}

bool ShouldImproveSellStop(double currentSl, double proposedSl, double point)
{
   if(proposedSl <= 0.0)
   {
      return false;
   }

   if(currentSl <= 0.0)
   {
      return true;
   }

   return proposedSl < currentSl - ((double)TrailingStepPoints * point);
}

void ManageManagedPositions()
{
   if(ManagePositionStops == false)
   {
      return;
   }

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   if(point <= 0.0 || ask <= 0.0 || bid <= 0.0)
   {
      return;
   }

   int total = PositionsTotal();

   for(int index = total - 1; index >= 0; index--)
   {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || PositionSelectByTicket(ticket) == false)
      {
         continue;
      }

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
      {
         continue;
      }

      if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
      {
         continue;
      }

      long positionType = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSl = PositionGetDouble(POSITION_SL);
      double currentTp = PositionGetDouble(POSITION_TP);
      double desiredSl = 0.0;

      if(positionType == POSITION_TYPE_BUY)
      {
         double profitPoints = (bid - openPrice) / point;

         if(BreakEvenStartPoints > 0 && profitPoints >= (double)BreakEvenStartPoints)
         {
            desiredSl = openPrice + ((double)BreakEvenLockPoints * point);
         }

         if(TrailingStartPoints > 0 && TrailingDistancePoints > 0 && profitPoints >= (double)TrailingStartPoints)
         {
            desiredSl = MathMax(desiredSl, bid - ((double)TrailingDistancePoints * point));
         }

         desiredSl = NormalizeDouble(desiredSl, digits);
         if(ShouldImproveBuyStop(currentSl, desiredSl, point) == true && desiredSl < bid)
         {
            trade.PositionModify(ticket, desiredSl, currentTp);
         }
      }

      if(positionType == POSITION_TYPE_SELL)
      {
         double profitPoints = (openPrice - ask) / point;

         if(BreakEvenStartPoints > 0 && profitPoints >= (double)BreakEvenStartPoints)
         {
            desiredSl = openPrice - ((double)BreakEvenLockPoints * point);
         }

         if(TrailingStartPoints > 0 && TrailingDistancePoints > 0 && profitPoints >= (double)TrailingStartPoints)
         {
            double trailingSl = ask + ((double)TrailingDistancePoints * point);
            desiredSl = desiredSl <= 0.0 ? trailingSl : MathMin(desiredSl, trailingSl);
         }

         desiredSl = NormalizeDouble(desiredSl, digits);
         if(ShouldImproveSellStop(currentSl, desiredSl, point) == true && desiredSl > ask)
         {
            trade.PositionModify(ticket, desiredSl, currentTp);
         }
      }
   }
}

bool CopySeries(double &closeValues[], double &fastEmaValues[], double &slowEmaValues[], double &rsiValues[])
{
   int neededBars = MathMax(MathMax(MinTradeBars, EmaSlowPeriod), RsiPeriod + ConfirmationBars) + ConfirmationBars + 2;

   ArrayResize(closeValues, neededBars);
   ArrayResize(fastEmaValues, neededBars);
   ArrayResize(slowEmaValues, neededBars);
   ArrayResize(rsiValues, neededBars);

   ArraySetAsSeries(closeValues, true);
   ArraySetAsSeries(fastEmaValues, true);
   ArraySetAsSeries(slowEmaValues, true);
   ArraySetAsSeries(rsiValues, true);

   if(CopyClose(_Symbol, _Period, 1, neededBars, closeValues) < neededBars)
   {
      return false;
   }

   if(CopyBuffer(FastEmaHandle, 0, 1, neededBars, fastEmaValues) < neededBars)
   {
      return false;
   }

   if(CopyBuffer(SlowEmaHandle, 0, 1, neededBars, slowEmaValues) < neededBars)
   {
      return false;
   }

   if(CopyBuffer(RsiHandle, 0, 1, neededBars, rsiValues) < neededBars)
   {
      return false;
   }

   return true;
}

int EvaluateSignal()
{
   double closeValues[];
   double fastEmaValues[];
   double slowEmaValues[];
   double rsiValues[];

   if(CopySeries(closeValues, fastEmaValues, slowEmaValues, rsiValues) == false)
   {
      return 0;
   }

   double close = closeValues[0];
   double emaFast = fastEmaValues[0];
   double emaSlow = slowEmaValues[0];
   double rsi = rsiValues[0];

   if(close <= 0.0 || emaFast <= 0.0 || emaSlow <= 0.0 || rsi == EMPTY_VALUE)
   {
      return 0;
   }

   double emaGapPct = MathAbs(emaFast - emaSlow) / MathAbs(close);
   if(emaGapPct < MinEmaGapPct)
   {
      return 0;
   }

   bool confirmedBuy = true;
   bool confirmedSell = true;

   for(int index = 0; index < ConfirmationBars; index++)
   {
      if(fastEmaValues[index] <= slowEmaValues[index])
      {
         confirmedBuy = false;
      }

      if(fastEmaValues[index] >= slowEmaValues[index])
      {
         confirmedSell = false;
      }
   }

   if(confirmedBuy == false && confirmedSell == false)
   {
      return 0;
   }

   double momentum = closeValues[0] - closeValues[ConfirmationBars];
   double momentumPct = MathAbs(momentum) / MathAbs(close);
   if(momentumPct < MinMomentumPct)
   {
      return 0;
   }

   if(confirmedBuy == true && (rsi < BuyRsiMin || rsi > BuyRsiMax))
   {
      return 0;
   }

   if(confirmedSell == true && (rsi < SellRsiMin || rsi > SellRsiMax))
   {
      return 0;
   }

   double fastSlope = fastEmaValues[0] - fastEmaValues[ConfirmationBars - 1];
   int buyScore = 0;
   int sellScore = 0;

   if(confirmedBuy == true)
   {
      buyScore++;
   }

   if(close > emaFast && emaFast > emaSlow)
   {
      buyScore++;
   }

   if(fastSlope > 0.0)
   {
      buyScore++;
   }

   if(momentum > 0.0)
   {
      buyScore++;
   }

   if(rsi >= BuyRsiMin && rsi <= BuyRsiMax)
   {
      buyScore++;
   }

   if(confirmedSell == true)
   {
      sellScore++;
   }

   if(close < emaFast && emaFast < emaSlow)
   {
      sellScore++;
   }

   if(fastSlope < 0.0)
   {
      sellScore++;
   }

   if(momentum < 0.0)
   {
      sellScore++;
   }

   if(rsi >= SellRsiMin && rsi <= SellRsiMax)
   {
      sellScore++;
   }

   if(buyScore >= MinSignalScore && buyScore > sellScore)
   {
      return 1;
   }

   if(sellScore >= MinSignalScore && sellScore > buyScore)
   {
      return -1;
   }

   return 0;
}

void ExecuteSignal(int signalValue)
{
   if(signalValue == 0)
   {
      LastExecutedSignal = 0;
      return;
   }

   int currentSignal = CurrentPositionSignal();
   if(currentSignal == signalValue || LastExecutedSignal == signalValue)
   {
      return;
   }

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   if(point <= 0.0 || ask <= 0.0 || bid <= 0.0)
   {
      return;
   }

   double spreadPoints = (ask - bid) / point;
   if(MaxSpreadPoints > 0 && spreadPoints > (double)MaxSpreadPoints)
   {
      return;
   }

   datetime now = TimeCurrent();
   if(MinSecondsBetweenTrades > 0 && LastTradeTime > 0 && (now - LastTradeTime) < MinSecondsBetweenTrades)
   {
      return;
   }

   if(CloseOppositePosition == true && currentSignal != 0 && currentSignal != signalValue)
   {
      if(CloseManagedPositions() == false)
      {
         return;
      }
   }

   double normalizedLots = NormalizeLots(Lots);
   if(normalizedLots <= 0.0)
   {
      return;
   }

   trade.SetDeviationInPoints(SlippagePoints);
   bool ok = false;

   if(signalValue == 1)
   {
      double buySl = StopLossPoints > 0 ? NormalizeDouble(ask - ((double)StopLossPoints * point), digits) : 0.0;
      double buyTp = TakeProfitPoints > 0 ? NormalizeDouble(ask + ((double)TakeProfitPoints * point), digits) : 0.0;
      ok = trade.Buy(normalizedLots, _Symbol, 0.0, buySl, buyTp, "ema trend buy");
   }

   if(signalValue == -1)
   {
      double sellSl = StopLossPoints > 0 ? NormalizeDouble(bid + ((double)StopLossPoints * point), digits) : 0.0;
      double sellTp = TakeProfitPoints > 0 ? NormalizeDouble(bid - ((double)TakeProfitPoints * point), digits) : 0.0;
      ok = trade.Sell(normalizedLots, _Symbol, 0.0, sellSl, sellTp, "ema trend sell");
   }

   if(ok == true)
   {
      Print("EmaTrendBacktestEA trade opened. signal=", signalValue, " order=", trade.ResultOrder(), " deal=", trade.ResultDeal());
      LastExecutedSignal = signalValue;
      LastTradeTime = now;
   }
   else
   {
      Print("EmaTrendBacktestEA trade failed. retcode=", trade.ResultRetcode(), " message=", trade.ResultRetcodeDescription());
   }
}

bool IsNewBar()
{
   datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime == 0)
   {
      return false;
   }

   if(barTime == LastBarTime)
   {
      return false;
   }

   LastBarTime = barTime;
   return true;
}

int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);

   FastEmaHandle = iMA(_Symbol, _Period, EmaFastPeriod, 0, MODE_EMA, PRICE_CLOSE);
   SlowEmaHandle = iMA(_Symbol, _Period, EmaSlowPeriod, 0, MODE_EMA, PRICE_CLOSE);
   RsiHandle = iRSI(_Symbol, _Period, RsiPeriod, PRICE_CLOSE);

   if(FastEmaHandle == INVALID_HANDLE || SlowEmaHandle == INVALID_HANDLE || RsiHandle == INVALID_HANDLE)
   {
      Print("EmaTrendBacktestEA indicator handle creation failed. error=", GetLastError());
      return INIT_FAILED;
   }

   Print("EmaTrendBacktestEA initialized. symbol=", _Symbol, " period=", EnumToString(_Period), " magic=", MagicNumber);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(FastEmaHandle != INVALID_HANDLE)
   {
      IndicatorRelease(FastEmaHandle);
   }

   if(SlowEmaHandle != INVALID_HANDLE)
   {
      IndicatorRelease(SlowEmaHandle);
   }

   if(RsiHandle != INVALID_HANDLE)
   {
      IndicatorRelease(RsiHandle);
   }
}

void OnTick()
{
   ManageManagedPositions();

   if(TradeOnNewBarOnly == true && IsNewBar() == false)
   {
      return;
   }

   int signalValue = EvaluateSignal();
   ExecuteSignal(signalValue);
}
