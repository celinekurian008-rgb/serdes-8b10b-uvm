`include "uvm_macros.svh"
import uvm_pkg::*;

// ================================================================
// Interface
// ================================================================
interface codec_if(input logic clk);
    logic        rst_n;
    logic        k_char;
    logic [7:0]  data_in;
    logic [9:0]  encoded;
    logic [7:0]  decoded;
    logic        rd_out;
    logic        stall_out;
    logic        k_out;
    logic        disp_err;
    logic        code_err;

    clocking driver_cb @(posedge clk);
        default output #1;
        input  #1step stall_out, rd_out;  // sample AFTER posedge updates
        output rst_n, k_char, data_in;
    endclocking

    clocking monitor_cb @(posedge clk);
        default input #1step;
        input  encoded, decoded, rd_out, stall_out, code_err, k_out;
    endclocking

    modport driver_mp  (clocking driver_cb,  input clk);
    modport monitor_mp (clocking monitor_cb, input clk);
endinterface

// ================================================================
// Transaction
// ================================================================
class codec_transaction extends uvm_sequence_item;
    `uvm_object_utils(codec_transaction)

    rand bit [7:0] data;
    rand bit       k_char;
    bit [9:0]      encoded;
    bit [7:0]      decoded;
    bit            rd_out;
    bit            code_err;
    bit            was_stall;
    bit            is_filler;

    constraint valid_k {
        if (k_char) data inside {
            8'hBC,8'hF7,8'hFB,8'hFD,8'hFE,
            8'h1C,8'h3C,8'h5C,8'h7C,8'h9C,
            8'hDC,8'hFC
        };
    }
    constraint k_char_dist { k_char dist {0 := 90, 1 := 10}; }

    function new(string name = "codec_transaction");
        super.new(name);
    endfunction

    function string convert2string();
        return $sformatf(
            "data=0x%02h k=%0b enc=%010b dec=0x%02h filler=%0b err=%0b",
            data, k_char, encoded, decoded, is_filler, code_err);
    endfunction

    function void do_copy(uvm_object rhs);
        codec_transaction rhs_;
        super.do_copy(rhs);
        if (!$cast(rhs_, rhs)) `uvm_fatal("CAST","do_copy failed")
        data=rhs_.data; k_char=rhs_.k_char; encoded=rhs_.encoded;
        decoded=rhs_.decoded; rd_out=rhs_.rd_out;
        was_stall=rhs_.was_stall; code_err=rhs_.code_err;
        is_filler=rhs_.is_filler;
    endfunction
endclass

// ================================================================
// Sequencer
// ================================================================
class codec_sequencer extends uvm_sequencer #(codec_transaction);
    `uvm_component_utils(codec_sequencer)
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction
endclass

// ================================================================
// Driver — stall handled correctly with #1step input skew
// ================================================================
class codec_driver extends uvm_driver #(codec_transaction);
    `uvm_component_utils(codec_driver)

    virtual codec_if.driver_mp vif;
    mailbox #(codec_transaction) exp_mb;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual codec_if.driver_mp)::get(
                this, "", "vif", vif))
            `uvm_fatal("NOVIF", "Driver: no vif")
    endfunction

    task run_phase(uvm_phase phase);
        codec_transaction tr;
        vif.driver_cb.rst_n   <= 0;
        vif.driver_cb.data_in <= 0;
        vif.driver_cb.k_char  <= 0;
        repeat(4) @(vif.driver_cb);
        vif.driver_cb.rst_n <= 1;
        repeat(2) @(vif.driver_cb);
        forever begin
            seq_item_port.get_next_item(tr);
            drive_item(tr);
            seq_item_port.item_done();
        end
    endtask

    task drive_item(codec_transaction tr);
        codec_transaction exp;

        // Apply stimulus — hold data_in steady across stall cycles
        vif.driver_cb.data_in <= tr.data;
        vif.driver_cb.k_char  <= tr.k_char;

        // Wait one posedge, then read stall with #1step skew
        // #1step samples AFTER posedge + all NBA updates + comb propagation
        // so stall_out reflects the CURRENT cycle correctly
        @(vif.driver_cb);

        while (vif.driver_cb.stall_out) begin
            // This cycle encoder output is a filler D.32
            exp           = codec_transaction::type_id::create("filler_exp");
            exp.data      = 8'h20;
            exp.is_filler = 1;
            if (exp_mb != null) exp_mb.put(exp);
            @(vif.driver_cb);
        end

        // This cycle encoder output is the real character
        exp           = codec_transaction::type_id::create("real_exp");
        exp.data      = tr.data;
        exp.k_char    = tr.k_char;
        exp.is_filler = 0;
        if (exp_mb != null) exp_mb.put(exp);
    endtask
