# ULX5M-GS v005 / GateMate A1

The board uses a 25 MHz reference, a 20 MHz RV32IMA CPU and AXI/AHB/APB,
64 MiB SDRAM at `0x80000000`, and Gigabit RGMII. The 64 KiB ROM array
leaves 60 KiB for SPL starting at `0x1000`. UART is 115200 baud, 8N1.
The board configuration is `fpgaulx5mgsvexsoc` in `config/derivlist.txt`.
The optional status LEDs show reference heartbeat, PLL lock, CPU reset
release and system heartbeat.

On a Linux x86-64 host, install the standard build tools, CMake, Ninja,
Git, curl, CA certificates, Boost (program-options, iostreams and thread)
and Eigen development headers. SPL also needs the RISC-V bare-metal tools
(default prefix `riscv-none-elf-`). Put `openFPGALoader` on PATH for programming.

```sh
make -C fpga/generator gatemate-toolchain
```

This prepares OSS CAD Suite 2026-11-07 and nextpnr commit
`937c770c2a619ebc842755436b566095e7500b8f` in `fpga/gatemate/.toolchain/`.
The board's patch fixes a timing-report crash on related clocks that have
no same-clock paths. Ordinary builds reuse the prepared tools. Set
`OSS_CAD_SUITE`, `GATEMATE_YOSYS`, `GATEMATE_NEXTPNR`, or `GATEMATE_GMPACK`
to use tools at other paths.

```sh
make -C fpga/generator ulx5mgsvexsoc                  # strict setup and hold
make -C fpga/generator gatemate-bitstream-experimental # explicitly allow timing failures
make -C fpga/generator gatemate-flash                 # program the experimental image
```

The flow uses STATIC/router2, SPEED/WORST, seed 2 and a 600-second limit.
`GATEMATE_SEED` and `GATEMATE_PNR_TIMEOUT` override the seed and limit.
The default build directory is `fpga/generator/build/ulx5mgsvexsoc/current/`.
Use the same `GATEMATE_BUILD` for building and flashing if you override it.
See `synth.log`, `pnr.log` and `pnr-report.json` for resource and timing reports.

Strict builds write `design.bit` only when nextpnr succeeds, including its
setup and hold checks. Existing CPU/RGMII paths can fail timing. The experimental
target still requires successful routing and legality checks and writes
`design-experimental-timing-failing.bit`. External I/O delay constraints
are not fully supported by the pinned nextpnr.

Flashing uses FT232 JTAG at 1 MHz and writes SRAM. It does not rebuild.
Set `GATEMATE_BITSTREAM` to flash a specific image. If startup stalls,
power-cycle and reprogram. Loading the blink image first has also helped.

```sh
make -C fpga/generator gatemate-blink      # independent 25 MHz oscillator test
make -C fpga/generator gatemate-clint-sim  # CPU/SPL, Ethernet and CLINT regressions
make -C fpga/generator gatemate-check-reset
```

The ULX5M clock startup qualifier follows the LiteX
[StickyLock implementation](https://github.com/goran-mahovlic/ulx5m-litex-ai/blob/main/ulx5m-gs-linux-sbc/gateware/sticky_lock.py).
