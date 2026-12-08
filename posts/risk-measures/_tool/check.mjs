// node check.mjs: run riskmeasures.wasm and compare with native Julia's results (check.jl)
import fs from 'node:fs';
const dir = new URL('.', import.meta.url);
const bytes = fs.readFileSync(new URL('riskmeasures.wasm', dir));
const module = await WebAssembly.compile(bytes);
console.log('imports:', WebAssembly.Module.imports(module).map((i) => `${i.module}.${i.name}`));
console.log('exports:', WebAssembly.Module.exports(module).map((e) => e.name).join(' '));
const { exports: e } = await WebAssembly.instantiate(module, {});
const expected = JSON.parse(fs.readFileSync(new URL('expected.json', dir)));

function results(gtd, mean, vol) {
  const out = [e.simulate(gtd, mean, vol)];
  for (let i = 1; i <= 100; i++) out.push(e.liab_value(i));
  for (let i = 1; i <= 200; i++) out.push(e.density_x(i));
  for (let i = 1; i <= 200; i++) out.push(e.density_y(i));
  for (let k = 1; k <= 7; k++) for (let i = 1; i <= 9; i++) out.push(e.measure(k, i));   // 7 rows, 9 levels of α
  for (const i of [1, 37, 100]) for (const f of [e.path_rate, e.path_df, e.path_cf, e.path_av, e.path_inforce, e.path_lapse]) for (let j = 1; j <= 10; j++) out.push(f(j, i));
  for (let i = 1; i <= 62; i++) out.push(e.curve_alpha(i));
  for (let k = 1; k <= 3; k++) for (let i = 1; i <= 62; i++) out.push(e.curve(k, i));   // VaR, CTE, WangTransform
  for (const r of [-0.05, 0.0, 0.02, 0.04, 0.0401, 0.06, 0.1, 0.6]) out.push(e.lapse_curve(r, gtd));   // the rule of the lapses
  return out;
}
let failed = false;
function compare(name, got) {
  const want = expected[name];
  let worst = 0;
  got.forEach((g, i) => {
    const w = want[i];
    const d = w === null ? (Number.isNaN(g) ? 0 : Infinity) : Math.abs(g - w) / Math.max(1, Math.abs(w));
    worst = Math.max(worst, d);
  });
  const ok = got.length === want.length && worst < 1e-12;
  failed ||= !ok;
  console.log(`${name}: ${got.length} values, best estimate ${got[0]}, largest relative difference ${worst} ${ok ? 'ok' : 'FAILED'}`);
}
compare('initial', results(0.04, 0.04, 0.005));
e.seed(12345n);
compare('seeded', results(0.03, 0.05, 0.0075));
e.resample();
compare('resampled', results(0.06, 0.01, 0.01));

const t0 = performance.now();
for (let r = 0; r < 200; r++) e.simulate(0.04, 0.04 + r * 1e-5, 0.005);
console.log(`simulate: ${((performance.now() - t0) / 200).toFixed(3)} ms`);
process.exit(failed ? 1 : 0);
