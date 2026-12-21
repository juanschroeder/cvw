`include "axi/typedef.svh"

module cvwsoc_cpu
  import cvw::*;
  import cvwsoc_pkg::*;
#(
  parameter cvwsoc_cfg_t C,
  parameter int unsigned DmaIdWidth = 4,
  parameter type dma_req_t = logic,
  parameter type dma_resp_t = logic,
  parameter type manager_req_t = logic,
  parameter type manager_resp_t = logic,
  parameter int unsigned AXI_ID_W = 2,
  parameter type cpu_axi_req_t = logic,
  parameter type cpu_axi_resp_t = logic,
  parameter bit CLINT_SINGLE_BEAT = 0
) (
  input logic clk_i,
  input logic rst_ni,
  input logic time_clk_i,
  input logic [C.NumCores-1:0] meip_i,
  input logic [C.NumCores-1:0] seip_i,
  input logic external_stall_i,
  input logic bus_clk_i = 1'b0,
  input logic bus_rst_ni = 1'b0,
  input dma_req_t dma_req_i = '0,
  output dma_resp_t dma_resp_o,
  output manager_req_t manager_req_o,
  input manager_resp_t manager_resp_i = '0,
  output logic dma_fault_o,
  input logic dma_retry_i = 1'b0,
  output cpu_axi_req_t axi_req_o,
  input cpu_axi_resp_t axi_resp_i
);

  localparam cvw_t P = C.wally;
  typedef logic [31:0] addr_t;
  typedef logic [AXI_ID_W-1:0] id_t;
  typedef logic [P.AHBW-1:0] data_t;
  typedef logic [P.AHBW/8-1:0] strb_t;
  typedef logic user_t;
  `AXI_TYPEDEF_ALL(cpu_int, addr_t, id_t, data_t, strb_t, user_t)
  cpu_int_req_t wally_req;
  cpu_int_resp_t wally_resp;
  logic [63:0] mtime;
  logic mtip, msip;

  logic meip_synced_i, seip_synced_i, external_stall_synced_i;

  // Debug signals
  (* mark_debug = "true" *) logic HSELEXT;
  (* mark_debug = "true" *) logic [P.PA_BITS-1:0] HADDR;
  (* mark_debug = "true" *) logic [P.AHBW-1:0] HWDATA, HRDATAEXT;
  (* mark_debug = "true" *) logic [P.AHBW/8-1:0] HWSTRB;
  (* mark_debug = "true" *) logic HWRITE, HREADY, HREADYEXT, HRESPEXT;
  (* mark_debug = "true" *) logic [2:0] HSIZE, HBURST;
  (* mark_debug = "true" *) logic [1:0] HTRANS;
  (* mark_debug = "true" *) logic hsel_axi, hready_axi;
  (* mark_debug = "true" *) logic [3:0] HPROT;

  
  localparam int ID_W = 2; //FIXME
  logic [ID_W-1:0] m_axi_awid, m_axi_bid, m_axi_arid, m_axi_rid;
  logic [31:0] m_axi_awaddr, m_axi_araddr;
  logic [7:0] m_axi_awlen, m_axi_arlen;
  logic [2:0] m_axi_awsize, m_axi_arsize;
  logic [1:0] m_axi_awburst, m_axi_arburst, m_axi_bresp, m_axi_rresp;
  logic m_axi_awvalid, m_axi_awready, m_axi_wlast, m_axi_wvalid, m_axi_wready;
  logic m_axi_bvalid, m_axi_bready, m_axi_arvalid, m_axi_arready;
  logic m_axi_rlast, m_axi_rvalid, m_axi_rready;
  logic [P.AHBW-1:0] m_axi_wdata, m_axi_rdata;
  logic [P.AHBW/8-1:0] m_axi_wstrb;

  (* mark_debug = "true" *) logic [P.XLEN-1:0] PCM;
  (* mark_debug = "true" *) logic InstrValidM, TrapM, StallM, FlushM;
  (* mark_debug = "true" *) logic [31:0] InstrM;
  // IFU/cache observation: distinguishes a bad AXI refill from corruption
  // introduced while selecting, spilling, or decoding a cached instruction.
  logic [P.XLEN-1:0] dbg_pcf, dbg_pcd;
  logic [31:0] dbg_icache_instr_f, dbg_instr_raw_f, dbg_postspill_instr_raw_f;
  logic [31:0] dbg_instr_raw_d, dbg_instr_d;
  logic dbg_icache_miss_f, dbg_icache_stall_f, dbg_cacheable_f;
  logic dbg_load_misaligned_fault_m, dbg_load_access_fault_m, dbg_load_page_fault_m;
  logic dbg_store_amo_misaligned_fault_m, dbg_store_amo_access_fault_m, dbg_store_amo_page_fault_m;
  logic dbg_instr_misaligned_fault_m, dbg_instr_access_fault_m, dbg_instr_page_fault_m;
  logic [3:0] dbg_trap_cause_m;
  logic dbg_trap_exception_m, dbg_trap_interrupt_m;
  logic [P.XLEN-1:0] dbg_trap_epc_m, dbg_trap_vector_m, dbg_trap_tval_src_m;
  logic [P.XLEN-1:0] dbg_gpr_ra, dbg_gpr_sp, dbg_gpr_s1, dbg_gpr_a0, dbg_gpr_a1, dbg_gpr_a2;
  logic [P.XLEN-1:0] dbg_gpr_s2, dbg_gpr_s3, dbg_gpr_s4, dbg_gpr_result_w;
  logic dbg_gpr_regwrite_w;
  logic [4:0] dbg_gpr_rd_w;



  // Keep probes local: Verilator links hierarchy before pruning inactive CPU
  // branches, whose upstream implementations are deliberately not compiled together.
  typedef struct packed {
    logic  HSELEXT;
    logic [P.PA_BITS-1:0] HADDR;
    logic [P.AHBW-1:0] HWDATA, HRDATAEXT;
    logic [P.AHBW/8-1:0] HWSTRB;
    logic  HWRITE, HREADY, HREADYEXT, HRESPEXT;
    logic [2:0] HSIZE, HBURST;
    logic [1:0] HTRANS;
    logic  hsel_axi, hready_axi;
    logic [3:0] HPROT;
    logic [ID_W-1:0] m_axi_awid, m_axi_bid, m_axi_arid, m_axi_rid;
    logic [31:0] m_axi_awaddr, m_axi_araddr;
    logic [7:0] m_axi_awlen, m_axi_arlen;
    logic [2:0] m_axi_awsize, m_axi_arsize;
    logic [1:0] m_axi_awburst, m_axi_arburst, m_axi_bresp, m_axi_rresp;
    logic  m_axi_awvalid, m_axi_awready, m_axi_wlast, m_axi_wvalid, m_axi_wready;
    logic  m_axi_bvalid, m_axi_bready, m_axi_arvalid, m_axi_arready;
    logic  m_axi_rlast, m_axi_rvalid, m_axi_rready;
    logic [P.AHBW-1:0] m_axi_wdata, m_axi_rdata;
    logic [P.AHBW/8-1:0] m_axi_wstrb;
    logic [P.XLEN-1:0] PCM;
    logic  InstrValidM, TrapM, StallM, FlushM;
    logic [31:0] InstrM;
    logic [P.XLEN-1:0] dbg_pcf, dbg_pcd;
    logic [31:0] dbg_icache_instr_f, dbg_instr_raw_f, dbg_postspill_instr_raw_f;
    logic [31:0] dbg_instr_raw_d, dbg_instr_d;
    logic  dbg_icache_miss_f, dbg_icache_stall_f, dbg_cacheable_f;
    logic  dbg_load_misaligned_fault_m, dbg_load_access_fault_m, dbg_load_page_fault_m;
    logic  dbg_store_amo_misaligned_fault_m, dbg_store_amo_access_fault_m, dbg_store_amo_page_fault_m;
    logic  dbg_instr_misaligned_fault_m, dbg_instr_access_fault_m, dbg_instr_page_fault_m;
    logic [3:0] dbg_trap_cause_m;
    logic  dbg_trap_exception_m, dbg_trap_interrupt_m;
    logic [P.XLEN-1:0] dbg_trap_epc_m, dbg_trap_vector_m, dbg_trap_tval_src_m;
    logic [P.XLEN-1:0] dbg_gpr_ra, dbg_gpr_sp, dbg_gpr_s1, dbg_gpr_a0, dbg_gpr_a1, dbg_gpr_a2;
    logic [P.XLEN-1:0] dbg_gpr_s2, dbg_gpr_s3, dbg_gpr_s4, dbg_gpr_result_w;
    logic  dbg_gpr_regwrite_w;
    logic [4:0] dbg_gpr_rd_w;
  } cpu_debug_t;
  cpu_debug_t cpu_debug;

  assign HSELEXT = cpu_debug.HSELEXT;
  assign HADDR = cpu_debug.HADDR;
  assign HWDATA = cpu_debug.HWDATA;
  assign HRDATAEXT = cpu_debug.HRDATAEXT;
  assign HWSTRB = cpu_debug.HWSTRB;
  assign HWRITE = cpu_debug.HWRITE;
  assign HREADY = cpu_debug.HREADY;
  assign HREADYEXT = cpu_debug.HREADYEXT;
  assign HRESPEXT = cpu_debug.HRESPEXT;
  assign HSIZE = cpu_debug.HSIZE;
  assign HBURST = cpu_debug.HBURST;
  assign HTRANS = cpu_debug.HTRANS;
  assign hsel_axi = cpu_debug.hsel_axi;
  assign hready_axi = cpu_debug.hready_axi;
  assign HPROT = cpu_debug.HPROT;
  assign m_axi_awid = cpu_debug.m_axi_awid;
  assign m_axi_bid = cpu_debug.m_axi_bid;
  assign m_axi_arid = cpu_debug.m_axi_arid;
  assign m_axi_rid = cpu_debug.m_axi_rid;
  assign m_axi_awaddr = cpu_debug.m_axi_awaddr;
  assign m_axi_araddr = cpu_debug.m_axi_araddr;
  assign m_axi_awlen = cpu_debug.m_axi_awlen;
  assign m_axi_arlen = cpu_debug.m_axi_arlen;
  assign m_axi_awsize = cpu_debug.m_axi_awsize;
  assign m_axi_arsize = cpu_debug.m_axi_arsize;
  assign m_axi_awburst = cpu_debug.m_axi_awburst;
  assign m_axi_arburst = cpu_debug.m_axi_arburst;
  assign m_axi_bresp = cpu_debug.m_axi_bresp;
  assign m_axi_rresp = cpu_debug.m_axi_rresp;
  assign m_axi_awvalid = cpu_debug.m_axi_awvalid;
  assign m_axi_awready = cpu_debug.m_axi_awready;
  assign m_axi_wlast = cpu_debug.m_axi_wlast;
  assign m_axi_wvalid = cpu_debug.m_axi_wvalid;
  assign m_axi_wready = cpu_debug.m_axi_wready;
  assign m_axi_bvalid = cpu_debug.m_axi_bvalid;
  assign m_axi_bready = cpu_debug.m_axi_bready;
  assign m_axi_arvalid = cpu_debug.m_axi_arvalid;
  assign m_axi_arready = cpu_debug.m_axi_arready;
  assign m_axi_rlast = cpu_debug.m_axi_rlast;
  assign m_axi_rvalid = cpu_debug.m_axi_rvalid;
  assign m_axi_rready = cpu_debug.m_axi_rready;
  assign m_axi_wdata = cpu_debug.m_axi_wdata;
  assign m_axi_rdata = cpu_debug.m_axi_rdata;
  assign m_axi_wstrb = cpu_debug.m_axi_wstrb;
  assign PCM = cpu_debug.PCM;
  assign InstrValidM = cpu_debug.InstrValidM;
  assign TrapM = cpu_debug.TrapM;
  assign StallM = cpu_debug.StallM;
  assign FlushM = cpu_debug.FlushM;
  assign InstrM = cpu_debug.InstrM;
  assign dbg_pcf = cpu_debug.dbg_pcf;
  assign dbg_pcd = cpu_debug.dbg_pcd;
  assign dbg_icache_instr_f = cpu_debug.dbg_icache_instr_f;
  assign dbg_instr_raw_f = cpu_debug.dbg_instr_raw_f;
  assign dbg_postspill_instr_raw_f = cpu_debug.dbg_postspill_instr_raw_f;
  assign dbg_instr_raw_d = cpu_debug.dbg_instr_raw_d;
  assign dbg_instr_d = cpu_debug.dbg_instr_d;
  assign dbg_icache_miss_f = cpu_debug.dbg_icache_miss_f;
  assign dbg_icache_stall_f = cpu_debug.dbg_icache_stall_f;
  assign dbg_cacheable_f = cpu_debug.dbg_cacheable_f;
  assign dbg_load_misaligned_fault_m = cpu_debug.dbg_load_misaligned_fault_m;
  assign dbg_load_access_fault_m = cpu_debug.dbg_load_access_fault_m;
  assign dbg_load_page_fault_m = cpu_debug.dbg_load_page_fault_m;
  assign dbg_store_amo_misaligned_fault_m = cpu_debug.dbg_store_amo_misaligned_fault_m;
  assign dbg_store_amo_access_fault_m = cpu_debug.dbg_store_amo_access_fault_m;
  assign dbg_store_amo_page_fault_m = cpu_debug.dbg_store_amo_page_fault_m;
  assign dbg_instr_misaligned_fault_m = cpu_debug.dbg_instr_misaligned_fault_m;
  assign dbg_instr_access_fault_m = cpu_debug.dbg_instr_access_fault_m;
  assign dbg_instr_page_fault_m = cpu_debug.dbg_instr_page_fault_m;
  assign dbg_trap_cause_m = cpu_debug.dbg_trap_cause_m;
  assign dbg_trap_exception_m = cpu_debug.dbg_trap_exception_m;
  assign dbg_trap_interrupt_m = cpu_debug.dbg_trap_interrupt_m;
  assign dbg_trap_epc_m = cpu_debug.dbg_trap_epc_m;
  assign dbg_trap_vector_m = cpu_debug.dbg_trap_vector_m;
  assign dbg_trap_tval_src_m = cpu_debug.dbg_trap_tval_src_m;
  assign dbg_gpr_ra = cpu_debug.dbg_gpr_ra;
  assign dbg_gpr_sp = cpu_debug.dbg_gpr_sp;
  assign dbg_gpr_s1 = cpu_debug.dbg_gpr_s1;
  assign dbg_gpr_a0 = cpu_debug.dbg_gpr_a0;
  assign dbg_gpr_a1 = cpu_debug.dbg_gpr_a1;
  assign dbg_gpr_a2 = cpu_debug.dbg_gpr_a2;
  assign dbg_gpr_s2 = cpu_debug.dbg_gpr_s2;
  assign dbg_gpr_s3 = cpu_debug.dbg_gpr_s3;
  assign dbg_gpr_s4 = cpu_debug.dbg_gpr_s4;
  assign dbg_gpr_result_w = cpu_debug.dbg_gpr_result_w;
  assign dbg_gpr_regwrite_w = cpu_debug.dbg_gpr_regwrite_w;
  assign dbg_gpr_rd_w = cpu_debug.dbg_gpr_rd_w;

  if (C.cpu == CVWSOC_CPU_CVA6MC || C.cpu == CVWSOC_CPU_CVA6SPMC) begin : gen_cpu_cva6mc
    assign axi_req_o = '0;

    cvwsoc_cpu_cva6mc #(
      .C(C),
      .debug_t(cpu_debug_t),
      .DmaIdWidth(DmaIdWidth),
      .dma_req_t(dma_req_t),
      .dma_resp_t(dma_resp_t),
      .manager_req_t(manager_req_t),
      .manager_resp_t(manager_resp_t)
    ) cluster (
      .debug_o(cpu_debug),
      .clk_i,
      .rst_ni,
      .bus_clk_i,
      .bus_rst_ni,
      .meip_i,
      .seip_i,
      .dma_req_i,
      .dma_resp_o,
      .manager_req_o,
      .manager_resp_i,
      .dma_fault_o,
      .dma_retry_i
    );

  end

  else if (C.cpu == CVWSOC_CPU_WALLY) begin : gen_cpu

    cvwsoc_cpu_wally #(
        .P(P),
        .debug_t(cpu_debug_t),
        .AXI_ID_W(AXI_ID_W),
        .axi_req_t(cpu_int_req_t),
        .axi_resp_t(cpu_int_resp_t)
    )  wally (
        .debug_o(cpu_debug),
        .clk_i, 
        .rst_ni,
        .mtime_i(mtime),
        .mtip_i(mtip),
        .msip_i(msip),
        .meip_i(meip_synced_i),
        .seip_i(seip_synced_i),
        .external_stall_i(external_stall_synced_i), 
        .axi_req_o(wally_req),
        .axi_resp_i(wally_resp) );

  end else if (C.cpu == CVWSOC_CPU_VEXRISCV) begin : gen_cpu_vexriscv

    cvwsoc_cpu_vexriscv #(
        .P(P),
        .debug_t(cpu_debug_t),
        .AXI_ID_W(AXI_ID_W),
        .axi_req_t(cpu_int_req_t),
        .axi_resp_t(cpu_int_resp_t)
    ) vexriscv (
        .debug_o(cpu_debug),
        .clk_i,
        .rst_ni,
        .mtime_i(mtime),
        .mtip_i(mtip),
        .msip_i(msip),
        .meip_i(meip_synced_i),
        .seip_i(seip_synced_i),
        .external_stall_i(external_stall_synced_i),
        .axi_req_o(wally_req),
        .axi_resp_i(wally_resp) );

  end else if (C.cpu == CVWSOC_CPU_VEXIIRISCV) begin : gen_cpu_vexiiriscv

    cvwsoc_cpu_vexiiriscv #(
        .P(P),
        .debug_t(cpu_debug_t),
        .AXI_ID_W(AXI_ID_W),
        .axi_req_t(cpu_int_req_t),
        .axi_resp_t(cpu_int_resp_t)
    ) vexiiriscv (
        .debug_o(cpu_debug),
        .clk_i,
        .rst_ni,
        .mtime_i(mtime),
        .mtip_i(mtip),
        .msip_i(msip),
        .meip_i(meip_synced_i),
        .seip_i(seip_synced_i),
        .external_stall_i(external_stall_synced_i),
        .axi_req_o(wally_req),
        .axi_resp_i(wally_resp) );

  end else if (C.cpu == CVWSOC_CPU_NAXRISCV) begin : gen_cpu_naxriscv

    cvwsoc_cpu_naxriscv #(
        .P(P),
        .debug_t(cpu_debug_t),
        .AXI_ID_W(AXI_ID_W),
        .axi_req_t(cpu_int_req_t),
        .axi_resp_t(cpu_int_resp_t)
    ) naxriscv (
        .debug_o(cpu_debug),
        .clk_i,
        .rst_ni,
        .mtime_i(mtime),
        .mtip_i(mtip),
        .msip_i(msip),
        .meip_i(meip_synced_i),
        .seip_i(seip_synced_i),
        .external_stall_i(external_stall_synced_i),
        .axi_req_o(wally_req),
        .axi_resp_i(wally_resp)
    );

  end else begin : gen_cpu_cva6

    cvwsoc_cpu_cva6 #(
        .P(P),
        .debug_t(cpu_debug_t),
        .C(C),
        .AXI_ID_W(AXI_ID_W),
        .axi_req_t(cpu_int_req_t),
        .axi_resp_t(cpu_int_resp_t)
    )  wally (
        .debug_o(cpu_debug),
        .clk_i, 
        .rst_ni,
        .mtime_i(mtime),
        .mtip_i(mtip),
        .msip_i(msip),
        .meip_i(meip_synced_i),
        .seip_i(seip_synced_i),
        .external_stall_i(external_stall_synced_i), 
        .axi_req_o(wally_req),
        .axi_resp_i(wally_resp) );

  end

  if (!cvwsoc_cpu_is_multicore(C.cpu)) begin : gen_single_core_clint

    // CDC: PLIC signals.  PULP's sync preserves the two FFs as an ASYNC_REG chain
    sync #(.STAGES(2)) sync_meip (
      .clk_i, .rst_ni, .serial_i(meip_i[0]), .serial_o(meip_synced_i));
    sync #(.STAGES(2)) sync_seip (
      .clk_i, .rst_ni, .serial_i(seip_i[0]), .serial_o(seip_synced_i));
    sync #(.STAGES(2)) sync_ext_stall (
      .clk_i, .rst_ni, .serial_i(external_stall_i), .serial_o(external_stall_synced_i));

    assign manager_req_o = '0;
    assign dma_resp_o = '0;
    assign dma_fault_o = 1'b0;

    cvwsoc_clint #(
      .P(P),
      .ATOP_SUPPORT(C.bus.AtopsEnabled),
      .AXI_ID_W(AXI_ID_W),
      .SUPPORT_BURSTS(!CLINT_SINGLE_BEAT),
      .axi_req_t(cpu_int_req_t),
      .axi_resp_t(cpu_int_resp_t)
    ) clint (
      .clk_i,
      .rst_ni,
      .slv_req_i(wally_req),
      .slv_resp_o(wally_resp),
      .mst_req_o(axi_req_o),
      .mst_resp_i(axi_resp_i),
      .mtime_o(mtime),
      .mtip_o(mtip),
      .msip_o(msip)
    );
  end
endmodule
