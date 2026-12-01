`timescale 1ns/1ps
// Actual VexRiscv + SPL + CVW buses + generated MAC/PHY. No bus-master CPU model.
module gatemate_ethernet_tb;
  gatemate_soc_tb bench();
  int precharge_all = 0, refreshes = 0;
  bit cl2_mode_loaded = 0;
  always @(posedge bench.sdram_clk) if (bench.sdram_cke && !bench.sdram_cs_n) begin
    case ({bench.sdram_ras_n, bench.sdram_cas_n, bench.sdram_we_n})
      3'b010: if (bench.sdram_a[10]) precharge_all++;
      3'b001: if (precharge_all != 0) refreshes++;
      3'b000: if (bench.sdram_a == 13'h020 && refreshes >= 2) cl2_mode_loaded = 1;
      default: ;
    endcase
  end
  always @(posedge bench.dut.system_clk)
    if (csr_writes != 0 && !cl2_mode_loaded)
      $fatal(1, "SPL reached LiteEth before the SDRAM command sequence");
  bit rx_seen = 0;
  int rx_reads = 0;
  int csr_reads = 0, csr_writes = 0, tx_writes = 0, tx_nibbles = 0;
  logic [31:0] min_sp = 32'h24000;
  wire [31:0] sp = bench.dut.\cpu.gen_cpu_vexriscv.vexriscv.core.RegFilePlugin_regFile [2];
  always @(posedge bench.dut.system_clk) if (bench.dut.rst_n) begin
    if (bench.dut.\axi.gen_axi_eth.liteEthAXI.external_clock_phy.u_liteeth.sram_writer_ev_pending_w ) rx_seen <= 1;
    if (bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_arvalid && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_arready &&
        bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_araddr >= 32'h100d0000 && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_araddr < 32'h100d1000)
      rx_reads++;
    if (sp != 0) begin
      if (sp < min_sp) min_sp <= sp;
      if (sp < 32'h23800 || sp > 32'h24000) $fatal(1,"SPL stack escaped reservation: %h",sp);
    end
    if (bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_arvalid  && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_arready  &&
        bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_araddr  >= 32'h100d2000 && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_araddr  < 32'h100e2000)
      csr_reads++;
    if (bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_awvalid  && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_awready ) begin
      if (bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_awaddr  >= 32'h100d2000 && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_awaddr  < 32'h100e2000)
        csr_writes++;
      if (bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_awaddr  >= 32'h100d1000 && bench.dut.\axi.gen_axi_eth.liteEthAXI.s_axi_awaddr  < 32'h100d2000)
        tx_writes++;
    end
  end
  always @(posedge bench.dut.rgmii_clocks_tx or negedge bench.dut.rgmii_clocks_tx)
    if (bench.dut.rgmii_tx_ctl) tx_nibbles++;
  logic [3:0] low_nibble;
  byte frame[0:2047];
  int length = 0;
  always @(posedge bench.dut.rgmii_clocks_tx) begin
    #0.01;
    if (bench.dut.rgmii_tx_ctl) low_nibble = bench.dut.rgmii_tx_data;
  end
  always @(negedge bench.dut.rgmii_clocks_tx) begin
    #0.01;
    if (bench.dut.rgmii_tx_ctl && length < 2048) begin
      frame[length] = {bench.dut.rgmii_tx_data, low_nibble};
      length++;
    end
  end
  initial begin
    #500000000;
    $fatal(1,"Ethernet SPL did not complete the test within 500 ms");
  end
  logic [31:0] crc;
  initial begin
    wait (bench.banners == 1);
    wait (tx_nibbles >= 120);
    @(negedge bench.dut.rgmii_tx_ctl);
    #5000000;
    $display("Measured SPL Ethernet: CSR reads=%0d writes=%0d packet writes=%0d RGMII nibbles=%0d stack=%0d",
      csr_reads,csr_writes,tx_writes,tx_nibbles,32'h24000-min_sp);
    if (csr_reads==0 || csr_writes==0 || tx_writes==0 || tx_nibbles==0)
      $fatal(1,"SPL did not transmit through the real MAC/PHY");
    if (length < 64 || frame[0] != 8'h55 || frame[6] != 8'h55 || frame[7] != 8'hd5 ||
        frame[8] != 8'hff || frame[13] != 8'hff || frame[20] != 8'h08 || frame[21] != 8'h00)
      $fatal(1,"invalid Ethernet preamble/address/IP byte ordering, length %0d", length);
    crc = 32'hffffffff;
    for (int i=8; i<length; i++) begin
      crc ^= 32'(unsigned'(frame[i]));
      repeat (8) crc = (crc >> 1) ^ (crc[0] ? 32'hedb88320 : 0);
    end
    if (crc != 32'hdebb20e3) $fatal(1,"invalid Ethernet FCS residue %h",crc);
    if (frame[42] != 0 || frame[43] != 8'h44 || frame[44] != 0 || frame[45] != 8'h43 ||
        frame[286] != 8'h63 || frame[287] != 8'h82 || frame[288] != 8'h53 || frame[289] != 8'h63)
      $fatal(1,"frame is not a DHCP client request");
    if (!rx_seen || rx_reads == 0) $fatal(1,"RGMII loopback did not reach RX slot and SPL driver");
    $display("PASS: looped-back frame passed MAC CRC and CPU driver read RX slot (%0d reads)", rx_reads);
    $display("PASS: DHCP Ethernet preamble/broadcast/IPv4 byte order, frame %0d bytes", length);
    if (!cl2_mode_loaded) $fatal(1, "SDRAM initialization was not observed at the pins");
    $display("PASS: SPL SDRAM precharge, refreshes and CL2 mode set before Ethernet");
    $display("PASS: actual SPL Ethernet register accesses and RGMII TX frame");
    $finish;
  end
endmodule
