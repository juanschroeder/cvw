dst := IP

all: ArtyA7

.PHONY: ArtyA7 vcu118 vcu108 genesys2 nexysa7

ArtyA7: export XILINX_PART := xc7a100tcsg324-1
ArtyA7: export XILINX_BOARD := digilentinc.com:arty-a7-100:part0:1.1
ArtyA7: export board := ArtyA7
ArtyA7: export SYSTEMCLOCK := 20000000
ArtyA7: export MAXSDCCLOCK  :=  5000000
ArtyA7: FPGA_Arty

vcu118: export XILINX_PART := xcvu9p-flga2104-2L-e
vcu118: export XILINX_BOARD := xilinx.com:vcu118:part0:2.4
vcu118: export board := vcu118
vcu118: export SYSTEMCLOCK := 71000000
vcu118: export MAXSDCCLOCK  :=  1000000
vcu118: FPGA_VCU

vcu108: export XILINX_PART := xcvu095-ffva2104-2-e
vcu108: export XILINX_BOARD := xilinx.com:vcu108:part0:1.7
vcu108: export board := vcu108
vcu108: export SYSTEMCLOCK := 50000000
vcu108: export MAXSDCCLOCK  := 12500000
vcu108: FPGA_VCU

genesys2: export XILINX_PART := xc7k325tffg900-2
genesys2: export XILINX_BOARD := digilentinc.com:genesys2:part0:1.1
genesys2: export board := genesys2
genesys2: export SYSTEMCLOCK := 40000000
genesys2: export MAXSDCCLOCK  := 10000000
genesys2: FPGA_GENESYS2

nexysa7: export XILINX_PART := xc7a100tcsg324-1
nexysa7: export XILINX_BOARD := digilentinc.com:nexys-a7-100t:part0:1.0
nexysa7: export board := nexysa7
nexysa7: export SYSTEMCLOCK := 20000000
nexysa7: export MAXSDCCLOCK  :=  10000000
nexysa7: FPGA_NEXYSA7

boardconfig = $(board)
litedramconfig = genesys2soc

NEXYSA7_SOC_TARGETS := nexysa7soc nexysa7rv32w64soc nexysa7cva6rv32w64soc nexysa7cva6sprv32w64soc nexysa7vexsoc nexysa7vexiirv32soc nexysa7vexiisoc nexysa7naxrv32soc nexysa7naxsoc
$(NEXYSA7_SOC_TARGETS): export XILINX_PART := xc7a100tcsg324-1
$(NEXYSA7_SOC_TARGETS): export XILINX_BOARD := digilentinc.com:nexys-a7-100t:part0:1.0
$(NEXYSA7_SOC_TARGETS): export MAXSDCCLOCK := 10000000
$(NEXYSA7_SOC_TARGETS): export MIG_ADDR_WIDTH := 27
$(NEXYSA7_SOC_TARGETS): export BUSCLOCK := 60000000
$(NEXYSA7_SOC_TARGETS): export SPL_BOARD_FRAGMENTS := cvwsoc_spl_nexysa7.config

GENESYS2_SOC_TARGETS := genesys2soc genesys2cva6soc genesys2cva6spsoc genesys2cva6sprv32w64soc genesys2cva6rv32w64soc \
	genesys2socxlnx genesys2rv32soc genesys2rv32minsoc genesys2rv32w64soc genesys2vexsoc genesys2vexiirv32soc genesys2vexiisoc genesys2naxsoc genesys2naxrv32soc \
	genesys2cva6dcsoc genesys2cva6spdcsoc genesys2cva6dcrv32w64soc genesys2cva6spdcrv32w64soc genesys2cva6spqcrv32w64soc
$(GENESYS2_SOC_TARGETS): export XILINX_PART := xc7k325tffg900-2
$(GENESYS2_SOC_TARGETS): export XILINX_BOARD := digilentinc.com:genesys2:part0:1.1
$(GENESYS2_SOC_TARGETS): export MAXSDCCLOCK := 5000000
$(GENESYS2_SOC_TARGETS): export MIG_ADDR_WIDTH := 30
$(GENESYS2_SOC_TARGETS): export BUSCLOCK := 100000000

nexysa7soc: export board := nexysa7soc
nexysa7soc: export SYSTEMCLOCK := 20000000
nexysa7soc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7
nexysa7soc: FPGA_NEXYSA7SOC
nexysa7soc: export litedramconfig := nexysa7soc
nexysa7soc: export MEM_WIDTH  :=  64

nexysa7rv32w64soc: export board := nexysa7rv32w64soc
nexysa7rv32w64soc: export SYSTEMCLOCK := 25000000
nexysa7rv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7rv32
nexysa7rv32w64soc: FPGA_NEXYSA7RV32W64SOC
nexysa7rv32w64soc: export litedramconfig := nexysa7soc
nexysa7rv32w64soc: export MEM_WIDTH  :=  64

# CVA6
nexysa7cva6rv32w64soc: export board := nexysa7rv32w64soc
nexysa7cva6rv32w64soc: export boardconfig := nexysa7cva6rv32w64soc
nexysa7cva6rv32w64soc: export SYSTEMCLOCK := 40000000
nexysa7cva6rv32w64soc nexysa7cva6sprv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7cva6rv32
nexysa7cva6rv32w64soc: FPGA_NEXYSA7RV32W64SOC
nexysa7cva6rv32w64soc: export litedramconfig := nexysa7soc
nexysa7cva6rv32w64soc: export MEM_WIDTH  :=  64

# CVA6S+
nexysa7cva6sprv32w64soc: export board := nexysa7rv32w64soc
nexysa7cva6sprv32w64soc: export boardconfig := nexysa7cva6sprv32w64soc
nexysa7cva6sprv32w64soc: export SYSTEMCLOCK := 40000000
nexysa7cva6sprv32w64soc: FPGA_NEXYSA7RV32W64SOC
nexysa7cva6sprv32w64soc: export litedramconfig := nexysa7soc
nexysa7cva6sprv32w64soc: export MEM_WIDTH  :=  64

