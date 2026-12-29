module grid_memory (
    input wire clk,
    input wire rst_n,

    // =================================
    // B: Game of Life Logic
    // =================================
    input wire [5:0] row_addr,

    output reg [79:0] row_above,
    output reg [79:0] row_cur,
    output reg [79:0] row_below,

    input wire row_write_en,
    input wire [5:0] row_write_addr,
    input wire [79:0] row_next,

    // =================================
    // D: VGA Display
    // =================================
    input wire [5:0] display_row,
    input wire [6:0] display_col,
    output reg display_cell,

    // =================================
    // G: Pattern & Initialization
    // =================================
    input wire init_we,
    input wire [5:0] init_row,
    input wire [6:0] init_col,
    input wire init_data,

    // =================================
    // E: FSM & Timing
    // =================================
    input wire swap
);

    // =================================
    // Grid parameters
    // =================================
    localparam WIDTH  = 80;
    localparam HEIGHT = 60;

    // =================================
    // Double Buffer A / B
    // =================================
    reg [79:0] buffer_a [0:59];
    reg [79:0] buffer_b [0:59];

    // 0 = A is current, B is next
    // 1 = B is current, A is next
    reg front_sel;

    // =================================
    // Write control and buffer swap
    // =================================
    integer i;

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            front_sel <= 1'b0;
        end

        else begin

            // G: Initialize both buffers
            if (init_we) begin
                if (init_row < HEIGHT &&
                    init_col < WIDTH) begin

                    buffer_a[init_row][init_col] <= init_data;
                    buffer_b[init_row][init_col] <= init_data;

                end
            end

            // B: Write next generation
            else if (row_write_en) begin

                if (row_write_addr < HEIGHT) begin

                    if (front_sel == 1'b0) begin

                        // A is current, write B
                        buffer_b[row_write_addr] <= row_next;

                    end

                    else begin

                        // B is current, write A
                        buffer_a[row_write_addr] <= row_next;

                    end

                end
            end

            // E: Swap current and next buffers
            if (swap) begin
                front_sel <= ~front_sel;
            end

        end
    end

    // =================================
    // B: Read three neighboring rows
    // =================================
    always @(*) begin

        row_above = 80'b0;
        row_cur   = 80'b0;
        row_below = 80'b0;

        if (row_addr < HEIGHT) begin

            for (i = 0; i < WIDTH; i = i + 1) begin

                // Read current buffer A
                if (front_sel == 1'b0) begin

                    row_cur[i] = buffer_a[row_addr][i];

                    if (row_addr > 0)
                        row_above[i] =
                            buffer_a[row_addr - 1'b1][i];

                    if (row_addr < HEIGHT - 1)
                        row_below[i] =
                            buffer_a[row_addr + 1'b1][i];

                end

                // Read current buffer B
                else begin

                    row_cur[i] = buffer_b[row_addr][i];

                    if (row_addr > 0)
                        row_above[i] =
                            buffer_b[row_addr - 1'b1][i];

                    if (row_addr < HEIGHT - 1)
                        row_below[i] =
                            buffer_b[row_addr + 1'b1][i];

                end

            end
        end
    end

    // =================================
    // D: Read one cell for VGA display
    // =================================
    always @(*) begin

        display_cell = 1'b0;

        if (display_row < HEIGHT &&
            display_col < WIDTH) begin

            if (front_sel == 1'b0)
                display_cell =
                    buffer_a[display_row][display_col];

            else
                display_cell =
                    buffer_b[display_row][display_col];

        end
    end

endmodule
