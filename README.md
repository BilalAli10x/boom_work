# boom_work

One-script setup to build and simulate the **BOOM** out-of-order RISC-V core
(through [Chipyard](https://github.com/ucb-bar/chipyard) 1.15.0) on Verilator.
Everything lives inside this folder; nothing is installed system-wide and no
`sudo` is needed.

```
git clone <this repo> boom_work
cd boom_work
./setup.sh                 # once: installs all tools into ./tools
./build.sh                 # builds the SmallBoomV3Config Verilator simulator
./run.sh                   # compiles hello.c and runs it on BOOM
```

## What has been tested

`setup.sh` was run from a clean folder on Ubuntu 24.04 (x86_64) in a cloud
machine. That run checked these parts:

| Part | Status |
|---|---|
| Miniforge install into `tools/miniforge3` | tested, works |
| Chipyard 1.15.0 clone | tested, works |
| Chipyard step 1: conda env `boom` (GCC, Verilator, Java, sbt, ...) | tested, works |
| Chipyard step 2: all submodules, with the Gemmini fix below | tested, works |
| Chipyard step 3: Spike, pk, riscv-tests, libgloss | tested, works |
| Chipyard step 5: Scala/sbt precompile | **not tested** (the cloud machine could not reach the sbt download sites) |
| Chipyard step 10: firtool (CIRCT) download | **not tested** (comes after step 5) |
| `./build.sh` (Scala elaboration + Verilator build) | **not tested** |
| `./run.sh` hello world | **not tested** |

So the first untested command is the end of `./setup.sh`. If it stops there,
see [If something fails](#if-something-fails); you can resume without redoing
the hour of toolchain work.

Size after the tested part: `tools/` 6.6 GB, `chipyard/` 4.6 GB.

## What goes where

| Path | What it is |
|---|---|
| `setup.sh` | the one setup script |
| `build.sh` | builds a Verilator simulator for a BOOM config |
| `run.sh` | runs hello world, riscv-tests, benchmarks or your own ELF |
| `env.sh` | written by `setup.sh`; `source env.sh` in a new shell to use the tools by hand |
| `tools/miniforge3/` | private conda install |
| `tools/miniforge3/envs/boom/` | RISC-V GCC, Spike, pk, riscv-tests, Verilator, Java, sbt, firtool (CIRCT) |
| `tools/cache/` | coursier download cache |
| `chipyard/` | Chipyard checkout; BOOM's source is in `chipyard/generators/boom` |
| `chipyard/.ivy2`, `chipyard/.sbt` | sbt's own caches (Chipyard keeps them in its folder) |
| `logs/` | logs of setup, build and run |

`tools/`, `chipyard/`, `env.sh` and `logs/` are in `.gitignore`.

## Prerequisites

- Linux, x86_64 (aarch64 should work but is untested). Tested on Ubuntu 24.04.
- These commands must exist: `git`, `make`, `bash`, `tar`, `gzip`, `patch`,
  `which`, and `curl` or `wget`. On Ubuntu/Debian:
  `sudo apt install git make curl patch` (the rest are there by default).
  `setup.sh` checks this first and stops with a clear message if one is missing.
- Internet access to github.com, conda.anaconda.org, repo1.maven.org,
  repo.scala-sbt.org, repo.typesafe.com and oss.sonatype.org (sbt fetches its
  Scala dependencies from the last three plus Maven Central). Check with:
  ```
  for h in repo1.maven.org repo.scala-sbt.org repo.typesafe.com oss.sonatype.org; do
    curl -s -o /dev/null -w "$h %{http_code}\n" https://$h/; done
  ```
  Any code from 200 to 404 means the site is reachable; `000` means it isn't.
- Disk: about **40 GB** free (conda env ~6 GB, Chipyard with submodules ~15 GB,
  one built BOOM config a few GB more).
- RAM: 16 GB is enough for Small/Medium BOOM. Large/Mega BOOM Verilator builds
  want 32 GB or more.
- Do not run it inside another active conda env (`conda deactivate` first).

The compilers that build Spike and the Verilator model come from the conda env,
so the host's own gcc version doesn't matter.

## Time

Rough guide for a 4-core / 16 GB machine. The build and run times are
estimates, not measured here.

| Step | Time |
|---|---|
| `./setup.sh` | ~1 h (most of it cloning submodules and building Spike/pk/tests), plus ~10-20 min for the Scala precompile |
| `./build.sh` (SmallBoomV3Config) | ~30-60 min first time (Scala elaboration + Verilator C++ compile) |
| `./run.sh` hello world | ~1 min |

## Step by step

### 1. Setup (once)

```
./setup.sh
```

It does four things, each skipped if already done, so you can re-run it after
a network failure:

1. Installs Miniforge into `tools/miniforge3` (does not touch `~/.bashrc`).
2. Clones Chipyard 1.15.0 into `chipyard/` (`CHIPYARD_VERSION=... ./setup.sh` for another tag).
3. Runs Chipyard's own `build-setup.sh riscv-tools --use-lean-conda`, which
   makes the conda env (step 1), checks out all submodules (step 2), builds
   Spike / pk / riscv-tests / libgloss (step 3), precompiles the Scala sources
   (step 5) and downloads firtool (step 10). FireSim, FireMarshal and ctags
   (steps 4, 6-9) are skipped by `--use-lean-conda`.
4. Writes `env.sh` and prints the tool versions.

Success looks like this at the end:
```
==== [boom_work] Setup complete. Next:  source env.sh && ./build.sh && ./run.sh ====
```
with a path for `gcc`, `spike` and a version for `verilator`, `firtool` and Java.

Log: `logs/setup.log` (Chipyard's part is also in `chipyard/build-setup.log`).

### 2. Build

```
./build.sh                        # SmallBoomV3Config
./build.sh MediumBoomV3Config     # or any other config
JOBS=8 ./build.sh                 # parallel jobs (default: all CPUs)
```

BOOM configs available (from `chipyard/generators/chipyard/src/main/scala/config/BoomConfigs.scala`):
`SmallBoomV3Config`, `MediumBoomV3Config`, `LargeBoomV3Config`, `MegaBoomV3Config`,
`DualSmallBoomV3Config`, and the newer V4 line `SmallBoomV4Config`,
`MediumBoomV4Config`, ... (Chipyard marks V4 as less stable).

Success: the script ends with `Simulator: .../simulator-chipyard.harness-SmallBoomV3Config`.

Outputs:
- simulator: `chipyard/sims/verilator/simulator-chipyard.harness-<CONFIG>`
- generated Verilog: `chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.<CONFIG>/gen-collateral/`

### 3. Run

```
./run.sh                              # hello world
./run.sh tests                        # all RV64 ISA tests from riscv-tests
./run.sh bmarks                       # riscv-tests benchmarks (dhrystone, median, ...)
./run.sh /path/to/prog.riscv          # your own bare-metal ELF
./run.sh MediumBoomV3Config           # pick the config (must be built)
WAVES=1 ./run.sh                      # waveform + instruction log (builds a separate debug simulator first, slow)
```

Success for hello world: the program output shows
```
Hello world from core 0, a sonicboom
```
(`sonicboom` is how Chipyard's `hello.c` names BOOM's `marchid`; on Rocket it says `rocket`.)

Outputs go to `chipyard/sims/verilator/output/chipyard.harness.TestHarness.<CONFIG>/`.

### Working by hand

```
source env.sh                          # conda env + $RISCV
cd chipyard/sims/verilator
make CONFIG=SmallBoomV3Config
make CONFIG=SmallBoomV3Config run-binary BINARY=$RISCV/riscv64-unknown-elf/share/riscv-tests/isa/rv64ui-p-simple
```

`run-binary` (not `-fast`) also writes a commit trace to the `.out` file.

## If something fails

Logs to read first: `logs/setup.log`, `chipyard/build-setup.log`,
`logs/build-<CONFIG>.log`, `logs/run-hello-<CONFIG>.log`.

### Setup stops at Chipyard step 5 (Pre-compiling Chipyard Scala sources)

This is the first step that has not been tested. The log says
`Build script failed with exit code ... at step 5`.

- **Download errors** (`Server access Error`, `not found`, `Connection refused`,
  `unresolved dependency`, `sbt-antlr4`): sbt can't reach its sites. Run the
  `curl` check under Prerequisites. Behind a company proxy, give Java the proxy
  before re-running:
  ```
  export JAVA_TOOL_OPTIONS="-Dhttps.proxyHost=PROXY -Dhttps.proxyPort=PORT -Dhttp.proxyHost=PROXY -Dhttp.proxyPort=PORT -Xmx8G -Xss8M"
  ```
- **`OutOfMemoryError` / `GC overhead limit`**: give sbt more heap, for example
  `export JAVA_HEAP_SIZE=12G`, or close other programs.
- **Resume** without redoing steps 1-3 (the conda env is reused automatically):
  ```
  CY_SKIP="2 3" ./setup.sh
  ```
  If a later step fails instead, skip every step that already passed the same
  way, for example `CY_SKIP="2 3 5"` when only step 10 (firtool) failed.

### Setup stops at step 2 (submodules)

- Asks for a GitHub user name/password, or `could not read Username`: a
  submodule URL is gone. `setup.sh` already handles the known one (Gemmini's
  `rocc-software`). For another one, note its path from the log, run
  `git -C <parent repo> config submodule.<name>.update none`, then `./setup.sh`.
- Network cut halfway: just run `./setup.sh` again.

### Setup stops at step 10 (Installing CIRCT)

The firtool download comes from GitHub releases. Re-run with
`CY_SKIP="2 3 5" ./setup.sh`.

### `./build.sh` fails

- During Scala elaboration (log shows `[error]` lines from sbt): the same
  network and memory fixes as step 5 apply. A typo in the config name gives
  `ClassNotFoundException`; check the name against `BoomConfigs.scala`.
- During the Verilator C++ compile (`g++: fatal error: Killed signal` or the
  machine freezes): out of RAM. Use fewer jobs, for example `JOBS=2 ./build.sh`.
- `verilator: command not found` or an old Verilator: run `source env.sh` and
  check `which verilator` points into `tools/miniforge3/envs/boom`.
- To rebuild from scratch for one config:
  `make -C chipyard/sims/verilator CONFIG=SmallBoomV3Config clean` then `./build.sh`.

### `./run.sh` fails or hangs

- `simulator-chipyard.harness-<CONFIG>` missing: build that config first; the
  config given to `run.sh` must match the one you built.
- `riscv64-unknown-elf-gcc: not found` while compiling hello.c: run
  `source env.sh`; step 3 of setup may not have finished.
- No `Hello world` line: read the `.log` next to the `.out` in the output
  folder. As a smaller check, run one ISA test:
  `source env.sh && ./run.sh $RISCV/riscv64-unknown-elf/share/riscv-tests/isa/rv64ui-p-simple`.
  It should finish in seconds with no `FAILED` line.

### Start over

`rm -rf tools chipyard env.sh logs` and run `./setup.sh` again.

## Notes and workarounds

- **Gemmini submodule**: Gemmini's test repo points at
  `github.com/ibm/rocc-software`, which no longer exists, so Chipyard's
  submodule step fails (or asks for a GitHub password). `setup.sh` marks just
  that submodule as skipped. BOOM doesn't use it.
- `setup.sh` adds one line to `~/.conda/environments.txt` (conda does this for
  every env it makes). Nothing else is written outside this folder.
