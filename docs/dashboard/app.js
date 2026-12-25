"use strict";
(function () {
  const api = window.LedgerAPI;
  const charts = window.LedgerCharts;
  const { el, format, table, empty, timeChart, barList } = charts;
  const app = document.getElementById("app");
  const RANGES = [7, 30, 90];
  const STEPS = [
    ["funnel_start", "Opened the game"],
    ["funnel_face", "Chose a face"],
    ["funnel_name", "Entered a name"],
    ["funnel_country", "Chose a country"],
    ["tutorial_chooseTrade", "Tutorial: choose a trade"],
    ["tutorial_setUpCompany", "Tutorial: set up the company"],
    ["tutorial_signCompany", "Tutorial: sign the company"],
    ["funnel_company", "Founded a company"],
    ["tutorial_setPrice", "Tutorial: set a price"],
    ["tutorial_hire", "Tutorial: hire"],
    ["tutorial_equipment", "Tutorial: equipment"],
    ["tutorial_suppliers", "Tutorial: suppliers"],
    ["tutorial_nextDay", "Tutorial: press Next day"],
    ["tutorial_readResult", "Tutorial: read the result"],
    ["tutorial_done", "Finished the tutorial"],
    ["funnel_next_day", "Pressed Next day"],
    ["funnel_first_sale", "Made a first sale"]
  ];
  let range = 30;
  let turn = 0;

  const today = () => new Date().toISOString().slice(0, 10);
  const list = (v) => (Array.isArray(v) ? v : []);

  function daysFrom(from) {
    const out = [];
    const end = today();
    let d = new Date(from + "T00:00:00Z");
    while (out.length < 366) {
      const iso = d.toISOString().slice(0, 10);
      if (iso > end) break;
      out.push(iso);
      d = new Date(d.getTime() + 86400000);
    }
    return out.length ? out : [end];
  }

  function lookup(rows) {
    const map = new Map();
    for (const r of list(rows)) map.set(r.day + "|" + r.metric + "|" + (r.key || ""), Number(r.value));
    return (day, metric, key) => {
      const v = map.get(day + "|" + metric + "|" + (key || ""));
      return v === undefined ? null : v;
    };
  }

  function byKey(rows, metric) {
    const sums = new Map();
    for (const r of list(rows)) {
      if (r.metric === metric) sums.set(r.key, (sums.get(r.key) || 0) + Number(r.value));
    }
    return [...sums].map(([key, value]) => ({ key, value })).sort((a, b) => b.value - a.value || a.key.localeCompare(b.key));
  }

  const total = (rows, metric) => list(rows).filter((r) => r.metric === metric).reduce((n, r) => n + Number(r.value), 0);
  const percent = (a, b) => (b > 0 ? Math.round((100 * a) / b) + "%" : "\u2013");

  const tile = (label, value, note, hero) => el("div", { class: hero ? "tile hero" : "tile" },
    el("div", { class: "label" }, label), el("div", { class: "value" }, value), note && el("div", { class: "note" }, note));
  const card = (title, content, wide) => el("div", { class: wide ? "card wide" : "card" }, el("h3", {}, title), content);
  const tiles = (...t) => el("div", { class: "tiles" }, t);
  const cards = (...c) => el("div", { class: "cards" }, c);

  function gate(message, providers, extra) {
    charts.reset();
    const names = { apple: "Sign in with Apple", google: "Sign in with Google" };
    app.replaceChildren(el("div", { class: "gate" },
      el("h1", {}, "Magnate dashboard"),
      el("p", {}, message),
      providers.map((p) => {
        const button = el("button", { class: "primary", type: "button", "data-provider": p }, names[p] || p);
        button.addEventListener("click", () => api.signIn(p));
        return button;
      }),
      extra));
  }

  async function signedOut(message) {
    turn += 1;
    gate(message || "Sign in with the administrator account.", await api.providers());
  }

  async function refused() {
    turn += 1;
    await api.signOut();
    gate("This account is not an administrator. There is nothing to show.", await api.providers());
  }

  function retryGate(message) {
    const retry = el("button", { type: "button" }, "Try again");
    retry.addEventListener("click", open);
    const out = el("button", { type: "button" }, "Sign out");
    out.addEventListener("click", async () => {
      await api.signOut();
      signedOut();
    });
    gate(message, [], el("div", { class: "controls" }, retry, out));
  }

  const describe = (e) => (e.kind === "offline" ? "Could not reach the server. Check the connection." : e.message || "Something went wrong.");

  function todaySection(results) {
    const { overview, store, errors, reports } = results;
    const day = today();
    const at = lookup(overview.data && overview.data.rows);
    const rolled = at(day, "dau") !== null;
    const sum = (result, pick) => (result.data ? format(pick(result.data)) : "\u2013");
    return [
      tiles(
        tile("Open reports", reports.data ? format(Number(reports.data.open)) : "\u2013", reports.data && Number(reports.data.overdue) ? format(Number(reports.data.overdue)) + " older than 24 hours" : null),
        tile("Players active today", format(at(day, "dau")), null, true),
        tile("New players today", format(at(day, "new_players"))),
        tile("Sessions today", format(at(day, "sessions"))),
        tile("Median session today", at(day, "session_seconds_p50") === null ? "\u2013" : duration(at(day, "session_seconds_p50"))),
        tile("Players, last 180 days", overview.data ? format(Number(overview.data.players)) : "\u2013"),
        tile("Purchases today", rolled ? sum(store, (d) => list(d.rows).filter((r) => r.day === day && r.metric === "purchase_done").reduce((n, r) => n + Number(r.value), 0)) : "\u2013"),
        tile("Crash reports today", sum(errors, (d) => list(d.crashes).filter((r) => r.day === day).reduce((n, r) => n + Number(r.value), 0)))),
      el("p", { class: "note" }, rolled
        ? "Days are UTC. Totals are rolled up every 6 hours, so today is partial."
        : "Today (UTC) has not been rolled up yet. The server does this every 6 hours.")
    ];
  }

  const duration = (s) => (s >= 60 ? Math.floor(s / 60) + "m " + Math.floor(s % 60) + "s" : Math.round(s) + "s");

  function playersSection(data) {
    const days = daysFrom(data.from);
    const at = lookup(data.rows);
    const line = (metric) => days.map((d) => at(d, metric));
    return cards(
      card("Players per day", timeChart({ name: "Players per day", days, series: [{ name: "Active", values: line("dau") }, { name: "New", values: line("new_players") }] })),
      card("Sessions per day", timeChart({ name: "Sessions per day", days, series: [{ name: "Sessions", values: line("sessions") }] })),
      card("Session length, seconds", timeChart({ name: "Session length in seconds", days, unit: " s", series: [{ name: "Median", values: line("session_seconds_p50") }, { name: "Average", values: line("session_seconds_avg") }] }), true));
  }

  function funnelSection(data) {
    const reached = new Map(list(data.steps).map((s) => [s.step, Number(s.players)]));
    const stopped = new Map(list(data.quitPoints).map((s) => [s.step, Number(s.players)]));
    const known = new Map(STEPS);
    const order = STEPS.map((s) => s[0]).concat([...reached.keys()].filter((k) => !known.has(k)));
    const started = reached.get("funnel_start") || 0;
    const stoppedTotal = [...stopped.values()].reduce((a, b) => a + b, 0);
    const rows = (map, base) => (map.size ? order.map((k) => ({
      label: known.get(k) || k,
      value: map.get(k) || 0,
      text: format(map.get(k) || 0) + " \u00b7 " + percent(map.get(k) || 0, base)
    })) : []);
    return cards(
      card("Players who reached each step", [barList(rows(reached, started)), el("p", { class: "note" }, "Players who joined in this range. Share of those who opened the game.")]),
      card("Where players stopped", [barList(rows(stopped, stoppedTotal)), el("p", { class: "note" }, "Each player's latest step. Includes players who are still playing and those who finished.")]));
  }

  function retentionSection(data) {
    const cohorts = list(data.cohorts);
    const now = today();
    const after = (day, n) => new Date(Date.parse(day + "T00:00:00Z") + n * 86400000).toISOString().slice(0, 10);
    const ready = (c, n) => c["d" + n] !== null && c["d" + n] !== undefined && after(c.day, n) < now;
    const overall = (n) => {
      const done = cohorts.filter((c) => ready(c, n));
      const size = done.reduce((a, c) => a + Number(c.size), 0);
      const back = done.reduce((a, c) => a + Number(c["d" + n]), 0);
      return tile("Day " + n + " retention", percent(back, size), size ? format(back) + " of " + format(size) + " players" : "No group in this range is old enough yet");
    };
    const days = daysFrom(data.from);
    const found = new Map(cohorts.map((c) => [c.day, c]));
    const series = [1, 7, 30].map((n) => ({
      name: "Day " + n,
      values: days.map((d) => {
        const c = found.get(d);
        return c && ready(c, n) ? Math.round((100 * Number(c["d" + n])) / Number(c.size)) : null;
      })
    }));
    const cell = (c, n) => (ready(c, n) ? percent(Number(c["d" + n]), Number(c.size)) : "\u2013");
    return [
      tiles(overall(1), overall(7), overall(30)),
      cards(card("Return rate by first day, percent", cohorts.length
        ? [timeChart({ name: "Return rate by first day", days, unit: "%", series }),
          el("details", {}, el("summary", {}, "Groups"), table(["First day", "Players", "Day 1", "Day 7", "Day 30"],
            cohorts.slice().reverse().map((c) => [charts.dayLabel(c.day), format(Number(c.size)), cell(c, 1), cell(c, 7), cell(c, 30)])))]
        : empty(), true))
    ];
  }

  function economySection(data) {
    const days = daysFrom(data.from);
    const at = lookup(data.rows);
    const answered = total(data.rows, "decisions_answered");
    const skipped = total(data.rows, "decisions_expired");
    const spread = (title, field) => card(title, timeChart({
      name: title,
      days,
      series: [{ name: "Median", values: days.map((d) => at(d, field + "_p50")) }],
      band: { name: "Middle half", low: days.map((d) => at(d, field + "_p25")), high: days.map((d) => at(d, field + "_p75")) },
      note: "Line: median. Shade: middle half of players."
    }));
    return [
      tiles(
        tile("Weekly snapshots", format(total(data.rows, "week_snapshots"))),
        tile("Bankruptcies", format(total(data.rows, "bankruptcies"))),
        tile("Events answered", format(answered), percent(answered, answered + skipped) + " of events"),
        tile("Events skipped", format(skipped), percent(skipped, answered + skipped) + " of events")),
      cards(
        spread("Weekly profit", "profit"),
        spread("Cash", "cash"),
        spread("Net worth", "net_worth"),
        spread("Player level", "level"),
        spread("Companies per player", "companies"),
        card("Trades", [barList(byKey(data.rows, "trade").map((t) => ({ label: t.key, value: t.value }))),
          el("p", { class: "note" }, "Players running each trade, added up over the days in the range.")])),
      el("p", { class: "note" }, "Money is in the game's base unit, not in each player's currency.")
    ];
  }

  function storeSection(data) {
    const days = daysFrom(data.from);
    const at = lookup(data.rows);
    const products = new Map();
    ["purchase_start", "purchase_done", "purchase_fail"].forEach((metric, i) => {
      for (const r of byKey(data.rows, metric)) {
        const row = products.get(r.key) || [0, 0, 0];
        row[i] = r.value;
        products.set(r.key, row);
      }
    });
    const bars = (metric) => barList(byKey(data.rows, metric).map((r) => ({ label: r.key || "unknown", value: r.value })));
    return [
      tiles(
        tile("Store visitor-days", format(total(data.rows, "store_visitors"))),
        tile("Buyer-days", format(total(data.rows, "buyers"))),
        tile("Purchases", format(total(data.rows, "purchase_done")), format(total(data.rows, "purchase_fail")) + " failed"),
        tile("Gold spent", format(total(data.rows, "gold_spent")))),
      cards(
        card("Visitors and buyers per day", timeChart({ name: "Store visitors and buyers per day", days, series: [{ name: "Visitors", values: days.map((d) => at(d, "store_visitors")) }, { name: "Buyers", values: days.map((d) => at(d, "buyers")) }] })),
        card("Gold spent per day", timeChart({ name: "Gold spent per day", days, series: [{ name: "Gold", values: days.map((d) => at(d, "gold_spent")) }] })),
        card("Products", products.size ? table(["Product", "Started", "Bought", "Failed"],
          [...products].sort((a, b) => b[1][1] - a[1][1]).map(([k, v]) => [(k || "unknown").replace(/^com\.ledger\./, ""), ...v.map(format)])) : empty(), true),
        card("Store views by screen", bars("store_view")),
        card("Gold purchases by kind", bars("gold_spend")))
    ];
  }

  function healthSection(data, crashList) {
    const days = daysFrom(data.from);
    const at = lookup(data.rows);
    const crashDays = new Map();
    for (const c of list(data.crashes)) crashDays.set(c.day, (crashDays.get(c.day) || 0) + Number(c.value));
    const screens = byKey(data.rows, "slow_screen").map((s) => {
      let weighted = 0;
      let worst = 0;
      for (const d of days) {
        weighted += (at(d, "slow_screen", s.key) || 0) * (at(d, "slow_screen_ms_p50", s.key) || 0);
        worst = Math.max(worst, at(d, "slow_screen_ms_p95", s.key) || 0);
      }
      return [s.key || "unknown", format(s.value), format(Math.round(weighted / s.value)), format(worst)];
    });
    const timing = (title, field) => card(title, timeChart({
      name: title,
      days,
      unit: " ms",
      series: [{ name: "Median", values: days.map((d) => at(d, field + "_p50")) }, { name: "95th percentile", values: days.map((d) => at(d, field + "_p95")) }]
    }));
    let builds;
    if (crashList.error) builds = failure(crashList.error);
    else {
      const found = list(crashList.data).slice().sort((a, b) => b.build - a.build).flatMap((b) => list(b.signatures).map((s) =>
        el("li", {}, el("div", { class: "signature" }, String(s.signature)),
          el("div", { class: "note" }, ["Build " + b.build, String(s.kind), format(Number(s.count)) + (Number(s.count) === 1 ? " report" : " reports"), String(s.device), String(s.os)].join(" \u00b7 ")))));
      builds = found.length ? el("ul", { class: "crashes" }, found) : empty("No crash reports.");
    }
    return cards(
      card("Crash reports per day", list(data.crashes).length
        ? timeChart({ name: "Crash reports per day", days, columns: true, series: [{ name: "Reports", values: days.map((d) => crashDays.get(d) || 0) }] })
        : empty("No crash reports in this range.")),
      card("Failed server calls", barList(byKey(data.rows, "server_error").map((r) => ({ label: r.key.replace(":", " \u00b7 "), value: r.value })))),
      card("Top crashes in recent builds", [builds, el("p", { class: "note" }, "All dates; not limited by the range above.")], true),
      card("Slow screens", screens.length ? table(["Screen", "Times", "Typical ms", "Worst day p95 ms"], screens) : empty("No slow screens in this range."), true),
      timing("Next day, total time", "total_ms"),
      timing("Next day, compute time", "compute_ms"));
  }

  const FEATURES = [
    ["Homes", [["players_with_homes", "Players with a home"], ["homes_owned", "Homes owned"], ["players_letting", "Players letting a home"],
      ["home_sharers", "Players showing homes"], ["home_listed", "Homes listed for sale"], ["home_sold", "Homes sold"], ["home_likes", "Room likes"], ["home_notes", "Guest book notes"]]],
    ["Company sales", [["company_listed", "Companies listed"], ["company_bids", "Bids"], ["company_sold", "Sales"], ["private_offers", "Private offers"], ["private_offers_done", "Private offers accepted"]]],
    ["Map", [["players_with_places", "Players with a place"], ["places_owned", "Buildings owned"], ["city_taken", "Town places taken first"], ["places_held", "Town places held"]]],
    ["Marketing", [["players_with_agency", "Players with an agency"], ["agency_campaigns", "Agency campaigns"]]],
    ["Season and missions", [["pass_owners", "Battle Pass owners, new"], ["pass_players", "Players claiming pass rewards"], ["pass_claims", "Pass rewards claimed"],
      ["mission_players", "Players claiming missions"], ["mission_claims", "Mission rewards claimed"]]],
    ["Store", [["store_set", "Purchases by set"], ["store_set_gold", "Gold by set"], ["store_money", "Paid purchases"]]],
    ["Notifications", [["push_sent", "Sent by the server"], ["push_local", "Shown by the phone"], ["push_open", "Opened"]]]
  ];

  function featuresSection(data) {
    const all = list(data.rows);
    const weeks = [...new Set(all.map((r) => r.week))].sort().slice(-4);
    const at = lookup(all.map((r) => ({ day: r.week, metric: r.metric, key: r.key, value: r.value })));
    return cards(...FEATURES.map(([title, metrics]) => {
      const lines = [];
      for (const [metric, name] of metrics) {
        const keys = [...new Set(all.filter((r) => r.metric === metric && weeks.includes(r.week)).map((r) => r.key || ""))].sort();
        for (const key of keys) {
          lines.push([key ? name + ": " + key : name, ...weeks.map((w) => format(at(w, metric, key) || 0))]);
        }
      }
      return card(title, lines.length ? table(["Week from", ...weeks.map((w) => w.slice(5))], lines) : empty("Nothing counted yet."), true);
    }));
  }

  function failure(error) {
    const retry = el("button", { type: "button" }, "Try again");
    retry.addEventListener("click", load);
    return el("div", { class: "error", role: "alert" }, el("p", {}, el("strong", {}, "Could not load. "), describe(error)), retry);
  }

  const SECTIONS = [
    ["today", "Today at a glance"],
    ["players", "Players"],
    ["funnel", "First session"],
    ["retention", "Retention"],
    ["economy", "Economy"],
    ["store", "Store"],
    ["features", "Feature use by week"],
    ["health", "Errors, slow screens and crashes"]
  ];

  function draw(results) {
    charts.reset();
    const builders = {
      today: () => todaySection(results),
      players: () => playersSection(results.overview.data),
      funnel: () => funnelSection(results.funnel.data),
      retention: () => retentionSection(results.retention.data),
      economy: () => economySection(results.economy.data),
      store: () => storeSection(results.store.data),
      features: () => featuresSection(results.usage.data),
      health: () => healthSection(results.errors.data, results.crashes)
    };
    const source = { today: "overview", players: "overview", funnel: "funnel", retention: "retention", economy: "economy", store: "store", features: "usage", health: "errors" };
    for (const [id] of SECTIONS) {
      const result = results[source[id]];
      let content;
      try {
        content = result.error ? failure(result.error) : builders[id]();
      } catch (e) {
        content = failure(new Error("The server sent data this page does not understand."));
      }
      document.getElementById("body-" + id).replaceChildren(...[content].flat());
    }
  }

  async function load() {
    const mine = ++turn;
    for (const [id] of SECTIONS) document.getElementById("body-" + id).replaceChildren(empty("Loading\u2026"));
    charts.reset();
    for (const b of app.querySelectorAll("[data-range]")) b.setAttribute("aria-pressed", String(Number(b.dataset.range) === range));
    const args = { p_days: range };
    const calls = {
      overview: ["admin_analytics_overview", args],
      funnel: ["admin_analytics_funnel", args],
      retention: ["admin_analytics_retention", args],
      economy: ["admin_analytics_economy", args],
      store: ["admin_analytics_store", args],
      errors: ["admin_analytics_errors", args],
      usage: ["admin_usage", { p_weeks: Math.min(104, Math.ceil(range / 7) + 1) }],
      crashes: ["admin_crash_list", { p_limit: 5 }],
      reports: ["admin_report_count", {}]
    };
    const results = {};
    await Promise.all(Object.entries(calls).map(async ([key, [name, body]]) => {
      try {
        results[key] = { data: await api.rpc(name, body) };
        if (!results[key].data) results[key] = { error: new Error("The server sent an empty answer.") };
      } catch (error) {
        results[key] = { error };
      }
    }));
    if (mine !== turn) return;
    const kinds = Object.values(results).map((r) => r.error && r.error.kind);
    if (kinds.includes("refused")) return refused();
    if (kinds.includes("signed_out")) return signedOut("Your session ended. Sign in again.");
    draw(results);
  }

  function shell() {
    const ranges = RANGES.map((days) => {
      const button = el("button", { type: "button", "data-range": days, "aria-pressed": "false" }, days + " days");
      button.addEventListener("click", () => {
        range = days;
        load();
      });
      return button;
    });
    const refresh = el("button", { type: "button" }, "Refresh");
    refresh.addEventListener("click", load);
    const out = el("button", { type: "button", "data-action": "signout" }, "Sign out");
    out.addEventListener("click", async () => {
      turn += 1;
      await api.signOut();
      signedOut();
    });
    app.replaceChildren(
      el("div", { class: "top" }, el("h1", {}, "Magnate dashboard"), el("div", { class: "controls" }, ranges, refresh, out)),
      ...SECTIONS.map(([id, title]) => el("section", { id }, el("h2", {}, title), el("div", { id: "body-" + id }))));
  }

  async function open() {
    const mine = ++turn;
    gate("Checking access\u2026", []);
    try {
      await api.rpc("admin_analytics_overview", { p_days: 7 });
    } catch (error) {
      if (mine !== turn) return;
      if (error.kind === "refused") return refused();
      if (error.kind === "signed_out") return signedOut();
      return retryGate(describe(error));
    }
    if (mine !== turn) return;
    shell();
    load();
  }

  async function start() {
    if (window.top !== window.self) return;
    try {
      await api.finishSignIn();
    } catch (error) {
      return signedOut(error.kind === "offline" ? describe(error) : "Sign-in did not finish. Try again.");
    }
    if (api.signedIn()) open();
    else signedOut();
  }

  start();
})();
