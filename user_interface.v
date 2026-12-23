
module user_interface #(
    parameter DEBOUNCE_CYCLES = 500000
)(
    input wire clk,
    input wire rst_n,

    input wire [9:0] SW,
    input wire [1:0] KEY,

    // E inputs
    input wire [1:0] mode,
    input wire [31:0] generation,
    input wire busy,

    // E outputs
    output wire run_en,
    output reg step_pulse,
    output reg [1:0] speed_sel,

    // G outputs
    output reg [1:0] pattern_select,
    output reg pattern_load,

    // Status
    output wire edit_mode,
    output wire pattern_select_mode,

    // DE10-Lite HEX
    output wire [6:0] HEX0,
    output wire [6:0] HEX1,
    output wire [6:0] HEX2,
    output wire [6:0] HEX3,
    output wire [6:0] HEX4,
    output wire [6:0] HEX5,

    // DE10-Lite LED
    output wire [9:0] LEDR
);

    // E mode encoding
    localparam LOAD  = 2'b00;
    localparam RUN   = 2'b01;
    localparam PAUSE = 2'b10;
    localparam STEP  = 2'b11;

    // ------------------------------------------------
    // 1. Button pulse generators
    // ------------------------------------------------

    wire key0_pulse;
    wire key1_pulse;

    button_pulse #(
        .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)
    ) u_key0 (
        .clk(clk),
        .rst_n(rst_n),
        .key_n(KEY[0]),
        .pulse(key0_pulse)
    );

    button_pulse #(
        .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)
    ) u_key1 (
        .clk(clk),
        .rst_n(rst_n),
        .key_n(KEY[1]),
        .pulse(key1_pulse)
    );

    // ------------------------------------------------
    // 2. Switch synchronizer
    // ------------------------------------------------

    reg sw0_ff1, sw0_ff2;
    reg sw1_ff1, sw1_ff2;
    reg sw2_ff1, sw2_ff2;

    reg sw2_prev;

    always @(posedge clk) begin
        if (!rst_n) begin
            sw0_ff1 <= 1'b0;
            sw0_ff2 <= 1'b0;

            sw1_ff1 <= 1'b0;
            sw1_ff2 <= 1'b0;

            sw2_ff1 <= 1'b0;
            sw2_ff2 <= 1'b0;

            sw2_prev <= 1'b0;
        end
        else begin
            sw0_ff1 <= SW[0];
            sw0_ff2 <= sw0_ff1;

            sw1_ff1 <= SW[1];
            sw1_ff2 <= sw1_ff1;

            sw2_ff1 <= SW[2];
            sw2_ff2 <= sw2_ff1;

            sw2_prev <= sw2_ff2;
        end
    end

    assign edit_mode = sw1_ff2;
    assign pattern_select_mode = sw2_ff2;

    // ------------------------------------------------
    // 3. Run / Pause control
    // ------------------------------------------------

    // SW0 = Run request
    // SW1 = Edit mode
    // SW2 = Pattern selection mode

    assign run_en =
        sw0_ff2 &&
        !sw1_ff2 &&
        !sw2_ff2;

    // ------------------------------------------------
    // 4. Pattern selection
    // ------------------------------------------------

    // Pattern:
    // 00 = Pattern 1
    // 01 = Pattern 2
    // 10 = Pattern 3

    always @(posedge clk) begin
        if (!rst_n) begin
            pattern_select <= 2'b00;
            pattern_load <= 1'b0;
        end
        else begin
            pattern_load <= 1'b0;

            // Change pattern while selecting
            if (sw2_ff2 && key1_pulse) begin
                if (pattern_select == 2'b10)
                    pattern_select <= 2'b00;
                else
                    pattern_select <= pattern_select + 1'b1;
            end

            // Leaving Pattern Select:
            // Generate one-cycle load request for G
            if (sw2_prev && !sw2_ff2)
                pattern_load <= 1'b1;
        end
    end

    // ------------------------------------------------
    // 5. Speed selection
    // ------------------------------------------------

    // 00 = 1 generation / second
    // 01 = 2 generations / second
    // 10 = 5 generations / second
    // 11 = 10 generations / second

    always @(posedge clk) begin
        if (!rst_n) begin
            speed_sel <= 2'b00;
        end
        else if (key0_pulse) begin
            speed_sel <= speed_sel + 1'b1;
        end
    end

    // ------------------------------------------------
    // 6. Step control
    // ------------------------------------------------

    always @(posedge clk) begin
        if (!rst_n) begin
            step_pulse <= 1'b0;
        end
        else begin
            step_pulse <= 1'b0;

            // Step only when:
            // 1. User requests Pause
            // 2. E really is in PAUSE
            // 3. E scheduler is idle
            // 4. Not in Edit mode
            // 5. Not in Pattern Select mode

            if (key1_pulse &&
                mode == PAUSE &&
                !busy &&
                !sw1_ff2 &&
                !sw2_ff2 &&
                !sw0_ff2) begin

                step_pulse <= 1'b1;
            end
        end
    end

    // ------------------------------------------------
    // 7. HEX display
    // ------------------------------------------------

    wire [6:0] hex0_seg;
    wire [6:0] hex1_seg;
    wire [6:0] hex2_seg;
    wire [6:0] hex3_seg;

    wire [6:0] hex4_seg;
    wire [6:0] hex5_seg;

    hex_decoder u_hex0 (
        .data(generation[3:0]),
        .seg(hex0_seg)
    );

    hex_decoder u_hex1 (
        .data(generation[7:4]),
        .seg(hex1_seg)
    );

    hex_decoder u_hex2 (
        .data(generation[11:8]),
        .seg(hex2_seg)
    );

    hex_decoder u_hex3 (
        .data(generation[15:12]),
        .seg(hex3_seg)
    );

    // HEX4: speed or pattern number
    // HEX5: speed tens or letter P

    reg [3:0] hex4_data;
    reg [3:0] hex5_data;

    always @(*) begin
        if (sw2_ff2) begin
            // Pattern selection display
            hex5_data = 4'hA; // Approximate P
            case (pattern_select)
                2'b00: hex4_data = 4'h1;
                2'b01: hex4_data = 4'h2;
                2'b10: hex4_data = 4'h3;
                default: hex4_data = 4'h1;
            endcase
        end
        else begin
            // Speed display
            case (speed_sel)
                2'b00: begin
                    hex5_data = 4'h0;
                    hex4_data = 4'h1;
                end
                2'b01: begin
                    hex5_data = 4'h0;
                    hex4_data = 4'h2;
                end
                2'b10: begin
                    hex5_data = 4'h0;
                    hex4_data = 4'h5;
                end
                2'b11: begin
                    hex5_data = 4'h1;
                    hex4_data = 4'h0;
                end
                default: begin
                    hex5_data = 4'h0;
                    hex4_data = 4'h1;
                end
            endcase
        end
    end

    hex_decoder u_hex4 (
        .data(hex4_data),
        .seg(hex4_seg)
    );

    hex_decoder u_hex5 (
        .data(hex5_data),
        .seg(hex5_seg)
    );

    assign HEX0 = hex0_seg;
    assign HEX1 = hex1_seg;
    assign HEX2 = hex2_seg;
    assign HEX3 = hex3_seg;
    assign HEX4 = hex4_seg;
    assign HEX5 = hex5_seg;

    // ------------------------------------------------
    // 8. LED display
    // ------------------------------------------------

    assign LEDR[0] = (mode == RUN);
    assign LEDR[1] = edit_mode;
    assign LEDR[2] = pattern_select_mode;
    assign LEDR[3] = busy;

    assign LEDR[9:4] = 6'b000000;

endmodule
