# SPDX-FileCopyrightText: 2026 Chili.CHIPS
#
# SPDX-License-Identifier: BSD-3-Clause
#
# Icarus Verilog benches for the 9K controls.
#   make buttons   S1/S2 gestures, debounce, reset (a few seconds)
#   make soc       the whole SoC with the game firmware: UART keys and
#                  buttons as main() sees them (about a minute)

SRC  = ../src
OUT ?= sim_build
IVERILOG ?= iverilog -g2012 -Wall -Wno-timescale

.PHONY: all buttons soc clean
all: buttons soc

$(OUT):
	mkdir -p $@

buttons: | $(OUT)
	$(IVERILOG) -o $(OUT)/tb_buttons9k tb_buttons9k.v $(SRC)/ip.misc/buttons9k.v
	vvp -n $(OUT)/tb_buttons9k | tee $(OUT)/tb_buttons9k.log
	grep -q '^PASS' $(OUT)/tb_buttons9k.log

soc: | $(OUT)
	$(IVERILOG) -o $(OUT)/tb_soc -s tb_soc tb_soc.v soc_stubs.v \
	   $(SRC)/top.v $(SRC)/ip.misc/buttons9k.v $(SRC)/ip.misc/simpleuart.v \
	   $(SRC)/ip.cpu/picosoc_noflash.v $(SRC)/ip.cpu/picorv32.v $(SRC)/progmem.v
	vvp -n $(OUT)/tb_soc | tee $(OUT)/tb_soc.log
	grep -q '^PASS' $(OUT)/tb_soc.log

clean:
	rm -rf $(OUT)
