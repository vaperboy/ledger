'use strict';
const DAY = 86400000;
const iso = (ago) => new Date(Date.now() - ago * DAY).toISOString().slice(0, 10);

function build(days) {
  const from = iso(days - 1);
  const span = Array.from({ length: days }, (_, i) => days - 1 - i);
  const rows = (spec) => span.flatMap((ago) => spec.map(([metric, value, key = '']) => ({ day: iso(ago), metric, key, value: typeof value === 'function' ? value(ago) : value })));
  const wave = (base, swing) => (ago) => Math.round(base + swing * Math.sin(ago / 3) - ago / 4);
  const steps = [['funnel_start', 940], ['funnel_face', 870], ['funnel_name', 820], ['funnel_country', 790], ['tutorial_chooseTrade', 760], ['tutorial_setUpCompany', 700],
    ['tutorial_signCompany', 660], ['funnel_company', 640], ['tutorial_setPrice', 600], ['tutorial_hire', 520], ['tutorial_equipment', 470], ['tutorial_suppliers', 430],
    ['tutorial_nextDay', 400], ['tutorial_readResult', 380], ['tutorial_done', 350], ['funnel_next_day', 410], ['funnel_first_sale', 300], ['tutorial_averyveryveryveryveryLongStep', 2]];
  return {
    admin_analytics_overview: { from, players: 18432, rows: rows([['dau', wave(420, 60)], ['new_players', wave(55, 14)], ['sessions', wave(1200, 200)], ['session_seconds_p50', wave(260, 30)], ['session_seconds_avg', wave(380, 50)]]) },
    admin_analytics_funnel: { from, steps: steps.map(([step, players]) => ({ step, players })), quitPoints: steps.map(([step], i) => ({ step, players: 10 + (i * 13) % 90 })), rows: [] },
    admin_analytics_retention: { from, cohorts: span.map((ago) => ({ day: iso(ago), size: 60, d1: ago >= 1 ? 27 - (ago % 5) : null, d7: ago >= 7 ? 12 + (ago % 4) : null, d30: ago >= 30 ? 5 + (ago % 3) : null })) },
    admin_analytics_economy: { from, rows: rows([['week_snapshots', 210], ['bankruptcies', 3], ['decisions_answered', 140], ['decisions_expired', 36],
      ...['profit', 'cash', 'net_worth', 'level', 'companies'].flatMap((f, i) => {
        const base = [-4000, 250000, 4200000000, 6, 2][i];
        const step = [9000, 90000, 900000000, 2, 1][i];
        return [[f + '_p25', base - step], [f + '_p50', (ago) => base + (ago % 6) * step / 10], [f + '_p75', base + 2 * step]];
      }), ['trade', 90, 'cafe'], ['trade', 60, 'bakery'], ['trade', 31, 'professionalservicesconsultancy'], ['trade', 12, 'carrepair']]) },
    admin_analytics_store: { from, rows: rows([['store_visitors', wave(130, 30)], ['buyers', wave(14, 4)], ['gold_spent', wave(900, 200)], ['store_view', 160, 'store'], ['store_view', 40, 'wardrobe'],
      ['purchase_start', 9, 'com.ledger.season.levels'], ['purchase_done', 6, 'com.ledger.season.levels'], ['purchase_fail', 1, 'com.ledger.season.levels'],
      ['purchase_start', 4, 'com.ledger.plus.monthly'], ['purchase_done', 3, 'com.ledger.plus.monthly'], ['gold_spend', 11, 'box']]) },
    admin_analytics_errors: { from, crashes: [{ day: iso(0), kind: 'crash', value: 2 }, { day: iso(2), kind: 'hang', value: 5 }, { day: iso(4), kind: 'crash', value: 1 }],
      rows: rows([['server_error', 3, 'save_game:offline'], ['server_error', 1, 'report_goods_week_with_a_very_long_name:rateLimited'], ['slow_screen', 4, 'marketplace'], ['slow_screen_ms_p50', 620, 'marketplace'], ['slow_screen_ms_p95', 1400, 'marketplace'],
        ['slow_screen', 1, 'launch'], ['slow_screen_ms_p50', 3400, 'launch'], ['slow_screen_ms_p95', 5200, 'launch'],
        ['total_ms_p50', wave(850, 90)], ['total_ms_p95', wave(2100, 300)], ['compute_ms_p50', wave(60, 9)], ['compute_ms_p95', wave(190, 40)]]) },
    admin_usage: { from, rows: [3, 2, 1, 0].flatMap((w) => [['home_sold', '', 4 + w], ['company_bids', '', 9 + w], ['places_held', 'lease', 30], ['agency_campaigns', '', 12],
      ['pass_claims', 'free', 80], ['store_set_gold', 'Neon Nights', 4200], ['push_sent', 'sale', 17], ['push_open', 'sale', 6]].map(([metric, key, value]) => ({ week: iso(7 * w), metric, key, value }))) },
    admin_report_count: { open: 2, overdue: 1 },
    admin_crash_list: [{ build: 71, version: '1.0', count: 8, lastAt: 1, signatures: [
      { signature: '<img src=x onerror=window.pwned=1>', kind: 'crash', count: 3, os: 'iOS 18.2', device: 'iPhone16,1', summary: '' },
      { signature: 'EXC_BAD_ACCESS_GameEngine.advanceDay_ledgerPostingWithAVeryLongSymbolNameAndNoSpacesAtAll', kind: 'hang', count: 5, os: 'iOS 26.0', device: 'iPhone17,3', summary: '' }] }]
  };
}

function empty(days) {
  const from = iso(days - 1);
  return {
    admin_analytics_overview: { from, players: 0, rows: [] },
    admin_analytics_funnel: { from, steps: [], quitPoints: [], rows: [] },
    admin_analytics_retention: { from, cohorts: [] },
    admin_analytics_economy: { from, rows: [] },
    admin_analytics_store: { from, rows: [] },
    admin_analytics_errors: { from, crashes: [], rows: [] },
    admin_usage: { from, rows: [] },
    admin_crash_list: [],
    admin_report_count: { open: 0, overdue: 0 }
  };
}

module.exports = { build, empty };
