#!/bin/bash

# ==============================================================================
# RISC-V 64-bit Type-1 Hypervisor — Complete XIP PFlash & Bash Debugger
# Boots from PFlash (0x20000000) -> Jumps to Hypervisor at 0x20030000
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH="$SCRIPT_DIR/LLVM/bin:$SCRIPT_DIR/qemu:$PATH"

ARCH="-march=rv64imafdh_zicsr_zifencei_zihintpause -mabi=lp64"
BOOT_SRC="Bootloader.s"
HYP_SRC="hypervisor.s"
GUEST_SRC="guest.s"
FINAL_IMG="system.bin"
REG_LOG="cpu_state.log"
ERR_LOG="qemu_err.log"

echo "=================================================================="
echo "[*] RISC-V Hypervisor (H-Extension) — XIP PFlash & Bash Debugger"
echo "=================================================================="

# 1. Verify Toolchain & QEMU
if ! command -v clang >/dev/null 2>&1; then
    echo "[!] ERROR: clang not found in $SCRIPT_DIR/LLVM/bin"
    read -p "Press Enter to exit..."
    exit 1
fi

if ! command -v qemu-system-riscv64 >/dev/null 2>&1; then
    echo "[!] ERROR: qemu-system-riscv64 not found in $SCRIPT_DIR/qemu"
    read -p "Press Enter to exit..."
    exit 1
fi

# 2. Assemble Bootloader.s -> 0x20000000 (Sector 0)
if [ ! -s "$BOOT_SRC" ]; then
    echo "[!] ERROR: $BOOT_SRC is missing or empty!"
    read -p "Press Enter to exit..."
    exit 1
fi

echo "[*] Assembling $BOOT_SRC..."
clang --target=riscv64 $ARCH -c "$BOOT_SRC" -o boot.o || { read -p "Press Enter..."; exit 1; }
llvm-objcopy -O binary boot.o boot.bin || { read -p "Press Enter..."; exit 1; }
echo "[+] Bootloader raw machine code size: $(wc -c < boot.bin | tr -d ' ') bytes"

# 3. Build 32MB PFlash Drive Image (Standard PFlash size for QEMU virt)
dd if=/dev/zero of="$FINAL_IMG" bs=1M count=32 status=none
dd if=boot.bin of="$FINAL_IMG" bs=512 conv=notrunc status=none

# 4. Assemble hypervisor.s -> Burn at offset 0x30000 (Sector 384 -> 0x20030000)
if [ -s "$HYP_SRC" ]; then
    echo "[*] Assembling $HYP_SRC at XIP offset 0x30000 (0x20030000)..."
    clang --target=riscv64 $ARCH -c "$HYP_SRC" -o hyp.o || { read -p "Press Enter..."; exit 1; }
    llvm-objcopy -O binary hyp.o hyp.bin || { read -p "Press Enter..."; exit 1; }
    echo "[+] Hypervisor raw machine code size: $(wc -c < hyp.bin | tr -d ' ') bytes"
    dd if=hyp.bin of="$FINAL_IMG" bs=512 seek=384 conv=notrunc status=none
else
    echo "[!] WARNING: $HYP_SRC is empty (0 bytes)!"
fi

# 5. Assemble guest.s if present -> Burn at offset 0x40000 (Sector 512 -> 0x20040000)
if [ -s "$GUEST_SRC" ]; then
    echo "[*] Assembling $GUEST_SRC at XIP offset 0x40000 (0x20040000)..."
    clang --target=riscv64 $ARCH -c "$GUEST_SRC" -o guest.o || { read -p "Press Enter..."; exit 1; }
    llvm-objcopy -O binary guest.o guest.bin || { read -p "Press Enter..."; exit 1; }
    echo "[+] Guest raw machine code size: $(wc -c < guest.bin | tr -d ' ') bytes"
    dd if=guest.bin of="$FINAL_IMG" bs=512 seek=512 conv=notrunc status=none
else
    echo "[*] Note: $GUEST_SRC not found or empty - skipping Guest payload."
fi

rm -f boot.o hyp.o guest.o boot.bin hyp.bin guest.bin "$REG_LOG" "$ERR_LOG"

# 6. Launch QEMU booting directly from XIP Flash (0x20000000)
echo "[*] Launching QEMU Window (XIP PFlash Execution)..."
qemu-system-riscv64 \
    -machine virt,iommu-sys=on \
    -cpu rv64,h=true \
    -bios none \
    -display sdl \
    -serial vc \
    -monitor tcp:127.0.0.1:4444,server,nowait \
    -drive if=pflash,format=raw,file="$FINAL_IMG",unit=0 \
    -device loader,addr=0x20000000,cpu-num=0 > "$ERR_LOG" 2>&1 &
QEMU_PID=$!

# 7. Wait for QEMU Monitor port 4444 (Give IOMMU device time to initialize)
sleep 0.5
CONNECTED=0
for i in {1..40}; do
    if exec 3<>/dev/tcp/127.0.0.1/4444 2>/dev/null; then
        CONNECTED=1
        break
    fi
    sleep 0.1
done

if [ $CONNECTED -eq 0 ]; then
    echo "[!] ERROR: QEMU failed to open port 4444. QEMU output:"
    cat "$ERR_LOG"
    rm -f "$ERR_LOG"
    read -p "Press Enter to exit..."
    exit 1
fi

# 8. Let CPU & IOMMU finish full initialization, then read ALL registers + memory map
sleep 1.2
printf "info mtree\r\n" >&3
sleep 0.3
printf "info registers -a\r\n" >&3
sleep 0.5
while IFS= read -r -t 0.3 line <&3; do
    echo "$line" >> "$REG_LOG"
done

# 9. Display clean Key Registers, CSRs & IOMMU MMIO Address in Bash
echo "=================================================================="
echo "[+] LIVE CPU, STAGE-2 ISOLATION & HYPERVISOR REGISTERS:"
echo "=================================================================="
grep -i "iommu" "$REG_LOG"
grep -E "pc |priv |x5/|x6/|x7/|x10/|x11/|x12/|x13/|x20/|x21/|mstatus |mepc |hstatus |hgatp |stvec |scause |sepc " "$REG_LOG"
echo "=================================================================="
echo "[*] QEMU is running LIVE from XIP Flash (0x20000000)!"
echo "[*] Press Enter here to close QEMU and exit..."

read -p ""
printf "quit\r\n" >&3 2>/dev/null
exec 3>&-
kill -9 $QEMU_PID 2>/dev/null
wait $QEMU_PID 2>/dev/null
rm -f "$ERR_LOG"