# VEXRISCV
nexysa7vexsoc: export board := nexysa7rv32w64soc
nexysa7vexsoc: export boardconfig := nexysa7vexsoc
nexysa7vexsoc: export SYSTEMCLOCK := 60000000
nexysa7vexsoc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7vex
nexysa7vexsoc: FPGA_NEXYSA7RV32W64SOC
nexysa7vexsoc: export litedramconfig := nexysa7soc
nexysa7vexsoc: export MEM_WIDTH  :=  64

# VEXII
nexysa7vexiirv32soc: export board := nexysa7rv32w64soc
nexysa7vexiirv32soc: export boardconfig := nexysa7vexiirv32soc
nexysa7vexiirv32soc: export SYSTEMCLOCK := 100000000
nexysa7vexiirv32soc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7rv32
nexysa7vexiirv32soc: export MEM_WIDTH := 64
nexysa7vexiirv32soc: export litedramconfig := nexysa7soc
nexysa7vexiirv32soc: FPGA_NEXYSA7RV32W64SOC

nexysa7vexiisoc: export board := nexysa7soc
nexysa7vexiisoc: export boardconfig := nexysa7vexiisoc
nexysa7vexiisoc: export SYSTEMCLOCK := 80000000
nexysa7vexiisoc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7
nexysa7vexiisoc: export MEM_WIDTH := 64
nexysa7vexiisoc: export litedramconfig := nexysa7soc
nexysa7vexiisoc: FPGA_NEXYSA7SOC

# NAXRISCV
nexysa7naxsoc: export board := nexysa7soc
nexysa7naxsoc: export boardconfig := nexysa7naxsoc
nexysa7naxsoc: export SYSTEMCLOCK := 100000000
nexysa7naxsoc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7nax
nexysa7naxsoc: export MEM_WIDTH := 64
nexysa7naxsoc: export litedramconfig := nexysa7soc
nexysa7naxsoc: FPGA_NEXYSA7SOC

nexysa7naxrv32soc: export board := nexysa7rv32w64soc
nexysa7naxrv32soc: export boardconfig := nexysa7naxrv32soc
nexysa7naxrv32soc: export SYSTEMCLOCK := 90000000
nexysa7naxrv32soc: export SPL_DEVICE_TREE := cvwsoc-spl-nexysa7naxrv32
nexysa7naxrv32soc: export MEM_WIDTH := 64
nexysa7naxrv32soc: export litedramconfig := nexysa7soc
nexysa7naxrv32soc: FPGA_NEXYSA7RV32W64SOC



genesys2soc: export board := genesys2soc
genesys2soc: export SYSTEMCLOCK := 40000000
genesys2soc genesys2socxlnx: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2
genesys2soc: export MEM_WIDTH  :=  64
genesys2soc: FPGA_GENESYS2SOC

genesys2socxlnx: export board := genesys2socxlnx
genesys2socxlnx: export SYSTEMCLOCK := 40000000
genesys2socxlnx: FPGA_GENESYS2SOCXLNX

genesys2rv32soc: export board := genesys2rv32soc
genesys2rv32soc: export SYSTEMCLOCK := 55000000
genesys2rv32soc genesys2rv32minsoc genesys2rv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2rv32
genesys2rv32soc: export MEM_WIDTH := 32
genesys2rv32soc: export litedramconfig := genesys2w32soc
genesys2rv32soc: FPGA_GENESYS2RV32SOC

# same build as rv32soc but different config (no changes beyond this)
genesys2rv32minsoc: export board := genesys2rv32soc
genesys2rv32minsoc: export boardconfig := genesys2rv32minsoc
genesys2rv32minsoc: export SYSTEMCLOCK := 55000000
genesys2rv32minsoc: export MEM_WIDTH  :=  32
genesys2rv32minsoc: export litedramconfig := genesys2w32soc
genesys2rv32minsoc: FPGA_GENESYS2RV32SOC

# same FPGA build as rv32 with different config
genesys2rv32w64soc: export board := genesys2rv32w64soc
genesys2rv32w64soc: export SYSTEMCLOCK := 55000000
genesys2rv32w64soc: export MEM_WIDTH  :=  64
genesys2rv32w64soc: FPGA_GENESYS2RV32SOC


# CVA6: use genesys2 setup but genesys2cva6 boardconfig
genesys2cva6soc: export board := genesys2soc
genesys2cva6soc: export boardconfig := genesys2cva6soc
genesys2cva6soc: export SYSTEMCLOCK := 60000000
genesys2cva6soc genesys2cva6spsoc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6
genesys2cva6soc: export MEM_WIDTH  :=  64
genesys2cva6soc: FPGA_GENESYS2SOC

genesys2cva6rv32w64soc: export board := genesys2rv32w64soc
genesys2cva6rv32w64soc: export boardconfig := genesys2cva6rv32w64soc
genesys2cva6rv32w64soc: export SYSTEMCLOCK := 75000000
genesys2cva6rv32w64soc genesys2cva6sprv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6rv32
genesys2cva6rv32w64soc: export MEM_WIDTH  :=  64
genesys2cva6rv32w64soc: FPGA_GENESYS2RV32SOC

# CVA6S+
genesys2cva6spsoc: export board := genesys2soc
genesys2cva6spsoc: export boardconfig := genesys2cva6spsoc
genesys2cva6spsoc: export SYSTEMCLOCK := 60000000
genesys2cva6spsoc: export MEM_WIDTH  :=  64
genesys2cva6spsoc: FPGA_GENESYS2SOC

# CVA6S+ RV32
genesys2cva6sprv32w64soc: export board := genesys2rv32w64soc
genesys2cva6sprv32w64soc: export boardconfig := genesys2cva6sprv32w64soc
genesys2cva6sprv32w64soc: export SYSTEMCLOCK := 75000000
genesys2cva6sprv32w64soc: export MEM_WIDTH  :=  64
genesys2cva6sprv32w64soc: FPGA_GENESYS2RV32SOC

# VEX: use genesys2 setup but genesys2vex boardconfig
genesys2vexsoc: export board := genesys2rv32w64soc
genesys2vexsoc: export boardconfig := genesys2vexsoc
genesys2vexsoc: export SYSTEMCLOCK := 110000000
genesys2vexsoc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2vex
genesys2vexsoc: export MEM_WIDTH  :=  64
genesys2vexsoc: FPGA_GENESYS2RV32SOC

