'use strict';
// `node replay_check.js <store file> [--passive 1.46] [--start 0] [--detail]`: grades the pro and public replays in a store against the OpenDota
// numbers replay_fetch.js saved beside each .dem (`<match id>.json`), at 10:00:
//   last hits   rp_unit lane creeps whose killer is the hero (by_kind hero) by 600 s, against lh_t[10]; neutrals, which OpenDota counts as well, are added in the
//               second column
//   gold        summed hero_gain gold to 600 s without the death loss (reason 1) and the sales (reason 6), + passive gold by the clock (rate x 600 s), against
//               gold_t[10] less `--start`; the error is relative to gold_t[10] less start
// Passive 1.46 gold/s is the rate gold.js measured on bot games (net worth change in quiet seconds); the wiki gives 1 gold per 0.67 s, 90 a minute
// at the start (docs/reference/sources/text/Gold.txt). Not fitted to this check. `--start` defaults to 0, not the 600 starting gold: on ten pro games
// gold_t[10] less the summed gains is 1.47 gold/s of the 600 s, so OpenDota's gold_t is gold earned and leaves the starting 600 out (it is not net worth);
// it also leaves out reason 1 (death) and reason 6 (see replay_reasons.js): with them in, 69 of 100 heroes are within 3%, without 93.
const fs = require('fs');
const path = require('path');
const { Store } = require('./store');

const AT = 600;
const slotOf = pid => (pid < 5 ? pid : 128 + pid - 5);

function check(store, { passive = 1.46, start = 0 } = {}) {
    const out = [];
    for (const g of store.query("SELECT game_id, label, file FROM games WHERE label LIKE 'pro\\_%' ESCAPE '\\' OR label LIKE 'pub\\_%' ESCAPE '\\' ORDER BY label")) {
        const side = g.file.replace(/\.dem(\.zst)?$/, '.json');
        if (!fs.existsSync(side)) continue;
        const truth = JSON.parse(fs.readFileSync(side, 'utf8'));
        const lane = new Map(store.query("SELECT by_pid AS pid, count(*) AS n FROM rp_unit WHERE game_id = ? AND kind = 'lane' AND by_kind = 'hero' AND t1 <= ? GROUP BY by_pid", g.game_id, AT).map(r => [Number(r.pid), Number(r.n)]));
        const neut = new Map(store.query("SELECT by_pid AS pid, count(*) AS n FROM rp_unit WHERE game_id = ? AND kind = 'neutral' AND by_kind = 'hero' AND t1 <= ? GROUP BY by_pid", g.game_id, AT).map(r => [Number(r.pid), Number(r.n)]));
        const gold = new Map(store.query("SELECT pid, sum(v) AS v FROM hero_gain WHERE game_id = ? AND kind = 'gold' AND reason NOT IN (1, 6) AND t <= ? GROUP BY pid", g.game_id, AT).map(r => [Number(r.pid), Number(r.v)]));
        for (const pid of [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]) {
            const h = truth.heroes.find(x => x.slot === slotOf(pid));
            if (!h) continue;
            const mine = gold.get(pid) ?? 0;
            const model = mine + passive * AT;
            out.push({ label: g.label, pid, lh_od: h.lh10, lh_lane: lane.get(pid) ?? 0, lh_all: (lane.get(pid) ?? 0) + (neut.get(pid) ?? 0),
                gold_od: h.gold10, gold_model: Math.round(model), gold_err: h.gold10 === null ? null : (model - (h.gold10 - start)) / (h.gold10 - start) });
        }
    }
    return out;
}

function summary(rows) {
    const by = new Map();
    for (const r of rows) by.set(r.label, [...(by.get(r.label) ?? []), r]);
    const lines = [];
    let ok = 0;
    let graded = 0;
    for (const [label, hs] of by) {
        const have = hs.filter(r => r.lh_od !== null);
        const within = f => have.filter(r => Math.abs(f(r) - r.lh_od) <= 1).length;
        const errs = hs.filter(r => r.gold_err !== null).map(r => Math.abs(r.gold_err)).sort((a, b) => a - b);
        if (have.length) graded++;
        if (have.length && within(r => r.lh_all) >= 9) ok++;
        lines.push(`${label}: lh within 1 of lh_t[10]: lane ${within(r => r.lh_lane)}/${have.length}, lane+neutral ${within(r => r.lh_all)}/${have.length}; gold |err| median ${errs.length ? (100 * errs[errs.length >> 1]).toFixed(1) : '-'}%, max ${errs.length ? (100 * errs[errs.length - 1]).toFixed(1) : '-'}%`);
    }
    const all = rows.filter(r => r.gold_err !== null).map(r => r.gold_err);
    const abs = all.map(Math.abs).sort((a, b) => a - b);
    const pct = q => (100 * abs[Math.min(abs.length - 1, Math.floor(q * abs.length))]).toFixed(1);
    lines.push(`games with lane+neutral last hits within 1 for at least 9 heroes: ${ok} of ${graded} (${by.size - graded} without lh_t: OpenDota has not parsed them)`);
    if (all.length) lines.push(`gold error over ${all.length} heroes: mean ${(100 * all.reduce((a, b) => a + b, 0) / all.length).toFixed(1)}% signed; |err| p50 ${pct(0.5)}%, p90 ${pct(0.9)}%, max ${pct(1)}%; within 3%: ${abs.filter(e => e <= 0.03).length}, within 5%: ${abs.filter(e => e <= 0.05).length}`);
    return lines;
}

if (require.main === module) {
    const [file] = process.argv.slice(2);
    const opt = (k, d) => (process.argv.includes(`--${k}`) ? Number(process.argv[process.argv.indexOf(`--${k}`) + 1]) : d);
    const store = new Store(path.resolve(file));
    const rows = check(store, { passive: opt('passive', 1.46), start: opt('start', 0) });
    if (process.argv.includes('--detail')) for (const r of rows) console.log(JSON.stringify({ ...r, gold_err: r.gold_err === null ? null : Number(r.gold_err.toFixed(3)) }));
    console.log(summary(rows).join('\n'));
    store.close();
}

module.exports = { check, summary };
