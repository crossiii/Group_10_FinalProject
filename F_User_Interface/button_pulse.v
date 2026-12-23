
module button_pulse #(
    parameter DEBOUNCE_CYCLES = 500000
)(
    input  wire clk,
    input  wire rst_n,
    input  wire key_n,
    output reg  pulse
);

    localparam COUNT_W =
        (DEBOUNCE_CYCLES <= 1) ? 1 : $clog2(DEBOUNCE_CYCLES);

    reg key_ff1;
    reg key_ff2;

    reg key_state;
    reg [COUNT_W-1:0] count;

    // Two-stage synchronizer
    always @(posedge clk) begin
        if (!rst_n) begin
            key_ff1 <= 1'b1;
            key_ff2 <= 1'b1;
        end
        else begin
            key_ff1 <= key_n;
            key_ff2 <= key_ff1;
        end
    end

    // Debounce and falling-edge pulse
    always @(posedge clk) begin
        if (!rst_n) begin
            key_state <= 1'b1;
            count <= 0;
            pulse <= 1'b0;
        end
        else begin
            pulse <= 1'b0;

            if (key_ff2 == key_state) begin
                count <= 0;
            end
            else if (count >= DEBOUNCE_CYCLES - 1) begin
                key_state <= key_ff2;
                count <= 0;

                // Active-low button pressed
                if (key_state && !key_ff2)
                    pulse <= 1'b1;
            end
            else begin
                count <= count + 1'b1;
            end
        end
    end

endmodule
