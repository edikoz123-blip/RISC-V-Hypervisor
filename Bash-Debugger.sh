#!/bin/bash

# ==============================================================================
# RISC-V 64-bit Bare-Metal Type-1 Hypervisor — Complete Visual & Bash Debugger
# Opens QEMU SDL Display + Captures UART0 & All CPU/Hypervisor CSRs in Bash
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH="$SCRIPT_DIR/LLVM/bin:$SCRIPT_DIR/qemu:$PATH"

BOOT_SRC="Bootloader.s"
HYP_SRC="hypervisor.s"
FINAL_IMG="system.bin"
UART_LOG="uart.log"
REG_LOG="cpu_state.log"
ERR_LOG="qemu_err.log"

echo "=================================================================="
echo "[*] RISC-V Bare-Metal Hypervisor — Visual Display & Bash Debugger"
echo "=================================================================="

# 1. Verify Toolchain & QEMU exist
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

# 2. Assemble Bootloader.s (Fixed 32-bit opcodes, base 0x80000000)
if [ ! -s "$BOOT_SRC" ]; then
    echo "[!] ERROR: $BOOT_SRC is missing or empty!"
    read -p "Press Enter to exit..."
    exit 1
fi

echo "[*] Assembling $BOOT_SRC..."
clang --target=riscv64 -march=rv64imafd_zicsr_zifencei_zihintpause -mabi=lp64 -c "$BOOT_SRC" -o boot.o || { read -p "Press Enter..."; exit 1; }
llvm-objcopy -O binary boot.o boot.bin || { read -p "Press Enter..."; exit 1; }
echo "[+] Bootloader raw machine code size: $(wc -c < boot.bin | tr -d ' ') bytes"

# 3. Build 16KB zero-initialized raw memory image & burn Bootloader at 0x80000000
dd if=/dev/zero of="$FINAL_IMG" bs=4096 count=4 status=none
dd if=boot.bin of="$FINAL_IMG" bs=1 conv=notrunc status=none

# 4. Assemble hypervisor.s if present -> Burn at offset 0x1000 (0x80001000)
if [ -s "$HYP_SRC" ]; then
    echo "[*] Assembling $HYP_SRC at offset 0x1000..."
    clang --target=riscv64 -march=rv64imafd_zicsr_zifencei_zihintpause -mabi=lp64 -c "$HYP_SRC" -o hyp.o || { read -p "Press Enter..."; exit 1; }
    llvm-objcopy -O binary hyp.o hyp.bin || { read -p "Press Enter..."; exit 1; }
    echo "[+] Hypervisor + Guest raw machine code size: $(wc -c < hyp.bin | tr -d ' ') bytes"
    dd if=hyp.bin of="$FINAL_IMG" bs=1 seek=4096 conv=notrunc status=none
else
    echo "[*] Note: $HYP_SRC is currently empty (0 bytes) - testing Bootloader only."
fi

rm -f boot.o hyp.o boot.bin hyp.bin "$UART_LOG" "$REG_LOG" "$ERR_LOG"

# 5. Launch QEMU WITH Visual Display (-display sdl), UART log, and TCP Monitor
echo "[*] Launching QEMU Window (SDL Display) & booting at 0x80000000..."
qemu-system-riscv64 \
    -machine virt \
    -cpu rv64,h=true \
    -bios none \
    -display sdl \
    -serial file:"$UART_LOG" \
    -monitor tcp:127.0.0.1:4444,server,nowait \
    -device loader,file="$FINAL_IMG",addr=0x80000000,cpu-num=0 > "$ERR_LOG" 2>&1 &
QEMU_PID=$!

# 6. Wait up to 3 seconds until TCP Monitor port 4444 is ready
CONNECTED=0
for i in {1..30}; do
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

# 7. Freeze CPU, read ALL registers + CSRs (-a) cleanly into Bash
printf "stop\r\ninfo registers -a\r\n" >&3
sleep 0.4
while IFS= read -r -t 0.2 line <&3; do
    echo "$line" >> "$REG_LOG"
done

# 8. Display clean Serial UART output + Key Registers & CSRs right in Bash
echo "=================================================================="
echo "[+] SERIAL UART0 OUTPUT (Direct from Hardware 0x10000000):"
echo "=================================================================="
if [ -s "$UART_LOG" ]; then
    cat "$UART_LOG"
else
    echo "(No UART output yet - check if UART print instructions are in Bootloader.s)"
fi

echo "=================================================================="
echo "[+] KEY CPU & HYPERVISOR REGISTERS (Frozen Snapshot):"
echo "=================================================================="
grep -E "pc |priv |x5 |x6 |x7 |x10 |x11 |x12 |x13 |x20 |x21 |mstatus |hstatus |hgatp |stvec |scause |sepc " "$REG_LOG"
echo "=================================================================="
echo "[*] Privilege Legend: priv=3 (M-mode) | priv=1 (HS/S-mode) | priv=0 (U/VS-mode)"
echo "[*] QEMU Display window is open! Press Enter here to close QEMU and exit..."

# 9. Keep QEMU Display open until you press Enter, then shut down cleanly
read -p ""
printf "quit\r\n" >&3 2>/dev/null
exec 3>&-
kill -9 $QEMU_PID 2>/dev/null
wait $QEMU_PID 2>/dev/null
rm -f "$ERR_LOG"
