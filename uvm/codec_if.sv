interface codec_if(input logic clk);
    logic        rst_n;
    logic        k_char;
    logic [7:0]  data_in;
    logic [9:0]  data_out;
    logic        rd_out;
    logic        stall_out;
endinterface
