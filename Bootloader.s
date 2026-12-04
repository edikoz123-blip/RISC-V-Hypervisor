.include M-mode.s

# bootloader started it 0x80000000 

_start:
    # 1. Race Condition (BOOT_LOCK_ADDR = 0x80000FF0)
    lui          x5, 0x80001          # x5 = 0x80001000
    addi         x5, x5, -16          # x5 = 0x80000FF0
    addi         x6, x0, 1            # x6 = 1
    amoswap.w.aq x7, x6, (x5)
    bne          x7, x0, halt_hart

    # 2. Delegate all traps (0xFFFF = 0x10000 - 1)
    lui          x5, 0x10             # x5 = 0x10000
    addi         x5, x5, -1           # x5 = 0xFFFF
    csrrw        x0, CSR_MEDELEG, x5
    csrrw        x0, CSR_MIDELEG, x5

    # 3. Unlock PMP (-1 = x0 - 1)
    addi         x5, x0, -1           # x5 = 0xFFFFFFFFFFFFFFFF
    csrrw        x0, CSR_PMPADDR0, x5
    addi         x5, x0, (PMP_A_NAPOT | PMP_R | PMP_W | PMP_X)
    csrrw        x0, CSR_PMPCFG0, x5

    # 4. Drop to HS-mode (MPP = 1 << 11 = 0x800)
    lui          x5, 1                # x5 = 0x1000
    srli         x5, x5, 1            # x5 = 0x800 (1 << 11)
    csrrs        x0, CSR_MSTATUS, x5

    # Jump to hardcoded hypervisor_entry (0x80001000)
    lui          x5, 0x80001          # x5 = 0x80001000
    csrrw        x0, CSR_MEPC, x5
    mret

halt_hart:
    wfi
    beq          x0, x0, halt_hart
