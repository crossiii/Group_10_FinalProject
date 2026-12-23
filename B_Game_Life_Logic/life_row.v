module life_row #(parameter N = 80) (
    input  wire [N-1:0] row_above,  
    input  wire [N-1:0] row_cur,     
    input  wire [N-1:0] row_below,  
    output wire [N-1:0] row_next   
);


    wire [N+1:0] above_p;
    assign above_p = {1'b0, row_above , 1'b0};
    wire [N+1:0] cur_p;
    assign cur_p = {1'b0, row_cur , 1'b0};
    wire [N+1:0] below_p;
    assign below_p = {1'b0, row_below , 1'b0};

    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_cell
            life_cell u_cell (
                .alive      ( cur_p[i+1] ),
                .neighbors  ( { above_p[i] , above_p[i+1] , above_p[i+2] ,
                                cur_p[i] ,                  cur_p[i+2] ,
                                below_p[i] , below_p[i+1] , below_p[i+2] } ),
                .next_alive ( row_next[i] )
            );
        end
    endgenerate
endmodule