endclass

// ================================================================
// Monitor — also uses #1step so decoded is read correctly
// ================================================================
class codec_monitor extends uvm_monitor;
    `uvm_component_utils(codec_monitor)

    virtual codec_if.monitor_mp vif;
    uvm_analysis_port #(codec_transaction) ap;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        if (!uvm_config_db #(virtual codec_if.monitor_mp)::get(
                this, "", "vif", vif))
            `uvm_fatal("NOVIF", "Monitor: no vif")
    endfunction

    task run_phase(uvm_phase phase);
        codec_transaction tr;
        // Skip: 4 reset + 2 settle + 1 enc pipeline + 1 dec pipeline = 8
        repeat(8) @(vif.monitor_cb);
        forever begin
            @(vif.monitor_cb);
            tr            = codec_transaction::type_id::create("mon_tr");
            tr.encoded    = vif.monitor_cb.encoded;
            tr.decoded    = vif.monitor_cb.decoded;
            tr.rd_out     = vif.monitor_cb.rd_out;
            tr.code_err   = vif.monitor_cb.code_err;
            tr.was_stall  = vif.monitor_cb.stall_out;
            ap.write(tr);
        end
    endtask
endclass

// ================================================================
// Scoreboard — uses driver mailbox for expected values
// ================================================================
class codec_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(codec_scoreboard)

    uvm_analysis_imp #(codec_transaction, codec_scoreboard) analysis_export;
    mailbox #(codec_transaction) exp_mb;

    int pass_cnt     = 0;
    int fail_cnt     = 0;
    int code_err_cnt = 0;
    int filler_cnt   = 0;

    function new(string name, uvm_component parent);
        super.new(name, parent);
        exp_mb = new();
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        analysis_export = new("analysis_export", this);
    endfunction

    function void write(codec_transaction tr);
        codec_transaction exp;

        if (!exp_mb.try_get(exp)) begin
            `uvm_info("SB","No expected entry (pipeline filling)", UVM_HIGH)
            return;
        end

        if (exp.is_filler) begin
            filler_cnt++;
            if (tr.code_err)
                `uvm_error("SB", $sformatf(
                    "CODE_ERR on filler: enc=%010b", tr.encoded))
            `uvm_info("SB", $sformatf(
                "FILLER OK: dec=0x%02h", tr.decoded), UVM_HIGH)
            return;
        end

        if (tr.decoded === exp.data) begin
            pass_cnt++;
            `uvm_info("SB", $sformatf(
                "PASS D[0x%02h] dec=0x%02h", exp.data, tr.decoded), UVM_HIGH)
        end else begin
            fail_cnt++;
            `uvm_error("SB", $sformatf(
                "FAIL sent=0x%02h got=0x%02h enc=%010b",
                exp.data, tr.decoded, tr.encoded))
        end

        if (tr.code_err) begin
            code_err_cnt++;
            `uvm_error("SB", $sformatf(
                "CODE_ERR sent=0x%02h enc=%010b", exp.data, tr.encoded))
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SB", $sformatf(
            "\n==================== SCOREBOARD RESULTS ====================\n  PASS      : %0d\n  FAIL      : %0d\n  FILLERS   : %0d\n  CODE ERRS : %0d\n=============================================================",
            pass_cnt, fail_cnt, filler_cnt, code_err_cnt), UVM_NONE)
    endfunction
