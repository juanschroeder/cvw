# GateMate board flow. Hardware settings come from config/derivlist.txt.
GATEMATE_BUILD ?= $(abspath build/ulx5mgsvexsoc/current)
GATEMATE_BITSTREAM ?= $(GATEMATE_BUILD)/design-experimental-timing-failing.bit
include $(PROJECT_ROOT)/fpga/gatemate/toolchain.mk
GATEMATE_YOSYS ?= $(OSS_CAD_SUITE)/bin/yosys
GATEMATE_GMPACK ?= $(OSS_CAD_SUITE)/bin/gmpack
GATEMATE_VERILATOR ?= $(OSS_CAD_SUITE)/bin/verilator
GATEMATE_YOSYS_DATA ?= $(OSS_CAD_SUITE)/share/yosys
GATEMATE_SEED ?= 2
GATEMATE_PNR_TIMEOUT ?= 600
GATEMATE_JOBS ?= 4
GATEMATE_CROSS_COMPILE ?= riscv-none-elf-
GATEMATE_ASSETS := $(PROJECT_ROOT)/fpga/gatemate
GATEMATE_CONFIG := $(PROJECT_ROOT)/config/deriv/fpgaulx5mgsvexsoc/config.vh
GATEMATE_TOP := fpgaTopUlx5mSoC
GATEMATE_RTL := $(addprefix $(PROJECT_ROOT)/,$(shell cat ../gatemate/sources.f))
GATEMATE_IO_MODELS := $(GATEMATE_YOSYS_DATA)/gatemate/cells_sim.v $(GATEMATE_YOSYS_DATA)/gatemate/cells_bb.v
GATEMATE_READ := read_slang --blackboxed-module CC_DFF --blackboxed-module CC_BUFG --blackboxed-module CC_IDDR --blackboxed-module CC_ODDR --blackboxed-module CC_IOBUF --blackboxed-module CC_PLL --blackboxed-module CC_USR_RSTN -F sources.f $(GATEMATE_IO_MODELS)
GATEMATE_TARGETS := ulx5mgsvexsoc gatemate-firmware gatemate-spl-elf gatemate-synth gatemate-pnr gatemate-bitstream gatemate-bitstream-experimental gatemate-sim gatemate-clint-sim
.PHONY: $(GATEMATE_TARGETS) gatemate-clean gatemate-program gatemate-flash gatemate-blink
$(GATEMATE_TARGETS): board = ulx5mgsvexsoc
$(GATEMATE_TARGETS): boardconfig = ulx5mgsvexsoc
$(GATEMATE_TARGETS): CONFIG_VH = $(GATEMATE_CONFIG)
$(GATEMATE_TARGETS): SPL_PROFILE = net
$(GATEMATE_TARGETS): SPL_DEVICE_TREE = cvwsoc-spl-ulx5m
$(GATEMATE_TARGETS): SPL_XLEN = 32
$(GATEMATE_TARGETS): SPL_ISA_FRAGMENT = cvwsoc_spl_rv32ima.config
$(GATEMATE_TARGETS): SPL_DIR = $(GATEMATE_BUILD)
$(GATEMATE_TARGETS): CROSS_COMPILE = $(GATEMATE_CROSS_COMPILE)
$(GATEMATE_TARGETS): litedramconfig = ulx5m
$(GATEMATE_TARGETS): SPL_BOARD_FRAGMENTS = cvwsoc_spl_gatemate.config
$(GATEMATE_TARGETS): export TMPDIR := $(GATEMATE_BUILD)/tmp

ulx5mgsvexsoc: gatemate-bitstream

# GateMate prepares its derived header before firmware/source-list recipes.
.PHONY: gatemate-config
gatemate-config:
	$(MAKE) -C ../../sim deriv

ifneq ($(filter $(GATEMATE_TARGETS),$(MAKECMDGOALS)),)
cvwsoc-spl-elf: gatemate-config
endif

gatemate-spl-elf: cvwsoc-spl-elf
gatemate-firmware: cvwsoc-spl

$(GATEMATE_BUILD)/sources.f: gatemate-config $(GATEMATE_ASSETS)/sources.f $(GATEMATE_RTL)
	@mkdir -p "$(GATEMATE_BUILD)/tmp"
	cp "$(GATEMATE_CONFIG)" "$(GATEMATE_BUILD)/config.vh"
	@{ printf '%s\n' --single-unit --allow-use-before-declare --top $(GATEMATE_TOP) \
	  '-I$(GATEMATE_BUILD)' '-I$(PROJECT_ROOT)/config/shared' \
	  '-I$(PROJECT_ROOT)/addins/pulp/axi_stream/include' '-I$(PROJECT_ROOT)/addins/pulp/axi/include' '-I$(PROJECT_ROOT)/addins/pulp/common_cells/include'; \
	  printf '%s\n' $(GATEMATE_RTL); } > "$@"

