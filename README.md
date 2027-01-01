# UART TX/RX with Synchronous FIFOs in SystemVerilog

[![ci](https://github.com/Duwoang/digital-p2-uart-fifo-ip/actions/workflows/ci.yml/badge.svg)](https://github.com/Duwoang/digital-p2-uart-fifo-ip/actions/workflows/ci.yml)

A small reusable UART IP (8-N-1, one clock) with a 16×8 FIFO and a valid/ready interface on each side. The focus is on verification: independent UART models, assertions bound to the RTL, functional coverage, mutation checks, and a measured limit for baud-rate error.

Author: **DungHoang**, Electronics & Telecommunications student at HCMUT. Companion projects: [verilog-datapath-arithmetic](https://github.com/Duwoang/verilog-datapath-arithmetic) (architecture comparison), [digital-p1-rtl-cpu9](https://github.com/Duwoang/digital-p1-rtl-cpu9) (9-bit CPU, FSM and datapath control), [digital-p3-apb3-timer-pwm](https://github.com/Duwoang/digital-p3-apb3-timer-pwm) (bus peripheral, timing constraints and STA), [digital-p4-async-fifo-cdc](https://github.com/Duwoang/digital-p4-async-fifo-cdc) (async FIFO, CDC).

## At a Glance

| | |
| :--- | :--- |
| **Design** | `sync_fifo` (show-ahead, 16×8), `baud_gen`, `uart_tx`, `uart_rx` with mid-bit sampling, 2-FF `rx_sync` (reset to `0`), sticky framing / overrun flags (SET wins over CLEAR) |
| **Verification** | `5/5` testbenches PASS, `6/6` lint PASS (`0` warnings), `10/10` SVA cover points hit, `20/20` random seeds PASS (`tb_uart_fifo_top`), `11/11` mutants caught |
| **ASIC (pre-layout)** | Yosys `0.33` + OpenSTA `2.3.1` on `sky130_fd_sc_hd` (`14,689 µm²`, `352` FFs, 3-corner @ `20 ns` PASS, `ss` min period `13 ns`) |
| **Tools** | Verilator `5.020`, Yosys `0.33`, OpenSTA `2.3.1`, GitHub Actions |

Specification: [docs/SPEC.md](docs/SPEC.md) · status per test: [STATUS.md](STATUS.md) · bug log: [notes/bugs.md](notes/bugs.md) · tool versions: [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) · future work: [notes/improvements.md](notes/improvements.md)

![Block diagram](docs/block_diagram.png)

Not drawn: `clk`, `rst_n`, `tx_busy`, `tx_count`, `rx_count`.

## Key Results

| Result | Value | Evidence |
| :--- | :--- | :--- |
| Regression + lint | `5/5` PASS, `6/6` lint PASS (`0` warnings) | [lint](results/lint.log) · [FIFO](results/tb_sync_fifo.log) · [TX](results/tb_uart_tx.log) · [RX](results/tb_uart_rx.log) · [top](results/tb_uart_fifo_top.log) |
| Baud-rate error accepted by RX | predicted **`±5.26%`** (promised `±4.0%`), measured **`−5.25%` to `+5.20%`** (`64/64` OK) | [results/tb_baud_sweep.log](results/tb_baud_sweep.log) |
| Functional coverage | **`10/10`** cover points hit | [results/func_cov.log](results/func_cov.log) |
| Random end-to-end test | `256` bytes/dir × **`20/20`** seeds PASS | [results/tb_uart_fifo_top__seeds.log](results/tb_uart_fifo_top__seeds.log) |
| Mutation check | **`11/11`** mutants caught | [results/mutation_check.log](results/mutation_check.log) |
| Yosys synthesis sanity | PASS (`0` latches, clean netlist) | [results/yosys_synth.log](results/yosys_synth.log) |
| `sky130` cells / area | `352` FFs, `14,689.09 µm²` (`tt`, cells only) | [results/asic/stat_r0.txt](results/asic/stat_r0.txt) |
| `sky130` STA @ `20 ns` (`ss`) | setup `+6.243 ns`, hold `+0.571 ns`, `13 ns` min pass (`12.9 ns` fail) | [results/asic/sta_r0_p20_ss_n40C_1v40.log](results/asic/sta_r0_p20_ss_n40C_1v40.log) |

### 3-Corner `sky130_fd_sc_hd` STA @ `20 ns` (Pre-Layout, Ideal Clock)

Constraints: [constraints/uart_fifo.sdc](constraints/uart_fifo.sdc) (`input_delay = 0.4·T / 0.20 ns`, `output_delay = 0.2·T / 0.00 ns`, uncertainty `0.20 / 0.10 ns`, `load = 0.02 pF`, `set_false_path -from [get_ports uart_rx]`). Status: **`STA_FLOW_OK=YES`**, **`TIMING_TARGET_MET=PASS`**.

| Corner | Worst setup | Hold | `in2reg` | `reg2reg` | `reg2out` | `in2out` |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `ss` (−40 °C, 1.40 V) | **`+6.243 ns`** | `+0.571 ns` | `+7.254 ns` | `+7.055 ns` | **`+6.243 ns`** | `-` |
| `tt` (25 °C, 1.80 V) | **`+10.661 ns`** | `+0.277 ns` | **`+10.661 ns`** | `+16.706 ns` | `+13.256 ns` | `-` |
| `ff` (−40 °C, 1.95 V) | **`+11.124 ns`** | `+0.150 ns` | **`+11.124 ns`** | `+17.917 ns` | `+14.276 ns` | `-` |

- `ss` period sweep (`results/asic/sta_r0_p*_ss_n40C_1v40.log`): `15 ns` (`+2.055`), `14 ns` (`+1.055`), **`13 ns` (`+0.055` PASS)**, `12.9 ns` (`−0.045` FAIL), `12 ns` (`−0.945` FAIL).
- Worst `reg2reg` path (`ss`, `20 ns`): `_3191_/Q → _3220_/D`, total arrival `11.873 ns`, of which **`CLK→Q` alone is `6.063 ns` (51%)** because net `_0004_` fans out to **`92` cell inputs** without post-map buffer insertion (Yosys `dfflibmap` maps flops before `abc`, and `abc` does not buffer flop `Q` pins or run CTS/`repair_design`).
- Why `uart_rx` has `set_false_path` *plus* `set_input_delay`: the pin is asynchronous and feeds straight into the 2-FF `rx_sync`, so setup/hold to `clk` is meaningless; keeping `set_input_delay` keeps OpenSTA `check_setup` clean (`0` unconstrained endpoints).

![UART RX baud-rate tolerance](docs/baud_sweep.svg)

Why about `±5.26%`: the receiver aligns once, on the start edge, and takes its last sample 9.5 of its own bit times later. That sample must stay inside the stop bit, which gives `9 / 9.5` and `10 / 9.5` as limits ([SPEC section 8](docs/SPEC.md)).

![RX sampling points and the two limits](docs/rx_sampling.png)

## Verification Approach

- **Independent models:** `uart_driver` and `uart_monitor` use real time only and read no DUT signals (no TX → RX loopback test).
- **Assertions (SVA):** FIFO and top handshake/sticky-flag rules bound via `bind`, checked on every cycle with `--assert`.
- **Functional coverage:** `cover property` confirms corner cases (`full+push+pop`, `empty+push+pop`, `overrun`, `frame_err`, `clear_errors` in the same cycle as a new error) really happened.
- **Mutation check:** `scripts/mutation_check.sh` injects `11` known bugs and all of them are caught. It also caught a weak `T17` timing window before the test was tightened to reject early pops (`!saw_15`).

## Specifications & Assumptions

- **Frame:** 8-N-1, LSB first; `CLKS_PER_BIT = round(CLK_HZ / BAUD) = 434` at 50 MHz and 115,200 baud, fixed at elaboration.
- **Reset:** `rst_n`, synchronous, active-low. After reset the receiver needs 2 consecutive HIGH samples before it accepts a start bit.
- **FIFO corner cases:** full + push + pop accepts both; empty + push + pop accepts only the push (no bypass).
- **Interface rule:** `push_ready` depends combinationally on `pop_req`, so `pop_req` must not depend on `push_ready` of the same FIFO.
- **Errors:** a byte with a LOW stop bit is dropped (`rx_frame_err`); a byte that arrives while the RX FIFO is full and not popped is dropped (`rx_overrun`).
- **TX rate:** one extra idle cycle between back-to-back frames.

## Limitations

- Pre-layout only: ideal clock, zero wire parasitics, no place-and-route, no board run.
- Baud-rate sweep uses ideal clocks without jitter or line noise.
- No parity, no hardware flow control (RTS/CTS), single clock domain.

## What I Learned

1. **Mutation testing caught a subtle testbench weakness.** The first `T17` test popped the FIFO *before* the 17th byte arrived, so `top_overrun_on_full_only` escaped. Adding a black-box check (`!saw_15`) proved true simultaneous full + push + pop.
2. **Zero-delay `fork...join` races matter in SystemVerilog TBs.** Calling `drv.send` before `@(negedge uart_rx)` missed the start-bit edge and locked onto a data bit instead.
3. **Verilator 5.020 SVA limits are concrete.** It rejects `and` inside sequence expressions and warns strictly on `8'(8'h10 + i)` width mismatches; splitting properties and writing clean casts keeps `-Wall` quiet.
4. **Resetting `rx_sync` to `0` prevents ghost bytes.** Combined with `WAIT_IDLE` (2 consecutive HIGH samples), releasing reset while `uart_rx` is LOW cannot fake an idle line.

## Sources & AI Assistance

- Standard 8-N-1 UART protocol; Clifford E. Cummings FIFO patterns.
- AI tools (Claude) suggested the RTL structure and prepared the starting skeleton, scripts and diagrams; the author wrote and implemented the RTL, assertions and testbenches from them. AI also helped with the final review: a few extra tests and the documentation. All results are backed by logs in `results/`.

## Quick Start

```bash
make regress                          # 5 TBs + 6 lint checks
make cov                              # functional coverage (10/10)
make mutation                         # injected-bug check (11/11)
make seeds T=tb_uart_fifo_top N=20    # 20 random seeds
make synth                            # Yosys generic sanity check
make synth_sky130                     # Yosys -> sky130_fd_sc_hd netlist
make sta PERIOD=20                    # 3-corner OpenSTA (pre-layout)
```

```text
rtl/          synthesizable RTL (6 modules)
tb/           testbenches; tb/bfm/ holds the UART driver and monitor
sva/          assertions and cover points, attached with bind
constraints/  SDC timing constraints for OpenSTA
common/       shared check macros
docs/         specification, toolchain notes, figures and their sources
results/      logs; results/asic/ holds sky130 netlist and STA reports
notes/        bug log and future work
scripts/      regression, lint, coverage, mutation, seeds, synthesis, STA, plot
```