endclass

// ================================================================
// Agent
// ================================================================
class codec_agent extends uvm_agent;
    `uvm_component_utils(codec_agent)

    codec_sequencer  seqr;
    codec_driver     drv;
    codec_monitor    mon;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        seqr = codec_sequencer::type_id::create("seqr", this);
        drv  = codec_driver::type_id::create("drv",  this);
        mon  = codec_monitor::type_id::create("mon",  this);
    endfunction

    function void connect_phase(uvm_phase phase);
        drv.seq_item_port.connect(seqr.seq_item_export);
    endfunction
endclass

// ================================================================
// Environment
// ================================================================
class codec_env extends uvm_env;
    `uvm_component_utils(codec_env)

    codec_agent      agent;
    codec_scoreboard sb;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agent = codec_agent::type_id::create("agent", this);
        sb    = codec_scoreboard::type_id::create("sb", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        agent.mon.ap.connect(sb.analysis_export);
        agent.drv.exp_mb = sb.exp_mb;
    endfunction
endclass

// ================================================================
// All-data sequence
// ================================================================
class all_data_seq extends uvm_sequence #(codec_transaction);
    `uvm_object_utils(all_data_seq)

    function new(string name = "all_data_seq");
        super.new(name);
    endfunction

    task body();
        codec_transaction tr;
        for (int i = 0; i < 256; i++) begin
            tr = codec_transaction::type_id::create("tr");
            start_item(tr);
            tr.data   = i[7:0];
            tr.k_char = 0;
            finish_item(tr);
        end
    endtask
endclass

// ================================================================
// Test
// ================================================================
class codec_test extends uvm_test;
    `uvm_component_utils(codec_test)

    codec_env    env;
    all_data_seq seq;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = codec_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        seq = all_data_seq::type_id::create("seq");
        seq.start(env.agent.seqr);
        // Flush pipeline — extra cycles for stall + pipeline drain
        repeat(30) @(posedge env.agent.drv.vif.clk);
        phase.drop_objection(this);
    endtask

    function void report_phase(uvm_phase phase);
        if (env.sb.fail_cnt == 0 && env.sb.code_err_cnt == 0)
            `uvm_info("TEST",
                "=== Step 3 PASS: DUT + Scoreboard, all 256 D-chars verified ===",
                UVM_NONE)
        else
            `uvm_error("TEST","=== FAILURES DETECTED - check scoreboard ===")
    endfunction
endclass

// ================================================================
// Top
// ================================================================
module tb_top;

    logic clk;
    initial clk = 0;
    always #5 clk = ~clk;

    codec_if dut_if(.clk(clk));

    enc_8b10b enc (
        .clk      (dut_if.clk),
        .rst_n    (dut_if.rst_n),
        .k_char   (dut_if.k_char),
        .data_in  (dut_if.data_in),
        .data_out (dut_if.encoded),
        .rd_out   (dut_if.rd_out),
        .stall_out(dut_if.stall_out)
    );

    dec_8b10b dec (
        .clk     (dut_if.clk),
        .rst_n   (dut_if.rst_n),
        .data_in (dut_if.encoded),
        .data_out(dut_if.decoded),
        .k_char  (dut_if.k_out),
        .disp_err(dut_if.disp_err),
        .code_err(dut_if.code_err)
    );

    initial begin
        uvm_config_db #(virtual codec_if.driver_mp)::set(
            null, "uvm_test_top.*", "vif", dut_if.driver_mp);
        uvm_config_db #(virtual codec_if.monitor_mp)::set(
            null, "uvm_test_top.*", "vif", dut_if.monitor_mp);
        run_test("codec_test");
    end

endmodule