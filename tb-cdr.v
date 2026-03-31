// ================================================================
// tb_cdr.v — Testbench for cdr_model.v
// ================================================================
`timescale 1ns/1ps

module tb_cdr;

    parameter OSR       = 8;
    parameter FAST_HALF = 5;    // 100 MHz fast_clk

    // ----------------------------------------------------------------
    // Signals
    // ----------------------------------------------------------------
    reg        fast_clk;
    reg        rst_n;
    reg        serial_in;
    wire       data_out;
    wire       clk_out;
    wire signed [3:0] phase_err;
    wire       locked;

    // ----------------------------------------------------------------
    // DUT — parameters match cdr_model defaults
    // ----------------------------------------------------------------
    cdr_model #(
        .OSR       (8),
        .KP        (2),
        .KI        (4),
        .LOCK_THR  (3),
        .LOCK_COUNT(8)
    ) dut (
        .fast_clk  (fast_clk),
        .rst_n     (rst_n),
        .serial_in (serial_in),
        .data_out  (data_out),
        .clk_out   (clk_out),
        .phase_err (phase_err),
        .locked    (locked)
    );

    initial fast_clk = 0;
    always  #FAST_HALF fast_clk = ~fast_clk;

    integer pass_cnt, fail_cnt, bit_errors;

    // ----------------------------------------------------------------
    // send_bit: drive serial_in for one full UI (OSR fast_clk cycles).
    // data_out is registered on the last posedge inside this task
    // and is stable immediately after the task returns.
    // ----------------------------------------------------------------
    task send_bit;
        input bval;
        integer i;
        begin
            for (i = 0; i < OSR; i = i + 1) begin
                serial_in = bval;
                @(posedge fast_clk);
            end
        end
    endtask

    task send_alt;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1)
                send_bit(i[0]);
        end
    endtask

    // wait_lock: polls locked every UI, up to max_ui times
    task wait_lock;
        input integer max_ui;
        input integer test_num;
        integer i;
        begin
            i = 0;
            while (!locked && i < max_ui) begin
                repeat(OSR) @(posedge fast_clk);
                i = i + 1;
            end
            if (locked) begin
                $display("[PASS] T%0d: locked after ~%0d UIs  phase_err=%0d",
                         test_num, i, $signed(phase_err));
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("[FAIL] T%0d: not locked after %0d UIs  phase_err=%0d",
                         test_num, max_ui, $signed(phase_err));
                fail_cnt = fail_cnt + 1;
            end
        end
    endtask

    task do_reset;
        begin
            rst_n     = 0;
            serial_in = 0;
            repeat(10) @(posedge fast_clk);
            rst_n = 1;
            repeat(2) @(posedge fast_clk);
        end
    endtask

    // ----------------------------------------------------------------
    // Tests
    // ----------------------------------------------------------------
    initial begin
        pass_cnt   = 0;
        fail_cnt   = 0;
        bit_errors = 0;

        $display("\n========================================");
        $display("  CDR Model Testbench — 8x Oversampling");
        $display("========================================\n");

        // ------------------------------------------------------------
        // TEST 1: Ideal alignment
        // ------------------------------------------------------------
        $display("--- TEST 1: Ideal alignment ---");
        do_reset();
        send_alt(200);
        wait_lock(80, 1);

        // ------------------------------------------------------------
        // TEST 2: Phase offset +3 taps
        //
        // Shift the data stream 3 fast_clk cycles relative to the
        // DUT's ui_count. The CDR must steer its sampling tap to
        // compensate. LOCK_THR=3 means even tap-1 and tap-7
        // transitions (raw_err = -3/+3) count as in-lock, so the
        // lock counter can increment even before full convergence.
        // ------------------------------------------------------------
        $display("\n--- TEST 2: Phase offset +3 taps ---");
        do_reset();
        repeat(3) @(posedge fast_clk);   // introduce 3-tap offset
        send_alt(300);                    // long alternating preamble
        wait_lock(200, 2);

        // ------------------------------------------------------------
        // TEST 3: Idle gap reacquisition
        // ------------------------------------------------------------
        $display("\n--- TEST 3: Idle gap reacquisition ---");
        do_reset();
        send_alt(60);
        begin : idle_gap
            integer g;
            for (g = 0; g < 30; g = g + 1) begin
                serial_in = 0;
                repeat(OSR) @(posedge fast_clk);
            end
        end
        send_alt(200);
        wait_lock(150, 3);

        // ------------------------------------------------------------
        // TEST 4: Known byte pattern — bit-exact check
        // data_out is stable immediately after send_bit returns.
        // ------------------------------------------------------------
        $display("\n--- TEST 4: Known byte pattern ---");
        do_reset();
        send_alt(80);

        begin : blk4
            reg [7:0] tx [0:3];
            reg [7:0] rx;
            integer   bidx, b;

            tx[0] = 8'hAA;
            tx[1] = 8'h55;
            tx[2] = 8'hF0;
            tx[3] = 8'h0F;

            for (bidx = 0; bidx < 4; bidx = bidx + 1) begin
                rx = 8'h00;
                for (b = 0; b < 8; b = b + 1) begin
                    send_bit(tx[bidx][b]);
                    rx[b] = data_out;
                end
                if (rx === tx[bidx]) begin
                    $display("[PASS] Byte %0d: sent=0x%02h got=0x%02h",
                             bidx, tx[bidx], rx);
                    pass_cnt = pass_cnt + 1;
                end else begin
                    $display("[FAIL] Byte %0d: sent=0x%02h got=0x%02h  err=%0d bits",
                             bidx, tx[bidx], rx, $countones(rx ^ tx[bidx]));
                    fail_cnt   = fail_cnt + 1;
                    bit_errors = bit_errors + $countones(rx ^ tx[bidx]);
                end
            end
        end

        // ------------------------------------------------------------
        // TEST 5: Lock indicator
        // ------------------------------------------------------------
        $display("\n--- TEST 5: Lock indicator ---");
        do_reset();
        send_alt(300);
        if (locked) begin
            $display("[PASS] locked=1 after 300 alternating bits");
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("[FAIL] locked=0 after 300 alternating bits  phase_err=%0d",
                     $signed(phase_err));
            fail_cnt = fail_cnt + 1;
        end

        // ------------------------------------------------------------
        // REPORT
        // ------------------------------------------------------------
        $display("\n========================================");
        $display("  CDR TESTBENCH RESULTS");
        $display("========================================");
        $display("  PASS      : %0d", pass_cnt);
        $display("  FAIL      : %0d", fail_cnt);
        $display("  BIT ERRS  : %0d", bit_errors);
        $display("  LOCKED    : %0b", locked);
        $display("  PHASE ERR : %0d", $signed(phase_err));
        if (fail_cnt == 0)
            $display("\n  *** CDR MODEL PASS — ALL TESTS CLEAN ***");
        else
            $display("\n  *** CDR MODEL FAIL — CHECK ABOVE ***");
        $display("========================================\n");

        $finish;
    end

    initial begin
        #10_000_000;
        $display("[TIMEOUT] killed at 10ms");
        $finish;
    end

endmodule