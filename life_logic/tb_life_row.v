`timescale 1ns/1ps
module tb_life_row;

    localparam N = 5;

    reg  [N-1:0] row_above;
    reg  [N-1:0] row_cur;
    reg  [N-1:0] row_below;
    wire [N-1:0] row_next;

    integer errors = 0;

    life_row #(.N(N)) dut (
        .row_above ( row_above ),
        .row_cur   ( row_cur ),
        .row_below ( row_below ),
        .row_next  ( row_next )
    );


    task check(input [N-1:0] a, input [N-1:0] c, input [N-1:0] b,
               input [N-1:0] expected);
        begin
            row_above = a;
            row_cur   = c;
            row_below = b;
            #10;
            if ( row_next !== expected ) begin
                $display("FAIL: above=%b cur=%b below=%b  got=%b expected=%b",
                         a, c, b, row_next, expected);
                errors = errors + 1;
            end else
                $display("PASS: above=%b cur=%b below=%b  -> %b",
                         a, c, b, row_next);
        end
    endtask


    initial begin
        check(5'b00000, 5'b00100, 5'b00100, 5'b00000);
        check(5'b00100, 5'b00100, 5'b00100, 5'b01110);
        check(5'b00100, 5'b00100, 5'b00000, 5'b00000);
        check(5'b00000, 5'b00000, 5'b01110, 5'b00100);
        check(5'b00000, 5'b01110, 5'b00000, 5'b00100);
        check(5'b00000, 5'b01100, 5'b01100, 5'b01100);
        check(5'b10000, 5'b10000, 5'b10000, 5'b11000);
        check(5'b00001, 5'b00001, 5'b00001, 5'b00011);

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TEST(S) FAILED", errors);
        $finish;
    end

endmodule