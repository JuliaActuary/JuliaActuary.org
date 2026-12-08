  // ---------- common to the compiled tools: scripts/wasm-pages/page.jl puts this in each ----------
  const NS = "http://www.w3.org/2000/svg";
  const $ = (id) => document.getElementById(id);

  function svg(name, attrs, parent) {
    const e = document.createElementNS(NS, name);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  function html(name, cls, text, parent) {
    const e = document.createElement(name);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    if (parent) parent.appendChild(e);
    return e;
  }
  /** The key of a series `{ color, width, dash }`: a short stroke, as its line. */
  function lineKey(s, parent) {
    const k = svg("svg", { class: "key", viewBox: "0 0 18 8", "aria-hidden": "true" }, parent);
    const l = svg("line", { x1: 1, x2: 17, y1: 4, y2: 4, "stroke-width": s.width || 2, "stroke-linecap": "round" }, k);
    l.style.stroke = s.color;
    if (s.dash) l.setAttribute("stroke-dasharray", "5 4");
    return k;
  }
  /** A legend: a key and a name per series. */
  function legend(el, series) {
    el.replaceChildren();
    for (const s of series) {
      const li = html("li", null, null, el);
      lineKey(s, li);
      li.appendChild(document.createTextNode(s.name));
    }
  }

  /** The compiled Julia module's exports, or null with the reason in #status. */
  function loadModule(base64) {
    try {
      const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
      return new WebAssembly.Instance(new WebAssembly.Module(bytes), {}).exports;
    } catch (err) {
      const st = $("status");
      st.hidden = false;
      st.textContent = "This browser could not load the compiled Julia module. It needs WebAssembly with garbage " +
        "collection and exception references, which recent browsers have. " + err.message;
      return null;
    }
  }
  /**
   * The page that has this one in a frame, if it is of the same site: a post of JuliaActuary.org.
   * This page is then a part of that one: it has no title or footer of its own (page.css), it is
   * light as the site is, and its frame is as tall as its content. Null for a page on its own.
   */
  const HOST = (() => {
    let host = null;
    try { host = window.frameElement ? window.parent : null; } catch { /* a frame of another site */ }
    if (!host) return null;
    document.documentElement.classList.add("embedded");
    document.documentElement.dataset.theme = "light";
    new ResizeObserver(() => { window.frameElement.style.height = document.body.offsetHeight + "px"; }).observe(document.body);
    return host;
  })();
  /**
   * The address after #, as the page's state: read it once, write it on a change. In a post's
   * frame it is the post's address, so that a link to the post has the state.
   */
  function readHash() { return new URLSearchParams((HOST ?? window).location.hash.slice(1)); }
  function writeHash(state) {
    const p = new URLSearchParams(), w = HOST ?? window;
    for (const k in state) if (state[k] !== null) p.set(k, state[k]);
    try { w.history.replaceState(null, "", w.location.pathname + w.location.search + "#" + p); } catch { /* a frame that does not let the page set its address */ }
  }

  // ---------- axes ----------
  function niceStep(span, target) {
    const raw = span / target, p = 10 ** Math.floor(Math.log10(raw)), f = raw / p;
    return [1, 2, 2.5, 5, 10].find((c) => c >= f - 1e-9) * p;
  }
  function ticks(lo, hi, step) {
    const out = [];
    for (let i = Math.ceil(lo / step - 1e-9); i * step <= hi + step * 1e-9; i++) out.push(i * step);
    return out;
  }
  function decimals(step) {
    for (let d = 0; d < 8; d++) if (Math.abs(step * 10 ** d - Math.round(step * 10 ** d)) < 1e-9) return d;
    return 8;
  }
  /** An axis from `lo` to `hi` with a tick every `step`. */
  function linearAxis(lo, hi, step) {
    const d = decimals(step);
    return { range: [lo, hi], ticks: ticks(lo, hi, step), format: (t) => t.toFixed(d) };
  }
  /** An axis from 0 to the first tick at or past `max`, with about `target` ticks. */
  function axisFromZero(max, target) {
    const step = niceStep(max, target);
    return linearAxis(0, Math.ceil(max / step - 1e-9) * step, step);
  }
  /** A logarithmic axis over the decades that hold `lo` to `hi` (both positive). */
  function logAxis(lo, hi) {
    const a = Math.floor(Math.log10(lo) + 1e-9), b = Math.max(a + 1, Math.ceil(Math.log10(hi) - 1e-9));
    const t = [];
    for (let e = a; e <= b; e++) t.push(10 ** e);
    return { range: [10 ** a, 10 ** b], ticks: t, log: true, format: (v) => String(Number(v.toPrecision(1))) };
  }

  /**
   * Grid, axes and titles of a plot in the <svg> `el`, as wide as its parent; `o.x` and `o.y` are axes
   * (above), `o.left` and `o.right` the room beside the plot, where the default is too little. Returns the scales, the group the marks go in (clipped to the plot) and one above it.
   */
  function frame(el, height, o) {
    const w = Math.max(280, el.parentNode.getBoundingClientRect().width);
    const m = { l: o.left ?? 56, r: o.right ?? 16, t: 20, b: 44 };
    el.replaceChildren();
    el.setAttribute("viewBox", `0 0 ${w} ${height}`);
    el.setAttribute("height", height);
    const scale = (a) => (a.log ? Math.log10 : (v) => v);
    const sx = scale(o.x), sy = scale(o.y);
    const x = (v) => m.l + ((sx(v) - sx(o.x.range[0])) / (sx(o.x.range[1]) - sx(o.x.range[0]))) * (w - m.l - m.r);
    const y = (v) => height - m.b - ((sy(v) - sy(o.y.range[0])) / (sy(o.y.range[1]) - sy(o.y.range[0]))) * (height - m.t - m.b);
    for (const t of o.y.ticks) {
      if (t !== o.y.range[0] && !o.noGrid) svg("line", { class: "grid", x1: m.l, x2: w - m.r, y1: y(t), y2: y(t) }, el);
      svg("text", { x: m.l - 8, y: y(t), "text-anchor": "end", "dominant-baseline": "middle" }, el).textContent = o.y.format(t);
    }
    svg("line", { class: "baseline", x1: m.l, x2: w - m.r, y1: height - m.b, y2: height - m.b }, el);
    for (const t of o.x.ticks) {
      svg("line", { class: "baseline", x1: x(t), x2: x(t), y1: height - m.b, y2: height - m.b + 4 }, el);
      svg("text", { x: x(t), y: height - m.b + 18, "text-anchor": "middle" }, el).textContent = o.x.format(t);
    }
    svg("text", { x: (m.l + w - m.r) / 2, y: height - 6, "text-anchor": "middle" }, el).textContent = o.xTitle;
    svg("text", { x: 12, y: (m.t + height - m.b) / 2, "text-anchor": "middle",
                  transform: `rotate(-90 12 ${(m.t + height - m.b) / 2})` }, el).textContent = o.yTitle;
    const id = el.id + "-clip";
    const clip = svg("clipPath", { id }, svg("defs", {}, el));
    svg("rect", { x: m.l, y: m.t - 4, width: w - m.l - m.r, height: height - m.t - m.b + 4 }, clip);
    return { x, y, w, h: height, m, marks: svg("g", { "clip-path": `url(#${id})` }, el), top: svg("g", {}, el) };
  }

  /** A line through the points `[x, y]` in pixels, broken where a y is not a number. */
  function linePath(points) {
    let d = "", pen = false;
    for (const [px, py] of points) {
      if (!Number.isFinite(py)) { pen = false; continue; }
      d += `${pen ? "L" : "M"}${px.toFixed(2)},${py.toFixed(2)}`;
      pen = true;
    }
    return d;
  }

  /** Put the tooltip `tip` beside the point (px, py) of the plot `f`, on the side with room. */
  function placeTip(tip, f, px, py) {
    tip.hidden = false;
    const tw = tip.offsetWidth, th = tip.offsetHeight;
    const left = px + 12 + tw > f.w ? px - 12 - tw : px + 12;
    tip.style.transform = `translate(${Math.max(0, left)}px, ${Math.max(0, Math.min(f.h - th, py - th / 2))}px)`;
  }
  /**
   * The hover layer of a plot over x: the pointer's x picks the nearest of `xs` (in pixels), as do the
   * arrow keys when the plot has the focus; `show(i, layer, tip)` draws the marks of the readout, fills
   * the tooltip, and returns the y to put it at.
   */
  function hover(el, tip, f, xs, show, start) {
    const layer = f.top;
    let current = Math.max(0, Math.min(xs.length - 1, start));
    function at(i) {
      if (!xs.length) return;
      current = i;
      layer.replaceChildren();
      svg("line", { class: "crosshair", x1: xs[i], x2: xs[i], y1: f.m.t, y2: f.h - f.m.b }, layer);
      tip.replaceChildren();
      placeTip(tip, f, xs[i], show(i, layer, tip));
    }
    function clear() { layer.replaceChildren(); tip.hidden = true; }
    const nearest = (px) => xs.reduce((best, v, i) => (Math.abs(v - px) < Math.abs(xs[best] - px) ? i : best), 0);
    el.onpointermove = (e) => at(nearest(e.clientX - el.getBoundingClientRect().left));
    el.onpointerleave = clear;
    el.onfocus = () => { if (el.matches(":focus-visible")) at(current); };
    el.onblur = clear;
    el.onkeydown = (e) => {
      const step = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
      if (!step) return;
      e.preventDefault();
      at(Math.max(0, Math.min(xs.length - 1, current + step * (e.shiftKey ? 10 : 1))));
    };
    clear();
  }
  /** A row of a tooltip: the series' key, the value, the name. */
  function tipRow(tip, series, value, name) {
    const row = html("div", "tip-row", null, tip);
    if (series) lineKey(series, row); else html("i", null, null, row);
    html("b", null, value, row);
    html("span", null, name, row);
  }

  /** How long a call of `run` takes here, in ms: the mean of up to 200 calls in 100 ms. */
  function timeOf(run) {
    const t0 = performance.now();
    let n = 0;
    do { run(); n++; } while (n < 200 && performance.now() - t0 < 100);
    return (performance.now() - t0) / n;
  }
