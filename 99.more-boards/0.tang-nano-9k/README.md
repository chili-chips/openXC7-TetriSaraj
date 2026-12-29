# TetriSaraj on the Sipeed Tang Nano 9K

The full game on a GW1NR-9: PicoRV32 at 32.4 MHz, HDMI 1280x720. Not tried on a board yet.

## Controls

In TetriSaraj the pieces fall sideways, from the left or right edge to the centre. Up/down steers a piece; left/right pushes it toward the centre.

<table>
<tr><th>Game action</th><th>Buttons S1, S2</th><th>UART console</th><th>Basys 3</th></tr>
<tr><td>move up</td><td>short S1</td><td><code>w</code>, Up</td><td>btnU</td></tr>
<tr><td>move down</td><td>short S2</td><td><code>s</code>, Down</td><td>btnD</td></tr>
<tr><td>push to the centre</td><td>long S2, keeps pushing while held</td><td><code>a</code>, Left / <code>d</code>, Right</td><td>btnL / btnR</td></tr>
<tr><td>rotate; restart after "The End"</td><td>long S1, or S1 + S2</td><td>space</td><td>btnC</td></tr>
<tr><td>reset</td><td>S1 + S2 held 3 s</td><td></td><td></td></tr>
</table>

- **Short** is a press under 400 ms; it counts on release. **Long** fires at 400 ms. After a long press or S1 + S2, the other button does nothing until both are up.
- **Debounce:** in RTL (`1.hw/src/ip.misc/buttons9k.v`), 10 ms, on a hardware ms counter; the firmware's timing loops no longer set any time.
- **Reset:** at power-on, PLL lock plus 2 ms. LED 5 is on during reset; LEDs 0 and 1 show S1 and S2.
- **UART console:** the on-board BL702 USB-UART, **115200 baud**, 8N1. FPGA pin 17 is TX, pin 18 is RX (schematic nets `PIN17_IOB2A_FPGA_TX`, `PIN18_IOB2B_FPGA_RX`). At start-up the game prints the keys:

  ```
  TetriSaraj!
  Keys: w/s or Up/Down = move, a/d or Left/Right = push to centre, space = rotate/restart
  ```

  Open it with e.g. `picocom -b 115200 /dev/ttyUSB1` (usually the second of the BL702's two ports).

## Build

```
make firmware                                # 2.sw/main.c -> 1.hw/src/progmem.v
cd 1.hw/build-gowin && gw_sh run-gowin.tcl   # -> 3.build/top.fs, fails if timing fails
openFPGALoader -b tangnano9k 3.build/top.fs  # SRAM; add -f for flash
```

Results (Gowin EDA 1.9.12.04):

<table>
<tr><th>LUT, ALU</th><th>Registers</th><th>BSRAM</th><th>CPU clock, Fmax</th><th>Pixel clock, Fmax</th><th>Program</th></tr>
<tr><td>3458, 838 (50%)</td><td>1572 (24%)</td><td>24 of 26</td><td>32.4 MHz, 36.9 MHz</td><td>64.8 MHz, 65.8 MHz</td><td>9476 B of the 16 KB built ROM</td></tr>
</table>

The ROM window is 32 KB, but Gowin builds only the 8 BSRAM (16 KB) the program fills; a program past 16 KB needs 16, more than the chip has left.

## Benches

Icarus Verilog, in `1.hw/sim`:

- `make buttons`: S1/S2 gestures: short, long, both, both 3 s, bounce, a 5 ms glitch, the ms counter.
- `make soc`: the whole SoC running the game firmware. It sends keys and arrow sequences into `uart_rx`, presses S1/S2, and checks what `main()` sees.
