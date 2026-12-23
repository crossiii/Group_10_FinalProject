# E - FSM & Timing | Conway's Game of Life (DE10-Lite)

## 1. 內容

| 檔案 | 功能 |
|---|---|
| `life_controller.v` | E 的主 FSM、世代時序、逐列掃描控制、記憶體介面與世代計數 |
| `tb_life_controller.v` | 自動檢查的 Testbench，含 5×5 雙緩衝記憶體模型與獨立生命遊戲參考演算法 |
| `run_tests.do` | ModelSim 命令列測試腳本 |

實際採用 B 同學已完成的 `life_cell.v` 與 `life_row.v`，不修改或複製 B 的程式。預設採用 80×60 格、50 MHz 系統時脈、列並行更新與 dead edges（格子外視為死亡）。這符合 kickoff 的建議，但 A/C/D/F/G 必須確認實際組內介面；下面的未定介面是本次設計提出的規格，不是已經確認的組內規格。

## 2. B 是如何和 E 串接？

B 的 life_row 是組合邏輯：提供 `row_above`、`row_cur`、`row_below`（各 80 bit），就會輸出 `row_next`（80 bit）。B 已用 generate 建立每列 80 個 life_cell，因此不需要 start、clock 或 enable。

E 每次從 C 的 **front bank（舊世代）** 讀取三列，暫存在三個暫存器中，接著讓 B 計算。E 只在 `wr_en` 高的上升緣把 B 的結果寫到 **back bank（新世代）**，絕不直接改 front bank。最後一列完成後才允許交換兩個 bank。

例如處理第 15 列：

```text
front bank row 14 -> row_above ┐
front bank row 15 -> row_cur   ├-> life_row -> row_next -> back bank row 15
front bank row 16 -> row_below ┘
```

第 0 列的上方及第 59 列的下方直接填 0，不發出越界讀取。左右兩側由 B 的 life_row 自行補 0。

## 3. 各介面

所有控制、地址與記憶體資料均位於 50 MHz 系統 clock domain。

| Signal | Direction (E) | Width | 對接對象 / 說明 |
|---|---|---:|---|
| clk | in | 1 | A，50 MHz |
| rst_n | in | 1 | A/F，同步低有效 reset；按鈕須由 F 完成同步與去彈跳 |
| load_done | in | 1 | G，初始圖案已載入 front bank；至少維持一個 clk |
| run_en | in | 1 | F，同步電平，1=RUN, 0=PAUSE |
| step_pulse | in | 1 | F，已去彈跳的一個 clk 脈衝（暫停且空閒時有效） |
| speed_sel | in | 2 | F，00/01/10/11 選擇四種速度 |
| swap_safe | in | 1 | A/C/D，已同步到 clk 的安全交換允許訊號，例如 VGA 垂直消隱 |
| rd_data | in | 80 | C，front bank 的同步讀取結果 |
| rd_en | out | 1 | C，讀取使能（上升緣取樣） |
| rd_addr | out | 6 | C，目前讀取的列編號 0–59 |
| wr_en | out | 1 | C，寫入使能（上升緣取樣） |
| wr_addr | out | 6 | C，要寫入 back bank 的列編號 0–59 |
| wr_data | out | 80 | C，下一代的一整列資料 |
| swap_buffers | out | 1 | C，脈衝；在上升緣交換 front/back bank |
| mode | out | 2 | F，00=LOAD、01=RUN、10=PAUSE、11=STEP |
| busy | out | 1 | F/A，目前正在掃描更新或等待安全交換 |
| load_active | out | 1 | G，LOAD 期間可初始化記憶體 |
| generation | out | 32 | F，目前已提交的 generation；由 F 轉換成 HEX 顯示 |

> C 需要提供獨立的顯示讀取路徑及 E 的列讀取路徑，或自行仲裁，使 E 的讀取延遲仍符合下述規格。若 C 只提供單一 cell 的存取介面，必須改成 row-level 存取或增加 row adapter。本版尚未整合 C 的實作。

