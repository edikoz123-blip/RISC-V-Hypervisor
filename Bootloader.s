.include "M-mode.s"

.equ PMP_R,              0x01
.equ PMP_W,              0x02
.equ PMP_X,              0x04
.equ PMP_A_NAPOT,        0x18
.equ PMP_L,              0x80

.equ MSTATUS_CLEAR_MASK, 0x000EFFEA   # Clears SIE, MIE, SPIE, UBE, MPIE, VS, MPP, FS, MPRV, SUM, MXR
.equ MSTATUS_SET_MASK,   0x00700800   # Sets MPP=01 (HS-mode: 0x800) + TVM(20) + TW(21) + TSR(22)

.section .text
.globl _start

_start:
    # 0. CLI Equivalent: Disable all interrupts globally (MIE & SIE = 0)
    csrrc        x0, CSR_MSTATUS, 10
    csrrw        x0, CSR_MIE, x0
    csrrw        x0, CSR_MIP, x0

    # 1. Zero-RAM Core Lottery: Read Hardware Hart ID (mhartid = 0xF14)
    csrrs        x5, CSR_MHARTID, x0
    bne          x5, x0, halt_hart

    # 2. Ensure Bare Memory Translation & Block Timing Side-Channels
    csrrw        x0, 0x180, x0        # CSR_SATP = 0 (Bare)
    csrrw        x0, 0x680, x0        # CSR_HGATP = 0 (Bare)
    csrrw        x0, 0x306, x0        # CSR_MCOUNTEREN = 0 (Block cycle/time counters)

    # 3. Enable Core + Hypervisor + Vector Extensions in MISA (0x301) safely via OR (csrrs)
    lui          x5, 0x341
    addi         x5, x5, 0x81
    csrrs        x0, CSR_MISA, x5

    # 4. Delegate all traps to HS-mode (0xFFFF)
    lui          x5, 0x10
    addi         x5, x5, -1
    csrrw        x0, CSR_MEDELEG, x5
    csrrw        x0, CSR_MIDELEG, x5

    # 5. Unlock & Lock Physical Address Space via PMP (-1 = all bits 1)
    addi         x5, x0, -1
    csrrw        x0, CSR_PMPADDR0, x5
    addi         x5, x0, (PMP_A_NAPOT | PMP_R | PMP_W | PMP_X | PMP_L)
    csrrw        x0, CSR_PMPCFG0, x5

    # 6. Harden MSTATUS & Set MPP = 01 (HS-mode) cleanly in one pass
    li           x5, MSTATUS_CLEAR_MASK
    csrrc        x0, CSR_MSTATUS, x5
    li           x5, MSTATUS_SET_MASK
    csrrs        x0, CSR_MSTATUS, x5

    # 7. Execute-In-Place (XIP): Jump directly to Hypervisor at 0x20001000 (Zero RAM!)
    lui          x5, 0x20001
    csrrw        x0, CSR_MEPC, x5
    mret

halt_hart:
    wfi
    beq          x0, x0, halt_hart
