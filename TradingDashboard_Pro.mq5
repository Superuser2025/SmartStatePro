//+------------------------------------------------------------------+
//|                                          TradingDashboard_Pro.mq5 |
//|                                     Professional Trading Dashboard |
//|                         Tracks all trades across multiple algorithms |
//+------------------------------------------------------------------+
#property copyright "SmartStatePro"
#property version   "1.00"
#property description "Professional Trading Dashboard - Multi-Algorithm Trade Tracker"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//--- Input Parameters
input group "=== Dashboard Settings ==="
input int      DashboardX = 10;              // Dashboard X Position
input int      DashboardY = 30;              // Dashboard Y Position
input int      DashboardWidth = 450;         // Dashboard Width
input bool     ShowDetailedStats = true;     // Show Detailed Statistics
input bool     ShowAlgoBreakdown = true;     // Show Algorithm Breakdown
input color    ProfitColor = clrLime;        // Profit Color
input color    LossColor = clrRed;           // Loss Color
input color    NeutralColor = clrGray;       // Neutral Color

input group "=== Algorithm 1: SmartState Pro ==="
input bool     Algo1_Enabled = true;         // Enable SmartState Algorithm
input double   Algo1_LotSize = 0.1;          // Lot Size
input int      Algo1_StopLoss = 50;          // Stop Loss (pips)
input int      Algo1_TakeProfit = 100;       // Take Profit (pips)
input int      Algo1_MFI_Period = 14;        // MFI Period
input int      Algo1_VIDYA_Period = 20;      // VIDYA Period

input group "=== Algorithm 2: Trend Following ==="
input bool     Algo2_Enabled = true;         // Enable Trend Following
input double   Algo2_LotSize = 0.1;          // Lot Size
input int      Algo2_StopLoss = 100;         // Stop Loss (pips)
input int      Algo2_TakeProfit = 200;       // Take Profit (pips)
input int      Algo2_MA_Fast = 20;           // Fast MA Period
input int      Algo2_MA_Slow = 50;           // Slow MA Period

input group "=== Algorithm 3: Mean Reversion ==="
input bool     Algo3_Enabled = true;         // Enable Mean Reversion
input double   Algo3_LotSize = 0.1;          // Lot Size
input int      Algo3_StopLoss = 30;          // Stop Loss (pips)
input int      Algo3_TakeProfit = 60;        // Take Profit (pips)
input int      Algo3_BB_Period = 20;         // Bollinger Bands Period
input double   Algo3_BB_Deviation = 2.0;     // BB Deviation

input group "=== Risk Management ==="
input double   MaxRiskPercent = 2.0;         // Max Risk Per Trade (%)
input double   MaxDailyLoss = 5.0;           // Max Daily Loss (%)
input int      MaxOpenTrades = 10;           // Max Open Trades
input bool     UseTrailingStop = true;       // Use Trailing Stop
input int      TrailingStop = 30;            // Trailing Stop (pips)

//--- Trading objects
CTrade trade;
CPositionInfo positionInfo;
COrderInfo orderInfo;
CAccountInfo accountInfo;
CSymbolInfo symbolInfo;

//--- Algorithm identification
enum ALGO_TYPE {
    ALGO_SMARTSTATE = 1,
    ALGO_TREND = 2,
    ALGO_MEANREV = 3
};

//--- Trade structure
struct TradeRecord {
    ulong    ticket;
    datetime openTime;
    datetime closeTime;
    string   symbol;
    int      algoType;
    string   algoName;
    double   volume;
    double   openPrice;
    double   closePrice;
    double   sl;
    double   tp;
    double   profit;
    double   commission;
    double   swap;
    double   netProfit;
    bool     isClosed;
    ENUM_POSITION_TYPE type;
};

//--- Performance metrics structure
struct AlgoPerformance {
    string   name;
    int      totalTrades;
    int      winningTrades;
    int      losingTrades;
    double   totalProfit;
    double   totalLoss;
    double   netProfit;
    double   winRate;
    double   profitFactor;
    double   avgWin;
    double   avgLoss;
    double   largestWin;
    double   largestLoss;
    double   maxDrawdown;
    int      currentStreak;
    int      maxWinStreak;
    int      maxLossStreak;
};

struct OverallPerformance {
    double   startBalance;
    double   currentBalance;
    double   currentEquity;
    double   totalProfit;
    double   totalLoss;
    double   netProfit;
    double   returnPercent;
    int      totalTrades;
    int      winningTrades;
    int      losingTrades;
    double   winRate;
    double   profitFactor;
    double   avgTradeProfit;
    double   bestTrade;
    double   worstTrade;
    double   maxDrawdown;
    double   currentDrawdown;
    double   sharpeRatio;
    double   dailyProfit;
    double   weeklyProfit;
    double   monthlyProfit;
    int      openPositions;
    double   openPL;
};

//--- Global variables
TradeRecord trades[];
AlgoPerformance algoStats[3];
OverallPerformance overallStats;
double startingBalance;
double sessionStartBalance;
datetime lastUpdateTime;
datetime sessionStartTime;
int totalTradesAtStart;

