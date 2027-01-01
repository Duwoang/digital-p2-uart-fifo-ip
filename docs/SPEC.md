# Specification: UART TX/RX with Synchronous FIFOs

Status: **FROZEN v1.0**. Any later change here goes in the same commit as the RTL and the test that it affects.

## 1. Scope

| In scope | Out of scope |
|---|---|
| 8-N-1 frames, one clock domain, 16×8 FIFO on each side, valid/ready interfaces, sticky error flags | Parity, run-time baud rate, RTS/CTS, APB/AXI, asynchronous FIFO, UVM, formal proof, board demo |

## 2. Parameters

| Parameter | Value | Note |
|---|---|---|
| `CLK_HZ` | 50,000,000 | 20 ns period |
| `BAUD` | 115,200 | |
| `CLKS_PER_BIT` | 434 | `round(CLK_HZ / BAUD)`; real rate 115,207.4 baud, +0.0064% error (calculated) |
| `FIFO_DEPTH` | 16 | power of two |

## 3. Requirements

| ID | Requirement |
|---|---|
| REQ-01 | TX sends 8-N-1: idle HIGH, start 0, 8 data bits LSB first, stop 1; every bit lasts exactly `CLKS_PER_BIT` cycles |
| REQ-02 | RX uses `uart_rx` only after a two-flip-flop synchronizer and confirms the start bit at its middle |
| REQ-03 | RX samples 8 data bits and the stop bit at mid-bit; stop LOW: drop the byte and set `rx_frame_err` |
| REQ-04 | Bit time is set by `CLK_HZ` and `BAUD` at elaboration; clock enables only, no generated clock |
| REQ-05 | TX and RX FIFOs are synchronous, 16 deep × 8 wide |
| REQ-06 | A transfer happens at `posedge clk` when valid && ready; `m_rx_valid` / `m_rx_data` stay stable while stalled |
| REQ-07 | A FIFO never overwrites unread data and never underflows; order is preserved across pointer wrap |
| REQ-08 | Full + push + pop in the same cycle: both accepted, `count` stays 16 |
| REQ-09 | Empty + push + pop in the same cycle: only the push is accepted (no bypass) |
| REQ-10 | Synchronous reset clears FIFOs and flags, TX goes idle HIGH; RX accepts a start bit only after 2 consecutive HIGH samples of the synchronized line |
| REQ-11 | RX FIFO full and not popped when a byte arrives: drop the new byte, set `rx_overrun` |
| REQ-12 | Error flags are sticky; cleared by `clear_errors` or reset; if set and clear coincide, SET wins |
| REQ-13 | Self-checking tests: stimulus and expected values never come from DUT internals; every test has a timeout |
| REQ-14 | Lint, synthesis sanity check and regression run from a clean checkout |

## 4. FIFO behavior

`pop_valid = 1` exactly when `count != 0`. `pop_data` shows the oldest entry without waiting for a pop (show-ahead).

| Before the edge | push_req | pop_req | Push accepted | Pop accepted | count after | Why |
|---|:-:|:-:|:-:|:-:|:-:|---|
| Empty | 1 | 1 | yes | no | 1 | No bypass: `pop_valid` is 0 when empty, so only push writes `mem[0]` |
| Empty | 0 | 1 | no | no | 0 | Underflow prevented because `pop_valid` is 0 |
| 0 < count < 16 | 1 | 0 | yes | no | +1 | Free slot exists and no pop requested |
| 0 < count < 16 | 0 | 1 | no | yes | −1 | Unread data exists and no push requested |
| 0 < count < 16 | 1 | 1 | yes | yes | same | Distinct slots read (`rd_ptr`) and written (`wr_ptr`) |
| Full | 1 | 0 | no | no | 16 | Overwrite prevented because `push_ready` is 0 |
| Full | 1 | 1 | yes | yes | 16 | Old head at `rd_ptr` is read on this edge as new word overwrites `wr_ptr` (same slot) |

