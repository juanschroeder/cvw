/* Sv32 PTE word-lane regression. Raw image also runs as QC SPL payload. */
#ifndef PTW_ITERS
#define PTW_ITERS 1
#endif
#if PTW_ITERS < 1
#error "PTW_ITERS must be positive"
#endif
#ifndef PTW_GROUPS
#define PTW_GROUPS 1024
#endif
#if PTW_GROUPS < 1 || PTW_GROUPS > 1024
#error "PTW_GROUPS must be 1..1024"
#endif
.option norelax
.option norvc
.section .text
.globl _start
_start:
  csrw mie,zero
  csrr s0,mhartid
  li t0,0x20000
  csrc mstatus,t0
  li s8,0
  li s1,0x80010000
  slli t0,s0,6
  add s1,s1,t0
  li s2,0
  li s3,0
  li s4,0
  li s5,0
  li t0,1
  csrw 0x7c0,t0
  csrw 0x7c1,t0
  la t0,trap
  csrw mtvec,t0
  li t0,-1
  csrw pmpaddr0,t0
  li t0,0x1f
  csrw pmpcfg0,t0
  /* Only hart 0 initializes RAM. The gate is inside the loaded image,
   * so secondaries never depend on uninitialized DDR contents.
   */
  bnez s0,wait_init
  li t0,0x80010000
  li t1,0x80080000
clear_ram:
  sw zero,0(t0)
  addi t0,t0,4
  bltu t0,t1,clear_ram
  li t0,0x80020100
  li t1,0x040000cf
  sw t1,0(t0)
  li t0,0x80020800
  li t1,0x200000cf
  sw t1,0(t0)
  li t0,0x80020400
  li t1,0x20008401
  li t2,16
root_tables:
  sw t1,0(t0)
  addi t0,t0,4
  addi t1,t1,1024
  addi t2,t2,-1
  bnez t2,root_tables
  li t0,0x80021000
  li t1,0x80031000
  li t2,0x2000e04b
  li t3,0x2000e44b
leaf_tables:
  sw t2,0(t0)
  sw t3,4(t0)
  sw t2,56(t0)
  sw t3,60(t0)
  addi t0,t0,64
  bltu t0,t1,leaf_tables
  la t0,code_a
  li t1,0x80038000
  li t2,12
copy_a:
  lw t3,0(t0)
  sw t3,0(t1)
  addi t0,t0,4
  addi t1,t1,4
  addi t2,t2,-4
  bnez t2,copy_a
  la t0,code_b
  li t1,0x80039000
  li t2,12
copy_b:
  lw t3,0(t0)
  sw t3,0(t1)
  addi t0,t0,4
  addi t1,t1,4
  addi t2,t2,-4
  bnez t2,copy_b
  fence rw,w
  la t0,init_gate
  li t1,1
  sw t1,0(t0)
wait_init:
  la t0,init_gate
  lw t1,0(t0)
  beqz t1,wait_init
  fence r,rw
  fence.i
  /* Every hart verifies all 1024 root entries and all 16384 leaf slots. */
  li s6,0x80020000
  li s7,0x80031000
verify_initial_ptes:
  mv a0,s6
  jal ra,expected_pte
  lw t4,0(s6)
  bne t4,a1,initial_pte_bad
  addi s6,s6,4
  bltu s6,s7,verify_initial_ptes
  sw s0,4(s1)
  li t0,1
  fence rw,w
  sw t0,0(s1)
  li t0,0x80010000
  li t1,4
ready:
  lw t2,0(t0)
  beqz t2,ready
  addi t0,t0,64
  addi t1,t1,-1
  bnez t1,ready
  bnez s0,wait_verified
  la a1,initial_pass
  jal ra,puts
  fence rw,w
  la t0,init_gate
  li t1,2
  sw t1,0(t0)
wait_verified:
  la t0,init_gate
  lw t1,0(t0)
  li t2,2
  bne t1,t2,wait_verified
  fence r,rw
  li t0,0x80080020
  csrw satp,t0
  sfence.vma zero,zero
  li t0,0x1800
  csrc mstatus,t0
  li t0,0x800
  csrs mstatus,t0
  la t0,supervisor
  csrw mepc,t0
  mret
supervisor:
  li s2,PTW_ITERS
iteration:
  li s8,0
group:
  li s3,0
  /* Sweep every 64 groups. Across all groups the PTE working set is
   * itself 64 KiB, twice the private D-cache capacity.
   */
  andi t0,s8,63
  bnez t0,case
  /* Every hart writes its private 64 KiB, then reads peer lines.
   * This exceeds each 32 KiB D-cache and creates dirty snoop traffic.
   */
  li t0,0x80040000
  slli t1,s0,16
  add t0,t0,t1
  li t1,1024
write_traffic:
  sw t1,0(t0)
  addi t0,t0,64
  addi t1,t1,-1
  bnez t1,write_traffic
  li t0,0x80040000
  addi t1,s0,1
  andi t1,t1,3
  slli t1,t1,16
  add t0,t0,t1
  li t1,1024
