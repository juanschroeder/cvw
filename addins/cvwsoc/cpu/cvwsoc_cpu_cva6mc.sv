`include "axi/assign.svh"
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// RV32/RV64 multicore cluster with 32-bit physical AXI and 64-bit data.
// CPU MMIO and DDR leave on one full-ID manager port. DMA is DDR-only.
module cvwsoc_cpu_cva6mc
  import cvw::*;
  import cvwsoc_mc_pkg::*;
#(
  parameter cvwsoc_pkg::cvwsoc_cfg_t C,
  parameter type debug_t = logic,
  parameter type manager_req_t = logic,
  parameter type manager_resp_t = logic,
  parameter int unsigned DmaIdWidth = 4,
  parameter type dma_req_t = logic,
  parameter type dma_resp_t = logic
) (
  input logic clk_i,
  input logic rst_ni,
  output debug_t debug_o,
  input logic bus_clk_i,
  input logic bus_rst_ni,
  input logic [C.NumCores-1:0] meip_i,
  input logic [C.NumCores-1:0] seip_i,
  // Shared DDR-only ingress: the SoC crossbar retains source IDs for DMA responses.
  input dma_req_t dma_req_i,
  output dma_resp_t dma_resp_o,
  // Full-ID CCU manager, including CPU MMIO; routing and ID conversion are bus-side.
  output manager_req_t manager_req_o,
  input manager_resp_t manager_resp_i,
  output logic dma_fault_o,
  input logic dma_retry_i
);
  localparam cvw_t P = C.wally;
  localparam int unsigned NumCores = C.NumCores;
  localparam int unsigned USER_W = cvwsoc_pkg::cvwsoc_axi_user_width(P);
  typedef logic [31:0] addr_t;
  typedef logic [3:0] id_t;
  typedef logic [63:0] data_t;
  typedef logic [7:0] strb_t;
  // USER[USER_W-1:1] is the stable hart/shared-DMA owner. USER[0] is retained.
  typedef logic [USER_W-1:0] user_t;
  `ACE_TYPEDEF_AW_CHAN_T(ace_aw_t, addr_t, id_t, user_t)
  `ACE_TYPEDEF_AR_CHAN_T(ace_ar_t, addr_t, id_t, user_t)
  `AXI_TYPEDEF_W_CHAN_T(ace_w_t, data_t, strb_t, user_t)
  `AXI_TYPEDEF_B_CHAN_T(ace_b_t, id_t, user_t)
  `ACE_TYPEDEF_R_CHAN_T(ace_r_t, data_t, id_t, user_t)
  `ACE_TYPEDEF_REQ_T(ace_req_t, ace_aw_t, ace_w_t, ace_ar_t)
  `ACE_TYPEDEF_RESP_T(ace_resp_t, ace_b_t, ace_r_t)
  `SNOOP_TYPEDEF_AC_CHAN_T(ac_t, addr_t)
  `SNOOP_TYPEDEF_CR_CHAN_T(cr_t)
  `SNOOP_TYPEDEF_CD_CHAN_T(cd_t, data_t)
  `SNOOP_TYPEDEF_REQ_T(snoop_req_t, ac_t)
  `SNOOP_TYPEDEF_RESP_T(snoop_resp_t, cd_t, cr_t)
  typedef logic [4+$clog2(NumCores+1):0] mid_t;
  `AXI_TYPEDEF_ALL(mem, addr_t, mid_t, data_t, strb_t, user_t)
  `AXI_TYPEDEF_ALL(cluster_dma, addr_t, id_t, data_t, strb_t, user_t)
  localparam ccu_pkg::ccu_config_t CCUCfg = ccu_config(NumCores, P.DCACHE_LINELENINBITS, USER_W);
  `ACE_TYPEDEF_DOMAIN_TYPEDEF_MAP_T(NumCores + 1, domain_map_t)
  typedef logic [4+$clog2(NumCores+1)-1:0] ingress_id_t;
  `AXI_TYPEDEF_ALL(ingress, addr_t, ingress_id_t, data_t, strb_t, user_t)
  typedef logic [DmaIdWidth-1:0] dma_bus_id_t;
  `AXI_TYPEDEF_ALL(dma_bus, addr_t, dma_bus_id_t, data_t, strb_t, user_t)
  mem_req_t manager_cpu_req;
  mem_resp_t manager_cpu_resp;
  dma_req_t dma_cpu_req;
  dma_resp_t dma_cpu_resp;
  logic cluster_rst_n;
  logic [NumCores-1:0] cluster_meip, cluster_seip;

  if (C.bus.CpuBusAsync) begin : gen_mc_cdc
    // Either-side reset invalidates outstanding coherence/CDC state. Releasing
    // the CPU side synchronously prevents caches surviving a bus-domain reset.
    rstgen core_reset (
      .clk_i      (clk_i),
      .rst_ni     (rst_ni & bus_rst_ni),
      .test_mode_i(1'b0),
      .rst_no     (cluster_rst_n),
      .init_no    ()
    );

    for (genvar h = 0; h < NumCores; h++) begin : gen_irq_sync
      sync #(
        .STAGES(2)
      ) machine_irq (
        .clk_i   (clk_i),
        .rst_ni  (cluster_rst_n),
        .serial_i(meip_i[h]),
        .serial_o(cluster_meip[h])
      );

      sync #(
        .STAGES(2)
      ) supervisor_irq (
        .clk_i   (clk_i),
        .rst_ni  (cluster_rst_n),
        .serial_i(seip_i[h]),
        .serial_o(cluster_seip[h])
      );

    end
    // Retain full CCU manager IDs across the CPU/bus clock boundary.
    axi_cdc #(
      .aw_chan_t (mem_aw_chan_t),
      .w_chan_t  (mem_w_chan_t),
      .b_chan_t  (mem_b_chan_t),
      .ar_chan_t (mem_ar_chan_t),
      .r_chan_t  (mem_r_chan_t),
      .axi_req_t (mem_req_t),
      .axi_resp_t(mem_resp_t),
      .LogDepth  (2),
      .SyncStages(2)
    ) manager_cdc (
      .src_clk_i (clk_i),
      .src_rst_ni(cluster_rst_n),
      .src_req_i (manager_cpu_req),
      .src_resp_o(manager_cpu_resp),
      .dst_clk_i (bus_clk_i),
      .dst_rst_ni(bus_rst_ni),
      .dst_req_o (manager_req_o),
      .dst_resp_i(manager_resp_i)
    );

    axi_cdc #(
      .aw_chan_t (dma_bus_aw_chan_t),
      .w_chan_t  (dma_bus_w_chan_t),
      .b_chan_t  (dma_bus_b_chan_t),
      .ar_chan_t (dma_bus_ar_chan_t),
      .r_chan_t  (dma_bus_r_chan_t),
      .axi_req_t (dma_req_t),
      .axi_resp_t(dma_resp_t),
      .LogDepth  (2),
      .SyncStages(2)
    ) dma_cdc (
      .src_clk_i (bus_clk_i),
      .src_rst_ni(bus_rst_ni),
      .src_req_i (dma_req_i),
      .src_resp_o(dma_resp_o),
      .dst_clk_i (clk_i),
      .dst_rst_ni(cluster_rst_n),
      .dst_req_o (dma_cpu_req),
      .dst_resp_i(dma_cpu_resp)
    );

  end else begin : gen_mc_same_clock
    assign cluster_rst_n = rst_ni & bus_rst_ni;
    assign cluster_meip = meip_i;
    assign cluster_seip = seip_i;
    assign manager_req_o = manager_cpu_req;
    assign manager_cpu_resp = manager_resp_i;
    assign dma_cpu_req = dma_req_i;
    assign dma_resp_o = dma_cpu_resp;
  end

  function automatic config_pkg::cva6_user_cfg_t cpu_config();
    config_pkg::cva6_user_cfg_t c = cva6_config_pkg::cva6_cfg;
    // The upstream Sv32 profile uses WT; this subsystem requires coherent WB.
    c.DCacheType = config_pkg::HPDCACHE_WB;
    c.AxiAddrWidth = 32;
    c.AxiDataWidth = 64;
    c.AxiIdWidth = 4;
    c.MemTidWidth = c.AxiIdWidth;
    // Match the validated RV64 WB profile: four-bit IDs reserve one high bit
    // for flush routing and one remaining ID for uncached traffic. Thus seven
    // flush entries fit (7 + 1 <= 2**3); the RV32 WT default of eight does not.
    c.WtDcacheWbufDepth = 7;
    c.AxiUserWidth = $bits(user_t);
    c.CvxifEn = 0;
    c.DebugEn = 0;
    c.SuperscalarEn = C.cpu == cvwsoc_pkg::CVWSOC_CPU_CVA6SPMC;
    c.ALUBypass = c.SuperscalarEn;
    // The existing scalar/S+ profiles differ in crypto support as well.
    // Both enable bitmanip through cvwSoC's effective CPU configuration.
    c.ZKN = c.SuperscalarEn;
    if (P.XLEN == 32) begin
      // Match the existing RV32 wrapper's supported ISA overrides.
      c.RVZCB = 1;
      c.RVZiCond = 1;
      c.RVZiCbom = 1;
    end
    if (P.XLEN == 32 && c.SuperscalarEn) begin
      // Match the existing RV32 S+ private-TLB configuration.
      c.InstrTlbEntries = 16;
      c.DataTlbEntries = 16;
      c.UseSharedTlb = 0;
    end
    c.IcacheByteSize = P.ICACHE_NUMWAYS * P.ICACHE_WAYSIZEINBYTES;
    c.IcacheSetAssoc = P.ICACHE_NUMWAYS;
    c.IcacheLineWidth = P.ICACHE_LINELENINBITS;
    c.DcacheByteSize = P.DCACHE_NUMWAYS * P.DCACHE_WAYSIZEINBYTES;
    c.DcacheSetAssoc = P.DCACHE_NUMWAYS;
    c.DcacheLineWidth = P.DCACHE_LINELENINBITS;
    c.DcacheCoherent = 1;
    c.DcacheFlushOnFence = 0;
    c.DcacheInvalidateOnFlush = 0;
    // fence.i still writes back data for instruction visibility.
    c.DcacheFlushOnFenceI = 1;
    c.NrExecuteRegionRules = 2;
    c.ExecuteRegionAddrBase = 1024'({P.BOOTROM_BASE, P.EXT_MEM_BASE});
    c.ExecuteRegionLength = 1024'({P.BOOTROM_RANGE + 64'd1, P.EXT_MEM_RANGE + 64'd1});
    c.NrCachedRegionRules = 1;
    c.CachedRegionAddrBase = 1024'(P.EXT_MEM_BASE);
    c.CachedRegionLength = 1024'(P.EXT_MEM_RANGE + 64'd1);
    if (P.UNCACHED_MEM_SUPPORTED) begin
      c.NrCachedRegionRules = 2;
      c.CachedRegionAddrBase = 1024'({
        P.EXT_MEM_BASE, P.UNCACHED_MEM_BASE + P.UNCACHED_MEM_RANGE + 64'd1
      });
      c.CachedRegionLength = 1024'({
        P.UNCACHED_MEM_BASE - P.EXT_MEM_BASE,
        P.EXT_MEM_BASE + P.EXT_MEM_RANGE - P.UNCACHED_MEM_BASE - P.UNCACHED_MEM_RANGE
      });
    end
    // Device reads must not be speculative. DDR is idempotent and cacheable.
    c.NrNonIdempotentRules  = 1;
    c.NonIdempotentAddrBase = '0;
    c.NonIdempotentLength   = 1024'(P.EXT_MEM_BASE);
    return c;
  endfunction
  localparam config_pkg::cva6_cfg_t CpuCfg = build_config_pkg::build_config(cpu_config());
  ace_req_t [NumCores:0] ccu_in_req;
  ace_resp_t [NumCores:0] ccu_in_rsp;
  snoop_req_t [NumCores:0] ccu_out_snoop_req;
  snoop_resp_t [NumCores:0] ccu_out_snoop_rsp;
  logic [NumCores:0] ccu_in_rack, ccu_in_wack, ccu_dma_commit;
  mem_req_t ccu_out_req, clint_req;
  mem_resp_t ccu_out_rsp, clint_rsp;
  domain_map_t [NumCores:0] domain_map;
  logic [NumCores-1:0] msip, mtip;
  logic [63:0] mtime;
  for (genvar i = 0; i < NumCores + 1; i++) begin : gen_domains
    assign domain_map[i].initiator = (NumCores + 1)'(1 << i);
    // The DMA holds a transient ownership token but never answers snoops.
    assign domain_map[i].inner = (NumCores + 1)'((1 << NumCores) - 1) & ~(NumCores + 1)'(1 << i);
    assign domain_map[i].outer = (NumCores + 1)'((1 << NumCores) - 1) & ~(NumCores + 1)'(1 << i);
  end
  cluster_dma_req_t  [NumCores:0] dma_inputs;
  cluster_dma_resp_t [NumCores:0] dma_responses;
  for (genvar i = 0; i < NumCores; i++) begin : gen_hart
    ace_req_t core_req, core_tagged_req;
    ace_resp_t core_resp;
    ace_req_t [1:0] route_req;
    ace_resp_t [1:0] route_resp;
    wire aw_uncached_ddr = {32'b0,core_req.aw.addr}>=P.EXT_MEM_BASE &&
      {32'b0,core_req.aw.addr}<=P.EXT_MEM_BASE+P.EXT_MEM_RANGE &&
      core_req.aw.snoop==ace_pkg::WriteNoSnoop && core_req.aw.domain==ace_pkg::NonShareable && core_req.aw.cache[3:2]==0;
    wire ar_uncached_ddr = {32'b0,core_req.ar.addr}>=P.EXT_MEM_BASE &&
      {32'b0,core_req.ar.addr}<=P.EXT_MEM_BASE+P.EXT_MEM_RANGE &&
      core_req.ar.snoop==ace_pkg::ReadNoSnoop && core_req.ar.domain==ace_pkg::NonShareable && core_req.ar.cache[3:2]==0;
    // Ordinary uncached DDR accesses must snoop caches too. Reuse the one
    // line bridge rather than treating noncacheable as noncoherent.
    axi_demux #(
      .AxiIdWidth (4),
      .AxiLookBits(4),
      .AtopSupport(1),
      .NoMstPorts (2),
      .MaxTrans   (16),
      .aw_chan_t  (ace_aw_t),
      .w_chan_t   (ace_w_t),
      .b_chan_t   (ace_b_t),
      .ar_chan_t  (ace_ar_t),
      .r_chan_t   (ace_r_t),
      .axi_req_t  (ace_req_t),
      .axi_resp_t (ace_resp_t)
    ) uncached_route (
      .clk_i,
      .rst_ni         (cluster_rst_n),
      .test_i         (1'b0),
      .slv_req_i      (core_tagged_req),
      .slv_resp_o     (core_resp),
      .slv_aw_select_i(aw_uncached_ddr),
      .slv_ar_select_i(ar_uncached_ddr),
      .mst_reqs_o     (route_req),
      .mst_resps_i    (route_resp)
    );
    // Cheshire 561d26209085e82767479061980a5f667a4c42a9,
    // hw/cheshire_soc.sv: CoreUserAmoOffs+i tags AW/AR/W before the CCU.
    // Reserve USER[0] for existing semantics; the upper bits identify each hart.
    // Keep a stable owner on both routes. The shared bridge accepts ordinary
    // uncached reads/writes; it rejects exclusive and ATOP requests.
    always_comb begin
      core_tagged_req = core_req;
      core_tagged_req.aw.user[USER_W-1:1] = (USER_W - 1)'(i);
      core_tagged_req.ar.user[USER_W-1:1] = (USER_W - 1)'(i);
      core_tagged_req.w.user[USER_W-1:1] = (USER_W - 1)'(i);
    end
    assign ccu_in_req[i] = route_req[0];
    assign route_resp[0] = ccu_in_rsp[i];
    `AXI_ASSIGN_REQ_STRUCT(dma_inputs[i], route_req[1])
    `AXI_ASSIGN_RESP_STRUCT(route_resp[1], dma_responses[i])
    // Exactly the pinned CVA6 arbiter's registered ACK rule, applied only
    // to responses which traversed this CCU subordinate, not bridge replies.
    always_ff @(posedge clk_i or negedge cluster_rst_n) begin
      if (!cluster_rst_n) begin
        ccu_in_rack[i] <= 0;
        ccu_in_wack[i] <= 0;
      end else begin
        ccu_in_rack[i] <= ccu_in_req[i].r_ready && ccu_in_rsp[i].r_valid && ccu_in_rsp[i].r.last;
        ccu_in_wack[i] <= ccu_in_req[i].b_ready && ccu_in_rsp[i].b_valid;
      end
    end
    cva6 #(
      .CVA6Cfg        (CpuCfg),
      .axi_ar_chan_t  (ace_ar_t),
      .axi_aw_chan_t  (ace_aw_t),
      .axi_w_chan_t   (ace_w_t),
      .b_chan_t       (ace_b_t),
      .r_chan_t       (ace_r_t),
      .snoop_ac_chan_t(ac_t),
      .snoop_cr_chan_t(cr_t),
      .snoop_cd_chan_t(cd_t),
      .snoop_req_t    (snoop_req_t),
      .snoop_resp_t   (snoop_resp_t),
      .noc_req_t      (ace_req_t),
      .noc_resp_t     (ace_resp_t)
    ) core (
      .clk_i,
      .rst_ni       (cluster_rst_n),
      .boot_addr_i  (P.XLEN'(P.BOOTROM_BASE)),
      .hart_id_i    (P.XLEN'(i)),
      .irq_i        ({cluster_seip[i], cluster_meip[i]}),
      .ipi_i        (msip[i]),
      .time_irq_i   (mtip[i]),
      .debug_req_i  (1'b0),
      .rvfi_probes_o(),
      .cvxif_req_o  (),
      .cvxif_resp_i ('0),
      .snoop_req_i  (ccu_out_snoop_req[i]),
      .snoop_resp_o (ccu_out_snoop_rsp[i]),
      .noc_req_o    (core_req),
      .noc_resp_i   (core_resp),
      .noc_rack_o   (),
      .noc_wack_o   ()
    );
    assign ccu_dma_commit[i] = 1'b0;
  end
  cluster_dma_req_t mapped_req;
  cluster_dma_resp_t mapped_resp;
  dma_req_t external_dma_req;
  // Ordinary DMA masters share owner NumCores; none issues LR/SC. Keep them distinct
  // from every hart and preserve legacy USER[0]. Unlike the reference's DMA,
  // these requests enter the CCU through the shared coherent bridge.
  always_comb begin
    external_dma_req = dma_cpu_req;
    external_dma_req.aw.user[USER_W-1:1] = (USER_W - 1)'(NumCores);
    external_dma_req.ar.user[USER_W-1:1] = (USER_W - 1)'(NumCores);
    external_dma_req.w.user[USER_W-1:1] = (USER_W - 1)'(NumCores);
  end
  axi_iw_converter #(
    .AxiSlvPortIdWidth     (DmaIdWidth),
    .AxiMstPortIdWidth     (4),
    .AxiSlvPortMaxUniqIds  (16),
    .AxiSlvPortMaxTxnsPerId(8),
    .AxiSlvPortMaxTxns     (16),
    .AxiMstPortMaxUniqIds  (16),
    .AxiMstPortMaxTxnsPerId(8),
    .AxiAddrWidth          (32),
    .AxiDataWidth          (64),
    .AxiUserWidth          ($bits(user_t)),
    .slv_req_t             (dma_req_t),
    .slv_resp_t            (dma_resp_t),
    .mst_req_t             (cluster_dma_req_t),
    .mst_resp_t            (cluster_dma_resp_t)
  ) dma_ids (
    .clk_i,
    .rst_ni    (cluster_rst_n),
    .slv_req_i (external_dma_req),
    .slv_resp_o(dma_cpu_resp),
    .mst_req_o (dma_inputs[NumCores]),
    .mst_resp_i(dma_responses[NumCores])
  );
  ingress_req_t  ingress_req;
  ingress_resp_t ingress_resp;
  axi_mux #(
    .SlvAxiIDWidth(4),
    .NoSlvPorts   (NumCores + 1),
    .MaxWTrans    (8),
    .slv_aw_chan_t(cluster_dma_aw_chan_t),
    .mst_aw_chan_t(ingress_aw_chan_t),
    .w_chan_t     (cluster_dma_w_chan_t),
    .slv_b_chan_t (cluster_dma_b_chan_t),
    .mst_b_chan_t (ingress_b_chan_t),
    .slv_ar_chan_t(cluster_dma_ar_chan_t),
    .mst_ar_chan_t(ingress_ar_chan_t),
    .slv_r_chan_t (cluster_dma_r_chan_t),
    .mst_r_chan_t (ingress_r_chan_t),
    .slv_req_t    (cluster_dma_req_t),
    .slv_resp_t   (cluster_dma_resp_t),
    .mst_req_t    (ingress_req_t),
    .mst_resp_t   (ingress_resp_t)
  ) bridge_sources (
    .clk_i,
    .rst_ni     (cluster_rst_n),
    .test_i     (1'b0),
    .slv_reqs_i (dma_inputs),
    .slv_resps_o(dma_responses),
    .mst_req_o  (ingress_req),
    .mst_resp_i (ingress_resp)
  );
  axi_iw_converter #(
    .AxiSlvPortIdWidth     (4 + $clog2(NumCores + 1)),
    .AxiMstPortIdWidth     (4),
    .AxiSlvPortMaxUniqIds  (16),
    .AxiSlvPortMaxTxnsPerId(8),
    .AxiSlvPortMaxTxns     (16),
    .AxiMstPortMaxUniqIds  (16),
    .AxiMstPortMaxTxnsPerId(8),
    .AxiAddrWidth          (32),
    .AxiDataWidth          (64),
    .AxiUserWidth          ($bits(user_t)),
    .slv_req_t             (ingress_req_t),
    .slv_resp_t            (ingress_resp_t),
    .mst_req_t             (cluster_dma_req_t),
    .mst_resp_t            (cluster_dma_resp_t)
  ) bridge_ids (
    .clk_i,
    .rst_ni    (cluster_rst_n),
    .slv_req_i (ingress_req),
    .slv_resp_o(ingress_resp),
    .mst_req_o (mapped_req),
    .mst_resp_i(mapped_resp)
  );
  axi_coherent_dma #(
    .LineBytes (P.DCACHE_LINELENINBITS / 8),
    .axi_req_t (cluster_dma_req_t),
    .axi_resp_t(cluster_dma_resp_t),
    .ace_req_t (ace_req_t),
    .ace_resp_t(ace_resp_t)
  ) dma (
    .clk_i,
    .rst_ni  (cluster_rst_n),
    .axi_i   (mapped_req),
    .axi_o   (mapped_resp),
    .ace_o   (ccu_in_req[NumCores]),
    .ace_i   (ccu_in_rsp[NumCores]),
    .rack_o  (ccu_in_rack[NumCores]),
    .wack_o  (ccu_in_wack[NumCores]),
    .commit_o(ccu_dma_commit[NumCores]),
    .fault_o (dma_fault_o),
    .busy_o  (),
    .retry_i (dma_retry_i)
  );
  assign ccu_out_snoop_rsp[NumCores] = '0;
  // Copyright 2022 ETH Zurich and University of Bologna.
  // SPDX-License-Identifier: SHL-0.51
  ccu_top #(
    .DmaCommitMask             ({1'b1, {NumCores{1'b0}}}),
    .ccuCfg                    (CCUCfg),
    .domain_map_t              (domain_map_t),
    .ccu_ace_subordinate_ar_t  (ace_ar_t),
    .ccu_ace_subordinate_aw_t  (ace_aw_t),
    .ccu_w_t                   (ace_w_t),
    .ccu_ace_subordinate_r_t   (ace_r_t),
    .ccu_ace_subordinate_b_t   (ace_b_t),
    .ccu_ace_subordinate_req_t (ace_req_t),
    .ccu_ace_subordinate_resp_t(ace_resp_t),
    .ccu_axi_manager_ar_t      (mem_ar_chan_t),
    .ccu_axi_manager_aw_t      (mem_aw_chan_t),
    .ccu_axi_manager_r_t       (mem_r_chan_t),
    .ccu_axi_manager_b_t       (mem_b_chan_t),
    .ccu_axi_manager_req_t     (mem_req_t),
    .ccu_axi_manager_resp_t    (mem_resp_t),
    .ccu_snoop_ac_t            (ac_t),
    .ccu_snoop_cr_t            (cr_t),
    .ccu_snoop_cd_t            (cd_t),
    .ccu_snoop_req_t           (snoop_req_t),
    .ccu_snoop_resp_t          (snoop_resp_t),
    .apb_req_t                 (mmio_req_t),
    .apb_resp_t                (mmio_resp_t)
  ) i_ace_ccu (
    .subordinate_commit_i  (ccu_dma_commit),
    .clk_i,
    .rst_ni,
    .domain_map_i          (domain_map),
    .subordinate_req_i     (ccu_in_req),
    .subordinate_resp_o    (ccu_in_rsp),
    .subordinate_rack_i    (ccu_in_rack),
    .subordinate_wack_i    (ccu_in_wack),
    .snoop_req_o           (ccu_out_snoop_req),
    .snoop_resp_i          (ccu_out_snoop_rsp),
    .manager_req_o         (ccu_out_req),
    .manager_resp_i        (ccu_out_rsp),
    .apb_subordinate_req_i ('0),
    .apb_subordinate_resp_o()
  );

  // One shared CPU-clock CLINT after the CCU; every hart sees the same time.
  cvwsoc_clint #(
    .P           (P),
    .NumHarts    (NumCores),
    .ATOP_SUPPORT(1),
    .AXI_ID_W    ($bits(mid_t)),
    .axi_req_t   (mem_req_t),
    .axi_resp_t  (mem_resp_t)
  ) clint (
    .clk_i,
    .rst_ni    (cluster_rst_n),
    .slv_req_i (ccu_out_req),
    .slv_resp_o(ccu_out_rsp),
    .mst_req_o (manager_cpu_req),
    .mst_resp_i(manager_cpu_resp),
    .mtime_o   (mtime),
    .mtip_o    (mtip),
    .msip_o    (msip)
  );
  // The existing board CPU ILA observes hart zero's commit stream.
  always_comb begin
    debug_o = '0;
    debug_o.PCM = gen_hart[0].core.commit_stage_i.commit_instr_i[0].pc;
    debug_o.InstrValidM = gen_hart[0].core.commit_stage_i.commit_ack_o[0];
  end

  initial begin
    assert (CpuCfg.ICACHE_LINE_WIDTH == P.ICACHE_LINELENINBITS &&
            CpuCfg.DCACHE_LINE_WIDTH == P.DCACHE_LINELENINBITS &&
            CCUCfg.u.cachelineWidth == CpuCfg.DCACHE_LINE_WIDTH)
    else $fatal(1, "CVA6/HPDcache/CCU cache line configuration mismatch");
    assert (NumCores == 2 || (NumCores == 4 && P.XLEN == 32))
    else $fatal(1, "Supported multicore CVA6 core count/XLEN mismatch");
    assert ($bits(mid_t) >= CCUCfg.managerIdWidth)
    else $fatal(1, "CCU manager ID width mismatch");
    assert (CpuCfg.AxiIdWidth == $bits(
      id_t
    ) && CpuCfg.MEM_TID_WIDTH == $bits(
      id_t
    ) && CCUCfg.u.axiSubordinateIdWidth == $bits(
      id_t
    ))
    else $fatal(1, "CVA6/HPDcache/CCU subordinate ID width mismatch");
    assert ($bits(user_t) == cvwsoc_pkg::cvwsoc_axi_user_width(P))
    else $fatal(1, "Multicore USER layout mismatch");
    assert (P.XLEN inside {32, 64} && P.AHBW == 64)
    else $fatal(1, "Multicore CVA6 requires W64");
    assert (CpuCfg.XLEN == P.XLEN)
    else $fatal(1, "CVA6 configuration XLEN mismatch");
  end
endmodule