`push_ready` therefore depends combinationally on `pop_req`. Rule for the integration: `pop_req` must never depend combinationally on `push_ready` of the same FIFO (combinational loop).

## 5. Transmitter

| State | `txd` | Leaves when |
|---|:-:|---|
| IDLE | 1 | a byte is accepted (`tx_valid && tx_ready`): copy it, go to START |
| START | 0 | after `CLKS_PER_BIT` cycles |
| DATA | bit 0 … bit 7 | after 8 × `CLKS_PER_BIT` cycles |
| STOP | 1 | after `CLKS_PER_BIT` cycles, go to IDLE |

Open question: how many extra idle cycles are there between two back-to-back frames? Answer: **1 clock cycle** (STOP finishes into IDLE where `txd = 1` and `tx_ready = 1`; the next accepted byte starts START on the following posedge). Effective max byte rate ≈ `50e6 / (10 * 434 + 1) = 11,518.1 bytes/s` (vs theoretical `11,520.7 bytes/s`).

## 6. Receiver

| State | Action |
|---|---|
| WAIT_IDLE | after reset or an error: wait for 2 consecutive HIGH samples, then IDLE |
| IDLE | `rxd` LOW starts a frame |
| START | after about `CLKS_PER_BIT/2`: still LOW → DATA; HIGH → false start, WAIT_IDLE |
| DATA | sample every `CLKS_PER_BIT` cycles, LSB first |
| STOP | sample one bit later: HIGH → `rx_valid` pulse, IDLE; LOW → `frame_err` pulse, WAIT_IDLE |

Open question: which reset value must the two `rx_sync` flip-flops have, so that reset released while the line is LOW does not create a ghost byte (REQ-10)? Answer and reason: **`1'b0`**. If reset to `1'b1` and `rst_n` releases while `uart_rx` is LOW, the first synchronized sample seen by `uart_rx` is still `1` (from reset) followed by `0`, risking a false HIGH count / falling-edge ghost start bit. Resetting both FFs to `1'b0` guarantees `WAIT_IDLE` cannot see two consecutive HIGH samples until the physical `uart_rx` line is truly idle HIGH.

## 7. Top level

Ports: see `rtl/uart_fifo_top.sv`. `s_tx_*` is driven by the user logic, which must hold valid and data until ready. `tx_busy` is 1 from the start bit to the end of the stop bit; it does not say that the TX FIFO is empty.

## 8. Tolerance to baud-rate error

Prediction, to be compared with `tb_baud_sweep` (T05). The receiver samples the stop bit 9.5 of its own bit times after the start edge.

![RX sampling points and the two limits](rx_sampling.png)

- Slow sender: the sample must still fall after bit 7 ends → `9.5 * N > 9 * T` ⇒ `1 + e > 9 / 9.5` ⇒ **`e > −5.26%`**.
- Fast sender, back-to-back frames: the sample must fall before the stop bit ends → `9.5 * N < 10 * T` ⇒ `1 + e < 10 / 9.5` ⇒ **`e < +5.26%`**.

Range promised by this IP (checked by the test, with margin): **±4.0%** (leaves >1% margin for discrete `CLKS_PER_BIT` quantization, 2-FF sync sampling jitter, and start-edge detection delay).

## 9. Test matrix

Tier M is needed for v1.0. Results are recorded in [STATUS.md](../STATUS.md).

