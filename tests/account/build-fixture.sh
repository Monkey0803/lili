#!/bin/bash
# Build only in a fresh directory with a distinct package and no network permission.
set -eu
cd "$(dirname "$0")/../.."
source scripts/env.sh
work=$(mktemp -d)
mkdir -p "$work/entry"
cp -R AppScope hvigor hvigorfile.ts oh-package.json5 build-profile.json5 "$work/"
cp -R entry/{build-profile.json5,hvigorfile.ts,oh-package.json5,src} "$work/entry/"
ln -s "$PWD/rust" "$work/rust"
cp tests/account/Transport.ets "$work/entry/src/main/ets/data/"
cd "$work"
node <<'JS'
const fs = require('fs');
for (const path of ['AppScope/app.json5', 'AppScope/resources/base/element/string.json', 'entry/src/main/module.json5']) {
  const obj = JSON.parse(fs.readFileSync(path));
  if (obj.app) obj.app.bundleName = 'com.monkey0803.lili.accountfixture';
  if (obj.string) obj.string[0].value = 'Lili 测试';
  if (obj.module) obj.module.requestPermissions = [];
  fs.writeFileSync(path, JSON.stringify(obj));
}
JS
ohpm install
hvigorw --no-incremental --mode module -p module=entry@default -p product=default assembleHap
echo "$work/entry/build/default/outputs/default/entry-default-unsigned.hap"
