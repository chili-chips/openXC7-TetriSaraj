// SPDX-FileCopyrightText: 2026 Chili.CHIPS
//
// SPDX-License-Identifier: BSD-3-Clause
//-----------------------------------------------------------------------------
// Five game buttons from the Tang Nano 9K's two, S1 and S2 (active-low).
//
//   short S1        UP      (move the piece up)
//   short S2        DOWN    (move the piece down)
//   long  S1        CENTER  (rotate; restart after "The End")
//   long  S2        LEFT + RIGHT while held (push the piece to the centre)
//   S1 + S2         CENTER  (same as long S1)
//   S1 + S2, 3 s    reset_req
//
// A short press counts on release, a long one after LONG_MS. Once a long
// press or a chord starts, the other button does nothing until both are up.
// Short presses and CENTER are events: they stay set until the CPU reads
// them (clr). LEFT + RIGHT follow the long S2 hold as a level.
//
// Debounce: a button changes only after DEBOUNCE_MS of steady input. All
// timing comes from the free-running ms counter, which the CPU also reads.
//-----------------------------------------------------------------------------
module buttons9k #(
    parameter integer CLK_HZ      = 32_400_000,
    parameter integer DEBOUNCE_MS = 10,
    parameter integer LONG_MS     = 400,
    parameter integer REPEAT_MS   = 0,      // long S1 repeats CENTER; 0: off
    parameter integer RESET_MS    = 3000    // S1 + S2 held: reset; 0: off
) (
    input             clk,
    input             rst,        // power-on only: not the CPU reset

    input             s1_n,       // S1, pin 4
    input             s2_n,       // S2, pin 3

    output reg [31:0] ms,         // free-running milliseconds
    input             clr,        // CPU read of the keys: clear the events
    output     [ 4:0] keys,       // {CENTER, DOWN, LEFT, RIGHT, UP}
    output reg        reset_req   // one clock
);
    localparam integer TICK_DIV = CLK_HZ / 1000;

    //--- ms tick and counter
    reg [$clog2(TICK_DIV)-1:0] div;
    reg                        tick;

    always @(posedge clk) begin
        if (rst) begin
            div  <= 0;
            tick <= 1'b0;
            ms   <= 0;
        end else begin
            tick <= (div == TICK_DIV - 1);
            div  <= (div == TICK_DIV - 1) ? 0 : div + 1'b1;
            if (tick) ms <= ms + 1'b1;
        end
    end

    //--- sync and debounce; p1, p2 = pressed
    reg [1:0] s1_sync, s2_sync;
    reg [7:0] db1, db2;
    reg       p1, p2;

    always @(posedge clk) begin
        s1_sync <= {s1_sync[0], ~s1_n};
        s2_sync <= {s2_sync[0], ~s2_n};
        if (rst) begin
            db1 <= 0;
            db2 <= 0;
            p1  <= 1'b0;
            p2  <= 1'b0;
        end else begin
            if (s1_sync[1] == p1)          db1 <= 0;
            else if (db1 == DEBOUNCE_MS) begin
                p1  <= s1_sync[1];
                db1 <= 0;
            end else if (tick)             db1 <= db1 + 1'b1;

            if (s2_sync[1] == p2)          db2 <= 0;
            else if (db2 == DEBOUNCE_MS) begin
                p2  <= s2_sync[1];
                db2 <= 0;
            end else if (tick)             db2 <= db2 + 1'b1;
        end
    end

    //--- gestures
    localparam [2:0] IDLE  = 3'd0,
                     P1    = 3'd1,   // S1 down, not yet long
                     P2    = 3'd2,
                     HOLD1 = 3'd3,   // S1 long
                     HOLD2 = 3'd4,   // S2 long
                     BOTH  = 3'd5,
                     WAIT  = 3'd6;   // until both are up

    localparam [4:0] K_UP     = 5'h01,
                     K_RIGHT  = 5'h02,
                     K_LEFT   = 5'h04,
                     K_DOWN   = 5'h08,
                     K_CENTER = 5'h10;

    reg [ 2:0] state, next;
    reg [11:0] t;           // ms in this state, saturates
    reg        t_clr;
    reg [ 4:0] ev, ev_set;

    always @(*) begin
        next      = state;
        ev_set    = 5'd0;
        t_clr     = 1'b0;
        reset_req = 1'b0;
        case (state)
            IDLE:
                if (p1 && p2)       begin next = BOTH; ev_set = K_CENTER; end
                else if (p1)              next = P1;
                else if (p2)              next = P2;
            P1:
                if (p2)             begin next = BOTH;  ev_set = K_CENTER; end
                else if (!p1)       begin next = IDLE;  ev_set = K_UP;     end
                else if (t >= LONG_MS)
                                    begin next = HOLD1; ev_set = K_CENTER; end
            P2:
                if (p1)             begin next = BOTH;  ev_set = K_CENTER; end
                else if (!p2)       begin next = IDLE;  ev_set = K_DOWN;   end
                else if (t >= LONG_MS)    next = HOLD2;
            HOLD1:
                if (!p1)                  next = WAIT;
                else if (REPEAT_MS != 0 && t >= REPEAT_MS)
                                    begin t_clr = 1'b1; ev_set = K_CENTER; end
            HOLD2:
                if (!p2)                  next = WAIT;
            BOTH:
                if (!p1 || !p2)           next = WAIT;
                else if (RESET_MS != 0 && t >= RESET_MS)
                                    begin next = WAIT;  reset_req = 1'b1;  end
            default: // WAIT
                if (!p1 && !p2)           next = IDLE;
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            t     <= 0;
            ev    <= 0;
        end else begin
            state <= next;
            if (next != state || t_clr) t <= 0;
            else if (tick && !(&t))     t <= t + 1'b1;
            ev <= (clr ? 5'd0 : ev) | ev_set;
        end
    end

    assign keys = ev | ((state == HOLD2) ? (K_LEFT | K_RIGHT) : 5'd0);

endmodule
