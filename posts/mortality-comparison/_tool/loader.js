/**
 * Give the module the table `t` (of tables.json, see tables.jl) as its table `slot` (1: A, 2: B).
 * The page and check.mjs both use this.
 */
function loadTable(ex, slot, t) {
  const rows = t.s || [];
  const nan = (v) => (v === null ? NaN : v);
  ex.load_begin(slot, t.u0, t.u.length, t.s0 || 0, rows.length);
  t.u.forEach((v, i) => ex.load_ultimate(slot, i + 1, nan(v)));
  rows.forEach((row, k) => {
    if (row === null) return; // a row the table does not have stays empty
    ex.load_row(slot, k + 1, row.length, t.t);
    row.forEach((v, j) => ex.load_rate(slot, k + 1, j + 1, nan(v)));
  });
  ex.load_end(slot);
}