# VEXII
genesys2vexiirv32soc: export board := genesys2rv32w64soc
genesys2vexiirv32soc: export boardconfig := genesys2vexiirv32soc
genesys2vexiirv32soc: export SYSTEMCLOCK := 120000000
genesys2vexiirv32soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2vex
genesys2vexiirv32soc: export MEM_WIDTH := 64
genesys2vexiirv32soc: FPGA_GENESYS2RV32SOC

genesys2vexiisoc: export board := genesys2soc
genesys2vexiisoc: export boardconfig := genesys2vexiisoc
genesys2vexiisoc: export SYSTEMCLOCK := 90000000
genesys2vexiisoc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2vexii
genesys2vexiisoc: export MEM_WIDTH := 64
genesys2vexiisoc: FPGA_GENESYS2SOC

# NaxRiscv uses the existing Genesys 2 board and DDR flow.
genesys2naxsoc: export board := genesys2soc
genesys2naxsoc: export boardconfig := genesys2naxsoc
genesys2naxsoc: export SYSTEMCLOCK := 120000000
genesys2naxsoc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2nax
genesys2naxsoc: export MEM_WIDTH := 64
genesys2naxsoc: FPGA_GENESYS2SOC

genesys2naxrv32soc: export board := genesys2rv32w64soc
genesys2naxrv32soc: export boardconfig := genesys2naxrv32soc
genesys2naxrv32soc: export SYSTEMCLOCK := 120000000
genesys2naxrv32soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2naxrv32
genesys2naxrv32soc: export MEM_WIDTH := 64
genesys2naxrv32soc: FPGA_GENESYS2RV32SOC

# Multicore CVA6 uses the existing Genesys 2 W64 build flows.

# genesys2cva6dcsoc: export PHYSOPT := 1
genesys2cva6dcsoc: CVA6_SOURCE := ../../addins/pulp/cva6-coherent
genesys2cva6dcsoc: export board := genesys2soc
genesys2cva6dcsoc: export boardconfig := genesys2cva6dcsoc
genesys2cva6dcsoc: export SYSTEMCLOCK := 60000000
genesys2cva6dcsoc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6dc
genesys2cva6dcsoc: export MEM_WIDTH := 64
genesys2cva6dcsoc: export litedramconfig := genesys2soc
genesys2cva6dcsoc: export MARCH := -march=rv64imfdc_zicsr_zifencei
genesys2cva6dcsoc: FPGA_GENESYS2SOC

# genesys2cva6spdcsoc: export PHYSOPT := 1
genesys2cva6spdcsoc: CVA6_SOURCE := ../../addins/pulp/cva6-coherent
genesys2cva6spdcsoc: export board := genesys2soc
genesys2cva6spdcsoc: export boardconfig := genesys2cva6spdcsoc
genesys2cva6spdcsoc: export SYSTEMCLOCK := 60000000
genesys2cva6spdcsoc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6dc
genesys2cva6spdcsoc: export MEM_WIDTH := 64
genesys2cva6spdcsoc: export litedramconfig := genesys2soc
genesys2cva6spdcsoc: export MARCH := -march=rv64imfdc_zicsr_zifencei
genesys2cva6spdcsoc: FPGA_GENESYS2SOC

# genesys2cva6dcrv32w64soc: export PHYSOPT := 1
genesys2cva6dcrv32w64soc: CVA6_SOURCE := ../../addins/pulp/cva6-coherent
genesys2cva6dcrv32w64soc: export board := genesys2rv32w64soc
genesys2cva6dcrv32w64soc: export boardconfig := genesys2cva6dcrv32w64soc
genesys2cva6dcrv32w64soc: export SYSTEMCLOCK := 75000000
genesys2cva6dcrv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6dcrv32
genesys2cva6dcrv32w64soc: export MEM_WIDTH := 64
genesys2cva6dcrv32w64soc: export litedramconfig := genesys2soc
genesys2cva6dcrv32w64soc: export MARCH := -march=rv32imac_zicsr_zifencei
genesys2cva6dcrv32w64soc: FPGA_GENESYS2RV32SOC

# genesys2cva6spdcrv32w64soc: export PHYSOPT := 1
genesys2cva6spdcrv32w64soc: CVA6_SOURCE := ../../addins/pulp/cva6-coherent
genesys2cva6spdcrv32w64soc: export board := genesys2rv32w64soc
genesys2cva6spdcrv32w64soc: export boardconfig := genesys2cva6spdcrv32w64soc
genesys2cva6spdcrv32w64soc: export SYSTEMCLOCK := 75000000
genesys2cva6spdcrv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6dcrv32
genesys2cva6spdcrv32w64soc: export MEM_WIDTH := 64
genesys2cva6spdcrv32w64soc: export litedramconfig := genesys2soc
genesys2cva6spdcrv32w64soc: export MARCH := -march=rv32imac_zicsr_zifencei
genesys2cva6spdcrv32w64soc: FPGA_GENESYS2RV32SOC

# genesys2cva6spqcrv32w64soc: export PHYSOPT := 1
genesys2cva6spqcrv32w64soc: CVA6_SOURCE := ../../addins/pulp/cva6-coherent
genesys2cva6spqcrv32w64soc: export board := genesys2rv32w64soc
genesys2cva6spqcrv32w64soc: export boardconfig := genesys2cva6spqcrv32w64soc
genesys2cva6spqcrv32w64soc: export SYSTEMCLOCK := 75000000
genesys2cva6spqcrv32w64soc: export SPL_DEVICE_TREE := cvwsoc-spl-genesys2cva6qc
genesys2cva6spqcrv32w64soc: export MEM_WIDTH := 64
genesys2cva6spqcrv32w64soc: export litedramconfig := genesys2soc
genesys2cva6spqcrv32w64soc: export MARCH := -march=rv32imac_zicsr_zifencei
genesys2cva6spqcrv32w64soc: FPGA_GENESYS2RV32SOC

# Reuse parent board/clock recipes with a distinct LLC configuration.
LLC_SOC_TARGETS := genesys2llccva6soc genesys2llccva6rv32w64soc genesys2llccva6spsoc \
    genesys2llcsoc genesys2llcrv32w64soc genesys2llcvexsoc
.PHONY: $(LLC_SOC_TARGETS)
$(LLC_SOC_TARGETS):
	$(MAKE) $(subst llc,,$@) boardconfig=$@

