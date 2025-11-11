//+------------------------------------------------------------------+
//|                                    SmartStatePro_v4.mq5          |
//|                                    Copyright 2025, Pankhuri      |
//|          ULTIMATE VERSION - LARGE GUI + ALL FEATURES             |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Pankhuri"
#property link      "https://www.mql5.com"
#property version   "4.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0
#property strict

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                  |
//+------------------------------------------------------------------+
input group "═══ GENERAL SETTINGS ═══"
input bool ShowGUIPanel = true;                    // Show GUI Panel (TOP LEFT)
input bool ShowAmberLines = true;                  // Show Amber Setup Lines
input bool ShowCandlestickPatterns = true;         // Show Pattern Labels
input bool ShowStateLabels = true;                 // Show Market State
input int HistoricalBarsToScan = 500;              // Historical Bars for Patterns

input group "═══ INDICATOR SELECTION ═══"
input bool UseMFI = true;                          // Use Money Flow Index
input bool UseVIDYA = true;                        // Use VIDYA (Adaptive MA)
input bool UseCMF = true;                          // Use Chaikin Money Flow
input bool UseATR = true;                          // Use Average True Range

input group "═══ INDICATOR SETTINGS ═══"
input int MFI_Period = 14;                         // MFI Period
input int MFI_Overbought = 80;                     // MFI Overbought Level
input int MFI_Oversold = 20;                       // MFI Oversold Level
input int VIDYA_Period = 14;                       // VIDYA Period
input int CMF_Period = 21;                         // CMF Period
input int ATR_Period = 14;                         // ATR Period

input group "═══ VISUAL SETTINGS ═══"
input double Pattern_ATR_Distance = 3.0;           // Pattern Label Distance (ATR multiplier)
input double Amber_ATR_Distance = 2.5;             // Amber Line Distance (ATR)
input int Amber_TimeoutBars = 20;                  // Amber Timeout (bars)

input group "═══ ALERTS ═══"
input bool Alert_OnSpark = true;                   // Alert on Spark
input bool Alert_OnEntry = true;                   // Alert on Entry

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                  |
//+------------------------------------------------------------------+
int h_MFI, h_VIDYA, h_ATR;
string prefix = "SSP_";

enum STATE { NONE, TREND_UP, TREND_DN, PULLBACK, SPARK, ENTRY_BUY, ENTRY_SELL };
STATE currentState = NONE;
STATE prevState = NONE;
datetime lastAlert = 0;

struct AmberSetup {
   datetime time;
   double price;
   bool isBullish;
   int barsActive;
   bool confirmed;
   bool failed;
};
AmberSetup activeSetups[10];
int setupCount = 0;

//+------------------------------------------------------------------+
//| Initialization                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("══════════════════════════════════════");
   Print("│   SMART STATE PRO v4.0 - STARTING    │");
   Print("══════════════════════════════════════");
   
   // Initialize indicators only if enabled
   if(UseMFI) 
   {
      h_MFI = iMFI(_Symbol, PERIOD_CURRENT, MFI_Period, VOLUME_TICK);
      if(h_MFI == INVALID_HANDLE) { Print("ERROR: MFI failed!"); return INIT_FAILED; }
      Print("✓ MFI initialized");
   }
   
   if(UseVIDYA) 
   {
      h_VIDYA = iVIDyA(_Symbol, PERIOD_CURRENT, 9, 12, 0, PRICE_CLOSE);
      if(h_VIDYA == INVALID_HANDLE) { Print("ERROR: VIDYA failed!"); return INIT_FAILED; }
      Print("✓ VIDYA initialized");
   }
   
   if(UseATR) 
   {
      h_ATR = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);
      if(h_ATR == INVALID_HANDLE) { Print("ERROR: ATR failed!"); return INIT_FAILED; }
      Print("✓ ATR initialized");
   }
   
   // Create GUI
   if(ShowGUIPanel) CreateGUI();
   if(ShowStateLabels) CreateStateDisplay();
   
   Print("✓ Large GUI created - TOP LEFT corner");
   Print("✓ Ready to trade!");
   
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Deinitialization                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(h_MFI != INVALID_HANDLE) IndicatorRelease(h_MFI);
   if(h_VIDYA != INVALID_HANDLE) IndicatorRelease(h_VIDYA);
   if(h_ATR != INVALID_HANDLE) IndicatorRelease(h_ATR);
   
   // Delete all objects
   int total = ObjectsTotal(0);
   for(int i = total - 1; i >= 0; i--)
   {
      string name = ObjectName(0, i);
      if(StringFind(name, prefix) == 0) ObjectDelete(0, name);
   }
   
   Print("Smart State Pro v4.0 - Stopped");
}

