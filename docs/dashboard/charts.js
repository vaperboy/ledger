"use strict";
window.LedgerCharts = (function () {
  const NS = "http://www.w3.org/2000/svg";

  function el(tag, attrs, ...children) {
    const node = document.createElement(tag);
    apply(node, attrs, children);
    return node;
  }
  function svg(tag, attrs, ...children) {
    const node = document.createElementNS(NS, tag);
    apply(node, attrs, children);
    return node;
  }
  function apply(node, attrs, children) {
    for (const [k, v] of Object.entries(attrs || {})) node.setAttribute(k, v);
    for (const child of children.flat()) {
      if (child !== null && child !== undefined && child !== false) node.append(child);
    }
  }

  const whole = new Intl.NumberFormat("en-US", { maximumFractionDigits: 1 });
  const short = new Intl.NumberFormat("en-US", { notation: "compact", maximumFractionDigits: 1 });
  const format = (v) => v === null || v === undefined ? "\u2013" : Math.abs(v) >= 100000 ? short.format(v) : whole.format(v);
  const dayLabel = (iso) => new Date(iso + "T00:00:00Z").toLocaleDateString("en-GB", { day: "numeric", month: "short", timeZone: "UTC" });

  const tip = () => document.getElementById("tip");
  function showTip(text, x, y) {
    const t = tip();
    t.textContent = text;
    t.hidden = false;
    const box = t.getBoundingClientRect();
    t.style.left = Math.max(8, Math.min(x + 12, window.innerWidth - box.width - 8)) + "px";
    t.style.top = Math.max(8, Math.min(y + 12, window.innerHeight - box.height - 8)) + "px";
  }
  function hideTip() {
    tip().hidden = true;
  }

  function table(headers, rows) {
    return el("div", { class: "scroll" }, el("table", {},
      el("thead", {}, el("tr", {}, headers.map((h) => el("th", { scope: "col" }, h)))),
      el("tbody", {}, rows.map((r) => el("tr", {}, r.map((c) => el("td", {}, c)))))));
  }

  function empty(text) {
    return el("div", { class: "empty" }, text || "No data in this range yet.");
  }

  function niceTop(max) {
    if (!(max > 0)) return 1;
    const p = Math.pow(10, Math.floor(Math.log10(max)));
    return [1, 2, 4, 5, 10].map((m) => m * p).find((v) => v >= max);
  }

  const watched = new Set();
  const observer = new ResizeObserver((entries) => {
    for (const e of entries) {
      const width = Math.floor(e.contentRect.width);
      if (width > 0 && width !== e.target.drawnWidth) {
        e.target.drawnWidth = width;
        e.target.draw(width);
      }
    }
  });
  function reset() {
    for (const node of watched) observer.unobserve(node);
    watched.clear();
    hideTip();
  }

  function timeChart({ name, days, series, band, unit = "", note, columns }) {
    const values = series.flatMap((s) => s.values).filter((v) => v !== null);
    if (!values.length) return empty();
    const extra = band ? band.low.concat(band.high).filter((v) => v !== null) : [];
    const high = Math.max(0, ...values, ...extra);
    const low = Math.min(0, ...values, ...extra);
    const top = niceTop(high);
    const bottom = low < 0 ? -niceTop(-low) : 0;
    const holder = el("div", {});

    holder.draw = (width) => {
      const height = 180;
      const left = 46, right = 8, upper = 8, lower = 22;
      const plot = width - left - right;
      const inset = columns ? plot / days.length / 2 : 0;
      const span = plot - 2 * inset;
      const x = (i) => left + inset + (days.length === 1 ? span / 2 : (span * i) / (days.length - 1));
      const y = (v) => upper + ((height - upper - lower) * (top - v)) / (top - bottom);
      const root = svg("svg", { width, height, viewBox: `0 0 ${width} ${height}`, role: "img", "aria-label": name, tabindex: "0" });
      for (const v of [top, (top + bottom) / 2, bottom]) {
        root.append(svg("line", { class: "grid", x1: left, x2: width - right, y1: y(v), y2: y(v) }),
          svg("text", { x: left - 6, y: y(v) + 4, "text-anchor": "end" }, short.format(v)));
      }
      root.append(svg("text", { x: left, y: height - 6 }, dayLabel(days[0])),
        svg("text", { x: width - right, y: height - 6, "text-anchor": "end" }, dayLabel(days[days.length - 1])));
      if (band) {
        runs(days.map((_, i) => band.low[i] !== null && band.high[i] !== null)).forEach((run) => {
          const up = run.map((i) => `${x(i)},${y(band.high[i])}`);
          const down = run.slice().reverse().map((i) => `${x(i)},${y(band.low[i])}`);
          root.append(svg("polygon", { class: "band", points: up.concat(down).join(" ") }));
        });
      }
      const thick = Math.max(2, Math.min(24, plot / days.length - 2));
      series.forEach((s, n) => {
        if (columns) {
          s.values.forEach((v, i) => {
            if (v > 0) root.append(svg("path", { class: "f" + (n + 1), d: column(x(i) - thick / 2, y(v), thick, y(0) - y(v)) }));
          });
          return;
        }
        runs(s.values.map((v) => v !== null)).forEach((run) => {
          if (run.length > 1) {
            root.append(svg("polyline", { class: "line s" + (n + 1), points: run.map((i) => `${x(i)},${y(s.values[i])}`).join(" ") }));
          } else {
            root.append(svg("circle", { class: "dot f" + (n + 1), cx: x(run[0]), cy: y(s.values[run[0]]), r: 4 }));
          }
        });
      });
      const cross = svg("line", { class: "cross", y1: upper, y2: height - lower, x1: 0, x2: 0, visibility: "hidden" });
      root.append(cross);
      let at = days.length - 1;
      const point = (i, cx, cy) => {
        at = i;
        cross.setAttribute("x1", x(i));
        cross.setAttribute("x2", x(i));
        cross.setAttribute("visibility", "visible");
        const lines = series.map((s) => `${s.name}: ${format(s.values[i])}${s.values[i] === null ? "" : unit}`);
        if (band) lines.push(`${band.name}: ${format(band.low[i])} to ${format(band.high[i])}`);
        showTip([dayLabel(days[i])].concat(lines).join("\n"), cx, cy);
      };
      const leave = () => {
        cross.setAttribute("visibility", "hidden");
        hideTip();
      };
      root.addEventListener("pointermove", (e) => {
        const box = root.getBoundingClientRect();
        const share = (e.clientX - box.left - left - inset) / (span || 1);
        point(Math.max(0, Math.min(days.length - 1, Math.round(share * (days.length - 1)))), e.clientX, e.clientY);
      });
      root.addEventListener("pointerdown", (e) => root.dispatchEvent(new PointerEvent("pointermove", e)));
      root.addEventListener("pointerleave", leave);
      root.addEventListener("blur", leave);
      root.addEventListener("keydown", (e) => {
        if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
        e.preventDefault();
        const i = Math.max(0, Math.min(days.length - 1, at + (e.key === "ArrowLeft" ? -1 : 1)));
        const box = root.getBoundingClientRect();
        point(i, box.left + x(i), box.top);
      });
      holder.replaceChildren(root);
    };
    watched.add(holder);
    observer.observe(holder);

    const legend = series.length > 1 && el("div", { class: "legend" }, series.map((s, n) =>
      el("span", {}, svg("svg", { width: 12, height: 12, "aria-hidden": "true" }, svg("rect", { class: "f" + (n + 1), width: 12, height: 12, rx: 3 })), s.name)));
    const headers = ["Day"].concat(series.map((s) => s.name), band ? ["Low", "High"] : []);
    const rows = days.map((d, i) => [dayLabel(d)].concat(series.map((s) => format(s.values[i])), band ? [format(band.low[i]), format(band.high[i])] : []))
      .filter((r) => r.slice(1).some((c) => c !== "\u2013")).reverse();
    return el("div", {}, legend, holder, note && el("p", { class: "note" }, note),
      el("details", {}, el("summary", {}, "Table"), table(headers, rows)));
  }

  function column(x, y, width, height) {
    const r = Math.min(4, width / 2, height);
    return `M${x},${y + height}v${r - height}q0,${-r} ${r},${-r}h${width - 2 * r}q${r},0 ${r},${r}v${height - r}z`;
  }

  function runs(present) {
    const out = [];
    let run = [];
    present.forEach((ok, i) => {
      if (ok) run.push(i);
      else if (run.length) {
        out.push(run);
        run = [];
      }
    });
    if (run.length) out.push(run);
    return out;
  }

  function barList(items) {
    if (!items.length) return empty();
    const top = Math.max(...items.map((i) => i.value), 1);
    return el("div", { class: "bars" }, items.map((i) => {
      const share = (100 * Math.max(0, i.value)) / top;
      return el("div", {},
        el("div", { class: "bar-head" }, el("span", {}, i.label), el("span", {}, i.text || format(i.value))),
        svg("svg", { width: "100%", height: 8, "aria-hidden": "true" },
          share > 0 && svg("rect", { class: "f1", width: share + "%", height: 8, rx: 4 })));
    }));
  }

  return { el, format, dayLabel, table, empty, timeChart, barList, reset };
})();
