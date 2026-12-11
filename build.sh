#!/usr/bin/env bash
# Build the Verilator simulator for a BOOM configuration.
#
# Usage:  ./build.sh [CONFIG]
#   CONFIG defaults to SmallBoomV3Config. Other BOOM configs in Chipyard:
#   MediumBoomV3Config, LargeBoomV3Config, MegaBoomV3Config, DualSmallBoomV3Config,
#   SmallBoomV4Config, MediumBoomV4Config, ... (see
#   chipyard/generators/chipyard/src/main/scala/config/BoomConfigs.scala)
#
# Env:    JOBS=<n>   parallel make jobs (default: number of CPUs)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -f "$ROOT/env.sh" ] || { echo "Run ./setup.sh first." >&2; exit 1; }
# shellcheck disable=SC1091
set +u; source "$ROOT/env.sh"; set -u

CONFIG="${1:-${CONFIG:-SmallBoomV3Config}}"
JOBS="${JOBS:-$(nproc)}"
mkdir -p "$ROOT/logs"

echo "==== Building Verilator simulator for $CONFIG (jobs=$JOBS) ===="
cd "$BOOM_WORK/chipyard/sims/verilator"
make -j"$JOBS" CONFIG="$CONFIG" 2>&1 | tee "$ROOT/logs/build-$CONFIG.log"

SIM="$BOOM_WORK/chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG"
[ -x "$SIM" ] || { echo "Build finished but $SIM is missing." >&2; exit 1; }
echo
echo "Simulator: $SIM"
echo "Generated Verilog: $BOOM_WORK/chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.$CONFIG/"
echo "Next: ./run.sh $CONFIG"
