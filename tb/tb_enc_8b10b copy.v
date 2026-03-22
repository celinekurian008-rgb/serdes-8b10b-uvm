`timescale 1ns/1ps
module tb_enc_8b10b;

reg        clk, rst_n, k_char;
reg  [7:0] data_in;
wire [9:0] data_out;
wire       rd_out;

enc_8b10b dut (
    .clk(clk), .rst_n(rst_n), .k_char(k_char),
    .data_in(data_in), .data_out(data_out), .rd_out(rd_out)
);

always #5 clk = ~clk;

integer i;
integer pass = 0, fail = 0;

function automatic [3:0] ones_count;
    input [9:0] w;
    ones_count = w[0]+w[1]+w[2]+w[3]+w[4]+w[5]+w[6]+w[7]+w[8]+w[9];
endfunction

initial begin
    $dumpfile("sim/wave.vcd");
    $dumpvars(0, tb_enc_8b10b);

    clk = 0; rst_n = 0; k_char = 0; data_in = 0;
    repeat(4) @(posedge clk);
    rst_n = 1;
    repeat(2) @(posedge clk);   // extra settle cycles after reset

    for (i = 0; i < 256; i = i + 1) begin
        @(negedge clk);          // apply data at NEGEDGE = midpoint before next posedge
        data_in = i[7:0];
        @(posedge clk);          // clock captures stable data_in + stable rd
        #1;
        if (ones_count(data_out) >= 4 && ones_count(data_out) <= 6) begin
            pass = pass + 1;
        end else begin
            $display("FAIL D[%3d] -> 10b=%b  ones=%0d",
                      i, data_out, ones_count(data_out));
            fail = fail + 1;
        end
    end

    $display("========================================");
    $display(" ENCODER TEST RESULTS");
    $display(" PASS : %0d / 256", pass);
    $display(" FAIL : %0d / 256", fail);
    $display("========================================");
    if (fail == 0)
        $display(" ALL 256 DATA CHARACTERS PASS");
    else
        $display(" FAILURES FOUND - check waveform");
    $display("========================================");

    #20 $finish;
end

endmodule

