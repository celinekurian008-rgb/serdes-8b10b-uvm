`timescale 1ns/1ps
module tb_enc_8b10b;

reg        clk, rst_n, k_char;
reg  [7:0] data_in;
wire [9:0] data_out;
wire       rd_out;
wire       stall_out;

enc_8b10b dut (
    .clk(clk), .rst_n(rst_n), .k_char(k_char),
    .data_in(data_in), .data_out(data_out),
    .rd_out(rd_out), .stall_out(stall_out)
);

always #5 clk = ~clk;

integer i;
integer pass = 0, fail = 0, stall_count = 0, total_cycles = 0;
reg     was_stall;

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
    repeat(2) @(posedge clk);

    i = 0;
    while (i < 256) begin
        // Step 1: apply data at negedge
        @(negedge clk);
        data_in = i[7:0];

        // Step 2: sample stall_out now — combinational from data_in + rd
        // rd just updated at the previous posedge so this is correct timing
        #1; // tiny settle time for combinational logic
        was_stall = stall_out;

        // Step 3: clock edge — encoder latches mux_in, updates rd
        @(posedge clk);
        #1;
        total_cycles = total_cycles + 1;

        // Step 4: check output
        if (ones_count(data_out) >= 4 && ones_count(data_out) <= 6) begin
            pass = pass + 1;
        end else begin
            $display("FAIL %s D[%3d] -> 10b=%b ones=%0d",
                      was_stall ? "FILLER" : "DATA",
                      i, data_out, ones_count(data_out));
            fail = fail + 1;
        end

        // Step 5: advance i only if this was a real char, not a stall
        if (was_stall) begin
            stall_count = stall_count + 1;
        end else begin
            i = i + 1;
        end
    end

    $display("========================================");
    $display(" ENCODER TEST RESULTS");
    $display(" PASS        : %0d", pass);
    $display(" FAIL        : %0d", fail);
    $display(" STALL COUNT : %0d (disparity correction cycles)", stall_count);
    $display(" TOTAL CYCLES: %0d", total_cycles);
    $display("========================================");
    if (fail == 0 && i == 256)
        $display(" ALL 256 CHARS PASS - stall fix verified");
    else
        $display(" FAILURES FOUND - check waveform");
    $display("========================================");

    #20 $finish;
end

endmodule