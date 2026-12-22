`timescale 1ns/1ps
module tb_life_controller;
    localparam N = 5, ROWS = 5, AW = 3;
    localparam LOAD = 2'b00, RUN = 2'b01, PAUSE = 2'b10, STEP = 2'b11;

    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0, load_done = 0, run_en = 0, step_pulse = 0;
    reg [1:0] speed_sel = 0;
    reg swap_safe = 0;
    reg [N-1:0] rd_data;
    wire rd_en, wr_en, swap_buffers, busy, load_active;
    wire [AW-1:0] rd_addr, wr_addr;
    wire [N-1:0] wr_data;
    wire [1:0] mode;
    wire [31:0] generation;

    life_controller #(
        .ROW_WIDTH(N), .ROWS(ROWS), .ADDR_W(AW),
        .SPEED0_CYCLES(12), .SPEED1_CYCLES(8),
        .SPEED2_CYCLES(4), .SPEED3_CYCLES(2)
    ) dut (
        .clk(clk), .rst_n(rst_n), .load_done(load_done),
        .run_en(run_en), .step_pulse(step_pulse), .speed_sel(speed_sel),
        .swap_safe(swap_safe), .rd_data(rd_data),
        .rd_en(rd_en), .rd_addr(rd_addr), .wr_en(wr_en),
        .wr_addr(wr_addr), .wr_data(wr_data), .swap_buffers(swap_buffers),
        .mode(mode), .busy(busy), .load_active(load_active),
        .generation(generation)
    );

    // Minimal model of C, not a replacement for C's actual memory module.
    // Synchronous read (one cycle), front/back banks, swap on rising edge.
    reg [N-1:0] bank_a [0:ROWS-1];
    reg [N-1:0] bank_b [0:ROWS-1];
    reg front_bank;
    reg edge_seed = 0;
    integer r;
    always @(posedge clk) begin
        if (!rst_n) begin
            front_bank <= 0;
            rd_data <= {N{1'b0}};
            for (r = 0; r < ROWS; r = r + 1) begin
                bank_a[r] <= {N{1'b0}};
                bank_b[r] <= {N{1'b0}};
            end
            if (!edge_seed) begin // vertical blinker in center
                bank_a[1] <= 5'b00100;
                bank_a[2] <= 5'b00100;
                bank_a[3] <= 5'b00100;
            end else begin // patterns touching top/bottom/side edges
                bank_a[0] <= 5'b11100;
                bank_a[3] <= 5'b00001;
                bank_a[4] <= 5'b00011;
            end
        end else begin
            if (rd_en)
                rd_data <= front_bank ? bank_b[rd_addr] : bank_a[rd_addr];
            if (wr_en) begin
                if (front_bank) bank_a[wr_addr] <= wr_data;
                else           bank_b[wr_addr] <= wr_data;
            end
            if (swap_buffers) front_bank <= ~front_bank;
        end
    end

    integer errors = 0, writes = 0, swaps = 0;
    reg test_pass = 0;
    integer y, x, dy, dx, yy, xx, neighbors;
    reg [N-1:0] expected, old_row, neighbor_row, new_row;

    function [N-1:0] get_front;
        input integer addr;
        begin
            get_front = front_bank ? bank_b[addr] : bank_a[addr];
        end
    endfunction

    task check;
        input ok;
        input [8*100-1:0] message;
        begin
            if (ok !== 1'b1) begin
                $display("FAIL: %0s at %0t", message, $time);
                errors = errors + 1;
            end
        end
    endtask

    // Independent reference calculation: count every adjacent cell using
    // bounds checks, then compare the entire back bank before every swap.
    always @(posedge clk) begin
        if (!rst_n) begin
            writes = 0;
            swaps = 0;
        end else begin
            if (rd_en) begin
                check(rd_addr < ROWS, "read address in range");
                check(busy && !load_active, "read only during update");
            end
            if (wr_en) begin
                check(wr_addr < ROWS, "write address in range");
                check(wr_addr == writes, "exactly one write in row order");
                check(busy && !load_active, "write only during update");
                writes = writes + 1;
            end
            if (swap_buffers) begin
                check(swap_safe, "swap only when safe");
                check(writes == ROWS, "all rows written before swap");
                check(!wr_en && !rd_en, "no memory operation on swap");
                for (y = 0; y < ROWS; y = y + 1) begin
                    old_row = get_front(y);
                    expected = 0;
                    for (x = 0; x < N; x = x + 1) begin
                        neighbors = 0;
                        for (dy = -1; dy <= 1; dy = dy + 1)
                            for (dx = -1; dx <= 1; dx = dx + 1) begin
                                yy = y + dy;
                                xx = x + dx;
                                if ((dy != 0 || dx != 0) &&
                                    yy >= 0 && yy < ROWS &&
                                    xx >= 0 && xx < N) begin
                                    neighbor_row = get_front(yy);
                                    neighbors = neighbors + neighbor_row[xx];
                                end
                            end
                        expected[x] = (neighbors == 3) ||
                                      (old_row[x] && neighbors == 2);
                    end
                    new_row = front_bank ? bank_a[y] : bank_b[y];
                    if (new_row !== expected) begin
                        $display("FAIL: row %0d expected %b got %b", y,
                                 expected, new_row);
                        errors = errors + 1;
                    end
                end
                writes = 0;
                swaps = swaps + 1;
            end
        end
    end

    task clocks;
        input integer count;
        integer i;
        begin
            for (i = 0; i < count; i = i + 1) begin
                @(posedge clk); #1;
            end
        end
    endtask

    task press_step;
        begin
            @(negedge clk); step_pulse = 1;
            clocks(1);
            check(mode == STEP && busy, "step starts a single update");
            @(negedge clk); step_pulse = 0;
        end
    endtask

    task wait_generation;
        input integer target;
        integer timeout_count;
        begin
            timeout_count = 0;
            while (generation < target && timeout_count < 250) begin
                clocks(1);
                timeout_count = timeout_count + 1;
            end
            check(generation == target, "generation reached expected value");
            check(generation == swaps, "counter matches number of swaps");
        end
    endtask

    task interval_and_pause;
        input [1:0] speed;
        input integer expected_cycles;
        integer waited, target;
        begin
            target = generation + 1;
            @(negedge clk); speed_sel = speed; run_en = 1;
            clocks(1);
            check(mode == RUN && !busy, "run starts in idle");
            waited = 0;
            while (!busy && waited < 30) begin
                clocks(1);
                waited = waited + 1;
            end
            check(waited == expected_cycles, "automatic speed interval");
            // Pause mid-generation: finish atomically, then stay paused.
            @(negedge clk); run_en = 0;
            wait_generation(target);
            check(mode == PAUSE && !busy, "pause after complete generation");
            clocks(20);
            check(generation == target && !busy, "pause holds generation");
        end
    endtask

    initial begin
        clocks(3);
        @(negedge clk); rst_n = 1; run_en = 1;
        clocks(20);
        check(mode == LOAD && load_active && !busy && generation == 0,
              "LOAD blocks RUN until initialization complete");
        check(writes == 0 && swaps == 0, "LOAD does not touch update memory");

        @(negedge clk); run_en = 0; load_done = 1;
        clocks(1);
        check(mode == PAUSE && !load_active, "load_done enters PAUSE");
        @(negedge clk); load_done = 0;
        clocks(20);
        check(generation == 0 && !busy, "PAUSE does not advance");
        $display("PASS CASE: LOAD and PAUSE");

        press_step;
        clocks(50);
        check(writes == ROWS && busy && mode == STEP,
              "all rows complete, waiting for safe swap");
        check(generation == 0 && swaps == 0, "unsafe swap is blocked");
        check(get_front(1) == 5'b00100 && get_front(2) == 5'b00100 &&
              get_front(3) == 5'b00100, "front bank unchanged while waiting");
        @(negedge clk); swap_safe = 1;
        wait_generation(1);
        check(get_front(1) == 0 && get_front(2) == 5'b01110 &&
              get_front(3) == 0, "first step makes horizontal blinker");
        check(mode == PAUSE && !busy, "STEP returns to PAUSE");
        clocks(20);
        check(generation == 1 && swaps == 1, "held safe cannot cause extra swap");
        press_step;
        wait_generation(2);
        check(get_front(1) == 5'b00100 && get_front(2) == 5'b00100 &&
              get_front(3) == 5'b00100, "second step restores vertical blinker");
        clocks(20);
        check(generation == 2 && swaps == 2 && !busy, "one generation per step");
        $display("PASS CASE: STEP, blinker, safe swap");

        interval_and_pause(2'b00, 12);
        interval_and_pause(2'b01, 8);
        interval_and_pause(2'b10, 4);
        interval_and_pause(2'b11, 2);
        $display("PASS CASE: four speeds and atomic pause");

        @(negedge clk); run_en = 1; speed_sel = 2'b11;
        wait_generation(9); // 2 step + 4 speed tests + 3 automatic
        check(mode == RUN, "continuous RUN stays in RUN");
        // Reset in the middle of the following automatic scan.
        while (!busy) clocks(1);
        @(negedge clk); rst_n = 0; run_en = 0; edge_seed = 1;
        clocks(2);
        check(mode == LOAD && generation == 0 && !busy,
              "reset interrupts scan and restarts LOAD");
        @(negedge clk); rst_n = 1;
        clocks(5);
        check(generation == 0 && writes == 0, "reset waits for load_done");
        @(negedge clk); load_done = 1;
        clocks(1);
        @(negedge clk); load_done = 0;
        press_step;
        wait_generation(1);
        clocks(10);
        check(mode == PAUSE && swaps == 1, "edge pattern single step");
        $display("PASS CASE: continuous RUN, mid-update reset and dead edges");

        if (errors == 0) begin
            test_pass = 1;
            $display("ALL LIFE CONTROLLER TESTS PASSED");
        end else $display("%0d LIFE CONTROLLER CHECK(S) FAILED", errors);
        $finish;
    end
    initial begin
        #100000;
        $display("FAIL: overall testbench timeout");
        $finish;
    end
endmodule
