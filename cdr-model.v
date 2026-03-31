// ================================================================
// cdr_model.v  —  8x Oversampling CDR, Linear Phase Detector
// ================================================================
// Architecture  : 8x oversampling, linear phase detector,
//                 PI digital loop filter, majority-vote recovery
//
// Parameters:
//   OSR        = 8    — oversampling ratio
//   KP         = 2    — proportional gain (right-shift by KP)
//   KI         = 4    — integral gain (right-shift by KI)
//   LOCK_THR   = 3    — |phase_err| <= LOCK_THR counts as in-lock
//                       Set to 3 (not 2) so that an offset stream
//                       whose transitions land at tap 1 or 7 still
//                       qualifies — the loop filter centres the eye
//                       within a few UIs regardless.
//   LOCK_COUNT = 8    — consecutive in-lock UIs needed to assert
//                       locked. 8 is enough to reject transients
//                       while locking quickly after acquisition.
//
// All combinational logic (phase detect, tap select, majority
// vote, abs) lives in always@(*) blocks.  A single always@(posedge)
// captures results at the UI boundary (ui_count==OSR-1).
// No cross-block NBA races are possible.
// ================================================================

module cdr_model #(
    parameter OSR        = 8,
    parameter KP         = 2,
    parameter KI         = 4,
    parameter LOCK_THR   = 3,
    parameter LOCK_COUNT = 8
)(
    input  wire             fast_clk,
    input  wire             rst_n,
    input  wire             serial_in,

    output reg              data_out,
    output reg              clk_out,
    output reg signed [3:0] phase_err,
    output reg              locked
);

    // ----------------------------------------------------------------
    // Registers
    // ----------------------------------------------------------------
    reg [OSR-1:0]    samples;
    reg [2:0]        ui_count;
    reg signed [7:0] integrator;
    reg signed [4:0] phase_acc;
    reg [3:0]        lock_cnt;

    // ----------------------------------------------------------------
    // Combinational: linear phase detector
    // Scans tap pairs 0..6 for first 0↔1 edge.
    // Signed error = transition_index - 4  (centre = tap 4)
    // ----------------------------------------------------------------
    reg signed [3:0] comb_raw_err;
    reg              comb_trans;
    integer          t;

    always @(*) begin
        comb_raw_err = 4'sd0;
        comb_trans   = 1'b0;
        for (t = 0; t <= OSR-2; t = t + 1) begin
            if (!comb_trans && (samples[t] ^ samples[t+1])) begin
                comb_raw_err = $signed(4'd0) + t - 4;
                comb_trans   = 1'b1;
            end
        end
    end

    // ----------------------------------------------------------------
    // Combinational: optimal tap from phase_acc
    // ----------------------------------------------------------------
    reg [2:0] comb_tap;

    always @(*) begin
        if      ($signed(phase_acc) >=  3) comb_tap = 3'd7;
        else if ($signed(phase_acc) <= -3) comb_tap = 3'd0;
        else begin
            case (phase_acc[2:0])
                3'd0: comb_tap = 3'd4;
                3'd1: comb_tap = 3'd5;
                3'd2: comb_tap = 3'd6;
                3'd7: comb_tap = 3'd3;  // -1
                3'd6: comb_tap = 3'd2;  // -2
                default: comb_tap = 3'd4;
            endcase
        end
    end

    // ----------------------------------------------------------------
    // Combinational: 3-tap majority vote
    // ----------------------------------------------------------------
    reg [2:0] etap, ltap;
    reg       comb_maj;

    always @(*) begin
        etap     = (comb_tap == 3'd0) ? 3'd0 : comb_tap - 3'd1;
        ltap     = (comb_tap == 3'd7) ? 3'd7 : comb_tap + 3'd1;
        comb_maj = (samples[ltap]     & samples[comb_tap]) |
                   (samples[comb_tap] & samples[etap])     |
                   (samples[ltap]     & samples[etap]);
    end

    // ----------------------------------------------------------------
    // Combinational: |comb_raw_err|
    // ----------------------------------------------------------------
    reg [3:0] comb_abs_err;

    always @(*) begin
        if (comb_raw_err[3])
            comb_abs_err = (~comb_raw_err[3:0]) + 4'd1;
        else
            comb_abs_err =   comb_raw_err[3:0];
    end

    // ----------------------------------------------------------------
    // Sequential: single clocked block — fires at UI boundary
    // ----------------------------------------------------------------
    always @(posedge fast_clk) begin
        if (!rst_n) begin
            samples    <= {OSR{1'b0}};
            ui_count   <= 3'd0;
            integrator <= 8'sd0;
            phase_acc  <= 5'sd0;
            phase_err  <= 4'sd0;
            lock_cnt   <= 4'd0;
            locked     <= 1'b0;
            data_out   <= 1'b0;
            clk_out    <= 1'b0;

        end else begin

            // Shift in new sample every cycle
            samples <= {samples[OSR-2:0], serial_in};

            // Advance UI counter, default clk_out low
            clk_out <= 1'b0;
            if (ui_count == OSR-1)
                ui_count <= 3'd0;
            else
                ui_count <= ui_count + 3'd1;

            // UI boundary — all updates happen here
            if (ui_count == OSR-1) begin

                // 1. Latch phase error for output port
                phase_err <= comb_raw_err;

                // 2. PI loop filter (only on transitions)
                if (comb_trans) begin
                    integrator <= integrator
                                  + ($signed(comb_raw_err) >>> KI);
                    phase_acc  <= ($signed(comb_raw_err) >>> KP)
                                  + integrator[4:0];
                end

                // 3. Majority-voted data output
                data_out <= comb_maj;
                clk_out  <= 1'b1;

                // 4. Lock detector — uses comb_abs_err (no lag)
                if (comb_trans && (comb_abs_err <= LOCK_THR)) begin
                    if (lock_cnt == LOCK_COUNT)
                        locked <= 1'b1;
                    else
                        lock_cnt <= lock_cnt + 4'd1;
                end else begin
                    lock_cnt <= 4'd0;
                    locked   <= 1'b0;
                end

            end
        end
    end

endmodule