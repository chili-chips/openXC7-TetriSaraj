// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//-----------------------------------------------------------------------------
// Whole-SoC bench: top with the game firmware (progmem.v) on PicoRV32.
// It reads the start-up lines from uart_tx, then sends keys into uart_rx and
// presses S1/S2, and checks what the game sees: each loop of main() writes
// reg_gpio = 0x100 | buttons. CLK_HZ = 100 kHz makes 1 ms 100 clocks, so the
// intro screens pass quickly; the UART keeps 281 clocks a bit (clkdiv 279).
// Run: make -C 1.hw/sim soc
//-----------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_soc;
    localparam CLK_HZ = 100_000;
    localparam MS     = CLK_HZ / 1000;     // clocks per ms
    localparam BIT    = 281;               // clocks per UART bit
    localparam [4:0] UP = 5'h01, RIGHT = 5'h02, LEFT = 5'h04,
                     DOWN = 5'h08, CENTER = 5'h10;

    reg  clk = 0, s1_n = 1, s2_n = 1, rx = 1;
    wire tx;
    wire [5:0] led_n;
    wire hcp, hcn;
    wire [2:0] hdp, hdn;

    always #5 clk = ~clk;

    top #(.CLK_HZ(CLK_HZ)) dut (
        .clk_27(clk), .btn_s1_n(s1_n), .btn_s2_n(s2_n),
        .uart_rx(rx), .uart_tx(tx), .led_n(led_n),
        .hdmi_clk_p(hcp), .hdmi_clk_n(hcn), .hdmi_dat_p(hdp), .hdmi_dat_n(hdn));

    integer errors = 0;

    //--- UART TX monitor: print each line the firmware sends
    reg [8*128-1:0] line = 0;
    integer lines = 0, i;
    reg [7:0] c;
    initial forever begin
        @(negedge tx);
        repeat (BIT / 2) @(posedge clk);
        for (i = 0; i < 8; i = i + 1) begin
            repeat (BIT) @(posedge clk);
            c[i] = tx;
        end
        repeat (BIT) @(posedge clk);
        if (c == 8'h0A) begin
            $display("uart_tx: %0s", line);
            lines = lines + 1;
            line = 0;
        end else if (c != 8'h0D)
            line = {line[8*127-1:0], c};
    end

    //--- what the game loop sees
    reg [4:0] seen = 0;
    integer loops = 0;
    always @(posedge clk)
        if (dut.gpio_acc && !dut.iomem_addr[2] && dut.iomem_wstrb[0] &&
            dut.iomem_wdata[8]) begin
            loops = loops + 1;
            seen  = seen | dut.iomem_wdata[4:0];
        end

    task wait_ms(input integer n);
        repeat (n * MS) @(posedge clk);
    endtask

    task send(input [7:0] b);
        integer k;
        begin
            rx = 0; repeat (BIT) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                rx = b[k]; repeat (BIT) @(posedge clk);
            end
            rx = 1; repeat (BIT) @(posedge clk);
        end
    endtask

    // the game reads keys once per loop, and a loop may draw a frame first
    task check(input [4:0] want, input [8*32-1:0] what);
        begin
            wait_ms(1500);
            if (seen !== want) begin
                errors = errors + 1;
                $display("FAIL %0s: game saw %b, want %b", what, seen, want);
            end else
                $display("ok   %0s: game saw %b", what, seen);
            seen = 0;
        end
    endtask

    initial begin
        // the two start-up lines, then the game loop
        wait (lines == 2);
        wait (loops > 0);
        $display("game loop running at %0t", $time);
        seen = 0;
        check(0, "no input");

        send("w");                          check(UP,     "key w");
        send("s");                          check(DOWN,   "key s");
        send("a");                          check(LEFT,   "key a");
        send("d");                          check(RIGHT,  "key d");
        send(" ");                          check(CENTER, "key space");
        send(8'h1B); send("["); send("A");  check(UP,     "arrow Up");
        send(8'h1B); send("["); send("B");  check(DOWN,   "arrow Down");
        send(8'h1B); send("["); send("C");  check(RIGHT,  "arrow Right");
        send(8'h1B); send("["); send("D");  check(LEFT,   "arrow Left");
        send(8'h1B); send("["); send("A");
        send(8'h1B); send("["); send("D");  check(UP | LEFT, "two arrows back to back");
        send("x");                          check(0,      "key x");

        s1_n = 0; wait_ms(60);  s1_n = 1;   check(UP,     "short S1");
        s2_n = 0; wait_ms(60);  s2_n = 1;   check(DOWN,   "short S2");
        s1_n = 0; wait_ms(600); s1_n = 1;   check(CENTER, "long S1");
        s2_n = 0; wait_ms(600); s2_n = 1;   check(LEFT | RIGHT, "long S2");
        s1_n = 0; s2_n = 0; wait_ms(100);
        s1_n = 1; s2_n = 1;                 check(CENTER, "S1 + S2");

        if (errors == 0) $display("PASS tb_soc (%0d game loops)", loops);
        else             $display("FAIL tb_soc: %0d errors", errors);
        $finish;
    end

    initial begin
        #(64'd2_000_000_000);
        $display("FAIL tb_soc: timeout (lines %0d, loops %0d)", lines, loops);
        $finish;
    end
endmodule
