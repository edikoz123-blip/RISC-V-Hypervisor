.include "M-mode.s"

.equ PMP_R,              0x01
.equ PMP_W,              0x02
.equ PMP_X,              0x04
.equ PMP_A_NAPOT,        0x18
.equ PMP_L,              0x80

.equ MSTATUS_CLEAR_MASK, 0x000EFFEA   # Clears SIE, MIE, SPIE, UBE, MPIE, VS, MPP, FS, MPRV, SUM, MXR
.equ MSTATUS_SET_MASK,   0x00600800   # Sets MPP=01 (HS-mode: 0x800) + TW(21) + TSR(22) (TVM=0 so HV can set HGATP!)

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

    # 5. Harden MSTATUS & Set MPP = 01 (HS-mode) cleanly in one pass
    li           x5, MSTATUS_CLEAR_MASK
    csrrc        x0, CSR_MSTATUS, x5
    li           x5, MSTATUS_SET_MASK
    csrrs        x0, CSR_MSTATUS, x5

    # 6. Load HS-mode sectors directly to 0x20030000 via motherboard storage controller MMIO
    lui          x5, 0x10001        # Motherboard disk/SD controller MMIO base address
    lui          x6, 0x20030        # Destination RAM address for HS-mode (0x20030000)
    li           x7, 1              # Starting sector number on disk
    li           x28, 16            # Number of sectors to read

    sw           x6, 0x04(x5)       # Write destination address (0x20030000) to controller DMA register
    sw           x7, 0x08(x5)       # Write starting sector to controller register
    sw           x28, 0x0C(x5)      # Write sector count
    li           x29, 1             # READ command
    sw           x29, 0x00(x5)      # Trigger hardware controller command!

wait_disk_dma:
    lw           x29, 0x10(x5)      # Read status register from controller
    andi         x29, x29, 1        # Check BUSY bit
    bne          x29, x0, wait_disk_dma # Poll until hardware finishes DMA copy to RAM

    fence        rw, rw             # Ensure all DMA memory writes complete
    fence.i                         # Flush instruction cache so CPU sees new code at 0x20030000!

    # 7. Prepare Hypervisor Entry Point (0x20030000) in MEPC
    lui          x5, 0x20030
    csrrw        x0, CSR_MEPC, x5

    # 8. Hardened PMP Memory Vault (Lowest-numbered matching entry wins)
    # Entry 0: M-Mode Bootloader Vault (0x20000000 - 0x20000FFF, 4KB) -> Unlocked No-Access (0x18) until mret!
    li           x5, 0x080001FF
    csrrw        x0, 0x3B0, x5        # CSR_PMPADDR0

    # Entry 1: Hypervisor Code Region (0x20030000 - 0x2003FFFF, 64KB) -> Locked Read+Execute ONLY (0x9D)
    li           x5, 0x0800DFFF
    csrrw        x0, 0x3B1, x5        # CSR_PMPADDR1

    # Entry 2: Remaining RAM & MMIO -> Locked RWX (0x9F)
    addi         x5, x0, -1
    csrrw        x0, 0x3B2, x5        # CSR_PMPADDR2

    # 9. Scrub working registers & flush TLBs BEFORE locking PMP
    addi         x6, x0, 0
    addi         x7, x0, 0
    addi         x28, x0, 0
    addi         x29, x0, 0
    sfence.vma   x0, x0
    hfence.gvma  x0, x0

    # 10. Apply PMP configs: Entry 0 = 0x18 (No-Access for HS/VS, M-mode can finish mret!), Entry 1 = 0x9D (RX), Entry 2 = 0x9F (RWX)
    li           x5, 0x9F9D18
    csrrw        x0, 0x3A0, x5        # CSR_PMPCFG0
    addi         x5, x0, 0          # Scrub x5 cleanly
    mret                            # Drop immediately to HS-mode at 0x20030000!
   
halt_hart:
    wfi
    beq          x0, x0, halt_hart
