module dec_8b10b (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [9:0]  data_in,
    output reg  [7:0]  data_out,
    output reg         k_char,
    output reg         disp_err,
    output reg         code_err
);

reg rd;

// decode_6b5b takes {rd_in, w} as input to resolve ambiguous neutral codes
function automatic [5:0] decode_6b5b;
    input [5:0] w;
    input       rd_in;
    casez ({rd_in, w})
        7'b?_011000: decode_6b5b = 6'b1_00000;
        7'b?_100111: decode_6b5b = 6'b1_00000;
        7'b?_011101: decode_6b5b = 6'b1_00001;
        7'b?_100010: decode_6b5b = 6'b1_00001;
        7'b?_010010: decode_6b5b = 6'b1_00010;
        7'b?_101101: decode_6b5b = 6'b1_00010;
        7'b0_110001: decode_6b5b = 6'b1_00011;
        7'b?_001010: decode_6b5b = 6'b1_00100;
        7'b?_110101: decode_6b5b = 6'b1_00100;
        7'b0_101001: decode_6b5b = 6'b1_00101;
        7'b0_011001: decode_6b5b = 6'b1_00110;
        7'b?_000111: decode_6b5b = 6'b1_00111;
        7'b?_111000: decode_6b5b = 6'b1_00111;
        7'b?_000110: decode_6b5b = 6'b1_01000;
        7'b?_111001: decode_6b5b = 6'b1_01000;
        7'b?_100101: decode_6b5b = 6'b1_01001;
        7'b?_010101: decode_6b5b = 6'b1_01010;
        7'b0_110100: decode_6b5b = 6'b1_01011;
        7'b1_001011: decode_6b5b = 6'b1_01011;
        7'b0_001101: decode_6b5b = 6'b1_01100;
        7'b1_110010: decode_6b5b = 6'b1_01100;
        7'b0_101100: decode_6b5b = 6'b1_01101;
        7'b1_010011: decode_6b5b = 6'b1_01101;
        7'b0_011100: decode_6b5b = 6'b1_01110;
        7'b1_100011: decode_6b5b = 6'b1_01110;
        7'b?_010111: decode_6b5b = 6'b1_01111;
        7'b?_101000: decode_6b5b = 6'b1_01111;
        7'b?_011011: decode_6b5b = 6'b1_10000;
        7'b?_100100: decode_6b5b = 6'b1_10000;
        7'b0_100011: decode_6b5b = 6'b1_10001;
        7'b1_011100: decode_6b5b = 6'b1_10001;
        7'b0_010011: decode_6b5b = 6'b1_10010;
        7'b1_101100: decode_6b5b = 6'b1_10010;
        7'b0_110010: decode_6b5b = 6'b1_10011;
        7'b1_001101: decode_6b5b = 6'b1_10011;
        7'b0_001011: decode_6b5b = 6'b1_10100;
        7'b1_110100: decode_6b5b = 6'b1_10100;
        7'b1_010110: decode_6b5b = 6'b1_10101;
        7'b?_101010: decode_6b5b = 6'b1_10101;
        7'b1_100110: decode_6b5b = 6'b1_10110;
        7'b?_011010: decode_6b5b = 6'b1_10110;
        7'b?_000101: decode_6b5b = 6'b1_10111;
        7'b?_111010: decode_6b5b = 6'b1_10111;
        7'b?_001100: decode_6b5b = 6'b1_11000;
        7'b?_110011: decode_6b5b = 6'b1_11000;
        7'b0_100110: decode_6b5b = 6'b1_11001;
        7'b1_011001: decode_6b5b = 6'b1_11001;
        7'b0_010110: decode_6b5b = 6'b1_11010;
        7'b1_101001: decode_6b5b = 6'b1_11010;
        7'b?_001001: decode_6b5b = 6'b1_11011;
        7'b?_110110: decode_6b5b = 6'b1_11011;
        7'b1_110001: decode_6b5b = 6'b1_11100;
        7'b?_001110: decode_6b5b = 6'b1_11100;
        7'b?_010001: decode_6b5b = 6'b1_11101;
        7'b?_101110: decode_6b5b = 6'b1_11101;
        7'b?_011110: decode_6b5b = 6'b1_11110;
        7'b?_100001: decode_6b5b = 6'b1_11110;
        7'b?_010100: decode_6b5b = 6'b1_11111;
        7'b?_101011: decode_6b5b = 6'b1_11111;
        default:     decode_6b5b = 6'b0_00000;
    endcase
endfunction

function automatic [3:0] decode_4b3b;
    input [3:0] w;
    casez (w)
        4'b1011: decode_4b3b = 4'b1_000;
        4'b0100: decode_4b3b = 4'b1_000;
        4'b1001: decode_4b3b = 4'b1_001;
        4'b0101: decode_4b3b = 4'b1_010;
        4'b1100: decode_4b3b = 4'b1_011;
        4'b0011: decode_4b3b = 4'b1_011;
        4'b1101: decode_4b3b = 4'b1_100;
        4'b0010: decode_4b3b = 4'b1_100;
        4'b1010: decode_4b3b = 4'b1_101;
        4'b0110: decode_4b3b = 4'b1_110;
        4'b1110: decode_4b3b = 4'b1_111;
        4'b0001: decode_4b3b = 4'b1_111;
        default: decode_4b3b = 4'b0_000;
    endcase
endfunction

function automatic reg rd_update6;
    input [5:0] w;
    input       rd_in;
    reg [2:0]   o;
    begin
        o = {2'b0,w[0]}+{2'b0,w[1]}+{2'b0,w[2]}+{2'b0,w[3]}+{2'b0,w[4]}+{2'b0,w[5]};
        if      (o > 3) rd_update6 = 1'b1;
        else if (o < 3) rd_update6 = 1'b0;
        else            rd_update6 = rd_in;
    end
endfunction

function automatic reg rd_update4;
    input [3:0] w;
    input       rd_in;
    reg [2:0]   o;
    begin
        o = {2'b0,w[0]}+{2'b0,w[1]}+{2'b0,w[2]}+{2'b0,w[3]};
        if      (o > 2) rd_update4 = 1'b1;
        else if (o < 2) rd_update4 = 1'b0;
        else            rd_update4 = rd_in;
    end
endfunction

wire [5:0] sub6     = data_in[5:0];
wire [3:0] sub4     = data_in[9:6];
wire [5:0] dec6     = decode_6b5b(sub6, rd);   // rd-aware decode
wire [3:0] dec4     = decode_4b3b(sub4);
wire       rd_mid   = rd_update6(sub6, rd);
wire       rd_new   = rd_update4(sub4, rd_mid);
wire [2:0] ones6    = {2'b0,sub6[0]}+{2'b0,sub6[1]}+{2'b0,sub6[2]}
                    + {2'b0,sub6[3]}+{2'b0,sub6[4]}+{2'b0,sub6[5]};
wire       dsp_err_w = ((rd == 1'b1) && (ones6 > 3)) ||
                       ((rd == 1'b0) && (ones6 < 3));

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rd       <= 1'b0;
        data_out <= 8'b0;
        k_char   <= 1'b0;
        disp_err <= 1'b0;
        code_err <= 1'b0;
    end else begin
        data_out <= {dec4[2:0], dec6[4:0]};
        k_char   <= (dec6[4:0] == 5'b11100);
        code_err <= (~dec6[5]) | (~dec4[3]);
        disp_err <= dsp_err_w;
        rd       <= rd_new;
    end
end

endmodule
