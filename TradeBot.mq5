#include <Trade\Trade.mqh>

input int HedgePips = 10; // Gap between Buy and Sell levels
input int StopLossPips = 40;
input int TakeProfitPips = 30;
input long MagicNum = 12345;

CTrade trade;
double UpperLevel = 0, LowerLevel = 0;
datetime lastTradeTime = 0;

void OnTick() {
  double buyVol = 0, sellVol = 0;
  int totalPos = 0;
  double PipSize = (_Digits == 3 || _Digits == 5) ? _Point * 10 : _Point;

  // 1. SCAN EXCLUSIVELY FOR CURRENT ASSET POSITIONS
  for (int i = PositionsTotal() - 1; i >= 0; i--) {
    ulong ticket = PositionGetTicket(i);
    if (PositionSelectByTicket(ticket) &&
        PositionGetString(POSITION_SYMBOL) == _Symbol) {
      long posMagic = PositionGetInteger(POSITION_MAGIC);

      // Accept your manual entries (0) or the EA's hedge steps
      if (posMagic == MagicNum || posMagic == 0) {
        totalPos++;
        double entry = PositionGetDouble(POSITION_PRICE_OPEN);

        // Lock structural grid boundaries once on the initial trade
        if (UpperLevel == 0) {
          if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) {
            UpperLevel = entry;
            LowerLevel =
                NormalizeDouble(entry - (HedgePips * PipSize), _Digits);
          } else {
            LowerLevel = entry;
            UpperLevel =
                NormalizeDouble(entry + (HedgePips * PipSize), _Digits);
          }
        }

        // If Stop Loss and Take Profit are not set for this entry/position, set them
        double currentSL = PositionGetDouble(POSITION_SL);
        double currentTP = PositionGetDouble(POSITION_TP);
        if (currentSL == 0 && currentTP == 0) {
          double sl = 0;
          double tp = 0;
          if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) {
            sl = (StopLossPips > 0) ? NormalizeDouble(entry - (StopLossPips * PipSize), _Digits) : 0;
            tp = (TakeProfitPips > 0) ? NormalizeDouble(entry + (TakeProfitPips * PipSize), _Digits) : 0;
          } else {
            sl = (StopLossPips > 0) ? NormalizeDouble(entry + (StopLossPips * PipSize), _Digits) : 0;
            tp = (TakeProfitPips > 0) ? NormalizeDouble(entry - (TakeProfitPips * PipSize), _Digits) : 0;
          }
          if (trade.PositionModify(ticket, sl, tp)) {
            Print(">> Initial entry Stop Loss and Take Profit set. Ticket: ", ticket, " SL: ", sl, " TP: ", tp);
          } else {
            Print(">> Failed to set SL/TP for initial entry. Ticket: ", ticket, " Error: ", GetLastError());
          }
        }

        if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
          buyVol += PositionGetDouble(POSITION_VOLUME);
        else
          sellVol += PositionGetDouble(POSITION_VOLUME);
      }
    }
  }

  // Reset global coordinates if your manual TP/SL or basket closure clears the
  // field
  if (totalPos == 0) {
    if (UpperLevel > 0 || LowerLevel > 0) {
      DeletePendingOrders();
    }
    UpperLevel = 0;
    LowerLevel = 0;
    Comment("");
    return;
  }

  // 2. STABLE STEP PROGRESSION LOGIC
  if (UpperLevel > 0) {
    trade.SetExpertMagicNumber(MagicNum);
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double minStop =
        SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

    double nextLot = 0;
    bool targetIsBuy = false;

    // Establish core anchor orientation from the market volume layout
    bool initialIsBuy =
        (buyVol > sellVol && totalPos == 1) || (buyVol > 0 && sellVol == 0);

    // Map out strict mathematical milestones based on live position count
    if (totalPos == 1) {
      nextLot = 0.02;
      targetIsBuy = !initialIsBuy;
    } else if (totalPos == 2) {
      nextLot = 0.03;
      targetIsBuy = initialIsBuy;
    } else if (totalPos == 3) {
      nextLot = 0.06;
      targetIsBuy = !initialIsBuy;
    } else if (totalPos == 4) {
      nextLot = 0.12;
      targetIsBuy = initialIsBuy;
    }

    if (nextLot > 0) {
      double targetPrice = targetIsBuy ? UpperLevel : LowerLevel;
      double sl = targetIsBuy ? targetPrice - (StopLossPips * PipSize)
                              : targetPrice + (StopLossPips * PipSize);
      double tp = targetIsBuy ? targetPrice + (TakeProfitPips * PipSize)
                              : targetPrice - (TakeProfitPips * PipSize);

      // Check if a pending order for this next step already exists
      bool pendingExists = IsPendingOrderPlaced(
          targetIsBuy ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP);

      // CASE A: Price broke past or matched target coordinates -> SNIPER FORCE
      // MARKET EXECUTION
      if ((targetIsBuy && ask >= targetPrice) ||
          (!targetIsBuy && bid <= targetPrice)) {

        if (TimeCurrent() - lastTradeTime < 3) {
          Comment("Anti-hammer guard active. Waiting...");
          return;
        }

        // Clean up any stale pending order before forcing market entry
        DeletePendingOrders();

        ENUM_POSITION_TYPE posType =
            targetIsBuy ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
        double execPrice = targetIsBuy ? ask : bid;

        if (trade.PositionOpen(_Symbol, posType, nextLot, execPrice,
                               NormalizeDouble(sl, _Digits),
                               NormalizeDouble(tp, _Digits))) {
          Print(">> Sniper Mode forced market fill for step lot: ", nextLot);
          lastTradeTime = TimeCurrent();
        }
      }
      // CASE B: Price is sitting away from target -> DEPLOY PENDING PROTECTION
      else if (!pendingExists &&
               ((targetIsBuy && ask < targetPrice - minStop) ||
                (!targetIsBuy && bid > targetPrice + minStop))) {
        if (targetIsBuy) {
          trade.BuyStop(nextLot, targetPrice, _Symbol,
                        NormalizeDouble(sl, _Digits),
                        NormalizeDouble(tp, _Digits));
        } else {
          trade.SellStop(nextLot, targetPrice, _Symbol,
                         NormalizeDouble(sl, _Digits),
                         NormalizeDouble(tp, _Digits));
        }
        Print(">> Protected Grid Level Armed: ", targetPrice,
              " with Lot: ", nextLot);
      }
      // CASE C: Inside broker freeze-zone limits
      else if (!pendingExists) {
        Comment("SNIPER MODE: Waiting for absolute touch line...");
      } else {
        Comment("SYSTEM SECURE: Step #", totalPos + 1, " (", nextLot,
                " Lots) pending setup is active.");
      }
    }
  }
}

// Helper tracking block: Looks specifically for target order types matching our
// Magic Number
bool IsPendingOrderPlaced(ENUM_ORDER_TYPE type) {
  for (int i = 0; i < OrdersTotal(); i++) {
    ulong ticket = OrderGetTicket(i);
    if (OrderSelect(ticket) && OrderGetString(ORDER_SYMBOL) == _Symbol) {
      if (OrderGetInteger(ORDER_MAGIC) == MagicNum &&
          OrderGetInteger(ORDER_TYPE) == type) {
        return true;
      }
    }
  }
  return false;
}

void DeletePendingOrders() {
  for (int i = OrdersTotal() - 1; i >= 0; i--) {
    ulong ticket = OrderGetTicket(i);
    if (OrderSelect(ticket) && OrderGetString(ORDER_SYMBOL) == _Symbol) {
      if (OrderGetInteger(ORDER_MAGIC) == MagicNum) {
        trade.OrderDelete(ticket);
      }
    }
  }
}