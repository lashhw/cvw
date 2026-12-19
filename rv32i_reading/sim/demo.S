// Minimal RV32I demo: every instruction highlights a core 5-stage pipeline mechanism.
.section .text.init, "ax"
.globl _start
_start:
  // 1. ALU + forwarding (EX->EX = 2, MEM->EX = 1)
  addi t0, zero, 10        // t0 = 10
  addi t1, t0, 5           // t1 = 15 (fwd A=2)
  add  t2, t0, t1          // t2 = 25 (fwd A=1, B=2)
  sub  t3, t2, t0          // t3 = 15 (fwd A=2)

  // 2. Structural & data hazards: StoreStallD then LoadStallD (+ FlushE)
  la   a0, scratch
  sw   t2, 0(a0)           // store 25
  lw   a1, 0(a0)           // triggers STALL(store-load)
  add  a2, a1, t0          // triggers STALL(load-use) -> a2 = 35

  // 3. Subword byte store and signed vs unsigned load
  addi a3, zero, -2        // 0xfffffffe
  sb   a3, 4(a0)
  lb   a4, 4(a0)           // -2 (also triggers STALL(store-load))
  lbu  a5, 4(a0)           // 254

  // 4. Branch not-taken, branch taken (FlushD/FlushE), and jal/jalr
  beq  t0, t1, fail        // not taken
  blt  t0, t1, ok          // taken -> flushes j fail
  j    fail
ok:
  jal  ra, double_a2       // a2 = 70

  // 5. Combined self-check: (-2) + 254 + 70 = 322
  add  a6, a4, a5
  add  a6, a6, a2
  addi s0, zero, 322
  bne  a6, s0, fail
  addi t0, zero, 1         // PASS
  j    write_tohost
fail:
  addi t0, zero, 3         // FAIL

write_tohost:
  la   t1, tohost
  sw   t0, 0(t1)
done:
  j    done

double_a2:
  add  a2, a2, a2
  jalr zero, ra, 0

.section .tohost, "aw"
.align 3
.globl tohost
tohost:  .word 0, 0

.data
.align 2
scratch: .word 0, 0