//+------------------------------------------------------------------+
//| OnCalculate                                                       |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < 100) return 0;
   
   ArraySetAsSeries(time, true);
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(volume, true);
   
   // === MAIN LOGIC ===
   
   // 1. Determine current market state
   currentState = AnalyzeMarketState(0, open, high, low, close, volume);
   
   // 2. Update GUI
   if(ShowGUIPanel) UpdateGUI();
   
   // 3. Update state display
   if(ShowStateLabels) UpdateStateDisplay();
   
   // 4. Draw ALL historical patterns (not just last bar!)
   if(ShowCandlestickPatterns)
   {
      int start = (prev_calculated == 0) ? MathMin(rates_total - 1, HistoricalBarsToScan) : 1;
      
      for(int i = start; i >= 1; i--)
      {
         DrawPatternLabel(i, time, open, high, low, close);
      }
   }
   
   // 5. Manage amber lines
   if(ShowAmberLines) ManageAmberLines(time, high, low);
   
   // 6. Check for alerts
   if(currentState != prevState && time[0] != lastAlert)
   {
      SendStateAlert();
      lastAlert = time[0];
      prevState = currentState;
   }
   
   return rates_total;
}

//+------------------------------------------------------------------+
//| Analyze Market State                                              |
//+------------------------------------------------------------------+
STATE AnalyzeMarketState(int shift, const double &o[], const double &h[], 
                         const double &l[], const double &c[], const long &v[])
{
   double mfi = UseMFI ? GetMFI(shift) : 50.0;
   double vidya = UseVIDYA ? GetVIDYA(shift) : c[shift];
   double cmf = UseCMF ? CalcCMF(shift, h, l, c, v) : 0.0;
   double atr = UseATR ? GetATR(shift) : (h[shift] - l[shift]);
   
   // Calculate trend score
   int score = 0;
   
   // Price vs VIDYA (strongest signal)
   if(UseVIDYA)
   {
      if(c[shift] > vidya + atr * 0.3) score += 3;
      else if(c[shift] < vidya - atr * 0.3) score -= 3;
   }
   
   // MFI momentum
   if(UseMFI)
   {
      if(mfi > 55 && mfi < 75) score += 2;
      else if(mfi < 45 && mfi > 25) score -= 2;
   }
   
   // CMF confirmation
   if(UseCMF)
   {
      if(cmf > 0.1) score += 1;
      else if(cmf < -0.1) score -= 1;
   }
   
   // === STATE DETERMINATION ===
   
   // ENTRY signals (highest priority)
   if(score >= 5 && HasBullishPattern(shift, o, h, l, c))
      return ENTRY_BUY;
   if(score <= -5 && HasBearishPattern(shift, o, h, l, c))
      return ENTRY_SELL;
   
   // SPARK detection (volatility compression)
   if(UseATR)
   {
      double avgATR = 0;
      for(int i = shift; i < shift + 20; i++) avgATR += GetATR(i);
      avgATR /= 20;
      
      if(atr < avgATR * 0.6 && MathAbs(score) <= 2)
         return SPARK;
   }
   
   // TREND detection
   if(score >= 4) return TREND_UP;
   if(score <= -4) return TREND_DN;
   
   // PULLBACK (within existing trend)
   if(prevState == TREND_UP && score > 0) return PULLBACK;
   if(prevState == TREND_DN && score < 0) return PULLBACK;
   
   return NONE;
}

//+------------------------------------------------------------------+
//| Get MFI value                                                     |
//+------------------------------------------------------------------+
double GetMFI(int shift)
{
   if(!UseMFI || h_MFI == INVALID_HANDLE) return 50.0;
   
   double buf[]; ArraySetAsSeries(buf, true);
   if(CopyBuffer(h_MFI, 0, shift, 1, buf) <= 0) return 50.0;
   return buf[0];
}

//+------------------------------------------------------------------+
//| Get VIDYA value                                                   |
//+------------------------------------------------------------------+
double GetVIDYA(int shift)
{
   if(!UseVIDYA || h_VIDYA == INVALID_HANDLE) return SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   double buf[]; ArraySetAsSeries(buf, true);
   if(CopyBuffer(h_VIDYA, 0, shift, 1, buf) <= 0) return SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return buf[0];
}

