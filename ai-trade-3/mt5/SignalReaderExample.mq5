// Python signal bridge EA for MetaTrader 5.
// Reads signal.txt from the MT5 Common Files folder.

#include <Trade/Trade.mqh>

input string SignalFileName = "signal.txt";
input bool UseCommonFiles = true;
input double Lots = 0.10;
input int StopLossPoints = 600;
input int TakeProfitPoints = 450;
input int MaxSpreadPoints = 80;
input int SlippagePoints = 30;
input ulong MagicNumber = 260506;
input int PollSeconds = 1;
input bool PrintEveryRead = true;
input bool AllowLiveTrading = true;
input bool ProcessOnTickEvents = false;
input bool TradeOncePerSignal = true;
input int MinSecondsBetweenTrades = 300;
input bool ManagePositionStops = true;
input int BreakEvenStartPoints = 250;
input int BreakEvenLockPoints = 30;
input int TrailingStartPoints = 350;
input int TrailingDistancePoints = 220;
input int TrailingStepPoints = 50;

CTrade trade;
int LastPrintedSignal = 999;
string LastRawSignal = "";
int LastExecutedSignal = 0;
datetime LastTradeTime = 0;

int ReadPythonSignal()
{
   int flags = FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE;

   if(UseCommonFiles == true)
   {
      flags = flags | FILE_COMMON;
   }

   ResetLastError();
   int handle = FileOpen(SignalFileName, flags);

   if(handle == INVALID_HANDLE)
   {
      LastRawSignal = "";
      Print("PythonSignalEA cannot open file. file=", SignalFileName, " common=", UseCommonFiles, " error=", GetLastError());
      return 0;
   }

   string raw = FileReadString(handle);
   FileClose(handle);

   StringTrimLeft(raw);
   StringTrimRight(raw);
   LastRawSignal = raw;

   if(raw == "1")
   {
      return 1;
   }

   if(raw == "-1")
   {
      return -1;
   }

   if(raw == "0")
   {
      return 0;
   }

   Print("PythonSignalEA invalid raw signal: ", raw);
   return 0;
}