read_traffic:
  lw t2,0(t0)
  addi t0,t0,64
  addi t1,t1,-1
  bnez t1,read_traffic
  fence rw,rw
case:
  li t0,0x80010100
  lw t0,0(t0)
  bnez t0,halt
  /* Even cases use code A, odd cases use code B. */
  andi t0,s3,1
  li s5,0x13572468
  beqz t0,signature_ready
  li s5,0x24681357
signature_ready:
  li s4,0x40000000
  li t0,2
  bltu s3,t0,control
  addi t0,s3,12
  j address_ready
control:
  mv t0,s3
address_ready:
  slli t0,t0,12
  add s4,s4,t0
  /* group*16 pages. Odd multiplier permutes 1024 PTE cache lines. */
  li t0,127
  mul t0,s8,t0
  andi t0,t0,1023
  slli t0,t0,16
  add s4,s4,t0
  sfence.vma zero,zero
  jalr ra,0(s4)
  bne a0,s5,mismatch
  /* Preserve case IDs, but execute 0,1,3,2 (offsets 0,4,60,56). */
  li t0,1
  beq s3,t0,next_case_3
  li t0,3
  beq s3,t0,next_case_2
  li t0,2
  beq s3,t0,group_done
  li s3,1
  j case
next_case_3:
  li s3,3
  j case
next_case_2:
  li s3,2
  j case
group_done:
  li t0,0x80010100
  lw t0,0(t0)
  bnez t0,halt
  addi s8,s8,1
  li t0,PTW_GROUPS
  bltu s8,t0,group
  addi s2,s2,-1
  bnez s0,progress_done
  la a1,progress
  jal ra,puts
  mv a0,s2
  jal ra,hex
  la a1,newline
  jal ra,puts
progress_done:
  bnez s2,iteration
  li t0,2
  fence rw,w
  sw t0,0(s1)
  bnez s0,halt
  li t0,0x80010000
  li t1,4
finished:
  lw t2,0(t0)
  li t3,2
  bne t2,t3,finished
  addi t0,t0,64
  addi t1,t1,-1
  bnez t1,finished
  la a1,pass
  jal ra,puts
halt:
  wfi
  j halt
initial_pte_bad:
  li s2,-1
  li s3,-1
  mv s4,s6
  mv s5,a1
  mv a0,t4
  j trap
mismatch:
  ecall
.balign 4
trap:
  /* Save evidence before UART routines clobber temporaries. */
  sw s8,44(s1)
  sw s2,8(s1)
  sw s3,12(s1)
  sw s4,16(s1)
  sw s5,20(s1)
  sw a0,24(s1)
  csrr t0,mcause
  sw t0,28(s1)
  csrr t0,mepc
  sw t0,32(s1)
  csrr t0,mtval
  sw t0,36(s1)
  csrr t0,satp
  sw t0,40(s1)
  mv s10,s4
  /* M-mode physical reads. Do not follow a potentially corrupt root PPN:
   * snapshot the leaf at its known expected physical address instead.
   * These reads can be serviced by coherent caches, not only DRAM.
   */
  li t1,0x20000
  csrc mstatus,t1
  li t1,-1
  sw t1,48(s1)
  sw t1,52(s1)
  sw t1,56(s1)
  sw t1,60(s1)
  li t1,0x80080020
  bne t0,t1,pte_snapshot_done
  li t1,0x40000000
  bltu s4,t1,pte_snapshot_done
  li t1,0x44000000
  bgeu s4,t1,pte_snapshot_done
  srli t0,s4,22
  addi t1,t0,-256
  slli t2,t1,10
  li t3,0x20008401
  add t2,t2,t3
  sw t2,52(s1)
  slli t0,t0,2
  li t2,0x80020000
  add t0,t0,t2
  lw t2,0(t0)
  sw t2,48(s1)
  slli t1,t1,12
  li t0,0x80021000
  add t1,t1,t0
  srli t0,s4,12
  andi t0,t0,1023
  slli t0,t0,2
  add t1,t1,t0
  mv s10,t1
  lw t2,0(t1)
  sw t2,56(s1)
  andi t0,s3,1
  li t2,0x2000e04b
  beqz t0,expected_leaf_ready
  li t2,0x2000e44b
expected_leaf_ready:
  sw t2,60(s1)
pte_snapshot_done:
  fence rw,w
  li t0,0x80010100
  li t1,1
  amoswap.w.aqrl t2,t1,(t0)
  bnez t2,halt
  /* Capture before UART output. Buffer holds 16 actual/expected pairs,
   * then eight last-beat rereads as actual56/expected56/actual60/expected60.
   */
  andi s10,s10,-64
  li s9,0x80010400
  slli t0,s0,8
  add s9,s9,t0
  mv s7,s9
  li t0,0x80020000
  bltu s10,t0,no_line_snapshot
  li t0,0x80031000
  bgeu s10,t0,no_line_snapshot
  li s6,0
  li s11,0
