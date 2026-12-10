# CVWSOC simulation

The cvwsoc Makefile, testbench and Verilator wrapper .cpp file enables:
- QEMU-boot Yocto generated binaries for basic testing of the binaries
- Generation of 'preload' images to be used later for ROM/RAM preload (much faster verilation)
- QEMU-boot with the RAM image generated above to test that the contents of the image are correct
- Fully verilate system boot on a reduced CVWSOC (see details below). Serial console interaction is possible.
- Generate a full .fst trace of your run. The depth of the trace is limited to top signals by default because it needs a lot of disk space.


Remarks:
- This setup assumes by default a Yocto build output ('deploy' folder) of the 'cvwsoc-virt' MACHINE and the 'tiny' image. See 'kas-cvwsoc' repo (https://github.com/juanschroeder/kas-cvwsoc)
    * There's a default path used. CVWSOC_DEPLOY_ROOT *must* be overridden from the command line.
- Verilation testbench creates a /dev/pts/nn serial interface where serial output and also INPUT can be handled
- all targets above allow to do the boot on OpenSBI->Linux and OpenSBI->U-boot->Linux. For only u-boot the user needs to press a key during u-boot.
- There are lots of parameters that can be overridden from the command line, too many to mention here.
- Verilation speed in Mhz is printed in the UART outputs (shell, or .out file, not in /dev/pts/.. one)
- For the moment RAM images are 1 GB in size, so for 'playing' with linux and u-boot at least 2GB are needed.
- Currently a .cpio initrd image is assumed because it was found to be the fastest. But this needs to be investigated further.
- Trace generation slows down simulation, so it is disabled by default.


# Known issues and limitations:
- Using THREADS > 1 makes simulation SLOWER.
- The runcmd-* targets, which should run a command on the shell as soon as the prompt is reached, are not fully working yet


# Dependencies:
- verilator (tested: v5.036)

### Device trees

Simulation uses the selected Yocto deploy directory’s `dts/` sources. `CVWSOC_DTS_CPU` defaults to `wally`, `wallyrv32`, `cva6`, `cva6rv32`, or `vexrv32` from the selected core. `CVWSOC_DTS_NAME` defaults to `cvwsoc-${CVWSOC_DTS_CPU}-virt`. Override `CVWSOC_DTS_SRC` for an explicit input.

`linux/genCvwsocDts.py` writes a local wrapper with boot arguments and initrd, JFFS2, or SDHCI settings. The deployed sources remain untouched; Python 3 and dtc are required. Generated wrappers refer to the deployed source by absolute path. Keep the deploy directory available when recompiling them. `EXTERNAL_DTB` retains its existing final-replacement behavior.

The generated simulation DTB is shared by OpenSBI, generic U-Boot proper, and
Linux. U-Boot must be configured to use the firmware DTB (`CONFIG_OF_BOARD`);
its RISC-V board hook takes the pointer passed by OpenSBI in `a1`. The scripts
no longer require or load a separate deploy-folder `uboot-*.dtb` at
`0x80350000`. QEMU's `-dtb` supplies the firmware tree, and the same generated
file is also placed at `KERNEL_DTB_ADDR` for explicit kernel boot commands.
U-Boot may relocate its control tree and pass that copy to Linux through
`fdtcontroladdr`; those are copies of the same description, not separate
U-Boot and kernel DTB artifacts. Regenerate preload images after changing the
generated DTB or U-Boot binary.


### UART console

TX is automatically accelerated when the UART is compiled by Verilator. No
extra command-line option, firmware baud change, or device-tree baud setting
is needed. The wrapper prints the RX baud and the `picocom` command at startup;
use that command, normally `picocom -q -b 115200 /dev/pts/...`.

In Verilator, the transmitter advances its 16x bit counter on every bus clock
instead of waiting for the programmed baud divider. At a 100 MHz bus clock,
TX wire timing is therefore 6.25 Mbaud. FIFO, status, and interrupt logic remain
in use, but TX-ready and empty conditions occur sooner. Internal UART loopback
retains the programmed baud timing. FPGA and non-Verilator builds retain normal
TX timing.

The PTY output path captures UART transmit-register writes; it does not decode
`UARTSout`, so the accelerated TX waveform needs no matching terminal baud.
RX remains a timed 8N1 serial waveform at 115200 baud by default. The existing
`+UART_BAUD` and `+UART_BIT_PS` overrides remain available for other firmware,
but are not needed to enable TX acceleration.

Keep the device tree's UART clock accurate. With `UART_PRESCALE=0`, the UART
reference is the bus clock: `1e9 / BUS_CLK_PERIOD_NS` Hz. The default 10 ns
period gives 100 MHz. The inherited `clocks = <&busclk>` in `cvwsoc.dtsi` is
appropriate; remove virtual-target overrides that delete `clocks` and replace
it with an unrelated UART `clock-frequency`. A shared QEMU DTB also requires
QEMU's UART model to match that clock. OpenSBI's current UART parser does not
resolve `clocks`; without a UART-local `clock-frequency`, it preserves the
existing divisor. U-Boot can resolve the clock reference.

For U-Boot configured to use the firmware DTB, changing the deployed DTS and
regenerating the preload images updates its clock description too; no embedded
U-Boot DTB rebuild is needed. TX acceleration itself requires only rebuilding
the Verilator model; existing correct firmware and preload images can be reused.

## Boot ROM firmware

Select a system derivative with `BOOTROM_CVWSOC 1` in `config/derivlist.txt` and choose `SPL_PROFILE=sd` or `net`. The SPL virtual profile selects its standalone minimal `cvwsoc-spl-virt`
device tree (100 MHz UART/CLINT) and uses the simulator RAM model. It has no
dependency on the Yocto/U-Boot proper device trees described above. Use
`BOOTROM=1` to run the legacy Wally ROM. Optional peripherals default off. Enable them explicitly with
`SDHCI=1`, `DMA=1`, `I2S=1`, or `WISHBONE=1`. Clean the testbench before reusing a work directory with
different elaboration flags.

Run the existing derivation step before simulation on a clean tree and after
changing configuration sources. Missing/stale derived headers cannot select
SPL correctly; this Makefile does not derive them automatically.

```sh
make -C sim deriv
make -j4 -f sim/verilator/Makefile.cvwsoc run-cvwsoc-uboot \
  RV32=1 CONFIG=fpgagenesys2rv32splsoc SPL_PROFILE=sd SDHCI=1 CROSS_COMPILE=riscv-none-elf-
```

SPL uses its own minimal DTS, ISA and SD/network fragments. The hardware
configuration supplies `BOOTROM_CVWSOC`; `BOOTROM=1` alone selects ROM execution,
not its firmware. Firmware-only builds likewise require derived headers:

```sh
make -C fpga/generator cvwsoc-spl board=genesys2rv32soc \
  boardconfig=genesys2rv32splsoc SPL_DEVICE_TREE=cvwsoc-spl-genesys2rv32 \
  SPL_PROFILE=sd CROSS_COMPILE=riscv-none-elf-
```

FPGA board targets derive during their existing preprocessing step and select
SPL versus legacy ZSBL afterward. ROM/SRAM limits and initialization-image
checks remain in the shared SPL rules.
