## 🛠️ Features & Safety Architecture

This production-ready release is hardened specifically against real-world broker execution friction and platform anomalies:

* **Locked Directional Memory:** Incorporates a state persistence variable (`InitialDirection`) that permanently locks the origin vector (Buy or Sell) upon manual entry. It remains unaffected by live volume changes or execution slippage.
* **Anti-Hammer Tick Guard:** Blocks multiple rapid trade requests by enforcing an execution time buffer. This prevents duplicate order placements caused by high-frequency tick lag on the broker's server.
* **Orphan Order Auto-Purge:** The split second the basket hits its overall Take Profit or Stop Loss target, the EA automatically sweeps the terminal and deletes all lingering pending hedge orders matching its unique Magic Number.
* **Manual Entry Auto-Shield:** Seamlessly tracking both your automated steps and manual inputs (Magic Number `0`), allowing you to take control of initial market analysis while the EA runs the recovery on rails.

---

## ⚙️ Input Parameters

| Parameter | Default Value | Description |
| :--- | :--- | :--- |
| `HedgePips` | `10` | The distance (in pips) between your Upper and Lower boundaries. |
| `StopLossPips` | `40` | Ultimate safety catastrophic stop-loss distance from the level. |
| `TakeProfitPips` | `30` | The target distance past the boundaries required to clear the basket in a profit. |
| `MagicNum` | `12345` | Unique identifier to isolate this EA's sequence from other scripts. |

---

## 🚀 Step-by-Step Operation Guide

1. **Deployment:** Attach the EA to your chosen chart. Ensure **"Algo Trading"** is enabled globally in MT5 and within the EA's common settings tab.
2. **The Trigger:** Open a manual trade (Buy or Sell) with a starting lot size of `0.01`.
3. **The Lock:** The EA immediately identifies your trade, sets the channel levels, and deploys a `0.02` pending stop order on the opposite side.
4. **The Loop:** If the market ranges, the EA counts the live position pool (`totalPos`) and dynamically triggers the sequence track:
   * **1 Trade Open:** Places a `0.02` lot order on the opposite side.
   * **2 Trades Open:** Places a `0.03` lot order on the original side.
   * **3 Trades Open:** Places a `0.06` lot order on the opposite side.
   * **4 Trades Open:** Places a `0.12` lot order on the original side.
5. **The Clean Sweep:** Once the price breaks out and touches an active TP or SL milestone, all market positions close out simultaneously. The EA detects `totalPos == 0`, purges all remaining pending stops, and clears the chart comment section to wait for your next manual entry.

---

## ⚠️ Vital Operational Warnings

* **Spread Spikes:** During high-impact news releases or daily market rollovers, spreads can widen significantly. If your `HedgePips` distance is too narrow, a wide spread can trigger opposite pending orders simultaneously.
* **Margin Requirements:** lot sizes compound rapidly after Step 4. Ensure your account balance, leverage ratios, and broker margin limits can handle the peak load requirements of a deep consolidation cycle.
* **VPS Recommendations:** For precision execution, host this EA on a low-latency Virtual Private Server (VPS) located in close proximity to your broker's trade matching servers.

---

## 📄 License
This project is open-source software licensed under the [MIT License](LICENSE). Use it at your own risk; algorithmic trading carries substantial risk of capital loss.

PURELY INDEPENDENT & VERY AMBITIOUS<3
