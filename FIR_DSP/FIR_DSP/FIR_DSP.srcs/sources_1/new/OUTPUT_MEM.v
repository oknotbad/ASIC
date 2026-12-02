module OUTPUT_MEM (
    input wire clk,
    input wire we,
    input wire [3:0] addr_wr,
    input wire [3:0] addr_rd,
    input wire [319:0] data_in,
    output wire [319:0] data_out
);

    output_mem output_bram (
        .clka(clk),
        .wea(we),
        .addra(we ? addr_wr : addr_rd),
        .dina(data_in),
        .ena(1'b1),
        .douta(data_out)
    );

endmodule