  // ---------- filled contours, for the ratio plots; contour.test.mjs runs these in Node ----------
  /**
   * The grid `z` (rows of numbers; one that is not finite is a gap) with a row and a column more on
   * every side, and each gap and each added place given the mean of its nearest places with values:
   * of those beside, above and below it, or of those at its corners if it has none of the first.
   * Contours of this grid go on through the gaps and past the edges, and the plot clips them to the
   * cells that have values: so a band ends at the side of a cell, not at a slant across it.
   */
  function filledGrid(z) {
    const H = z.length + 2, W = z[0].length + 2;
    const v = new Float64Array(H * W).fill(NaN);
    let frontier = [];
    z.forEach((row, i) => row.forEach((x, j) => {
      if (Number.isFinite(x)) { v[(i + 1) * W + j + 1] = x; frontier.push((i + 1) * W + j + 1); }
    }));
    while (frontier.length) {
      // a gap next to the frontier -> the sum and the count of its neighbours there: beside it, and at its corners
      const next = new Map();
      for (const k of frontier) {
        const y = Math.floor(k / W), x = k % W;
        for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
          const yy = y + dy, xx = x + dx;
          if (yy < 0 || yy >= H || xx < 0 || xx >= W || !Number.isNaN(v[yy * W + xx])) continue;
          const acc = next.get(yy * W + xx) ?? [0, 0, 0, 0], corner = dx !== 0 && dy !== 0 ? 2 : 0;
          acc[corner] += v[k]; acc[corner + 1]++;
          next.set(yy * W + xx, acc);
        }
      }
      for (const [k, [sum, n, cornerSum, cornerN]] of next) v[k] = n ? sum / n : cornerSum / cornerN;
      frontier = [...next.keys()];
    }
    return { v, W, H };
  }

  /**
   * The rings around the part of the grid `g` (of `filledGrid`) where the value is `t` or more, by
   * marching squares: arrays of points [x, y], x a column and y a row of `g`, with the value linear
   * between two places. A ring goes clockwise around its part (y down) and the other way around a
   * hole in it, so the rings of a `t` fill with either fill rule.
   */
  function contourRings(g, t) {
    const { v, W, H } = g;
    const at = (x, y) => (x >= 0 && x < W && y >= 0 && y < H ? v[y * W + x] : -Infinity);
    // an edge between two places has one key, from either of the two squares it is a side of
    const across = (x, y) => 2 * ((y + 1) * (W + 2) + x + 1), down = (x, y) => across(x, y) + 1;
    /** Where the value is `t` from the place p to the place q; at the one in the grid if the other is not. */
    function crossing(px, py, qx, qy) {
      const a = at(px, py), b = at(qx, qy);
      const f = a === -Infinity ? 1 : b === -Infinity ? 0 : (t - a) / (b - a);
      return [px + (qx - px) * f, py + (qy - py) * f];
    }
    const segments = new Map();   // the key of the edge a segment starts on -> { its point there, the edge it ends on }
    for (let y = -1; y < H; y++) for (let x = -1; x < W; x++) {
      // the square's corners clockwise from (x, y), and the side from each to the next
      const inside = [at(x, y) >= t, at(x + 1, y) >= t, at(x + 1, y + 1) >= t, at(x, y + 1) >= t];
      const n = inside[0] + inside[1] + inside[2] + inside[3];
      if (n === 0 || n === 4) continue;
      const corners = [[x, y], [x + 1, y], [x + 1, y + 1], [x, y + 1]];
      const keys = [across(x, y), down(x + 1, y), across(x, y + 1), down(x, y)];
      // going around: a side that leaves the part, and one that enters it. A segment goes from a
      // leaving side to the entering side its stretch of the part began at.
      const leaves = [], enters = [];
      for (let s = 0; s < 4; s++) {
        if (inside[s] && !inside[(s + 1) % 4]) leaves.push(s);
        if (!inside[s] && inside[(s + 1) % 4]) enters.push(s);
      }
      // two stretches (opposite corners inside): one part through the middle if the middle is in it
      const joined = leaves.length === 2 && (at(x, y) + at(x + 1, y) + at(x + 1, y + 1) + at(x, y + 1)) / 4 >= t;
      for (const s of leaves) {
        let e = s;
        do { e = (e + (joined ? 1 : 3)) % 4; } while (!enters.includes(e));
        const [p, q] = [corners[s], corners[(s + 1) % 4]];
        segments.set(keys[s], { point: crossing(p[0], p[1], q[0], q[1]), end: keys[e] });
      }
    }
    const rings = [];
    while (segments.size) {
      const first = segments.keys().next().value, ring = [];
      for (let k = first, s; (s = segments.get(k)); k = s.end) {
        segments.delete(k);
        ring.push(s.point);
      }
      rings.push(ring);
    }
    return rings;
  }

  /** The area in the rings of a `t`: of the part, less its holes. */
  function ringsArea(rings) {
    let area = 0;
    for (const r of rings) for (let i = 0; i < r.length; i++) {
      const [x0, y0] = r[i], [x1, y1] = r[(i + 1) % r.length];
      area += (x0 * y1 - x1 * y0) / 2;
    }
    return area;
  }

  /** The path of rings, with `px` and `py` from a column and a row of the grid to the plot. */
  function ringsPath(rings, px, py) {
    let d = "";
    for (const r of rings) {
      r.forEach(([x, y], i) => { d += `${i ? "L" : "M"}${px(x).toFixed(1)},${py(y).toFixed(1)}`; });
      d += "Z";
    }
    return d;
  }

  /** The colour at `t` (0 to 1) of a colour map given as hex stops at equal steps. */
  function mapColour(stops, t) {
    const u = Math.max(0, Math.min(1, t)) * (stops.length - 1), i = Math.min(stops.length - 2, Math.floor(u));
    const c = (h, k) => parseInt(h.slice(1 + 2 * k, 3 + 2 * k), 16);
    return `rgb(${[0, 1, 2].map((k) => Math.round(c(stops[i], k) + (c(stops[i + 1], k) - c(stops[i], k)) * (u - i))).join(",")})`;
  }
  // Makie's (and matplotlib's) maps, as WasmMakie.to_colormap gives them
  const VIRIDIS = ["#440154", "#482476", "#414487", "#34608d", "#2a788e", "#21908c", "#22a884", "#43be70", "#7ad151", "#bcde27", "#fde725"];
  const TURBO = ["#30123b", "#3b3182", "#434fba", "#466be3", "#4586f9", "#3ba0fc", "#29bbec", "#1bd2d1", "#1ce4b6", "#31f299",
                 "#56fa75", "#80fe55", "#a3fd3c", "#bff435", "#d8e436", "#edd03a", "#faba38", "#fe9f2f", "#fb8022", "#f26114",
                 "#e4460b", "#d23105", "#b91f02", "#9d1001", "#7a0403"];
