module life_cell (
    input  wire       alive,
    input  wire [7:0] neighbors,   
    output wire       next_alive   
);

    wire [3:0] count;
    assign count = neighbors[0] + neighbors[1] + neighbors[2] + neighbors[3] + neighbors[4] + neighbors[5] + neighbors[6] + neighbors[7]; 
    assign next_alive = ((count == 3) ||((count == 2) && alive));
endmodule