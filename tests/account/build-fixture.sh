#!/bin/bash
# Offline by default. The optional real-account run uses a separate package.
set -eu
cd "$(dirname "$0")/../.."
source scripts/env.sh
mode=${1:-offline}
case "$mode" in
  offline|--renew|--read-only) ;;
  *) echo "Usage: $0 [--renew|--read-only]" >&2; exit 2 ;;
esac
parent=$(mktemp -d)
work="$parent/lili"
for module in HAR/harmony-ui HAR/toast-kit HAR/harmony-motion; do
  test -f "../$module/oh-package.json5" || { echo "Missing ../$module" >&2; exit 1; }
  mkdir -p "$parent/$(dirname "$module")"
  rsync -a --exclude build --exclude oh_modules --exclude .git --exclude .hvigor "../$module/" "$parent/$module/"
done
mkdir -p "$work/entry"
cp -R AppScope hvigor hvigorfile.ts oh-package.json5 "$work/"
cp build-profile.example.json5 "$work/build-profile.json5"
cp ../HAR/local-signing.cjs "$parent/HAR/"
cp -R entry/{build-profile.json5,hvigorfile.ts,oh-package.json5,src} "$work/entry/"
ln -s "$PWD/rust" "$work/rust"
if [ "$mode" != --read-only ]; then
  cp tests/account/{LinkMonitor,SystemPlayer}.ets "$work/entry/src/main/ets/player/"
  cp tests/account/Transport.ets "$work/entry/src/main/ets/data/"
else
  cp tests/account/ReadOnly.ets "$work/entry/src/main/ets/account/"
fi
cd "$work"
node - "$mode" <<'JS'
const fs = require('fs');
const online = process.argv[2] === '--read-only';
const renew = process.argv[2] === '--renew';
if (renew) {
  const transport = 'entry/src/main/ets/data/Transport.ets';
  const source = fs.readFileSync(transport, 'utf8');
  const marker = 'const expireOnRestart: boolean = false';
  if (!source.includes(marker)) throw Error('Missing renewal fixture hook');
  fs.writeFileSync(transport, source.replace(marker, 'const expireOnRestart: boolean = true'));
}
if (online) {
  const page = 'entry/src/main/ets/pages/Index.ets';
  const marker = 'this.accounts.changed = () => {';
  const source = fs.readFileSync(page, 'utf8');
  if (!source.includes(marker)) throw Error('Missing account change hook');
  fs.writeFileSync(page, "import { checkAccount } from '../account/ReadOnly';\n" +
    source.replace(marker, marker + '\n      if (this.accounts.current) { checkAccount(this.accounts.current); }'));
  const transport = 'entry/src/main/ets/data/Transport.ets';
  const api = fs.readFileSync(transport, 'utf8');
  const request = 'const client = http.createHttp();';
  if (api.split(request).length !== 2) throw Error('Check the test transport guard');
  const status = 'if (!returnStatus && response.responseCode !== 200)';
  if (!api.includes(status)) throw Error('Missing response check');
  fs.writeFileSync(transport, api.replace(request,
    "if (body !== undefined || parts !== undefined) { throw new Error('联调包禁用写入'); }\n  " + request)
    .replace(status, `if (messaging && !body) {
      const code = (response.result as string).match(/"code"\\s*:\\s*(-?[0-9]+)/);
      const key = url.includes('/single_unread?') ? 'session' : 'notice';
      console.info('Lili QA ' + key + ' http=' + response.responseCode + ' code=' + (code ? code[1] : 'none'));
    }
    ` + status));
}
for (const path of ['AppScope/app.json5', 'AppScope/resources/base/element/string.json', 'entry/src/main/module.json5']) {
  const obj = JSON.parse(fs.readFileSync(path));
  if (obj.app) obj.app.bundleName = online ? 'com.monkey0803.lili.accountqa' : renew ? 'com.monkey0803.lili.renewqa' : 'com.monkey0803.lili.accountfixture';
  if (obj.string) obj.string[0].value = online ? 'Lili 联调' : 'Lili 测试';
  if (obj.module && !online) {
    obj.module.requestPermissions = [];
    for (const ability of obj.module.abilities) delete ability.backgroundModes;
  }
  fs.writeFileSync(path, JSON.stringify(obj));
}
JS
ohpm install
hvigorw --no-incremental --mode module -p module=entry@default -p product=default assembleHap
hap="$work/entry/build/default/outputs/default/entry-default-unsigned.hap"
if [ "$mode" != --read-only ]; then
  # Check the packaged manifest, including any declarations merged from dependencies.
  node - "$hap" "$mode" <<'JS'
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const manifest = JSON.parse(execFileSync('unzip', ['-p', process.argv[2], 'module.json'], { encoding: 'utf8' }));
const suffix = process.argv[3] === '--renew' ? 'renewqa' : 'accountfixture';
assert.equal(manifest.app.bundleName, 'com.monkey0803.lili.' + suffix);
assert.deepEqual(manifest.module.requestPermissions ?? [], [], 'Offline fixture must not request permissions');
for (const ability of manifest.module.abilities) {
  assert.deepEqual(ability.backgroundModes ?? [], [], 'Offline fixture must not enable background modes');
}
JS
fi
echo "$hap"
