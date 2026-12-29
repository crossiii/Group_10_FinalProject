C - Grid Memory（網格記憶體）

1. 模組介紹（Module Description）

本模組負責儲存 Conway’s Game of Life（生命遊戲）的細胞資料。

網格大小為 80 × 60，共有 4,800 個細胞。

每個細胞使用 1 bit 儲存：

* 1：存活（Alive）
* 0：死亡（Dead）

2. 主要功能（Main Functions）

* 使用兩個 Buffer（A 和 B）儲存細胞資料。
* 提供目前世代的資料給 B 模組進行生命遊戲規則計算。
* 提供細胞資料給 D 模組進行 VGA 顯示。
* 接收 G 模組傳來的初始圖案資料。
* 接收 E 模組傳來的 Buffer 交換控制訊號。

3. 雙 Buffer 設計（Double Buffer Design）

本模組使用兩個記憶體區域：

* Front Buffer：儲存目前世代的細胞資料。
* Back Buffer：儲存下一世代計算後的細胞資料。

當一個世代計算完成後，透過 Buffer Swap 交換兩個 Buffer 的角色。

這樣可以避免新舊世代的資料混在一起，確保每一代都使用正確的上一代資料進行計算。

4. 模組介面（Module Interfaces）

模組 功能
B - Game of Life Logic 讀取上、中、下三排資料，並寫入下一世代結果
D - VGA Display 讀取細胞資料，提供畫面顯示
E - FSM & Timing 控制 Buffer 交換
G - Pattern & Initialization 寫入初始細胞圖案

5. 測試項目（Testbench）

測試程式主要驗證以下功能：

* 細胞初始化是否正確。
* 記憶體讀取及寫入是否正常。
* 上、中、下三排資料是否正確輸出。
* Buffer 交換後是否能正確讀取新世代資料。
* 細胞位置是否能正確對應。

6. 網格設定（Grid Configuration）

* 寬度：80 個細胞
* 高度：60 個細胞
* 總細胞數：4,800 個
* 每個 Buffer：4,800 bits
* Buffer 數量：2
* 總儲存容量：9,600 bits

7. 記憶體容量（Memory Capacity）

每個細胞使用 1 bit，因此：

80 × 60 = 4,800 bits

使用兩個 Buffer：

4,800 × 2 = 9,600 bits

8. 開發注意事項（Notes）

* 初始化時需要將指定的細胞位置寫入記憶體。
* 計算下一世代時，只能寫入 Back Buffer。
* Buffer 交換應在安全的時機進行。
* VGA 顯示讀取與下一世代寫入必須避免資料衝突。
* 最終需確認 Quartus 是否將記憶體推導為預期的 On-chip RAM。

  
第二部分：tb_grid_memory.v 測試程式
這個檔案是你 C 的測試程式。
它不會燒錄進 DE10-Lite，而是在 ModelSim / QuestaSim 裡面模擬。
這次會測試四個重點：
1.初始化：寫入指定細胞。
2.讀取：確認能讀取正確的細胞。
3.寫入：模擬 B 寫入下一世代。
4.Buffer Swap：確認交換後新世代資料正確。

