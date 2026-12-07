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

# Memory map:
# ================================================================================
# Bootloader runs at 0x20000000 (Locked Execute-Only via PMP)
# Hypervisor runs at 0x20030000 
# Stage-2 Page Tables sit at 0x80004000 - 0x80009FFF
# Isolated Guest RAM runs at 0x80200000 - 0x803FFFFF (512 x 4KB Pages)
# 0x8000A000 - 0x8000AFFF : DDT (Device Directory Table, 4KB, Zeroed = Drop All)
# 0x8000B000 - 0x8000BFFF : CQ  (Command Queue, 4KB, 256 x 16B entries)
# 0x8000C000 - 0x8000CFFF : FQ  (Fault Queue, 4KB, 128 x 32B entries)
# ================================================================================

_start:
    # 0. Disable all interrupts globally & set M-mode trap vault
    csrrc        x0, CSR_MSTATUS, 10
    csrrw        x0, CSR_MIE, x0
    csrrw        x0, CSR_MIP, x0
    lla          x5, halt_hart
    csrrw        x0, CSR_MTVEC, x5

    # 1. Zero-RAM Core Lottery: Only Hart 0 proceeds
    csrrs        x5, CSR_MHARTID, x0
    bne          x5, x0, halt_hart

    # 2. Bare Memory Translation & Block Timing Side-Channels
    csrrw        x0, 0x180, x0        # CSR_SATP = 0
    csrrw        x0, 0x680, x0        # CSR_HGATP = 0
    csrrw        x0, 0x306, x0        # CSR_MCOUNTEREN = 0

    # 3. Delegate all traps to HS-mode (0xFFFF)
    lui          x5, 0x10
    addi         x5, x5, -1
    csrrw        x0, CSR_MEDELEG, x5
    csrrw        x0, CSR_MIDELEG, x5

    # 4. Harden MSTATUS & Set MPP = 01 (HS-mode)
    li           x5, MSTATUS_CLEAR_MASK
    csrrc        x0, CSR_MSTATUS, x5
    li           x5, MSTATUS_SET_MASK
    csrrs        x0, CSR_MSTATUS, x5

    # 5. Prepare Hypervisor XIP Entry Point (0x20030000) in MEPC
    lui          x5, 0x20030
    csrrw        x0, CSR_MEPC, x5

    # 6. Clean PMP Setup:
    # E0: Bootloader (0x20000000, 4KB) -> Read+Execute (0x1D)
    li           x5, 0x080001FF
    csrrw        x0, 0x3B0, x5        # CSR_PMPADDR0

    # E1: Hypervisor Code (0x20030000, 64KB) -> Locked Read+Execute (0x9D)
    li           x5, 0x0800DFFF
    csrrw        x0, 0x3B1, x5        # CSR_PMPADDR1

    # E2: Remaining RAM & MMIO -> Locked RWX (0x9F)
    addi         x5, x0, -1
    csrrw        x0, 0x3B2, x5        # CSR_PMPADDR2

    li           x5, 0x9F9D1D
    csrrw        x0, 0x3A0, x5        # CSR_PMPCFG0

    # 7. Scrub working register & flush TLBs before privilege drop
    addi         x5, x0, 0
    fence        rw, rw
    fence.i
    sfence.vma   x0, x0
    hfence.gvma  x0, x0

# =============================================================================================
# RISC-V IOMMU (v1.0.1) — Pure Assembly Zero-Trust DMA Lockdown
#
# HOW IT WORKS:
#   The IOMMU acts as a hardware firewall between external DMA devices (PCIe/MMIO)
#   and physical RAM. Every inbound memory access from a device is intercepted
#   and checked against the Device Directory Table (DDT) before touching RAM.
#
# MEMORY LAYOUT (12KB Total, 4KB-Aligned):
#   0x8000A000 - 0x8000AFFF : DDT (Device Directory Table) -> Zeroed = Block ALL DMA
#   0x8000B000 - 0x8000BFFF : CQ  (Command Queue)          -> Hypervisor -> IOMMU commands
#   0x8000C000 - 0x8000CFFF : FQ  (Fault Queue)            -> IOMMU -> Hypervisor error logs
#
# WHY POLLING LOOPS ARE MANDATORY:
#   Unlike internal CPU CSRs, the IOMMU is an asynchronous hardware block on the bus.
#   When we enable a queue or load a table pointer, the hardware sets a BUSY bit
#   while it initializes internal state machines and caches. Writing further commands
#   before BUSY=0 and ON=1 causes undefined hardware behavior or dropped commands.
# =============================================================================================

