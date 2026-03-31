`ifndef CODEC_PKG_SV
`define CODEC_PKG_SV

package codec_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // ============================================================
    // TRANSACTION
    // ============================================================
    class codec_transaction extends uvm_sequence_item;
        `uvm_object_utils(codec_transaction)

        rand bit [7:0] data;
        rand bit       k_char;

        // Response (filled by monitor)
        bit [9:0] encoded;
        bit [7:0] decoded;
        bit       rd_out;
        bit       code_err;
        bit       was_stall;

        // Only valid K-character codes
        constraint valid_k {
            if (k_char) data inside {
                8'hBC, 8'hF7, 8'hFB, 8'hFD, 8'hFE,
                8'h1C, 8'h3C, 8'h5C, 8'h7C, 8'h9C,
                8'hDC, 8'hFC
            };
        }

        // 90% data chars, 10% K-chars
        constraint k_dist {
            k_char dist {0 := 90, 1 := 10};
        }

        function new(string name = "codec_transaction");
            super.new(name);
        endfunction

        function string convert2string();
            return $sformatf(
                "data=0x%02h k=%0b enc=%010b dec=0x%02h stall=%0b err=%0b",
                data, k_char, encoded, decoded, was_stall, code_err
            );
        endfunction
    endclass

    // ============================================================
    // SEQUENCES
    // ============================================================

    // 1. All 256 data characters in order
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
                tr.k_char = 0;
                tr.data   = i[7:0];
                finish_item(tr);
            end
        endtask
    endclass

    // 2. Constrained random sequence
    class random_seq extends uvm_sequence #(codec_transaction);
        `uvm_object_utils(random_seq)
        int unsigned count = 500;
        function new(string name = "random_seq");
            super.new(name);
        endfunction
        task body();
            codec_transaction tr;
            repeat (count) begin
                tr = codec_transaction::type_id::create("tr");
                start_item(tr);
                if (!tr.randomize())
                    `uvm_fatal("RAND", "Randomization failed")
                finish_item(tr);
            end
        endtask
    endclass

    // 3. PRBS-7 stress sequence
    class prbs7_seq extends uvm_sequence #(codec_transaction);
        `uvm_object_utils(prbs7_seq)
        int unsigned count = 1000;
        function new(string name = "prbs7_seq");
            super.new(name);
        endfunction
        task body();
            codec_transaction tr;
            bit [6:0] lfsr = 7'h01;
            bit [7:0] prbs_byte;
            bit       fb;
            repeat (count) begin
                tr = codec_transaction::type_id::create("tr");
                start_item(tr);
                tr.k_char = 0;
                for (int b = 0; b < 8; b++) begin
                    fb         = lfsr[6] ^ lfsr[5];
                    prbs_byte[b] = lfsr[0];
                    lfsr       = {fb, lfsr[6:1]};
                end
                tr.data = prbs_byte;
                finish_item(tr);
            end
        endtask
    endclass

    // ============================================================
    // DRIVER
    // ============================================================
    class codec_driver extends uvm_driver #(codec_transaction);
        `uvm_component_utils(codec_driver)

        virtual codec_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db #(virtual codec_if)::get(
                    this, "", "vif", vif))
                `uvm_fatal("CFG", "Driver: no virtual interface")
        endfunction

        task run_phase(uvm_phase phase);
            codec_transaction tr;
            // Reset
            vif.rst_n   <= 0;
            vif.data_in <= 0;
            vif.k_char  <= 0;
            repeat(4) @(posedge vif.clk);
            vif.rst_n <= 1;
            repeat(4) @(posedge vif.clk);

            forever begin
                seq_item_port.get_next_item(tr);
                drive_item(tr);
                seq_item_port.item_done();
            end
        endtask

        task drive_item(codec_transaction tr);
            // Apply at negedge for setup time
            @(negedge vif.clk);
            vif.data_in <= tr.data;
            vif.k_char  <= tr.k_char;
            #1; // settle

            // Handle stall: encoder inserts filler, hold data_in
            while (vif.stall_out) begin
                @(posedge vif.clk);
                @(negedge vif.clk);
                #1;
            end

            @(posedge vif.clk);
            #1;
        endtask
    endclass

    // ============================================================
    // MONITOR
    // ============================================================
    class codec_monitor extends uvm_monitor;
        `uvm_component_utils(codec_monitor)

        virtual codec_if vif;
        uvm_analysis_port #(codec_transaction) ap;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            ap = new("ap", this);
            if (!uvm_config_db #(virtual codec_if)::get(
                    this, "", "vif", vif))
                `uvm_fatal("CFG", "Monitor: no virtual interface")
        endfunction

        task run_phase(uvm_phase phase);
            codec_transaction tr;
            // Wait for reset release
            @(posedge vif.rst_n);
            repeat(5) @(posedge vif.clk);

            forever begin
                @(posedge vif.clk);
                #2; // sample after clock edge
                tr            = codec_transaction::type_id::create("mon_tr");
                tr.encoded    = vif.data_out;
                tr.rd_out     = vif.rd_out;
                tr.was_stall  = vif.stall_out;
                // Decoder output is 1 cycle behind encoder
                @(posedge vif.clk);
                #2;
                tr.decoded    = vif.data_out[7:0]; // placeholder
                ap.write(tr);
            end
        endtask
    endclass

    // ============================================================
    // SCOREBOARD
    // ============================================================
    class codec_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(codec_scoreboard)

        uvm_analysis_imp #(codec_transaction, codec_scoreboard) analysis_export;

        // Expected queue
        bit [7:0] exp_q[$];
        int       pass_cnt = 0;
        int       fail_cnt = 0;
        int       stall_cnt = 0;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            analysis_export = new("analysis_export", this);
        endfunction

        // Called by driver to push expected values
        function void push_expected(bit [7:0] data, bit was_stall);
            if (was_stall) begin
                exp_q.push_back(8'h20); // filler
                stall_cnt++;
            end else begin
                exp_q.push_back(data);
            end
        endfunction

        function void write(codec_transaction tr);
            bit [7:0] exp;
            if (exp_q.size() == 0) return;
            exp = exp_q.pop_front();
            if (tr.decoded == exp) begin
                pass_cnt++;
            end else begin
                `uvm_error("SB",
                    $sformatf("MISMATCH decoded=0x%02h expected=0x%02h",
                               tr.decoded, exp))
                fail_cnt++;
            end
        endfunction

        function void report_phase(uvm_phase phase);
            `uvm_info("SB", $sformatf(
                "\n========================================\n SCOREBOARD RESULTS\n PASS  : %0d\n FAIL  : %0d\n STALLS: %0d\n========================================",
                pass_cnt, fail_cnt, stall_cnt), UVM_NONE)
        endfunction
    endclass

    // ============================================================
    // COVERAGE
    // ============================================================
    class codec_coverage extends uvm_subscriber #(codec_transaction);
        `uvm_component_utils(codec_coverage)

        codec_transaction tr;

        covergroup cg_codec;
            // All 256 data byte values
            cp_data:  coverpoint tr.data;
            // K-char vs D-char
            cp_kchar: coverpoint tr.k_char;
            // Stall events
            cp_stall: coverpoint tr.was_stall;
            // Cross: data value with k_char flag
            cx_data_k: cross cp_data, cp_kchar;
        endgroup

        function new(string name, uvm_component parent);
            super.new(name, parent);
            cg_codec = new();
        endfunction

        function void write(codec_transaction t);
            tr = t;
            cg_codec.sample();
        endfunction

        function void report_phase(uvm_phase phase);
            `uvm_info("COV", $sformatf(
                "Functional coverage: %.1f%%",
                cg_codec.get_coverage()), UVM_NONE)
        endfunction
    endclass

    // ============================================================
    // AGENT
    // ============================================================
    class codec_agent extends uvm_agent;
        `uvm_component_utils(codec_agent)

        codec_driver     driver;
        codec_monitor    monitor;
        uvm_sequencer #(codec_transaction) sequencer;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            driver    = codec_driver::type_id::create("driver", this);
            monitor   = codec_monitor::type_id::create("monitor", this);
            sequencer = uvm_sequencer #(codec_transaction)::type_id::create(
                            "sequencer", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            driver.seq_item_port.connect(sequencer.seq_item_export);
        endfunction
    endclass

    // ============================================================
    // ENVIRONMENT
    // ============================================================
    class codec_env extends uvm_env;
        `uvm_component_utils(codec_env)

        codec_agent      agent;
        codec_scoreboard scoreboard;
        codec_coverage   coverage;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            agent      = codec_agent::type_id::create("agent", this);
            scoreboard = codec_scoreboard::type_id::create("scoreboard", this);
            coverage   = codec_coverage::type_id::create("coverage", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            agent.monitor.ap.connect(scoreboard.analysis_export);
            agent.monitor.ap.connect(coverage.analysis_export);
        endfunction
    endclass

    // ============================================================
    // TEST
    // ============================================================
    class codec_test extends uvm_test;
        `uvm_component_utils(codec_test)

        codec_env env;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = codec_env::type_id::create("env", this);
        endfunction

        task run_phase(uvm_phase phase);
            all_data_seq  seq1;
            random_seq    seq2;
            prbs7_seq     seq3;

            phase.raise_objection(this);

            // Sequence 1: all 256 D-characters
            `uvm_info("TEST", "Starting all_data_seq...", UVM_NONE)
            seq1 = all_data_seq::type_id::create("seq1");
            seq1.start(env.agent.sequencer);
            `uvm_info("TEST", "all_data_seq complete", UVM_NONE)

            // Sequence 2: 500 random transactions
            `uvm_info("TEST", "Starting random_seq...", UVM_NONE)
            seq2 = random_seq::type_id::create("seq2");
            seq2.start(env.agent.sequencer);
            `uvm_info("TEST", "random_seq complete", UVM_NONE)

            // Sequence 3: PRBS-7 stress test
            `uvm_info("TEST", "Starting prbs7_seq...", UVM_NONE)
            seq3 = prbs7_seq::type_id::create("seq3");
            seq3.start(env.agent.sequencer);
            `uvm_info("TEST", "prbs7_seq complete", UVM_NONE)

            #200; // flush pipeline
            phase.drop_objection(this);
        endtask
    endclass

endpackage
`endif
