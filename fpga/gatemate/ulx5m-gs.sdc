# CPU20 and TX125/TXC90 clocks are derived from actual CC_PLL parameters.
create_clock -name clk25 -period 40.0 [get_ports clk25]
# External KSZ9031 RXC at 1 Gb/s. This is independent of both local PLLs.
create_clock -name rgmii_rx -period 8.0 [get_ports rgmii_clocks_rx]
# No false paths or relaxed timing. This nextpnr supports no I/O delays;
# report clock-domain checks and external RGMII skew as separate limitations.
