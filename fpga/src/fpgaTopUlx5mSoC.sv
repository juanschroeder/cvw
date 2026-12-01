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
  wally: P,
  cpu: CVWSOC_CPU_VEXRISCV,
  mem_type: CVWSOC_MEM_NONE,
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

  cpu_axi_req_t bridge_req;
  cpu_axi_resp_t bridge_resp;
  cvwsoc_axi_gatemate #(
    .P(P),
    .cpu_axi_req_t(cpu_axi_req_t),
    .cpu_axi_resp_t(cpu_axi_resp_t)
  ) axi (
    .clk25,
    .system_clk,
    .rst_n,
    .tx125,
    .tx125_90,
    .eth_ready,
    .cpu_req,
    .cpu_resp,
    .bridge_req,
    .bridge_resp,
    .rgmii_clocks_rx,
    .rgmii_rx_ctl,
    .rgmii_rx_data,
    .rgmii_clocks_tx,
    .rgmii_tx_ctl,
    .rgmii_tx_data,
    .rgmii_mdc,
    .rgmii_mdio,
    .eth_resetn,
    .eth_irq,
    .sdram_a,
    .sdram_ba,
    .sdram_dm,
    .sdram_ras_n,
    .sdram_cas_n,
    .sdram_we_n,
    .sdram_dq,
    .sdram_cs_n,
    .sdram_cke,
    .sdram_clk
  );

  cvwsoc_ahb #(
    .P(P),
    .AXI_ID_W(2),
    .axi_req_t(cpu_axi_req_t),
    .axi_resp_t(cpu_axi_resp_t)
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
