# ==============================================================================
# Table 3: Supervisor-Level CSR Addresses (Complete Listing)
# ==============================================================================

# Supervisor Trap Setup
.equ CSR_SSTATUS,       0x100   # Supervisor status register (SRW)
.equ CSR_SIE,           0x104   # Supervisor interrupt-enable register (SRW)
.equ CSR_STVEC,         0x105   # Supervisor trap handler base address (SRW)
.equ CSR_SCOUNTEREN,    0x106   # Supervisor counter enable (SRW)

# Supervisor Configuration
.equ CSR_SENVCFG,       0x10A   # Supervisor environment configuration register (SRW)

# Supervisor Counter Setup
.equ CSR_SCOUNTINHIBIT, 0x120   # Supervisor counter-inhibit register (SRW)

# Supervisor Trap Handling informations
.equ CSR_SSCRATCH,      0x140   # Supervisor scratch register (SRW)
.equ CSR_SEPC,          0x141   # Supervisor exception program counter (SRW)
.equ CSR_SCAUSE,        0x142   # Supervisor trap cause (SRW)
.equ CSR_STVAL,         0x143   # Supervisor trap value (SRW)
.equ CSR_SIP,           0x144   # Supervisor interrupt pending (SRW)
.equ CSR_SCOUNTOVF,     0xDA0   # Supervisor count overflow (SRO)

# Supervisor Indirect
.equ CSR_SISELECT,      0x150   # Supervisor indirect register select (SRW)
.equ CSR_SIREG,         0x151   # Supervisor indirect register alias (SRW)
.equ CSR_SIREG2,        0x152   # Supervisor indirect register alias 2 (SRW)
.equ CSR_SIREG3,        0x153   # Supervisor indirect register alias 3 (SRW)
.equ CSR_SIREG4,        0x155   # Supervisor indirect register alias 4 (SRW)
.equ CSR_SIREG5,        0x156   # Supervisor indirect register alias 5 (SRW)
.equ CSR_SIREG6,        0x157   # Supervisor indirect register alias 6 (SRW)

# Supervisor Protection and Translation
.equ CSR_SATP,          0x180   # Supervisor address translation and protection (SRW)

# Supervisor Timer Compare
.equ CSR_STIMECMP,      0x14D   # Supervisor timer compare (SRW)
.equ CSR_STIMECMPH,     0x15D   # Upper 32 bits of stimecmp, RV32 only (SRW)

# Debug/Trace Registers
.equ CSR_SCONTEXT,      0x5A8   # Supervisor-mode context register (SRW)

# Supervisor Resource Management Configuration
.equ CSR_SRMCFG,        0x181   # Supervisor Resource Management Configuration (SRW)

# Supervisor State Enable Registers
.equ CSR_SSTATEEN0,     0x10C   # Supervisor State Enable 0 Register (SRW)
.equ CSR_SSTATEEN1,     0x10D   # Supervisor State Enable 1 Register (SRW)
.equ CSR_SSTATEEN2,     0x10E   # Supervisor State Enable 2 Register (SRW)
.equ CSR_SSTATEEN3,     0x10F   # Supervisor State Enable 3 Register (SRW)

# Supervisor Control Transfer Records Configuration
.equ CSR_SCTRCTL,       0x14E   # Supervisor Control Transfer Records Control Register (SRW)
.equ CSR_SCTRSTATUS,    0x14F   # Supervisor Control Transfer Records Status Register (SRW)
.equ CSR_SCTRDEPTH,     0x15F   # Supervisor Control Transfer Records Depth Register (SRW)

# ==============================================================================
# Hypervisor CSR Addresses (H-Extension - Complete Listing)
# ==============================================================================

# Hypervisor Trap Setup
.equ CSR_HSTATUS,       0x600   # Hypervisor status register (HRW)
.equ CSR_HEDELEG,       0x602   # Hypervisor exception delegation register (HRW)
.equ CSR_HIDELEG,       0x603   # Hypervisor interrupt delegation register (HRW)
.equ CSR_HIE,           0x604   # Hypervisor interrupt-enable register (HRW)
.equ CSR_HCOUNTEREN,    0x606   # Hypervisor counter enable (HRW)
.equ CSR_HGEIE,         0x607   # Hypervisor guest external interrupt-enable register (HRW)
.equ CSR_HEDELEGH,      0x612   # Upper 32 bits of hedeleg, RV32 only (HRW)

