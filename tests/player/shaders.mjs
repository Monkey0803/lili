import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const source = name => readFileSync(new URL('../../entry/src/main/cpp/anime/' + name, import.meta.url), 'utf8');
const filters = source('Filters.cpp');
const raw = text => [...text.matchAll(/R"glsl\(([\s\S]*?)\)glsl"/g)].map(match => match[1]);
const [vertex, convert, prefix] = raw(filters);
const suffix = [...filters.matchAll(/constexpr auto (?:intermediate|finalPass) = "([^"]+)";/g)].map(m => m[1]);
const temp = mkdtempSync(join(tmpdir(), 'lili-glsl-'));
try {
  const vert = join(temp, 'fullscreen.vert');
  writeFileSync(vert, vertex);
  function validate(name, text) {
    const frag = join(temp, name + '.frag');
    writeFileSync(frag, text);
    execFileSync(process.env.GLSLANG_VALIDATOR || 'glslangValidator', ['-l', vert, frag], { stdio: 'inherit' });
  }
  validate('external', convert);
  for (const [name, count] of [['Restore', 4], ['Upscale', 5]]) {
    const passes = raw(source(name + '.h'));
    assert.equal(passes.length, count);
    passes.forEach((body, i) => validate(name + i, prefix + body + suffix[Number(i === count - 1)]));
  }
} finally {
  rmSync(temp, { recursive: true });
}
