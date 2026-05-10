// Run this script in MT5 while `python test.py --mt5` is running.
// It polls Python's FILE_COMMON signal.txt bridge file and logs signal changes.

input int Polls = 20;
input int PollDelayMs = 500;

void OnStart()
{
   int lastSignal = 999;
   bool sawValidSignal = false;

   for(int poll = 0; poll < Polls; poll++)
   {
      ResetLastError();

      int handle = FileOpen(
         "signal.txt",
         FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ | FILE_SHARE_WRITE
      );

      if(handle == INVALID_HANDLE)
      {
         Print("SIGNAL_BRIDGE_SMOKE_TEST_FAIL open error=", GetLastError());
         Sleep(PollDelayMs);
         continue;
      }

      string raw = FileReadString(handle);
      FileClose(handle);

      int signal = (int)StringToInteger(raw);
      if(signal != -1 && signal != 0 && signal != 1)
      {
         Print("SIGNAL_BRIDGE_SMOKE_TEST_FAIL invalid raw='", raw, "'");
         Sleep(PollDelayMs);
         continue;
      }

      sawValidSignal = true;
      if(signal != lastSignal)
      {
         Print("SIGNAL_BRIDGE_SMOKE_TEST_READ raw='", raw, "' signal=", signal);
         lastSignal = signal;
      }

      Sleep(PollDelayMs);
   }

   if(sawValidSignal)
   {
      Print("SIGNAL_BRIDGE_SMOKE_TEST_OK");
      return;
   }

   Print("SIGNAL_BRIDGE_SMOKE_TEST_FAIL no valid signal read");
}