//+------------------------------------------------------------------+
//| Get ATR value                                                     |
//+------------------------------------------------------------------+
double GetATR(int shift)
{
   if(!UseATR || h_ATR == INVALID_HANDLE) 
   {
      double high = iHigh(_Symbol, _Period, shift);
      double low = iLow(_Symbol, _Period, shift);
      return (high - low);
   }
   
   double buf[]; ArraySetAsSeries(buf, true);
   if(CopyBuffer(h_ATR, 0, shift, 1, buf) <= 0) return 0.0001;
   return buf[0];
}

//+------------------------------------------------------------------+
//| Calculate CMF (Chaikin Money Flow)                               |
//+------------------------------------------------------------------+
double CalcCMF(int shift, const double &h[], const double &l[], 
               const double &c[], const long &v[])
{
   if(!UseCMF) return 0.0;
   
   double mfv_sum = 0, vol_sum = 0;
   
   for(int i = shift; i < shift + CMF_Period; i++)
   {
      if(i >= ArraySize(h)) break;
      if(h[i] - l[i] == 0) continue;
      
      double mfm = ((c[i] - l[i]) - (h[i] - c[i])) / (h[i] - l[i]);
      double mfv = mfm * (double)v[i];
      
      mfv_sum += mfv;
      vol_sum += (double)v[i];
   }
   
   return (vol_sum != 0) ? (mfv_sum / vol_sum) : 0;
}

//+------------------------------------------------------------------+
//| Calculate CMF without arrays (for GUI update)                    |
//+------------------------------------------------------------------+
double CalcCMF_Simple(int shift)
{
   if(!UseCMF) return 0.0;
   
   double mfv_sum = 0, vol_sum = 0;
   
   for(int i = shift; i < shift + CMF_Period; i++)
   {
      double high = iHigh(_Symbol, _Period, i);
      double low = iLow(_Symbol, _Period, i);
      double close = iClose(_Symbol, _Period, i);
      long vol = iVolume(_Symbol, _Period, i);
      
      if(high - low == 0) continue;
      
      double mfm = ((close - low) - (high - close)) / (high - low);
      double mfv = mfm * (double)vol;
      
      mfv_sum += mfv;
      vol_sum += (double)vol;
   }
   
   return (vol_sum != 0) ? (mfv_sum / vol_sum) : 0;
}

//+------------------------------------------------------------------+
//| Check for bullish patterns                                        |
//+------------------------------------------------------------------+
bool HasBullishPattern(int shift, const double &o[], const double &h[], 
                       const double &l[], const double &c[])
{
   if(shift + 2 >= ArraySize(c)) return false;
   
   double body = MathAbs(c[shift] - o[shift]);
   double range = h[shift] - l[shift];
   
   // Hammer
   if(c[shift] > o[shift] && (h[shift] - c[shift]) < body * 0.3 && 
      (o[shift] - l[shift]) > body * 2.0)
      return true;
   
   // Bullish engulfing
   if(o[shift+1] > c[shift+1] && c[shift] > o[shift] && 
      c[shift] > o[shift+1] && o[shift] < c[shift+1])
      return true;
   
   // Morning star
   if(shift + 2 < ArraySize(c) && 
      o[shift+2] > c[shift+2] && c[shift] > o[shift] && 
      MathAbs(c[shift+1] - o[shift+1]) < body * 0.5)
      return true;
   
   return false;
}

//+------------------------------------------------------------------+
//| Check for bearish patterns                                        |
//+------------------------------------------------------------------+
bool HasBearishPattern(int shift, const double &o[], const double &h[], 
                       const double &l[], const double &c[])
{
   if(shift + 2 >= ArraySize(c)) return false;
   
   double body = MathAbs(c[shift] - o[shift]);
   double range = h[shift] - l[shift];
   
   // Shooting star
   if(o[shift] > c[shift] && (c[shift] - l[shift]) < body * 0.3 && 
      (h[shift] - o[shift]) > body * 2.0)
      return true;
   
   // Bearish engulfing
   if(c[shift+1] > o[shift+1] && o[shift] > c[shift] && 
      o[shift] > c[shift+1] && c[shift] < o[shift+1])
      return true;
   
   // Evening star
   if(shift + 2 < ArraySize(c) && 
      c[shift+2] > o[shift+2] && o[shift] > c[shift] && 
      MathAbs(c[shift+1] - o[shift+1]) < body * 0.5)
      return true;
   
   return false;
}

