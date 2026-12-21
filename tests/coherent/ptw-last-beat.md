# Standalone Sv32 PTW regression

Build this four-hart RV32W64 payload separately with the existing targets.mk.
It runs on the FPGA through the existing SPL loader or in the native simulator.

The four-hart RV32W64 firmware builds Sv32 tables at runtime and checks all
1024 root and 16384 leaf words on every hart before printing:

```
PTE INIT VERIFIED all four harts
```

It then tests 4096 selected PTEs in 16 leaf-table pages (1024 groups). Entries
at offsets 0/56 map to physical code 0x80038000 and return 0x13572468. Entries
at 4/60 map to 0x80039000 and return 0x24681357. Case IDs retain those offsets,
but execution order is 0,1,3,2. Every call follows SFENCE.VMA. Every 64 groups,
each hart sweeps private 64 KiB cacheable data and reads a peer's data.

The pattern was designed for 64-byte cache lines. Production QC now defaults
to 16-byte lines because the 64-byte FPGA failure is unresolved. Running the
same firmware on 16-byte lines is a control experiment. Reproducing the old
geometry requires explicitly selecting 512-bit I/D lines through the normal
config/derivlist.txt mechanism and regenerating/building that configuration.
There is no simulation-only cache geometry override.

Build the existing standalone payload target from the repository root:

```sh
make -f tests/coherent/targets.mk CROSS_COMPILE=riscv-none-elf- \
  PTW_GROUPS=1024 PTW_ITERS=256 multicore-qc-fpga
```

The output is sim/verilator/wkdir/qc-test/ptw-n256-g1024.img. This gives
1,048,576 calls per hart and 4,194,304 total. Hart 0 prints progress after each
pass. Page tables and buffers are initialized at runtime rather than stored in
the image. Check the generated image size before deployment: the existing
OpenSBI partition capacity is 269312 bytes and SPL's loading limit is 1 MiB.

Use the existing four-hart QC SPL bitstream. Back up the SD card's raw
opensbi partition and write the .img there using the existing partition
loading procedure. Preserve FDT and U-Boot partitions. SPL loads the image
at 0x80000000 and releases all harts there. Restore OpenSBI after testing.
No Linux or OpenSBI runtime is used by this payload. Do not write the ELF or
byte-reversed simulation .bin to the partition. No bitstream rebuild is
needed when the existing hardware geometry is the desired test geometry.

For simulation, compile preload files with the same retained firmware rules:

```sh
make -f tests/coherent/targets.mk CROSS_COMPILE=riscv-none-elf- \
  PTW_GROUPS=1024 PTW_ITERS=3 \
  "$PWD/sim/verilator/wkdir/qc-test/ptw-n3-g1024.bin" \
  "$PWD/sim/verilator/wkdir/qc-test/boot.bin"
make -j4 -f sim/verilator/Makefile.cvwsoc CVA6SPQC=1 RV32=1 THREADS=1 \
  CROSS_COMPILE=riscv-none-elf- \
  "$PWD/sim/verilator/wkdir/fpgagenesys2cva6spqcrv32w64soc_cvwsoc/Vtestbench_cvwsoc_full"
sim/verilator/wkdir/fpgagenesys2cva6spqcrv32w64soc_cvwsoc/Vtestbench_cvwsoc_full \
  +BOOTROM_BIN=sim/verilator/wkdir/qc-test/boot.bin \
  +EXT_RAM_BIN=sim/verilator/wkdir/qc-test/ptw-n3-g1024.bin \
  +UART_LOG=sim/verilator/wkdir/qc-test/ptw-uart.log +MAX_CYCLES=17000000
```

Use the normal CLK_PERIOD_NS/BUS_CLK_PERIOD_NS testbench parameters if a
particular clock ratio is required. The generic MAX_CYCLES limit terminates
the simulator. Check the UART log for PASS and absence of FAIL. The former
QC verdict parser and PTW coverage include are no longer in the testbench.

### Failure data and established evidence

The original 16-word record is state, hart, remaining passes, case, VA,
expected signature, observed a0, mcause, mepc, mtval, satp, group,
root_actual, root_expected, leaf_actual, leaf_expected. Records are at
0x80010000+hart*64. A signature mismatch uses S-mode ECALL (mcause=9).
For an instruction page fault (12), a0 can be residual from the preceding
call and is not a returned signature. Initial-verification mismatch uses
remaining=case=0xffffffff and VA is the physical PTE address.

The first failure winner also snapshots the full affected cache line and
eight rereads of words 56/60 in M-mode with MPRV cleared. Buffer address is
0x80010400+hart*256. The first 128 bytes are 16 actual/expected pairs, followed
by eight actual56/expected56/actual60/expected60 records. UART prints the line
base, mismatch bitmap, comparisons and PTW FAILURE END. These are coherent
physical reads after the exception, not independent DDR observations.

FPGA runs with 64-byte lines repeatedly reported initial verification success,
then instruction page faults with correct root PTEs and zero leaf PTEs.
Full-line dumps showed mismatch bitmap 0x0000c000: only the two expected
nonzero words at offsets 56/60 were observed zero. Eight rereads stayed zero.
Examples include VA 0x4005f000 / line 0x80021140 and VA 0x424ff000 / line
0x8002a3c0. Reversing cases shifted failures to case 3, the first access to
that beat. This establishes changed coherent observations, without proving
where data was lost or corrupted.

The binary does not depend on the selected cache-line size. Use this same
payload on the default 16-byte QC configuration and on QC hardware configured
through the normal cache-geometry settings for 64-byte lines. The latter
reproduces the documented FPGA corruption; do not change the test layout to
match the hardware line size. Historical evidence is retained in
/yocto/cvwsoc/cvw_dev/research/coherent/.

On an exception, the observed-signature register can retain the previous
result; use mcause, mtval and the physical PTE dump to identify the failure.
