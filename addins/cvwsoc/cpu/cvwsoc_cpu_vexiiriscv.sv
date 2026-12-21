// CPU-only VexiiRiscv, configuration pinned by addins/cvwsoc/cpu/vexiiriscv/generate.sh.
// Three independent 64-bit AXI ports: fetch, cached LSU, uncached LSU.
// RVA executes in the noncoherent L1; there are no AXI ATOPs/exclusives.
`include "axi/typedef.svh"
module cvwsoc_cpu_vexiiriscv import cvw::*; #(
  parameter cvw_t P,
  parameter type debug_t = logic,
  parameter int unsigned AXI_ID_W = 2,
  parameter type axi_req_t = logic,
  parameter type axi_resp_t = logic
) (
  output debug_t debug_o,
  input logic clk_i,
  input logic rst_ni,
  input logic [63:0] mtime_i,
  input logic mtip_i,
  input logic msip_i,
  input logic meip_i,
  input logic seip_i,
  input logic external_stall_i,
  output axi_req_t axi_req_o,
  input axi_resp_t axi_resp_i
);
  localparam int unsigned NumPorts = 3;
  localparam int unsigned InstrPort = 0;
  localparam int unsigned CachedPort = 1;
  localparam int unsigned UncachedPort = 2;
  localparam int unsigned AddrWidth = 32;
  localparam int unsigned DataWidth = P.AHBW;
  localparam int unsigned StrbWidth = P.AHBW / 8;
  // All three native interfaces are ID-less. Their mux input ID is tied zero.
  localparam int unsigned NativeIdWidth = 1;
  localparam int unsigned MuxIdWidth = NativeIdWidth + $clog2(NumPorts);
  localparam int unsigned MaxWriteTxns = 8;
  localparam int unsigned MaxUniqueIds = NumPorts;
  localparam int unsigned MaxTxnsPerId = 8;

  // axi_mux prepends the source-port index to that one-bit zero ID, producing
  // three-bit IDs that distinguish fetch, cached and uncached traffic.
  typedef logic [AddrWidth-1:0] addr_t;
  typedef logic [NativeIdWidth-1:0] vex_id_t;
  typedef logic [MuxIdWidth-1:0] mux_id_t;
  typedef logic [DataWidth-1:0] data_t;
  typedef logic [StrbWidth-1:0] strb_t;
  typedef logic user_t;
  `AXI_TYPEDEF_ALL(vex_axi, addr_t, vex_id_t, data_t, strb_t, user_t)
  `AXI_TYPEDEF_ALL(mux_axi, addr_t, mux_id_t, data_t, strb_t, user_t)
  vex_axi_req_t [NumPorts-1:0] vex_req;
  vex_axi_resp_t [NumPorts-1:0] vex_resp;
  mux_axi_req_t mux_req;
  mux_axi_resp_t mux_resp;
  // Keep the same debug names as the other CPU wrappers.
  axi_req_t cpu_axi_req;
  axi_resp_t cpu_axi_resp;
  logic [P.XLEN-1:0] dbg_pc;
  logic [P.XLEN-1:0] core_pc;
  logic [31:0] dbg_instr;
  logic dbg_retire;
  logic dbg_trap;
  logic dbg_interrupt;
  logic [4:0] dbg_cause;
  initial begin
    if ((P.XLEN != 32 && P.XLEN != 64) || P.AHBW != 64 || AXI_ID_W < $clog2(MaxUniqueIds))
      $fatal(1, "VexiiRiscv requires RV32 or RV64 with W64 and at least two AXI ID bits");
    if (P.RESET_VECTOR != 64'h1000)
      $fatal(1, "Regenerate VexiiRiscv for the selected reset vector");
  end
  logic p1_aw_valid;
  logic [AddrWidth-1:0] p1_aw_addr;
  logic [7:0] p1_aw_len;
  logic [2:0] p1_aw_size;
  logic [1:0] p1_aw_burst;
  logic [3:0] p1_aw_cache;
  logic [2:0] p1_aw_prot;
  logic p1_w_valid;
  logic [DataWidth-1:0] p1_w_data;
  logic [StrbWidth-1:0] p1_w_strb;
  logic p1_w_last;
  logic p1_b_ready;
  logic p1_ar_valid;
  logic [AddrWidth-1:0] p1_ar_addr;
  logic [7:0] p1_ar_len;
  logic [2:0] p1_ar_size;
  logic [1:0] p1_ar_burst;
  logic [3:0] p1_ar_cache;
  logic [2:0] p1_ar_prot;
  logic p1_r_ready;
  logic p0_ar_valid;
  logic [AddrWidth-1:0] p0_ar_addr;
  logic [7:0] p0_ar_len;
  logic [2:0] p0_ar_size;
  logic [1:0] p0_ar_burst;
  logic [3:0] p0_ar_cache;
  logic [2:0] p0_ar_prot;
  logic p0_r_ready;
  logic p2_aw_valid;
  logic [AddrWidth-1:0] p2_aw_addr;
  logic [2:0] p2_aw_size;
  logic [3:0] p2_aw_cache;
  logic [2:0] p2_aw_prot;
  logic p2_w_valid;
  logic [DataWidth-1:0] p2_w_data;
  logic [StrbWidth-1:0] p2_w_strb;
  logic p2_w_last;
  logic p2_b_ready;
  logic p2_ar_valid;
  logic [AddrWidth-1:0] p2_ar_addr;
  logic [2:0] p2_ar_size;
  logic [3:0] p2_ar_cache;
  logic [2:0] p2_ar_prot;
  logic p2_r_ready;

  // Both generated variants have identical AXI/control ports. Keep one
  // connection list; unused whitebox outputs are intentionally unconnected.
  `define CVWSOC_VEXII_PORTS \
    .LsuL1Axi4Plugin_logic_axi_aw_valid(p1_aw_valid), \
    .LsuL1Axi4Plugin_logic_axi_aw_ready(vex_resp[CachedPort].aw_ready), \
    .LsuL1Axi4Plugin_logic_axi_aw_payload_addr(p1_aw_addr), \
    .LsuL1Axi4Plugin_logic_axi_aw_payload_len(p1_aw_len), \
    .LsuL1Axi4Plugin_logic_axi_aw_payload_size(p1_aw_size), \
    .LsuL1Axi4Plugin_logic_axi_aw_payload_burst(p1_aw_burst), \
    .LsuL1Axi4Plugin_logic_axi_aw_payload_cache(p1_aw_cache), \
    .LsuL1Axi4Plugin_logic_axi_aw_payload_prot(p1_aw_prot), \
    .LsuL1Axi4Plugin_logic_axi_w_valid(p1_w_valid), \
    .LsuL1Axi4Plugin_logic_axi_w_ready(vex_resp[CachedPort].w_ready), \
    .LsuL1Axi4Plugin_logic_axi_w_payload_data(p1_w_data), \
    .LsuL1Axi4Plugin_logic_axi_w_payload_strb(p1_w_strb), \
    .LsuL1Axi4Plugin_logic_axi_w_payload_last(p1_w_last), \
    .LsuL1Axi4Plugin_logic_axi_b_valid(vex_resp[CachedPort].b_valid), \
    .LsuL1Axi4Plugin_logic_axi_b_ready(p1_b_ready), \
    .LsuL1Axi4Plugin_logic_axi_b_payload_resp(vex_resp[CachedPort].b.resp), \
    .LsuL1Axi4Plugin_logic_axi_ar_valid(p1_ar_valid), \
    .LsuL1Axi4Plugin_logic_axi_ar_ready(vex_resp[CachedPort].ar_ready), \
    .LsuL1Axi4Plugin_logic_axi_ar_payload_addr(p1_ar_addr), \
    .LsuL1Axi4Plugin_logic_axi_ar_payload_len(p1_ar_len), \
    .LsuL1Axi4Plugin_logic_axi_ar_payload_size(p1_ar_size), \
    .LsuL1Axi4Plugin_logic_axi_ar_payload_burst(p1_ar_burst), \
    .LsuL1Axi4Plugin_logic_axi_ar_payload_cache(p1_ar_cache), \
    .LsuL1Axi4Plugin_logic_axi_ar_payload_prot(p1_ar_prot), \
    .LsuL1Axi4Plugin_logic_axi_r_valid(vex_resp[CachedPort].r_valid), \
    .LsuL1Axi4Plugin_logic_axi_r_ready(p1_r_ready), \
    .LsuL1Axi4Plugin_logic_axi_r_payload_data(vex_resp[CachedPort].r.data), \
    .LsuL1Axi4Plugin_logic_axi_r_payload_resp(vex_resp[CachedPort].r.resp), \
    .LsuL1Axi4Plugin_logic_axi_r_payload_last(vex_resp[CachedPort].r.last), \
    .PrivilegedPlugin_logic_rdtime(mtime_i), \
    .PrivilegedPlugin_logic_harts_0_int_m_timer(mtip_i), \
    .PrivilegedPlugin_logic_harts_0_int_m_software(msip_i), \
    .PrivilegedPlugin_logic_harts_0_int_m_external(meip_i), \
    .PrivilegedPlugin_logic_harts_0_int_s_external(seip_i), \
    .FetchL1Axi4Plugin_logic_axi_ar_valid(p0_ar_valid), \
    .FetchL1Axi4Plugin_logic_axi_ar_ready(vex_resp[InstrPort].ar_ready), \
    .FetchL1Axi4Plugin_logic_axi_ar_payload_addr(p0_ar_addr), \
    .FetchL1Axi4Plugin_logic_axi_ar_payload_len(p0_ar_len), \
    .FetchL1Axi4Plugin_logic_axi_ar_payload_size(p0_ar_size), \
    .FetchL1Axi4Plugin_logic_axi_ar_payload_burst(p0_ar_burst), \
    .FetchL1Axi4Plugin_logic_axi_ar_payload_cache(p0_ar_cache), \
    .FetchL1Axi4Plugin_logic_axi_ar_payload_prot(p0_ar_prot), \
    .FetchL1Axi4Plugin_logic_axi_r_valid(vex_resp[InstrPort].r_valid), \
    .FetchL1Axi4Plugin_logic_axi_r_ready(p0_r_ready), \
    .FetchL1Axi4Plugin_logic_axi_r_payload_data(vex_resp[InstrPort].r.data), \
    .FetchL1Axi4Plugin_logic_axi_r_payload_resp(vex_resp[InstrPort].r.resp), \
    .FetchL1Axi4Plugin_logic_axi_r_payload_last(vex_resp[InstrPort].r.last), \
    .LsuCachelessAxi4Plugin_logic_axi_aw_valid(p2_aw_valid), \
    .LsuCachelessAxi4Plugin_logic_axi_aw_ready(vex_resp[UncachedPort].aw_ready), \
    .LsuCachelessAxi4Plugin_logic_axi_aw_payload_addr(p2_aw_addr), \
    .LsuCachelessAxi4Plugin_logic_axi_aw_payload_size(p2_aw_size), \
    .LsuCachelessAxi4Plugin_logic_axi_aw_payload_cache(p2_aw_cache), \
    .LsuCachelessAxi4Plugin_logic_axi_aw_payload_prot(p2_aw_prot), \
    .LsuCachelessAxi4Plugin_logic_axi_w_valid(p2_w_valid), \
    .LsuCachelessAxi4Plugin_logic_axi_w_ready(vex_resp[UncachedPort].w_ready), \
    .LsuCachelessAxi4Plugin_logic_axi_w_payload_data(p2_w_data), \
    .LsuCachelessAxi4Plugin_logic_axi_w_payload_strb(p2_w_strb), \
    .LsuCachelessAxi4Plugin_logic_axi_w_payload_last(p2_w_last), \
    .LsuCachelessAxi4Plugin_logic_axi_b_valid(vex_resp[UncachedPort].b_valid), \
    .LsuCachelessAxi4Plugin_logic_axi_b_ready(p2_b_ready), \
    .LsuCachelessAxi4Plugin_logic_axi_b_payload_resp(vex_resp[UncachedPort].b.resp), \
    .LsuCachelessAxi4Plugin_logic_axi_ar_valid(p2_ar_valid), \
    .LsuCachelessAxi4Plugin_logic_axi_ar_ready(vex_resp[UncachedPort].ar_ready), \
    .LsuCachelessAxi4Plugin_logic_axi_ar_payload_addr(p2_ar_addr), \
    .LsuCachelessAxi4Plugin_logic_axi_ar_payload_size(p2_ar_size), \
    .LsuCachelessAxi4Plugin_logic_axi_ar_payload_cache(p2_ar_cache), \
    .LsuCachelessAxi4Plugin_logic_axi_ar_payload_prot(p2_ar_prot), \
    .LsuCachelessAxi4Plugin_logic_axi_r_valid(vex_resp[UncachedPort].r_valid), \
    .LsuCachelessAxi4Plugin_logic_axi_r_ready(p2_r_ready), \
    .LsuCachelessAxi4Plugin_logic_axi_r_payload_data(vex_resp[UncachedPort].r.data), \
    .LsuCachelessAxi4Plugin_logic_axi_r_payload_resp(vex_resp[UncachedPort].r.resp), \
    .LsuCachelessAxi4Plugin_logic_axi_r_payload_last(vex_resp[UncachedPort].r.last), \
    .WhiteboxerPlugin_logic_fetchs_0_fire(), \
    .WhiteboxerPlugin_logic_fetchs_0_fetchId(), \
    .WhiteboxerPlugin_logic_fetchs_1_fire(), \
    .WhiteboxerPlugin_logic_fetchs_1_fetchId(), \
    .WhiteboxerPlugin_logic_fetchs_2_fire(), \
    .WhiteboxerPlugin_logic_fetchs_2_fetchId(), \
    .WhiteboxerPlugin_logic_decodes_0_fire(), \
    .WhiteboxerPlugin_logic_decodes_0_spawn(), \
    .WhiteboxerPlugin_logic_decodes_0_pc(), \
    .WhiteboxerPlugin_logic_decodes_0_fetchId(), \
    .WhiteboxerPlugin_logic_decodes_0_decodeId(), \
    .WhiteboxerPlugin_logic_decodes_1_fire(), \
    .WhiteboxerPlugin_logic_decodes_1_spawn(), \
    .WhiteboxerPlugin_logic_decodes_1_pc(), \
    .WhiteboxerPlugin_logic_decodes_1_fetchId(), \
    .WhiteboxerPlugin_logic_decodes_1_decodeId(), \
    .WhiteboxerPlugin_logic_serializeds_0_fire(), \
    .WhiteboxerPlugin_logic_serializeds_0_decodeId(), \
    .WhiteboxerPlugin_logic_serializeds_0_microOpId(), \
    .WhiteboxerPlugin_logic_serializeds_0_microOp(), \
    .WhiteboxerPlugin_logic_dispatches_0_fire(), \
    .WhiteboxerPlugin_logic_dispatches_0_microOpId(), \
    .WhiteboxerPlugin_logic_executes_0_fire(), \
    .WhiteboxerPlugin_logic_executes_0_microOpId(), \
    .WhiteboxerPlugin_logic_executes_1_fire(), \
    .WhiteboxerPlugin_logic_executes_1_microOpId(), \
    .WhiteboxerPlugin_logic_executes_2_fire(), \
    .WhiteboxerPlugin_logic_executes_2_microOpId(), \
    .WhiteboxerPlugin_logic_executes_3_fire(), \
    .WhiteboxerPlugin_logic_executes_3_microOpId(), \
    .WhiteboxerPlugin_logic_executes_4_fire(), \
    .WhiteboxerPlugin_logic_executes_4_microOpId(), \
    .WhiteboxerPlugin_logic_executes_5_fire(), \
    .WhiteboxerPlugin_logic_executes_5_microOpId(), \
    .WhiteboxerPlugin_logic_executes_6_fire(), \
    .WhiteboxerPlugin_logic_executes_6_microOpId(), \
    .WhiteboxerPlugin_logic_executes_7_fire(), \
    .WhiteboxerPlugin_logic_executes_7_microOpId(), \
    .WhiteboxerPlugin_logic_executes_8_fire(), \
    .WhiteboxerPlugin_logic_executes_8_microOpId(), \
    .WhiteboxerPlugin_logic_executes_9_fire(), \
    .WhiteboxerPlugin_logic_executes_9_microOpId(), \
    .WhiteboxerPlugin_logic_executes_10_fire(), \
    .WhiteboxerPlugin_logic_executes_10_microOpId(), \
    .WhiteboxerPlugin_logic_csr_port_valid(), \
    .WhiteboxerPlugin_logic_csr_port_payload_uopId(), \
    .WhiteboxerPlugin_logic_csr_port_payload_address(), \
    .WhiteboxerPlugin_logic_csr_port_payload_write(), \
    .WhiteboxerPlugin_logic_csr_port_payload_read(), \
    .WhiteboxerPlugin_logic_csr_port_payload_writeDone(), \
    .WhiteboxerPlugin_logic_csr_port_payload_readDone(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_0_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_0_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_0_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_1_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_1_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_1_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_2_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_2_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_2_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_3_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_3_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_3_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_4_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_4_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_4_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_5_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_5_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_5_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_6_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_6_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_6_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_7_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_7_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_7_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_8_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_8_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_8_payload_data(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_9_valid(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_9_payload_uopId(), \
    .WhiteboxerPlugin_logic_rfWrites_ports_9_payload_data(), \
    .WhiteboxerPlugin_logic_completions_ports_0_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_0_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_0_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_0_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_1_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_1_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_1_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_1_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_2_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_2_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_2_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_2_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_3_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_3_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_3_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_3_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_4_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_4_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_4_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_4_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_5_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_5_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_5_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_5_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_6_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_6_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_6_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_6_payload_commit(), \
    .WhiteboxerPlugin_logic_completions_ports_7_valid(), \
    .WhiteboxerPlugin_logic_completions_ports_7_payload_uopId(), \
    .WhiteboxerPlugin_logic_completions_ports_7_payload_trap(), \
    .WhiteboxerPlugin_logic_completions_ports_7_payload_commit(), \
    .WhiteboxerPlugin_logic_commits_ports_0_valid(dbg_retire), \
    .WhiteboxerPlugin_logic_commits_ports_0_pc(core_pc), \
    .WhiteboxerPlugin_logic_commits_ports_0_uop(dbg_instr), \
    .WhiteboxerPlugin_logic_reschedules_flushes_0_valid(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_0_payload_self(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_1_valid(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_1_payload_uopId(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_1_payload_self(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_2_valid(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_2_payload_uopId(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_2_payload_self(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_3_valid(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_3_payload_uopId(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_3_payload_self(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_4_valid(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_4_payload_uopId(), \
    .WhiteboxerPlugin_logic_reschedules_flushes_4_payload_self(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_valid(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_pcOnLastSlice(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_pcTarget(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_taken(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_isBranch(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_isPush(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_isPop(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_wasWrong(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_badPredictedTarget(), \
    .WhiteboxerPlugin_logic_prediction_learns_0_payload_uopId(), \
    .WhiteboxerPlugin_logic_wfi(), \
    .WhiteboxerPlugin_logic_perf_executeFreezed(), \
    .WhiteboxerPlugin_logic_perf_dispatchHazards(), \
    .WhiteboxerPlugin_logic_perf_candidatesCount(), \
    .WhiteboxerPlugin_logic_perf_executeFreezedCounter(), \
    .WhiteboxerPlugin_logic_perf_dispatchHazardsCounter(), \
    .WhiteboxerPlugin_logic_perf_candidatesCountCounters_0(), \
    .WhiteboxerPlugin_logic_perf_candidatesCountCounters_1(), \
    .WhiteboxerPlugin_logic_perf_dispatchFeedCounters_0(), \
    .WhiteboxerPlugin_logic_perf_dispatchFeedCounters_1(), \
    .WhiteboxerPlugin_logic_trap_ports_0_valid(dbg_trap), \
    .WhiteboxerPlugin_logic_trap_ports_0_interrupt(dbg_interrupt), \
    .WhiteboxerPlugin_logic_trap_ports_0_cause(dbg_cause), \
    .clk(clk_i), \
    .reset(~rst_ni)

  if (P.XLEN == 64) begin : gen_rv64
    VexiiRiscv64 core (`CVWSOC_VEXII_PORTS);
    // Upstream whitebox zero-extends its internal 40-bit PC to XLEN.
    // Expose canonical Sv39 addresses to the existing trace/testbench probes.
    assign dbg_pc = {{25{core_pc[38]}}, core_pc[38:0]};
  end else begin : gen_rv32
    VexiiRiscv core (`CVWSOC_VEXII_PORTS);
    assign dbg_pc = core_pc;
  end
  `undef CVWSOC_VEXII_PORTS

  // Pack the three native interfaces without changing sizes, bursts or strobes.
  always_comb begin
    vex_req = '0;
    // No generated port has an ID (one transaction per native master).
    // AXI mux adds source identity; remap retains it on the two-bit SoC port.
    // Uncached AXI omits AxLEN/AxBURST: single-beat INCR, preserving AxSIZE.
    vex_req[UncachedPort].aw.burst = axi_pkg::BURST_INCR;
    vex_req[UncachedPort].ar.burst = axi_pkg::BURST_INCR;
    vex_req[CachedPort].aw_valid = p1_aw_valid;
    vex_req[CachedPort].aw.addr = p1_aw_addr;
    vex_req[CachedPort].aw.len = p1_aw_len;
    vex_req[CachedPort].aw.size = p1_aw_size;
    vex_req[CachedPort].aw.burst = p1_aw_burst;
    vex_req[CachedPort].aw.cache = p1_aw_cache;
    vex_req[CachedPort].aw.prot = p1_aw_prot;
    vex_req[CachedPort].w_valid = p1_w_valid;
    vex_req[CachedPort].w.data = p1_w_data;
    vex_req[CachedPort].w.strb = p1_w_strb;
    vex_req[CachedPort].w.last = p1_w_last;
    vex_req[CachedPort].b_ready = p1_b_ready;
    vex_req[CachedPort].ar_valid = p1_ar_valid;
    vex_req[CachedPort].ar.addr = p1_ar_addr;
    vex_req[CachedPort].ar.len = p1_ar_len;
    vex_req[CachedPort].ar.size = p1_ar_size;
    vex_req[CachedPort].ar.burst = p1_ar_burst;
    vex_req[CachedPort].ar.cache = p1_ar_cache;
    vex_req[CachedPort].ar.prot = p1_ar_prot;
    vex_req[CachedPort].r_ready = p1_r_ready;
    vex_req[InstrPort].ar_valid = p0_ar_valid;
    vex_req[InstrPort].ar.addr = p0_ar_addr;
    vex_req[InstrPort].ar.len = p0_ar_len;
    vex_req[InstrPort].ar.size = p0_ar_size;
    vex_req[InstrPort].ar.burst = p0_ar_burst;
    vex_req[InstrPort].ar.cache = p0_ar_cache;
    vex_req[InstrPort].ar.prot = p0_ar_prot;
    vex_req[InstrPort].r_ready = p0_r_ready;
    vex_req[UncachedPort].aw_valid = p2_aw_valid;
    vex_req[UncachedPort].aw.addr = p2_aw_addr;
    vex_req[UncachedPort].aw.size = p2_aw_size;
    vex_req[UncachedPort].aw.cache = p2_aw_cache;
    vex_req[UncachedPort].aw.prot = p2_aw_prot;
    vex_req[UncachedPort].w_valid = p2_w_valid;
    vex_req[UncachedPort].w.data = p2_w_data;
    vex_req[UncachedPort].w.strb = p2_w_strb;
    vex_req[UncachedPort].w.last = p2_w_last;
    vex_req[UncachedPort].b_ready = p2_b_ready;
    vex_req[UncachedPort].ar_valid = p2_ar_valid;
    vex_req[UncachedPort].ar.addr = p2_ar_addr;
    vex_req[UncachedPort].ar.size = p2_ar_size;
    vex_req[UncachedPort].ar.cache = p2_ar_cache;
    vex_req[UncachedPort].ar.prot = p2_ar_prot;
    vex_req[UncachedPort].r_ready = p2_r_ready;
  end

  // The mux permits eight outstanding writes across the native ports.
  axi_mux #(
    .SlvAxiIDWidth(NativeIdWidth),
    .NoSlvPorts(NumPorts),
    .MaxWTrans(MaxWriteTxns),
    .slv_aw_chan_t(vex_axi_aw_chan_t),
    .mst_aw_chan_t(mux_axi_aw_chan_t),
    .w_chan_t(vex_axi_w_chan_t),
    .slv_b_chan_t(vex_axi_b_chan_t),
    .mst_b_chan_t(mux_axi_b_chan_t),
    .slv_ar_chan_t(vex_axi_ar_chan_t),
    .mst_ar_chan_t(mux_axi_ar_chan_t),
    .slv_r_chan_t(vex_axi_r_chan_t),
    .mst_r_chan_t(mux_axi_r_chan_t),
    .slv_req_t(vex_axi_req_t),
    .slv_resp_t(vex_axi_resp_t),
    .mst_req_t(mux_axi_req_t),
    .mst_resp_t(mux_axi_resp_t)
  ) axi_ports_mux (
    .clk_i,
    .rst_ni,
    .test_i(1'b0),
    .slv_reqs_i(vex_req),
    .slv_resps_o(vex_resp),
    .mst_req_o(mux_req),
    .mst_resp_i(mux_resp)
  );
  // The remapper tracks three unique source IDs and up to eight transactions
  // per ID. Read and write mappings are separate; response IDs are restored
  // before returning to the native ports.
  axi_id_remap #(
    .AxiSlvPortIdWidth(MuxIdWidth),
    .AxiSlvPortMaxUniqIds(MaxUniqueIds),
    .AxiMaxTxnsPerId(MaxTxnsPerId),
    .AxiMstPortIdWidth(AXI_ID_W),
    .slv_req_t(mux_axi_req_t),
    .slv_resp_t(mux_axi_resp_t),
    .mst_req_t(axi_req_t),
    .mst_resp_t(axi_resp_t)
  ) id_remap (
    .clk_i,
    .rst_ni,
    .slv_req_i(mux_req),
    .slv_resp_o(mux_resp),
    .mst_req_o(cpu_axi_req),
    .mst_resp_i(cpu_axi_resp)
  );
  assign axi_req_o = cpu_axi_req;
  assign cpu_axi_resp = axi_resp_i;

  // CPU-specific probes stay with the implementation whose hierarchy they inspect.


  // VexiiRiscv is AXI-native and has no AHB debug port.
  assign debug_o.HSELEXT = 1'b0;
  assign debug_o.HADDR = '0;
  assign debug_o.HWDATA = '0;
  assign debug_o.HWSTRB = '0;
  assign debug_o.HWRITE = 1'b0;
  assign debug_o.HSIZE = '0;
  assign debug_o.HBURST = '0;
  assign debug_o.HPROT = '0;
  assign debug_o.HTRANS = '0;
  assign debug_o.HREADY = 1'b0;
  assign debug_o.HRDATAEXT = '0;
  assign debug_o.HREADYEXT = 1'b0;
  assign debug_o.HRESPEXT = 1'b0;
  assign debug_o.hsel_axi = 1'b0;
  assign debug_o.hready_axi = 1'b0;

  // Preserve the existing testbench-visible AXI probes.
  assign debug_o.m_axi_awid = cpu_axi_req.aw.id;
  assign debug_o.m_axi_awaddr = cpu_axi_req.aw.addr;
  assign debug_o.m_axi_awlen = cpu_axi_req.aw.len;
  assign debug_o.m_axi_awsize = cpu_axi_req.aw.size;
  assign debug_o.m_axi_awburst = cpu_axi_req.aw.burst;
  assign debug_o.m_axi_awvalid = cpu_axi_req.aw_valid;
  assign debug_o.m_axi_awready = cpu_axi_resp.aw_ready;
  assign debug_o.m_axi_wdata = cpu_axi_req.w.data;
  assign debug_o.m_axi_wstrb = cpu_axi_req.w.strb;
  assign debug_o.m_axi_wlast = cpu_axi_req.w.last;
  assign debug_o.m_axi_wvalid = cpu_axi_req.w_valid;
  assign debug_o.m_axi_wready = cpu_axi_resp.w_ready;
  assign debug_o.m_axi_bid = cpu_axi_resp.b.id;
  assign debug_o.m_axi_bresp = cpu_axi_resp.b.resp;
  assign debug_o.m_axi_bvalid = cpu_axi_resp.b_valid;
  assign debug_o.m_axi_bready = cpu_axi_req.b_ready;
  assign debug_o.m_axi_arid = cpu_axi_req.ar.id;
  assign debug_o.m_axi_araddr = cpu_axi_req.ar.addr;
  assign debug_o.m_axi_arlen = cpu_axi_req.ar.len;
  assign debug_o.m_axi_arsize = cpu_axi_req.ar.size;
  assign debug_o.m_axi_arburst = cpu_axi_req.ar.burst;
  assign debug_o.m_axi_arvalid = cpu_axi_req.ar_valid;
  assign debug_o.m_axi_arready = cpu_axi_resp.ar_ready;
  assign debug_o.m_axi_rid = cpu_axi_resp.r.id;
  assign debug_o.m_axi_rdata = cpu_axi_resp.r.data;
  assign debug_o.m_axi_rresp = cpu_axi_resp.r.resp;
  assign debug_o.m_axi_rlast = cpu_axi_resp.r.last;
  assign debug_o.m_axi_rvalid = cpu_axi_resp.r_valid;
  assign debug_o.m_axi_rready = cpu_axi_req.r_ready;

  assign debug_o.PCM = dbg_pc;
  assign debug_o.InstrM = dbg_instr;
  assign debug_o.InstrValidM = dbg_retire;
  assign debug_o.StallM = 1'b0;
  assign debug_o.FlushM = 1'b0;
  assign debug_o.TrapM = dbg_trap;

  assign debug_o.dbg_pcf = '0;
  assign debug_o.dbg_pcd = '0;
  assign debug_o.dbg_icache_instr_f = '0;
  assign debug_o.dbg_instr_raw_f = '0;
  assign debug_o.dbg_postspill_instr_raw_f = '0;
  assign debug_o.dbg_instr_raw_d = '0;
  assign debug_o.dbg_instr_d = '0;
  assign debug_o.dbg_icache_miss_f = '0;
  assign debug_o.dbg_icache_stall_f = '0;
  assign debug_o.dbg_cacheable_f = '0;
  assign debug_o.dbg_load_misaligned_fault_m = '0;
  assign debug_o.dbg_load_access_fault_m = '0;
  assign debug_o.dbg_load_page_fault_m = '0;
  assign debug_o.dbg_store_amo_misaligned_fault_m = '0;
  assign debug_o.dbg_store_amo_access_fault_m = '0;
  assign debug_o.dbg_store_amo_page_fault_m = '0;
  assign debug_o.dbg_instr_misaligned_fault_m = '0;
  assign debug_o.dbg_instr_access_fault_m = '0;
  assign debug_o.dbg_instr_page_fault_m = '0;
  assign debug_o.dbg_trap_cause_m = '0;
  assign debug_o.dbg_trap_exception_m = '0;
  assign debug_o.dbg_trap_interrupt_m = '0;
  assign debug_o.dbg_trap_epc_m = '0;
  assign debug_o.dbg_trap_vector_m = '0;
  assign debug_o.dbg_trap_tval_src_m = '0;
  assign debug_o.dbg_gpr_ra = '0;
  assign debug_o.dbg_gpr_sp = '0;
  assign debug_o.dbg_gpr_s1 = '0;
  assign debug_o.dbg_gpr_a0 = '0;
  assign debug_o.dbg_gpr_a1 = '0;
  assign debug_o.dbg_gpr_a2 = '0;
  assign debug_o.dbg_gpr_s2 = '0;
  assign debug_o.dbg_gpr_s3 = '0;
  assign debug_o.dbg_gpr_s4 = '0;
  assign debug_o.dbg_gpr_result_w = '0;
  assign debug_o.dbg_gpr_regwrite_w = '0;
  assign debug_o.dbg_gpr_rd_w = '0;

endmodule
