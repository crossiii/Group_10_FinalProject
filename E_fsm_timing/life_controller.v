// Member E: Game of Life control and row-update scheduler.
// Verilog-2001; all control signals are synchronous to clk (50 MHz on DE10-Lite).
module life_controller #(
    parameter ROW_WIDTH = 80,
    parameter ROWS = 60,
    parameter ADDR_W = (ROWS <= 1) ? 1 : $clog2(ROWS),
    // Clock cycles between completed generation and next automatic start.
    parameter SPEED0_CYCLES = 50_000_000, // about 1 generation/s
    parameter SPEED1_CYCLES = 25_000_000, // about 2 generations/s
    parameter SPEED2_CYCLES = 10_000_000, // about 5 generations/s
    parameter SPEED3_CYCLES = 5_000_000   // about 10 generations/s
) (
    input  wire                 clk,
    input  wire                 rst_n,         // synchronous, active low
    input  wire                 load_done,     // G: initial pattern is ready
    input  wire                 run_en,        // F: 1=run, 0=pause
    input  wire                 step_pulse,    // F: one-clock pulse
    input  wire [1:0]           speed_sel,     // F: speed setting
    input  wire                 swap_safe,     // A/D/C: safe to change front bank
    input  wire [ROW_WIDTH-1:0] rd_data,       // C: registered front-bank row

    output reg                  rd_en,         // C: request one front-bank row
    output reg  [ADDR_W-1:0]    rd_addr,
    output reg                  wr_en,         // C: write one back-bank row
    output wire [ADDR_W-1:0]    wr_addr,
    output wire [ROW_WIDTH-1:0] wr_data,
    output wire                 swap_buffers,  // C: exactly one cycle at commit

    output reg  [1:0]           mode,          // F: mode encoding below
    output wire                 busy,
    output wire                 load_active,   // G: may initialize front bank
    output reg  [31:0]          generation    // F: binary generation number
);
    // Main FSM: mode visible to the user.
    localparam LOAD  = 2'b00,
               RUN   = 2'b01,
               PAUSE = 2'b10,
               STEP  = 2'b11;

    // The scheduler is a second FSM because a generation takes many clocks.
    localparam IDLE      = 4'd0,
               ABOVE_REQ = 4'd1,
               ABOVE_CAP = 4'd2,
               CUR_REQ   = 4'd3,
               CUR_CAP   = 4'd4,
               BELOW_REQ = 4'd5,
               BELOW_CAP = 4'd6,
               WRITE_ROW = 4'd7,
               WAIT_SWAP = 4'd8;

    reg [3:0] sched_state;
    reg [ADDR_W-1:0] scan_row;
    reg [ROW_WIDTH-1:0] row_above, row_cur, row_below;
    wire [ROW_WIDTH-1:0] row_next;

    // B's unchanged combinational module computes one complete next row.
    life_row #(.N(ROW_WIDTH)) u_life_row (
        .row_above (row_above),
        .row_cur   (row_cur),
        .row_below (row_below),
        .row_next  (row_next)
    );

    assign busy        = (sched_state != IDLE);
    assign load_active = (mode == LOAD);
    assign wr_addr     = scan_row;
    assign wr_data     = row_next;
    // C samples this at the rising edge. On that same edge we count the
    // generation and leave WAIT_SWAP, so a high swap_safe cannot double-swap.
    assign swap_buffers = rst_n && (sched_state == WAIT_SWAP) && swap_safe;

    // Generation rate divider: a clock enable, NOT a newly generated clock.
    reg [31:0] tick_count;
    reg [31:0] period_cycles;
    reg [1:0] speed_prev;
    wire tick_due;

    always @* begin
        case (speed_sel)
            2'b00: period_cycles = SPEED0_CYCLES;
            2'b01: period_cycles = SPEED1_CYCLES;
            2'b10: period_cycles = SPEED2_CYCLES;
            2'b11: period_cycles = SPEED3_CYCLES;
            default: period_cycles = SPEED0_CYCLES;
        endcase
    end
    assign tick_due = (speed_prev == speed_sel) &&
                      ((period_cycles <= 1) ||
                       (tick_count >= period_cycles - 32'd1));

    always @(posedge clk) begin
        if (!rst_n) begin
            tick_count <= 32'd0;
            speed_prev <= 2'b00;
        end else begin
            speed_prev <= speed_sel;
            if (mode != RUN || !run_en || busy ||
                speed_prev != speed_sel || tick_due)
                tick_count <= 32'd0;
            else
                tick_count <= tick_count + 32'd1;
        end
    end

    // Drive C's memory ports. The data returned by C after the REQ clock is
    // captured one clock later in the corresponding CAP state.
    always @* begin
        rd_en   = 1'b0;
        rd_addr = {ADDR_W{1'b0}};
        wr_en   = 1'b0;
        if (rst_n) begin
            case (sched_state)
                ABOVE_REQ: begin
                    if (scan_row != 0) begin
                        rd_en   = 1'b1;
                        rd_addr = scan_row - 1'b1;
                    end
                end
                CUR_REQ: begin
                    rd_en   = 1'b1;
                    rd_addr = scan_row;
                end
                BELOW_REQ: begin
                    if (scan_row != ROWS-1) begin
                        rd_en   = 1'b1;
                        rd_addr = scan_row + 1'b1;
                    end
                end
                WRITE_ROW: wr_en = 1'b1;
                default: begin end
            endcase
        end
    end

    // Main FSM and scheduler state registers.
    always @(posedge clk) begin
        if (!rst_n) begin
            mode        <= LOAD;
            sched_state <= IDLE;
            scan_row    <= {ADDR_W{1'b0}};
            row_above   <= {ROW_WIDTH{1'b0}};
            row_cur     <= {ROW_WIDTH{1'b0}};
            row_below   <= {ROW_WIDTH{1'b0}};
            generation  <= 32'd0;
        end else begin
            case (sched_state)
                IDLE: begin
                    case (mode)
                        LOAD: begin
                            if (load_done)
                                mode <= run_en ? RUN : PAUSE;
                        end
                        PAUSE: begin
                            if (run_en)
                                mode <= RUN;
                            else if (step_pulse) begin
                                mode        <= STEP;
                                scan_row    <= {ADDR_W{1'b0}};
                                sched_state <= ABOVE_REQ;
                            end
                        end
                        RUN: begin
                            if (!run_en) begin
                                // A step arriving on the transition to PAUSE
                                // is also accepted.
                                if (step_pulse) begin
                                    mode        <= STEP;
                                    scan_row    <= {ADDR_W{1'b0}};
                                    sched_state <= ABOVE_REQ;
                                end else
                                    mode <= PAUSE;
                            end else if (tick_due) begin
                                scan_row    <= {ADDR_W{1'b0}};
                                sched_state <= ABOVE_REQ;
                            end
                        end
                        STEP: mode <= run_en ? RUN : PAUSE; // defensive
                        default: mode <= LOAD;
                    endcase
                end
                ABOVE_REQ: begin
                    // Outside the top edge is always dead. No invalid read.
                    if (scan_row == 0) begin
                        row_above   <= {ROW_WIDTH{1'b0}};
                        sched_state <= CUR_REQ;
                    end else
                        sched_state <= ABOVE_CAP;
                end
                ABOVE_CAP: begin
                    row_above   <= rd_data;
                    sched_state <= CUR_REQ;
                end
                CUR_REQ: sched_state <= CUR_CAP;
                CUR_CAP: begin
                    row_cur     <= rd_data;
                    sched_state <= BELOW_REQ;
                end
                BELOW_REQ: begin
                    // Outside the bottom edge is always dead.
                    if (scan_row == ROWS-1) begin
                        row_below   <= {ROW_WIDTH{1'b0}};
                        sched_state <= WRITE_ROW;
                    end else
                        sched_state <= BELOW_CAP;
                end
                BELOW_CAP: begin
                    row_below   <= rd_data;
                    sched_state <= WRITE_ROW;
                end
                WRITE_ROW: begin
                    // wr_en is high for this clock; B's result is written to
                    // the back bank before taking the next row.
                    if (scan_row == ROWS-1)
                        sched_state <= WAIT_SWAP;
                    else begin
                        scan_row    <= scan_row + 1'b1;
                        sched_state <= ABOVE_REQ;
                    end
                end
                WAIT_SWAP: begin
                    // Never expose a partially updated generation.
                    if (swap_safe) begin
                        generation  <= generation + 32'd1;
                        sched_state <= IDLE;
                        mode        <= run_en ? RUN : PAUSE;
                    end
                end
                default: begin
                    sched_state <= IDLE;
                    mode        <= LOAD;
                end
            endcase
        end
    end
endmodule
