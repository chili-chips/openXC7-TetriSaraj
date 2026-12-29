// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//-----------------------------------------------------------------------------
// Bench stand-ins for the Gowin rPLL and the HDMI back-end: the clock passes
// through, and the video bus answers as hdmi_wrapper does, without video.
//-----------------------------------------------------------------------------
`timescale 1ns/1ps
module Gowin_rPLL (output clkout, output reg lock, input clkin);
    assign clkout = clkin;
    initial begin
        lock = 1'b0;
        repeat (20) @(posedge clkin);
        lock = 1'b1;
    end
endmodule

module hdmi_wrapper (
    input             clk_ext,
    input             clk,
    input             reset,
    output reg        vga_iomem_ready,
    input             iomem_valid,
    input             iomem_ready,
    input      [ 3:0] iomem_wstrb,
    input      [31:0] iomem_addr,
    input      [31:0] iomem_wdata,
    output            hdmi_clk_p,
    output            hdmi_clk_n,
    output     [ 2:0] hdmi_dat_p,
    output     [ 2:0] hdmi_dat_n
);
    always @(posedge clk)
        if (reset) vga_iomem_ready <= 1'b0;
        else       vga_iomem_ready <= iomem_valid && !iomem_ready;

    assign hdmi_clk_p = 1'b0;
    assign hdmi_clk_n = 1'b1;
    assign hdmi_dat_p = 3'b000;
    assign hdmi_dat_n = 3'b111;
endmodule
