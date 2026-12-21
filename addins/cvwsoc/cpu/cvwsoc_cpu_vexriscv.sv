// VexriscvCVWSoC wrapper for the CVWSoC CPU AXI port.
//
// The core has independent AXI instruction and data master ports.  The AXI
// mux extends their one-bit IDs with the source-port index before presenting
// the shared CPU AXI port.
`include "axi/typedef.svh"

module cvwsoc_cpu_vexriscv import cvw::*; #(
  parameter cvw_t P,
  parameter type debug_t = logic,
  parameter int unsigned AXI_ID_W = 2,
  parameter type axi_req_t = logic,
  parameter type axi_resp_t = logic
) (
  output debug_t debug_o,
  input logic clk_i, rst_ni,
  input logic [63:0] mtime_i,
  input logic mtip_i, msip_i, meip_i, seip_i,
  input logic external_stall_i,
  output axi_req_t axi_req_o,
  input axi_resp_t axi_resp_i
);

  typedef logic [31:0] addr_t;
  typedef logic [0:0]  vex_id_t;
  typedef logic [AXI_ID_W-1:0] axi_id_t;
  typedef logic [P.AHBW-1:0] data_t;
  typedef logic [P.AHBW/8-1:0] strb_t;
  typedef logic        user_t;
  `AXI_TYPEDEF_ALL(vex_axi, addr_t, vex_id_t, data_t, strb_t, user_t)
  `AXI_TYPEDEF_ALL(cpu_axi, addr_t, axi_id_t, data_t, strb_t, user_t)

  logic reset;
  logic debug_reset_out;
  logic jtag_tdo;

  vex_axi_req_t  [1:0] vex_axi_req;
  vex_axi_resp_t [1:0] vex_axi_resp;
  cpu_axi_req_t        cpu_axi_req;
  cpu_axi_resp_t       cpu_axi_resp;

  // Instruction AXI master.
  logic i_arvalid, i_arready, i_rvalid, i_rready, i_rlast;
  logic [31:0] i_araddr;
  data_t i_rdata;
  logic i_arid, i_rid, i_arlock;
  logic [3:0] i_arregion, i_arcache, i_arqos;
  logic [7:0] i_arlen;
  logic [2:0] i_arsize, i_arprot;
  logic [1:0] i_arburst, i_rresp;

  // Data AXI master.
  logic d_awvalid, d_awready, d_wvalid, d_wready, d_wlast;
  logic d_bvalid, d_bready, d_arvalid, d_arready, d_rvalid, d_rready, d_rlast;
  logic [31:0] d_awaddr, d_araddr;
  data_t d_wdata, d_rdata;
  logic d_awid, d_bid, d_arid, d_rid, d_awlock, d_arlock;
  logic [7:0] d_awlen, d_arlen;
  logic [3:0] d_awregion, d_awcache, d_awqos, d_arregion, d_arcache, d_arqos;
  logic [2:0] d_awsize, d_awprot, d_arsize, d_arprot;
  logic [1:0] d_awburst, d_bresp, d_arburst, d_rresp;
  strb_t d_wstrb;

  assign reset = ~rst_ni;

  initial begin
    if (P.AHBW != 32 && P.AHBW != 64)
      $fatal(1, "VexRiscv requires a 32-bit or 64-bit AXI bus");
    if (AXI_ID_W < 2) $fatal(1, "VexriscvCVWSoC requires AXI_ID_W >= 2");
  end

  VexriscvCVWSoC core (
    // The generated core exposes a debug command bus, not JTAG pins. Keep
    // the unused command interface idle so it cannot inject CPU operations.
    .debug_bus_cmd_valid(1'b0),
    .debug_bus_cmd_ready(),
    .debug_bus_cmd_payload_wr(1'b0),
    .debug_bus_cmd_payload_address(8'b0),
    .debug_bus_cmd_payload_data(32'b0),
    .debug_bus_rsp_data(),
    .debug_resetOut(debug_reset_out),
    .timerInterrupt(mtip_i),
    .externalInterrupt(meip_i),
    .softwareInterrupt(msip_i),
    .externalInterruptS(seip_i),
    .utime(mtime_i),
    .iBusAxi_arvalid(i_arvalid), .iBusAxi_arready(i_arready),
    .iBusAxi_araddr(i_araddr), .iBusAxi_arid(i_arid), .iBusAxi_arregion(i_arregion),
    .iBusAxi_arlen(i_arlen), .iBusAxi_arsize(i_arsize), .iBusAxi_arburst(i_arburst),
    .iBusAxi_arlock(i_arlock), .iBusAxi_arcache(i_arcache), .iBusAxi_arqos(i_arqos),
    .iBusAxi_arprot(i_arprot), .iBusAxi_rvalid(i_rvalid), .iBusAxi_rready(i_rready),
    .iBusAxi_rdata(i_rdata), .iBusAxi_rid(i_rid), .iBusAxi_rresp(i_rresp),
    .iBusAxi_rlast(i_rlast),
    .dBusAxi_awvalid(d_awvalid), .dBusAxi_awready(d_awready),
    .dBusAxi_awaddr(d_awaddr), .dBusAxi_awid(d_awid), .dBusAxi_awregion(d_awregion),
    .dBusAxi_awlen(d_awlen), .dBusAxi_awsize(d_awsize), .dBusAxi_awburst(d_awburst),
    .dBusAxi_awlock(d_awlock), .dBusAxi_awcache(d_awcache), .dBusAxi_awqos(d_awqos),
    .dBusAxi_awprot(d_awprot), .dBusAxi_wvalid(d_wvalid), .dBusAxi_wready(d_wready),
    .dBusAxi_wdata(d_wdata), .dBusAxi_wstrb(d_wstrb), .dBusAxi_wlast(d_wlast),
    .dBusAxi_bvalid(d_bvalid), .dBusAxi_bready(d_bready), .dBusAxi_bid(d_bid),
    .dBusAxi_bresp(d_bresp), .dBusAxi_arvalid(d_arvalid), .dBusAxi_arready(d_arready),
    .dBusAxi_araddr(d_araddr), .dBusAxi_arid(d_arid), .dBusAxi_arregion(d_arregion),
    .dBusAxi_arlen(d_arlen), .dBusAxi_arsize(d_arsize), .dBusAxi_arburst(d_arburst),
    .dBusAxi_arlock(d_arlock), .dBusAxi_arcache(d_arcache), .dBusAxi_arqos(d_arqos),
    .dBusAxi_arprot(d_arprot), .dBusAxi_rvalid(d_rvalid), .dBusAxi_rready(d_rready),
    .dBusAxi_rdata(d_rdata), .dBusAxi_rid(d_rid), .dBusAxi_rresp(d_rresp),
    .dBusAxi_rlast(d_rlast),
    //.jtag_tms(1'b0), .jtag_tdi(1'b0), .jtag_tdo(jtag_tdo), .jtag_tck(1'b0),
    // The debug plugin has its own reset and can halt instruction fetch.
    // Its command bus is unused, so reset it with the CPU rather than leaving
    // its halt/step state uninitialized (which synthesis may fold to HALT).
    .clk(clk_i),
    .reset(reset),
    .debugReset(reset)
  );

  // The instruction master is read-only; unused write fields stay at zero.
  always_comb begin
    vex_axi_req = '{default:'0};
    vex_axi_req[0].ar = '{id:i_arid, addr:i_araddr, len:i_arlen, size:i_arsize,
                          burst:i_arburst, lock:i_arlock, cache:i_arcache,
                          prot:i_arprot, qos:i_arqos, region:i_arregion, user:'0};
    vex_axi_req[0].ar_valid = i_arvalid;
    vex_axi_req[0].r_ready = i_rready;

    vex_axi_req[1].aw = '{id:d_awid, addr:d_awaddr, len:d_awlen, size:d_awsize,
                          burst:d_awburst, lock:d_awlock, cache:d_awcache,
                          prot:d_awprot, qos:d_awqos, region:d_awregion, atop:'0, user:'0};
    vex_axi_req[1].aw_valid = d_awvalid;
    vex_axi_req[1].w = '{data:d_wdata, strb:d_wstrb, last:d_wlast, user:'0};
    vex_axi_req[1].w_valid = d_wvalid;
    vex_axi_req[1].b_ready = d_bready;
    vex_axi_req[1].ar = '{id:d_arid, addr:d_araddr, len:d_arlen, size:d_arsize,
                          burst:d_arburst, lock:d_arlock, cache:d_arcache,
                          prot:d_arprot, qos:d_arqos, region:d_arregion, user:'0};
    vex_axi_req[1].ar_valid = d_arvalid;
    vex_axi_req[1].r_ready = d_rready;

    i_arready = vex_axi_resp[0].ar_ready;
    i_rvalid = vex_axi_resp[0].r_valid;
    i_rdata = vex_axi_resp[0].r.data;
    i_rid = vex_axi_resp[0].r.id;
    i_rresp = vex_axi_resp[0].r.resp;
    i_rlast = vex_axi_resp[0].r.last;

    d_awready = vex_axi_resp[1].aw_ready;
    d_wready = vex_axi_resp[1].w_ready;
    d_bvalid = vex_axi_resp[1].b_valid;
    d_bid = vex_axi_resp[1].b.id;
    d_bresp = vex_axi_resp[1].b.resp;
    d_arready = vex_axi_resp[1].ar_ready;
    d_rvalid = vex_axi_resp[1].r_valid;
    d_rdata = vex_axi_resp[1].r.data;
    d_rid = vex_axi_resp[1].r.id;
    d_rresp = vex_axi_resp[1].r.resp;
    d_rlast = vex_axi_resp[1].r.last;

    axi_req_o = '0;
    axi_req_o.aw = '{id:cpu_axi_req.aw.id, addr:cpu_axi_req.aw.addr, len:cpu_axi_req.aw.len,
                    size:cpu_axi_req.aw.size, burst:cpu_axi_req.aw.burst, lock:cpu_axi_req.aw.lock,
                    cache:cpu_axi_req.aw.cache, prot:cpu_axi_req.aw.prot, qos:cpu_axi_req.aw.qos,
                    region:cpu_axi_req.aw.region, atop:cpu_axi_req.aw.atop, user:'0};
    axi_req_o.aw_valid = cpu_axi_req.aw_valid;
    axi_req_o.w = '{data:cpu_axi_req.w.data, strb:cpu_axi_req.w.strb,
                   last:cpu_axi_req.w.last, user:'0};
    axi_req_o.w_valid = cpu_axi_req.w_valid;
    axi_req_o.b_ready = cpu_axi_req.b_ready;
    axi_req_o.ar = '{id:cpu_axi_req.ar.id, addr:cpu_axi_req.ar.addr, len:cpu_axi_req.ar.len,
                    size:cpu_axi_req.ar.size, burst:cpu_axi_req.ar.burst, lock:cpu_axi_req.ar.lock,
                    cache:cpu_axi_req.ar.cache, prot:cpu_axi_req.ar.prot, qos:cpu_axi_req.ar.qos,
                    region:cpu_axi_req.ar.region, user:'0};
    axi_req_o.ar_valid = cpu_axi_req.ar_valid;
    axi_req_o.r_ready = cpu_axi_req.r_ready;

    cpu_axi_resp = '0;
    cpu_axi_resp.aw_ready = axi_resp_i.aw_ready;
    cpu_axi_resp.w_ready = axi_resp_i.w_ready;
    cpu_axi_resp.b_valid = axi_resp_i.b_valid;
    cpu_axi_resp.b = '{id:axi_resp_i.b.id, resp:axi_resp_i.b.resp, user:'0};
    cpu_axi_resp.ar_ready = axi_resp_i.ar_ready;
    cpu_axi_resp.r_valid = axi_resp_i.r_valid;
    cpu_axi_resp.r = '{id:axi_resp_i.r.id, data:axi_resp_i.r.data,
                      resp:axi_resp_i.r.resp, last:axi_resp_i.r.last, user:'0};
  end

  axi_mux #(
    .SlvAxiIDWidth(1),
    .slv_aw_chan_t(vex_axi_aw_chan_t), .mst_aw_chan_t(cpu_axi_aw_chan_t),
    .w_chan_t(vex_axi_w_chan_t),
    .slv_b_chan_t(vex_axi_b_chan_t), .mst_b_chan_t(cpu_axi_b_chan_t),
    .slv_ar_chan_t(vex_axi_ar_chan_t), .mst_ar_chan_t(cpu_axi_ar_chan_t),
    .slv_r_chan_t(vex_axi_r_chan_t),
    .slv_req_t(vex_axi_req_t), .slv_resp_t(vex_axi_resp_t),
    .mst_r_chan_t(cpu_axi_r_chan_t),
    .mst_req_t(cpu_axi_req_t), .mst_resp_t(cpu_axi_resp_t),
    .NoSlvPorts(2), .MaxWTrans(8)
  ) axi_i_d_mux (
    .clk_i(clk_i), .rst_ni(rst_ni), .test_i(1'b0),
    .slv_reqs_i(vex_axi_req), .slv_resps_o(vex_axi_resp),
    .mst_req_o(cpu_axi_req), .mst_resp_i(cpu_axi_resp)
  );

  // CPU-specific probes stay with the implementation whose hierarchy they inspect.


  // VexriscvCVWSoC is AXI-native and has no AHB debug port.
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

  // Map the generated VexRiscv pipeline's memory stage onto the existing
  // CPU debug convention.  These signals are retained by mark_debug above
  // and are consequently available in the FPGA ILA just as for Wally.
  assign debug_o.PCM         = core.memory_PC;
  assign debug_o.InstrM      = core.memory_INSTRUCTION;
  assign debug_o.InstrValidM = core.memory_arbitration_isValid;
  assign debug_o.StallM      = core.memory_arbitration_isStuck;
  assign debug_o.FlushM      = core.memory_arbitration_isFlushed;
  assign debug_o.TrapM       = core.CsrPlugin_exceptionPortCtrl_exceptionValids_memory;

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