//+------------------------------------------------------------------+
//| Draw Pattern Label on Chart                                       |
//+------------------------------------------------------------------+
void DrawPatternLabel(int shift, const datetime &time[], const double &o[], 
                     const double &h[], const double &l[], const double &c[])
{
   if(shift >= ArraySize(c)) return;
   
   string pattern = "";
   color clr = clrNONE;
   bool isBullish = false;
   
   double body = MathAbs(c[shift] - o[shift]);
   double range = h[shift] - l[shift];
   if(range == 0) return;
   
   // === BULLISH PATTERNS ===
   
   // Hammer
   if(c[shift] > o[shift] && (h[shift] - c[shift]) < body * 0.3 && 
      (o[shift] - l[shift]) > body * 2.0)
   {
      pattern = "🔨 HAMMER";
      clr = clrLime;
      isBullish = true;
   }
   
   // Bullish engulfing
   if(shift + 1 < ArraySize(c) && pattern == "")
   {
      if(o[shift+1] > c[shift+1] && c[shift] > o[shift] && 
         c[shift] > o[shift+1] && o[shift] < c[shift+1])
      {
         pattern = "📈 BULLISH ENGULFING";
         clr = clrLime;
         isBullish = true;
      }
   }
   
   // Morning star
   if(shift + 2 < ArraySize(c) && pattern == "")
   {
      if(o[shift+2] > c[shift+2] && c[shift] > o[shift] && 
         MathAbs(c[shift+1] - o[shift+1]) < body * 0.5)
      {
         pattern = "⭐ MORNING STAR";
         clr = clrLime;
         isBullish = true;
      }
   }
   
   // === BEARISH PATTERNS ===
   
   // Shooting star
   if(o[shift] > c[shift] && (c[shift] - l[shift]) < body * 0.3 && 
      (h[shift] - o[shift]) > body * 2.0 && pattern == "")
   {
      pattern = "🌠 SHOOTING STAR";
      clr = clrRed;
      isBullish = false;
   }
   
   // Bearish engulfing
   if(shift + 1 < ArraySize(c) && pattern == "")
   {
      if(c[shift+1] > o[shift+1] && o[shift] > c[shift] && 
         o[shift] > c[shift+1] && c[shift] < o[shift+1])
      {
         pattern = "📉 BEARISH ENGULFING";
         clr = clrRed;
         isBullish = false;
      }
   }
   
   // Evening star
   if(shift + 2 < ArraySize(c) && pattern == "")
   {
      if(c[shift+2] > o[shift+2] && o[shift] > c[shift] && 
         MathAbs(c[shift+1] - o[shift+1]) < body * 0.5)
      {
         pattern = "🌙 EVENING STAR";
         clr = clrRed;
         isBullish = false;
      }
   }
   
   // Draw pattern label if found
   if(pattern != "")
   {
      string name = prefix+"Pattern_"+IntegerToString(shift)+"_"+TimeToString(time[shift]);
      
      double atr = GetATR(shift);
      double labelPrice = isBullish ? (l[shift] - atr * Pattern_ATR_Distance) : 
                                       (h[shift] + atr * Pattern_ATR_Distance);
      
      // Delete old object if exists
      if(ObjectFind(0, name) >= 0) ObjectDelete(0, name);
      
      // Create text label
      ObjectCreate(0, name, OBJ_TEXT, 0, time[shift], labelPrice);
      ObjectSetString(0, name, OBJPROP_TEXT, pattern);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, isBullish ? ANCHOR_TOP : ANCHOR_BOTTOM);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   }
}

