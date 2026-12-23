
`timescale 1ns/1ps

module tb_user_interface;

    reg clk;
    reg rst_n;

    reg [9:0] SW;
    reg [1:0] KEY;

    // Simulated E outputs
    reg [1:0] mode;
    reg [31:0] generation;
    reg busy;

    wire run_en;
    wire step_pulse;
    wire [1:0] speed_sel;

    wire [1:0] pattern_select;
    wire pattern_load;

    wire edit_mode;
    wire pattern_select_mode;

    wire [6:0] HEX0;
    wire [6:0] HEX1;
    wire [6:0] HEX2;
    wire [6:0] HEX3;
    wire [6:0] HEX4;
    wire [6:0] HEX5;

    wire [9:0] LEDR;

    integer step_count;
    integer load_count;
    integer speed_press_count;

    localparam LOAD  = 2'b00;
    localparam RUN   = 2'b01;
    localparam PAUSE = 2'b10;
    localparam STEP  = 2'b11;

    // Small debounce value for simulation
    user_interface #(
        .DEBOUNCE_CYCLES(3)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),

        .SW(SW),
        .KEY(KEY),

        .mode(mode),
        .generation(generation),
        .busy(busy),

        .run_en(run_en),
        .step_pulse(step_pulse),
        .speed_sel(speed_sel),

        .pattern_select(pattern_select),
        .pattern_load(pattern_load),

        .edit_mode(edit_mode),
        .pattern_select_mode(pattern_select_mode),

        .HEX0(HEX0),
        .HEX1(HEX1),
        .HEX2(HEX2),
        .HEX3(HEX3),
        .HEX4(HEX4),
        .HEX5(HEX5),

        .LEDR(LEDR)
    );

    // ------------------------------------------------
    // Clock: 50 MHz
    // ------------------------------------------------

    always #10 clk = ~clk;

    // ------------------------------------------------
    // Count output pulses
    // ------------------------------------------------

    always @(posedge clk) begin
        if (!rst_n) begin
            step_count <= 0;
            load_count <= 0;
            speed_press_count <= 0;
        end
        else begin
            if (step_pulse)
                step_count <= step_count + 1;

            if (pattern_load)
                load_count <= load_count + 1;
        end
    end

    // ------------------------------------------------
    // Test tasks
    // ------------------------------------------------

    task wait_clocks;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1)
                @(posedge clk);
            #1;
        end
    endtask

    task press_key0;
        begin
            KEY[0] = 1'b0;
            wait_clocks(12);

            KEY[0] = 1'b1;
            wait_clocks(12);
        end
    endtask

    task press_key1;
        begin
            KEY[1] = 1'b0;
            wait_clocks(12);

            KEY[1] = 1'b1;
            wait_clocks(12);
        end
    endtask

    task check;
        input condition;
        input [255:0] message;
        begin
            if (condition)
                $display("PASS: %0s", message);
            else begin
                $display("FAIL: %0s", message);
                $stop;
            end
        end
    endtask

    // ------------------------------------------------
    // Main test
    // ------------------------------------------------

    initial begin

        clk = 0;
        rst_n = 0;

        SW = 10'b0;
        KEY = 2'b11;

        mode = LOAD;
        generation = 32'd0;
        busy = 0;

        step_count = 0;
        load_count = 0;
        speed_press_count = 0;

        $display("");
        $display("================================");
        $display(" F MODULE TEST START");
        $display("================================");

        // --------------------------------------------
        // TEST 1: RESET
        // --------------------------------------------

        $display("");
        $display("TEST 1: RESET");

        wait_clocks(5);
        rst_n = 1;
        wait_clocks(5);

        check(
            pattern_select == 2'b00,
            "Initial Pattern"
        );

        check(
            speed_sel == 2'b00,
            "Initial Speed"
        );

        check(
            run_en == 0,
            "Initial Run Disabled"
        );

        // --------------------------------------------
        // TEST 2: PATTERN SELECTION
        // --------------------------------------------

        $display("");
        $display("TEST 2: PATTERN SELECTION");

        SW[2] = 1;
        wait_clocks(8);

        check(
            pattern_select_mode == 1,
            "Enter Pattern Select"
        );

        // Pattern 1 -> Pattern 2
        press_key1;

        check(
            pattern_select == 2'b01,
            "Pattern 2"
        );

        // Pattern 2 -> Pattern 3
        press_key1;

        check(
            pattern_select == 2'b10,
            "Pattern 3"
        );

        // Pattern 3 -> Pattern 1
        press_key1;

        check(
            pattern_select == 2'b00,
            "Pattern Cycle"
        );

        // --------------------------------------------
        // TEST 3: PATTERN LOAD
        // --------------------------------------------

        $display("");
        $display("TEST 3: PATTERN LOAD");

        SW[2] = 0;
        wait_clocks(8);

        check(
            pattern_load == 0,
            "Pattern Load Pulse Finished"
        );

        check(
            load_count == 1,
            "Exactly One Pattern Load"
        );

        // --------------------------------------------
        // TEST 4: SPEED SELECTION
        // --------------------------------------------

        $display("");
        $display("TEST 4: SPEED SELECTION");

        press_key0;

        check(
            speed_sel == 2'b01,
            "Speed 2"
        );

        press_key0;

        check(
            speed_sel == 2'b10,
            "Speed 5"
        );

        press_key0;

        check(
            speed_sel == 2'b11,
            "Speed 10"
        );

        press_key0;

        check(
            speed_sel == 2'b00,
            "Speed Cycle"
        );

        // --------------------------------------------
        // TEST 5: STEP
        // --------------------------------------------

        $display("");
        $display("TEST 5: STEP");

        SW[0] = 0;
        SW[1] = 0;
        SW[2] = 0;

        mode = PAUSE;
        busy = 0;

        wait_clocks(5);

        press_key1;

        check(
            step_count == 1,
            "One Step Pulse"
        );

        // --------------------------------------------
        // TEST 6: STEP BLOCKED DURING RUN
        // --------------------------------------------

        $display("");
        $display("TEST 6: RUN MODE");

        mode = RUN;
        SW[0] = 1;

        wait_clocks(5);

        check(
            run_en == 1,
            "Run Enabled"
        );

        press_key1;

        check(
            step_count == 1,
            "Step Ignored During RUN"
        );

        // --------------------------------------------
        // TEST 7: EDIT MODE
        // --------------------------------------------

        $display("");
        $display("TEST 7: EDIT MODE");

        SW[1] = 1;
        wait_clocks(5);

        check(
            edit_mode == 1,
            "Edit Mode Enabled"
        );

        check(
            run_en == 0,
            "Run Disabled During EDIT"
        );

        // --------------------------------------------
        // TEST 8: BUSY
        // --------------------------------------------

        $display("");
        $display("TEST 8: BUSY");

        SW[1] = 0;
        SW[0] = 0;

        mode = PAUSE;
        busy = 1;

        wait_clocks(5);

        press_key1;

        check(
            step_count == 1,
            "Step Blocked While Busy"
        );

        // --------------------------------------------
        // TEST 9: GENERATION DISPLAY
        // --------------------------------------------

        $display("");
        $display("TEST 9: GENERATION DISPLAY");

        generation = 32'h00001234;
        wait_clocks(3);

        check(
            HEX0 == 7'b0011001,
            "HEX0 Displays 4"
        );

        check(
            HEX1 == 7'b0110000,
            "HEX1 Displays 3"
        );

        check(
            HEX2 == 7'b0100100,
            "HEX2 Displays 2"
        );

        check(
            HEX3 == 7'b1111001,
            "HEX3 Displays 1"
        );

        // --------------------------------------------
        // TEST 10: BUTTON LONG PRESS
        // --------------------------------------------

        $display("");
        $display("TEST 10: BUTTON DEBOUNCE");

        mode = PAUSE;
        busy = 0;

        press_key0;

        check(
            speed_sel == 2'b01,
            "One Press Generates One Speed Change"
        );

        // --------------------------------------------
        // FINISH
        // --------------------------------------------

        $display("");
        $display("================================");
        $display(" ALL TESTS COMPLETED");
        $display(" Step Count = %0d", step_count);
        $display(" Load Count = %0d", load_count);
        $display("================================");

        #100;
        $finish;

    end

endmodule
