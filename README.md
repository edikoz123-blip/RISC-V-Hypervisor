# Bare-Metal RISC-V (RV64H) Type-1 Hypervisor

A flat, pure assembly **Type-1 Hypervisor** for **RISC-V 64-bit (`RV64IMAFDH`)**. Engineered from scratch with zero stack usage, hardware-enforced **Sv39x4 Stage-2 `W^X` memory isolation**, a **Zero-RAM Trap Handler (`stvec`)**, and a **hardware-locked RISC-V IOMMU (`Zero-Trust` DMA firewall)**.

---

## Core Architecture & Security Highlights

* **100% Flat Assembly (Zero-Stack, No Functions, No JOP/ROP):** Eliminates stack frames (`push`/`pop`/`call`/`ret`) and indirect jump tables to eliminate Return-Oriented Programming (ROP) and Jump-Oriented Programming (JOP) attack surfaces.
* **Execute-In-Place (XIP) PFlash Boot (`0x20000000` & `0x20030000`):** Executes directly from read-only PFlash without copying bootloader or hypervisor code into writable RAM.
* **Hardware-Locked RISC-V IOMMU (`v1.0.1` Zero-Trust DMA Firewall):**
  * Initializes a zeroed `4KB` 1-Level Device Directory Table (`DDT` at `0x8000A000`), blocking **100% of inbound DMA** from external PCIe/MMIO devices at the bus level.
  * Permanently seals both the IOMMU MMIO registers (`0x03010000`) and RAM tables (`0x8000A000`–`0x8000CFFF`) via locked `PMP` entries (`0x98`, `L=1`), preventing even a compromised hypervisor or guest from altering DMA rules until hardware reset.
* **Zero-RAM Trap Handler (`stvec`):** Preserves Guest register state during VM exits strictly through hardware scratch registers (`CSR_SSCRATCH`) with zero memory reads or writes during trap execution.
* **Hardware-Enforced `Sv39x4` Stage-2 Isolation with Strict `W^X` (`hgatp`):**
  * Maps **`2MB` (`512 x 4KB` pages)** of isolated Guest RAM (`0x80200000`–`0x803FFFFF`) split strictly into **`1MB` Read+Execute code (`0xDB`, `W=0`)** and **`1MB` Read+Write non-executable data (`0xD7`, `X=0`)**.
  * Completely unmaps (`Valid = 0`) the `M-mode` Bootloader, `HS-mode` Hypervisor, Stage-2 Page Tables, and IOMMU structures.
* **Silicon Hardening & Side-Channel Mitigations:**
  * Blocks Guest access to hardware cycle/time counters (`CSR_MCOUNTEREN = 0`, `CSR_HCOUNTEREN = 0`) to prevent timing side-channels.
  * Enables `TW`, `TSR` in `mstatus` and `VTW`, `VTSR`, `VTVM` in `hstatus` to intercept sensitive Guest operations (`WFI`, `SRET`, `SATP` modifications).
  * Locks physical memory permissions via `PMP` (`PMP_L`).

---

## Memory Map

| Address Range | Size | Privilege / Owner | PMP (`M-mode`) | Stage-2 (`hgatp`) |
| :--- | :--- | :--- | :--- | :--- |
| `0x03010000` – `0x03010FFF` | `4 KB` | RISC-V IOMMU MMIO Registers | **Locked No-Access (`0x98`)** | **Unmapped (`0`)** |
| `0x20000000` – `0x20000FFF` | `4 KB` | `M-mode` Bootloader (`Bootloader.s`) | **Read+Execute (`0x1D`)** | **Unmapped (`0`)** |
| `0x20030000` – `0x2003FFFF` | `64 KB` | `HS-mode` Hypervisor (`hypervisor.s`) | **Locked RX (`0x9D`)** | **Unmapped (`0`)** |
| `0x80004000` – `0x80009FFF` | `24 KB` | Stage-2 Page Tables (`Sv39x4`) | **Locked RWX (`0x9F`)** | **Unmapped (`0`)** |
| `0x8000A000` – `0x8000CFFF` | `12 KB` | IOMMU Tables (`DDT` + `CQ` + `FQ`) | **Locked No-Access (`0x98`)** | **Unmapped (`0`)** |
| `0x80200000` – `0x802FFFFF` | `1 MB` | `VS-mode` Guest Code (`256 x 4KB`) | **Locked RWX (`0x9F`)** | **Read+Execute (`0xDB`)** |
| `0x80300000` – `0x803FFFFF` | `1 MB` | `VS-mode` Guest Data (`256 x 4KB`) | **Locked RWX (`0x9F`)** | **Read+Write (`0xD7`)** |

---

## Project Structure

* **`Bootloader.s`**: `M-mode` silicon lockdown — disables interrupts, isolates Hart 0 (`CSR_MHARTID`), blocks hardware counters, initializes the RISC-V IOMMU in Zero-Trust DMA mode, seals memory regions via `PMP`, hardens `mstatus`, and drops to `HS-mode` (`mret`).
* **`hypervisor.s`**: `HS-mode` setup & runtime — builds 3-level `Sv39x4` Stage-2 page tables with `W^X` enforcement, loads `CSR_HGATP` + `hfence.gvma`, enters `VS-mode` (`sret`), and handles VM exits via a flat Zero-RAM `Handler`.
* **`guest.s`**: Bare-metal `VS-mode` test payload demonstrating `ecall` hypercalls and Stage-2 isolation.
* **`M-mode.s` / `Hypervisor-define.s`**: Complete CSR bitmasks, IOMMU MMIO offsets, and hardware register definitions.
* **`Bash-Debugger.sh`**: Automated LLVM (`clang` + `llvm-objcopy`) build pipeline, `32MB` PFlash image generator, and live QEMU TCP Monitor register & memory-tree inspector.

---

## Build & Run (QEMU + LLVM)

### Requirements
* `clang` & `llvm-objcopy` (with `riscv64` target support)
* `qemu-system-riscv64` (with `H-extension` and `riscv-iommu-sys` support)

### Quick Start
```bash
chmod +x Bash-Debugger.sh
./Bash-Debugger.sh
```

The script assembles all components into raw 32-bit machine code, burns them into `system.bin` (`PFlash`), launches `qemu-system-riscv64 -machine virt,iommu-sys=on -cpu rv64,h=true`, and prints a live snapshot of the IOMMU mapping and architectural CSRs (`mstatus`, `hstatus`, `hgatp`, `stvec`, `scause`, `sepc`).

---

## Roadmap & Status

- [x] `M-mode` Zero-RAM XIP Bootloader & Privilege Drop (`HS-mode`)
- [x] Hardware-Locked RISC-V IOMMU (`1-Level DDT` Zero-Trust DMA Lockdown + `PMP` Seal)
- [x] 3-Level `Sv39x4` Stage-2 Page Tables with Strict `W^X` (`1MB RX` + `1MB RW`)
- [x] Zero-RAM Trap Handler (`stvec`) & Hypercall (`ecall`) Interface
- [ ] Full SBI (Supervisor Binary Interface) Extension Dispatcher (`a7` EIDs)
- [ ] Virtual Timer & Interrupt Injection (`hvip` / `htimedelta`)
- [ ] MMIO Serial UART (`0x10000000`) Emulation for Full OS Kernel Boot

---

## License

MIT License
