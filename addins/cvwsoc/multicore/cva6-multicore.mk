# Multicore CVA6 dependencies for the native simulator.
# All common IP comes from the same prepared tree used by FPGA synthesis.
MC_DIR := $(WALLY)/addins/cvwsoc/multicore
MC_CVA6 := $(CVA6_ROOT)
MC_HPD := $(MC_CVA6)/core/cache_subsystem/hpdcache
MC_CVFPU := $(MC_CVA6)/core/cvfpu
MC_DIVSQRT := $(MC_CVFPU)/src/fpu_div_sqrt_mvp
MC_APB := $(MC_CVA6)/corev_apu/fpga/src/apb
MC_ACE := $(PULP_ROOT)/ace
MC_TECH := $(PULP_ROOT)/tech_cells

MC_COMMON_EXTRA := \
  $(PULP_COMMON_CELLS_ROOT)/src/cc_onehot.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_reset_ctrlr_pkg.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/credit_counter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/ecc_pkg.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/edge_propagator_tx.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/exp_backoff.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/heaviside.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/isochronous_4phase_handshake.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/isochronous_spill_register.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/lfsr_16bit.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/lossy_valid_to_stream.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/mv_filter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/plru_tree.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/ring_buffer.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/rstgen_bypass.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/serial_deglitch.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/stream_intf.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/stream_throttle.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/sync_wedge.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/read.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/boxcar.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_2phase.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_4phase.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/clk_int_div_static.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/trip_counter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/addr_decode_napot.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/multiaddr_decode.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_fifo_2phase.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/clk_mux_glitch_free.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/ecc_decode.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/ecc_encode.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/edge_detect.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/max_counter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/rstgen.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/stream_delay.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_reset_ctrlr.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/stream_to_mem.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_fifo_gray_clearable.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/cdc_2phase_clearable.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/mem_to_banks_detailed.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/stream_omega_net.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/mem_to_banks.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/clock_divider_counter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/clk_div.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/find_first_one.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/generic_LFSR_8bit.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/generic_fifo.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/prioarbiter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/pulp_sync.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/pulp_sync_wedge.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/rrarbiter.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/clock_divider.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/fifo_v2.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/deprecated/fifo_v1.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/edge_propagator_ack.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/edge_propagator.sv \
  $(PULP_COMMON_CELLS_ROOT)/src/edge_propagator_rx.sv

MC_PACKAGES := \
  $(MC_APB)/src/apb_pkg.sv \
  $(MC_DIVSQRT)/hdl/defs_div_sqrt_mvp.sv \
  $(MC_ACE)/src/rtl/ace_pkg.sv \
  $(MC_ACE)/src/rtl/ccu/ccu_pkg.sv \
  $(MC_ACE)/src/rtl/ccu/generated/ccu_csr_pkg.sv \
  $(MC_CVFPU)/src/fpnew_pkg.sv \
  $(MC_CVA6)/core/include/config_pkg.sv \
  $(MC_CVA6)/core/include/$(if $(filter 32,$(CVWSOC_XLEN)),cv32a6_imac_sv32_config_pkg.sv,cv64a6_imafdc_sv39_hpdcache_wb_config_pkg.sv) \
  $(MC_CVA6)/core/include/riscv_pkg.sv \
  $(MC_CVA6)/core/include/dummy_l15_pkg.sv \
  $(MC_CVA6)/core/include/ariane_pkg.sv \
  $(MC_CVA6)/core/include/build_config_pkg.sv \
  $(MC_CVA6)/core/include/wt_cache_pkg.sv \
  $(MC_CVA6)/core/include/std_cache_pkg.sv \
  $(MC_CVA6)/core/include/aes_pkg.sv \
  $(MC_CVA6)/core/cvxif_example/include/cvxif_instr_pkg.sv \
  $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/hpdcache_pkg.sv \
  $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/hwpf_stride/hwpf_stride_pkg.sv