### 同步讀取介面契約

若 E 在 clock edge k 前令 rd_en=1、rd_addr=i，C 在 edge k 讀取 front[i]，並在該緣後更新 rd_data；E 在 edge k+1 捕獲 rd_data。C 的等效行為如下：

```verilog
always @(posedge clk) begin
    if (rd_en) rd_data <= front_bank[rd_addr];
    if (wr_en) back_bank[wr_addr] <= wr_data;
end
```

這段只是介面時序示意，實際的雙 bank 設計由 C 負責。C 不應將下一世代寫入 front bank。swap_buffers 是在安全時段才輸出的單一週期脈衝；若 C 需要延後交換，須改以 request/ack 握手。

## 4. 主 FSM：使用者看得到的狀態

```mermaid
stateDiagram-v2
    [*] --> LOAD: reset
    LOAD --> PAUSE: load_done & !run_en
    LOAD --> RUN: load_done & run_en
    PAUSE --> RUN: run_en
    PAUSE --> STEP: step_pulse & !run_en
    RUN --> PAUSE: !run_en，空閒或完成目前世代
    STEP --> PAUSE: 安全交換完成 & !run_en
    STEP --> RUN: 安全交換完成 & run_en
```

- LOAD：等待 G。此時不掃描、不寫入 back bank，世代計數從 0 開始。
- RUN：根據速度計數器啟動下一次更新。更新中若切換至 PAUSE，先等此世代完整交換，再停止。
- PAUSE：不啟動世代更新。
- STEP：在 PAUSE 且空閒時接收一次 step_pulse，立即執行一個世代，安全交換後回 PAUSE（除非 run_en 已開啟）。

如果在忙碌或 RUN 時按下 STEP 不排隊，不會中斷正在執行的世代。F 可使用 busy 遮蔽 STEP，讓使用者只在 PAUSE 且 busy=0 進行單步。

## 5. 第二個 FSM：掃描記憶體

```text
IDLE
  ↓ 開始一個世代 (scan_row=0)
ABOVE_REQ → ABOVE_CAP
  ↓
CUR_REQ → CUR_CAP
  ↓
BELOW_REQ → BELOW_CAP
  ↓
WRITE_ROW → 如果不是最後一列，scan_row++，回 ABOVE_REQ
  ↓ 最後一列
WAIT_SWAP → 等待 swap_safe=1 → swap + generation++ → IDLE
```

REQ：送出地址；CAP：將上一週期 C 回傳的資料存入暫存器。
一般一列花 7 個週期，最上/下列因省掉一個 CAP 各花 6 個週期。60 列約 418 個 50 MHz clock（8.36 µs），再等待安全交換；每個世代的掃描只讀舊世代。

## 6. 速度控制（rate divider）

50 MHz 的週期是 20 ns，若每個時脈都更新，畫面會太快。因此在 RUN 空閒時使用 tick_count 計算經過的時脈數。達到 period_cycles-1 時啟動一次掃描。

| speed_sel | Clock cycles | 名目速度 |
|---|---:|---:|
| 00 | 50,000,000 | 約 1 世代/秒 |
| 01 | 25,000,000 | 約 2 世代/秒 |
| 10 | 10,000,000 | 約 5 世代/秒 |
| 11 | 5,000,000 | 約 10 世代/秒 |

速度計數器在 reset、切換速度、離開 RUN、進入掃描或到達 tick 時清零。這是 clock enable，不是產生新的慢時脈，因此全部控制仍只有同一個 50 MHz 時脈。實際交換間距為設定等待時間 + 掃描時間 + 等待 VGA 安全區間，故速度是約數。

## 7. ModelSim 測試

請先確定 repo 結構：

```text
Group_10_FinalProject/
  life_logic/
    life_cell.v
    life_row.v
  fsm_timing/
    life_controller.v
    tb_life_controller.v
    run_tests.do
```

