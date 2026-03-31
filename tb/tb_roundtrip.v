`timescale 1ns/1ps
module tb_roundtrip;

reg        clk, rst_n;
reg  [7:0] data_in;
wire [9:0] encoded;
wire [7:0] decoded;
wire       rd_enc, k_char, disp_err, code_err, stall_out;
reg        k_in;

enc_8b10b enc (
    .clk(clk), .rst_n(rst_n), .k_char(k_in),
    .data_in(data_in), .data_out(encoded),
    .rd_out(rd_enc), .stall_out(stall_out)
);

dec_8b10b dec (
    .clk(clk), .rst_n(rst_n), .data_in(encoded),
    .data_out(decoded), .k_char(k_char),
    .disp_err(disp_err), .code_err(code_err)
);

always #5 clk = ~clk;

// Expected output FIFO
// When stall fires: filler D.0 is pushed first, then the real char next cycle
reg [7:0] expq  [0:511];
integer   ew = 0, er = 0, ecnt = 0;
integer   pass = 0, fail = 0, cerr = 0, i = 0;

initial begin
    $dumpfile("sim/wave_roundtrip.vcd");
    $dumpvars(0, tb_roundtrip);

    clk=0; rst_n=0; data_in=0; k_in=0;
    ew=0; er=0; ecnt=0;
    repeat(4) @(posedge clk);
    rst_n = 1;
    repeat(4) @(posedge clk);

    // Send all 256 characters
    // When stall_out=1: encoder outputs filler this cycle, holds for real next cycle
    i = 0;
    while (i < 256) begin
        @(negedge clk);
        data_in = i[7:0];
        #1; // settle time — matches encoder testbench timing
        if (stall_out) begin
            expq[ew] = 8'h20; // filler D.32 inserted by encoder
            ew = ew + 1; ecnt = ecnt + 1;
            // do NOT advance i — upstream holds data_in
        end else begin
            expq[ew] = i[7:0];  // real character
            ew = ew + 1; ecnt = ecnt + 1;
            i = i + 1;
        end

        @(posedge clk); #2;

        // Pipeline latency = 1 cycle enc + 1 cycle dec = 2 total
        // Start checking once 2+ items are in the queue
        if (ecnt > 1) begin
            if (decoded === expq[er]) begin
                pass = pass + 1;
            end else begin
                $display("FAIL idx=%0d decoded=%h expected=%h",
                          er, decoded, expq[er]);
                fail = fail + 1;
            end
            if (code_err) begin
                $display("CODE_ERR idx=%0d decoded=%h", er, decoded);
                cerr = cerr + 1;
            end
            er = er + 1; ecnt = ecnt - 1;
        end
    end

    // Flush remaining pipeline entries
    repeat(8) begin
        @(posedge clk); #2;
        if (ecnt > 0) begin
            if (decoded === expq[er]) begin
                pass = pass + 1;
            end else begin
                $display("FLUSH FAIL idx=%0d decoded=%h expected=%h",
                          er, decoded, expq[er]);
                fail = fail + 1;
            end
            er = er + 1; ecnt = ecnt - 1;
        end
    end

    $display("==========================================");
    $display(" ROUNDTRIP TEST RESULTS (stall-aware)");
    $display(" PASS      : %0d  (256 data + fillers)", pass);
    $display(" FAIL      : %0d", fail);
    $display(" CODE ERRS : %0d", cerr);
    $display("==========================================");
    if (fail == 0 && cerr == 0)
        $display(" ALL 256 CHARS PASS - ambiguity resolved");
    else
        $display(" FAILURES FOUND - check waveform");
    $display("==========================================");
    #20 $finish;
end

endmodule