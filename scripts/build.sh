#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
source scripts/env.sh
python3 ../HAR/harmony-ui/tools/check-ui.py
cargo build --manifest-path rust/Cargo.toml --locked --release --target aarch64-unknown-linux-ohos
ohpm install
hvigorw --no-incremental --mode module -p module=entry@default -p product=default assembleHap