`timescale 1ns/1ps

module tb_grid_memory;

    // =====================================
    // 1. Testbench signals
    // =====================================

    reg clk;
    reg rst_n;

    // B: Game of Life Logic
    reg [5:0] row_addr;
    wire [79:0] row_above;
    wire [79:0] row_cur;
    wire [79:0] row_below;

    reg row_write_en;
    reg [5:0] row_write_addr;
    reg [79:0] row_next;

    // D: VGA Display
    reg [5:0] display_row;
    reg [6:0] display_col;
    wire display_cell;

    // G: Initialization
    reg init_we;
    reg [5:0] init_row;
    reg [6:0] init_col;
    reg init_data;

    // E: Buffer Swap
    reg swap;

    integer errors;

    // =====================================
    // 2. Clock generation
    // =====================================

    always #10 clk = ~clk;

    // =====================================
    // 3. Instantiate Grid Memory
    // =====================================

    grid_memory dut (
        .clk(clk),
        .rst_n(rst_n),

        .row_addr(row_addr),
        .row_above(row_above),
        .row_cur(row_cur),
        .row_below(row_below),

        .row_write_en(row_write_en),
        .row_write_addr(row_write_addr),
        .row_next(row_next),

        .display_row(display_row),
        .display_col(display_col),
        .display_cell(display_cell),

        .init_we(init_we),
        .init_row(init_row),
        .init_col(init_col),
        .init_data(init_data),

        .swap(swap)
    );

    // =====================================
    // 4. Initialize one cell
    // =====================================

    task init_cell;
        input [5:0] r;
        input [6:0] c;
        input data;
        begin
            @(negedge clk);
            init_we = 1'b1;
            init_row = r;
            init_col = c;
            init_data = data;

            @(posedge clk);
            #1;

            @(negedge clk);
            init_we = 1'b0;
        end
    endtask

    // =====================================
    // 5. Check display cell
    // =====================================

    task check_cell;
        input [5:0] r;
        input [6:0] c;
        input expected;
        begin
            display_row = r;
            display_col = c;

            #2;

            if (display_cell !== expected) begin
                $display(
                    "FAIL: row=%d col=%d got=%b expected=%b",
                    r, c, display_cell, expected
                );
                errors = errors + 1;
            end
            else begin
                $display(
                    "PASS: row=%d col=%d data=%b",
                    r, c, display_cell
                );
            end
        end
    endtask

    // =====================================
    // 6. Main test
    // =====================================

    initial begin

        clk = 0;
        rst_n = 0;

        row_addr = 0;
        row_write_en = 0;
        row_write_addr = 0;
        row_next = 0;

        display_row = 0;
        display_col = 0;

        init_we = 0;
        init_row = 0;
        init_col = 0;
        init_data = 0;

        swap = 0;

        errors = 0;

        // Reset
        #25;
        @(negedge clk);
        rst_n = 1;

        // =================================
        // TEST 1: Initialization
        // =================================

        $display("\nTEST 1: Initialization");

        // Set cell (10,20) to alive
        init_cell(10, 20, 1'b1);

        // Set cell (10,21) to dead
        init_cell(10, 21, 1'b0);

        check_cell(10, 20, 1'b1);
        check_cell(10, 21, 1'b0);

        // =================================
        // TEST 2: Read three rows
        // =================================

        $display("\nTEST 2: Read three rows");

        row_addr = 10;
        #2;

        if (row_cur[20] !== 1'b1) begin
            $display("FAIL: Current row read error");
            errors = errors + 1;
        end
        else begin
            $display("PASS: Current row read");
        end

        // =================================
        // TEST 3: Write next generation
        // =================================

        $display("\nTEST 3: Write next generation");

        row_next = 80'b0;
        row_next[21] = 1'b1;

        @(negedge clk);
        row_write_en = 1'b1;
        row_write_addr = 10;

        @(posedge clk);
        #1;

        @(negedge clk);
        row_write_en = 1'b0;

        // Before swap, old generation remains
        check_cell(10, 20, 1'b1);
        check_cell(10, 21, 1'b0);

        // =================================
        // TEST 4: Buffer Swap
        // =================================

        $display("\nTEST 4: Buffer Swap");

        @(negedge clk);
        swap = 1'b1;

        @(posedge clk);
        #1;

        @(negedge clk);
        swap = 1'b0;

        // After swap, new generation is displayed
        check_cell(10, 20, 1'b0);
        check_cell(10, 21, 1'b1);

        // =================================
        // TEST RESULT
        // =================================

        $display("\n================================");

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("%0d TEST(S) FAILED", errors);

        $display("================================");

        $finish;

    end

endmodule