//--- Indicator handles
int handleMFI, handleVIDYA, handleMA_Fast, handleMA_Slow, handleBB;

//--- Colors
color COLOR_HEADER = clrDodgerBlue;
color COLOR_SECTION = clrDarkSlateGray;
color COLOR_TEXT = clrWhite;
color COLOR_LABEL = clrLightGray;

//+------------------------------------------------------------------+
//| Expert initialization function                                     |
//+------------------------------------------------------------------+
int OnInit() {
    Print("=== Initializing Professional Trading Dashboard ===");

    //--- Initialize balance tracking
    startingBalance = accountInfo.Balance();
    sessionStartBalance = accountInfo.Balance();
    sessionStartTime = TimeCurrent();
    lastUpdateTime = 0;

    //--- Initialize algorithm names
    algoStats[0].name = "SmartState Pro";
    algoStats[1].name = "Trend Following";
    algoStats[2].name = "Mean Reversion";

    //--- Create indicator handles
    if(Algo1_Enabled) {
        handleMFI = iMFI(_Symbol, PERIOD_CURRENT, Algo1_MFI_Period, VOLUME_TICK);
        handleVIDYA = iVIDyA(_Symbol, PERIOD_CURRENT, Algo1_VIDYA_Period, 12, 0, PRICE_CLOSE);
        if(handleMFI == INVALID_HANDLE || handleVIDYA == INVALID_HANDLE) {
            Print("Error creating SmartState indicators");
            return INIT_FAILED;
        }
    }

    if(Algo2_Enabled) {
        handleMA_Fast = iMA(_Symbol, PERIOD_CURRENT, Algo2_MA_Fast, 0, MODE_EMA, PRICE_CLOSE);
        handleMA_Slow = iMA(_Symbol, PERIOD_CURRENT, Algo2_MA_Slow, 0, MODE_EMA, PRICE_CLOSE);
        if(handleMA_Fast == INVALID_HANDLE || handleMA_Slow == INVALID_HANDLE) {
            Print("Error creating Trend Following indicators");
            return INIT_FAILED;
        }
    }

    if(Algo3_Enabled) {
        handleBB = iBands(_Symbol, PERIOD_CURRENT, Algo3_BB_Period, 0, Algo3_BB_Deviation, PRICE_CLOSE);
        if(handleBB == INVALID_HANDLE) {
            Print("Error creating Mean Reversion indicators");
            return INIT_FAILED;
        }
    }

    //--- Load existing trades
    LoadTradeHistory();
    CalculateStatistics();

    //--- Create dashboard
    CreateDashboard();

    //--- Set timer for updates (every second)
    EventSetTimer(1);

    Print("Dashboard initialized successfully. Tracking ", ArraySize(trades), " historical trades");
    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
    EventKillTimer();
    DeleteDashboard();

    //--- Release indicator handles
    if(handleMFI != INVALID_HANDLE) IndicatorRelease(handleMFI);
    if(handleVIDYA != INVALID_HANDLE) IndicatorRelease(handleVIDYA);
    if(handleMA_Fast != INVALID_HANDLE) IndicatorRelease(handleMA_Fast);
    if(handleMA_Slow != INVALID_HANDLE) IndicatorRelease(handleMA_Slow);
    if(handleBB != INVALID_HANDLE) IndicatorRelease(handleBB);

    Print("Trading Dashboard stopped. Total trades tracked: ", ArraySize(trades));
}

//+------------------------------------------------------------------+
//| Expert tick function                                               |
//+------------------------------------------------------------------+
void OnTick() {
    //--- Update trailing stops
    if(UseTrailingStop) {
        ManageTrailingStops();
    }

    //--- Check risk management
    if(!CheckRiskManagement()) {
        return;
    }

    //--- Execute algorithms
    if(Algo1_Enabled) {
        ExecuteSmartStateAlgo();
    }

    if(Algo2_Enabled) {
        ExecuteTrendFollowingAlgo();
    }

    if(Algo3_Enabled) {
        ExecuteMeanReversionAlgo();
    }
}