iommu_init:
    # 1. Zero-out all 3 IOMMU tables in RAM (0x8000A000 - 0x8000D000 = 12KB)
    #    0x8000A000: DDT (Device Directory Table - 4KB, Zeroed = 100% DMA Blocked)
    #    0x8000B000: CQ  (Command Queue - 4KB)
    #    0x8000C000: FQ  (Fault Queue - 4KB)
       # 1. Zero-out all 3 IOMMU tables in RAM (0x8000A000 - 0x8000D000 = 12KB)
    li           x5, 0x8000A000
    li           x6, 0x8000D000
clear_iommu_ram_loop:
    sd           x0, 0(x5)
    addi         x5, x5, 8
    blt          x5, x6, clear_iommu_ram_loop

    fence        rw, rw

    # Load IOMMU MMIO Base Address (0x03010000) into x5
    li           x5, IOMMU_BASE

    # 2. Configure Features Control & Base Pointers for DDT, CQ, and FQ
    sw           x0, IOMMU_FCTL(x5)
    li           x6, 0x0000000020002C03
    sd           x6, IOMMU_CQB(x5)         # Point CQB to 0x8000B000
    li           x6, 0x0000000020003003
    sd           x6, IOMMU_FQB(x5)         # Point FQB to 0x8000C000

    # 3. Activate 1-Level Zeroed DDT (0x8000A000 -> PPN = 0x8000A, Mode = 2)
    li           x6, 0x0000000020002802
    sd           x6, IOMMU_DDTP(x5)
wait_ddtp_ready:
    ld           x7, IOMMU_DDTP(x5)
    andi         x7, x7, DDTP_BUSY_BIT     # Wait until Bit 4 (BUSY) clears
    bne          x7, x0, wait_ddtp_ready

    # ==========================================================================
    # Hermetic PMP Silicon Seal (Lowest-numbered matching entry wins)
    # ==========================================================================
    # Entry 0: M-Mode Bootloader Vault (0x20000000 - 0x20000FFF, 4KB) -> Read+Execute ONLY (0x1D)
    li           x5, 0x080001FF
    csrrw        x0, 0x3B0, x5        # CSR_PMPADDR0

    # Entry 1: Hypervisor Code Region (0x20030000 - 0x2003FFFF, 64KB) -> Locked Read+Execute ONLY (0x9D)
    li           x5, 0x0800DFFF
    csrrw        x0, 0x3B1, x5        # CSR_PMPADDR1

    # Entry 2: IOMMU MMIO Registers (0x03010000 - 0x03010FFF, 4KB) -> Locked No-Access (0x98)
    li           x5, 0x00C041FF
    csrrw        x0, 0x3B2, x5        # CSR_PMPADDR2

    # Entry 3: IOMMU DDT + CQ in RAM (0x8000A000 - 0x8000BFFF, 8KB) -> Locked No-Access (0x98)
    li           x5, 0x20002BFF
    csrrw        x0, 0x3B3, x5        # CSR_PMPADDR3

    # Entry 4: IOMMU FQ in RAM (0x8000C000 - 0x8000CFFF, 4KB) -> Locked No-Access (0x98)
    li           x5, 0x200031FF
    csrrw        x0, 0x3B4, x5        # CSR_PMPADDR4

    # Entry 5: Remaining RAM & MMIO (Stage-2 PT + Guest RAM) -> Locked RWX (0x9F) [MUST BE LAST!]
    addi         x5, x0, -1
    csrrw        x0, 0x3B5, x5        # CSR_PMPADDR5

     # Apply PMP configs (E0 changed from 0x18 -> 0x1D):
    # E0=0x1D, E1=0x9D, E2=0x98, E3=0x98, E4=0x98, E5=0x9F -> 0x00009F9898989D1D
    li           x5, 0x00009F9898989D1D
    csrrw        x0, 0x3A0, x5        # CSR_PMPCFG0

    # Scrub all working registers & flush caches/TLBs before privilege drop
    addi         x5, x0, 0
    addi         x6, x0, 0
    addi         x7, x0, 0
    addi         x10, x0, 0

    # Waiting until everything finish
    fence        rw, rw
    fence.i
    sfence.vma   x0, x0
    hfence.gvma  x0, x0

        # Point MTVEC directly to halt_hart so any M-mode trap freezes the CPU immediately
    lla          x5, halt_hart
    csrrw        x0, CSR_MTVEC, x5


    # Drop to HS-mode at 0x20030000 (IOMMU & M-mode are permanently locked!)
    mret

halt_hart:
    wfi
    beq          x0, x0, halt_hart