snapshot_line:
  slli a0,s6,2
  add a0,a0,s10
  jal ra,expected_pte
  lw t4,0(a0)
  sw t4,0(s7)
  sw a1,4(s7)
  beq t4,a1,line_word_matches
  li t0,1
  sll t0,t0,s6
  or s11,s11,t0
line_word_matches:
  addi s7,s7,8
  addi s6,s6,1
  li t0,16
  bltu s6,t0,snapshot_line
  li s6,8
snapshot_last:
  fence r,r
  lw t4,56(s10)
  lw t5,60(s10)
  sw t4,0(s7)
  sw t5,8(s7)
  addi a0,s10,56
  jal ra,expected_pte
  sw a1,4(s7)
  addi a0,s10,60
  jal ra,expected_pte
  sw a1,12(s7)
  addi s7,s7,16
  addi s6,s6,-1
  bnez s6,snapshot_last
  j have_line_snapshot
no_line_snapshot:
  li s10,0
have_line_snapshot:
  la a1,error
  jal ra,puts
  mv s6,s1
  li s7,16
print_record:
  lw a0,0(s6)
  jal ra,hex
  addi s6,s6,4
  addi s7,s7,-1
  bnez s7,print_record
  la a1,newline
  jal ra,puts
  beqz s10,dump_finished
  la a1,line_header
  jal ra,puts
  mv a0,s10
  jal ra,hex
  mv a0,s11
  jal ra,hex
  la a1,newline
  jal ra,puts
  mv s6,s9
  li s7,16
print_line:
  lw a0,0(s6)
  jal ra,hex
  lw a0,4(s6)
  jal ra,hex
  la a1,newline
  jal ra,puts
  addi s6,s6,8
  addi s7,s7,-1
  bnez s7,print_line
  la a1,reread_header
  jal ra,puts
  li s7,8
print_rereads:
  li s8,4
print_reread_word:
  lw a0,0(s6)
  jal ra,hex
  addi s6,s6,4
  addi s8,s8,-1
  bnez s8,print_reread_word
  la a1,newline
  jal ra,puts
  addi s7,s7,-1
  bnez s7,print_rereads
dump_finished:
  la a1,failure_end
  jal ra,puts
  j halt
puts:
  li t0,0x10000000
1: lbu t1,0(a1)
  beqz t1,3f
2: lbu t2,5(t0)
  andi t2,t2,32
  beqz t2,2b
  sb t1,0(t0)
  addi a1,a1,1
  j 1b
3: ret
hex:
  li t3,28
  li t0,0x10000000
1: srl t1,a0,t3
  andi t1,t1,15
  addi t1,t1,48
  li t2,58
  bltu t1,t2,2f
  addi t1,t1,39
2: lbu t2,5(t0)
  andi t2,t2,32
  beqz t2,2b
  sb t1,0(t0)
  addi t3,t3,-4
  bgez t3,1b
  li t1,32
  sb t1,0(t0)
  ret
/* Pure expected-value calculation for physical root/leaf storage. */
expected_pte:
  li a1,0
  li t0,0x80021000
  bgeu a0,t0,expected_leaf
  li t0,0x80020000
  sub t0,a0,t0
  srli t0,t0,2
  li t1,64
  beq t0,t1,expected_uart
  li t1,512
  beq t0,t1,expected_ddr
  addi t0,t0,-256
  li t1,16
  bgeu t0,t1,expected_done
  slli t0,t0,10
  li a1,0x20008401
  add a1,a1,t0
  ret
expected_uart:
  li a1,0x040000cf
  ret
expected_ddr:
  li a1,0x200000cf
  ret
expected_leaf:
  andi t0,a0,63
  beqz t0,expected_a
  li t1,56
  beq t0,t1,expected_a
  li t1,4
  beq t0,t1,expected_b
  li t1,60
  bne t0,t1,expected_done
expected_b:
  li a1,0x2000e44b
  ret
expected_a:
  li a1,0x2000e04b
expected_done:
  ret
initial_pass: .asciz "PTE INIT VERIFIED all four harts\n"
line_header: .asciz "PTE LINE physical base, mismatch bitmap, then 16 actual/expected pairs\n"
reread_header: .asciz "LAST BEAT 8 rereads: actual56 expected56 actual60 expected60\n"
failure_end: .asciz "PTW FAILURE END\n"
newline: .asciz "\n"
progress: .asciz "PTW progress remaining "
pass: .asciz "PASS Sv32 PTE offsets 0 4 56 60 four harts\n"
error: .asciz "FAIL Sv32 record: state hart remaining case va expected observed mcause mepc mtval satp group root_actual root_expected leaf_actual leaf_expected\n"
/* Templates are copied to the same physical executable pages at startup. */
.balign 4
code_a:
  li a0,0x13572468
  ret
code_b:
  li a0,0x24681357
  ret
init_gate: .word 0
