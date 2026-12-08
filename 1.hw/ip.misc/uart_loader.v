// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//
// UART firmware loader: takes a program image from the serial port
// (2.sw/program.py) and writes it into the program memory, word by word.
// The serial port is PicoSoC's simpleuart (8N1).
//
// Frame, in bytes:
//   0x23 ('#'), command (not checked), length low, length high (in words),
//   length x 4 data bytes (each word LSB first), checksum, 0x0D
// The checksum is the 8-bit sum of the data bytes. Word n goes to address n;
// the program memory decodes only its own address bits, so the image must fit.
// There is no time-out: after a broken frame, switch the loader off and on.
// Answer: 0x55 if the checksum and the end byte are right, else the checksum
// computed here. Bytes outside a frame are ignored.

module uart_loader #(
    parameter integer CLK_HZ = 100_000_000,
    parameter integer BAUD   = 115_200
) (
    input             clk,
    input             reset,   // sync, active high
    input             enable,  // loader on; off: idle, tx high
    input             rx,      // serial in (asynchronous)
    output            tx,      // serial out
    output reg        wen,     // one clock per word
    output reg [15:0] waddr,   // word address
    output reg [31:0] wdata,
    output            busy,    // inside a frame
    output reg [ 5:0] status   // since the last frame start:
                               //  [0] start, [1] data word, [2] checksum
                               //  [3] end byte, [4] error, [5] done
);

  // simpleuart takes (bit time - 2) clocks as its divider
  localparam [31:0] DIV = (CLK_HZ + BAUD / 2) / BAUD - 2;

  localparam [7:0] SOP = 8'h23;
  localparam [7:0] EOP = 8'h0D;
  localparam [7:0] ACK = 8'h55;

  localparam [3:0]
      S_INIT = 4'd0,  // set the baud rate
      S_SOP  = 4'd1,
      S_CMD  = 4'd2,
      S_LENL = 4'd3,
      S_LENH = 4'd4,
      S_DATA = 4'd5,
      S_CS   = 4'd6,
      S_EOP  = 4'd7,
      S_ANS  = 4'd8;  // send the answer

  // two-flop synchronizer on rx (data path, idles high)
  reg rx_m, rx_s;
  initial begin
    rx_m = 1'b1;
    rx_s = 1'b1;
  end
  always @(posedge clk) begin
    rx_m <= rx;
    rx_s <= rx_m;
  end

  reg  [ 3:0] state;
  reg  [15:0] len;  // words in the frame
  reg  [ 1:0] nbyte;  // byte within the word
  reg  [ 7:0] sum;
  reg  [ 7:0] answer;

  wire        uart_resetn = ~reset & enable;
  wire        div_we = (state == S_INIT);
  wire        dat_we = (state == S_ANS);
  /* verilator lint_off UNUSEDSIGNAL */  // only the valid flag and the byte
  wire [31:0] dat_do;
  /* verilator lint_on UNUSEDSIGNAL */
  wire        dat_wait;
  wire        rx_valid = ~dat_do[31];  // simpleuart reads all ones when empty
  wire [ 7:0] rx_byte = dat_do[7:0];
  wire        rx_take = rx_valid & (state != S_INIT) & (state != S_ANS);

  simpleuart uart (
      .clk         (clk),
      .resetn      (uart_resetn),
      .ser_tx      (tx),
      .ser_rx      (rx_s),
      .reg_div_we  ({4{div_we}}),
      .reg_div_di  (DIV),
      /* verilator lint_off PINCONNECTEMPTY */
      .reg_div_do  (  /*LINT:OK*/),  // divider is write-only here
      /* verilator lint_on PINCONNECTEMPTY */
      .reg_dat_we  (dat_we),
      .reg_dat_re  (rx_take),
      .reg_dat_di  ({24'd0, answer}),
      .reg_dat_do  (dat_do),
      .reg_dat_wait(dat_wait)
  );

  assign busy = (state != S_INIT) & (state != S_SOP);

  always @(posedge clk) begin
    if (~uart_resetn) begin
      state  <= S_INIT;
      len    <= 16'd0;
      nbyte  <= 2'd0;
      sum    <= 8'd0;
      answer <= 8'd0;
      wen    <= 1'b0;
      waddr  <= 16'd0;
      status <= 6'd0;
    end else begin
      wen <= 1'b0;
      case (state)
        S_INIT: state <= S_SOP;

        S_SOP:
        if (rx_take && (rx_byte == SOP)) begin
          status <= 6'b000001;
          sum    <= 8'd0;
          nbyte  <= 2'd0;
          state  <= S_CMD;
        end

        S_CMD: if (rx_take) state <= S_LENL;

        S_LENL:
        if (rx_take) begin
          len[7:0] <= rx_byte;
          state    <= S_LENH;
        end

        S_LENH:
        if (rx_take) begin
          len[15:8] <= rx_byte;
          waddr     <= 16'hFFFF;  // the first word goes to 0
          state     <= ({rx_byte, len[7:0]} == 16'd0) ? S_CS : S_DATA;
        end

        S_DATA:
        if (rx_take) begin
          sum   <= sum + rx_byte;
          nbyte <= nbyte + 2'd1;
          if (nbyte == 2'd3) begin
            wen       <= 1'b1;
            waddr     <= waddr + 16'd1;
            status[1] <= 1'b1;
            if (waddr + 16'd2 == len) state <= S_CS;
          end
        end

        S_CS:
        if (rx_take) begin
          status[2] <= 1'b1;
          if (rx_byte == sum) begin
            state <= S_EOP;
          end else begin
            status[4] <= 1'b1;
            answer    <= sum;
            state     <= S_ANS;
          end
        end

        S_EOP:
        if (rx_take) begin
          status[3] <= 1'b1;
          if (rx_byte == EOP) begin
            status[5] <= 1'b1;
            answer    <= ACK;
          end else begin
            status[4] <= 1'b1;
            answer    <= sum;
          end
          state <= S_ANS;
        end

        S_ANS: if (~dat_wait) state <= S_SOP;

        default: state <= S_INIT;
      endcase
    end
  end

  // data bytes shift in from the top: after four, the first is the LSB
  always @(posedge clk) begin
    if ((state == S_DATA) && rx_take) wdata <= {rx_byte, wdata[31:8]};
  end

endmodule
