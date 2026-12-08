// node check.mjs: run cashflow.wasm and compare with native Julia's results (check.jl)
import fs from 'node:fs';
const dir = new URL('.', import.meta.url);
const bytes = fs.readFileSync(new URL('cashflow.wasm', dir));
const module = await WebAssembly.compile(bytes);
console.log('imports:', WebAssembly.Module.imports(module).map((i) => `${i.module}.${i.name}`));
console.log('exports:', WebAssembly.Module.exports(module).map((e) => e.name).join(' '));
const { exports: e } = await WebAssembly.instantiate(module, {});
const expected = JSON.parse(fs.readFileSync(new URL('expected.json', dir)));

let failed = false;
function compare(name, got, want) {
  let worst = 0;
  got.forEach((g, i) => {
    const w = want[i];
    const d = w === null ? (Number.isFinite(g) ? Infinity : 0) : Math.abs(g - w) / Math.max(1, Math.abs(w));
    worst = Math.max(worst, Number.isNaN(d) ? Infinity : d);
  });
  const ok = got.length === want.length && worst < 1e-12;
  failed ||= !ok;
  console.log(`${name}: ${got.length} values, largest relative difference ${worst} ${ok ? 'ok' : 'FAILED'}`);
}

for (const b of expected.bonds) {
  const n = e.bond(...b.args);
  const out = [n];
  for (let i = 1; i <= n; i++) out.push(e.bond_time(i));
  for (let i = 1; i <= n; i++) out.push(e.bond_cf(i));
  for (let c = 1; c <= 2; c++) for (let k = 1; k <= 5; k++) out.push(e.metric(k, c));
  for (const y of expected.yields) out.push(e.price(y));
  for (const mv of b.mvs) out.push(e.market_yield(mv));
  for (const order of [1, 2]) for (const mv of b.mvs) out.push(e.yield_estimate(order, mv));
  compare(`bond ${b.args.join(', ')}`, out, b.values);
}
for (const p of expected.projects) {
  const years = e.projects(p.cost);
  const out = [];
  for (let k = 1; k <= 2; k++) for (let i = 1; i <= years; i++) out.push(e.cumulative(k, i));
  for (let k = 1; k <= 2; k++) out.push(e.project_pv(k, p.cost));
  for (let k = 1; k <= 2; k++) out.push(e.project_breakeven(k, p.cost));
  compare(`projects at ${p.cost}`, out, p.values);
}
{
  const out = [e.project_length(1), e.project_length(2)];
  for (let k = 1; k <= 2; k++) for (let i = 1; i <= e.project_length(k); i++) out.push(e.project_cf(k, i));
  for (let k = 1; k <= 2; k++) out.push(e.project_irr(k));
  out.push(e.n_quotes());
  for (let i = 1; i <= e.n_quotes(); i++) out.push(e.quote_rate(i));
  for (const t of expected.curve_times) out.push(e.curve_zero(t));
  for (let k = 1; k <= 2; k++) out.push(e.project_curve_pv(k));
  for (let k = 1; k <= 2; k++) out.push(e.project_curve_duration(k));
  compare('projects and curve', out, expected.fixed);
}

const t0 = performance.now();
for (let r = 0; r < 200; r++) { e.bond(20, 0.12 + r * 1e-5, 0.05); e.market_yield(90); }
console.log(`bond and market yield: ${((performance.now() - t0) / 200).toFixed(3)} ms`);
process.exit(failed ? 1 : 0);
