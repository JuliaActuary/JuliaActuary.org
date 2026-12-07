// node contour.test.mjs: the contours of contour.js against areas known another way.
import fs from 'node:fs';
const src = fs.readFileSync(new URL('contour.js', import.meta.url), 'utf8');
const { filledGrid, contourRings, ringsArea, mapColour, VIRIDIS } =
  new Function(src + '; return { filledGrid, contourRings, ringsArea, mapColour, VIRIDIS };')();

let failed = false;
function check(name, got, want, tolerance = 1e-9) {
  const ok = Math.abs(got - want) <= tolerance * Math.max(1, Math.abs(want));
  failed ||= !ok;
  console.log(`${ok ? 'ok    ' : 'FAILED'} ${name}: ${Number(got.toPrecision(8))}${ok ? '' : ', expected ' + want}`);
}
const grid = (rows, cols, f) => Array.from({ length: rows }, (_, i) => Array.from({ length: cols }, (_, j) => f(j, i)));
const area = (g, t) => ringsArea(contourRings(g, t));
/** The area of the grid where the value is `t` or more, by sampling each square (the value bilinear in it). */
function sampled(g, t, n = 24) {
  let inside = 0;
  for (let y = 0; y < g.H - 1; y++) for (let x = 0; x < g.W - 1; x++) {
    const a = g.v[y * g.W + x], b = g.v[y * g.W + x + 1], c = g.v[(y + 1) * g.W + x + 1], d = g.v[(y + 1) * g.W + x];
    for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) {
      const u = (j + 0.5) / n, w = (i + 0.5) / n;
      if (a * (1 - u) * (1 - w) + b * u * (1 - w) + c * u * w + d * (1 - u) * w >= t) inside++;
    }
  }
  return inside / (n * n);
}

// a plane: the part with x of 2.5 or more is a rectangle. The grid has a column more on each side
// with its neighbour's value, so x runs from -1 to 6 and the part from 2.5 to 6, over 7 rows.
{
  const g = filledGrid(grid(6, 6, (x) => x));
  check('plane: grid is 8 by 8', g.W * g.H, 64);
  check('plane: the added column has its neighbour\'s value', g.v[0], 0);
  check('plane: area of x >= 2.5, positive for a ring around its part', area(g, 2.5), 3.5 * 7);
  check('plane: all of the grid at its lowest value', area(g, 0), 7 * 7);
  check('plane: nothing above its highest', contourRings(g, 5.5).length, 0);
}
// a hole: the part at a distance of 6 or more from the middle is the grid less a disc
{
  const g = filledGrid(grid(31, 31, (x, y) => Math.hypot(x - 15, y - 15)));
  const rings = contourRings(g, 6);
  check('disc: two rings, the edge of the grid and the hole', rings.length, 2);
  check('disc: area is the grid less the disc', ringsArea(rings), 32 * 32 - Math.PI * 36, 2e-3);
}
// a row of values between rows of gaps: the rows next to it have its values, so its bands end straight
{
  const g = filledGrid(grid(5, 6, (x, y) => (y === 2 ? x * x : NaN)));
  check('row: the row above has the same values', [1, 2, 3, 4, 5, 6].every((x) => g.v[2 * g.W + x] === g.v[3 * g.W + x]) ? 1 : 0, 1);
  // 5 is between x 2 (4) and x 3 (9), at 2.2; the ring's other points are on the edge of the grid
  const xs = contourRings(g, 5).flat().filter(([, y]) => y > 0 && y < g.H - 1).map(([x]) => x - 1).filter((x) => x < 5);
  check('row: a band ends at one x, in every row', xs.length === g.H - 2 && xs.every((x) => Math.abs(x - 2.2) < 1e-12) ? 1 : 0, 1);
}
// gaps: values stay, gaps get the mean of the neighbours with values, and contours go on through them
{
  const z = grid(9, 12, (x, y) => (x >= 4 && x <= 6 && y >= 3 && y <= 5 ? NaN : x + 2 * y));
  z[0][0] = Infinity;
  const g = filledGrid(z);
  check('gaps: every place has a value', [...g.v].filter(Number.isFinite).length, g.W * g.H);
  check('gaps: a value stays', g.v[(2 + 1) * g.W + 3 + 1], 3 + 2 * 2);
  // the gap at x 4, y 3 has a value above it (8) and one at its left (9); the place past the corner x 11, y 8 has one, at its corner
  check('gaps: a gap has the mean of the values beside it', g.v[(3 + 1) * g.W + 4 + 1], (8 + 9) / 2);
  check('gaps: with none beside it, of those at its corners', g.v[g.W * g.H - 1], 11 + 2 * 8);
  check('gaps: an infinite value is a gap', Number.isFinite(g.v[g.W + 1]) ? 1 : 0, 1);
}
// a bumpy field, with opposite corners inside in some squares: against sampling, at several levels
{
  let seed = 7;
  const random = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
  const g = filledGrid(grid(20, 28, (x, y) => Math.sin(x / 2.1) * Math.cos(y / 1.7) + 0.6 * random()));
  let previous = Infinity;
  for (const t of [-0.6, -0.2, 0.1, 0.4, 0.8, 1.2]) {
    const a = area(g, t);
    // straight edges against the sampled surface: within 1% of the part and a square of the grid
    const s = sampled(g, t);
    check(`bumps: area at ${t} against sampling`, a, s, (0.01 * s + 1) / s);
    check(`bumps: less area at ${t} than below it`, a < previous ? 1 : 0, 1);
    previous = a;
  }
}
check('colour: the ends of a map', mapColour(VIRIDIS, 0) === 'rgb(68,1,84)' && mapColour(VIRIDIS, 2) === 'rgb(253,231,37)' ? 1 : 0, 1);
process.exit(failed ? 1 : 0);
