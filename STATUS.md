# STATUS: UART TX/RX + FIFO IP

Last updated: 2027-01-01

## Gates

| Gate | Scope | Status | Evidence |
|---|---|---|---|
| G0 | `docs/SPEC.md` frozen (FIFO table, TX gap, `rx_sync` reset, baud math) | PASS | `docs/SPEC.md` |
| G1 | `sync_fifo`, `sync_fifo_sva`, T07–T11 | PASS | `results/tb_sync_fifo.log` |
| G2 | `baud_gen`, `uart_tx`, `uart_monitor`, T01, T02 | PASS | `results/tb_uart_tx.log` |
| G3 | `rx_sync`, `uart_rx`, `uart_driver`, T03, T04, T06, T15, baud sweep T05 | PASS | `results/tb_uart_rx.log`, `results/tb_baud_sweep.log` |
| G4 | `uart_fifo_top`, `uart_fifo_top_sva`, T12–T18, T20, T21, 20 seeds, cov `10/10` | PASS | `results/tb_uart_fifo_top.log`, `results/tb_uart_fifo_top__seeds.log`, `results/func_cov.log` |
| G5 | Lint (`6/6`), Yosys synth, mutation (`11/11`), README | PASS | `results/yosys_synth.log`, `results/mutation_check.log` |
| G6 (`v1.1`) | `sky130_fd_sc_hd` synth (`352` FFs, `14,689 µm²`), `constraints/uart_fifo.sdc`, 3-corner OpenSTA (`20 ns` + `ss` sweep to `13 ns`) | PASS | `STA_FLOW_OK=YES`, `TIMING_TARGET_MET=PASS`, `results/asic/stat_r0.txt`, `results/asic/sta_r0_p20_*.log` |
| CI | GitHub Actions `ci` #1 on `main` (`0f9d688`, `make regress`, `1m 3s`) | PASS | [Actions](https://github.com/Duwoang/digital-p2-uart-fifo-ip/actions/workflows/ci.yml) |

## Not run

Place-and-route / post-layout STA, board demo, STA on CI (requires `sky130` libs).
