`timescale 1ns/1ps
// Real VexRiscv, ROM, SRAM and CVWSoC fabric. Primary ULX5M 20 MHz/115200 test.
module gatemate_soc_tb;
  logic clk25 = 0, resetn = 1;
  wire tx;
  wire [7:0] led;
  wire eth_txclk, eth_txctl;
  wire [3:0] eth_txdata;
  wire sdram_clk, sdram_cke, sdram_cs_n, sdram_ras_n, sdram_cas_n, sdram_we_n;
  wire [12:0] sdram_a;
  wire [1:0] sdram_ba, sdram_dm;
  wire [15:0] sdram_dq;
  fpgaTopUlx5mSoC dut (
    .clk25, .resetn, .UARTSin(1'b1), .UARTSout(tx), .led,
    .rgmii_clocks_rx(eth_txclk), .rgmii_rx_ctl(eth_txctl), .rgmii_rx_data(eth_txdata),
    .rgmii_clocks_tx(eth_txclk), .rgmii_tx_ctl(eth_txctl), .rgmii_tx_data(eth_txdata),
    .sdram_clk, .sdram_cke, .sdram_cs_n, .sdram_ras_n, .sdram_cas_n,
    .sdram_we_n, .sdram_a, .sdram_ba, .sdram_dm, .sdram_dq
  );
  always #20 clk25 = ~clk25;
  localparam longint BIT_NS = 8800; // divisor 11 at the qualified 20 MHz clock.
  logic [31:0] rom_words [0:15359];
  initial begin
    $readmemh("boot.mem", rom_words);
    #1;
    dut.\cpu.gen_cpu_vexriscv.vexriscv.core.DebugPlugin_haltIt = 1'b1;
    dut.\cpu.gen_cpu_vexriscv.vexriscv.core.DebugPlugin_stepIt = 1'b1;
    dut.\cpu.gen_cpu_vexriscv.vexriscv.core.DebugPlugin_godmode = 1'b1;
    wait (dut.rst_n === 1'b1);
    #1;
    if (dut.\cpu.gen_cpu_vexriscv.vexriscv.core.DebugPlugin_haltIt ||
        dut.\cpu.gen_cpu_vexriscv.vexriscv.core.DebugPlugin_stepIt ||
        dut.\cpu.gen_cpu_vexriscv.vexriscv.core.DebugPlugin_godmode )
      $fatal(1, "CPU startup did not reset the debug plugin");
    $display("PASS: CPU startup reset clears adverse debug halt/step state");
    wait (dut.\cpu.gen_cpu_vexriscv.vexriscv.i_arvalid && dut.\cpu.gen_cpu_vexriscv.vexriscv.i_arready );
    if (dut.\cpu.gen_cpu_vexriscv.vexriscv.i_araddr != 32'h1000)
      $fatal(1, "first instruction fetch is not at 0x1000");
    wait (dut.\cpu.gen_cpu_vexriscv.vexriscv.i_rvalid && dut.\cpu.gen_cpu_vexriscv.vexriscv.i_rready );
    if (dut.\cpu.gen_cpu_vexriscv.vexriscv.i_rdata !== rom_words[0])
      $fatal(1, "first instruction response differs from boot.mem");
    $display("PASS: first CPU ROM fetch at 0x1000 matches SPL");
  end
  // XIP startup must initialize writable state; FPGA zero-fill must not mask it.
  initial begin
    #2;
    for (int word=0; word<4096; word++)
      dut.\ahb.system.ram.ramgen.ram.memory.ram.RAM [word] = 32'ha5a5a5a5;
  end
  string line = "";
  integer banners = 0;
  logic [7:0] value;
  initial forever begin
    @(negedge tx);
    #(BIT_NS/2);
    if (tx !== 0) $fatal(1, "invalid UART start bit");
    for (integer i=0; i<8; i++) begin #BIT_NS; value[i] = tx; end
    #BIT_NS;
    if (tx !== 1) $fatal(1, "invalid UART stop bit");
    if (value == 10) begin
      $display("UART: %s", line);
      $fflush();
      if (line.len() >= 10 && line.substr(0,9) == "U-Boot SPL") begin
        banners++;
        $display("PASS: actual SPL UART banner");
      end
      line = "";
    end else line = {line, value};
  end
endmodule
