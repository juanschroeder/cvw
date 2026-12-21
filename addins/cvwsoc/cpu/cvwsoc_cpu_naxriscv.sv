// Single-hart RV32GC/RV64GC NaxRiscv. Native TL-to-full-AXI converters,
// local cache-side atomics; no AXI ATOP/exclusive dependency.
`include "axi/typedef.svh"
module cvwsoc_cpu_naxriscv import cvw::*; #(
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
  localparam int unsigned NativeIdWidth = 2;
  localparam int unsigned MuxIdWidth = NativeIdWidth + $clog2(NumPorts);
  // DataCache.scala assigns D IDs 0/1 to writebacks and 2/3 to refills in
  // DataMemBusParameter.toTileLinkM2sParameters() and DataMemBus.toTilelink().
  // I and U have no native IDs. I read (1), D refills (2), U read (1);
  // D writebacks (2), U write (1).
  localparam int unsigned MaxReadIds = 4;
  localparam int unsigned MaxWriteIds = 3;
  localparam int unsigned MaxUniqueIds = (MaxReadIds > MaxWriteIds) ? MaxReadIds : MaxWriteIds;
  localparam int unsigned MaxTxnsPerId = 2;
  localparam int unsigned RetireLanes = 2;
  localparam int unsigned Sv39AddrWidth = 39;
  localparam int unsigned PcWidth = P.XLEN == 64 ? Sv39AddrWidth + 1 : P.XLEN;

  // axi_mux prepends the three-port source index to each two-bit native ID,
  // expanding the ID to four bits and keeping I/U IDs zero-extended.
  typedef logic [AddrWidth-1:0] addr_t;
  typedef logic [NativeIdWidth-1:0] native_id_t;
  typedef logic [MuxIdWidth-1:0] mux_id_t;
  typedef logic [DataWidth-1:0] data_t;
  typedef logic [StrbWidth-1:0] strb_t;
  typedef logic user_t;
  // The AXI structs use axi_pkg types for LEN, SIZE, BURST and other fields.
  `AXI_TYPEDEF_ALL(nax_axi, addr_t, native_id_t, data_t, strb_t, user_t)
  `AXI_TYPEDEF_ALL(mux_axi, addr_t, mux_id_t, data_t, strb_t, user_t)
  nax_axi_req_t [NumPorts-1:0] nax_req;
  nax_axi_resp_t [NumPorts-1:0] nax_resp;
  nax_axi_req_t [NumPorts-1:0] mux_port_req;
  nax_axi_resp_t [NumPorts-1:0] mux_port_resp;
  mux_axi_req_t mux_req;
  mux_axi_resp_t mux_resp;
  logic [RetireLanes-1:0] dbg_retire_mask;
  logic [RetireLanes-1:0][P.XLEN-1:0] dbg_pc_lanes;
  logic [PcWidth-1:0] retire_pc_0;
  logic [PcWidth-1:0] retire_pc_1;
  wire dbg_retire = |dbg_retire_mask;
  wire [P.XLEN-1:0] dbg_pc = dbg_retire_mask[0] ? dbg_pc_lanes[0] : dbg_pc_lanes[1];
  if (P.XLEN == 64) begin : gen_pc64
    assign dbg_pc_lanes[0] = {{(P.XLEN-Sv39AddrWidth){retire_pc_0[Sv39AddrWidth-1]}}, retire_pc_0[Sv39AddrWidth-1:0]};
    assign dbg_pc_lanes[1] = {{(P.XLEN-Sv39AddrWidth){retire_pc_1[Sv39AddrWidth-1]}}, retire_pc_1[Sv39AddrWidth-1:0]};
  end else begin : gen_pc32
    assign dbg_pc_lanes[0] = retire_pc_0;
    assign dbg_pc_lanes[1] = retire_pc_1;
  end
  initial begin
    if ((P.XLEN != 32 && P.XLEN != 64) || P.AHBW != 64 || AXI_ID_W < $clog2(MaxUniqueIds))
      $fatal(1, "NaxRiscv requires the RV32/RV64 W64 boundary and >=2 AXI ID bits");
    if (P.RESET_VECTOR != 64'h1000)
      $fatal(1, "NaxRiscv requires reset 0x1000");
  end
  // Both generated XLEN variants share the native AXI and control ports.
  if (P.XLEN == 64) begin : gen_rv64
    NaxRiscv64 core (
      .FpuWriteback_setup_unschedule(),
      .i_axi_arvalid(nax_req[InstrPort].ar_valid),
      .i_axi_arready(nax_resp[InstrPort].ar_ready),
      .i_axi_araddr(nax_req[InstrPort].ar.addr),
      .i_axi_arlen(nax_req[InstrPort].ar.len),
      .i_axi_arsize(nax_req[InstrPort].ar.size),
      .i_axi_arburst(nax_req[InstrPort].ar.burst),
      .i_axi_rvalid(nax_resp[InstrPort].r_valid),
      .i_axi_rready(nax_req[InstrPort].r_ready),
      .i_axi_rdata(nax_resp[InstrPort].r.data),
      .i_axi_rresp(nax_resp[InstrPort].r.resp),
      .i_axi_rlast(nax_resp[InstrPort].r.last),
      .d_axi_awvalid(nax_req[CachedPort].aw_valid),
      .d_axi_awready(nax_resp[CachedPort].aw_ready),
      .d_axi_awaddr(nax_req[CachedPort].aw.addr),
      .d_axi_awid(nax_req[CachedPort].aw.id),
      .d_axi_awlen(nax_req[CachedPort].aw.len),
      .d_axi_awsize(nax_req[CachedPort].aw.size),
      .d_axi_awburst(nax_req[CachedPort].aw.burst),
      .d_axi_awallStrb(),
      .d_axi_wvalid(nax_req[CachedPort].w_valid),
      .d_axi_wready(nax_resp[CachedPort].w_ready),
      .d_axi_wdata(nax_req[CachedPort].w.data),
      .d_axi_wstrb(nax_req[CachedPort].w.strb),
      .d_axi_wlast(nax_req[CachedPort].w.last),
      .d_axi_bvalid(nax_resp[CachedPort].b_valid),
      .d_axi_bready(nax_req[CachedPort].b_ready),
      .d_axi_bid(nax_resp[CachedPort].b.id),
      .d_axi_bresp(nax_resp[CachedPort].b.resp),
      .d_axi_arvalid(nax_req[CachedPort].ar_valid),
      .d_axi_arready(nax_resp[CachedPort].ar_ready),
      .d_axi_araddr(nax_req[CachedPort].ar.addr),
      .d_axi_arid(nax_req[CachedPort].ar.id),
      .d_axi_arlen(nax_req[CachedPort].ar.len),
      .d_axi_arsize(nax_req[CachedPort].ar.size),
      .d_axi_arburst(nax_req[CachedPort].ar.burst),
      .d_axi_rvalid(nax_resp[CachedPort].r_valid),
      .d_axi_rready(nax_req[CachedPort].r_ready),
      .d_axi_rdata(nax_resp[CachedPort].r.data),
      .d_axi_rid(nax_resp[CachedPort].r.id),
      .d_axi_rresp(nax_resp[CachedPort].r.resp),
      .d_axi_rlast(nax_resp[CachedPort].r.last),
      .u_axi_awvalid(nax_req[UncachedPort].aw_valid),
      .u_axi_awready(nax_resp[UncachedPort].aw_ready),
      .u_axi_awaddr(nax_req[UncachedPort].aw.addr),
      .u_axi_awlen(nax_req[UncachedPort].aw.len),
      .u_axi_awsize(nax_req[UncachedPort].aw.size),
      .u_axi_awburst(nax_req[UncachedPort].aw.burst),
      .u_axi_awallStrb(),
      .u_axi_wvalid(nax_req[UncachedPort].w_valid),
      .u_axi_wready(nax_resp[UncachedPort].w_ready),
      .u_axi_wdata(nax_req[UncachedPort].w.data),
      .u_axi_wstrb(nax_req[UncachedPort].w.strb),
      .u_axi_wlast(nax_req[UncachedPort].w.last),
      .u_axi_bvalid(nax_resp[UncachedPort].b_valid),
      .u_axi_bready(nax_req[UncachedPort].b_ready),
      .u_axi_bresp(nax_resp[UncachedPort].b.resp),
      .u_axi_arvalid(nax_req[UncachedPort].ar_valid),
      .u_axi_arready(nax_resp[UncachedPort].ar_ready),
      .u_axi_araddr(nax_req[UncachedPort].ar.addr),
      .u_axi_arlen(nax_req[UncachedPort].ar.len),
      .u_axi_arsize(nax_req[UncachedPort].ar.size),
      .u_axi_arburst(nax_req[UncachedPort].ar.burst),
      .u_axi_rvalid(nax_resp[UncachedPort].r_valid),
      .u_axi_rready(nax_req[UncachedPort].r_ready),
      .u_axi_rdata(nax_resp[UncachedPort].r.data),
      .u_axi_rresp(nax_resp[UncachedPort].r.resp),
      .u_axi_rlast(nax_resp[UncachedPort].r.last),
      .mtime(mtime_i),
      .msip(msip_i),
      .mtip(mtip_i),
      .meip(meip_i),
      .seip(seip_i),
      .logic_retire_mask(dbg_retire_mask),
      .logic_retire_rob_id(),
      .retire_pc_0(retire_pc_0),
      .retire_pc_1(retire_pc_1),
      .logic_trap_pending(),
      .clk(clk_i),
      .reset(~rst_ni)
    );
  end else begin : gen_rv32
    NaxRiscv32 core (
      .FpuWriteback_setup_unschedule(),
      .i_axi_arvalid(nax_req[InstrPort].ar_valid),
      .i_axi_arready(nax_resp[InstrPort].ar_ready),
      .i_axi_araddr(nax_req[InstrPort].ar.addr),
      .i_axi_arlen(nax_req[InstrPort].ar.len),
      .i_axi_arsize(nax_req[InstrPort].ar.size),
      .i_axi_arburst(nax_req[InstrPort].ar.burst),
      .i_axi_rvalid(nax_resp[InstrPort].r_valid),
      .i_axi_rready(nax_req[InstrPort].r_ready),
      .i_axi_rdata(nax_resp[InstrPort].r.data),
      .i_axi_rresp(nax_resp[InstrPort].r.resp),
      .i_axi_rlast(nax_resp[InstrPort].r.last),
      .d_axi_awvalid(nax_req[CachedPort].aw_valid),
      .d_axi_awready(nax_resp[CachedPort].aw_ready),
      .d_axi_awaddr(nax_req[CachedPort].aw.addr),
      .d_axi_awid(nax_req[CachedPort].aw.id),
      .d_axi_awlen(nax_req[CachedPort].aw.len),
      .d_axi_awsize(nax_req[CachedPort].aw.size),
      .d_axi_awburst(nax_req[CachedPort].aw.burst),
      .d_axi_awallStrb(),
      .d_axi_wvalid(nax_req[CachedPort].w_valid),
      .d_axi_wready(nax_resp[CachedPort].w_ready),
      .d_axi_wdata(nax_req[CachedPort].w.data),
      .d_axi_wstrb(nax_req[CachedPort].w.strb),
      .d_axi_wlast(nax_req[CachedPort].w.last),
      .d_axi_bvalid(nax_resp[CachedPort].b_valid),
      .d_axi_bready(nax_req[CachedPort].b_ready),
      .d_axi_bid(nax_resp[CachedPort].b.id),
      .d_axi_bresp(nax_resp[CachedPort].b.resp),
      .d_axi_arvalid(nax_req[CachedPort].ar_valid),
      .d_axi_arready(nax_resp[CachedPort].ar_ready),
      .d_axi_araddr(nax_req[CachedPort].ar.addr),
      .d_axi_arid(nax_req[CachedPort].ar.id),
      .d_axi_arlen(nax_req[CachedPort].ar.len),
      .d_axi_arsize(nax_req[CachedPort].ar.size),
      .d_axi_arburst(nax_req[CachedPort].ar.burst),
      .d_axi_rvalid(nax_resp[CachedPort].r_valid),
      .d_axi_rready(nax_req[CachedPort].r_ready),
      .d_axi_rdata(nax_resp[CachedPort].r.data),
      .d_axi_rid(nax_resp[CachedPort].r.id),
      .d_axi_rresp(nax_resp[CachedPort].r.resp),
      .d_axi_rlast(nax_resp[CachedPort].r.last),
      .u_axi_awvalid(nax_req[UncachedPort].aw_valid),
      .u_axi_awready(nax_resp[UncachedPort].aw_ready),
      .u_axi_awaddr(nax_req[UncachedPort].aw.addr),
      .u_axi_awlen(nax_req[UncachedPort].aw.len),
      .u_axi_awsize(nax_req[UncachedPort].aw.size),
      .u_axi_awburst(nax_req[UncachedPort].aw.burst),
      .u_axi_awallStrb(),
      .u_axi_wvalid(nax_req[UncachedPort].w_valid),
      .u_axi_wready(nax_resp[UncachedPort].w_ready),
      .u_axi_wdata(nax_req[UncachedPort].w.data),
      .u_axi_wstrb(nax_req[UncachedPort].w.strb),
      .u_axi_wlast(nax_req[UncachedPort].w.last),
      .u_axi_bvalid(nax_resp[UncachedPort].b_valid),
      .u_axi_bready(nax_req[UncachedPort].b_ready),
      .u_axi_bresp(nax_resp[UncachedPort].b.resp),
      .u_axi_arvalid(nax_req[UncachedPort].ar_valid),
      .u_axi_arready(nax_resp[UncachedPort].ar_ready),
      .u_axi_araddr(nax_req[UncachedPort].ar.addr),
      .u_axi_arlen(nax_req[UncachedPort].ar.len),
      .u_axi_arsize(nax_req[UncachedPort].ar.size),
      .u_axi_arburst(nax_req[UncachedPort].ar.burst),
      .u_axi_rvalid(nax_resp[UncachedPort].r_valid),
      .u_axi_rready(nax_req[UncachedPort].r_ready),
      .u_axi_rdata(nax_resp[UncachedPort].r.data),
      .u_axi_rresp(nax_resp[UncachedPort].r.resp),
      .u_axi_rlast(nax_resp[UncachedPort].r.last),
      .mtime(mtime_i),
      .msip(msip_i),
      .mtip(mtip_i),
      .meip(meip_i),
      .seip(seip_i),
      .logic_retire_mask(dbg_retire_mask),
      .logic_retire_rob_id(),
      .retire_pc_0(retire_pc_0),
      .retire_pc_1(retire_pc_1),
      .logic_trap_pending(),
      .clk(clk_i),
      .reset(~rst_ni)
    );
  end

  // The generated CPU omits LOCK, CACHE, QOS, PROT, REGION and ATOP.
  // Zero fills absent fields and I/U IDs. Cached traffic uses CACHE=1111;
  // fetch uses PROT=100. Other PROT fields stay zero because the native
  // interface has no privilege signal.
  assign nax_req[InstrPort].aw = '0;
  assign nax_req[InstrPort].aw_valid = 1'b0;
  assign nax_req[InstrPort].w = '0;
  assign nax_req[InstrPort].w_valid = 1'b0;
  assign nax_req[InstrPort].b_ready = 1'b0;
  assign nax_req[InstrPort].ar.id = '0;
  assign nax_req[InstrPort].ar.lock = 1'b0;
  assign nax_req[InstrPort].ar.cache = 4'b1111;
  assign nax_req[InstrPort].ar.prot = 3'b100;
  assign nax_req[InstrPort].ar.qos = '0;
  assign nax_req[InstrPort].ar.region = '0;
  assign nax_req[InstrPort].ar.user = '0;

  assign nax_req[CachedPort].aw.lock = 1'b0;
  assign nax_req[CachedPort].aw.cache = 4'b1111;
  assign nax_req[CachedPort].aw.prot = '0;
  assign nax_req[CachedPort].aw.qos = '0;
  assign nax_req[CachedPort].aw.region = '0;
  assign nax_req[CachedPort].aw.atop = '0;
  assign nax_req[CachedPort].aw.user = '0;
  assign nax_req[CachedPort].w.user = '0;
  assign nax_req[CachedPort].ar.lock = 1'b0;
  assign nax_req[CachedPort].ar.cache = 4'b1111;
  assign nax_req[CachedPort].ar.prot = '0;
  assign nax_req[CachedPort].ar.qos = '0;
  assign nax_req[CachedPort].ar.region = '0;
  assign nax_req[CachedPort].ar.user = '0;

  assign nax_req[UncachedPort].aw.id = '0;
  assign nax_req[UncachedPort].aw.lock = 1'b0;
  assign nax_req[UncachedPort].aw.cache = '0;
  assign nax_req[UncachedPort].aw.prot = '0;
  assign nax_req[UncachedPort].aw.qos = '0;
  assign nax_req[UncachedPort].aw.region = '0;
  assign nax_req[UncachedPort].aw.atop = '0;
  assign nax_req[UncachedPort].aw.user = '0;
  assign nax_req[UncachedPort].w.user = '0;
  assign nax_req[UncachedPort].ar.id = '0;
  assign nax_req[UncachedPort].ar.lock = 1'b0;
  assign nax_req[UncachedPort].ar.cache = '0;
  assign nax_req[UncachedPort].ar.prot = '0;
  assign nax_req[UncachedPort].ar.qos = '0;
  assign nax_req[UncachedPort].ar.region = '0;
  assign nax_req[UncachedPort].ar.user = '0;

  assign mux_port_req[InstrPort] = nax_req[InstrPort];
  assign nax_resp[InstrPort] = mux_port_resp[InstrPort];

  // Order cached responses while retaining their original IDs for the CPU.
  axi_serializer #(
    .MaxReadTxns(2),
    .MaxWriteTxns(2),
    .AxiIdWidth(NativeIdWidth),
    .axi_req_t(nax_axi_req_t),
    .axi_resp_t(nax_axi_resp_t)
  ) cached_axi_serializer (
    .clk_i,
    .rst_ni,
    .slv_req_i(nax_req[CachedPort]),
    .slv_resp_o(nax_resp[CachedPort]),
    .mst_req_o(mux_port_req[CachedPort]),
    .mst_resp_i(mux_port_resp[CachedPort])
  );

  // Register all five uncached AXI channels before the mux.
  axi_cut #(
    .Bypass(1'b0),
    .aw_chan_t(nax_axi_aw_chan_t),
    .w_chan_t(nax_axi_w_chan_t),
    .b_chan_t(nax_axi_b_chan_t),
    .ar_chan_t(nax_axi_ar_chan_t),
    .r_chan_t(nax_axi_r_chan_t),
    .axi_req_t(nax_axi_req_t),
    .axi_resp_t(nax_axi_resp_t)
  ) uncached_axi_cut (
    .clk_i,
    .rst_ni,
    .slv_req_i(nax_req[UncachedPort]),
    .slv_resp_o(nax_resp[UncachedPort]),
    .mst_req_o(mux_port_req[UncachedPort]),
    .mst_resp_i(mux_port_resp[UncachedPort])
  );

  // The mux can queue three writes: two D writebacks and one U write.
  axi_mux #(
    .SlvAxiIDWidth(NativeIdWidth),
    .NoSlvPorts(NumPorts),
    .MaxWTrans(MaxWriteIds),
    .slv_aw_chan_t(nax_axi_aw_chan_t),
    .mst_aw_chan_t(mux_axi_aw_chan_t),
    .w_chan_t(nax_axi_w_chan_t),
    .slv_b_chan_t(nax_axi_b_chan_t),
    .mst_b_chan_t(mux_axi_b_chan_t),
    .slv_ar_chan_t(nax_axi_ar_chan_t),
    .mst_ar_chan_t(mux_axi_ar_chan_t),
    .slv_r_chan_t(nax_axi_r_chan_t),
    .mst_r_chan_t(mux_axi_r_chan_t),
    .slv_req_t(nax_axi_req_t),
    .slv_resp_t(nax_axi_resp_t),
    .mst_req_t(mux_axi_req_t),
    .mst_resp_t(mux_axi_resp_t)
  ) axi_ports_mux (
    .clk_i,
    .rst_ni,
    .test_i(1'b0),
    .slv_reqs_i(mux_port_req),
    .slv_resps_o(mux_port_resp),
    .mst_req_o(mux_req),
    .mst_resp_i(mux_resp)
  );

  // Four reads and three writes can be active. Cached transactions now share
  // one ID after serialization, so the remapper allows two per ID.
  // axi_id_remap maps the four-bit mux IDs into the narrower SoC ID space.
  // It tracks reads and writes separately and restores each source ID on
  // responses.
  // FIXME: we should increase ID width used in cvwsoc cpus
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
    .mst_req_o(axi_req_o),
    .mst_resp_i(axi_resp_i)
  );
  // External stall does not gate the CPU clock or AXI channels.
  // CPU-specific probes stay with the implementation whose hierarchy they inspect.


  // NaxRiscv is AXI-native and has no AHB debug port.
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
  assign debug_o.m_axi_awid = axi_req_o.aw.id;
  assign debug_o.m_axi_awaddr = axi_req_o.aw.addr;
  assign debug_o.m_axi_awlen = axi_req_o.aw.len;
  assign debug_o.m_axi_awsize = axi_req_o.aw.size;
  assign debug_o.m_axi_awburst = axi_req_o.aw.burst;
  assign debug_o.m_axi_awvalid = axi_req_o.aw_valid;
  assign debug_o.m_axi_awready = axi_resp_i.aw_ready;
  assign debug_o.m_axi_wdata = axi_req_o.w.data;
  assign debug_o.m_axi_wstrb = axi_req_o.w.strb;
  assign debug_o.m_axi_wlast = axi_req_o.w.last;
  assign debug_o.m_axi_wvalid = axi_req_o.w_valid;
  assign debug_o.m_axi_wready = axi_resp_i.w_ready;
  assign debug_o.m_axi_bid = axi_resp_i.b.id;
  assign debug_o.m_axi_bresp = axi_resp_i.b.resp;
  assign debug_o.m_axi_bvalid = axi_resp_i.b_valid;
  assign debug_o.m_axi_bready = axi_req_o.b_ready;
  assign debug_o.m_axi_arid = axi_req_o.ar.id;
  assign debug_o.m_axi_araddr = axi_req_o.ar.addr;
  assign debug_o.m_axi_arlen = axi_req_o.ar.len;
  assign debug_o.m_axi_arsize = axi_req_o.ar.size;
  assign debug_o.m_axi_arburst = axi_req_o.ar.burst;
  assign debug_o.m_axi_arvalid = axi_req_o.ar_valid;
  assign debug_o.m_axi_arready = axi_resp_i.ar_ready;
  assign debug_o.m_axi_rid = axi_resp_i.r.id;
  assign debug_o.m_axi_rdata = axi_resp_i.r.data;
  assign debug_o.m_axi_rresp = axi_resp_i.r.resp;
  assign debug_o.m_axi_rlast = axi_resp_i.r.last;
  assign debug_o.m_axi_rvalid = axi_resp_i.r_valid;
  assign debug_o.m_axi_rready = axi_req_o.r_ready;

  assign debug_o.PCM = dbg_pc;
  assign debug_o.InstrM = 32'b0; // No raw committed instruction output.
  assign debug_o.InstrValidM = dbg_retire;
  assign debug_o.StallM = 1'b0;
  assign debug_o.FlushM = 1'b0;
  assign debug_o.TrapM = 1'b0; // Pending trap is not a trap-retirement pulse.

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