| Test | REQ | Tier | Stimulus | Expected | Testbench |
|---|---|:-:|---|---|---|
| T01 | 01 | M | TX bytes 55, AA, 00, FF | the monitor decodes the same bytes | `tb_uart_tx` |
| T02 | 01, 04 | M | measure each bit | exactly `CLKS_PER_BIT` cycles | `tb_uart_tx` |
| T03 | 02 | M | external frames A5 and others | same bytes received | `tb_uart_rx` |
| T04 | 02 | M | LOW pulse shorter than half a bit | no byte | `tb_uart_rx` |
| T05 | 02, 03 | M | sender −8% … +8% | table of frames received; promised range passes | `tb_baud_sweep` |
| T06 | 03 | M | stop bit LOW | byte dropped, frame error | `tb_uart_rx` |
| T07 | 07 | M | pop while empty | nothing happens | `tb_sync_fifo` |
| T08 | 07 | M | push while full | rejected, old data intact | `tb_sync_fifo` |
| T09 | 08 | M | full + push + pop | both accepted, count 16 | `tb_sync_fifo` |
| T10 | 09 | M | empty + push + pop | only push accepted | `tb_sync_fifo` |
| T11 | 07 | M | random, ≥ 1000 transfers | matches the queue model | `tb_sync_fifo` |
| T12 | 06 | M | `s_tx_ready` = 0 for many cycles | byte accepted once | `tb_uart_fifo_top` |
| T13 | 06 | M | `m_rx_ready` = 0 for many cycles | valid and data stable | `tb_uart_fifo_top` |
| T14 | 10 | M | reset while idle | empty, flags 0, TX HIGH | `tb_uart_fifo_top` |
| T15 | 10 | M | reset in mid-frame, line LOW at release | no ghost byte, next frame received | `tb_uart_rx`, `tb_uart_fifo_top` |
| T16 | 11 | M | 17th byte while full | dropped, `rx_overrun` = 1 | `tb_uart_fifo_top` |
| T17 | 08, 11 | M | byte arrives in the cycle of a pop, FIFO full | accepted, no overrun | `tb_uart_fifo_top` |
| T18 | 12 | M | clear; clear with a new error | cleared; SET wins | `tb_uart_fifo_top` |
| T20 | 13 | M | 256 random bytes both ways, random stalls | 0 mismatch, several seeds | `tb_uart_fifo_top` |
| T21 | 13 | M | expected byte that never comes | the checker reports it | `tb_uart_fifo_top` |
| T22 | 13 | E | known bugs injected in the RTL | every mutant caught | `scripts/mutation_check.sh` |
| T23 | 14 | M | lint, Yosys | no warning, no latch | `scripts/lint.sh`, `scripts/synth.sh` |
| T24 | 14 | M | clean checkout | regression passes on GitHub Actions | `.github/workflows/ci.yml` |

T19 (long TX → RX loopback) is left out on purpose: a loopback still passes when TX and RX share the same mistake.

## 10. Pre-layout `sky130_fd_sc_hd` synthesis & STA

Constraints: `constraints/uart_fifo.sdc` (50 MHz / `20 ns`, uncertainty `0.20 / 0.10 ns`, `input_delay 0.4·T / 0.20 ns`, `output_delay 0.2·T / 0.00 ns`, `load 0.02 pF`, `set_false_path -from [get_ports uart_rx]`). Synthesized with Yosys `0.33` (`352` FFs, `14,689.09 µm²`, cells only); analyzed with OpenSTA `2.3.1` (`STA_FLOW_OK=YES`, `TIMING_TARGET_MET=PASS`):

| Corner | Setup slack (`20 ns`) | Hold slack (`20 ns`) | Critical group |
|---|:-:|:-:|---|
| `ss` (−40 °C, 1.40 V) | `+6.243 ns` | `+0.571 ns` | `reg2out` (`reg2reg`: `+7.055`, `in2reg`: `+7.254`) |
| `tt` (25 °C, 1.80 V) | `+10.661 ns` | `+0.277 ns` | `in2reg` (`reg2out`: `+13.256`, `reg2reg`: `+16.706`) |
| `ff` (−40 °C, 1.95 V) | `+11.124 ns` | `+0.150 ns` | `in2reg` (`reg2out`: `+14.276`, `reg2reg`: `+17.917`) |

At `ss`, the swept minimum period is **`13 ns` (`+0.055 ns` PASS)**; `12.9 ns` fails (`−0.045 ns`). No layout, CTS, or wire parasitics are included.