# No history selection or seed retries: every invocation performs one bounded run.
gatemate-synth: gatemate-firmware $(GATEMATE_BUILD)/sources.f
	@df -Pk "$(GATEMATE_BUILD)" "$(GATEMATE_BUILD)/tmp" | awk 'NR>1 && $$4<524288 {bad=1} END {if(bad){print "Insufficient disk space: need 512 MiB for synthesis";exit 1}}'
	@rm -f "$(GATEMATE_BUILD)/design.json" "$(GATEMATE_BUILD)/design.bit" "$(GATEMATE_BUILD)/design-experimental-timing-failing.bit"
	@printf '%s\n' '$(GATEMATE_READ)' 'hierarchy -check -top $(GATEMATE_TOP)' \
	  'delete t:$$print' 'opt_clean' 'setattr -set ram_style "logic" a:ram_style=distributed' \
	  'synth_gatemate -top $(GATEMATE_TOP) -luttree -nomx8' \
	  'hierarchy -check -top $(GATEMATE_TOP)' 'check -assert' 'stat' 'write_json design.json' > "$(GATEMATE_BUILD)/synth.ys"
	cd "$(GATEMATE_BUILD)" && "$(GATEMATE_YOSYS)" -q -l synth.log -s synth.ys
	@{ "$(GATEMATE_YOSYS)" -V; "$(GATEMATE_NEXTPNR)" --version; "$(GATEMATE_CROSS_COMPILE)gcc" --version | head -1; } > "$(GATEMATE_BUILD)/tool-versions.txt" 2>&1

gatemate-pnr: gatemate-synth
	@rm -f "$(GATEMATE_BUILD)/design.config" "$(GATEMATE_BUILD)/routed.json" "$(GATEMATE_BUILD)/pnr-report.json"
	@echo "STATIC/router2 seed $(GATEMATE_SEED), SPEED/WORST, limit $(GATEMATE_PNR_TIMEOUT)s; log: $(GATEMATE_BUILD)/pnr.log"
	@cd "$(GATEMATE_BUILD)"; ulimit -c 0; status=0; \
	  timeout --signal=TERM --kill-after=5s $(GATEMATE_PNR_TIMEOUT) "$(GATEMATE_NEXTPNR)" \
	  --device CCGM1A1 --placer static --router router2 --seed $(GATEMATE_SEED) \
	  --json design.json --vopt fpga_mode=3 --vopt time_mode=3 \
	  --vopt ccf=$(GATEMATE_ASSETS)/ulx5m-gs.ccf --sdc $(GATEMATE_ASSETS)/ulx5m-gs.sdc \
	  --freq 20 --detailed-timing-report --report pnr-report.json --write routed.json \
	  --vopt out=design.config --log pnr.log $(GATEMATE_TIMING_ALLOW_FAIL) > pnr-console.log 2>&1 || status=$$?; \
	  if test $$status -ne 0; then tail -30 pnr-console.log; \
	    echo "P&R failed (exit $$status); no bitstream generated. Logs preserved in $(GATEMATE_BUILD)" >&2; exit $$status; fi
	@grep 'Max frequency for clock' "$(GATEMATE_BUILD)/pnr.log" | tail -n 4
	@test -s "$(GATEMATE_BUILD)/design.config" && test -s "$(GATEMATE_BUILD)/pnr-report.json" || { \
	  echo "nextpnr did not produce the routed configuration and timing report" >&2; exit 1; }

gatemate-bitstream: gatemate-pnr
	"$(GATEMATE_GMPACK)" "$(GATEMATE_BUILD)/design.config" "$(GATEMATE_BUILD)/design.bit" --reset > "$(GATEMATE_BUILD)/gmpack.log" 2>&1
	sha256sum "$(GATEMATE_BUILD)/design.bit"

# Explicit investigation only: timing analysis still runs; setup/hold may fail.
override GATEMATE_TIMING_ALLOW_FAIL :=
ifeq ($(filter ulx5mgsvexsoc gatemate-bitstream,$(MAKECMDGOALS)),)
gatemate-bitstream-experimental: override GATEMATE_TIMING_ALLOW_FAIL := --timing-allow-fail
endif
gatemate-bitstream-experimental: gatemate-pnr
	@echo 'EXPERIMENTAL: timing violations are permitted for this explicit target only'
	"$(GATEMATE_GMPACK)" "$(GATEMATE_BUILD)/design.config" "$(GATEMATE_BITSTREAM)" --reset > "$(GATEMATE_BUILD)/gmpack.log" 2>&1
	sha256sum "$(GATEMATE_BITSTREAM)"

gatemate-flash:
	openFPGALoader -c ft232 --freq 1000000 --write-sram -r "$(GATEMATE_BITSTREAM)"

gatemate-program: gatemate-flash

gatemate-clean:
	rm -rf "$(GATEMATE_BUILD)"

