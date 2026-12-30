#!/usr/bin/env bash
# Fault injection: applies one known bug at a time to a copy of rtl/ and expects the named testbench to FAIL.
# [ERROR] means the sed pattern did not change the file, so the mutant was never tested.
set -u
cd "$(dirname "$0")/.."
# Format: "name|file|sed expression|testbench". Fill this in after the RTL is stable, for example:
#   "fifo_count_on_request|sync_fifo.sv|s/push_accept/push_req/|tb_sync_fifo"
MUTANTS=(
  "fifo_pointer_on_request|sync_fifo.sv|s/if (push_accept) wr_ptr/if (push_req) wr_ptr/|tb_sync_fifo"
  "fifo_no_full_pp|sync_fifo.sv|s/assign push_ready.*/assign push_ready  = (cnt != DEPTH_C);/|tb_sync_fifo"
  "tx_msb_first|uart_tx.sv|s/txd = shreg\[0\];/txd = shreg[7];/|tb_uart_tx"
  "tx_bit_one_clock_short|baud_gen.sv|s/CNT_W'(CLKS_PER_BIT - 1)/CNT_W'(CLKS_PER_BIT - 2)/|tb_uart_tx"
  "rx_skip_wait_idle|uart_rx.sv|s/state     <= ST_WAIT_IDLE;/state     <= ST_IDLE;/|tb_uart_rx"
  "rx_arm_on_one_sample|uart_rx.sv|s/if (seen_hi) begin/if (1'b1) begin/|tb_uart_rx"
  "rx_sync_resets_to_1|rx_sync.sv|s/<= 1'b0;/<= 1'b1;/|tb_uart_rx"
  "rx_sample_quarter_bit|uart_rx.sv|s/(CLKS_PER_BIT \/ 2) - 1/(CLKS_PER_BIT \/ 4) - 1/|tb_baud_sweep"
  "top_ferr_clear_wins|uart_fifo_top.sv|s/if (rx_ferr_pulse)  /if (rx_ferr_pulse \&\& !clear_errors)  /|tb_uart_fifo_top"
  "top_overrun_clear_wins|uart_fifo_top.sv|s/if (rx_overrun_pulse)  /if (rx_overrun_pulse \&\& !clear_errors)  /|tb_uart_fifo_top"
  "top_overrun_on_full_only|uart_fifo_top.sv|s/rx_byte_valid \&\& !rx_fifo_ready/rx_byte_valid \&\& (rx_count == 5'd16)/|tb_uart_fifo_top"
)
[ ${#MUTANTS[@]} -gt 0 ] || { echo "NO MUTANTS DEFINED: edit MUTANTS in scripts/mutation_check.sh"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
log=results/mutation_check.log; mkdir -p results; : >"$log"; caught=0; bad=0
for m in "${MUTANTS[@]}"; do
  IFS='|' read -r name file expr tb <<<"$m"
  rm -rf "$tmp/rtl"; cp -r rtl "$tmp/rtl"; sed -i "$expr" "$tmp/rtl/$file"
  if cmp -s "rtl/$file" "$tmp/rtl/$file"; then echo "[ERROR]   $name: sed pattern did not match" | tee -a "$log"; bad=$((bad+1)); continue; fi
  out=$(make -s --no-print-directory sim T="$tb" RTL_DIR="$tmp/rtl" BLD="$tmp/obj_$name" 2>&1); rc=$?
  if grep -q "BUILD ERROR" <<<"$out"; then echo "[ERROR]   $name: mutant does not compile" | tee -a "$log"; bad=$((bad+1))
  elif [ $rc -eq 0 ] && grep -q "ALL PASS" <<<"$out"; then echo "[ESCAPED] $name: $tb still passes" | tee -a "$log"; bad=$((bad+1))
  else echo "[CAUGHT]  $name by $tb" | tee -a "$log"; caught=$((caught+1)); fi
done
echo "== $caught/${#MUTANTS[@]} mutants caught ==" | tee -a "$log"
[ "$bad" -eq 0 ]