# Hypervisor Trap Handling
.equ CSR_HTVAL,         0x643   # Hypervisor trap value (HRW)
.equ CSR_HIP,           0x644   # Hypervisor interrupt pending (HRW)
.equ CSR_HVIP,          0x645   # Hypervisor virtual interrupt pending (HRW)
.equ CSR_HTINST,        0x64A   # Hypervisor trap instruction (transformed) (HRW)
.equ CSR_HGEIP,         0xE12   # Hypervisor guest external interrupt pending (HRO)

# Hypervisor Configuration
.equ CSR_HENVCFG,       0x60A   # Hypervisor environment configuration register (HRW)
.equ CSR_HENVCFGH,      0x61A   # Upper 32 bits of henvcfg, RV32 only (HRW)

# Hypervisor Protection and Translation
.equ CSR_HGATP,         0x680   # Hypervisor guest address translation and protection (HRW)

# Debug/Trace Registers
.equ CSR_HCONTEXT,      0x6A8   # Hypervisor-mode context register (HRW)

# Hypervisor Counter/Timer Virtualization Registers
.equ CSR_HTIMEDELTA,    0x605   # Delta for VS/VU-mode timer (HRW)
.equ CSR_HTIMEDELTAH,   0x615   # Upper 32 bits of htimedelta, RV32 only (HRW)

# Hypervisor State Enable Registers
.equ CSR_HSTATEEN0,     0x60C   # Hypervisor State Enable 0 Register (HRW)
.equ CSR_HSTATEEN1,     0x60D   # Hypervisor State Enable 1 Register (HRW)
.equ CSR_HSTATEEN2,     0x60E   # Hypervisor State Enable 2 Register (HRW)
.equ CSR_HSTATEEN3,     0x60F   # Hypervisor State Enable 3 Register (HRW)
.equ CSR_HSTATEEN0H,    0x61C   # Upper 32 bits of Hypervisor State Enable 0 Register, RV32 only (HRW)
.equ CSR_HSTATEEN1H,    0x61D   # Upper 32 bits of Hypervisor State Enable 1 Register, RV32 only (HRW)
.equ CSR_HSTATEEN2H,    0x61E   # Upper 32 bits of Hypervisor State Enable 2 Register, RV32 only (HRW)
.equ CSR_HSTATEEN3H,    0x61F   # Upper 32 bits of Hypervisor State Enable 3 Register, RV32 only (HRW)

# ==============================================================================
# Virtual Supervisor CSR Addresses (Guest View - H-Extension)
# ==============================================================================

# Virtual Supervisor Registers
.equ CSR_VSSTATUS,      0x200   # Virtual supervisor status register (HRW)
.equ CSR_VSIE,          0x204   # Virtual supervisor interrupt-enable register (HRW)
.equ CSR_VSTVEC,        0x205   # Virtual supervisor trap handler base address (HRW)
.equ CSR_VSSCRATCH,     0x240   # Virtual supervisor scratch register (HRW)
.equ CSR_VSEPC,         0x241   # Virtual supervisor exception program counter (HRW)
.equ CSR_VSCAUSE,       0x242   # Virtual supervisor trap cause (HRW)
.equ CSR_VSTVAL,        0x243   # Virtual supervisor trap value (HRW)
.equ CSR_VSIP,          0x244   # Virtual supervisor interrupt pending (HRW)
.equ CSR_VSATP,         0x280   # Virtual supervisor address translation and protection (HRW)

# Virtual Supervisor Indirect
.equ CSR_VSISELECT,     0x250   # Virtual supervisor indirect register select (HRW)
.equ CSR_VSIREG,        0x251   # Virtual supervisor indirect register alias (HRW)
.equ CSR_VSIREG2,       0x252   # Virtual supervisor indirect register alias 2 (HRW)
.equ CSR_VSIREG3,       0x253   # Virtual supervisor indirect register alias 3 (HRW)
.equ CSR_VSIREG4,       0x255   # Virtual supervisor indirect register alias 4 (HRW)
.equ CSR_VSIREG5,       0x256   # Virtual supervisor indirect register alias 5 (HRW)
.equ CSR_VSIREG6,       0x257   # Virtual supervisor indirect register alias 6 (HRW)

# Virtual Supervisor Timer Compare
.equ CSR_VSTIMECMP,     0x24D   # Virtual supervisor timer compare (HRW)
.equ CSR_VSTIMECMPH,    0x25D   # Upper 32 bits of vstimecmp, RV32 only (HRW)

# Virtual Supervisor Control Transfer Records Configuration
.equ CSR_VSCTRCTL,      0x24E   # Virtual Supervisor Control Transfer Records Control Register (HRW)


