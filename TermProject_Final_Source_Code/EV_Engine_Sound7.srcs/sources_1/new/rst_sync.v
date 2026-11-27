
`timescale 1ns / 1ps

module rst_sync (
    input  wire clk100,
    input  wire btn_reset,
    output wire rst
);

    // 2-stage reset synchronizer
    // Power-up initial reset: active high
    (* ASYNC_REG = "TRUE" *)
    reg [1:0] rst_pipe = 2'b11;

    // Asynchronous assertion, synchronous deassertion
    always @(posedge clk100 or posedge btn_reset) begin
        if (btn_reset)
            rst_pipe <= 2'b11;
        else
            rst_pipe <= {rst_pipe[0], 1'b0};
    end

    assign rst = rst_pipe[1];

endmodule

