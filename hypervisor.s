.include "Hypervisor-define.s"

.section .text
.globl hypervisor_entry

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


hypervisor_entry:
    # 1. Disable Supervisor interrupts & block Guest hardware timing counters
    csrrw        x0, CSR_SIE, x0
    csrrw        x0, CSR_HCOUNTEREN, x0

    # 2. Harden HSTATUS & Set Guest Entry Bits (SPV[7]=1, SPVP[8]=1, VTW[20]=1, VTSR[21]=1)
    li           x5, 0x00700180
    csrrs        x0, CSR_HSTATUS, x5

    # 3. Set SPP = 1 in SSTATUS (0x100) so sret enters Guest in VS-mode (Kernel)
    li           x5, 0x100
    csrrs        x0, CSR_SSTATUS, x5

    # 4. Position-Independent STVEC via hardware PC (lla) — Zero Linker Dependency!
    lla          x5, Handler
    csrrw        x0, CSR_STVEC, x5

    # 5. Configure HEDELEG (Delegate U-mode ecall = 0x100, keep VS-mode ecall & faults for us)
    li           x5, 0x100
    csrrw        x0, CSR_HEDELEG, x5
    csrrw        x0, CSR_HIDELEG, x0

    # ==========================================================================
    # 6. Map 512 x 4KB Pages in Real RAM: 0x80200000 - 0x803FFFFF (2MB Total)
    # Leaves 0x80000000-0x801FFFFF (Page Tables) & 0x20000000+ (Hypervisor) 100% Blocked!
    # ==========================================================================

    # Zero-out Page Table RAM region (0x80004000 - 0x8000A000)
    li           x5, 0x80004000
    li           x6, 0x8000A000
clear_pt_loop:
    sd           x0, 0(x5)
    addi         x5, x5, 8
    blt          x5, x6, clear_pt_loop

    # Set Stage-2 Root (0x80004000) in CSR_HGATP (MODE=8 [Sv39x4], PPN=0x80004)
    li           x5, 0x8000000000080004
    csrrw        x0, 0x680, x5            # CSR_HGATP

    # Level 2 Root (0x80004000) Entry [2] (offset 0x10 -> 0x80000000-0xBFFFFFFF) -> Level 1 (0x80008000)
    li           x5, 0x80004010
    li           x6, 0x0000000020002001
    sd           x6, 0(x5)

    # Level 1 Table (0x80008000) Entry [1] (offset 0x08 -> 0x80200000-0x803FFFFF) -> Level 0 (0x80009000)
    li           x5, 0x80008008
    li           x6, 0x0000000020002401
    sd           x6, 0(x5)

    #       W^X = no write and execution together
    # --- LEVEL 0 (Leaf Table at 0x80009000 -> Strict W^X Split across 512 x 4KB Pages) ---
    # Zone 1: Entries [0..255] (0x80200000 - 0x802FFFFF = 1MB) -> Read + Execute ONLY (0xDB, W=0!)
    li           x5, 0x80009000           # Start pointer: Entry [0]
    li           x6, 0x00000000200800DB   # PPN=0x80200 << 10 | 0xDB (V|R|X|U|A|D)
    li           x7, 0x0000000000000400   # +4KB step per iteration
    li           x10, 0x80009800          # Midpoint: 256 entries * 8 bytes = 0x800 (1MB)

map_wx_code_loop:
    sd           x6, 0(x5)
    add          x6, x6, x7
    addi         x5, x5, 8
    blt          x5, x10, map_wx_code_loop

    # Zone 2: Entries [256..511] (0x80300000 - 0x803FFFFF = 1MB) -> Read + Write ONLY (0xD7, X=0!)
    # Flip flags on x6 from 0xDB (R+X) to 0xD7 (R+W): clear bit 3 (X=8), set bit 2 (W=4)
    xori         x6, x6, 0x0C             # 0xDB ^ 0x0C = 0xD7 (V|R|W|U|A|D, Non-Executable!)
    li           x10, 0x8000A000          # End of Level 0 table (Entry)

map_wx_data_loop:
    sd           x6, 0(x5)
    add          x6, x6, x7
    addi         x5, x5, 8
    blt          x5, x10, map_wx_data_loop

    # 7. Set Guest Entry Point (0x80200000), Scrub ALL Scratch Registers, and Enter VM!
    li           x5, 0x80200000
    csrrw        x0, CSR_SEPC, x5
    csrrw        x0, CSR_SSCRATCH, x0     # Ensure SSCRATCH starts at clean 0
    addi         x5, x0, 0
    addi         x6, x0, 0
    addi         x7, x0, 0
    addi         x10, x0, 0
    addi         x12, x0, 0

    fence        rw, rw
    fence.i
    hfence.gvma  x0, x0

    sret


# ==============================================================================
# Flat Zero-RAM Hypervisor Trap Handler ("IST")
# ==============================================================================
.balign 4
Handler:
    csrrw        x12, CSR_SSCRATCH, x12   # Save Guest's original x12 in CSR_SSCRATCH
    csrrs        x12, CSR_SCAUSE, x0      # Read trap cause into x12

    blt          x12, x0, handle_interrupt

    # Synchronous Exceptions:
    addi         x12, x12, -2             # Check scause == 2 (Illegal / Blocked Counter)
    beq          x12, x0, advance_pc
    addi         x12, x12, -8             # Check scause == 10 (VS-mode Hypercall ecall)
    beq          x12, x0, advance_pc
    addi         x12, x12, -12            # Check scause == 22 (Virtual Instruction)
    beq          x12, x0, advance_pc

    # Any unauthorized memory/page fault -> Freeze Guest immediately!
trap_freeze:
    wfi
    beq          x0, x0, trap_freeze

advance_pc:
    csrrs        x12, CSR_SEPC, x0        # Read Guest PC cleanly
    addi         x12, x12, 4              # Advance Guest PC past 4-byte trapping instruction
    csrrw        x0, CSR_SEPC, x12        # Write updated return PC back
    csrrw        x12, CSR_SSCRATCH, x12   # Restore Guest's original x12!
    sret

handle_interrupt:
    csrrs        x12, CSR_SIP, x0
    csrrc        x0, CSR_SIP, x12
    csrrw        x12, CSR_SSCRATCH, x12
    sret