int CurrentPositionSignal()
{
   int total = PositionsTotal();

   for(int index = total - 1; index >= 0; index--)
   {
      ulong ticket = PositionGetTicket(index);

      if(ticket == 0)
      {
         continue;
      }

      if(PositionSelectByTicket(ticket) == false)
      {
         continue;
      }

      string positionSymbol = PositionGetString(POSITION_SYMBOL);
      if(positionSymbol != _Symbol)
      {
         continue;
      }

      ulong positionMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(positionMagic != MagicNumber)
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
   int total = PositionsTotal();
   bool allClosed = true;

   for(int index = total - 1; index >= 0; index--)
   {
      ulong ticket = PositionGetTicket(index);

      if(ticket == 0)
      {
         continue;
      }

      if(PositionSelectByTicket(ticket) == false)
      {
         continue;
      }

      string positionSymbol = PositionGetString(POSITION_SYMBOL);
      if(positionSymbol != _Symbol)
      {
         continue;
      }

      ulong positionMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(positionMagic != MagicNumber)
      {
         continue;
      }

      bool closed = trade.PositionClose(ticket);
      if(closed == false)
      {
         Print("PythonSignalEA close failed. ticket=", ticket, " retcode=", trade.ResultRetcode(), " message=", trade.ResultRetcodeDescription());
         allClosed = false;
      }
   }

   return allClosed;
}

double NormalizeLots(double requestedLots)
{
   double minLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(minLots <= 0.0 || maxLots <= 0.0 || stepLots <= 0.0)
   {
      Print("PythonSignalEA invalid volume settings. min=", minLots, " max=", maxLots, " step=", stepLots);
      return 0.0;
   }

   double clippedLots = MathMax(minLots, MathMin(requestedLots, maxLots));
   double steps = MathFloor((clippedLots - minLots) / stepLots);
   double normalizedLots = minLots + (steps * stepLots);

   return NormalizeDouble(normalizedLots, 2);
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

      if(ticket == 0)
      {
         continue;
      }

      if(PositionSelectByTicket(ticket) == false)
      {
         continue;
      }

      string positionSymbol = PositionGetString(POSITION_SYMBOL);
      if(positionSymbol != _Symbol)
      {
         continue;
      }

      ulong positionMagic = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(positionMagic != MagicNumber)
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
            double trailingSl = bid - ((double)TrailingDistancePoints * point);
            desiredSl = MathMax(desiredSl, trailingSl);
         }

         desiredSl = NormalizeDouble(desiredSl, digits);
         if(ShouldImproveBuyStop(currentSl, desiredSl, point) == true && desiredSl < bid)
         {
            if(trade.PositionModify(ticket, desiredSl, currentTp) == false)
            {
               Print("PythonSignalEA buy stop update failed. ticket=", ticket, " sl=", desiredSl, " retcode=", trade.ResultRetcode(), " message=", trade.ResultRetcodeDescription());
            }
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
            if(trade.PositionModify(ticket, desiredSl, currentTp) == false)
            {
               Print("PythonSignalEA sell stop update failed. ticket=", ticket, " sl=", desiredSl, " retcode=", trade.ResultRetcode(), " message=", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

void ExecutePythonSignal(int signalValue)
{
   int currentSignal = CurrentPositionSignal();

   if(currentSignal == signalValue)
   {
      LastExecutedSignal = signalValue;
      return;
   }

   if(TradeOncePerSignal == true && LastExecutedSignal == signalValue)
   {
      return;
   }

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(point <= 0.0)
   {
      Print("PythonSignalEA invalid point value: ", point);
      return;
   }

   if(ask <= 0.0)
   {
      Print("PythonSignalEA invalid ask value: ", ask);
      return;
   }

   if(bid <= 0.0)
   {
      Print("PythonSignalEA invalid bid value: ", bid);
      return;
   }

   double spreadPoints = (ask - bid) / point;
   if(MaxSpreadPoints > 0 && spreadPoints > (double)MaxSpreadPoints)
   {
      Print("PythonSignalEA spread too high. spread=", spreadPoints, " max=", MaxSpreadPoints);
      return;
   }

   double normalizedLots = NormalizeLots(Lots);
   if(normalizedLots <= 0.0)
   {
      return;
   }

   datetime now = TimeCurrent();
   if(MinSecondsBetweenTrades > 0 && LastTradeTime > 0 && (now - LastTradeTime) < MinSecondsBetweenTrades)
   {
      Print("PythonSignalEA trade cooldown active. seconds_since_last=", (now - LastTradeTime), " min=", MinSecondsBetweenTrades);
      return;
   }

   trade.SetDeviationInPoints(SlippagePoints);
   if(CloseManagedPositions() == false)
   {
      Print("PythonSignalEA aborting new trade because an existing managed position could not be closed.");
      return;
   }

   bool ok = false;

   if(signalValue == 1)
   {
      double buySl = 0.0;
      double buyTp = 0.0;

      if(StopLossPoints > 0)
      {
         buySl = ask - ((double)StopLossPoints * point);
      }

      if(TakeProfitPoints > 0)
      {
         buyTp = ask + ((double)TakeProfitPoints * point);
      }

      ok = trade.Buy(normalizedLots, _Symbol, 0.0, buySl, buyTp, "python signal buy");
   }

   if(signalValue == -1)
   {
      double sellSl = 0.0;
      double sellTp = 0.0;

      if(StopLossPoints > 0)
      {
         sellSl = bid + ((double)StopLossPoints * point);
      }

      if(TakeProfitPoints > 0)
      {
         sellTp = bid - ((double)TakeProfitPoints * point);
      }

      ok = trade.Sell(normalizedLots, _Symbol, 0.0, sellSl, sellTp, "python signal sell");
   }

   if(ok == false)
   {
      Print("PythonSignalEA trade failed. retcode=", trade.ResultRetcode(), " message=", trade.ResultRetcodeDescription());
      return;
   }

   Print("PythonSignalEA trade opened. signal=", signalValue, " order=", trade.ResultOrder(), " deal=", trade.ResultDeal());
   LastExecutedSignal = signalValue;
   LastTradeTime = now;
}

void ProcessPythonSignal()
{
   ManageManagedPositions();

   int signalValue = ReadPythonSignal();

   if(PrintEveryRead == true || signalValue != LastPrintedSignal)
   {
      Print("PythonSignalEA signal read ", signalValue, " raw='", LastRawSignal, "' common=", UseCommonFiles, " file=", SignalFileName);
      LastPrintedSignal = signalValue;
   }

   if(signalValue == 0)
   {
      LastExecutedSignal = 0;
      return;
   }

   if(signalValue != 1 && signalValue != -1)
   {
      Print("PythonSignalEA ignoring invalid signal ", signalValue);
      return;
   }

   if(AllowLiveTrading == false)
   {
      Print("PythonSignalEA test mode. Would trade signal ", signalValue);
      return;
   }

   ExecutePythonSignal(signalValue);
}

int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);

   if(PollSeconds < 1)
   {
      EventSetTimer(1);
   }
   else
   {
      EventSetTimer(PollSeconds);
   }

   Print("PythonSignalEA initialized. file=", SignalFileName, " common=", UseCommonFiles, " symbol=", _Symbol, " magic=", MagicNumber, " live=", AllowLiveTrading);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
}

void OnTick()
{
   if(ProcessOnTickEvents == true)
   {
      ProcessPythonSignal();
   }
}

void OnTimer()
{
   ProcessPythonSignal();
}
