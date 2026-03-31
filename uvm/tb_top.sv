`include "uvm_macros.svh"
import uvm_pkg::*;
import codec_pkg::*;

module tb_top;

    // Clock
    logic clk;
    initial clk = 0;
    always #5 clk = ~clk;

    // Interface instance
    codec_if dut_if(.clk(clk));

    // DUT — encoder + decoder chained
    enc_8b10b enc (
        .clk      (clk),
        .rst_n    (dut_if.rst_n),
        .k_char   (dut_if.k_char),
        .data_in  (dut_if.data_in),
        .data_out (dut_if.data_out),
        .rd_out   (dut_if.rd_out),
        .stall_out(dut_if.stall_out)
    );

    // Register interface in config db
    initial begin
        uvm_config_db #(virtual codec_if)::set(
            null, "uvm_test_top.*", "vif", dut_if);
        run_test("codec_test");
    end

endmodule
