// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//
// Push-button debouncer: one output pulse per press.
// The input is synchronized, then must hold a new level for STABLE_US before
// it is taken. Each taken press (0 -> 1) gives a PULSE_US long pulse on out;
// a release gives none. The firmware polls the buttons, so the pulse is long
// enough to be seen and short enough to count as one press.

module debounce #(
    parameter integer CLK_HZ    = 100_000_000,
    parameter integer STABLE_US = 5000,  // input must hold this long (5 ms)
    parameter integer PULSE_US  = 250    // output pulse per press (0.25 ms)
    // the counters below hold up to 2^20 and 2^16 clocks (10 ms, 0.65 ms)
) (
    input      clk,
    input      in,
    output reg out
);

  localparam integer STABLE_CYC = CLK_HZ / 1_000_000 * STABLE_US;
  localparam integer PULSE_CYC = CLK_HZ / 1_000_000 * PULSE_US;
  localparam [31:0] STABLE_M1 = STABLE_CYC - 1;
  localparam [31:0] PULSE_M1 = PULSE_CYC - 1;
  localparam [19:0] STABLE_LAST = STABLE_M1[19:0];
  localparam [15:0] PULSE_LAST = PULSE_M1[15:0];

  // two-flop synchronizer (data path, no reset needed)
  reg in_m, in_s;
  always @(posedge clk) begin
    in_m <= in;
    in_s <= in_m;
  end

  // control flops start from their power-up values (no reset port)
  reg        level;  // debounced input
  reg [19:0] stable_cnt;
  reg [15:0] pulse_cnt;
  initial begin
    level      = 1'b0;
    stable_cnt = 20'd0;
    pulse_cnt  = 16'd0;
    out        = 1'b0;
  end

  wire take = (in_s != level) && (stable_cnt == STABLE_LAST);

  always @(posedge clk) begin
    if (in_s == level) stable_cnt <= 20'd0;
    else if (take) stable_cnt <= 20'd0;
    else stable_cnt <= stable_cnt + 20'd1;

    if (take) level <= in_s;
  end

  always @(posedge clk) begin
    if (take && in_s) begin
      pulse_cnt <= PULSE_LAST;
      out       <= 1'b1;
    end else if (pulse_cnt != 16'd0) begin
      pulse_cnt <= pulse_cnt - 16'd1;
    end else begin
      out <= 1'b0;
    end
  end

endmodule
