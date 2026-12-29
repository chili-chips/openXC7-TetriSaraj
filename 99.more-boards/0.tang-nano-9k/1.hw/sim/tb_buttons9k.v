// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//-----------------------------------------------------------------------------
// Bench for buttons9k: short, long, both, both 3 s, bounce, glitch, ms.
// CLK_HZ = 10 kHz, so 1 ms is 10 clocks. Run: make -C 1.hw/sim buttons
//-----------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_buttons9k;
    localparam CLK_HZ = 10_000;
    localparam [4:0] UP = 5'h01, RIGHT = 5'h02, LEFT = 5'h04,
                     DOWN = 5'h08, CENTER = 5'h10;

    reg         clk = 0, rst = 1;
    reg         s1_n = 1, s2_n = 1, clr = 0;
    wire [31:0] ms;
    wire [ 4:0] keys;
    wire        reset_req;

    always #50 clk = ~clk;

    buttons9k #(.CLK_HZ(CLK_HZ)) dut (
        .clk(clk), .rst(rst), .s1_n(s1_n), .s2_n(s2_n),
        .ms(ms), .clr(clr), .keys(keys), .reset_req(reset_req));

    integer errors = 0, resets = 0;
    always @(posedge clk) if (reset_req) resets = resets + 1;

    task wait_ms(input integer n);
        repeat (n * (CLK_HZ / 1000)) @(posedge clk);
    endtask

    // what the CPU reads: the keys, then the events clear
    task read_keys(output [4:0] k);
        begin
            @(negedge clk) clr = 1; k = keys;
            @(negedge clk) clr = 0;
        end
    endtask

    task expect_keys(input [4:0] want, input [8*32-1:0] what);
        reg [4:0] k;
        begin
            read_keys(k);
            if (k !== want) begin
                errors = errors + 1;
                $display("FAIL %0s: keys %b, want %b (t = %0d ms)", what, k, want, ms);
            end else
                $display("ok   %0s: keys %b", what, k);
        end
    endtask

    // press with 4 bounces of 1 ms, release with 3 bounces
    task bouncy(input integer btn, input integer hold_ms);
        integer i;
        begin
            for (i = 0; i < 4; i = i + 1) begin
                if (btn == 1) s1_n = 0; else s2_n = 0;
                wait_ms(1);
                if (btn == 1) s1_n = 1; else s2_n = 1;
                wait_ms(1);
            end
            if (btn == 1) s1_n = 0; else s2_n = 0;
            wait_ms(hold_ms);
            for (i = 0; i < 3; i = i + 1) begin
                if (btn == 1) s1_n = 1; else s2_n = 1;
                wait_ms(1);
                if (btn == 1) s1_n = 0; else s2_n = 0;
                wait_ms(1);
            end
            if (btn == 1) s1_n = 1; else s2_n = 1;
        end
    endtask

    reg [31:0] t0;

    initial begin
        repeat (5) @(posedge clk);
        rst = 0;

        // ms counter
        t0 = ms; wait_ms(100);
        if (ms - t0 < 99 || ms - t0 > 101) begin
            errors = errors + 1; $display("FAIL ms: %0d in 100 ms", ms - t0);
        end else $display("ok   ms counter: %0d in 100 ms", ms - t0);
        expect_keys(0, "idle");

        // short S1 with bounce: UP, only after release
        fork bouncy(1, 150); join_none
        wait_ms(100);
        expect_keys(0, "S1 held 100 ms");
        wait_ms(120);
        expect_keys(UP, "short S1 = UP");
        expect_keys(0, "UP cleared by the read");

        // 5 ms glitch: nothing
        s1_n = 0; wait_ms(5); s1_n = 1; wait_ms(50);
        expect_keys(0, "5 ms glitch");

        // short S2: DOWN
        bouncy(2, 80); wait_ms(30);
        expect_keys(DOWN, "short S2 = DOWN");

        // long S1: CENTER at 10 + 400 ms, no UP on release
        s1_n = 0; wait_ms(390);
        expect_keys(0, "S1 held 390 ms");
        wait_ms(40);
        expect_keys(CENTER, "long S1 = CENTER");
        wait_ms(300);
        expect_keys(0, "S1 still held, no repeat");
        s1_n = 1; wait_ms(30);
        expect_keys(0, "long S1 released");

        // long S2: LEFT + RIGHT while held, gone on release, no DOWN
        fork bouncy(2, 700); join_none
        wait_ms(500);
        expect_keys(LEFT | RIGHT, "long S2 = LEFT + RIGHT");
        expect_keys(LEFT | RIGHT, "held level stays");
        wait_ms(250);
        expect_keys(0, "long S2 released (2)");

        // both, 30 ms apart, held 200 ms: CENTER only, no reset
        s1_n = 0; wait_ms(30); s2_n = 0; wait_ms(200);
        expect_keys(CENTER, "S1 + S2 = CENTER");
        s1_n = 1; wait_ms(20); s2_n = 1; wait_ms(30);
        expect_keys(0, "both released, no UP/DOWN");
        if (resets != 0) begin errors = errors + 1; $display("FAIL: reset after 200 ms"); end

        // a long S2, then S1 too: S1 ignored until both are up
        s2_n = 0; wait_ms(450); s1_n = 0; wait_ms(100);
        expect_keys(LEFT | RIGHT, "S1 during long S2");
        s1_n = 1; s2_n = 1; wait_ms(30);
        expect_keys(0, "after long S2 + S1");

        // both held 3.2 s: one reset, about 3 s after the chord
        s1_n = 0; s2_n = 0; wait_ms(2900);
        if (resets != 0) begin errors = errors + 1; $display("FAIL: reset before 3 s"); end
        wait_ms(300);
        if (resets != 1) begin
            errors = errors + 1; $display("FAIL: %0d resets after 3.2 s", resets);
        end else $display("ok   S1 + S2 held 3 s = one reset");
        expect_keys(CENTER, "chord before the reset");
        s1_n = 1; s2_n = 1; wait_ms(30);
        expect_keys(0, "after the reset");

        if (errors == 0) $display("PASS tb_buttons9k");
        else             $display("FAIL tb_buttons9k: %0d errors", errors);
        $finish;
    end
endmodule