在 repository root 開啟 ModelSim 命令列（或把 modelsim_ase/win32aloem 加入 PATH），執行：

```text
vsim -c -do "do fsm_timing/run_tests.do"
```

也可以從 ModelSim GUI 的 Transcript，先 cd 到 repo root，依序執行以下命令（如果沒有 work library 才需要 vlib）：

```tcl
vlib work
vlog life_logic/life_cell.v life_logic/life_row.v fsm_timing/life_controller.v fsm_timing/tb_life_controller.v
vsim -voptargs=+acc -onfinish stop work.tb_life_controller
add wave -r sim:/tb_life_controller/*
run -all
```

Testbench 將速度參數縮小至 12/8/4/2 cycles、記憶體縮為 5×5，測試：

1. LOAD 未結束前禁止 RUN；
2. PAUSE 保持不變；
3. 一次 STEP 僅產生一次交換，垂直 blinker 變水平，再回垂直；
4. 不允許安全交換時，front bank 不變，generation 不增加；
5. 四種速度的等待週期及更新途中暫停的原子提交；
6. 連續 RUN、更新中 reset、上下左右 dead edges；
7. 每一個 swap 前，以獨立逐細胞算法比對整個 back bank，並檢查讀/寫地址與每一列只寫一次。

預期全部通過時顯示 `ALL LIFE CONTROLLER TESTS PASSED`。請務必真的執行模擬並確認（Quartus 的 RTL 編譯成功不代表功能模擬已成功）。

## 8. Quartus 整合 & GitHub

1. A 將 B 的兩份 `.v` 和 E 的 `life_controller.v` 加入實際 Quartus 專案；Testbench 不需加入 synthesis 的來源。
2. 把 life_controller 實例化在 A 的 top module，對接上述 C/F/G 的介面。與 D 的 swap_safe 若跨 clock domain，先由 A/D 使用適當同步或握手。
3. 先跑 Analysis & Elaboration，再跑 Compilation；接著做系統 Testbench 和上板測試。
4. 將 `fsm_timing/` 放到自己的 E feature branch，不必修改 B 的 `life_logic/`。確認 `git status` 後 commit，經組長確認後整合到主分支。

## 9. 本次驗證結果

- Quartus Prime Lite 18.1 + MAX 10 10M50DAF484C7G：E 與 B 原始模組一起完成 Analysis & Elaboration 和 Analysis & Synthesis，兩者都是 0 errors、0 warnings。
- 合成階段合計使用 1137 logic cells（包含 E 和 B，非最終 Fitter 結果）。
- ModelSim 在本次受限環境中無法啟動 vlib/vlog（系統 DLL 載入錯誤），故尚未實際執行 Testbench。預期結果需用第 7 節在一般 ModelSim 環境驗證。
- C、D、F、G 沒有實際原始碼，尚未做全系統整合、時序分析、pin assignment 或實機測試。

## 10. Q&A

**為什麼不能每次寫完一個 row 就改 front bank？** 因為下一列會把剛更新的細胞當成上一世代資料，違反所有細胞應同時依據舊世代演化的規則。雙緩衝解決這個問題。

**為什麼有兩個 FSM？** 主 FSM 管理使用者操作；scheduler 管理一次世代需要的多個記憶體週期。

**為什麼有 REQ 和 CAP？** C 的同步 RAM 資料不是組合輸出，要留一個 clock 正確取得資料。

**為什麼 generation 不在開始更新時加一？** 只有完整世代成功交換後，新世代才真正可見；等待交換時仍是舊世代。

**為什麼 PAUSE 不立即停止 busy？** 如果中途暫停會讓 back bank 只更新一半。先提交完整世代、再停止，可維持一致的遊戲畫面。

**為什麼速度計數器不用產生一個新的 clock？** 50 MHz 是唯一的系統時脈，tick_due 是啟動更新的 clock enable，可避免不必要的時脈域切換。
