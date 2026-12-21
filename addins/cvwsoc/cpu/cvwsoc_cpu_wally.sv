module cvwsoc_cpu_wally import cvw::*; #(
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
  logic reset;
  logic HCLK, HRESETn;
  // AHB
  logic HWRITE, HMASTLOCK, HREADY, HRESP;
  logic [P.PA_BITS-1:0] HADDR;
  logic [P.AHBW-1:0] HWDATA, HRDATA;
  logic [P.AHBW/8-1:0] HWSTRB;
  logic [2:0] HSIZE, HBURST;
  logic [3:0] HPROT;
  logic [1:0] HTRANS;

  // AXI
  logic [AXI_ID_W-1:0] awid, bid, arid, rid;
  logic [31:0] awaddr, araddr;
  logic [7:0] awlen, arlen;
  logic [2:0] awsize, arsize;
  logic [1:0] awburst, arburst, bresp, rresp;
  logic awlock, arlock, awvalid, awready, wlast, wvalid, wready;
  logic bvalid, bready, arvalid, arready, rlast, rvalid, rready;
  logic [3:0] awcache, arcache, awqos, arqos;
  logic [2:0] awprot, arprot;
  logic [P.AHBW-1:0] wdata, rdata;
  logic [P.AHBW/8-1:0] wstrb;
  (* mark_debug = "true" *) logic hsel_axi, hready_axi;
  logic hsel_axi_d, hresp_axi;
  logic [P.AHBW-1:0] hrdata_axi;

  function automatic logic in_range(
      input logic [31:0] addr, input logic [63:0] base, input logic [63:0] range);
    logic [63:0] end_addr;
    begin
      end_addr = base + range;
      return (addr >= base[31:0]) && (addr <= end_addr[31:0]);
    end
  endfunction

  // Replacement for uncore's HSELEXT.  Do not send speculative
  // or unmapped AHB address phases to AXI: unlike the legacy uncore's
  // HSELNoneD path, an AXI error response can arrive after the IFU has moved
  // on and poison a later cache refill.
  always_comb begin
    hsel_axi =
      in_range(HADDR[31:0], P.EXT_MEM_BASE, P.EXT_MEM_RANGE) ||
      (P.BOOTROM_SUPPORTED && in_range(HADDR[31:0], P.BOOTROM_BASE, P.BOOTROM_RANGE)) ||
      (P.UNCORE_RAM_SUPPORTED && in_range(HADDR[31:0], P.UNCORE_RAM_BASE, P.UNCORE_RAM_RANGE)) ||
      (P.GPIO_SUPPORTED && in_range(HADDR[31:0], P.GPIO_BASE, P.GPIO_RANGE)) ||
      (P.UART_SUPPORTED && in_range(HADDR[31:0], P.UART_BASE, P.UART_RANGE)) ||
      (P.PLIC_SUPPORTED && in_range(HADDR[31:0], P.PLIC_BASE, P.PLIC_RANGE)) ||
      (P.SDC_SUPPORTED && in_range(HADDR[31:0], P.SDC_BASE, P.SDC_RANGE)) ||
      (P.SPI_SUPPORTED && in_range(HADDR[31:0], P.SPI_BASE, P.SPI_RANGE)) ||
      (P.CLINT_SUPPORTED && in_range(HADDR[31:0], P.CLINT_BASE, P.CLINT_RANGE)) ||
      (P.WISHBONE_SUPPORTED && in_range(HADDR[31:0], P.WISHBONE_BASE, P.WISHBONE_RANGE)) ||
      (P.XILINX_AXI_DMA_SUPPORTED && in_range(HADDR[31:0], P.XILINX_AXI_DMA_BASE, P.XILINX_AXI_DMA_RANGE)) ||
      (P.AXI_VGA_SUPPORTED && in_range(HADDR[31:0], P.AXI_VGA_BASE, P.AXI_VGA_RANGE)) ||
      (P.AXI_USB_SUPPORTED && in_range(HADDR[31:0], P.AXI_USB_BASE, P.AXI_USB_RANGE)) ||
      (P.AXI_ETH_SUPPORTED && in_range(HADDR[31:0], P.AXI_ETH_BASE, P.AXI_ETH_RANGE)) ||
      (P.LITEDRAM_SUPPORTED && in_range(HADDR[31:0], P.LITEDRAM_BASE, P.LITEDRAM_RANGE)) ||
      (P.AXI_SDHCI_SUPPORTED && in_range(HADDR[31:0], P.AXI_SDHCI_BASE, P.AXI_SDHCI_RANGE)) ||
      (P.AXI_DUMMY_SUPPORTED && in_range(HADDR[31:0], P.AXI_DUMMY_BASE, P.AXI_DUMMY_RANGE)) ||
      (P.AXI_IDMA_SUPPORTED && in_range(HADDR[31:0], P.AXI_IDMA_BASE, P.AXI_IDMA_RANGE)) ||
      (P.AXI_IDMA_REG64_SUPPORTED && in_range(HADDR[31:0], P.AXI_IDMA_REG64_BASE, P.AXI_IDMA_REG64_RANGE)) ||
      (P.AXIS_IDMA_SUPPORTED && in_range(HADDR[31:0], P.AXIS_IDMA_BASE, P.AXIS_IDMA_RANGE));
  end

  assign reset = ~rst_ni;
  wallypipelinedcore #(P) core (
    .clk(clk_i), .reset,
    .MTimerInt(mtip_i),
    .MExtInt(meip_i),
    .SExtInt(seip_i),
    .MSwInt(msip_i),
    .MTIME_CLINT(mtime_i),
    .HRDATA,
    .HREADY,
    .HRESP,
    .HCLK,
    .HRESETn,
    .HADDR,
    .HWDATA,
    .HWSTRB,
    .HWRITE,
    .HSIZE,
    .HBURST,
    .HPROT,
    .HTRANS,
    .HMASTLOCK,
    .ExternalStall(external_stall_i));

  ahb_to_axi4_burst #(.AW(32), .DW(P.AHBW), .IW(AXI_ID_W)
  ) bridge (
    .clk(clk_i),
    .resetn(rst_ni),

    .HSEL(hsel_axi),
    .HREADYIN(HREADY),
    .HADDR(HADDR[31:0]),
    .HBURST, .HMASTLOCK,
    .HPROT,
    .HSIZE,
    .HTRANS,
    .HWDATA,
    .HWRITE,
    .HRDATA(hrdata_axi),
    .HREADY(hready_axi),
    .HRESP(hresp_axi),

    .AWID(awid),
    .AWADDR(awaddr),
    .AWLEN(awlen),
    .AWSIZE(awsize),
    .AWBURST(awburst),
    .AWLOCK(awlock),
    .AWCACHE(awcache),
    .AWPROT(awprot),
    .AWQOS(awqos),
    .AWVALID(awvalid),
    .AWREADY(awready),
    .WDATA(wdata),
    .WSTRB(wstrb),
    .WLAST(wlast),
    .WVALID(wvalid),
    .WREADY(wready),
    .BID(bid),
    .BRESP(bresp),
    .BVALID(bvalid),
    .BREADY(bready),
    .ARID(arid),
    .ARADDR(araddr),
    .ARLEN(arlen),
    .ARSIZE(arsize),
    .ARBURST(arburst),
    .ARLOCK(arlock),
    .ARCACHE(arcache),
    .ARPROT(arprot),
    .ARQOS(arqos),
    .ARVALID(arvalid),
    .ARREADY(arready),
    .RID(rid),
    .RDATA(rdata),
    .RRESP(rresp),
    .RLAST(rlast),
    .RVALID(rvalid),
    .RREADY(rready) );

  // AHB responses belong to the preceding address phase.  This is the same
  // HSEL delay used by Wally uncore
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) 
        hsel_axi_d <= 1'b0;
    else if (HREADY) 
        hsel_axi_d <= hsel_axi;
  end
  always_comb begin
    HRDATA = '0;
    HREADY = 1'b1;
    HRESP = 1'b0;
    if (hsel_axi_d) begin
      HRDATA = hrdata_axi;
      HREADY = hready_axi;
      HRESP = hresp_axi;
    end
  end

  always_comb begin
    axi_req_o = '0;
    axi_req_o.aw = '{id:awid, addr:awaddr, len:awlen, size:awsize, burst:awburst,
                    lock:awlock, cache:awcache, prot:awprot, qos:awqos, region:'0, atop:'0, user:'0};
    axi_req_o.aw_valid = awvalid;
    axi_req_o.w = '{data:wdata, strb:wstrb, last:wlast, user:'0};
    axi_req_o.w_valid = wvalid;
    axi_req_o.b_ready = bready;
    axi_req_o.ar = '{id:arid, addr:araddr, len:arlen, size:arsize, burst:arburst,
                    lock:arlock, cache:arcache, prot:arprot, qos:arqos, region:'0, user:'0};
    axi_req_o.ar_valid = arvalid;
    axi_req_o.r_ready = rready;
    awready = axi_resp_i.aw_ready;
    wready = axi_resp_i.w_ready;
    bid = axi_resp_i.b.id;
    bresp = axi_resp_i.b.resp;
    bvalid = axi_resp_i.b_valid;
    arready = axi_resp_i.ar_ready;
    rid = axi_resp_i.r.id;
    rdata = axi_resp_i.r.data;
    rresp = axi_resp_i.r.resp;
    rlast = axi_resp_i.r.last;
    rvalid = axi_resp_i.r_valid;
  end
  // CPU-specific probes stay with the implementation whose hierarchy they inspect.


  // Debug signals
  assign debug_o.HSELEXT = hsel_axi;
  assign debug_o.HADDR = HADDR;
  assign debug_o.HWDATA = HWDATA;
  assign debug_o.HWSTRB = HWSTRB;
  assign debug_o.HWRITE = HWRITE;
  assign debug_o.HSIZE = HSIZE;
  assign debug_o.HBURST = HBURST;
  assign debug_o.HTRANS = HTRANS;
  assign debug_o.HPROT = HPROT;
  assign debug_o.HREADY = HREADY;
  assign debug_o.HRDATAEXT = HRDATA;
  assign debug_o.HREADYEXT = HREADY;
  assign debug_o.HRESPEXT = HRESP;
  assign debug_o.hready_axi = hready_axi;
  assign debug_o.hsel_axi = hsel_axi;


  assign debug_o.m_axi_awid = awid;
  assign debug_o.m_axi_awaddr = awaddr;
  assign debug_o.m_axi_awlen = awlen;
  assign debug_o.m_axi_awsize = awsize;
  assign debug_o.m_axi_awburst = awburst;
  assign debug_o.m_axi_awvalid = awvalid;
  assign debug_o.m_axi_awready = awready;
  assign debug_o.m_axi_wdata = wdata;
  assign debug_o.m_axi_wstrb = wstrb;
  assign debug_o.m_axi_wlast = wlast;
  assign debug_o.m_axi_wvalid = wvalid;
  assign debug_o.m_axi_wready = wready;
  assign debug_o.m_axi_bid = bid;
  assign debug_o.m_axi_bresp = bresp;
  assign debug_o.m_axi_bvalid = bvalid;
  assign debug_o.m_axi_bready = bready;
  assign debug_o.m_axi_arid = arid;
  assign debug_o.m_axi_araddr = araddr;
  assign debug_o.m_axi_arlen = arlen;
  assign debug_o.m_axi_arsize = arsize;
  assign debug_o.m_axi_arburst = arburst;
  assign debug_o.m_axi_arvalid = arvalid;
  assign debug_o.m_axi_arready = arready;
  assign debug_o.m_axi_rid = rid;
  assign debug_o.m_axi_rdata = rdata;
  assign debug_o.m_axi_rresp = rresp;
  assign debug_o.m_axi_rlast = rlast;
  assign debug_o.m_axi_rvalid = rvalid;
  assign debug_o.m_axi_rready = rready;


  assign debug_o.PCM = core.ifu.PCM;
  assign debug_o.dbg_pcf = core.ifu.PCF;
  assign debug_o.dbg_pcd = core.ifu.PCD;
  assign debug_o.dbg_icache_instr_f = core.ifu.ICacheInstrF;
  assign debug_o.dbg_instr_raw_f = core.ifu.InstrRawF;
  assign debug_o.dbg_postspill_instr_raw_f = core.ifu.PostSpillInstrRawF;
  assign debug_o.dbg_instr_raw_d = core.ifu.InstrRawD;
  assign debug_o.dbg_instr_d = core.ifu.InstrD;
  assign debug_o.dbg_icache_miss_f = core.ifu.ICacheMiss;
  assign debug_o.dbg_icache_stall_f = core.ifu.ICacheStallF;
  assign debug_o.dbg_cacheable_f = core.ifu.CacheableF;
  assign debug_o.InstrValidM = core.ieu.InstrValidM;
  assign debug_o.InstrM = core.InstrM;
  assign debug_o.TrapM = core.TrapM;
  assign debug_o.StallM = core.StallM;
  assign debug_o.FlushM = core.FlushM;
  assign debug_o.dbg_load_misaligned_fault_m = core.LoadMisalignedFaultM;
  assign debug_o.dbg_load_access_fault_m = core.LoadAccessFaultM;
  assign debug_o.dbg_load_page_fault_m = core.LoadPageFaultM;
  assign debug_o.dbg_store_amo_misaligned_fault_m = core.StoreAmoMisalignedFaultM;
  assign debug_o.dbg_store_amo_access_fault_m = core.StoreAmoAccessFaultM;
  assign debug_o.dbg_store_amo_page_fault_m = core.StoreAmoPageFaultM;
  assign debug_o.dbg_instr_misaligned_fault_m = core.InstrMisalignedFaultM;
  assign debug_o.dbg_instr_access_fault_m = core.priv.priv.InstrAccessFaultM;
  assign debug_o.dbg_instr_page_fault_m = core.priv.priv.InstrPageFaultM;
  assign debug_o.dbg_trap_cause_m = core.priv.priv.CauseM;
  assign debug_o.dbg_trap_exception_m = core.priv.priv.ExceptionM;
  assign debug_o.dbg_trap_interrupt_m = core.priv.priv.InterruptM;
  assign debug_o.dbg_trap_epc_m = core.EPCM;
  assign debug_o.dbg_trap_vector_m = core.TrapVectorM;
  assign debug_o.dbg_trap_tval_src_m = core.IEUAdrxTvalM;
  assign debug_o.dbg_gpr_ra = core.ieu.dp.regf.rf[1];
  assign debug_o.dbg_gpr_sp = core.ieu.dp.regf.rf[2];
  assign debug_o.dbg_gpr_s1 = core.ieu.dp.regf.rf[9];
  assign debug_o.dbg_gpr_a0 = core.ieu.dp.regf.rf[10];
  assign debug_o.dbg_gpr_a1 = core.ieu.dp.regf.rf[11];
  assign debug_o.dbg_gpr_a2 = core.ieu.dp.regf.rf[12];
  assign debug_o.dbg_gpr_s2 = core.ieu.dp.regf.rf[18];
  assign debug_o.dbg_gpr_s3 = core.ieu.dp.regf.rf[19];
  assign debug_o.dbg_gpr_s4 = core.ieu.dp.regf.rf[20];
  assign debug_o.dbg_gpr_regwrite_w = core.ieu.RegWriteW;
  assign debug_o.dbg_gpr_rd_w = core.ieu.RdW;
  assign debug_o.dbg_gpr_result_w = core.ieu.dp.ResultW;


endmodule