//+------------------------------------------------------------------+
//| Create GUI - LARGE VERSION (500x650)                             |
//+------------------------------------------------------------------+
void CreateGUI()
{
   int x = 15;
   int y = 20;
   int width = 500;
   int row_height = 45;
   
   // === MAIN PANEL ===
   MakeBox(prefix+"MainPanel", x, y, width, 650, clrBlack, clrSilver, 2);
   
   // === HEADER ===
   y += 15;
   MakeLabel(prefix+"Title", x+10, y, "SMART STATE PRO v4.0", 16, clrAqua, true);
   y += 30;
   MakeLine(prefix+"Line1", x, y, width);
   
   // === MFI SECTION ===
   y += 15;
   MakeLabel(prefix+"MFI_Label", x+10, y, "CURRENT MONEY FLOW INDEX:", 11, clrWhite, false);
   MakeLabel(prefix+"MFI_Big", x+280, y-5, "50%", 28, clrLime, true);
   y += row_height;
   
   // MFI Status explanation
   MakeLabel(prefix+"MFI_Explain", x+10, y, "Above 80 = OVERBOUGHT (Caution) | Below 20 = OVERSOLD (Opportunity)", 9, clrGray, false);
   y += 30;
   
   // === MULTI-TIMEFRAME SECTION ===
   MakeLabel(prefix+"MTF_Label", x+10, y, "HIGHER TIMEFRAME ANALYSIS:", 11, clrWhite, false);
   y += 30;
   
   // H4 Box
   MakeBox(prefix+"Box_H4", x+20, y, 140, 65, clrGreen, clrWhite, 1);
   MakeLabel(prefix+"TF_H4", x+30, y+5, "H4 (4-Hour)", 10, clrWhite, true);
   MakeLabel(prefix+"Val_H4", x+30, y+25, "50", 18, clrWhite, true);
   MakeLabel(prefix+"Status_H4", x+30, y+47, "NEUTRAL", 8, clrGray, false);
   
   // D1 Box
   MakeBox(prefix+"Box_D1", x+180, y, 140, 65, clrGreen, clrWhite, 1);
   MakeLabel(prefix+"TF_D1", x+190, y+5, "D1 (Daily)", 10, clrWhite, true);
   MakeLabel(prefix+"Val_D1", x+190, y+25, "50", 18, clrWhite, true);
   MakeLabel(prefix+"Status_D1", x+190, y+47, "NEUTRAL", 8, clrGray, false);
   
   // W1 Box
   MakeBox(prefix+"Box_W1", x+340, y, 140, 65, clrGreen, clrWhite, 1);
   MakeLabel(prefix+"TF_W1", x+350, y+5, "W1 (Weekly)", 10, clrWhite, true);
   MakeLabel(prefix+"Val_W1", x+350, y+25, "50", 18, clrWhite, true);
   MakeLabel(prefix+"Status_W1", x+350, y+47, "NEUTRAL", 8, clrGray, false);
   
   y += 80;
   
   // MTF Explanation
   MakeLabel(prefix+"MTF_Explain", x+10, y, "GREEN = Trending | ORANGE = Caution | RED = Extreme (>75% or <25%)", 9, clrGray, false);
   y += 30;
   
   MakeLine(prefix+"Line2", x, y, width);
   y += 15;
   
   // === TREND POWER SECTION ===
   MakeLabel(prefix+"TP_Label", x+10, y, "TREND STRENGTH:", 11, clrWhite, false);
   y += 30;
   
   MakeLabel(prefix+"TP_H4", x+20, y, "H4: ▮▮▯▯▯", 12, clrGray, false);
   y += 25;
   MakeLabel(prefix+"TP_D1", x+20, y, "D1: ▮▮▯▯▯", 12, clrGray, false);
   y += 25;
   MakeLabel(prefix+"TP_W1", x+20, y, "W1: ▮▮▯▯▯", 12, clrGray, false);
   y += 35;
   
   MakeLabel(prefix+"TP_Explain", x+10, y, "5 bars = Strong Trend | 3 bars = Moderate | 1 bar = Weak", 9, clrGray, false);
   y += 30;
   
   MakeLine(prefix+"Line3", x, y, width);
   y += 15;
   
   // === MARKET CONDITIONS ===
   MakeLabel(prefix+"Cond_Label", x+10, y, "MARKET CONDITIONS:", 11, clrWhite, false);
   y += 30;
   
   MakeLabel(prefix+"Vol_Label", x+20, y, "Volatility:", 10, clrGray, false);
   MakeLabel(prefix+"Vol_Value", x+150, y, "NORMAL", 10, clrWhite, false);
   y += 25;
   
   MakeLabel(prefix+"Mom_Label", x+20, y, "Momentum:", 10, clrGray, false);
   MakeLabel(prefix+"Mom_Value", x+150, y, "NEUTRAL", 10, clrWhite, false);
   y += 25;
   
   MakeLabel(prefix+"Flow_Label", x+20, y, "Money Flow:", 10, clrGray, false);
   MakeLabel(prefix+"Flow_Value", x+150, y, "BALANCED", 10, clrWhite, false);
   y += 35;
   
   MakeLine(prefix+"Line4", x, y, width);
   y += 15;
   
   // === GUIDANCE SECTION ===
   MakeLabel(prefix+"Guide_Label", x+10, y, "TRADING GUIDANCE:", 11, clrWhite, false);
   y += 30;
   
   MakeBox(prefix+"GuideBox", x+10, y, width-20, 50, C'30,30,30', clrOrange, 1);
   MakeLabel(prefix+"Guide", x+20, y+15, "⏳ WATCHING FOR SETUPS...", 11, clrGray, false);
   y += 65;
}

//+------------------------------------------------------------------+
//| Helper: Create Box                                                |
//+------------------------------------------------------------------+
void MakeBox(string name, int x, int y, int w, int h, color bg, color border, int width)
{
   ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Helper: Create Label                                              |
//+------------------------------------------------------------------+
void MakeLabel(string name, int x, int y, string text, int size, color clr, bool bold)
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Helper: Create Line                                               |
//+------------------------------------------------------------------+
void MakeLine(string name, int x, int y, int width)
{
   ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 1);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrGray);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Update GUI                                                        |
