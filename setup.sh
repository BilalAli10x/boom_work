#!/usr/bin/env bash
# boom_work/setup.sh
#
# One script that sets up everything needed to build and simulate the
# BOOM RISC-V core (through Chipyard) on Verilator. Everything is installed
# inside this folder:
#
#   boom_work/tools/miniforge3      private conda (not added to your shell rc)
#   boom_work/tools/miniforge3/envs/boom
#                                   Chipyard's conda env: RISC-V GCC, Spike,
#                                   Verilator, Java, sbt, CIRCT (firtool), ...
#   boom_work/tools/cache           sbt/coursier download caches
#   boom_work/chipyard              Chipyard checkout (contains generators/boom)
#
# Nothing needs sudo. Re-running is safe: finished steps are skipped.
#
# Usage:  ./setup.sh            (log goes to logs/setup.log)
# Env:    CHIPYARD_VERSION=1.15.0   Chipyard release tag to use
#         CY_SKIP="2 3"             Chipyard build-setup steps to skip when
#                                   resuming after a failure (see README)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS="$ROOT/tools"
CONDA_DIR="$TOOLS/miniforge3"
CY_DIR="$ROOT/chipyard"
ENV_NAME="boom"
CHIPYARD_VERSION="${CHIPYARD_VERSION:-1.15.0}"
MINIFORGE_URL="https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-$(uname -m).sh"

mkdir -p "$TOOLS" "$TOOLS/cache" "$ROOT/logs"
exec > >(tee -a "$ROOT/logs/setup.log") 2>&1

say()  { echo; echo "==== [boom_work] $* ===="; }
die()  { echo "ERROR: $*" >&2; exit 1; }

say "Checking host prerequisites"
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64|Linux-aarch64) ;;
  *) die "Only Linux x86_64 / aarch64 is supported (found $(uname -s)-$(uname -m))." ;;
esac
missing=()
for c in git make bash tar gzip patch which; do
  command -v "$c" >/dev/null 2>&1 || missing+=("$c")
done
if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
  missing+=("curl-or-wget")
