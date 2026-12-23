#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
source scripts/env.sh
bash ../HAR/prepare-profile.sh
for module in harmony-ui toast-kit harmony-motion; do
  test -f "../HAR/$module/oh-package.json5" || { echo "缺少 ../HAR/$module，请先检出 Monkey0803/HAR" >&2; exit 1; }
done
python3 ../HAR/harmony-ui/tools/check-ui.py
cargo build --manifest-path rust/Cargo.toml --locked --release --target aarch64-unknown-linux-ohos
ohpm install
hvigorw --no-incremental --mode module -p module=entry@default -p product=default assembleHap
