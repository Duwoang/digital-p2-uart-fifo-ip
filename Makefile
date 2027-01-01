# UART + FIFO IP simulation. Run in WSL2 (requires make and Verilator 5.020).
#   make sim T=tb_sync_fifo             # run one testbench
#   make sim T=tb_sync_fifo WAVE=1      # also dump wave.vcd (the TB must call $dumpfile under `ifdef WAVE)
#   make sim T=tb_uart_fifo_top SEED=7  # choose the $urandom seed (default 1)
#   make regress                        # every tb_*.sv + lint, logs in results/
#   make lint | cov | synth | mutation  # see scripts/
#   make seeds T=tb_uart_fifo_top N=20  # one testbench with seeds 1..N
T       ?= tb_sync_fifo
SEED    ?= 1
N       ?= 20
RTL_DIR ?= rtl
BLD     ?= $(HOME)/.cache/p2-build/$(T)
SRC     := $(wildcard $(RTL_DIR)/*.sv) $(wildcard sva/*.sv) $(wildcard tb/bfm/*.sv) tb/$(T).sv
# --assert is required: without it Verilator skips every SVA assertion silently.
VFLAGS  := --binary --timing --assert -j 0 -Icommon -Wno-TIMESCALEMOD

PERIOD  ?= 20
PDK     ?= $(HOME)/pdk
export PDK PERIOD
.PHONY: sim regress lint cov libs synth synth_sky130 sta mutation seeds clean

sim:
	@mkdir -p $(BLD)
	@verilator $(VFLAGS) --Mdir $(BLD) --top-module $(T) $(if $(WAVE),--trace -DWAVE=1) $(SRC) >$(BLD)/build.log 2>&1 || { cat $(BLD)/build.log; echo "BUILD ERROR"; exit 1; }
	@echo "INFO $(T) seed=$(SEED)"
	@$(BLD)/V$(T) +verilator+seed+$(SEED)

regress:
	@bash scripts/regress.sh
lint:
	@bash scripts/lint.sh
cov:
	@bash scripts/func_cov.sh
libs:
	@bash scripts/get_libs.sh
synth:
	@bash scripts/synth.sh
synth_sky130:
	@bash scripts/synth_sky130.sh
sta:
	@bash scripts/sta.sh
mutation:
	@bash scripts/mutation_check.sh
seeds:
	@bash scripts/seeds.sh $(T) $(N)
clean:
	rm -rf $(HOME)/.cache/p2-build wave.vcd