//+------------------------------------------------------------------+
//| Timer function                                                     |
//+------------------------------------------------------------------+
void OnTimer() {
    //--- Update trade tracking
    UpdateTradeTracking();

    //--- Calculate statistics
    CalculateStatistics();

    //--- Update dashboard
    UpdateDashboard();

    lastUpdateTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Load trade history                                                |
//+------------------------------------------------------------------+
void LoadTradeHistory() {
    ArrayResize(trades, 0);

    //--- Load closed trades from history
    datetime from = iTime(_Symbol, PERIOD_D1, 365); // Last year
    datetime to = TimeCurrent();
    HistorySelect(from, to);

    int total = HistoryDealsTotal();
    for(int i = 0; i < total; i++) {
        ulong ticket = HistoryDealGetTicket(i);
        if(ticket > 0) {
            if(HistoryDealGetInteger(ticket, DEAL_ENTRY) == DEAL_ENTRY_OUT) {
                AddClosedTradeFromHistory(ticket);
            }
        }
    }

    //--- Load open positions
    int totalPos = PositionsTotal();
    for(int i = 0; i < totalPos; i++) {
        ulong ticket = PositionGetTicket(i);
        if(ticket > 0) {
            AddOpenPosition(ticket);
        }
    }

    totalTradesAtStart = ArraySize(trades);
}

//+------------------------------------------------------------------+
//| Add closed trade from history                                     |
//+------------------------------------------------------------------+
void AddClosedTradeFromHistory(ulong ticket) {
    int size = ArraySize(trades);
    ArrayResize(trades, size + 1);

    trades[size].ticket = ticket;
    trades[size].closeTime = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
    trades[size].symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
    trades[size].volume = HistoryDealGetDouble(ticket, DEAL_VOLUME);
    trades[size].closePrice = HistoryDealGetDouble(ticket, DEAL_PRICE);
    trades[size].profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
    trades[size].commission = HistoryDealGetDouble(ticket, DEAL_COMMISSION);
    trades[size].swap = HistoryDealGetDouble(ticket, DEAL_SWAP);
    trades[size].netProfit = trades[size].profit + trades[size].commission + trades[size].swap;
    trades[size].isClosed = true;
    trades[size].type = (ENUM_POSITION_TYPE)HistoryDealGetInteger(ticket, DEAL_TYPE);

    //--- Try to identify algorithm (from comment or magic number)
    long magic = HistoryDealGetInteger(ticket, DEAL_MAGIC);
    trades[size].algoType = (int)(magic % 10); // Last digit identifies algo
    if(trades[size].algoType < 1 || trades[size].algoType > 3) {
        trades[size].algoType = 1; // Default to SmartState
    }
    trades[size].algoName = algoStats[trades[size].algoType - 1].name;
}

//+------------------------------------------------------------------+
//| Add open position                                                 |
//+------------------------------------------------------------------+
void AddOpenPosition(ulong ticket) {
    if(!positionInfo.SelectByTicket(ticket)) return;

    int size = ArraySize(trades);
    ArrayResize(trades, size + 1);

    trades[size].ticket = ticket;
    trades[size].openTime = (datetime)positionInfo.Time();
    trades[size].symbol = positionInfo.Symbol();
    trades[size].volume = positionInfo.Volume();
    trades[size].openPrice = positionInfo.PriceOpen();
    trades[size].sl = positionInfo.StopLoss();
    trades[size].tp = positionInfo.TakeProfit();
    trades[size].profit = positionInfo.Profit();
    trades[size].commission = positionInfo.Commission();
    trades[size].swap = positionInfo.Swap();
    trades[size].netProfit = trades[size].profit + trades[size].commission + trades[size].swap;
    trades[size].isClosed = false;
    trades[size].type = (ENUM_POSITION_TYPE)positionInfo.PositionType();

    //--- Identify algorithm from magic number
    long magic = positionInfo.Magic();
    trades[size].algoType = (int)(magic % 10);
    if(trades[size].algoType < 1 || trades[size].algoType > 3) {
        trades[size].algoType = 1;
    }
    trades[size].algoName = algoStats[trades[size].algoType - 1].name;
}

//+------------------------------------------------------------------+
//| Update trade tracking                                             |
//+------------------------------------------------------------------+
void UpdateTradeTracking() {
    //--- Update existing open positions
    for(int i = 0; i < ArraySize(trades); i++) {
        if(!trades[i].isClosed) {
            if(positionInfo.SelectByTicket(trades[i].ticket)) {
                //--- Position still open, update P&L
                trades[i].profit = positionInfo.Profit();
                trades[i].commission = positionInfo.Commission();
                trades[i].swap = positionInfo.Swap();
                trades[i].netProfit = trades[i].profit + trades[i].commission + trades[i].swap;
            } else {
                //--- Position closed, update from history
                HistorySelectByPosition(trades[i].ticket);
                int deals = HistoryDealsTotal();
                for(int j = 0; j < deals; j++) {
                    ulong dealTicket = HistoryDealGetTicket(j);
                    if(HistoryDealGetInteger(dealTicket, DEAL_ENTRY) == DEAL_ENTRY_OUT) {
                        trades[i].closeTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);
                        trades[i].closePrice = HistoryDealGetDouble(dealTicket, DEAL_PRICE);
                        trades[i].profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
                        trades[i].commission = HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
                        trades[i].swap = HistoryDealGetDouble(dealTicket, DEAL_SWAP);
                        trades[i].netProfit = trades[i].profit + trades[i].commission + trades[i].swap;
                        trades[i].isClosed = true;
                        break;
                    }
                }
            }
        }
    }

    //--- Check for new positions
    int totalPos = PositionsTotal();
    for(int i = 0; i < totalPos; i++) {
        ulong ticket = PositionGetTicket(i);
        if(ticket > 0) {
            bool found = false;
            for(int j = 0; j < ArraySize(trades); j++) {
                if(trades[j].ticket == ticket) {
                    found = true;
                    break;
                }
            }
            if(!found) {
                AddOpenPosition(ticket);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Calculate statistics                                              |
//+------------------------------------------------------------------+
void CalculateStatistics() {
    //--- Reset statistics
    for(int i = 0; i < 3; i++) {
        algoStats[i].totalTrades = 0;
        algoStats[i].winningTrades = 0;
        algoStats[i].losingTrades = 0;
        algoStats[i].totalProfit = 0;
        algoStats[i].totalLoss = 0;
        algoStats[i].netProfit = 0;
        algoStats[i].largestWin = 0;
        algoStats[i].largestLoss = 0;
        algoStats[i].currentStreak = 0;
        algoStats[i].maxWinStreak = 0;
        algoStats[i].maxLossStreak = 0;
    }

    //--- Calculate per-algorithm statistics
    for(int i = 0; i < ArraySize(trades); i++) {
        if(trades[i].isClosed) {
            int algoIdx = trades[i].algoType - 1;
            if(algoIdx < 0 || algoIdx > 2) continue;

            algoStats[algoIdx].totalTrades++;

            if(trades[i].netProfit > 0) {
                algoStats[algoIdx].winningTrades++;
                algoStats[algoIdx].totalProfit += trades[i].netProfit;
                if(trades[i].netProfit > algoStats[algoIdx].largestWin) {
                    algoStats[algoIdx].largestWin = trades[i].netProfit;
                }
            } else if(trades[i].netProfit < 0) {
                algoStats[algoIdx].losingTrades++;
                algoStats[algoIdx].totalLoss += MathAbs(trades[i].netProfit);
                if(MathAbs(trades[i].netProfit) > algoStats[algoIdx].largestLoss) {
                    algoStats[algoIdx].largestLoss = MathAbs(trades[i].netProfit);
                }
            }

            algoStats[algoIdx].netProfit += trades[i].netProfit;
        }
    }

    //--- Calculate derived metrics for each algo
    for(int i = 0; i < 3; i++) {
        if(algoStats[i].totalTrades > 0) {
            algoStats[i].winRate = (double)algoStats[i].winningTrades / algoStats[i].totalTrades * 100.0;
        }

        if(algoStats[i].winningTrades > 0) {
            algoStats[i].avgWin = algoStats[i].totalProfit / algoStats[i].winningTrades;
        }

        if(algoStats[i].losingTrades > 0) {
            algoStats[i].avgLoss = algoStats[i].totalLoss / algoStats[i].losingTrades;
        }

        if(algoStats[i].totalLoss > 0) {
            algoStats[i].profitFactor = algoStats[i].totalProfit / algoStats[i].totalLoss;
        } else if(algoStats[i].totalProfit > 0) {
            algoStats[i].profitFactor = 999.99; // Infinite
        }
    }

    //--- Calculate overall statistics
    overallStats.currentBalance = accountInfo.Balance();
    overallStats.currentEquity = accountInfo.Equity();
    overallStats.totalTrades = 0;
    overallStats.winningTrades = 0;
    overallStats.losingTrades = 0;
    overallStats.totalProfit = 0;
    overallStats.totalLoss = 0;
    overallStats.bestTrade = 0;
    overallStats.worstTrade = 0;
    overallStats.openPositions = 0;
    overallStats.openPL = 0;
    overallStats.dailyProfit = 0;
    overallStats.weeklyProfit = 0;
    overallStats.monthlyProfit = 0;

    datetime now = TimeCurrent();
    datetime dayStart = now - (now % 86400);
    datetime weekStart = now - (now % 604800);
    datetime monthStart = now - (now % 2592000);

    for(int i = 0; i < ArraySize(trades); i++) {
        if(trades[i].isClosed) {
            overallStats.totalTrades++;

            if(trades[i].netProfit > 0) {
                overallStats.winningTrades++;
                overallStats.totalProfit += trades[i].netProfit;
                if(trades[i].netProfit > overallStats.bestTrade) {
                    overallStats.bestTrade = trades[i].netProfit;
                }
            } else if(trades[i].netProfit < 0) {
                overallStats.losingTrades++;
                overallStats.totalLoss += MathAbs(trades[i].netProfit);
                if(trades[i].netProfit < overallStats.worstTrade) {
                    overallStats.worstTrade = trades[i].netProfit;
                }
            }

            //--- Period profits
            if(trades[i].closeTime >= dayStart) {
                overallStats.dailyProfit += trades[i].netProfit;
            }
            if(trades[i].closeTime >= weekStart) {
                overallStats.weeklyProfit += trades[i].netProfit;
            }
            if(trades[i].closeTime >= monthStart) {
                overallStats.monthlyProfit += trades[i].netProfit;
            }
        } else {
            //--- Open position
            overallStats.openPositions++;
            overallStats.openPL += trades[i].netProfit;
        }
    }

    overallStats.netProfit = overallStats.totalProfit - overallStats.totalLoss;

    if(overallStats.totalTrades > 0) {
        overallStats.winRate = (double)overallStats.winningTrades / overallStats.totalTrades * 100.0;
        overallStats.avgTradeProfit = overallStats.netProfit / overallStats.totalTrades;
    }

    if(overallStats.totalLoss > 0) {
        overallStats.profitFactor = overallStats.totalProfit / overallStats.totalLoss;
    } else if(overallStats.totalProfit > 0) {
        overallStats.profitFactor = 999.99;
    }

    if(startingBalance > 0) {
        overallStats.returnPercent = (overallStats.currentBalance - startingBalance) / startingBalance * 100.0;
    }

    //--- Calculate drawdown
    double peak = startingBalance;
    overallStats.maxDrawdown = 0;
    for(int i = 0; i < ArraySize(trades); i++) {
        if(trades[i].isClosed) {
            double equity = startingBalance;
            for(int j = 0; j <= i; j++) {
                if(trades[j].isClosed) {
                    equity += trades[j].netProfit;
                }
            }
            if(equity > peak) peak = equity;
            double dd = (peak - equity) / peak * 100.0;
            if(dd > overallStats.maxDrawdown) {
                overallStats.maxDrawdown = dd;
            }
        }
    }

    overallStats.currentDrawdown = 0;
    if(overallStats.currentEquity < peak) {
        overallStats.currentDrawdown = (peak - overallStats.currentEquity) / peak * 100.0;
    }
}

//+------------------------------------------------------------------+
//| Create dashboard                                                  |
//+------------------------------------------------------------------+
void CreateDashboard() {
    int yPos = DashboardY;

    //--- Main container
    CreateLabel("Dashboard_Header", DashboardX, yPos, "═══ PROFESSIONAL TRADING DASHBOARD ═══", COLOR_HEADER, 12, "Arial Black");
    yPos += 25;

    //--- Account section
    CreateLabel("Dashboard_AccountHeader", DashboardX, yPos, "ACCOUNT OVERVIEW", COLOR_HEADER, 10, "Arial Bold");
    yPos += 20;
    CreateLabel("Dashboard_Balance", DashboardX + 5, yPos, "Balance:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_BalanceVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_Equity", DashboardX + 5, yPos, "Equity:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_EquityVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_Margin", DashboardX + 5, yPos, "Free Margin:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_MarginVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_ProfitToday", DashboardX + 5, yPos, "Today's P&L:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_ProfitTodayVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 25;

    //--- Performance section
    CreateLabel("Dashboard_PerfHeader", DashboardX, yPos, "OVERALL PERFORMANCE", COLOR_HEADER, 10, "Arial Bold");
    yPos += 20;
    CreateLabel("Dashboard_TotalTrades", DashboardX + 5, yPos, "Total Trades:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_TotalTradesVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_WinRate", DashboardX + 5, yPos, "Win Rate:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_WinRateVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_ProfitFactor", DashboardX + 5, yPos, "Profit Factor:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_ProfitFactorVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_NetProfit", DashboardX + 5, yPos, "Net Profit:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_NetProfitVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_AvgTrade", DashboardX + 5, yPos, "Avg Trade:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_AvgTradeVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_MaxDD", DashboardX + 5, yPos, "Max Drawdown:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_MaxDDVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 25;

    //--- Open positions section
    CreateLabel("Dashboard_OpenHeader", DashboardX, yPos, "OPEN POSITIONS", COLOR_HEADER, 10, "Arial Bold");
    yPos += 20;
    CreateLabel("Dashboard_OpenCount", DashboardX + 5, yPos, "Active Trades:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_OpenCountVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 18;
    CreateLabel("Dashboard_OpenPL", DashboardX + 5, yPos, "Open P&L:", COLOR_LABEL, 9);
    CreateLabel("Dashboard_OpenPLVal", DashboardX + 150, yPos, "", COLOR_TEXT, 9);
    yPos += 25;

    //--- Algorithm breakdown section
    CreateLabel("Dashboard_AlgoHeader", DashboardX, yPos, "ALGORITHM BREAKDOWN", COLOR_HEADER, 10, "Arial Bold");
    yPos += 20;

    for(int i = 0; i < 3; i++) {
        string prefix = "Dashboard_Algo" + IntegerToString(i + 1);
        CreateLabel(prefix + "_Name", DashboardX + 5, yPos, algoStats[i].name + ":", clrYellow, 9, "Arial Bold");
        yPos += 18;
        CreateLabel(prefix + "_Trades", DashboardX + 10, yPos, "Trades:", COLOR_LABEL, 8);
        CreateLabel(prefix + "_TradesVal", DashboardX + 150, yPos, "", COLOR_TEXT, 8);
        yPos += 16;
        CreateLabel(prefix + "_WinRate", DashboardX + 10, yPos, "Win Rate:", COLOR_LABEL, 8);
        CreateLabel(prefix + "_WinRateVal", DashboardX + 150, yPos, "", COLOR_TEXT, 8);
        yPos += 16;
        CreateLabel(prefix + "_NetProfit", DashboardX + 10, yPos, "Net Profit:", COLOR_LABEL, 8);
        CreateLabel(prefix + "_NetProfitVal", DashboardX + 150, yPos, "", COLOR_TEXT, 8);
        yPos += 16;
        CreateLabel(prefix + "_PF", DashboardX + 10, yPos, "Profit Factor:", COLOR_LABEL, 8);
        CreateLabel(prefix + "_PFVal", DashboardX + 150, yPos, "", COLOR_TEXT, 8);
        yPos += 22;
    }

    //--- Recent trades section
    CreateLabel("Dashboard_RecentHeader", DashboardX, yPos, "RECENT ACTIVITY", COLOR_HEADER, 10, "Arial Bold");
    yPos += 20;
    for(int i = 0; i < 5; i++) {
        CreateLabel("Dashboard_Recent" + IntegerToString(i), DashboardX + 5, yPos, "", COLOR_TEXT, 7);
        yPos += 14;
    }
}

//+------------------------------------------------------------------+
//| Update dashboard                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard() {
    //--- Account section
    UpdateLabel("Dashboard_BalanceVal", DoubleToString(overallStats.currentBalance, 2) + " " + accountInfo.Currency(),
                overallStats.currentBalance >= startingBalance ? ProfitColor : LossColor);
    UpdateLabel("Dashboard_EquityVal", DoubleToString(overallStats.currentEquity, 2) + " " + accountInfo.Currency(),
                overallStats.currentEquity >= overallStats.currentBalance ? ProfitColor : LossColor);
    UpdateLabel("Dashboard_MarginVal", DoubleToString(accountInfo.FreeMargin(), 2) + " " + accountInfo.Currency(), COLOR_TEXT);
    UpdateLabel("Dashboard_ProfitTodayVal", (overallStats.dailyProfit >= 0 ? "+" : "") + DoubleToString(overallStats.dailyProfit, 2),
                overallStats.dailyProfit >= 0 ? ProfitColor : LossColor);

    //--- Performance section
    UpdateLabel("Dashboard_TotalTradesVal", IntegerToString(overallStats.totalTrades) + " (" +
                IntegerToString(overallStats.winningTrades) + "W / " +
                IntegerToString(overallStats.losingTrades) + "L)", COLOR_TEXT);
    UpdateLabel("Dashboard_WinRateVal", DoubleToString(overallStats.winRate, 1) + "%",
                overallStats.winRate >= 50 ? ProfitColor : LossColor);
    UpdateLabel("Dashboard_ProfitFactorVal", DoubleToString(overallStats.profitFactor, 2),
                overallStats.profitFactor >= 1.5 ? ProfitColor : (overallStats.profitFactor >= 1.0 ? clrOrange : LossColor));
    UpdateLabel("Dashboard_NetProfitVal", (overallStats.netProfit >= 0 ? "+" : "") + DoubleToString(overallStats.netProfit, 2) +
                " (" + (overallStats.returnPercent >= 0 ? "+" : "") + DoubleToString(overallStats.returnPercent, 1) + "%)",
                overallStats.netProfit >= 0 ? ProfitColor : LossColor);
    UpdateLabel("Dashboard_AvgTradeVal", (overallStats.avgTradeProfit >= 0 ? "+" : "") + DoubleToString(overallStats.avgTradeProfit, 2),
                overallStats.avgTradeProfit >= 0 ? ProfitColor : LossColor);
    UpdateLabel("Dashboard_MaxDDVal", DoubleToString(overallStats.maxDrawdown, 2) + "%",
                overallStats.maxDrawdown <= 10 ? ProfitColor : (overallStats.maxDrawdown <= 20 ? clrOrange : LossColor));

    //--- Open positions
    UpdateLabel("Dashboard_OpenCountVal", IntegerToString(overallStats.openPositions) + " / " + IntegerToString(MaxOpenTrades), COLOR_TEXT);
    UpdateLabel("Dashboard_OpenPLVal", (overallStats.openPL >= 0 ? "+" : "") + DoubleToString(overallStats.openPL, 2),
                overallStats.openPL >= 0 ? ProfitColor : LossColor);

    //--- Algorithm breakdown
    for(int i = 0; i < 3; i++) {
        string prefix = "Dashboard_Algo" + IntegerToString(i + 1);
        UpdateLabel(prefix + "_TradesVal", IntegerToString(algoStats[i].totalTrades) + " (" +
                    IntegerToString(algoStats[i].winningTrades) + "W / " +
                    IntegerToString(algoStats[i].losingTrades) + "L)", COLOR_TEXT);
        UpdateLabel(prefix + "_WinRateVal", DoubleToString(algoStats[i].winRate, 1) + "%",
                    algoStats[i].winRate >= 50 ? ProfitColor : LossColor);
        UpdateLabel(prefix + "_NetProfitVal", (algoStats[i].netProfit >= 0 ? "+" : "") + DoubleToString(algoStats[i].netProfit, 2),
                    algoStats[i].netProfit >= 0 ? ProfitColor : LossColor);
        UpdateLabel(prefix + "_PFVal", DoubleToString(algoStats[i].profitFactor, 2),
                    algoStats[i].profitFactor >= 1.5 ? ProfitColor : (algoStats[i].profitFactor >= 1.0 ? clrOrange : LossColor));
    }

    //--- Recent trades (last 5)
    int recentCount = 0;
    for(int i = ArraySize(trades) - 1; i >= 0 && recentCount < 5; i--) {
        if(trades[i].isClosed) {
            string text = TimeToString(trades[i].closeTime, TIME_DATE | TIME_MINUTES) + " " +
                         trades[i].symbol + " " +
                         (trades[i].type == POSITION_TYPE_BUY ? "BUY" : "SELL") + " " +
                         DoubleToString(trades[i].volume, 2) + " " +
                         (trades[i].netProfit >= 0 ? "+" : "") + DoubleToString(trades[i].netProfit, 2) + " [" +
                         algoStats[trades[i].algoType - 1].name + "]";
            UpdateLabel("Dashboard_Recent" + IntegerToString(recentCount), text,
                       trades[i].netProfit >= 0 ? ProfitColor : LossColor);
            recentCount++;
        }
    }

    //--- Fill remaining slots
    for(int i = recentCount; i < 5; i++) {
        UpdateLabel("Dashboard_Recent" + IntegerToString(i), "---", NeutralColor);
    }
}

//+------------------------------------------------------------------+
//| Create label helper                                              |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize = 9, string font = "Arial") {
    ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
    ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
    ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
    ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
    ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
    ObjectSetString(0, name, OBJPROP_FONT, font);
    ObjectSetString(0, name, OBJPROP_TEXT, text);
    ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

//+------------------------------------------------------------------+
//| Update label helper                                              |
//+------------------------------------------------------------------+
void UpdateLabel(string name, string text, color clr = -1) {
    ObjectSetString(0, name, OBJPROP_TEXT, text);
    if(clr != -1) {
        ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
    }
}

//+------------------------------------------------------------------+
//| Delete dashboard                                                  |
//+------------------------------------------------------------------+
void DeleteDashboard() {
    ObjectsDeleteAll(0, "Dashboard_");
}

//+------------------------------------------------------------------+
//| Check risk management                                             |
//+------------------------------------------------------------------+
bool CheckRiskManagement() {
    //--- Check max open trades
    if(overallStats.openPositions >= MaxOpenTrades) {
        return false;
    }

    //--- Check daily loss limit
    if(MaxDailyLoss > 0) {
        double dailyLossPercent = (overallStats.dailyProfit / sessionStartBalance) * 100.0;
        if(dailyLossPercent < -MaxDailyLoss) {
            Print("Daily loss limit reached: ", DoubleToString(dailyLossPercent, 2), "%");
            return false;
        }
    }

    return true;
}

//+------------------------------------------------------------------+
//| Manage trailing stops                                            |
//+------------------------------------------------------------------+
void ManageTrailingStops() {
    for(int i = PositionsTotal() - 1; i >= 0; i--) {
        if(positionInfo.SelectByIndex(i)) {
            if(positionInfo.Symbol() != _Symbol) continue;

            double pointSize = symbolInfo.Point();
            double trailDistance = TrailingStop * pointSize;
            double currentPrice = positionInfo.PriceCurrent();
            double openPrice = positionInfo.PriceOpen();
            double sl = positionInfo.StopLoss();

            if(positionInfo.PositionType() == POSITION_TYPE_BUY) {
                double newSL = currentPrice - trailDistance;
                if(currentPrice > openPrice + trailDistance) {
                    if(sl < newSL || sl == 0) {
                        trade.PositionModify(positionInfo.Ticket(), newSL, positionInfo.TakeProfit());
                    }
                }
            } else {
                double newSL = currentPrice + trailDistance;
                if(currentPrice < openPrice - trailDistance) {
                    if(sl > newSL || sl == 0) {
                        trade.PositionModify(positionInfo.Ticket(), newSL, positionInfo.TakeProfit());
                    }
                }
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Execute SmartState algorithm                                      |
//+------------------------------------------------------------------+
void ExecuteSmartStateAlgo() {
    //--- Check if we already have a position for this algo
    for(int i = 0; i < ArraySize(trades); i++) {
        if(!trades[i].isClosed && trades[i].algoType == ALGO_SMARTSTATE) {
            return; // Already have position
        }
    }

    //--- Get indicator values
    double mfi[], vidya[];
    ArraySetAsSeries(mfi, true);
    ArraySetAsSeries(vidya, true);

    if(CopyBuffer(handleMFI, 0, 0, 3, mfi) < 3) return;
    if(CopyBuffer(handleVIDYA, 0, 0, 3, vidya) < 3) return;

    double close = iClose(_Symbol, PERIOD_CURRENT, 0);

    //--- Generate signals (simplified version of SmartState logic)
    bool buySignal = (mfi[0] < 30 && close > vidya[0] && mfi[0] > mfi[1]); // Oversold & above VIDYA & MFI rising
    bool sellSignal = (mfi[0] > 70 && close < vidya[0] && mfi[0] < mfi[1]); // Overbought & below VIDYA & MFI falling

    if(buySignal) {
        OpenTrade(POSITION_TYPE_BUY, ALGO_SMARTSTATE, Algo1_LotSize, Algo1_StopLoss, Algo1_TakeProfit);
    } else if(sellSignal) {
        OpenTrade(POSITION_TYPE_SELL, ALGO_SMARTSTATE, Algo1_LotSize, Algo1_StopLoss, Algo1_TakeProfit);
    }
}

//+------------------------------------------------------------------+
//| Execute Trend Following algorithm                                 |
//+------------------------------------------------------------------+
void ExecuteTrendFollowingAlgo() {
    //--- Check if we already have a position for this algo
    for(int i = 0; i < ArraySize(trades); i++) {
        if(!trades[i].isClosed && trades[i].algoType == ALGO_TREND) {
            return;
        }
    }

    //--- Get MA values
    double maFast[], maSlow[];
    ArraySetAsSeries(maFast, true);
    ArraySetAsSeries(maSlow, true);

    if(CopyBuffer(handleMA_Fast, 0, 0, 3, maFast) < 3) return;
    if(CopyBuffer(handleMA_Slow, 0, 0, 3, maSlow) < 3) return;

    //--- Generate signals (MA crossover)
    bool buySignal = (maFast[1] < maSlow[1] && maFast[0] > maSlow[0]); // Bullish crossover
    bool sellSignal = (maFast[1] > maSlow[1] && maFast[0] < maSlow[0]); // Bearish crossover

    if(buySignal) {
        OpenTrade(POSITION_TYPE_BUY, ALGO_TREND, Algo2_LotSize, Algo2_StopLoss, Algo2_TakeProfit);
    } else if(sellSignal) {
        OpenTrade(POSITION_TYPE_SELL, ALGO_TREND, Algo2_LotSize, Algo2_StopLoss, Algo2_TakeProfit);
    }
}

//+------------------------------------------------------------------+
//| Execute Mean Reversion algorithm                                  |
//+------------------------------------------------------------------+
void ExecuteMeanReversionAlgo() {
    //--- Check if we already have a position for this algo
    for(int i = 0; i < ArraySize(trades); i++) {
        if(!trades[i].isClosed && trades[i].algoType == ALGO_MEANREV) {
            return;
        }
    }

    //--- Get Bollinger Bands values
    double upperBand[], lowerBand[], middleBand[];
    ArraySetAsSeries(upperBand, true);
    ArraySetAsSeries(lowerBand, true);
    ArraySetAsSeries(middleBand, true);

    if(CopyBuffer(handleBB, 1, 0, 3, upperBand) < 3) return;
    if(CopyBuffer(handleBB, 2, 0, 3, lowerBand) < 3) return;
    if(CopyBuffer(handleBB, 0, 0, 3, middleBand) < 3) return;

    double close = iClose(_Symbol, PERIOD_CURRENT, 0);
    double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);

    //--- Generate signals (price touching bands and reverting to mean)
    bool buySignal = (prevClose <= lowerBand[1] && close > lowerBand[0]); // Bounce from lower band
    bool sellSignal = (prevClose >= upperBand[1] && close < upperBand[0]); // Bounce from upper band

    if(buySignal) {
        OpenTrade(POSITION_TYPE_BUY, ALGO_MEANREV, Algo3_LotSize, Algo3_StopLoss, Algo3_TakeProfit);
    } else if(sellSignal) {
        OpenTrade(POSITION_TYPE_SELL, ALGO_MEANREV, Algo3_LotSize, Algo3_StopLoss, Algo3_TakeProfit);
    }
}

//+------------------------------------------------------------------+
//| Open trade                                                        |
//+------------------------------------------------------------------+
void OpenTrade(ENUM_POSITION_TYPE type, ALGO_TYPE algo, double lots, int slPips, int tpPips) {
    symbolInfo.Name(_Symbol);
    symbolInfo.RefreshRates();

    double price = (type == POSITION_TYPE_BUY) ? symbolInfo.Ask() : symbolInfo.Bid();
    double point = symbolInfo.Point();
    double digits = symbolInfo.Digits();

    double sl = 0, tp = 0;
    if(slPips > 0) {
        sl = (type == POSITION_TYPE_BUY) ? price - slPips * point * 10 : price + slPips * point * 10;
        sl = NormalizeDouble(sl, (int)digits);
    }
    if(tpPips > 0) {
        tp = (type == POSITION_TYPE_BUY) ? price + tpPips * point * 10 : price - tpPips * point * 10;
        tp = NormalizeDouble(tp, (int)digits);
    }

    //--- Set magic number to identify algorithm (magic = base + algo)
    int magic = 100000 + (int)algo;
    trade.SetExpertMagicNumber(magic);

    string comment = algoStats[(int)algo - 1].name;

    if(trade.PositionOpen(_Symbol, (ENUM_ORDER_TYPE)type, lots, price, sl, tp, comment)) {
        Print("Trade opened: ", algoStats[(int)algo - 1].name, " ",
              (type == POSITION_TYPE_BUY ? "BUY" : "SELL"), " ", lots, " lots");

        //--- Add to tracking immediately
        ulong ticket = trade.ResultOrder();
        if(ticket > 0) {
            AddOpenPosition(ticket);
        }
    } else {
        Print("Error opening trade: ", GetLastError());
    }
}
//+------------------------------------------------------------------+