//+------------------------------------------------------------------+
void UpdateGUI()
{
   // === UPDATE MAIN MFI ===
   double mfi = GetMFI(0);
   ObjectSetString(0, prefix+"MFI_Big", OBJPROP_TEXT, IntegerToString((int)mfi) + "%");
   
   color mfiClr = clrLime;
   if(mfi >= MFI_Overbought || mfi <= MFI_Oversold) mfiClr = clrRed;
   else if(mfi >= 65 || mfi <= 35) mfiClr = clrOrange;
   ObjectSetInteger(0, prefix+"MFI_Big", OBJPROP_COLOR, mfiClr);
   
   // === UPDATE MTF BOXES ===
   string tfs[] = {"H4", "D1", "W1"};
   ENUM_TIMEFRAMES periods[] = {PERIOD_H4, PERIOD_D1, PERIOD_W1};
   
   for(int i = 0; i < 3; i++)
   {
      int h = iMFI(_Symbol, periods[i], MFI_Period, VOLUME_TICK);
      if(h != INVALID_HANDLE)
      {
         double buf[]; ArraySetAsSeries(buf, true);
         if(CopyBuffer(h, 0, 0, 1, buf) > 0)
         {
            double tfMFI = buf[0];
            color boxClr = clrGreen;
            string status = "NEUTRAL";
            
            // Determine color and status with CLEAR explanations
            if(tfMFI >= 75)
            {
               boxClr = clrRed;
               status = "OVERBOUGHT 75%+";
            }
            else if(tfMFI <= 25)
            {
               boxClr = clrRed;
               status = "OVERSOLD <25%";
            }
            else if(tfMFI >= 60)
            {
               boxClr = clrOrange;
               status = "BULLISH 60-75%";
            }
            else if(tfMFI <= 40)
            {
               boxClr = clrOrange;
               status = "BEARISH 25-40%";
            }
            else
            {
               boxClr = clrGreen;
               status = "NEUTRAL 40-60%";
            }
            
            ObjectSetInteger(0, prefix+"Box_"+tfs[i], OBJPROP_BGCOLOR, boxClr);
            ObjectSetString(0, prefix+"Val_"+tfs[i], OBJPROP_TEXT, IntegerToString((int)tfMFI));
            ObjectSetString(0, prefix+"Status_"+tfs[i], OBJPROP_TEXT, status);
            
            // Update text color based on background
            color txtClr = (boxClr == clrGreen) ? clrWhite : clrWhite;
            ObjectSetInteger(0, prefix+"Val_"+tfs[i], OBJPROP_COLOR, txtClr);
         }
         IndicatorRelease(h);
      }
   }
   
   // === UPDATE TREND POWER BARS ===
   UpdateTrendPower("H4", PERIOD_H4);
   UpdateTrendPower("D1", PERIOD_D1);
   UpdateTrendPower("W1", PERIOD_W1);
   
   // === UPDATE MARKET CONDITIONS ===
   double atr = GetATR(0);
   double avgATR = 0;
   for(int i = 0; i < 20; i++) avgATR += GetATR(i);
   avgATR /= 20;
   
   string volStatus = "NORMAL";
   color volClr = clrWhite;
   if(atr > avgATR * 1.5) { volStatus = "HIGH"; volClr = clrOrange; }
   else if(atr < avgATR * 0.6) { volStatus = "LOW"; volClr = clrYellow; }
   ObjectSetString(0, prefix+"Vol_Value", OBJPROP_TEXT, volStatus);
   ObjectSetInteger(0, prefix+"Vol_Value", OBJPROP_COLOR, volClr);
   
   // Momentum
   string momStatus = "NEUTRAL";
   color momClr = clrWhite;
   if(mfi > 60) { momStatus = "BULLISH"; momClr = clrLime; }
   else if(mfi < 40) { momStatus = "BEARISH"; momClr = clrRed; }
   ObjectSetString(0, prefix+"Mom_Value", OBJPROP_TEXT, momStatus);
   ObjectSetInteger(0, prefix+"Mom_Value", OBJPROP_COLOR, momClr);
   
   // Money Flow
   double cmf = CalcCMF_Simple(0);
   string flowStatus = "BALANCED";
   color flowClr = clrWhite;
   if(cmf > 0.15) { flowStatus = "STRONG IN"; flowClr = clrLime; }
   else if(cmf < -0.15) { flowStatus = "STRONG OUT"; flowClr = clrRed; }
   ObjectSetString(0, prefix+"Flow_Value", OBJPROP_TEXT, flowStatus);
   ObjectSetInteger(0, prefix+"Flow_Value", OBJPROP_COLOR, flowClr);
   
   // === UPDATE GUIDANCE ===
   string guide = "";
   color guideClr = clrGray;
   color guideBG = C'30,30,30';
   
   if(setupCount > 0 && !activeSetups[0].confirmed)
   {
      guide = "🟠 SETUP DEVELOPING - MONITOR CLOSELY";
      guideClr = clrOrange;
      guideBG = C'50,30,0';
   }
   else if(setupCount > 0 && activeSetups[0].confirmed)
   {
      guide = "✅ SETUP CONFIRMED - ENTRY SIGNAL ACTIVE!";
      guideClr = clrLime;
      guideBG = C'0,50,0';
   }
   else if(currentState == SPARK)
   {
      guide = "⚡ SPARK DETECTED - PREPARE FOR MOVE!";
      guideClr = clrYellow;
      guideBG = C'50,50,0';
   }
   else if(currentState == ENTRY_BUY)
   {
      guide = "🚀 BUY SIGNAL - TAKE LONG POSITION NOW!";
      guideClr = clrLime;
      guideBG = C'0,50,0';
   }
   else if(currentState == ENTRY_SELL)
   {
      guide = "📉 SELL SIGNAL - TAKE SHORT POSITION NOW!";
      guideClr = clrRed;
      guideBG = C'50,0,0';
   }
   else
   {
      guide = "⏳ WATCHING FOR SETUPS...";
      guideClr = clrGray;
      guideBG = C'30,30,30';
   }
   
   ObjectSetString(0, prefix+"Guide", OBJPROP_TEXT, guide);
   ObjectSetInteger(0, prefix+"Guide", OBJPROP_COLOR, guideClr);
   ObjectSetInteger(0, prefix+"GuideBox", OBJPROP_BGCOLOR, guideBG);
}

