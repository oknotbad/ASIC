`timescale 1ns/1ps

module INPUT_MEM (
    input wire clk,
    input wire [3:0] addr,
    output wire [319:0] data_out
);
    
    input_bram u_input_bram (
        .clka(clk),
        .wea(1'b0),
        .addra(addr),
        .dina(320'b0),
        .ena(1'b1),
        .douta(data_out)
    );

endmodule