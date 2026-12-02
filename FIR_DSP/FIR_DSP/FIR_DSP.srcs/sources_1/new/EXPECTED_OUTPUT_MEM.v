`timescale 1ns/1ps

module EXPECTED_OUTPUT_MEM (
    input wire clk,
    input wire [3:0] addr,
    output wire [319:0] data_out
);

    expected_bram expected_bram (
        .clka(clk),
        .wea(1'b0),
        .addra(addr),
        .dina(319'b0),
        .ena(1'b1),
        .douta(data_out)
    );

endmodule