CONFIG_VH = ../../config/deriv/fpga$(boardconfig)/config.vh

# variables computed from config
EXT_MEM_BASE = $(shell grep 'EXT_MEM_BASE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/0x\1/g')
EXT_MEM_RANGE = $(shell grep 'EXT_MEM_RANGE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/\1/g' | sed 's/\(.*\)/base=16;\1+1/g' | bc | sed 's/\(.*\)/0x\1/g')
_LITEDRAM_SUPPORTED = $(shell grep 'LITEDRAM_SUPPORTED' $(CONFIG_VH) | sed -n 's/.*=[[:space:]]*\([[:alnum:]_]*\);/\1/p')
_SDHCI_SUPPORTED = $(shell grep 'AXI_SDHCI_SUPPORTED' $(CONFIG_VH) | sed -n 's/.*=[[:space:]]*\([[:alnum:]_]*\);/\1/p')
LITEDRAM_BASE = $(shell grep 'LITEDRAM_BASE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/0x\1/g')
SDHCI_BASE = $(shell grep 'AXI_SDHCI_BASE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/0x\1/g')
BOOTROM_BASE = $(shell grep 'BOOTROM_BASE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/0x\1/g')
UNCORE_RAM_BASE = $(shell grep 'UNCORE_RAM_BASE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/0x\1/g')
UNCORE_RAM_RANGE = $(shell grep 'UNCORE_RAM_RANGE' $(CONFIG_VH) | sed 's/.*=.*h\([[:alnum:]]*\);/\1/g' | sed 's/\(.*\)/base=16;\1+1/g' | bc | sed 's/\(.*\)/0x\1/g')
_UBERDDR3_SUPPORTED = $(shell grep 'UBERDDR3_SUPPORTED' $(CONFIG_VH) | sed -n 's/.*=[[:space:]]*\([[:alnum:]_]*\);/\1/p')

SOC_CONFIG_TARGETS := genesys2cva6spqcrv32w64soc \
	genesys2cva6dcsoc genesys2cva6spdcsoc genesys2cva6dcrv32w64soc genesys2cva6spdcrv32w64soc genesys2soc genesys2cva6soc genesys2cva6spsoc genesys2cva6sprv32w64soc genesys2cva6rv32w64soc \
	genesys2rv32soc genesys2rv32minsoc genesys2rv32w64soc genesys2vexsoc genesys2vexiirv32soc genesys2vexiisoc genesys2naxsoc genesys2naxrv32soc \
	nexysa7soc nexysa7rv32w64soc nexysa7cva6rv32w64soc nexysa7cva6sprv32w64soc nexysa7vexsoc nexysa7vexiirv32soc nexysa7vexiisoc nexysa7naxrv32soc nexysa7naxsoc
$(SOC_CONFIG_TARGETS): export LITEDRAM_SUPPORTED = $(_LITEDRAM_SUPPORTED)
$(SOC_CONFIG_TARGETS): export SDHCI_SUPPORTED = $(_SDHCI_SUPPORTED)
$(SOC_CONFIG_TARGETS): export UBERDDR3_SUPPORTED = $(_UBERDDR3_SUPPORTED)


.PHONY: FPGA_Arty FPGA_VCU
FPGA_Arty: PreProcessFiles IP_Arty zsbl
	vivado -mode tcl -source wally.tcl 2>&1 | tee wally.log
FPGA_VCU: PreProcessFiles IP_VCU zsbl
	vivado -mode tcl -source wally.tcl 2>&1 | tee wally.log

FPGA_GENESYS2: PreProcessFiles IP_GENESYS2 zsbl
	vivado -mode tcl -source wally.tcl 2>&1 | tee wally.log

FPGA_NEXYSA7: PreProcessFiles IP_NEXYSA7 zsbl
	vivado -mode tcl -source wally.tcl 2>&1 | tee wally.log

VIVADO_COLOR := awk '\
  /^ERROR:/            {print "\033[31;1m" $$0 "\033[0m"; next} \
  /^CRITICAL WARNING:/ {print "\033[31m"   $$0 "\033[0m"; next} \
  /^WARNING:/          {print "\033[33m"   $$0 "\033[0m"; next} \
  /^INFO:/             {print "\033[32m"   $$0 "\033[0m"; next} \
  {print $$0} \
'
define VIVADO_TCL
script -q -c "vivado -mode tcl -source $(1)" /dev/null 2>&1 | tee $(2) | $(VIVADO_COLOR)
endef

SPL_DIR = $(abspath build/$(boardconfig)/spl-$(SPL_PROFILE))
include ../spl/build.mk

.PHONY: fpga-spl-rom
fpga-spl-rom: cvwsoc-spl
	cp "$(SPL_DIR)/boot.mem" "$(SPL_DIR)/data.mem" ../src/

# Build the selected ROM only after the hardware configuration is derived.
.PHONY: fpga-bootrom
fpga-bootrom: PreProcessFilesSoC
	@if grep -qE 'BOOTROM_CVWSOC[[:space:]]*=[[:space:]]*1;' "$(CONFIG_VH)"; then \
	  $(MAKE) fpga-spl-rom boardconfig="$(boardconfig)" litedramconfig="$(litedramconfig)"; \
	else \
	  if test -n "$(ZSBL_LITEDRAM)"; then \
	    $(MAKE) $(ZSBL_LITEDRAM) boardconfig="$(boardconfig)" litedramconfig="$(litedramconfig)" || exit $$?; \
	  fi; \
	  $(MAKE) $(ZSBL_BOOTROM) boardconfig="$(boardconfig)" litedramconfig="$(litedramconfig)"; \
	fi

FPGA_NEXYSA7SOC: ZSBL_LITEDRAM = liblitedram
FPGA_NEXYSA7SOC: ZSBL_BOOTROM = zsblsoc
FPGA_NEXYSA7SOC: PreProcessFilesSoC IP_NEXYSA7SOC fpga-bootrom
	@$(call VIVADO_TCL,wally.tcl,wally.log)

