# Bare-Metal RISC-V (RV64H) Type-1 Hypervisor

A flat, zero-stack, pure assembly **Type-1 Hypervisor** for **RISC-V 64-bit (`RV64IMAFDH`)**. Engineered from scratch with fixed 32-bit instructions, hardware-enforced **Sv39x4 Stage-2 memory isolation**, and a **100% Zero-RAM Trap Handler** (`stvec`).

---

## Core Architecture & Security Highlights

* **100% Flat Assembly (No Functions, No Stack, No JOP):** Eliminates stack frames (`push`/`pop`/`call`/`ret`) and indirect jump tables to remove Jump-Oriented Programming (JOP) and Return-Oriented Programming (ROP) attack surfaces.
* **Execute-In-Place (XIP) PFlash Boot (`0x20000000`):** Boots directly from read-only PFlash without copying bootloader or hypervisor code into writable RAM.
* **Zero-RAM Trap Handler (`stvec`):** Preserves Guest register state during VM exits strictly through hardware scratch registers (`CSR_SSCRATCH`) with zero memory reads or writes during trap execution.
* **Hardware-Enforced `Sv39x4` Stage-2 Isolation (`hgatp`):**
  * Locks the Guest strictly to a **`4KB` Flash entry page (`0x20002000`)** and **`64MB` of isolated Guest RAM (`0x80200000`–`0x841FFFFF`)**.
  * Completely unmaps (`Valid = 0`) the `M-mode` Bootloader, `HS-mode` Hypervisor, and Stage-2 Page Tables so the Guest cannot read or corrupt hypervisor memory.
* **Silicon Hardening & Side-Channel Mitigations:**
  * Blocks Guest access to hardware cycle/time counters (`CSR_MCOUNTEREN = 0`, `CSR_HCOUNTEREN = 0`) to prevent timing side-channels.
  * Enables `TVM`, `TW`, `TSR` in `mstatus` and `VTW`, `VTSR` in `hstatus` to intercept sensitive Guest operations.
  * Locks physical memory permissions via `PMP` (`PMP_L`).

---

## Memory Map

| Address Range | Size | Privilege / Owner | Stage-2 (`hgatp`) Access |
| :--- | :--- | :--- | :--- |
| `0x20000000` – `0x20000FFF` | `4 KB` | `M-mode` Bootloader (`Bootloader.s`) | **Blocked (`0`)** |
| `0x20001000` – `0x20001FFF` | `4 KB` | `HS-mode` Hypervisor & Trap Handler (`hypervisor.s`) | **Blocked (`0`)** |
| `0x20002000` – `0x20002FFF` | `4 KB` | `VS-mode` Guest Entry Payload (`guest.s`) | **Allowed (`4KB` Leaf PTE)** |
| `0x80000000` – `0x801FFFFF` | `2 MB` | Hypervisor Stage-2 Page Tables (`0x80004000`) | **Blocked (`0`)** |
| `0x80200000` – `0x841FFFFF` | `64 MB` | `VS-mode` Guest RAM (`32 x 2MB` Megapages) | **Allowed (`2MB` Leaf PTEs)** |

---

## Project Structure

* **`Bootloader.s`**: `M-mode` initialization — disables global interrupts (`CLI`), isolates Hart 0 via `CSR_MHARTID`, enables `RV64H` extensions in `misa`, configures `PMP`, hardens `mstatus`, and drops to `HS-mode` (`mret`).
* **`hypervisor.s`**: `HS-mode` setup & runtime — builds 3-level `Sv39x4` Stage-2 page tables, loads `CSR_HGATP` + `hfence.gvma`, enters `VS-mode` (`sret`), and handles VM exits via a flat Zero-RAM `Handler`.
* **`guest.s`**: Bare-metal `VS-mode` test Guest demonstrating `ecall` hypercalls and Stage-2 isolation.
* **`M-mode.s` / `Hypervisor-define.s`**: Complete CSR bitmasks and hardware register definitions.
* **`Bash-Debugger.sh`**: Automated LLVM (`clang` + `llvm-objcopy`) build pipeline, `32MB` PFlash image generator, and live QEMU TCP Monitor register inspector.

---

## Build & Run (QEMU + LLVM)

### Requirements
* `clang` & `llvm-objcopy` (with `riscv64` target support)
* `qemu-system-riscv64` (with `H-extension` support)

### Quick Start
```bash
chmod +x Bash-Debugger.sh
./Bash-Debugger.sh
```

The script assembles all components into raw 32-bit machine code, burns them into `system.bin` (`PFlash`), launches `qemu-system-riscv64 -machine virt -cpu rv64,h=true`, and prints a live snapshot of all architectural registers and CSRs (`mstatus`, `hstatus`, `hgatp`, `stvec`, `scause`, `sepc`).

---

## Roadmap & Upcoming Extensions

- [x] `M-mode` Zero-RAM XIP Bootloader & Privilege Drop (`HS-mode`)
- [x] 3-Level `Sv39x4` Stage-2 Page Tables (`4KB` Flash + `64MB` RAM Isolation)
- [x] Zero-RAM Trap Handler (`stvec`) & Two-Way Hypercall (`ecall`) Interface
- [ ] Full SBI (Supervisor Binary Interface) Extension Dispatcher (`a7` EIDs)
- [ ] Virtual Timer & Interrupt Injection (`hvip` / `htimedelta`)
- [ ] MMIO Serial UART (`0x10000000`) Emulation for Full OS Kernel Boot
- [ ] Multi-Guest Context Switching

---

## License

MIT License
