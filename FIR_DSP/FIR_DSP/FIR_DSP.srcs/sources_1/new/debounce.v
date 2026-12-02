

module debounce (
    input wire clk,
    input wire btn_in,
    output reg btn_out
);
    localparam DEBOUNCE_CNT = 20'd800000; // 100 ms @ 8 MHz
    reg [19:0] counter;
    reg btn_reg;

    always @(posedge clk) begin
        btn_reg <= btn_in;
        if (btn_reg != btn_in) begin
            counter <= 0;
        end else if (counter < DEBOUNCE_CNT) begin
            counter <= counter + 1;
        end
    end

    always @(posedge clk) begin
        if (counter == DEBOUNCE_CNT) begin
            btn_out <= btn_in;
        end
    end
endmodule