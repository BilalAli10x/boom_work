#!/usr/bin/env bash
# Run programs on the BOOM Verilator simulator built by ./build.sh.
#
# Usage:
#   ./run.sh [CONFIG]                    hello world (chipyard/tests/hello.c)
#   ./run.sh [CONFIG] tests              all RV64 riscv-tests ISA tests
#   ./run.sh [CONFIG] bmarks             riscv-tests benchmarks (dhrystone, ...)
#   ./run.sh [CONFIG] /path/to/prog.riscv   any bare-metal RISC-V ELF
#
# CONFIG defaults to SmallBoomV3Config (must match what you built).
# Add WAVES=1 to dump an FST waveform (slower), e.g.  WAVES=1 ./run.sh
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$ROOT/env.sh" ] || { echo "Run ./setup.sh first." >&2; exit 1; }
# shellcheck disable=SC1091
set +u; source "$ROOT/env.sh"; set -u

CONFIG="${CONFIG:-SmallBoomV3Config}"
if [ $# -gt 0 ] && [[ "$1" == *Config ]]; then CONFIG="$1"; shift; fi
WHAT="${1:-hello}"
JOBS="${JOBS:-$(nproc)}"
SIMDIR="$BOOM_WORK/chipyard/sims/verilator"
OUTDIR="$SIMDIR/output/chipyard.harness.TestHarness.$CONFIG"
mkdir -p "$ROOT/logs"

target=run-binary-fast
[ "${WAVES:-0}" = 1 ] && target=run-binary-debug

run_elf() {  # path to ELF
  local elf; elf="$(realpath "$1")"
  echo "==== Running $(basename "$elf") on $CONFIG ===="
  make -C "$SIMDIR" CONFIG="$CONFIG" BINARY="$elf" LOADMEM=1 "$target"
  local name; name="$(basename "${elf%.*}")"
  echo
  echo "---- program output ($OUTDIR/$name.out) ----"
  cat "$OUTDIR/$name.out" 2>/dev/null || true
  echo "---- simulator log:  $OUTDIR/$name.log"
}

case "$WHAT" in
  hello)
    echo "==== Compiling chipyard/tests/hello.c ===="
    cmake -S "$BOOM_WORK/chipyard/tests" -B "$BOOM_WORK/chipyard/tests/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
    cmake --build "$BOOM_WORK/chipyard/tests/build" --target hello
    run_elf "$BOOM_WORK/chipyard/tests/build/hello.riscv" 2>&1 | tee "$ROOT/logs/run-hello-$CONFIG.log"
    ;;
  tests)
    make -C "$SIMDIR" -j"$JOBS" CONFIG="$CONFIG" LOADMEM=1 run-asm-tests-fast 2>&1 | tee "$ROOT/logs/run-tests-$CONFIG.log"
    ;;
  bmarks)
    make -C "$SIMDIR" -j"$JOBS" CONFIG="$CONFIG" LOADMEM=1 run-bmark-tests-fast 2>&1 | tee "$ROOT/logs/run-bmarks-$CONFIG.log"
    ;;
  *)
    [ -f "$WHAT" ] || { echo "No such file: $WHAT" >&2; exit 1; }
    run_elf "$WHAT" 2>&1 | tee "$ROOT/logs/run-$(basename "$WHAT")-$CONFIG.log"
    ;;
esac
