// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//
// 4-digit 7-segment display driver (Basys 3: common anode, all active low).
// Shows number in decimal (its lowest four digits, leading zeros shown).
// The digits are scanned left to right, 2^SCAN_BITS clocks each
// (2.6 ms at 100 MHz). The decimal digits come from a serial binary-to-BCD
// converter (shift and add 3), which runs again and again, 18 clocks a pass.
// cathodes = {dp, a, b, c, d, e, f, g}, dp always off.

module seven_segment_ctrl #(
    parameter integer SCAN_BITS = 18
) (
    input             clk,
    input             reset,     // sync, active high
    input      [15:0] number,
    output reg [ 3:0] anodes,
    output reg [ 7:0] cathodes
);

  // binary to BCD, one bit per clock
  reg  [15:0] bin;  // bits still to shift in
  reg  [15:0] bcd;  // four BCD digits being built
  reg  [15:0] digits;  // last finished result
  reg  [ 4:0] step;

  // add 3 to each BCD digit above 4, before the shift
  wire [ 3:0] d0 = (bcd[3:0] > 4'd4) ? bcd[3:0] + 4'd3 : bcd[3:0];
  wire [ 3:0] d1 = (bcd[7:4] > 4'd4) ? bcd[7:4] + 4'd3 : bcd[7:4];
  wire [ 3:0] d2 = (bcd[11:8] > 4'd4) ? bcd[11:8] + 4'd3 : bcd[11:8];
  /* verilator lint_off UNUSEDSIGNAL */  // d3[3]: carry into a fifth digit, dropped
  wire [ 3:0] d3 = (bcd[15:12] > 4'd4) ? bcd[15:12] + 4'd3 : bcd[15:12];
  /* verilator lint_on UNUSEDSIGNAL */

  always @(posedge clk) begin
    if (reset) begin
      step   <= 5'd0;
      digits <= 16'd0;
    end else if (step == 5'd17) begin
      step   <= 5'd0;
      digits <= bcd;
    end else begin
      step <= step + 5'd1;
    end
  end

  // data path: loaded at step 0, shifted at steps 1-16, read at 17; no reset
  always @(posedge clk) begin
    if (step == 5'd0) begin
      bin <= number;
      bcd <= 16'd0;
    end else if (step != 5'd17) begin
      bin <= {bin[14:0], 1'b0};
      bcd <= {d3[2:0], d2, d1, d0, bin[15]};
    end
  end

  // digit scan
  reg [SCAN_BITS+1:0] scan;
  wire [1:0] sel = scan[SCAN_BITS+1:SCAN_BITS];  // 0 = leftmost digit

  reg [3:0] digit;
  always @(*) begin
    case (sel)
      2'd0:    digit = digits[15:12];
      2'd1:    digit = digits[11:8];
      2'd2:    digit = digits[7:4];
      default: digit = digits[3:0];
    endcase
  end

  // segments a..g (a = bit 6), active low
  reg [6:0] seg_n;
  always @(*) begin
    case (digit)
      4'd0:    seg_n = 7'b0000001;
      4'd1:    seg_n = 7'b1001111;
      4'd2:    seg_n = 7'b0010010;
      4'd3:    seg_n = 7'b0000110;
      4'd4:    seg_n = 7'b1001100;
      4'd5:    seg_n = 7'b0100100;
      4'd6:    seg_n = 7'b0100000;
      4'd7:    seg_n = 7'b0001111;
      4'd8:    seg_n = 7'b0000000;
      4'd9:    seg_n = 7'b0000100;
      default: seg_n = 7'b1111110;  // "-", never shown
    endcase
  end

  always @(posedge clk) begin
    if (reset) begin
      scan     <= {(SCAN_BITS + 2) {1'b0}};
      anodes   <= 4'b1111;
      cathodes <= 8'hFF;
    end else begin
      scan     <= scan + 1'b1;
      anodes   <= ~(4'b1000 >> sel);
      cathodes <= {1'b1, seg_n};
    end
  end

endmodule
