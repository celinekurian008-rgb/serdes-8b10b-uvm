module enc_8b10b (
    input  wire        clk,
    input  wire        rst_n,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire        k_char,
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire [7:0]  data_in,
    output reg  [9:0]  data_out,
    output reg         rd_out,
    output wire        stall_out
);

reg rd;

function automatic [5:0] encode_5b6b;
    input [4:0] EDCBA;
    input       rd_in;
    casez ({rd_in, EDCBA})
        6'b0_00000: encode_5b6b = 6'b100111;
        6'b0_00001: encode_5b6b = 6'b011101;
        6'b0_00010: encode_5b6b = 6'b101101;
        6'b0_00011: encode_5b6b = 6'b110001;
        6'b0_00100: encode_5b6b = 6'b110101;
        6'b0_00101: encode_5b6b = 6'b101001;
        6'b0_00110: encode_5b6b = 6'b011001;
        6'b0_00111: encode_5b6b = 6'b111000;
        6'b0_01000: encode_5b6b = 6'b111001;
        6'b0_01001: encode_5b6b = 6'b100101;
        6'b0_01010: encode_5b6b = 6'b010101;
        6'b0_01011: encode_5b6b = 6'b110100;
        6'b0_01100: encode_5b6b = 6'b001101;
        6'b0_01101: encode_5b6b = 6'b101100;
        6'b0_01110: encode_5b6b = 6'b011100;
        6'b0_01111: encode_5b6b = 6'b010111;
        6'b0_10000: encode_5b6b = 6'b011011;
        6'b0_10001: encode_5b6b = 6'b100011;
        6'b0_10010: encode_5b6b = 6'b010011;
        6'b0_10011: encode_5b6b = 6'b110010;
        6'b0_10100: encode_5b6b = 6'b001011;
        6'b0_10101: encode_5b6b = 6'b101010;
        6'b0_10110: encode_5b6b = 6'b011010;
        6'b0_10111: encode_5b6b = 6'b111010;
        6'b0_11000: encode_5b6b = 6'b110011;
        6'b0_11001: encode_5b6b = 6'b100110;
        6'b0_11010: encode_5b6b = 6'b010110;
        6'b0_11011: encode_5b6b = 6'b110110;
        6'b0_11100: encode_5b6b = 6'b001110;
        6'b0_11101: encode_5b6b = 6'b101110;
        6'b0_11110: encode_5b6b = 6'b011110;
        6'b0_11111: encode_5b6b = 6'b101011;
        6'b1_00000: encode_5b6b = 6'b011000;
        6'b1_00001: encode_5b6b = 6'b100010;
        6'b1_00010: encode_5b6b = 6'b010010;
        6'b1_00011: encode_5b6b = 6'b110001;
        6'b1_00100: encode_5b6b = 6'b001010;
        6'b1_00101: encode_5b6b = 6'b101001;
        6'b1_00110: encode_5b6b = 6'b011001;
        6'b1_00111: encode_5b6b = 6'b000111;
        6'b1_01000: encode_5b6b = 6'b000110;
        6'b1_01001: encode_5b6b = 6'b100101;
        6'b1_01010: encode_5b6b = 6'b010101;
        6'b1_01011: encode_5b6b = 6'b001011;
        6'b1_01100: encode_5b6b = 6'b110010;
        6'b1_01101: encode_5b6b = 6'b010011;
        6'b1_01110: encode_5b6b = 6'b100011;
        6'b1_01111: encode_5b6b = 6'b101000;
        6'b1_10000: encode_5b6b = 6'b100100;
        6'b1_10001: encode_5b6b = 6'b011100;
        6'b1_10010: encode_5b6b = 6'b101100;
        6'b1_10011: encode_5b6b = 6'b001101;
        6'b1_10100: encode_5b6b = 6'b110100;
        6'b1_10101: encode_5b6b = 6'b010110;
        6'b1_10110: encode_5b6b = 6'b100110;
        6'b1_10111: encode_5b6b = 6'b000101;
        6'b1_11000: encode_5b6b = 6'b001100;
        6'b1_11001: encode_5b6b = 6'b011001;
        6'b1_11010: encode_5b6b = 6'b101001;
        6'b1_11011: encode_5b6b = 6'b001001;
        6'b1_11100: encode_5b6b = 6'b110001;
        6'b1_11101: encode_5b6b = 6'b010001;
        6'b1_11110: encode_5b6b = 6'b100001;
        6'b1_11111: encode_5b6b = 6'b010100;
        default:    encode_5b6b = 6'b000000;
    endcase
endfunction

function automatic [3:0] encode_3b4b;
    input [2:0] HGF;
    input       rd_in;
    casez ({rd_in, HGF})
        4'b0_000: encode_3b4b = 4'b1011;
        4'b0_001: encode_3b4b = 4'b1001;
        4'b0_010: encode_3b4b = 4'b0101;
        4'b0_011: encode_3b4b = 4'b1100;
        4'b0_100: encode_3b4b = 4'b1101;
        4'b0_101: encode_3b4b = 4'b1010;
        4'b0_110: encode_3b4b = 4'b0110;
        4'b0_111: encode_3b4b = 4'b1110;
        4'b1_000: encode_3b4b = 4'b0100;
        4'b1_001: encode_3b4b = 4'b1001;
        4'b1_010: encode_3b4b = 4'b0101;
        4'b1_011: encode_3b4b = 4'b0011;
        4'b1_100: encode_3b4b = 4'b0010;
        4'b1_101: encode_3b4b = 4'b1010;
        4'b1_110: encode_3b4b = 4'b0110;
        4'b1_111: encode_3b4b = 4'b0001;
        default:  encode_3b4b = 4'b0000;
    endcase
endfunction

function automatic reg rd_update6;
    input [5:0] w;
    input       rd_in;
    reg [2:0]   o;
    begin
        o = {2'b00, w[0]} + {2'b00, w[1]} + {2'b00, w[2]}
          + {2'b00, w[3]} + {2'b00, w[4]} + {2'b00, w[5]};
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
        o = {2'b00, w[0]} + {2'b00, w[1]}
          + {2'b00, w[2]} + {2'b00, w[3]};
        if      (o > 2) rd_update4 = 1'b1;
        else if (o < 2) rd_update4 = 1'b0;
        else            rd_update4 = rd_in;
    end
endfunction

// Detect ambiguous D.3/D.5/D.6 at rd=1
// These neutral EDCBA codes collide with D.28/D.26/D.25 at receiver
// Fix: insert D.0 filler this cycle to flip rd to 0, then send real char
wire ambig = (rd == 1'b1) &&
             ((data_in[4:0] == 5'b00011) ||
              (data_in[4:0] == 5'b00101) ||
              (data_in[4:0] == 5'b00110));

assign stall_out = ambig;

// Mux: send filler D.0 when ambig, else real data
wire [7:0]  mux_in  = ambig ? 8'h20 : data_in;
wire [5:0]  sub6    = encode_5b6b(mux_in[4:0], rd);
wire        rd_mid  = rd_update6(sub6, rd);
wire [3:0]  sub4    = encode_3b4b(mux_in[7:5], rd_mid);
wire        rd_next = rd_update4(sub4, rd_mid);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rd       <= 1'b0;
        data_out <= 10'b0;
        rd_out   <= 1'b0;
    end else begin
        data_out <= {sub4, sub6};
        rd       <= rd_next;
        rd_out   <= rd;
    end
end
endmodule
