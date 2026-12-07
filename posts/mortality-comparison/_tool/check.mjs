// node check.mjs: run mortality.wasm on the page's tables (tables.json.gz) and compare with the
// notebook's expressions on the package's tables in native Julia (check.jl). Node 24 or later.
import fs from 'node:fs';
import zlib from 'node:zlib';
const dir = new URL('.', import.meta.url);
const read = (name) => fs.readFileSync(new URL(name, dir));
const loadTable = new Function(read('loader.js') + '; return loadTable;')();
const module = await WebAssembly.compile(read('mortality.wasm'));
console.log('imports:', WebAssembly.Module.imports(module).map((i) => `${i.module}.${i.name}`));
const { exports: e } = await WebAssembly.instantiate(module, {});
const data = JSON.parse(zlib.gunzipSync(read('tables.json.gz')));
const cases = JSON.parse(read('expected.json'));

const same = (g, w) => (w === null ? Number.isNaN(g) : Math.abs(g - w) <= 1e-12 * Math.max(1, Math.abs(w)));
let failed = false;
for (const c of cases) {
  loadTable(e, 1, data.tables[data.names.indexOf(c.a)]);
  loadTable(e, 2, data.tables[data.names.indexOf(c.b)]);
  const nd = e.compare(c.sel_a ? 1 : 0, c.sel_b ? 1 : 0, c.issue_age);
  const got = { rates_a: [], rates_b: [], le_a: [], le_b: [], ratio: [] };
  for (let i = 1; i <= e.n_rates(1); i++) got.rates_a.push(e.rate(1, i));
  for (let i = 1; i <= e.n_rates(2); i++) got.rates_b.push(e.rate(2, i));
  for (let i = 1; i <= 81; i++) { got.le_a.push(e.life_expectancy_at(1, i)); got.le_b.push(e.life_expectancy_at(2, i)); }
  for (let i = 1; i <= 56; i++) for (let j = 1; j <= nd; j++) got.ratio.push(e.ratio(i, j));
  const bad = Object.keys(got).filter((k) => got[k].length !== c[k].length || !got[k].every((g, i) => same(g, c[k][i])));
  const ok = nd === c.durations && bad.length === 0;
  failed ||= !ok;
  const n = Object.values(got).reduce((s, v) => s + v.length, 0);
  const gaps = Object.values(got).reduce((s, v) => s + v.filter(Number.isNaN).length, 0);
  console.log(`${ok ? 'ok    ' : 'FAILED'} ${n} values (${gaps} gaps), issue age ${c.issue_age}, select ${c.sel_a}/${c.sel_b}: ${c.a}  |  ${c.b}${ok ? '' : '  differs in ' + bad}`);
}
const t0 = performance.now();
for (let r = 0; r < 50; r++) e.compare(1, 1, 40 + (r % 20));
console.log(`compare: ${((performance.now() - t0) / 50).toFixed(3)} ms`);
process.exit(failed ? 1 : 0);
