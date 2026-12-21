# Remove only incompatible CPU libraries from the common SoC source loader.
# Retain shared Wally flops, mux and address decoder used by peripherals.
foreach cpu_dir {cache fpu generic hazard ieu ifu lsu mdu mmu privileged rvvi wally} {
    set unused [get_files -quiet */CopiedFiles_do_not_add_to_repo/$cpu_dir/*]
    if {[llength $unused]} { remove_files $unused }
}
foreach pattern {*/cvwsoc/cpu/* */sdhci/hw/*obi* */axi_test.sv */axi_stream_test.sv */tech_cells/src/rtl/tc_clk.sv */tech_cells/src/rtl/tc_sram.sv} {
    set unused [get_files -quiet $pattern]
    if {[llength $unused]} { remove_files $unused }
}
add_files [glob ../src/CopiedFiles_do_not_add_to_repo/generic/flop/*.sv]
add_files ../src/CopiedFiles_do_not_add_to_repo/generic/mux.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/mmu/adrdec.sv

# Packages must precede modules; common SoC and PULP sources load in wally.tcl.
set mc_config_pkg cv64a6_imafdc_sv39_hpdcache_wb_config_pkg.sv
if {[string match "*rv32w64soc" $::env(boardconfig)]} {
    set mc_config_pkg cv32a6_imac_sv32_config_pkg.sv
}
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/corev_apu/fpga/src/apb/src/apb_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/src/fpu_div_sqrt_mvp/hdl/defs_div_sqrt_mvp.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/src/rtl/ace_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/src/rtl/ccu/ccu_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/src/rtl/ccu/generated/ccu_csr_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/src/fpnew_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/config_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/$mc_config_pkg
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/riscv_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/dummy_l15_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/ariane_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/build_config_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/wt_cache_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/std_cache_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/include/aes_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvxif_example/include/cvxif_instr_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/hpdcache_pkg.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/hwpf_stride/hwpf_stride_pkg.sv
set mc_modules [glob -type f \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/corev_apu/fpga/src/apb/src/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/src/fpu_div_sqrt_mvp/hdl/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/src/rtl/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/src/rtl/ccu/generated/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/src/rtl/ccu/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/src/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/vendor/opene906/E906_RTL_FACTORY/gen_rtl/clk/rtl/*.v \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/vendor/opene906/E906_RTL_FACTORY/gen_rtl/fdsu/rtl/*.v \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/vendor/opene906/E906_RTL_FACTORY/gen_rtl/fpu/rtl/*.v \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvfpu/vendor/openc910/C910_RTL_FACTORY/gen_rtl/vfdsu/rtl/*.v \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cva6_mmu/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cvxif_example/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/frontend/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/utils/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/common/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/hwpf_stride/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/src/common/macros/behav/*.sv \
    ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/pmp/src/*.sv \
]
set mc_modules [lsearch -all -inline -not -glob $mc_modules "*_pkg.sv"]
set mc_modules [lsearch -all -inline -not -glob $mc_modules "*_ecc_*"]
set mc_modules [lsearch -all -inline -not -glob $mc_modules "*/trigger_module.sv"]
add_files $mc_modules
# Xilinx implementations preserve the existing one-cycle SRAM interfaces.
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/common/local/util/hpdcache_tc_sram.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/common/local/util/sram.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/common/local/util/sram_cache.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/common/local/util/tc_sram_fpga_wrapper.sv
add_files ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/vendor/pulp-platform/fpga-support/rtl/SyncSpRamBeNx64.sv
set mc_incs [get_property include_dirs [current_fileset]]
set mc_incs [lsearch -all -inline -not -glob $mc_incs "*addins/pulp/cva6/core/cache_subsystem/hpdcache/*"]
lappend mc_incs ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/core/cache_subsystem/hpdcache/rtl/include
lappend mc_incs ../src/CopiedFiles_do_not_add_to_repo/pulp/cva6/corev_apu/fpga/src/apb/include
lappend mc_incs ../src/CopiedFiles_do_not_add_to_repo/pulp/ace/include
lappend mc_incs ../../addins/cvwsoc/multicore
set_property include_dirs $mc_incs [current_fileset]
set mc_defs [get_property verilog_define [current_fileset]]
lappend mc_defs TARGET_CV64A6_IMAFDC_SV39_HPDCACHE_WB TARGET_SYNTHESIS TARGET_FPGA TARGET_XILINX
set_property verilog_define $mc_defs [current_fileset]
add_files ../../addins/cvwsoc/multicore/cvwsoc_mc_pkg.sv
add_files ../../addins/cvwsoc/multicore/axi_coherent_dma.sv
add_files ../../addins/cvwsoc/cpu/cvwsoc_cpu_cva6mc.sv
