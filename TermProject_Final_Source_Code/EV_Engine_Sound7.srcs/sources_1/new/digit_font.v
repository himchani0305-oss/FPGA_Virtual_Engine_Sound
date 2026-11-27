
`timescale 1ns / 1ps

module digit_font(
    input wire [3:0] digit,
    input wire [2:0] row,
    input wire [2:0] col,
    output wire pixel_on
);

    reg [34:0] bitmap;

    always @(*) begin
        case (digit)
            4'd0: bitmap = 35'b01110_10001_10011_10101_11001_10001_01110;
            4'd1: bitmap = 35'b00100_01100_00100_00100_00100_00100_01110;
            4'd2: bitmap = 35'b01110_10001_00001_00010_00100_01000_11111;
            4'd3: bitmap = 35'b11110_00001_00001_01110_00001_00001_11110;
            4'd4: bitmap = 35'b00010_00110_01010_10010_11111_00010_00010;
            4'd5: bitmap = 35'b11111_10000_10000_11110_00001_00001_11110;
            4'd6: bitmap = 35'b01110_10000_10000_11110_10001_10001_01110;
            4'd7: bitmap = 35'b11111_00001_00010_00100_01000_01000_01000;
            4'd8: bitmap = 35'b01110_10001_10001_01110_10001_10001_01110;
            4'd9: bitmap = 35'b01110_10001_10001_01111_00001_00001_01110;
            default: bitmap = 35'd0;
        endcase
    end

    assign pixel_on =
        ((row < 3'd7) && (col < 3'd5))
        ? bitmap[34 - (row * 5 + col)]
        : 1'b0;

endmodule