MC_MODULES := \
  $(wildcard \
    $(MC_APB)/src/*.sv \
    $(MC_DIVSQRT)/hdl/*.sv \
    $(MC_ACE)/src/rtl/*.sv \
    $(MC_ACE)/src/rtl/ccu/generated/*.sv \
    $(MC_ACE)/src/rtl/ccu/*.sv \
    $(MC_CVFPU)/src/*.sv \
    $(MC_CVFPU)/vendor/opene906/E906_RTL_FACTORY/gen_rtl/clk/rtl/*.v \
    $(MC_CVFPU)/vendor/opene906/E906_RTL_FACTORY/gen_rtl/fdsu/rtl/*.v \
    $(MC_CVFPU)/vendor/opene906/E906_RTL_FACTORY/gen_rtl/fpu/rtl/*.v \
    $(MC_CVFPU)/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/*.v \
    $(MC_CVA6)/core/*.sv \
    $(MC_CVA6)/core/cva6_mmu/*.sv \
    $(MC_CVA6)/core/cvxif_example/*.sv \
    $(MC_CVA6)/core/frontend/*.sv \
    $(MC_CVA6)/core/cache_subsystem/*.sv \
    $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/utils/*.sv \
    $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/common/*.sv \
    $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/hwpf_stride/*.sv \
    $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/*.sv \
    $(MC_CVA6)/core/cache_subsystem/hpdcache/rtl/src/common/macros/behav/*.sv \
    $(MC_CVA6)/core/pmp/src/*.sv \
  )

# Package files are listed once, before the modules that import them.
MC_MODULES := $(filter-out $(MC_PACKAGES) %/trigger_module.sv $(wildcard $(MC_HPD)/rtl/src/common/macros/behav/*_ecc_*.sv),$(MC_MODULES))
MC_MEMORY := $(MC_TECH)/src/rtl/tc_sram.sv $(MC_TECH)/src/rtl/tc_sram_impl.sv \
  $(MC_TECH)/src/rtl/tc_clk.sv $(MC_TECH)/src/deprecated/pulp_clock_gating_async.sv \
  $(MC_TECH)/src/deprecated/cluster_clk_cells.sv $(MC_TECH)/src/deprecated/pulp_clk_cells.sv \
  $(MC_CVA6)/common/local/util/sram.sv $(MC_CVA6)/common/local/util/sram_cache.sv \
  $(MC_CVA6)/common/local/util/tc_sram_wrapper.sv \
  $(MC_CVA6)/common/local/util/tc_sram_wrapper_cache_techno.sv

INCLUDE_PATH := $(filter-out -I$(CVA6_HPDCACHE_INCLUDE_PATH),$(INCLUDE_PATH)) \
  -I$(MC_HPD)/rtl/include -I$(MC_ACE)/include -I$(MC_APB)/include -I$(MC_DIR)
override DEFINE_ARGS += -DTARGET_VERILATOR -DTARGET_CV64A6_IMAFDC_SV39_HPDCACHE_WB -DTARGET_SYNTHESIS
CVWSOC_REFACTOR_SOURCES := $(filter-out %/cvwsoc_cpu_wally.sv,$(CVWSOC_REFACTOR_SOURCES))
PERIPH_SOURCES := $(filter-out $(wildcard $(MC_TECH)/src/rtl/*.sv),$(PERIPH_SOURCES))
CPU_DEPENDENCY_SOURCES := $(MC_COMMON_EXTRA) $(COMMON_CELLS_SOURCES) $(AXI_SOURCES) \
  $(PULP_AXI_ROOT)/src/axi_iw_converter.sv \
  $(CVA6_PULP_RV_ATOMICS_SOURCES) $(PULP_REGISTER_INTERFACE_SOURCES) \
  $(IDMA_SOURCES) $(CVA6_PULP_AXI_LLC_SOURCES) \
  $(filter-out %/axi_stream_test.sv,$(wildcard $(PULP_AXI_STREAM_ROOT)/src/*.sv)) \
  $(CVWSOC_CONFIG_SOURCES) $(MC_PACKAGES) $(MC_MODULES) $(MC_MEMORY) \
  $(COPIED_ROOT)/verilog-axis/rtl/axis_fifo.v \
  $(MC_DIR)/cvwsoc_mc_pkg.sv $(MC_DIR)/axi_coherent_dma.sv \
  $(WALLY)/addins/cvwsoc/cpu/cvwsoc_cpu_cva6mc.sv \
  $(wildcard $(COPIED_ROOT)/generic/flop/*.sv) \
  $(filter-out %/uncore.sv,$(wildcard $(COPIED_ROOT)/uncore/*.sv)) \
  $(COPIED_ROOT)/generic/mux.sv $(COPIED_ROOT)/mmu/adrdec.sv
