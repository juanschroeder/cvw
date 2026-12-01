# ULX5M-GS LiteDRAM IP

Normal builds consume the frozen W32 Verilog and the matching headers
from this directory. The controller is 25 MHz SDR with one x16 rank, CAS
latency 2, and a falling-edge SDRAM sampling clock. Firmware sees 64 MiB at
`0x80000000` and the LiteDRAM CSR window at `0x100f0000`.

For manual regeneration, use the existing LiteX environment. The archived
Genesys 2/Nexys v9 recipe records LiteX `777d97377`, LiteDRAM `92d058f`
(`wbuf_fix`), and Migen `e19524c`. The GateMate Verilog records LiteX
`777d97377`. Its historical LiteDRAM and Migen revisions were not embedded
in the generated output. Verify the output against the checked-in RTL and
headers before replacing them.

The original programmatic configuration is below. Run it in the LiteX
environment and call `generate_sdram(output)`
with a staging directory containing `ulx5m/include/generated/`.
Copy the reviewed results into the source tree. Normal Make targets never
run this generator.

```python
def generate_sdram(output):
    """Regenerate the checked-in ULX5M-GS LiteDRAM core and headers."""
    from migen import ClockSignal
    from litex.build.colognechip.platform import CologneChipPlatform
    from litex.build.generic_platform import Pins
    from litex.build.io import DDROutput
    from litex.soc.integration.export import get_csr_header
    from litedram import gen
    from litedram.modules import SDRModule, _TechnologyTimings, _SpeedgradeTimings
    from litedram.phy.gensdrphy import GENSDRPHY
    from litedram.init import get_sdram_phy_c_header

    class IS42VM16320(SDRModule):
        # ULX5M-GS reference target_soc.py, IS42VM16320E-75BLI.
        nbanks, nrows, ncols = 4, 8192, 1024
        technology_timings = _TechnologyTimings(
            tREFI=7600, tWTR=(2, None), tCCD=(1, None), tRRD=None)
        speedgrade_timings = {"default": _SpeedgradeTimings(
            tRP=22.5, tRCD=22.5, tWR=15, tRFC=(None, 80), tFAW=None, tRAS=45)}

    class BoardSDRPHY(GENSDRPHY):
        def __init__(self, pads, sys_clk_freq):
            super().__init__(pads, sys_clk_freq, cl=2)

    gen.litedram_phys.GENSDRPHY = BoardSDRPHY
    platform = CologneChipPlatform("CCGM1A1", io=[("sdram_clock", 0, Pins(1))],
                                    toolchain="peppercorn")
    config = dict(cpu=None, memtype="SDR", sdram_phy=BoardSDRPHY, sdram_module=IS42VM16320,
                  sys_clk_freq=25e6, input_clk_freq=25e6, sdram_module_nb=2, sdram_rank_nb=1,
                  cmd_buffer_depth=2, user_ports={"axi": dict(type="axi", data_width=32, id_width=2)})
    soc = gen.LiteDRAMCore(platform, config)
    # Launch on rising sys, sample at the pad on the falling sys edge.
    soc.specials += DDROutput(0, 1, platform.request("sdram_clock"), ClockSignal("sys"))
    soc.finalize()
    headers = output / "ulx5m/include/generated"
    (headers / "csr.h").write_text(get_csr_header(
        soc.csr_regions, soc.constants, csr_base=0x100f0000, with_csr_base_define=False))
    settings = soc.sdram.controller.settings
    (headers / "sdram_phy.h").write_text(get_sdram_phy_c_header(
        settings.phy, settings.timing, settings.geom))
    fragment = soc.get_fragment()
    platform.finalize(fragment)
    name = "litedram_ulx5m_w32"
    platform.get_verilog(fragment, name=name).write(str(output / (name + ".v")))
```