FPGA_NEXYSA7RV32W64SOC: ZSBL_LITEDRAM = liblitedram32
FPGA_NEXYSA7RV32W64SOC: ZSBL_BOOTROM = zsbl32soc
FPGA_NEXYSA7RV32W64SOC: PreProcessFilesSoC IP_NEXYSA7RV32W64SOC fpga-bootrom
	@$(call VIVADO_TCL,wally.tcl,wally.log)

FPGA_GENESYS2SOC: ZSBL_LITEDRAM = liblitedram
FPGA_GENESYS2SOC: ZSBL_BOOTROM = zsblsoc
FPGA_GENESYS2SOC: PreProcessFilesSoC IP_GENESYS2SOC fpga-bootrom
	@$(call VIVADO_TCL,wally.tcl,wally.log)

FPGA_GENESYS2SOCXLNX: ZSBL_BOOTROM = zsbl
FPGA_GENESYS2SOCXLNX: PreProcessFilesSoC IP_GENESYS2SOCXLNX fpga-bootrom
	@$(call VIVADO_TCL,wally.tcl,wally.log)

FPGA_GENESYS2RV32SOC: ZSBL_LITEDRAM = liblitedram32
FPGA_GENESYS2RV32SOC: ZSBL_BOOTROM = zsbl32soc
FPGA_GENESYS2RV32SOC: PreProcessFilesSoC IP_GENESYS2RV32SOC fpga-bootrom
	@$(call VIVADO_TCL,wally.tcl,wally.log)

# Generate IP Blocks
.PHONY: IP_Arty IP_VCU
IP_VCU: $(dst)/sysrst.log \
	MEM_VCU \
	$(dst)/clkconverter.log \
	$(dst)/ahbaxibridge.log
IP_Arty: $(dst)/sysrst.log \
	MEM_Arty \
	$(dst)/mmcm.log \
	$(dst)/clkconverter.log \
	$(dst)/ahbaxibridge.log

IP_GENESYS2: $(dst)/sysrst.log \
	MEM_GENESYS2 \
	$(dst)/mmcm-genesys2.log \
	$(dst)/clkconverter.log \
	$(dst)/ahbaxibridge.log

IP_NEXYSA7: $(dst)/sysrst.log \
	MEM_NEXYSA7 \
	$(dst)/mmcm-nexysa7.log \
	$(dst)/clkconverter.log \
	$(dst)/ahbaxibridge.log

# Removed: 	MEM_NEXYSA7
IP_NEXYSA7SOC: $(dst)/sysrst.log \
	$(dst)/mmcm-nexysa7.log

IP_NEXYSA7RV32W64SOC: $(dst)/sysrst.log \
	MEM_NEXYSA7RV32W64SOC \
	$(dst)/mmcm-nexysa7.log

# Removed: MEM_GENESYS2
IP_GENESYS2SOC: $(dst)/sysrst.log \
	$(dst)/mmcm-genesys2soc.log

IP_GENESYS2SOCXLNX: $(dst)/sysrst.log \
	MEM_GENESYS2SOCXLNX \
	$(dst)/mmcm-genesys2soc.log \
	$(dst)/ahbaxibridge.log \
	$(dst)/axicdma.log \
	$(dst)/axicrossbar.log  \
	$(dst)/clkconverter.log

IP_GENESYS2RV32SOC: $(dst)/sysrst.log \
	$(dst)/mmcm-genesys2soc.log

# Generate Memory IP Blocks
.PHONY: MEM_VCU MEM_Arty
MEM_VCU:
	$(MAKE) $(dst)/ddr4-$(board).log
MEM_Arty:
	$(MAKE) $(dst)/ddr3-$(board).log

MEM_GENESYS2:
	$(MAKE) $(dst)/ddr3-$(board).log

MEM_GENESYS2SOCXLNX:
	$(MAKE) $(dst)/ddr3-genesys2soc.log

# MEM_GENESYS2RV32SOC: No MIG IP for RV32
# MEM_GENESYS2RV32SOC:
# 	$(MAKE) $(dst)/ddr3-genesys2soc.log

MEM_NEXYSA7:
	$(MAKE) $(dst)/ddr2-$(board).log

MEM_NEXYSA7RV32W64SOC:
	$(MAKE) $(dst)/ddr2-nexysa7soc.log

