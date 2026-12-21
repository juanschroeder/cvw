// ULX5M-GS v005 board connections and CVWSoC CPU, AXI and AHB islands.
// Clock and temporary status LEDs follow the regular derived configuration.
// Ethernet and SDRAM use P's feature flags with fixed board I/O ports.
`include "axi/typedef.svh"
module fpgaTopUlx5mSoC
  import cvw::*;
  import cvwsoc_pkg::*;
(
// Four globals serve the system, TX125, TXC90 and RX125 clocks.
  (* clkbuf_inhibit = 1 *) input logic clk25,
  input logic resetn,
  input logic rgmii_clocks_rx,
  input logic rgmii_rx_ctl,
  input logic [3:0] rgmii_rx_data,
  output logic rgmii_clocks_tx,
  output logic rgmii_tx_ctl,
  output logic [3:0] rgmii_tx_data,
  output logic rgmii_mdc,
  inout wire rgmii_mdio,
  input logic UARTSin,
  output logic UARTSout,
  output logic [7:0] led,
  output logic [12:0] sdram_a,
  output logic [1:0] sdram_ba,
  output logic [1:0] sdram_dm,
  output logic sdram_ras_n,
  output logic sdram_cas_n,
  output logic sdram_we_n,
  inout wire [15:0] sdram_dq,
  output logic sdram_cs_n,
  output logic sdram_cke,
  output logic sdram_clk,
  output logic spiflash_cs_n,
  output logic eth_resetn
);
  `include "config.vh"
  `include "parameter-defs.vh"
  typedef logic [31:0] addr_t;
  typedef logic [1:0] id_t;
  typedef logic [P.AHBW-1:0] data_t;
  typedef logic [P.AHBW/8-1:0] strb_t;
  typedef logic user_t;
  `AXI_TYPEDEF_ALL(cpu_axi, addr_t, id_t, data_t, strb_t, user_t)
  localparam cvwsoc_cfg_t C = '{
    NumCores: P.NUM_CORES,
    wally: P,
    cpu: cvwsoc_cpu_from_wally_cfg(P),
    bus: '{
      AtopsEnabled: 1'b0,
      CpuBusAsync: 1'b0,
      xbar: '{
        MaxMstTrans: 1,
        MaxSlvTrans: 1,
        FallThrough: 1'b0,
        LatencyMode: axi_pkg::MuxAr,
        PipelineStages: 0
      },
      ddr_atomics: '0
    },
    mem_type: CVWSOC_MEM_LITEDRAM_ULX5M,
    eth_type: CVWSOC_ETH_LITEETH_GATEMATE,
    default: '0
  };
  cpu_axi_req_t cpu_req;
  cpu_axi_resp_t cpu_resp;
  logic rst_n, meip, seip, system_clk, clock_ready, pll_locked;
  logic [31:0] gpio_out, gpio_en;
  logic eth_irq;
  logic tx125, tx125_90, eth_ready;
  if (P.AXI_ETH_SUPPORTED) begin : gen_eth_clock
    fpgaEthClockUlx5m eth_clock (
      .clk25,
      .system_clk,
      .resetn,
      .system_ready(clock_ready),
      .tx125,
      .tx125_90,
      .ready(eth_ready)
    );
  end else begin : gen_no_eth_clock
    assign tx125 = 1'b0;
    assign tx125_90 = 1'b0;
    assign eth_ready = 1'b0;
  end

  fpgaClockUlx5m board_clock (
    .clk25,
    .resetn,
    .system_clk,
    .ready(clock_ready),
    .pll_locked);
  fpga_reset_sync reset_sync (
    .clk_i(system_clk),
    .arst_ni(resetn & clock_ready),
    .rst_ni(rst_n));
  cvwsoc_cpu #(
    .C(C),
    .AXI_ID_W(2),
    .CLINT_SINGLE_BEAT(P.AHBW == 32),
    .cpu_axi_req_t(cpu_axi_req_t),
    .cpu_axi_resp_t(cpu_axi_resp_t)
  ) cpu (
    .clk_i(system_clk),
    .rst_ni(rst_n),
    .time_clk_i(system_clk),
    .meip_i(meip),
    .seip_i(seip),
    .external_stall_i(1'b0),
    .axi_req_o(cpu_req),
    .axi_resp_i(cpu_resp));

  localparam xbar_out_t XBAR_OUT = gen_xbar_out(P);
  typedef logic [2+$clog2(XBAR_OUT.n_slv)-1:0] mst_id_t;
  `AXI_TYPEDEF_ALL(mst_axi, addr_t, mst_id_t, data_t, strb_t, user_t)
  mst_axi_req_t dram_req, dram_csr_req, bridge_req;
  mst_axi_resp_t dram_resp, dram_csr_resp, bridge_resp;
  logic bus_clk, bus_core_rst_n, bus_rst_n;
  logic [3:0] axi_irq;
  logic unused_ba;

  cvwsoc_ram #(
    .C(C),
    .CPU_AXI_ID_WIDTH(2),
    .ddr_axi_req_t(mst_axi_req_t),
    .ddr_axi_resp_t(mst_axi_resp_t),
    .ddr_csr_axi_req_t(mst_axi_req_t),
    .ddr_csr_axi_resp_t(mst_axi_resp_t)
  ) ram (
    .clk_ref_i(clk25),
    .bus_clk_i(system_clk),
    .clk167_i(1'b0),
    .clk200_i(1'b0),
    .rst_req_i(~rst_n),
    .resetn_comb_i(rst_n),
    .BUSCLK_o(bus_clk),
    .BUSCORERSTn_o(bus_core_rst_n),
    .BUSRSTn_o(bus_rst_n),
    .ddr_axi_req_i(dram_req),
    .ddr_axi_resp_o(dram_resp),
    .ddr_csr_axi_req_i(dram_csr_req),
    .ddr_csr_axi_resp_o(dram_csr_resp),
    .ddr_dq(sdram_dq),
    .ddr_dqs_n(),
    .ddr_dqs_p(),
    .ddr_addr(sdram_a),
    .ddr_ba({unused_ba, sdram_ba}),
    .ddr_dm(sdram_dm),
    .ddr_ras_n(sdram_ras_n),
    .ddr_cas_n(sdram_cas_n),
    .ddr_we_n(sdram_we_n),
    .ddr_reset_n(),
    .ddr_ck_p(sdram_clk),
    .ddr_ck_n(),
    .ddr_cke(sdram_cke),
    .ddr_cs_n(sdram_cs_n),
    .ddr_odt()
  );
  cvwsoc_axi #(
    .C(C),
    .CPU_AXI_ID_WIDTH(2),
    .cpu_axi_req_t(cpu_axi_req_t),
    .cpu_axi_resp_t(cpu_axi_resp_t),
    .ddr_axi_req_t(mst_axi_req_t),
    .ddr_axi_resp_t(mst_axi_resp_t),
    .ddr_csr_axi_req_t(mst_axi_req_t),
    .ddr_csr_axi_resp_t(mst_axi_resp_t),
    .ahb_axi_req_t(mst_axi_req_t),
    .ahb_axi_resp_t(mst_axi_resp_t),
    .wishbone_axi_req_t(mst_axi_req_t),
    .wishbone_axi_resp_t(mst_axi_resp_t)
  ) axi (
    .CPUCLK_i(system_clk),
    .BUSCLK_i(bus_clk),
    .BUSCORERSTn_i(bus_core_rst_n),
    .BUSRSTn_i(bus_rst_n),
    .clk167_i(1'b0),
    .clk200_i(1'b0),
    .clk48MHz_raw_i(1'b0),
    .audio_clk_i(1'b0),
    .cpu_clk_locked_i(clock_ready),
    .peripheral_reset_i(~rst_n),
    .peripheral_aresetn_i(rst_n),
    .rst_req_i(~rst_n),
    .resetn_comb_i(rst_n),
    .rgmii_tx125_i(tx125),
    .rgmii_tx125_90_i(tx125_90),
    .rgmii_ready_i(eth_ready),
    .cpu_axi_req_i(cpu_req),
    .cpu_axi_resp_o(cpu_resp),
    .ddr_axi_req_o(dram_req),
    .ddr_axi_resp_i(dram_resp),
    .ddr_csr_axi_req_o(dram_csr_req),
    .ddr_csr_axi_resp_i(dram_csr_resp),
    .ahb_axi_req_o(bridge_req),
    .ahb_axi_resp_i(bridge_resp),
    .wishbone_axi_req_o(),
    .wishbone_axi_resp_i('0),
    .cpu_axi_irq_o(axi_irq),
    .rgmii_clocks_rx(rgmii_clocks_rx),
    .rgmii_clocks_tx(rgmii_clocks_tx),
    .rgmii_int_n(1'b1),
    .rgmii_mdc(rgmii_mdc),
    .rgmii_mdio(rgmii_mdio),
    .rgmii_rst_n(eth_resetn),
    .rgmii_rx_ctl(rgmii_rx_ctl),
    .rgmii_rx_data(rgmii_rx_data),
    .rgmii_tx_ctl(rgmii_tx_ctl),
    .rgmii_tx_data(rgmii_tx_data),
    .vga_hsync(),
    .vga_vsync(),
    .vga_r_5(),
    .vga_g_6(),
    .vga_b_5(),
    .usb0_dp(),
    .usb0_dm(),
    .usb1_dp(),
    .usb1_dm(),
    .SD_CLK(),
    .SD_CD_N(1'b1),
    .SD_CMD(),
    .SD_DAT(),
    .i2s_tx_mclk(),
    .i2s_tx_lrck(),
    .i2s_tx_sclk(),
    .i2s_tx_sdout(),
    .i2s_rx_mclk(),
    .i2s_rx_lrck(),
    .i2s_rx_sclk(),
    .i2s_rx_sdin(1'b0)
  );
  assign eth_irq = axi_irq[2];

  cvwsoc_ahb #(
    .P(P),
    .AXI_ID_W($bits(bridge_req.aw.id)),
    .axi_req_t(mst_axi_req_t),
    .axi_resp_t(mst_axi_resp_t)
  ) ahb (
    .clk_i(system_clk),
    .rst_ni(rst_n),
    .axi_req_i(bridge_req),
    .axi_resp_o(bridge_resp),
    .MExtInt(meip),
    .SExtInt(seip),
    .GPIOIN(32'b0),
    .GPIOOUT(gpio_out),
    .GPIOEN(gpio_en),
    .UARTSin,
    .UARTSout,
    .SPIIn(1'b0),
    .SPIOut(),
    .SPICS(),
    .SPICLK(),
    .SDCIn(1'b0),
    .SDCCmd(),
    .SDCCS(),
    .SDCCLK(),
    .WBUartIntr(1'b0),
    .WBEthIntr(1'b0),
    .AXI_DMAIntr(1'b0),
    .AXI_USBIntr(1'b0),
    .AXI_EthIntr(eth_irq),
    .AXI_DummyIntr(1'b0),
    .AXI_SDHCIIntr(1'b0));
  // Temporary, independent board status indicators. No CPU/peripheral probes.
  if (FPGA_DIAGNOSTICS) begin : diagnostic_leds
    // Match the fixed 20 MHz output of fpgaClockUlx5m.
    fpgaDiagnosticsUlx5m #(.SYS_HZ(20_000_000)) diagnostics (
      .clk25,
      .system_clk,
      .pll_locked,
      .cpu_rst_n(rst_n),
      .led(led[3:0])
    );
    assign led[7:4] = '0;
  end else begin : normal_leds
    assign led = '0;
  end
  assign spiflash_cs_n = 1'b1;
endmodule
