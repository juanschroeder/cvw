// ULX5M AXI island. Reuses PULP routing, CDC and the CVWSoC peripheral wrappers.
// This board has one CPU initiator, so an AXI demux provides target selection
// without the multi-initiator DDR arbitration of cvwsoc_axi.
`include "axi/typedef.svh"
module cvwsoc_axi_gatemate import cvw::*; #(
  parameter cvw_t P,
  parameter type cpu_axi_req_t = logic,
  parameter type cpu_axi_resp_t = logic
) (
  input logic clk25,
  input logic system_clk,
  input logic rst_n,
  input logic tx125,
  input logic tx125_90,
  input logic eth_ready,
  input cpu_axi_req_t cpu_req,
  output cpu_axi_resp_t cpu_resp,
  output cpu_axi_req_t bridge_req,
  input cpu_axi_resp_t bridge_resp,
  input logic rgmii_clocks_rx,
  input logic rgmii_rx_ctl,
  input logic [3:0] rgmii_rx_data,
  output logic rgmii_clocks_tx,
  output logic rgmii_tx_ctl,
  output logic [3:0] rgmii_tx_data,
  output logic rgmii_mdc,
  inout wire rgmii_mdio,
  output logic eth_resetn,
  output logic eth_irq,
  output logic [12:0] sdram_a,
  output logic [1:0] sdram_ba,
  output logic [1:0] sdram_dm,
  output logic sdram_ras_n,
  output logic sdram_cas_n,
  output logic sdram_we_n,
  inout wire [15:0] sdram_dq,
  output logic sdram_cs_n,
  output logic sdram_cke,
  output logic sdram_clk
);
  typedef logic [31:0] addr_t;
  typedef logic [1:0] id_t;
  typedef logic [P.AHBW-1:0] data_t;
  typedef logic [P.AHBW/8-1:0] strb_t;
  typedef logic user_t;
  `AXI_TYPEDEF_ALL(bus_axi, addr_t, id_t, data_t, strb_t, user_t)
  cpu_axi_req_t ahb_req;
  cpu_axi_resp_t ahb_resp;
  cpu_axi_req_t local_req;
  cpu_axi_resp_t local_resp;
  // Register every AXI channel at the board boundary. Routed timing showed
  // a peripheral-backpressure -> CPU operand mux -> multiplier path spanning
  // the direct connection. Reuse the existing PULP protocol-preserving cut.
  axi_cut #(
    .Bypass(1'b0),
    .aw_chan_t(bus_axi_aw_chan_t),
    .w_chan_t(bus_axi_w_chan_t),
    .b_chan_t(bus_axi_b_chan_t),
    .ar_chan_t(bus_axi_ar_chan_t),
    .r_chan_t(bus_axi_r_chan_t),
    .axi_req_t(cpu_axi_req_t),
    .axi_resp_t(cpu_axi_resp_t)
  ) mmio_cut (
    .clk_i(system_clk),
    .rst_ni(rst_n),
    .slv_req_i(cpu_req),
    .slv_resp_o(cpu_resp),
    .mst_req_o(ahb_req),
    .mst_resp_i(ahb_resp));

  localparam int TARGETS = P.LITEDRAM_SUPPORTED ? 3 : 2;
  cpu_axi_req_t [TARGETS-1:0] targets_req;
  cpu_axi_resp_t [TARGETS-1:0] targets_resp;
  function automatic logic [$clog2(TARGETS)-1:0] target_select(addr_t addr);
    if (P.LITEDRAM_SUPPORTED && ((addr >= 32'h80000000 && addr < 32'h84000000) ||
         (addr >= 32'h100f0000 && addr < 32'h100f2000))) return 2;
    return P.AXI_ETH_SUPPORTED && addr >= 32'h100d0000 && addr < 32'h100e2000 ? 1 : 0;
  endfunction
  // Existing PULP demux preserves IDs and independent AXI read/write ordering.
  axi_demux #(
    .AxiIdWidth(2),
    .AtopSupport(0),
    .NoMstPorts(TARGETS),
    .MaxTrans(1),
    .AxiLookBits(2),
    .SpillAw(0),
    .SpillAr(0),
    .aw_chan_t(bus_axi_aw_chan_t),
    .w_chan_t(bus_axi_w_chan_t),
    .b_chan_t(bus_axi_b_chan_t),
    .ar_chan_t(bus_axi_ar_chan_t),
    .r_chan_t(bus_axi_r_chan_t),
    .axi_req_t(cpu_axi_req_t),
    .axi_resp_t(cpu_axi_resp_t)
  ) ethernet_decode (
    .clk_i(system_clk),
    .rst_ni(rst_n),
    .test_i(1'b0),
    .slv_req_i(ahb_req),
    .slv_resp_o(ahb_resp),
    .slv_aw_select_i(target_select(ahb_req.aw.addr)),
    .slv_ar_select_i(target_select(ahb_req.ar.addr)),
    .mst_reqs_o(targets_req),
    .mst_resps_i(targets_resp));
  assign local_req = targets_req[0];
  assign targets_resp[0] = local_resp;
  if (P.AXI_ETH_SUPPORTED) begin : gen_ethernet
    liteEthRGMIIAxiWrap #(
      .EXTERNAL_RGMII_CLOCKS(1),
      .REVERSE_BUFFER_BYTES(0),
      .AXI_ID_W(2),
      .AXI_DATA_W(P.AHBW)
    ) ethernet (
      .bus_clk(system_clk),
      .bus_resetn(rst_n & eth_ready),
      .rgmii_tx125(tx125),
      .rgmii_tx125_90(tx125_90),
      .clk200(1'b0),
      .clk200_locked(1'b0),
      .s_axi_awid(targets_req[1].aw.id),
      .s_axi_awaddr(targets_req[1].aw.addr),
      .s_axi_awlen(targets_req[1].aw.len),
      .s_axi_awsize(targets_req[1].aw.size),
      .s_axi_awburst(targets_req[1].aw.burst),
      .s_axi_awvalid(targets_req[1].aw_valid),
      .s_axi_awready(targets_resp[1].aw_ready),
      .s_axi_wdata(targets_req[1].w.data),
      .s_axi_wstrb(targets_req[1].w.strb),
      .s_axi_wlast(targets_req[1].w.last),
      .s_axi_wvalid(targets_req[1].w_valid),
      .s_axi_wready(targets_resp[1].w_ready),
      .s_axi_bid(targets_resp[1].b.id),
      .s_axi_bresp(targets_resp[1].b.resp),
      .s_axi_bvalid(targets_resp[1].b_valid),
      .s_axi_bready(targets_req[1].b_ready),
      .s_axi_arid(targets_req[1].ar.id),
      .s_axi_araddr(targets_req[1].ar.addr),
      .s_axi_arlen(targets_req[1].ar.len),
      .s_axi_arsize(targets_req[1].ar.size),
      .s_axi_arburst(targets_req[1].ar.burst),
      .s_axi_arvalid(targets_req[1].ar_valid),
      .s_axi_arready(targets_resp[1].ar_ready),
      .s_axi_rdata(targets_resp[1].r.data),
      .s_axi_rid(targets_resp[1].r.id),
      .s_axi_rresp(targets_resp[1].r.resp),
      .s_axi_rlast(targets_resp[1].r.last),
      .s_axi_rvalid(targets_resp[1].r_valid),
      .s_axi_rready(targets_req[1].r_ready),
      .rgmii_clocks_rx,
      .rgmii_clocks_tx,
      .rgmii_int_n(1'b1),
      .rgmii_mdc,
      .rgmii_mdio,
      .rgmii_rst_n(eth_resetn),
      .rgmii_rx_ctl,
      .rgmii_rx_data,
      .rgmii_tx_ctl,
      .rgmii_tx_data,
      .interrupt(eth_irq));
    assign targets_resp[1].b.user = '0;
    assign targets_resp[1].r.user = '0;
  end else begin : gen_no_ethernet
    assign targets_resp[1] = '0;
    assign eth_irq = 1'b0;
    assign eth_resetn = 1'b0;
    assign rgmii_clocks_tx = 1'b0;
    assign rgmii_tx_ctl = 1'b0;
    assign rgmii_tx_data = '0;
    assign rgmii_mdc = 1'b0;
    assign rgmii_mdio = 1'bz;
  end
  if (P.AHBW == 32) begin : gen_local_ar_pipeline
    // Register only the local AR channel after target decode and before burst
    // splitting. A non-fall-through entry also cuts the return READY path.
    bus_axi_ar_chan_t buffered_ar;
    logic buffered_ar_valid, local_ar_ready;
    stream_fifo #(
      .T(bus_axi_ar_chan_t),
      .DEPTH(1),
      .FALL_THROUGH(1'b0)
    ) local_ar_queue (
      .clk_i(system_clk),
      .rst_ni(rst_n),
      .flush_i(1'b0),
      .testmode_i(1'b0),
      .usage_o(),
      .data_i(local_req.ar),
      .valid_i(local_req.ar_valid),
      .ready_o(local_ar_ready),
      .data_o(buffered_ar),
      .valid_o(buffered_ar_valid),
      .ready_i(bridge_resp.ar_ready));
    always_comb begin
      bridge_req = local_req;
      bridge_req.ar = buffered_ar;
      bridge_req.ar_valid = buffered_ar_valid;
      local_resp = bridge_resp;
      local_resp.ar_ready = local_ar_ready;
    end
  end else begin : gen_direct_ar
    assign bridge_req = local_req;
    assign local_resp = bridge_resp;
  end
  if (P.LITEDRAM_SUPPORTED) begin : gen_sdram
    cpu_axi_req_t dram_req;
    cpu_axi_resp_t dram_resp;
    cpu_axi_req_t [1:0] dram_targets_req;
    cpu_axi_resp_t [1:0] dram_targets_resp;
    logic sdram_reset;
    wire sdram_rst_n = ~sdram_reset;
    // Both ends reset from the same board reset. The controller synchronizes
    // deassertion to 25 MHz and exports that reset for the AXI destination.
    axi_cdc #(
      .LogDepth(1),
      .aw_chan_t(bus_axi_aw_chan_t),
      .w_chan_t(bus_axi_w_chan_t),
      .b_chan_t(bus_axi_b_chan_t),
      .ar_chan_t(bus_axi_ar_chan_t),
      .r_chan_t(bus_axi_r_chan_t),
      .axi_req_t(cpu_axi_req_t),
      .axi_resp_t(cpu_axi_resp_t)
    ) sdram_cdc (
      .src_clk_i(system_clk),
      .src_rst_ni(rst_n),
      .src_req_i(targets_req[2]),
      .src_resp_o(targets_resp[2]),
      .dst_clk_i(clk25),
      .dst_rst_ni(sdram_rst_n),
      .dst_req_o(dram_req),
      .dst_resp_i(dram_resp));
    axi_demux #(
      .AxiIdWidth(2),
      .AtopSupport(0),
      .NoMstPorts(2),
      .MaxTrans(1),
      .AxiLookBits(2),
      .SpillAw(0),
      .SpillAr(0),
      .aw_chan_t(bus_axi_aw_chan_t),
      .w_chan_t(bus_axi_w_chan_t),
      .b_chan_t(bus_axi_b_chan_t),
      .ar_chan_t(bus_axi_ar_chan_t),
      .r_chan_t(bus_axi_r_chan_t),
      .axi_req_t(cpu_axi_req_t),
      .axi_resp_t(cpu_axi_resp_t)
    ) sdram_decode (
      .clk_i(clk25),
      .rst_ni(sdram_rst_n),
      .test_i(1'b0),
      .slv_req_i(dram_req),
      .slv_resp_o(dram_resp),
      .slv_aw_select_i(!dram_req.aw.addr[31]),
      .slv_ar_select_i(!dram_req.ar.addr[31]),
      .mst_reqs_o(dram_targets_req),
      .mst_resps_i(dram_targets_resp));
    cpu_axi_req_t ram_req, csr_req;
    cpu_axi_resp_t ram_resp, csr_resp;
    assign ram_req = dram_targets_req[0];
    assign csr_req = dram_targets_req[1];
    assign dram_targets_resp = {csr_resp, ram_resp};
    assign ram_resp.b.user = '0;
    assign ram_resp.r.user = '0;
    assign csr_resp.b.user = '0;
    assign csr_resp.r.user = '0;

    logic [31:0] axil_awaddr, axil_araddr, axil_wdata, axil_rdata;
    logic [2:0] axil_awprot, axil_arprot;
    logic [3:0] axil_wstrb, wb_sel;
    logic [1:0] axil_bresp, axil_rresp;
    logic axil_awvalid, axil_awready, axil_wvalid, axil_wready, axil_bvalid, axil_bready;
    logic axil_arvalid, axil_arready, axil_rvalid, axil_rready;
    logic wb_ack, wb_err, wb_we, wb_cyc, wb_stb;
    logic [29:0] wb_adr;
    logic [31:0] wb_read, wb_write;

    axi_mmio_to_axilite32_v3 #(
      .AXI_ADDR_WIDTH(32),
      .AXI_DATA_WIDTH(P.AHBW),
      .AXI_ID_WIDTH  (2)
    ) u_axi_to_axil_dram (
      .aclk          (clk25),
      .aresetn(sdram_rst_n),

      .s_axi_awid    (csr_req.aw.id),
      .s_axi_awaddr  (csr_req.aw.addr),
      .s_axi_awlen   (csr_req.aw.len),
      .s_axi_awsize  (csr_req.aw.size),
      .s_axi_awburst (csr_req.aw.burst),
      .s_axi_awvalid (csr_req.aw_valid),
      .s_axi_awready (csr_resp.aw_ready),

      .s_axi_wdata   (csr_req.w.data),
      .s_axi_wstrb   (csr_req.w.strb),
      .s_axi_wlast   (csr_req.w.last),
      .s_axi_wvalid  (csr_req.w_valid),
      .s_axi_wready  (csr_resp.w_ready),

      .s_axi_bresp   (csr_resp.b.resp),
      .s_axi_bvalid  (csr_resp.b_valid),
      .s_axi_bid     (csr_resp.b.id),
      .s_axi_bready  (csr_req.b_ready),

      .s_axi_arid    (csr_req.ar.id),
      .s_axi_araddr  (csr_req.ar.addr),
      .s_axi_arlen   (csr_req.ar.len),
      .s_axi_arsize  (csr_req.ar.size),
      .s_axi_arburst (csr_req.ar.burst),
      .s_axi_arvalid (csr_req.ar_valid),
      .s_axi_arready (csr_resp.ar_ready),

      .s_axi_rdata   (csr_resp.r.data),
      .s_axi_rresp   (csr_resp.r.resp),
      .s_axi_rlast   (csr_resp.r.last),
      .s_axi_rvalid  (csr_resp.r_valid),
      .s_axi_rid     (csr_resp.r.id),
      .s_axi_rready  (csr_req.r_ready),

      .m_axil_awaddr (axil_awaddr),
      .m_axil_awprot (axil_awprot),
      .m_axil_awvalid(axil_awvalid),
      .m_axil_awready(axil_awready),

      .m_axil_wdata  (axil_wdata),
      .m_axil_wstrb  (axil_wstrb),
      .m_axil_wvalid (axil_wvalid),
      .m_axil_wready (axil_wready),

      .m_axil_bresp  (axil_bresp),
      .m_axil_bvalid (axil_bvalid),
      .m_axil_bready (axil_bready),

      .m_axil_araddr (axil_araddr),
      .m_axil_arprot (axil_arprot),
      .m_axil_arvalid(axil_arvalid),
      .m_axil_arready(axil_arready),

      .m_axil_rdata  (axil_rdata),
      .m_axil_rresp  (axil_rresp),
      .m_axil_rvalid (axil_rvalid),
      .m_axil_rready (axil_rready)
    );

    axlite2wbsp
    axil2wb (
      .i_clk(clk25),
      .i_axi_reset_n(sdram_rst_n),

      .i_axi_awvalid(axil_awvalid),
      .o_axi_awready(axil_awready),
      .i_axi_awaddr(axil_awaddr),
      .i_axi_awprot(axil_awprot),
      .i_axi_wvalid(axil_wvalid),
      .o_axi_wready(axil_wready),
      .i_axi_wdata(axil_wdata),
      .i_axi_wstrb(axil_wstrb),
      .o_axi_bvalid(axil_bvalid),
      .i_axi_bready(axil_bready),
      .o_axi_bresp(axil_bresp),
      .i_axi_arvalid(axil_arvalid),
      .o_axi_arready(axil_arready),
      .i_axi_araddr(axil_araddr),
      .i_axi_arprot(axil_arprot),
      .o_axi_rvalid(axil_rvalid),
      .i_axi_rready(axil_rready),
      .o_axi_rdata(axil_rdata),
      .o_axi_rresp(axil_rresp),

      .o_reset(),

      .o_wb_cyc(wb_cyc),
      .o_wb_stb(wb_stb),
      .o_wb_we(wb_we),
      .o_wb_addr(wb_adr),
      .o_wb_data(wb_write),
      .o_wb_sel(wb_sel),
      .i_wb_stall(1'b0),
      .i_wb_ack(wb_ack),
      .i_wb_data(wb_read),
      .i_wb_err(wb_err)
    );

    initial if (P.AHBW != 32) $fatal(1, "ULX5M LiteDRAM requires W32 AXI");
    begin : gen_w32
      litedram_ulx5m_w32 sdram (
        .clk(clk25),
        .rst(~rst_n),
        .user_rst(sdram_reset),
        .user_clk(),
        .sdram_a,
        .sdram_ba,
        .sdram_dm,
        .sdram_dq,
        .sdram_ras_n,
        .sdram_cas_n,
        .sdram_we_n,
        .sdram_cs_n,
        .sdram_cke,
        .sdram_clock(sdram_clk),
        .init_done(),
        .init_error(),
        .wb_ctrl_adr({19'b0, wb_adr[10:0]}),
        .wb_ctrl_bte(2'b0),
        .wb_ctrl_cti(3'b0),
        .wb_ctrl_cyc(wb_cyc),
        .wb_ctrl_stb(wb_stb),
        .wb_ctrl_we(wb_we),
        .wb_ctrl_sel(wb_sel),
        .wb_ctrl_dat_w(wb_write),
        .wb_ctrl_dat_r(wb_read),
        .wb_ctrl_ack(wb_ack),
        .wb_ctrl_err(wb_err),
        .user_port_axi_awid(ram_req.aw.id),
        .user_port_axi_awaddr(ram_req.aw.addr[25:0]),
        .user_port_axi_awlen(ram_req.aw.len),
        .user_port_axi_awsize(ram_req.aw.size),
        .user_port_axi_awburst(ram_req.aw.burst),
        .user_port_axi_awvalid(ram_req.aw_valid),
        .user_port_axi_awready(ram_resp.aw_ready),
        .user_port_axi_wdata(ram_req.w.data),
        .user_port_axi_wstrb(ram_req.w.strb),
        .user_port_axi_wlast(ram_req.w.last),
        .user_port_axi_wvalid(ram_req.w_valid),
        .user_port_axi_wready(ram_resp.w_ready),
        .user_port_axi_bid(ram_resp.b.id),
        .user_port_axi_bresp(ram_resp.b.resp),
        .user_port_axi_bvalid(ram_resp.b_valid),
        .user_port_axi_bready(ram_req.b_ready),
        .user_port_axi_arid(ram_req.ar.id),
        .user_port_axi_araddr(ram_req.ar.addr[25:0]),
        .user_port_axi_arlen(ram_req.ar.len),
        .user_port_axi_arsize(ram_req.ar.size),
        .user_port_axi_arburst(ram_req.ar.burst),
        .user_port_axi_arvalid(ram_req.ar_valid),
        .user_port_axi_arready(ram_resp.ar_ready),
        .user_port_axi_rid(ram_resp.r.id),
        .user_port_axi_rdata(ram_resp.r.data),
        .user_port_axi_rresp(ram_resp.r.resp),
        .user_port_axi_rlast(ram_resp.r.last),
        .user_port_axi_rvalid(ram_resp.r_valid),
        .user_port_axi_rready(ram_req.r_ready));
    end
  end else begin : gen_no_sdram
    // Keep fitted SDRAM inactive when the controller is disabled.
    assign sdram_cs_n = 1'b1;
    assign sdram_cke = 1'b0;
    assign sdram_clk = 1'b0;
    assign sdram_a = '0;
    assign sdram_ba = '0;
    assign sdram_dm = '1;
    assign sdram_ras_n = 1'b1;
    assign sdram_cas_n = 1'b1;
    assign sdram_we_n = 1'b1;
    assign sdram_dq = 'z;
  end
endmodule