# Copy files and make necessary modifications
.PHONY: PreProcessFiles
PreProcessFiles:
	$(MAKE) -C ../../sim deriv
	rm -rf ../src/CopiedFiles_do_not_add_to_repo/
	cp -r ../../src/ ../src/CopiedFiles_do_not_add_to_repo/
	cp -r ../../addins/verilog-ethernet/*/*.sv ../src/CopiedFiles_do_not_add_to_repo/rvvi
	cp -r ../../addins/verilog-ethernet/*/*/*/*.sv ../src/CopiedFiles_do_not_add_to_repo/rvvi
	mkdir ../src/CopiedFiles_do_not_add_to_repo/config/
	cp ../../config/deriv/fpga$(board)/config.vh ../src/CopiedFiles_do_not_add_to_repo/config/
	./insert_debug_comment.sh
	# This line allows the Bootloader to be loaded in a Block RAM on the FPGA
	sed -i "s/bit \[DATA_WIDTH-1:0\].*ROM.*/(\* rom_style=\"block\" \*) &/g" ../src/CopiedFiles_do_not_add_to_repo/generic/mem/rom1p1r.sv
	sed -i 's/$$WALLY/\.\.\/\.\.\//g' ../src/CopiedFiles_do_not_add_to_repo/generic/mem/rom1p1r.sv
	sed -i 's/$$WALLY/\.\.\/\.\.\//g' ../src/CopiedFiles_do_not_add_to_repo/generic/mem/ram1p1rwbe.sv


PULP_DIR := ../src/CopiedFiles_do_not_add_to_repo/pulp
PULP_LZC := $(PULP_DIR)/common_cells/src/lzc.sv
PULP_LFSR := $(PULP_DIR)/common_cells/src/lfsr.sv
CVA6_DECODER := $(PULP_DIR)/cva6/core/decoder.sv
CVA6_ALU := $(PULP_DIR)/cva6/core/alu.sv
CVA6_BTB := $(PULP_DIR)/cva6/core/frontend/btb.sv
CVA6_CONTROLLER := $(PULP_DIR)/cva6/core/controller.sv
CVA6_AXI_ADAPTER := $(PULP_DIR)/cva6/core/cache_subsystem/axi_adapter.sv

CVA6_DIR := $(PULP_DIR)/cva6
CVA6_SOURCE ?= ../../addins/pulp/cva6
# Direct preparation (native simulation) selects the same dependency as FPGA targets.
ifneq ($(filter genesys2cva6dc% genesys2cva6spdc% genesys2cva6spqc%,$(boardconfig)),)
CVA6_SOURCE := ../../addins/pulp/cva6-coherent
endif
.PHONY: PreProcessFilesSoC
PreProcessFilesSoC: PreProcessFiles
	cp $(CONFIG_VH) ../src/CopiedFiles_do_not_add_to_repo/config/config.vh
	# Copy Wishbone stuff
	# ahb3lite_wb_bridge
	mkdir ../src/CopiedFiles_do_not_add_to_repo/ahb3lite_wb_bridge
	cp -r ../../addins/ahb3lite_wb_bridge/*.v ../src/CopiedFiles_do_not_add_to_repo/ahb3lite_wb_bridge/
	# missing Opencores UART stuff here
	mkdir -p ../src/CopiedFiles_do_not_add_to_repo/oc_uart_16550/
	cp -r ../../addins/oc_uart_16550/rtl/verilog/*.v ../src/CopiedFiles_do_not_add_to_repo/oc_uart_16550/
	# Copy verilog-axi stuff
	cp -r ../../addins/verilog-axi  ../src/CopiedFiles_do_not_add_to_repo/
	# Copy Pulp project stuff
	mkdir -p ../src/CopiedFiles_do_not_add_to_repo/pulp
	cp -r $(filter-out ../../addins/pulp/cva6 ../../addins/pulp/cva6-coherent,$(wildcard ../../addins/pulp/*)) $(PULP_DIR)/
	cp -r $(CVA6_SOURCE)/. $(CVA6_DIR)/
	# Copy cvwsoc stuff
	# Firmware and CPU-specific integration RTL are loaded separately.
	mkdir -p ../src/CopiedFiles_do_not_add_to_repo/cvwsoc
	cp -r $(filter-out ../../addins/cvwsoc/u-boot ../../addins/cvwsoc/multicore,$(wildcard ../../addins/cvwsoc/*)) ../src/CopiedFiles_do_not_add_to_repo/cvwsoc/
	# Copy the AXI-Stream audio datapath RTL
	mkdir -p ../src/CopiedFiles_do_not_add_to_repo/verilog-axis/rtl
	cp ../../addins/verilog-axis/rtl/axis_adapter.v \
	   ../../addins/verilog-axis/rtl/axis_fifo.v \
	   ../../addins/verilog-axis/rtl/axis_async_fifo.v \
	   ../../addins/verilog-axis/rtl/axis_async_fifo_adapter.v \
	   ../src/CopiedFiles_do_not_add_to_repo/verilog-axis/rtl/
	mkdir -p ../src/CopiedFiles_do_not_add_to_repo/digilent-i2s2
	cp ../../addins/digilent-i2s2/shared/src/hdl/axis_i2s2.v \
	   ../src/CopiedFiles_do_not_add_to_repo/digilent-i2s2/
	# Apply patches
	# modify PULP files to prevent name collision with Wally 'lzc'
	# rename the module itself (only in the defining file)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)lzc([[:space:]]*#)/\1lzc_pulp\2/' $(PULP_LZC)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)lzc([[:space:]]*\()/\1lzc_pulp\2/' $(PULP_LZC)
	sed -i -E 's/(endmodule[[:space:]]*:[[:space:]]*)lzc\b/\1lzc_pulp/' $(PULP_LZC)
	# rename instantiations that look like: lzc #( ... )
	find $(PULP_DIR) -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<lzc\>([[:space:]]*#[[:space:]]*\()/lzc_pulp\1/g'
	# CVA6/common_cells and the Ethernet RTL both define an lfsr module.
	# Keep the CVA6 version distinct because CVA6 uses the LfsrWidth interface.
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)lfsr([[:space:]]*#)/\1lfsr_cva6\2/' $(PULP_LFSR)
	find $(CVA6_DIR) -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<lfsr\>([[:space:]]*#[[:space:]]*\()/lfsr_cva6\1/g'
	# patch AXI
	patch -d "$(PULP_DIR)/axi" -p1 -N --forward < "$(PULP_DIR)/0001-axi-burst-splitter-max-burst-beats.patch"
	patch -d "$(PULP_DIR)/axi" -p1 -N --forward < "$(PULP_DIR)/0002-axi-burst-splitter-cut-path-param.patch"
	# patch AXI VGA
	patchdir="$(PULP_DIR)/axi-vga"; \
	find "$(PULP_DIR)" -type f -name "*vga*.patch" -print0 | sort -z | \
	  xargs -0 -r -I{} sh -c 'echo "Applying {} -> '"$$patchdir"'"; patch -d "'"$$patchdir"'" -p1 -N --forward < "{}"'
	# patch AXI LLC (disabled for now: bypass not really needed)
	#patchdir="$(PULP_DIR)/axi_llc"; \
	#find "$(PULP_DIR)" -type f -name "*llc*.patch" -print0 | sort -z | \
	#  xargs -0 -r -I{} sh -c 'echo "Applying {} -> '"$$patchdir"'"; patch -d "'"$$patchdir"'" -p1 -N --forward < "{}"'
	# patch USB OHCI
	patchdir="../src/CopiedFiles_do_not_add_to_repo"; \
	find ../../addins/cvwsoc/usb -type f -name "*.patch" -print0 | sort -z | \
	  xargs -0 -r -I{} sh -c 'echo "Applying {} -> '"$$patchdir"'"; patch -d "'"$$patchdir"'" -p1 -N --forward < "{}"'
	# copy AHB-AXI4 bridge from VeeR EL2
	#mkdir -p ../src/CopiedFiles_do_not_add_to_repo/ahb_to_axi4/
	#cp ../../addins/veer-el2/design/lib/ahb_to_axi4.sv ../src/CopiedFiles_do_not_add_to_repo/ahb_to_axi4/
	#cp ../../addins/veer-el2/design/lib/beh_lib.sv ../src/CopiedFiles_do_not_add_to_repo/ahb_to_axi4/
	# copy AHB-Lite-to-AXI4 bridge (only what's needed)
	mkdir -p ../src/CopiedFiles_do_not_add_to_repo/ahb-to-axi/rtl
	cp -r ../../addins/ahb-to-axi/rtl/* ../src/CopiedFiles_do_not_add_to_repo/ahb-to-axi/rtl
	# copy Wb2axi
	cp -r ../../addins/wb2axip ../src/CopiedFiles_do_not_add_to_repo/
	# copy uberddr3
	cp -r ../../addins/uberddr3 ../src/CopiedFiles_do_not_add_to_repo/
	# UberDDR3 patch: correct read-address advancement in the copied dependency only; fail on rejects.
	patch --batch --fuzz=0 -d ../src/CopiedFiles_do_not_add_to_repo/uberddr3 -p1 --forward < ../../addins/cvwsoc/patches/0001-uberddr3-read-address-acceptance.patch
	# copy sdhci
	cp -r ../../addins/sdhci ../src/CopiedFiles_do_not_add_to_repo/
	patch -d ../src/CopiedFiles_do_not_add_to_repo/sdhci -p1 -N --forward < ../../addins/cvwsoc/sdhci/zsbl_cheshire_stub.patch

	# LITTLE_ENDIAN for UART core
	grep -q 'define LITLE_ENDIAN' ../src/CopiedFiles_do_not_add_to_repo/oc_uart_16550/uart_defines.v || sed -i '1i`define LITLE_ENDIAN' ../src/CopiedFiles_do_not_add_to_repo/oc_uart_16550/uart_defines.v

	# modify PULP files to prevent name collision with Wally 'decoder', 'alu', 'btb', and 'controller'
	# rename the module itself (only in the defining file)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)decoder([[:space:]]*#)/\1decoder_cva6\2/' $(CVA6_DECODER)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)decoder([[:space:]]*\()/\1decoder_cva6\2/' $(CVA6_DECODER)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)decoder\b/\1decoder_cva6/' $(CVA6_DECODER)
	sed -i -E 's/(endmodule[[:space:]]*:[[:space:]]*)decoder\b/\1decoder_cva6/' $(CVA6_DECODER)
	# rename instantiations that look like: decoder #( ... )
	find $(CVA6_DIR) -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<decoder\>([[:space:]]*#[[:space:]]*\()/decoder_cva6\1/g'

	sed -i -E 's/^([[:space:]]*module[[:space:]]+)alu([[:space:]]*#)/\1alu_cva6\2/' $(CVA6_ALU)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)alu([[:space:]]*\()/\1alu_cva6\2/' $(CVA6_ALU)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)alu\b/\1alu_cva6/' $(CVA6_ALU)
	sed -i -E 's/(endmodule[[:space:]]*:[[:space:]]*)alu\b/\1alu_cva6/' $(CVA6_ALU)
	# rename instantiations that look like: alu... #( ... )
	find $(CVA6_DIR) -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<alu\>([[:space:]]*#[[:space:]]*\()/alu_cva6\1/g'

	sed -i -E 's/^([[:space:]]*module[[:space:]]+)btb([[:space:]]*#)/\1btb_cva6\2/' $(CVA6_BTB)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)btb([[:space:]]*\()/\1btb_cva6\2/' $(CVA6_BTB)
	sed -i -E 's/(endmodule[[:space:]]*:[[:space:]]*)btb\b/\1btb_cva6/' $(CVA6_BTB)
	# rename instantiations that look like: btb #( ... )
	find $(CVA6_DIR) -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<btb\>([[:space:]]*#[[:space:]]*\()/btb_cva6\1/g'

	sed -i -E 's/^([[:space:]]*module[[:space:]]+)controller([[:space:]]*#)/\1controller_cva6\2/' $(CVA6_CONTROLLER)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)controller([[:space:]]*\()/\1controller_cva6\2/' $(CVA6_CONTROLLER)
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)controller\b/\1controller_cva6/' $(CVA6_CONTROLLER)
	# rename instantiations that look like: controller #( ... )
	find $(CVA6_DIR) -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<controller\>([[:space:]]*#[[:space:]]*\()/controller_cva6\1/g'

	# CVA6 and verilog-axi both define axi_adapter with different interfaces.
	sed -i -E 's/^([[:space:]]*module[[:space:]]+)axi_adapter([[:space:]]*#)/\1axi_adapter_cva6\2/' $(CVA6_AXI_ADAPTER)
	find $(CVA6_DIR)/core -type f \( -name "*.sv" -o -name "*.svh" -o -name "*.v" \) -print0 | \
	  xargs -0 sed -i -E 's/\<axi_adapter\>([[:space:]]*#[[:space:]]*\()/axi_adapter_cva6\1/g'


# build the Zero stage boot loader (ZSBL)
.PHONY: zsbl
zsbl:
	$(MAKE) -C ../zsbl clean
	$(MAKE) -C ../zsbl \
		SYSTEMCLOCK=$(SYSTEMCLOCK) EXT_MEM_BASE=$(EXT_MEM_BASE) EXT_MEM_RANGE=$(EXT_MEM_RANGE) \
		BOOTROM_BASE=$(BOOTROM_BASE) UNCORE_RAM_BASE=$(UNCORE_RAM_BASE)

export LIBLITEDRAM_SRC_DIR =  $(PWD)/../../addins/litex/litex/soc/software/liblitedram
LITEDRAM_INC_DIRS = "$(PWD)/../../addins/cvwsoc/litedram/$(litedramconfig)/include \
					$(PWD)/../../addins/cvwsoc/litedram/$(litedramconfig)          \
					$(PWD)/../../addins/cvwsoc/litedram                   \
					$(LIBLITEDRAM_DIRECTORY)/../include                   \
					$(LIBLITEDRAM_DIRECTORY)/.. $(LIBLITEDRAM_SRC_DIR)"
LIBS = "-L$(PWD)/../../addins/cvwsoc/litedram -llitedram"
SDHCI_SRC_DIR = ../src/CopiedFiles_do_not_add_to_repo/sdhci/sw
# build the Zero stage boot loader (ZSBL)
.PHONY: zsblsoc zsbl32soc liblitedram liblitedram32
zsblsoc:
	$(MAKE) -C ../zsbl clean
	$(MAKE) -C ../zsbl \
		SYSTEMCLOCK=$(BUSCLOCK) EXT_MEM_BASE=$(EXT_MEM_BASE) EXT_MEM_RANGE=$(EXT_MEM_RANGE) \
		LITEDRAM_SUPPORTED=$(LITEDRAM_SUPPORTED) LITEDRAM_BASE=$(LITEDRAM_BASE)            \
		SDHCI_SUPPORTED=$(SDHCI_SUPPORTED) SDHCI_BASE=$(SDHCI_BASE)                       \
		SDHCI_SRC_DIR=$(SDHCI_SRC_DIR)                                                    \
		BOOTROM_BASE=$(BOOTROM_BASE) UNCORE_RAM_BASE=$(UNCORE_RAM_BASE) UNCORE_RAM_RANGE=$(UNCORE_RAM_RANGE) \
		CC=$(ZSBL32SOC_CC) AS=$(ZSBL32SOC_AS) AR=$(ZSBL32SOC_AR) OBJDUMP=$(ZSBL32SOC_OBJDUMP) \
		LIBS=$(LIBS) INC_DIRS=$(LITEDRAM_INC_DIRS)

CROSS_COMPILE     ?= riscv64-unknown-elf-
ZSBL32SOC_CC      ?= $(CROSS_COMPILE)gcc
ZSBL32SOC_AS      ?= $(CROSS_COMPILE)as
ZSBL32SOC_AR      ?= $(CROSS_COMPILE)ar
ZSBL32SOC_OBJDUMP ?= $(CROSS_COMPILE)objdump
ZSBL32SOC_MARCH   ?= -march=rv32imac_zicsr_zifencei
ZSBL32SOC_MABI    ?= -mabi=ilp32
ZSBL32SOC_LIBDIR  ?= $(RISCV)/riscv64-unknown-elf/lib/rv32imac/ilp32
ZSBL32SOC_SYSROOT ?= $(RISCV)/riscv64-unknown-elf
ZSBL32SOC_MEM_WIDTH ?= $(MEM_WIDTH)
# 32-bit CPU build
zsbl32soc:
	$(MAKE) -C ../zsbl clean
	sed 's/elf64-littleriscv/elf32-littleriscv/g' ../zsbl/linker1000.x > ../zsbl/linker1000_32.x
	$(MAKE) -C ../zsbl                                                                 \
		SYSTEMCLOCK=$(BUSCLOCK) EXT_MEM_BASE=$(EXT_MEM_BASE) EXT_MEM_RANGE=$(EXT_MEM_RANGE) \
		LITEDRAM_SUPPORTED=$(LITEDRAM_SUPPORTED) LITEDRAM_BASE=$(LITEDRAM_BASE)          \
		SDHCI_SUPPORTED=$(SDHCI_SUPPORTED) SDHCI_BASE=$(SDHCI_BASE)                     \
		SDHCI_SRC_DIR=$(SDHCI_SRC_DIR)                                                  \
		BOOTROM_BASE=$(BOOTROM_BASE) UNCORE_RAM_BASE=$(UNCORE_RAM_BASE) UNCORE_RAM_RANGE=$(UNCORE_RAM_RANGE) \
		LIBS=$(LIBS) INC_DIRS=$(LITEDRAM_INC_DIRS)                                       \
		CC=$(ZSBL32SOC_CC) AS=$(ZSBL32SOC_AS) AR=$(ZSBL32SOC_AR) OBJDUMP=$(ZSBL32SOC_OBJDUMP) \
		MARCH=$(ZSBL32SOC_MARCH) MABI=$(ZSBL32SOC_MABI) MEM_WIDTH=$(ZSBL32SOC_MEM_WIDTH) \
		LINKER=linker1000_32.x                                                           \
		LINK_FLAGS="$(ZSBL32SOC_MARCH) $(ZSBL32SOC_MABI) -nostartfiles -L $(ZSBL32SOC_LIBDIR) -L $(ZSBL32SOC_SYSROOT)/lib"

LIBLITEDRAM_DIRECTORY = $(LIBLITEDRAM_SRC_DIR)
liblitedram:
	$(MAKE) -C ../../addins/cvwsoc/litedram -f liblitedram.mk clean
	$(MAKE) -C ../../addins/cvwsoc/litedram -f liblitedram.mk EXT_MEM_BASE=$(EXT_MEM_BASE) LITEDRAM_BASE=$(LITEDRAM_BASE) \
		LIBLITEDRAM_DIRECTORY=$(LIBLITEDRAM_DIRECTORY) LITEDRAM_CONFIG=$(litedramconfig) AS=$(ZSBL32SOC_AS) AR=$(ZSBL32SOC_AR) CC=$(ZSBL32SOC_CC)


liblitedram32:
	$(MAKE) -C ../../addins/cvwsoc/litedram -f liblitedram.mk clean
	$(MAKE) -C ../../addins/cvwsoc/litedram -f liblitedram.mk EXT_MEM_BASE=$(EXT_MEM_BASE) LITEDRAM_BASE=$(LITEDRAM_BASE) \
		LIBLITEDRAM_DIRECTORY=$(LIBLITEDRAM_DIRECTORY) LITEDRAM_CONFIG=$(litedramconfig) \
		MARCH=$(ZSBL32SOC_MARCH) MABI=$(ZSBL32SOC_MABI) AS=$(ZSBL32SOC_AS) AR=$(ZSBL32SOC_AR) CC=$(ZSBL32SOC_CC)

# Generate Individual IP Blocks
$(dst)/%.log: %.tcl
	mkdir -p IP
	cd IP;\
	vivado -mode batch -source ../$*.tcl | tee $*.log

# Clean
.PHONY: cleanIP cleanLogs cleanFPGA cleanAll
cleanIP:
	rm -rf IP
cleanLogs:
	rm -rf  *.jou *.log
cleanFPGA:
	rm -rf WallyFPGA.* reports sim .Xil
cleanAll: cleanIP cleanLogs cleanFPGA

# Aliases
.PHONY: arty artya7 VCU118 VCU108 nexys nexysa7
arty artya7: ArtyA7
VCU118: vcu118
VCU108: vcu108

-include ../gatemate/gatemate.mk
