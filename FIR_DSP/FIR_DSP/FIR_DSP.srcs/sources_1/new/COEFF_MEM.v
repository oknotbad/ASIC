`timescale 1ns / 1ps
module COEFF_MEM(
    input wire clk,
    input wire [5:0] addr,
    output wire [15:0] data_out
);

    coeff_bram coeff_bram (
        .clka(clk),
        .wea(1'b0),
        .addra(addr),
        .dina(16'b0),
        .ena(1'b1),
        .douta(data_out)
    );
    
endmodule