//+------------------------------------------------------------------+
//| Update Trend Power for specific timeframe                         |
//+------------------------------------------------------------------+
void UpdateTrendPower(string tf, ENUM_TIMEFRAMES period)
{
   int score = 0;
   
   // Get values for this timeframe
   int h_mfi = iMFI(_Symbol, period, MFI_Period, VOLUME_TICK);
   int h_vidya = iVIDyA(_Symbol, period, 9, 12, 0, PRICE_CLOSE);
   
   if(h_mfi != INVALID_HANDLE && h_vidya != INVALID_HANDLE)
   {
      double mfi_buf[], vidya_buf[];
      ArraySetAsSeries(mfi_buf, true);
      ArraySetAsSeries(vidya_buf, true);
      
      if(CopyBuffer(h_mfi, 0, 0, 1, mfi_buf) > 0 && CopyBuffer(h_vidya, 0, 0, 1, vidya_buf) > 0)
      {
         double close = iClose(_Symbol, period, 0);
         double mfi = mfi_buf[0];
         double vidya = vidya_buf[0];
         double atr = iATR(_Symbol, period, ATR_Period);
         
         // Calculate score
         if(close > vidya + atr * 0.3) score += 3;
         else if(close < vidya - atr * 0.3) score -= 3;
         if(mfi > 55 && mfi < 75) score += 2;
         else if(mfi < 45 && mfi > 25) score -= 2;
      }
      
      IndicatorRelease(h_mfi);
      IndicatorRelease(h_vidya);
   }
   
   // Determine bars and color
   string bars = "";
   color barClr = clrGray;
   
   if(score >= 4) { bars = "▮▮▮▮▮"; barClr = clrLime; }
   else if(score >= 2) { bars = "▮▮▮▮▯"; barClr = clrLime; }
   else if(score >= 1) { bars = "▮▮▮▯▯"; barClr = clrGray; }
   else if(score <= -4) { bars = "▮▮▮▮▮"; barClr = clrRed; }
   else if(score <= -2) { bars = "▮▮▮▮▯"; barClr = clrRed; }
   else { bars = "▮▮▯▯▯"; barClr = clrGray; }
   
   ObjectSetString(0, prefix+"TP_"+tf, OBJPROP_TEXT, tf + ": " + bars);
   ObjectSetInteger(0, prefix+"TP_"+tf, OBJPROP_COLOR, barClr);
}

//+------------------------------------------------------------------+
//| Create State Display (BELOW GUI)                                  |
//+------------------------------------------------------------------+
void CreateStateDisplay()
{
   MakeLabel(prefix+"State", 15, 690, "STATE: ANALYZING...", 13, clrWhite, true);
}

