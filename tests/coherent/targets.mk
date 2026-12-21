# Retained bare-metal firmware only. Normal simulation has no test hooks.
WALLY := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/../..)
CROSS_COMPILE ?= riscv-none-elf-
RISCV_GCC_BIN ?= $(CROSS_COMPILE)gcc
RISCV_OBJCOPY_BIN ?= $(CROSS_COMPILE)objcopy
QC_TEST_DIR := $(WALLY)/sim/verilator/wkdir/qc-test
PTW_ITERS ?= 256
PTW_GROUPS ?= 1024
PTW_PROGRAM := $(QC_TEST_DIR)/ptw-n$(PTW_ITERS)-g$(PTW_GROUPS)
.DEFAULT_GOAL := multicore-qc-fpga

$(PTW_PROGRAM).elf: $(WALLY)/tests/coherent/ptw-last-beat-rv32.S
	mkdir -p $(dir $@)
	$(RISCV_GCC_BIN) -DPTW_ITERS=$(PTW_ITERS) -DPTW_GROUPS=$(PTW_GROUPS) -Wl,--no-relax -nostdlib -static -fno-pic -march=rv32imac_zicsr_zifencei -mabi=ilp32 -Wl,-Ttext=0x80000000 -Wl,--build-id=none $< -o $@
$(PTW_PROGRAM).img: $(PTW_PROGRAM).elf
	$(RISCV_OBJCOPY_BIN) -O binary $< $@
$(QC_TEST_DIR)/boot.elf: $(WALLY)/tests/coherent/qc-boot-rv32.S
	mkdir -p $(dir $@)
	$(RISCV_GCC_BIN) -nostdlib -static -fno-pic -march=rv32imac_zicsr -mabi=ilp32 -Wl,-Ttext=0x1000 -Wl,--build-id=none $< -o $@
$(QC_TEST_DIR)/%.bin: $(QC_TEST_DIR)/%.elf
	$(RISCV_OBJCOPY_BIN) -O binary $< $@.raw
	truncate -s %8 $@.raw
	$(RISCV_OBJCOPY_BIN) --reverse-bytes=8 -I binary -O binary $@.raw $@
.PHONY: multicore-qc-fpga
multicore-qc-fpga: $(PTW_PROGRAM).img
