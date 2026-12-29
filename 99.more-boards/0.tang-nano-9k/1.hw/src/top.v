module top #(
    parameter integer CLK_HZ = 32_400_000   // CPU clock; a bench may lower it
) (
    input   clk_27,         // 27 MHz on the Tang Nano 9K

    input   btn_s1_n,       // S1, pin 4, low when pressed
    input   btn_s2_n,       // S2, pin 3

    input   uart_rx,        // pin 18, from the BL702 USB-UART
    output  uart_tx,        // pin 17, to the BL702

    output  [5:0] led_n,

    //HDMI output, goes directly to connector
    output hdmi_clk_p,
    output hdmi_clk_n,
    output  [2:0] hdmi_dat_p,
    output  [2:0] hdmi_dat_n

);

    //clk_27 to 32.4 MHz: PicoRV32 does not meet 64.8 MHz on the GW1NR-9
    wire clk, pll_lock;

    Gowin_rPLL clk27_to_clk32_4(
        .clkout(clk), //output clkout
        .lock(pll_lock),
        .clkin(clk_27) //input clkin
    );

    ///////////////////////////////////
    // Reset: power-on (PLL lock + 2 ms), or S1 + S2 held for 3 s
    ///////////////////////////////////
    reg  [ 1:0] lock_sync = 2'b00;
    reg  [15:0] rst_cnt   = 16'd0;
    reg         resetn    = 1'b0;
    wire        btn_reset;

    always @(posedge clk) begin
        lock_sync <= {lock_sync[0], pll_lock};
        if (!lock_sync[1] || btn_reset) rst_cnt <= 16'd0;
        else if (!(&rst_cnt))           rst_cnt <= rst_cnt + 1'b1;
        resetn <= &rst_cnt;
    end

    ///////////////////////////////////
    // Buttons and the ms counter
    ///////////////////////////////////
    wire [ 4:0] buttons;    // {CENTER, DOWN, LEFT, RIGHT, UP}, as on Basys 3
    wire [31:0] ms;
    wire        buttons_clr;

    buttons9k #(.CLK_HZ(CLK_HZ)) btns (
        .clk       (clk),
        .rst       (!lock_sync[1]),
        .s1_n      (btn_s1_n),
        .s2_n      (btn_s2_n),
        .ms        (ms),
        .clr       (buttons_clr),
        .keys      (buttons),
        .reset_req (btn_reset)
    );

    ///////////////////////////////////
    // Peripheral Bus
    ///////////////////////////////////
	wire            iomem_valid;
	wire            iomem_ready;
	wire    [ 3:0]  iomem_wstrb;
	wire    [31:0]  iomem_addr;
	wire    [31:0]  iomem_wdata;
	wire    [31:0]  iomem_rdata;

	reg     [31:0]  gpio;
	reg     [31:0]  gpio_iomem_rdata;
	reg 		    gpio_iomem_ready;
	wire 		    vga_iomem_ready;

    // enable signals for each of the peripherals
    wire gpio_en    = (iomem_addr[31:24] == 8'h03); /* GPIO mapped to 0x03xx_xxxx */
    wire video_en   = (iomem_addr[31:24] == 8'h05); /* Video device mapped to 0x05xx_xxxx */

    // 0x0300_0000: buttons [20:16] (a read clears their events), gpio [15:0]
    // 0x0300_0004: ms counter
    wire gpio_acc = iomem_valid && !iomem_ready && gpio_en;
    assign buttons_clr = gpio_acc && !iomem_addr[2] && (iomem_wstrb == 4'b0);

    assign led_n[0]   = btn_s1_n;
    assign led_n[1]   = btn_s2_n;
    assign led_n[4:2] = 3'b111;
    assign led_n[5]   = resetn;     // on during reset

    assign iomem_ready = gpio_en ? gpio_iomem_ready : ( video_en ? vga_iomem_ready : 1'b0);
	assign iomem_rdata = gpio_en ? gpio_iomem_rdata : 32'h00000000;

	always @(posedge clk)
	begin
		if (!resetn) begin
			gpio <= 0;
			gpio_iomem_ready <= 0;
		end else begin
			gpio_iomem_ready <= 0;
			if (gpio_acc) begin
				gpio_iomem_ready <= 1;
				gpio_iomem_rdata <= iomem_addr[2] ? ms :
				                    {8'h00, 3'b000, buttons, gpio[15:0]};
				if (!iomem_addr[2]) begin
					if (iomem_wstrb[0]) gpio[7:0] <= iomem_wdata[7:0];
					if (iomem_wstrb[1]) gpio[15:8] <= iomem_wdata[15:8];
					if (iomem_wstrb[2]) gpio[23:16] <= iomem_wdata[23:16];
					if (iomem_wstrb[3]) gpio[31:24] <= iomem_wdata[31:24];
				end
			end
		end
	end

    // UART RX into the clock domain; simpleuart samples it directly
    reg [1:0] rx_sync = 2'b11;
    always @(posedge clk) rx_sync <= {rx_sync[0], uart_rx};

    reg [31:0] 	ram_data, ram_addr;
    reg progmem_wen;

    // uC Circuit
	picosoc_noflash soc (
		.clk	(clk),
		.resetn	(resetn),

		.ser_tx	(uart_tx),
		.ser_rx	(rx_sync[1]),

		.irq_5	(1'b0),
		.irq_6	(1'b0),
		.irq_7	(1'b0),

		.iomem_valid(iomem_valid),
		.iomem_ready(iomem_ready),
		.iomem_wstrb(iomem_wstrb),
		.iomem_addr (iomem_addr),
		.iomem_wdata(iomem_wdata),
		.iomem_rdata(iomem_rdata),

		.progmem_wen	(progmem_wen),
		.progmem_waddr	(ram_addr),
		.progmem_wdata	(ram_data)
	);

    hdmi_wrapper hw(
		.clk_ext(clk_27),
        .clk(clk),
		.reset(!resetn),

		.vga_iomem_ready(vga_iomem_ready),
		.iomem_valid(iomem_valid && video_en),
		.iomem_ready(iomem_ready),
		.iomem_wstrb(iomem_wstrb),
		.iomem_addr(iomem_addr),
		.iomem_wdata(iomem_wdata),

        .hdmi_clk_p(hdmi_clk_p),
        .hdmi_clk_n(hdmi_clk_n),
        .hdmi_dat_p(hdmi_dat_p),
        .hdmi_dat_n(hdmi_dat_n)
	);

endmodule
