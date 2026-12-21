// CPU-local CLINT interconnect and register block.
// Non-CLINT traffic passes to the downstream SoC AXI port. Both modes retain
// the same AXI cut and pipelined APB request/response stages.
`include "axi/typedef.svh"

module cvwsoc_clint
  import cvw::*;
#(
  parameter cvw_t P,
  parameter int unsigned NumHarts = 1,
  parameter bit ATOP_SUPPORT = 0,
  parameter int unsigned AXI_ID_W = 2,
  parameter bit SUPPORT_BURSTS = 1,
  parameter type axi_req_t = logic,
  parameter type axi_resp_t = logic
) (
  input logic clk_i,
  input logic rst_ni,
  input axi_req_t slv_req_i,
  output axi_resp_t slv_resp_o,
  output axi_req_t mst_req_o,
  input axi_resp_t mst_resp_i,
  output logic [63:0] mtime_o,
  output logic [NumHarts-1:0] mtip_o,
  output logic [NumHarts-1:0] msip_o
);
  function automatic cvw_t clint_cfg(input cvw_t cfg);
    clint_cfg = cfg;
    // The AXI-Lite-to-APB bridge aligns accesses to the APB data width.
    // Let this bus-facing CLINT instance use the 64-bit register view on RV32/W64.
    if ((cfg.XLEN == 32) && (cfg.AHBW == 64)) clint_cfg.XLEN = 64;
  endfunction
  localparam cvw_t CLINT_P = clint_cfg(P);
  typedef logic [31:0] addr_t;
  typedef logic [AXI_ID_W-1:0] id_t;
  typedef logic [P.AHBW-1:0] data_t;
  typedef logic [P.AHBW/8-1:0] strb_t;
  localparam int unsigned UserWidth = $bits(slv_req_i.aw.user);
  typedef logic [UserWidth-1:0] user_t;
  `AXI_TYPEDEF_ALL(clint_axi, addr_t, id_t, data_t, strb_t, user_t)
  `AXI_LITE_TYPEDEF_ALL(clint_lite, addr_t, data_t, strb_t)
  typedef struct packed {
    addr_t paddr;
    axi_pkg::prot_t pprot;
    logic psel;
    logic penable;
    logic pwrite;
    data_t pwdata;
    strb_t pstrb;
  } clint_apb_req_t;
  typedef struct packed {
    logic pready;
    data_t prdata;
    logic pslverr;
  } clint_apb_resp_t;
  typedef struct packed {
    int unsigned idx;
    addr_t start_addr;
    addr_t end_addr;
  } rule_t;

  localparam int CLINT_PORTS = SUPPORT_BURSTS ? 2 : 3;
  clint_axi_req_t [CLINT_PORTS-1:0] demux_req;
  clint_axi_resp_t [CLINT_PORTS-1:0] demux_resp;
  clint_lite_req_t lite_req;
  clint_lite_resp_t lite_resp;
  clint_axi_req_t  cut_req;
  clint_axi_resp_t cut_resp;
  clint_apb_req_t [0:0] apb_req;
  clint_apb_resp_t [0:0] apb_resp;
  localparam rule_t [0:0] CLINT_MAP = '{'{idx:0, start_addr:P.CLINT_BASE[31:0],
                                            end_addr:P.CLINT_BASE[31:0] + P.CLINT_RANGE[31:0] + 1}};
  // CLINT mtime is architecturally 64-bit; XLEN/AHBW only affect its accesses.
  logic aw_clint, ar_clint;
  assign aw_clint = (slv_req_i.aw.addr >= P.CLINT_BASE[31:0]) &&
                    (slv_req_i.aw.addr <= P.CLINT_BASE[31:0] + P.CLINT_RANGE[31:0]);
  assign ar_clint = (slv_req_i.ar.addr >= P.CLINT_BASE[31:0]) &&
                    (slv_req_i.ar.addr <= P.CLINT_BASE[31:0] + P.CLINT_RANGE[31:0]);

  if (P.CLINT_SUPPORTED) begin : gen_clint
    typedef logic [$clog2(CLINT_PORTS)-1:0] clint_select_t;
    clint_select_t aw_select, ar_select;

    if (!SUPPORT_BURSTS) begin : gen_single_beat
      initial begin
        if (P.AHBW != 32)
          $fatal(1, "Single-beat CLINT requires a 32-bit AXI bus");
      end

      // Device data accesses are single beats. A fetch from the same window
      // can still request a cache line. The error port drains the entire
      // transaction and returns its ID and original read-beat count.
      wire aw_unsupported = slv_req_i.aw.len != 0 || slv_req_i.aw.lock ||
                            slv_req_i.aw.atop != '0 || slv_req_i.aw.size > 2;
      wire ar_unsupported = slv_req_i.ar.len != 0 || slv_req_i.ar.lock ||
                            slv_req_i.ar.size > 2;
      assign aw_select = !aw_clint ? 2'd1 : (aw_unsupported ? 2'd2 : 2'd0);
      assign ar_select = !ar_clint ? 2'd1 : (ar_unsupported ? 2'd2 : 2'd0);

      axi_err_slv #(
        .AxiIdWidth(AXI_ID_W),
        .axi_req_t(clint_axi_req_t),
        .axi_resp_t(clint_axi_resp_t),
        .Resp(axi_pkg::RESP_SLVERR),
        .ATOPs(1'b1)
      ) rejected_access (
        .clk_i,
        .rst_ni,
        .test_i(1'b0),
        .slv_req_i(demux_req[2]),
        .slv_resp_o(demux_resp[2])
      );
    end else begin : gen_full_axi
      assign aw_select = aw_clint ? 1'b0 : 1'b1;
      assign ar_select = ar_clint ? 1'b0 : 1'b1;
    end

    axi_demux #(
        .AxiIdWidth(AXI_ID_W),
        .AxiLookBits(AXI_ID_W),
        .AtopSupport(ATOP_SUPPORT || !SUPPORT_BURSTS),
        .aw_chan_t(clint_axi_aw_chan_t),
        .w_chan_t(clint_axi_w_chan_t),
        .b_chan_t(clint_axi_b_chan_t),
        .ar_chan_t(clint_axi_ar_chan_t),
        .r_chan_t(clint_axi_r_chan_t),
        .axi_req_t(clint_axi_req_t),
        .axi_resp_t(clint_axi_resp_t),
        .NoMstPorts(CLINT_PORTS),
        // value > 2 needed for CVA6, to prevent serialization from limiting throughput
        .MaxTrans(8)
    ) demux (
        .clk_i, .rst_ni, .test_i(1'b0), .slv_req_i(slv_req_i),
        .slv_aw_select_i(aw_select),
        .slv_ar_select_i(ar_select),
        .slv_resp_o(slv_resp_o),
        .mst_reqs_o(demux_req),
        .mst_resps_i(demux_resp) );

    assign mst_req_o     = demux_req[1];
    assign demux_resp[1] = mst_resp_i;

    // Keep the established pipeline boundary on the CLINT branch.
    axi_cut #(
        .Bypass     (1'b0),
        .aw_chan_t  (clint_axi_aw_chan_t),
        .w_chan_t   (clint_axi_w_chan_t),
        .b_chan_t   (clint_axi_b_chan_t),
        .ar_chan_t  (clint_axi_ar_chan_t),
        .r_chan_t   (clint_axi_r_chan_t),
        .axi_req_t  (clint_axi_req_t),
        .axi_resp_t (clint_axi_resp_t)
    ) i_clint_axi_cut (
        .clk_i,
        .rst_ni,

        .slv_req_i  (demux_req[0]),
        .slv_resp_o (demux_resp[0]),

        .mst_req_o  (cut_req),
        .mst_resp_i (cut_resp)
    );

    if (!SUPPORT_BURSTS) begin : gen_id_reflect
      axi_to_axi_lite_id_reflect #(
        .AxiIdWidth(AXI_ID_W),
        .AxiMaxWriteTxns(1),
        .AxiMaxReadTxns(1),
        .full_req_t(clint_axi_req_t),
        .full_resp_t(clint_axi_resp_t),
        .lite_req_t(clint_lite_req_t),
        .lite_resp_t(clint_lite_resp_t)
      ) clint_to_lite (
        .clk_i,
        .rst_ni,
        .test_i(1'b0),
        .slv_req_i(cut_req),
        .slv_resp_o(cut_resp),
        .mst_req_o(lite_req),
        .mst_resp_i(lite_resp)
      );
    end else begin : gen_burst_split
      axi_to_axi_lite #(
          .AxiAddrWidth    (32),
          .AxiDataWidth    (P.AHBW),
          .AxiIdWidth      (AXI_ID_W),
          .AxiUserWidth    (UserWidth),
          .AxiMaxWriteTxns (1),
          .AxiMaxReadTxns  (1),
          .full_req_t      (clint_axi_req_t),
          .full_resp_t     (clint_axi_resp_t),
          .lite_req_t      (clint_lite_req_t),
          .lite_resp_t     (clint_lite_resp_t)
      ) clint_to_lite (
          .clk_i,
          .rst_ni,
          .test_i(1'b0),

          .slv_req_i  (cut_req),
          .slv_resp_o (cut_resp),

          .mst_req_o  (lite_req),
          .mst_resp_i (lite_resp)
      );
    end

    axi_lite_to_apb #(
        .NoApbSlaves(1),
        .NoRules(1),
        .AddrWidth(32),
        .DataWidth(P.AHBW),
        .PipelineRequest  (1'b1), // prevent combinational loop reported
        .PipelineResponse (1'b1), // prevent combinational loop reported
        .axi_lite_req_t(clint_lite_req_t),
        .axi_lite_resp_t(clint_lite_resp_t),
        .apb_req_t(clint_apb_req_t),
        .apb_resp_t(clint_apb_resp_t),
        .rule_t(rule_t)
    ) clint_to_apb (
        .clk_i,
        .rst_ni,
        .axi_lite_req_i(lite_req),
        .axi_lite_resp_o(lite_resp),
        .apb_req_o(apb_req),
        .apb_resp_i(apb_resp),
        .addr_map_i(CLINT_MAP) );

    cvwsoc_clint_apb #(
      .P(CLINT_P),
      .NumHarts(NumHarts)
    ) clint (
      .PCLK(clk_i),
      .PRESETn(rst_ni),
      .PSEL(apb_req[0].psel),
      .PADDR(apb_req[0].paddr[15:0]),
      .PWDATA(apb_req[0].pwdata),
      .PSTRB(apb_req[0].pstrb),
      .PWRITE(apb_req[0].pwrite),
      .PENABLE(apb_req[0].penable),
      .PRDATA(apb_resp[0].prdata),
      .PREADY(apb_resp[0].pready),
      .MTIME(mtime_o),
      .MTimerInt(mtip_o),
      .MSwInt(msip_o)
    );
    assign apb_resp[0].pslverr = 1'b0;
  end else begin : gen_no_clint
    // No CLINT address range is present, so preserve the direct CPU-to-AXI path.
    assign mst_req_o  = slv_req_i;
    assign slv_resp_o = mst_resp_i;
    assign mtime_o      = '0;
    assign mtip_o       = 1'b0;
    assign msip_o       = 1'b0;
  end

endmodule
