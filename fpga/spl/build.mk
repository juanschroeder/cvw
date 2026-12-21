# Shared SPL firmware build for FPGA and Verilator.
PROJECT_ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/../..)
SPL_SOURCE ?= $(PROJECT_ROOT)/addins/cvwsoc/u-boot
SPL_CONFIG := openhwgroup_cvwsoc_spl_defconfig
SPL_DEVICE_TREE ?= cvwsoc-spl-genesys2
SPL_PROFILE ?= sd
SPL_XLEN = $(shell sed -n "s/.*localparam XLEN = [0-9]*'d\([0-9]*\);.*/\1/p" "$(CONFIG_VH)" 2>/dev/null)
SPL_PROFILE_FRAGMENT_sd := cvwsoc_spl_sd.config
SPL_PROFILE_FRAGMENT_net := cvwsoc_spl_net.config
# Fragment names are relative to the U-Boot board directory.
SPL_ISA_FRAGMENT ?= cvwsoc_spl_rv$(SPL_XLEN).config
SPL_FRAGMENTS = $(SPL_PROFILE_FRAGMENT_$(SPL_PROFILE)) \
  $(SPL_ISA_FRAGMENT) $(if $(filter 1,$(SPL_LITEDRAM)),cvwsoc_spl_litedram.config) $(SPL_BOARD_FRAGMENTS)
SPL_FRAGMENT_DIR = $(SPL_SOURCE)/board/openhwgroup/cvwsoc/spl
SPL_FRAGMENT_FILES = $(foreach f,$(SPL_FRAGMENTS),"$(if $(filter /%,$(f)),$(f),$(SPL_FRAGMENT_DIR)/$(f))")
SPL_LITEDRAM ?= $(shell sed -n 's/.*LITEDRAM_SUPPORTED *= *\([01]\);/\1/p' "$(CONFIG_VH)")
SPL_LITEDRAM_DIR ?= $(if $(filter 1,$(SPL_LITEDRAM)),$(if $(litedramconfig),$(PROJECT_ROOT)/addins/cvwsoc/litedram/$(litedramconfig),$(error LITEDRAM_SUPPORTED requires the existing litedramconfig header selection)))
SPL_BUILD_DIR = $(SPL_DIR)/u-boot
SOURCE_DATE_EPOCH ?= $(shell git -C "$(SPL_SOURCE)" log -1 --format=%ct)

.PHONY: cvwsoc-spl cvwsoc-spl-elf
cvwsoc-spl-elf:
	@mkdir -p "$(SPL_DIR)/tmp"
	$(if $(SPL_PROFILE_FRAGMENT_$(SPL_PROFILE)),,$(error SPL_PROFILE must be sd or net))
	$(MAKE) -C "$(SPL_SOURCE)" O="$(SPL_BUILD_DIR)" CROSS_COMPILE="$(CROSS_COMPILE)" $(SPL_CONFIG)
	"$(SPL_SOURCE)/scripts/kconfig/merge_config.sh" -m -O "$(SPL_BUILD_DIR)" \
	  "$(SPL_SOURCE)/configs/$(SPL_CONFIG)" $(SPL_FRAGMENT_FILES)
	"$(SPL_SOURCE)/scripts/config" --file "$(SPL_BUILD_DIR)/.config" \
	  --set-str DEFAULT_DEVICE_TREE "$(SPL_DEVICE_TREE)"
	$(MAKE) -C "$(SPL_SOURCE)" O="$(SPL_BUILD_DIR)" CROSS_COMPILE="$(CROSS_COMPILE)" olddefconfig
	SOURCE_DATE_EPOCH="$(SOURCE_DATE_EPOCH)" $(MAKE) -C "$(SPL_SOURCE)" O="$(SPL_BUILD_DIR)" \
	  CROSS_COMPILE="$(CROSS_COMPILE)" \
	  CVWSOC_LITEDRAM="$(SPL_LITEDRAM_DIR)" NO_PYTHON=1 cvwsoc-spl

