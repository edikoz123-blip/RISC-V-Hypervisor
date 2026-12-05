.include "Hypervisor-define.s"

.section .text
.globl hypervisor_entry

#Bootloader runs it 0x20000000
#Hypervisor runs it 0x20001000 


hypervisor_entry:
    # 1. Disable Supervisor interrupts & block Guest hardware timing counters
    csrrw        x0, CSR_SIE, x0
    csrrw        x0, CSR_HCOUNTEREN, x0

    # 2. Harden HSTATUS & Set Guest Entry Bits (SPV[7]=1, SPVP[8]=1, VTW[20]=1, VTSR[21]=1, VTVM[22]=1)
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
    # 6. Build 3-Level Sv39x4 Stage-2 Page Tables in RAM 
    # Isolates Guest strictly to 4KB Page: 0x20002000 - 0x20002FFF
    # ==========================================================================
    li           x5, 0x80004000
    li           x6, 0x8000A000
clear_pt_loop:
    sd           x0, 0(x5)
    addi         x5, x5, 8
    blt          x5, x6, clear_pt_loop

    # Level 2 Root Table (0x80004000) -> Entry [0] points to Level 1 (0x80008000)
    li           x5, 0x80004000
    li           x6, 0x0000000020002001
    sd           x6, 0(x5)

    # Level 1 Table (0x80008000) -> Entry [256] (offset 0x800) points to Level 0 (0x80009000)
    li           x5, 0x80008800
    li           x6, 0x0000000020002401
    sd           x6, 0(x5)

    # Level 0 Leaf Table (0x80009000) -> Entry [2] (offset 0x10) maps ONLY 4KB Page 0x20002000!
    li           x5, 0x80009010
    li           x6, 0x00000000080008DF
    sd           x6, 0(x5)

    # Load Stage-2 Root into CSR_HGATP (MODE=8 [Sv39x4], PPN=0x80004) & Flush Guest TLB!
    li           x5, 0x8000000000080004
    csrrw        x0, CSR_HGATP, x5
    hfence.gvma  x0, x0

    # 7. Set Guest Entry Point (0x20002000), scrub scratch registers, and enter VM via sret!
    li           x5, 0x20002000
    csrrw        x0, CSR_SEPC, x5
    addi         x5, x0, 0
    addi         x6, x0, 0
    sret

# ==============================================================================
# Flat Hypervisor Trap Handler 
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
