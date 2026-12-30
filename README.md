# UART TX/RX with Synchronous FIFOs in SystemVerilog

[![ci](https://github.com/Duwoang/digital-p2-uart-fifo-ip/actions/workflows/ci.yml/badge.svg)](https://github.com/Duwoang/digital-p2-uart-fifo-ip/actions/workflows/ci.yml)

A small reusable UART IP (8-N-1, one clock) with a 16×8 FIFO and a valid/ready interface on each side. The focus is on verification: independent UART models, assertions bound to the RTL, functional coverage, mutation checks, and a measured limit for baud-rate error.

Author: **DungHoang**, Electronics & Telecommunications student at HCMUT. Companion projects: [digital-p1-rtl-cpu9](https://github.com/Duwoang/digital-p1-rtl-cpu9) (9-bit CPU), [verilog-datapath-arithmetic](https://github.com/Duwoang/verilog-datapath-arithmetic).

## At a Glance

| | |
| :--- | :--- |
| **Design** | `sync_fifo` (show-ahead, 16×8), `baud_gen`, `uart_tx`, `uart_rx` with mid-bit sampling, 2-FF `rx_sync` (reset to `0`), sticky framing / overrun flags (SET wins over CLEAR) |
| **Verification** | `5/5` testbenches PASS, `6/6` lint PASS (`0` warnings), `10/10` SVA cover points hit, `20/20` random seeds PASS (`tb_uart_fifo_top`), `11/11` mutants caught |
| **Tools** | Verilator `5.020` (simulation, SVA, coverage, lint), Yosys `0.33` (synthesis sanity check), GitHub Actions |

Specification: [docs/SPEC.md](docs/SPEC.md) · status per test: [STATUS.md](STATUS.md) · bug log: [notes/bugs.md](notes/bugs.md) · future work: [notes/improvements.md](notes/improvements.md)

![Block diagram](docs/block_diagram.png)

## Key Results

| Result | Value | Evidence |
| :--- | :--- | :--- |
| Regression + lint | `5/5` PASS, `6/6` lint PASS (`0` warnings) | [STATUS.md](STATUS.md), `results/tb_*.log` |
| Baud-rate error accepted by RX | predicted **`±5.26%`** (promised `±4.0%`), measured **`−5.25%` to `+5.20%`** (`64/64` OK) | [results/tb_baud_sweep.log](results/tb_baud_sweep.log) |
| Functional coverage | **`10/10`** cover points hit | [results/func_cov.log](results/func_cov.log) |
| Random end-to-end test | `256` bytes/dir × **`20/20`** seeds PASS | [results/tb_uart_fifo_top__seeds.log](results/tb_uart_fifo_top__seeds.log) |
| Mutation check | **`11/11`** mutants caught | [results/mutation_check.log](results/mutation_check.log) |
| Yosys synthesis sanity | PASS (`0` latches, clean netlist) | [results/yosys_synth.log](results/yosys_synth.log) |

![UART RX baud-rate tolerance](docs/baud_sweep.svg)

## Verification Approach

- **Independent models:** `uart_driver` and `uart_monitor` use real time only and read no DUT signals (no TX → RX loopback test).
- **Assertions (SVA):** FIFO and top handshake/sticky-flag rules bound via `bind`, checked on every cycle with `--assert`.
- **Functional coverage:** `cover property` confirms corner cases (`full+push+pop`, `empty+push+pop`, `overrun`, `frame_err`, `clear_errors` in the same cycle as a new error) really happened.
- **Mutation check:** `scripts/mutation_check.sh` injects `11` known bugs and all of them are caught. It also caught a weak `T17` timing window before we tightened it to reject early pops (`!saw_15`).

## Limitations

- Simulation, lint, and generic Yosys sanity check only: no board run, no FPGA/ASIC timing or area claim.
- Baud-rate sweep uses ideal clocks without jitter or line noise.
- No parity, no hardware flow control (RTS/CTS), single clock domain.

## What I Learned

1. **Mutation testing caught a subtle testbench weakness.** Our initial `T17` test popped the FIFO *before* the 17th byte arrived, so `top_overrun_on_full_only` escaped. Adding a black-box check (`!saw_15`) proved true simultaneous full + push + pop.
2. **Zero-delay `fork...join` races matter in SystemVerilog TBs.** Calling `drv.send` before `@(negedge uart_rx)` missed the start-bit edge and locked onto a data bit instead.
3. **Verilator 5.020 SVA limits are concrete.** It rejects `and` inside sequence expressions and warns strictly on `8'(8'h10 + i)` width mismatches; splitting properties and writing clean casts keeps `-Wall` quiet.
4. **Resetting `rx_sync` to `0` prevents ghost bytes.** Combined with `WAIT_IDLE` (2 consecutive HIGH samples), releasing reset while `uart_rx` is LOW cannot fake an idle line.

## Quick Start

```bash
make regress                          # 5 TBs + 6 lint checks
make cov                              # functional coverage (10/10)
make mutation                         # injected-bug check (11/11)
make seeds T=tb_uart_fifo_top N=20    # 20 random seeds
make synth                            # Yosys sanity check
```

## Sources & AI Assistance

- Standard 8-N-1 UART protocol; Clifford E. Cummings FIFO patterns.
- AI tools provided the project skeleton, scripts, and diagram templates, and assisted in implementing RTL, SVA, BFMs, testbenches, running all checks, and writing documentation. All results are backed by logs in `results/`.
