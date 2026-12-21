`timescale 1ns/1ps
module tb_life_cell;

    reg        alive;
    reg  [7:0] neighbors;
    wire       next_alive;

    integer errors = 0;

    life_cell dut (
        .alive      ( alive ),
        .neighbors  ( neighbors ),
        .next_alive ( next_alive )
    );

    task check(input a, input [7:0] n, input expected);
        begin
            alive     = a;
            neighbors = n;
            #10;
            if ( next_alive !== expected ) begin
                $display("FAIL: alive=%b neighbors=%b  got=%b expected=%b",
                         a, n, next_alive, expected);
                errors = errors + 1;
            end else
                $display("PASS: alive=%b neighbors=%b  -> %b", a, n, next_alive);
        end
    endtask

    initial begin
        check(1'b0, 8'b0000_0011, 1'b0);
        check(1'b0, 8'b0000_0111, 1'b1);
        check(1'b1, 8'b0000_0001, 1'b0);
        check(1'b1, 8'b0000_0011, 1'b1);
        check(1'b1, 8'b0000_0111, 1'b1);
        check(1'b1, 8'b0000_1111, 1'b0);
        check(1'b0, 8'b0000_0000, 1'b0);
        check(1'b1, 8'b1111_1111, 1'b0);
        check(1'b0, 8'b1010_0100, 1'b1);

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TEST(S) FAILED", errors);
        $finish;
    end

endmodule