# U-Boot already creates the LMA-ordered ROM binary with objcopy. Format that
# binary for Wally's readmemh interface, whose first word is at BOOTROM_BASE.
cvwsoc-spl: cvwsoc-spl-elf
cvwsoc-spl:
	@set -eu; \
	  cfg="$(CONFIG_VH)"; build="$(SPL_BUILD_DIR)"; out="$(SPL_DIR)"; \
	  hex_param() { sed -n "s/.*$$1 *= *64'h\([0-9a-fA-F]*\);/0x\1/p" "$$cfg"; }; \
	  rom_base=$$(hex_param BOOTROM_BASE); rom_range=$$(hex_param BOOTROM_RANGE); \
	  ram_base=$$(hex_param UNCORE_RAM_BASE); ram_range=$$(hex_param UNCORE_RAM_RANGE); \
	  text_base=$$(sed -n 's/^CONFIG_SPL_TEXT_BASE=//p' "$$build/.config"); \
	  stack=$$(sed -n 's/^CONFIG_SPL_STACK=//p' "$$build/.config"); \
	  width=$$(sed -n 's/.*localparam.*AHBW *= *\([^;]*\);.*/\1/p' "$$cfg" | tr -d ' ()'); \
	  case "$$width" in XLEN) width=$(SPL_XLEN);; esac; \
	  case "$$width" in 32) bytes=4;; 64) bytes=8;; *) echo "Invalid SPL memory word width: $$width" >&2; exit 1;; esac; \
	  test -n "$$rom_base" && test -n "$$rom_range" && test -n "$$ram_base" && test -n "$$ram_range" && \
	  test -n "$$text_base" && test -n "$$stack"; \
	  test "$$((text_base))" -eq "$$((rom_base))" || { echo "SPL reset address disagrees with BOOTROM_BASE" >&2; exit 1; }; \
	  test "$$((stack))" -gt "$$((ram_base))" && test "$$((stack))" -le "$$((ram_base+ram_range+1))" || \
	    { echo "SPL stack is outside configured on-chip RAM" >&2; exit 1; }; \
	  test "$$((rom_range & (rom_range+1)))" -eq 0 && test "$$((ram_range & (ram_range+1)))" -eq 0 || \
	    { echo "SPL image formatting requires contiguous address masks" >&2; exit 1; }; \
	  test "$$((rom_base))" -le "$$((rom_range))" || \
	    { echo "SPL ROM preload offset is outside Wally's physical ROM array" >&2; exit 1; }; \
	  bss_base=$$(sed -n 's/^CONFIG_SPL_BSS_START_ADDR=//p' "$$build/.config"); \
	  bss_size=$$(sed -n 's/^CONFIG_SPL_BSS_MAX_SIZE=//p' "$$build/.config"); \
	  test "$$((bss_base))" -ge "$$((ram_base & ~ram_range))" && \
	    test "$$((bss_base+bss_size))" -le "$$(( (ram_base | ram_range)+1 ))" || \
	    { echo "SPL writable section bounds exceed configured SRAM" >&2; exit 1; }; \
	  rom_bytes=$$((rom_range+1-(rom_base & rom_range))); \
	  test -s "$$build/spl/u-boot-spl.bin"; \
	  test "$$(wc -c < "$$build/spl/u-boot-spl.bin")" -le "$$rom_bytes" || { echo "SPL exceeds configured boot ROM" >&2; exit 1; }; \
	  trap 'rm -f "$$out/.rom.bin" "$$out/.ram.bin"' EXIT; \
	  cp "$$build/spl/u-boot-spl.bin" "$$out/.rom.bin"; \
	  truncate -s "$$rom_bytes" "$$out/.rom.bin"; \
	  truncate -s "$$((ram_range+1))" "$$out/.ram.bin"; \
	  od -An -v --endian=little -tx$$bytes -w$$bytes "$$out/.rom.bin" | tr -d ' ' > "$$out/boot.mem"; \
	  od -An -v --endian=little -tx$$bytes -w$$bytes "$$out/.ram.bin" | tr -d ' ' > "$$out/data.mem"
