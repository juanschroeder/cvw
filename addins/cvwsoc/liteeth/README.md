# Frozen LiteEth RTL

`liteEthRGMIIExtClock.v` is the checked-in little-endian AXI-Lite MAC/PHY with
external TX 125 MHz and 90-degree TXC inputs. Builds read it directly: no
LiteX/Migen installation, generation or CSR JSON is needed. The legacy
`liteEthRgmiiAXIlite.v` remains the Xilinx implementation.

Manual regeneration only:

1. Activate the existing LiteX environment. The frozen output identifies
   LiteX `777d97377`; do not silently substitute a newer stack. Historical
   Migen/LiteEth revisions were not embedded, so exact regeneration requires
   reviewing the resulting RTL against the frozen file.
2. Recover `sources/fpga/gatemate/liteeth/generate.py` from the external
   `gatemate-cleanup-20261128/pre-cleanup-builds.tar.gz` archive into a staging
   directory. Use `gbe_phy.py` and `mdio_core.py` from reference revision
   `629c62678a79fe83da5a7669f1348c3ab0fac973`, directory
   `ulx5m-gs-linux-sbc/gateware/` in goran-mahovlic/ulx5m-litex-ai.
3. Run `PYTHONHASHSEED=0 python3.11 generate.py <staging-output-directory>`.
   Review the generated Verilog before replacing the frozen source. The
   temporary CSR JSON is useful for review but is not a repository artifact.

The archived recipe uses `SoCMini` with 32-bit AXI-Lite, 32-bit CSRs,
0x800 CSR paging, an 8-bit MAC, little-endian packets, two RX and two TX slots,
preamble/CRC and a system-domain datapath. The reference PHY uses `txc_sel=2`
and `txc_bufg=True`; MDIO programs registers 9=0x0200, 4=0x0001, 0=0x1200.
The original generation timebase is 5 MHz; the checked-in logic remains frozen.
RX buffers are at 0x100d0000, TX at 0x100d1000, MAC CSRs at 0x100d3000;
the wrapper translates CSR requests by subtracting 0x100d2000. Packet buffers
have two 0x800-byte slots per direction. The legacy Xilinx core requires the
existing packet byte/strobe swap; this little-endian core does not.

`axi_to_axil_adapter_split.sv` keeps the validated PULP W32 path and the original
verilog-axi W64 path under width-dependent generate branches. External vendor
sources are unmodified. Direct Slang elaboration of an active W64 vendor branch
still has the documented upstream width-expression limitation; the normal
GateMate target uses W32, while existing Xilinx targets use their original flow.
