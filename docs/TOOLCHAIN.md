# Toolchain

- OS: Windows 11 Pro, WSL2 Ubuntu 24.04
- Verilator: `5.020 2024-01-01 rev (Debian 5.020-1)`
- Yosys: `0.33` (synthesis sanity check only)
- GNU Make: `4.3`, GTKWave: `v3.3.116`, Python: `3.7.12` (standard library only)
- CI: GitHub Actions `ubuntu-24.04`, Verilator from apt (the version is printed in the CI log)

Verilator 5.020 notes for this repository:

- `--assert` is needed, otherwise assertions are skipped silently (already set in the `Makefile`).
- `cover property` works with `--coverage-user`; `covergroup` is not supported.
- `default disable iff` is not supported; write `disable iff (!rst_n)` in every property.
- Coverage data is written only with a custom `main` (`scripts/cov_main.cpp.in`).
