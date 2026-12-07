// node check.mjs: run esg.wasm and compare with native Julia's results (check.jl). Node 24 or later.
import fs from 'node:fs';
const dir = new URL('.', import.meta.url);
const read = (name) => fs.readFileSync(new URL(name, dir));
const module = await WebAssembly.compile(read('esg.wasm'));
console.log('imports:', WebAssembly.Module.imports(module).map((i) => `${i.module}.${i.name}`));
const { exports: e } = await WebAssembly.instantiate(module, {});
const cases = JSON.parse(read('expected.json'));
const MONTHS = 360, BINS = 80, KEPT = 20;

let failed = false;
for (const c of cases) {
  const t0 = performance.now();
  const n = e.simulate(c.n, c.tau, c.vol, BigInt(c.seed));
  const ms = performance.now() - t0;
  // in the order of Julia's arrays: the first index runs fastest
  const got = { long: [], stats: [], counts: [], mean: [], bands: [] };
  for (let i = 1; i <= Math.min(n, KEPT); i++) for (let m = 1; m <= MONTHS; m++) got.long.push(e.long_rate(i, m));
  for (let i = 1; i <= n; i++) for (let k = 1; k <= 3; k++) got.stats.push(e.statistic(k, i));
  for (let k = 1; k <= 3; k++) for (let b = 1; b <= BINS; b++) got.counts.push(e.bin_count(k, b));
  for (let m = 1; m <= MONTHS; m++) got.mean.push(e.mean_rate(m));
  for (let j = 1; j <= 5; j++) for (let m = 1; m <= MONTHS; m++) got.bands.push(e.band(j, m));
  let worst = 0;
  const bad = Object.keys(got).filter((k) => {
    if (got[k].length !== c[k].length) return true;
    got[k].forEach((g, i) => { worst = Math.max(worst, Math.abs(g - c[k][i]) / Math.max(1e-3, Math.abs(c[k][i]))); });
    return !got[k].every((g, i) => Math.abs(g - c[k][i]) <= 1e-12 * Math.max(1e-3, Math.abs(c[k][i])));
  });
  const ok = n === c.n && bad.length === 0;
  failed ||= !ok;
  const count = Object.values(got).reduce((s, v) => s + v.length, 0);
  console.log(`${ok ? 'ok    ' : 'FAILED'} ${c.n} scenarios, τ₁ ${c.tau}, vol ${c.vol}, seed ${c.seed}: ${count} values, largest relative difference ${worst.toExponential(1)}, ${ms.toFixed(1)} ms${ok ? '' : '  differs in ' + bad}`);
}
process.exit(failed ? 1 : 0);