fi
[ ${#missing[@]} -eq 0 ] || die "Missing host tools: ${missing[*]}. See README 'Prerequisites'."
avail_gb=$(df -Pk "$ROOT" | awk 'NR==2{print int($4/1024/1024)}')
echo "Free disk here: ${avail_gb} GB (about 40 GB is needed)"
[ "$avail_gb" -ge 35 ] || echo "WARNING: less than 35 GB free, the setup may run out of space."

download() {  # url dest
  if command -v curl >/dev/null 2>&1; then curl -fL --retry 3 -o "$2" "$1"
  else wget -O "$2" "$1"; fi
}

# ---------------------------------------------------------------- 1. conda
if [ ! -x "$CONDA_DIR/bin/conda" ]; then
  say "1/4 Installing Miniforge into tools/miniforge3"
  download "$MINIFORGE_URL" "$TOOLS/miniforge.sh"
  bash "$TOOLS/miniforge.sh" -b -p "$CONDA_DIR"
  rm -f "$TOOLS/miniforge.sh"
else
  say "1/4 Miniforge already installed, skipping"
fi
# keep conda's package cache and envs inside tools/, and never touch ~/.bashrc
export CONDA_PKGS_DIRS="$CONDA_DIR/pkgs"
export CONDA_ENVS_PATH="$CONDA_DIR/envs"
export CONDA_AUTO_UPDATE_CONDA=false
# shellcheck disable=SC1091
source "$CONDA_DIR/etc/profile.d/conda.sh"
conda activate base

# ---------------------------------------------------------------- 2. chipyard
if [ ! -d "$CY_DIR/.git" ]; then
  say "2/4 Cloning Chipyard $CHIPYARD_VERSION into chipyard/"
  git clone https://github.com/ucb-bar/chipyard.git "$CY_DIR"
  git -C "$CY_DIR" checkout -q "$CHIPYARD_VERSION"
else
  say "2/4 chipyard/ already cloned, skipping"
fi

# ---------------------------------------------------------------- 3. build-setup
# Chipyard's own setup script does the heavy lifting:
#   - conda env with RISC-V toolchain, Verilator, Java, sbt (lean variant)
#   - all Chipyard submodules (BOOM, rocket-chip, ...)
#   - Spike, pk, riscv-tests, libgloss
#   - precompiles the Scala sources
#   - firtool (CIRCT)
# FireSim / FireMarshal / ctags are skipped (--use-lean-conda).
export COURSIER_CACHE="$TOOLS/cache/coursier"
export GIT_TERMINAL_PROMPT=0   # fail fast instead of asking for a GitHub password
if [ ! -f "$TOOLS/.chipyard-setup-done" ]; then
  say "3/4 Running Chipyard build-setup (this is the long part, ~1 hour)"
  cd "$CY_DIR"

  # Workaround: Gemmini's test repo points at github.com/ibm/rocc-software, which
  # no longer exists, so Chipyard's recursive submodule init stops there (or asks
  # for a password). BOOM doesn't use it, so mark that one submodule as skipped.
  git submodule update --init generators/gemmini
  git -C generators/gemmini submodule update --init software/gemmini-rocc-tests
  git -C generators/gemmini/software/gemmini-rocc-tests config submodule.rocc-software.update none

  extra=()
  if [ -d "$CONDA_DIR/envs/$ENV_NAME" ]; then
    # conda env was made by an earlier, interrupted run: reuse it
    echo "Conda env '$ENV_NAME' already exists, skipping Chipyard step 1"
    set +u; source "$CY_DIR/env.sh"; set -u
    extra+=(-s 1)
  fi
  for n in ${CY_SKIP:-}; do extra+=(-s "$n"); done
  echo "build-setup.sh riscv-tools --use-lean-conda --conda-env-name $ENV_NAME ${extra[*]}"
  if ! ./build-setup.sh riscv-tools --use-lean-conda --conda-env-name "$ENV_NAME" "${extra[@]}"; then
    echo
    echo "ERROR: Chipyard build-setup failed. The failing step number is in the"
    echo "'Build script failed ... at step N' line above (full log: chipyard/build-setup.log)."
    echo "Fix the cause (see README 'If something fails'), then resume by skipping"
    echo "the steps that already passed, for example after a step 5 (Scala) failure:"
    echo "    CY_SKIP=\"2 3\" ./setup.sh"
    exit 1
  fi
  touch "$TOOLS/.chipyard-setup-done"
else
  say "3/4 Chipyard build-setup already done, skipping"
fi

# ---------------------------------------------------------------- 4. env file
say "4/4 Writing env.sh"
cat > "$ROOT/env.sh" <<ENVEOF
# Source this file in every new shell:  source env.sh
# (auto-generated by setup.sh)
export BOOM_WORK="$ROOT"
export CONDA_PKGS_DIRS="\$BOOM_WORK/tools/miniforge3/pkgs"
export CONDA_ENVS_PATH="\$BOOM_WORK/tools/miniforge3/envs"
export COURSIER_CACHE="\$BOOM_WORK/tools/cache/coursier"
source "\$BOOM_WORK/tools/miniforge3/etc/profile.d/conda.sh"
source "\$BOOM_WORK/chipyard/env.sh"     # activates the '$ENV_NAME' env, sets \$RISCV
ENVEOF

# quick sanity check
set +u; source "$ROOT/env.sh"; set -u
echo "RISCV     = $RISCV"
echo "gcc       = $(command -v riscv64-unknown-elf-gcc)"
echo "verilator = $(verilator --version)"
echo "spike     = $(command -v spike)"
echo "firtool   = $(firtool --version 2>/dev/null | head -1)"
java -version 2>&1 | head -1

say "Setup complete. Next:  source env.sh && ./build.sh && ./run.sh"