//+------------------------------------------------------------------+
//| Update State Display                                              |
//+------------------------------------------------------------------+
void UpdateStateDisplay()
{
   string txt = "";
   color clr = clrGray;
   
   switch(currentState)
   {
      case TREND_UP:   txt = "TREND ↗ BULLISH MOMENTUM";    clr = clrLime;   break;
      case TREND_DN:   txt = "TREND ↘ BEARISH MOMENTUM";    clr = clrRed;    break;
      case PULLBACK:   txt = "PULLBACK - TREND CORRECTION";  clr = clrOrange; break;
      case SPARK:      txt = "⚡ SPARK - COMPRESSION DETECTED!"; clr = clrYellow; break;
      case ENTRY_BUY:  txt = "🚀 ENTRY BUY - TAKE LONG NOW!";    clr = clrLime;   break;
      case ENTRY_SELL: txt = "📉 ENTRY SELL - TAKE SHORT NOW!";  clr = clrRed;    break;
      default:         txt = "STATE: NEUTRAL - WATCHING...";     clr = clrGray;   break;
   }
   
   ObjectSetString(0, prefix+"State", OBJPROP_TEXT, txt);
   ObjectSetInteger(0, prefix+"State", OBJPROP_COLOR, clr);
}

//+------------------------------------------------------------------+
//| Manage Amber Lines                                                |
//+------------------------------------------------------------------+
void ManageAmberLines(const datetime &time[], const double &high[], const double &low[])
{
   // Create new amber line on Spark
   if(currentState == SPARK && prevState != SPARK)
   {
      if(setupCount < 10)
      {
         activeSetups[setupCount].time = time[0];
         activeSetups[setupCount].barsActive = 0;
         activeSetups[setupCount].confirmed = false;
         activeSetups[setupCount].failed = false;
         
         // Determine direction
         double mfi = GetMFI(0);
         activeSetups[setupCount].isBullish = (mfi < 50);
         
         // Calculate price
         double atr = GetATR(0);
         if(activeSetups[setupCount].isBullish)
         {
            int lowIdx = ArrayMinimum(low, 0, 20);
            activeSetups[setupCount].price = low[lowIdx] - (atr * Amber_ATR_Distance);
         }
         else
         {
            int highIdx = ArrayMaximum(high, 0, 20);
            activeSetups[setupCount].price = high[highIdx] + (atr * Amber_ATR_Distance);
         }
         
         // Draw line
         string name = prefix+"Amber_"+IntegerToString(setupCount);
         ObjectCreate(0, name, OBJ_TREND, 0, time[0], activeSetups[setupCount].price,
                     time[0] + PeriodSeconds(_Period) * 50, activeSetups[setupCount].price);
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrOrange);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
         ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
         
         setupCount++;
      }
   }
   
   // Update existing setups
   for(int i = 0; i < setupCount; i++)
   {
      if(activeSetups[i].failed) continue;
      
      activeSetups[i].barsActive++;
      
      // Check for confirmation (entry signal)
      if((currentState == ENTRY_BUY && activeSetups[i].isBullish) ||
         (currentState == ENTRY_SELL && !activeSetups[i].isBullish))
      {
         activeSetups[i].confirmed = true;
         string name = prefix+"Amber_"+IntegerToString(i);
         ObjectSetInteger(0, name, OBJPROP_COLOR, activeSetups[i].isBullish ? clrLime : clrRed);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
      }
      
      // Check for failure (timeout)
      if(activeSetups[i].barsActive > Amber_TimeoutBars && !activeSetups[i].confirmed)
      {
         activeSetups[i].failed = true;
         string name = prefix+"Amber_"+IntegerToString(i);
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrGray);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
      }
   }
}

//+------------------------------------------------------------------+
//| Send Alert                                                        |
//+------------------------------------------------------------------+
void SendStateAlert()
{
   if(currentState == SPARK && Alert_OnSpark)
   {
      Alert("⚡ SPARK on ", _Symbol, " ", EnumToString(_Period), " - Setup developing!");
      PlaySound("alert.wav");
   }
   
   if((currentState == ENTRY_BUY || currentState == ENTRY_SELL) && Alert_OnEntry)
   {
      string dir = (currentState == ENTRY_BUY) ? "BUY" : "SELL";
      Alert("🚀 ENTRY ", dir, " on ", _Symbol, " ", EnumToString(_Period), " - TAKE THE TRADE!");
      PlaySound("alert2.wav");
   }
}
//+------------------------------------------------------------------+