gatemate-blink:
	mkdir -p build/gatemate-blink/tmp
	TMPDIR="$(abspath build/gatemate-blink/tmp)" "$(GATEMATE_YOSYS)" -l build/gatemate-blink/synth.log -s ../gatemate/blink.ys > build/gatemate-blink/synth-console.log 2>&1
	timeout --signal=TERM --kill-after=5s $(GATEMATE_PNR_TIMEOUT) "$(GATEMATE_NEXTPNR)" --device CCGM1A1 --placer static --router router2 --seed $(GATEMATE_SEED) \
	  --json build/gatemate-blink/blink.json --vopt fpga_mode=3 --vopt time_mode=3 --vopt ccf=../gatemate/blink.ccf --sdc ../gatemate/blink.sdc --freq 25 \
	  --report build/gatemate-blink/timing.json --vopt out=build/gatemate-blink/blink.config --log build/gatemate-blink/pnr.log > build/gatemate-blink/pnr-console.log 2>&1
	"$(GATEMATE_GMPACK)" build/gatemate-blink/blink.config build/gatemate-blink/blink.bit --reset

# Simulation elaborates the real CPU and existing fabric, not a bus-master model.
gatemate-sim: gatemate-firmware $(GATEMATE_BUILD)/sources.f
	@printf '%s\n' '$(GATEMATE_READ)' 'hierarchy -check -top $(GATEMATE_TOP)' 'flatten' \
	  'delete t:$$print' 'bwmuxmap' 'opt_clean' 'memory_collect' 'check -assert' \
	  'write_verilog -noattr sim-design.v' > "$(GATEMATE_BUILD)/simulation.ys"
	cd "$(GATEMATE_BUILD)" && "$(GATEMATE_YOSYS)" -q -l simulation-elaboration.log -s simulation.ys
	@cd "$(GATEMATE_BUILD)"; status=0; \
	  "$(GATEMATE_VERILATOR)" --binary --timing -Wno-fatal -j $(GATEMATE_JOBS) \
	  --output-split 10000 --output-split-cfuncs 1000 --top-module gatemate_ethernet_tb --Mdir sim-obj \
	  sim-design.v "$(GATEMATE_ASSETS)/tests/gatemate_soc_tb.sv" "$(GATEMATE_ASSETS)/tests/gatemate_ethernet_tb.sv" \
	  "$(GATEMATE_ASSETS)/tests/gatemate_pll_sim.sv" "$(GATEMATE_YOSYS_DATA)/gatemate/cells_sim.v" > simulation-build.log 2>&1 || status=$$?; \
	  if test $$status -eq 0; then timeout 300 sim-obj/Vgatemate_ethernet_tb > simulation.log 2>&1 || status=$$?; fi; \
	  tail -20 simulation.log 2>/dev/null || tail -20 simulation-build.log; \
	  rm -rf sim-obj; exit $$status

gatemate-clint-sim: gatemate-sim
	@sed '/^flatten$$/a expose -input w:cpu.wally_req w:eth_irq\nexpose w:cpu.wally_resp w:cpu.mtip w:cpu.msip w:meip' "$(GATEMATE_BUILD)/simulation.ys" | sed 's/sim-design.v/clint-design.v/' > "$(GATEMATE_BUILD)/clint.ys"
	cd "$(GATEMATE_BUILD)" && "$(GATEMATE_YOSYS)" -q -l clint-elaboration.log -s clint.ys
	@cd "$(GATEMATE_BUILD)"; status=0; \
	  "$(GATEMATE_VERILATOR)" --binary --timing -Wno-fatal -j $(GATEMATE_JOBS) \
	  --output-split 10000 --output-split-cfuncs 1000 --top-module gatemate_clint_tb --Mdir clint-obj \
	  -I"$(PROJECT_ROOT)/addins/pulp/axi/include" "$(PROJECT_ROOT)/addins/pulp/axi/src/axi_pkg.sv" \
	  clint-design.v "$(GATEMATE_ASSETS)/tests/gatemate_clint_tb.sv" \
	  "$(GATEMATE_ASSETS)/tests/gatemate_pll_sim.sv" "$(GATEMATE_YOSYS_DATA)/gatemate/cells_sim.v" > clint-build.log 2>&1 || status=$$?; \
	  if test $$status -eq 0; then timeout 30 clint-obj/Vgatemate_clint_tb > clint-sim.log 2>&1 || status=$$?; fi; \
	  tail -10 clint-sim.log 2>/dev/null || tail -15 clint-build.log; \
	  rm -rf clint-obj; exit $$status

.PHONY: gatemate-check-reset
gatemate-check-reset:
	mkdir -p "$(GATEMATE_BUILD)"
	iverilog -g2012 -s gatemate_reset_tb -o "$(GATEMATE_BUILD)/reset_tb" \
	  "$(PROJECT_ROOT)/addins/cvwsoc/gatemate/fpga_reset_sync.sv" "$(GATEMATE_ASSETS)/tests/gatemate_reset_tb.sv"
	vvp "$(GATEMATE_BUILD)/reset_tb"
