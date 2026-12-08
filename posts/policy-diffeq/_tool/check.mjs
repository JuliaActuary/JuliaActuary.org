// node check.mjs: run policy.wasm and compare with native Julia's results (check.jl)
import fs from 'node:fs';
const dir = new URL('.', import.meta.url);
const module = await WebAssembly.compile(fs.readFileSync(new URL('policy.wasm', dir)));
console.log('imports:', WebAssembly.Module.imports(module).map((i) => `${i.module}.${i.name}`));
console.log('exports:', WebAssembly.Module.exports(module).map((e) => e.name).join(' '));
const { exports: e } = await WebAssembly.instantiate(module, {});
const expected = JSON.parse(fs.readFileSync(new URL('expected.json', dir)));
const EVERY = 97;

let failed = false;
for (const { prem, int, values: want } of expected) {
  const n = e.project(prem, int);
  const idx = [];
  for (let i = 1; i <= n; i += EVERY) idx.push(i);
  idx.push(n);
  const got = [n];
  for (const i of idx) for (let k = 1; k <= 3; k++) got.push(e.state(i, k));
  for (const i of idx) got.push(e.day(i));
  got.push(e.end_av(), e.end_age(), e.lapse_day());
  let worst = 0;
  got.forEach((g, i) => { worst = Math.max(worst, Math.abs(g - want[i]) / Math.max(1, Math.abs(want[i]))); });
  const ok = got.length === want.length && worst < 1e-12;
  failed ||= !ok;
  console.log(`premium ${prem}, credit rate ${int}: ${n} days, end AV ${e.end_av().toFixed(2)}, end age ${e.end_age()}, lapse day ${e.lapse_day()}, largest relative difference ${worst} ${ok ? 'ok' : 'FAILED'}`);
}

let t0 = performance.now();
for (let r = 0; r < 20; r++) e.project(8000 + r, 0.08);
console.log(`project: ${((performance.now() - t0) / 20).toFixed(2)} ms`);
t0 = performance.now();
for (let r = 0; r < 20; r++) e.project(3000 + r, 0.04);
console.log(`project, a policy that lapses: ${((performance.now() - t0) / 20).toFixed(2)} ms`);
process.exit(failed ? 1 : 0);
