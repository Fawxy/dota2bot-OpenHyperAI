#!/usr/bin/env node
'use strict';
// Grades the danger read (danger_read.ts, `ev=danger`) against what happened next. Usage: node danger_grade.js <label-like> [--until 1200] [--no-ingest] [--db <store>]
// <label-like> is a SQL LIKE on a game's file or run label. Written with % it is used as it stands (`%smoke%`); a bare name is an exact run label (`_` is not a wildcard there).
// Reads queries/danger_rows.sql (a row per line, with seconds to the hero's next death, HP lost by t + 5, a retreat entry, a teleport start)
// and danger_deaths.sql. The bars below are the user's (judgement), not measured ones; the numbers are printed beside each.
//   Gate A  death within 5 s: the rate of `lethal` lines at least 5 x the rate of `safe` and `chip` lines together
//   Gate B  recall: of deaths with a visible enemy on one of the hero's lines in the 6 s before, the share with a zone or lethal line 2 to 6 s before
//   Volume  the share of alive seconds before 10:00 that read lethal (target at most 10%)
//   Precision  the share of lethal lines followed within 5 s by a death, at least 25 points of HP lost, a retreat entry or a teleport start (target at least 35%)
//   Slice   lines with an allied tower holding the hero and HP under 40%, by class
const fs = require('fs');
const path = require('path');
const { Store, DB, LOGS, JOBS } = require('./store');

const BARS = { gateA: 5, gateB: 0.7, volume: 0.1, precision: 0.35, lost: 25, early: 600 };
const CLASSES = ['lethal', 'zone', 'chip', 'safe'];
const SQL = n => fs.readFileSync(path.join(__dirname, 'queries', `${n}.sql`), 'utf8');

const pct = x => (Number.isFinite(x) ? `${(x * 100).toFixed(1)}%` : 'n/a');
const ratio = (a, b) => (b > 0 ? a / b : NaN);
const verdict = ok => (ok ? 'PASS' : 'FAIL');

/** rows: danger_rows' rows; deaths: danger_deaths' rows. Returns the numbers the report prints. */
function grade(rows, deaths) {
    const by = {};
    for (const r of rows) (by[`${r.game_id}/${r.pid}`] ??= []).push(r);
    const cls = Object.fromEntries(CLASSES.map(c => [c, { lines: 0, deaths: 0 }]));
    for (const r of rows) {
        const c = cls[r.cls];
        if (!c) continue;
        c.lines++;
        if (r.to_death != null && r.to_death <= 5) c.deaths++;
    }
    const low = { lines: cls.safe.lines + cls.chip.lines, deaths: cls.safe.deaths + cls.chip.deaths };
    const lethalRate = ratio(cls.lethal.deaths, cls.lethal.lines);
    const lowRate = ratio(low.deaths, low.lines);
    const a = {
        lethalRate, lowRate, low,
        pass: cls.lethal.lines > 0 && low.lines > 0 && (lowRate === 0 ? lethalRate > 0 : lethalRate >= BARS.gateA * lowRate),
    };

    const hit = (lines, lo, hi, t) => lines.some(l => (l.cls === 'zone' || l.cls === 'lethal') && l.t >= t - lo && l.t <= t - hi);
    const recall = { all: { n: 0, w26: 0, w38: 0 }, visible: { n: 0, w26: 0, w38: 0 } };
    for (const d of deaths) {
        const lines = by[`${d.game_id}/${d.pid}`] ?? [];
        const seen = lines.some(l => l.vis >= 1 && l.t >= d.t - 6 && l.t <= d.t);
        for (const k of seen ? ['all', 'visible'] : ['all']) {
            recall[k].n++;
            if (hit(lines, 6, 2, d.t)) recall[k].w26++;
            if (hit(lines, 8, 3, d.t)) recall[k].w38++;
        }
    }
    const b = { ...recall, pass: recall.visible.n > 0 && recall.visible.w26 / recall.visible.n >= BARS.gateB };

    const early = rows.filter(r => r.t < BARS.early);
    const volume = { lines: early.length, lethal: early.filter(r => r.cls === 'lethal').length };
    volume.share = ratio(volume.lethal, volume.lines);

    const lethal = rows.filter(r => r.cls === 'lethal');
    const followed = r => (r.to_death != null && r.to_death <= 5) || (r.lost5 != null && r.lost5 >= BARS.lost) || !!r.retreat5 || !!r.tp5;
    const precision = { lines: lethal.length, followed: lethal.filter(followed).length };
    precision.share = ratio(precision.followed, precision.lines);

    const slice = Object.fromEntries(CLASSES.map(c => [c, { lines: 0, deaths: 0, lost: 0 }]));
    for (const r of rows) {
        if (!(r.otw >= 1 && r.hpp < 40) || !slice[r.cls]) continue;
        const s = slice[r.cls];
        s.lines++;
        if (r.to_death != null && r.to_death <= 5) s.deaths++;
        if (r.lost5 != null && r.lost5 >= BARS.lost) s.lost++;
    }
    return { lines: rows.length, deaths: deaths.length, cls, a, b, volume, precision, slice };
}

function text(g) {
    const out = [];
    const say = s => out.push(s);
    say(`danger read: ${g.lines} lines, ${g.deaths} deaths of heroes with lines. The bars are the user's (judgement).`);
    say('\n1. Death within 5 s of a line, by class');
    for (const c of CLASSES) say(`  ${c.padEnd(7)} lines ${String(g.cls[c].lines).padStart(6)}  deaths ${String(g.cls[c].deaths).padStart(4)}  rate ${pct(ratio(g.cls[c].deaths, g.cls[c].lines))}`);
    say(`  Gate A (lethal >= ${BARS.gateA} x safe+chip: ${pct(g.a.lethalRate)} vs ${pct(g.a.lowRate)}, ${g.a.low.deaths} deaths in ${g.a.low.lines} lines): ${verdict(g.a.pass)}`);
    say('\n2. Recall: deaths with a zone or lethal line of that hero before them');
    for (const k of ['visible', 'all']) {
        const r = g.b[k];
        say(`  ${k.padEnd(8)} deaths ${String(r.n).padStart(4)}  2-6 s ${pct(ratio(r.w26, r.n))} (${r.w26})  3-8 s ${pct(ratio(r.w38, r.n))} (${r.w38})`);
    }
    say(`  Gate B (visible recall at 2-6 s >= ${BARS.gateB * 100}%, ${g.b.visible.w26} of ${g.b.visible.n}): ${verdict(g.b.pass)}`);
    say(`\n3. Volume: lethal share of alive seconds before 10:00: ${pct(g.volume.share)} (${g.volume.lethal} of ${g.volume.lines}; target <= ${BARS.volume * 100}%): ${verdict(g.volume.share <= BARS.volume)}`);
    say(`\n4. Precision: lethal lines followed in 5 s by a death, ${BARS.lost}+ points lost, a retreat or a teleport: ${pct(g.precision.share)} (${g.precision.followed} of ${g.precision.lines}; target >= ${BARS.precision * 100}%): ${verdict(g.precision.share >= BARS.precision)}`);
    say('\n5. Slice: an allied tower on the hero and HP under 40%');
    for (const c of CLASSES) say(`  ${c.padEnd(7)} lines ${String(g.slice[c].lines).padStart(5)}  death in 5 s ${String(g.slice[c].deaths).padStart(4)}  ${BARS.lost}+ points lost in 5 s ${String(g.slice[c].lost).padStart(4)}`);
    return out.join('\n');
}

/** A pattern with a wildcard is the caller's; a bare label matches exactly (the queries' LIKE has `\\` as its escape). */
const likeOf = w => (w.includes('%') ? w : w.replace(/[\\_]/g, '\\$&'));

function load(store, like, until = 1200) {
    const rows = store.query(SQL('danger_rows'), { like, pid: null }).map(r => ({ ...r }));
    const deaths = store.query(SQL('danger_deaths'), { like, until }).map(r => ({ ...r }));
    return { rows, deaths };
}

if (require.main === module) {
    const argv = process.argv.slice(2);
    const opt = (k, d) => (argv.includes(`--${k}`) ? argv[argv.indexOf(`--${k}`) + 1] : d);
    const like = argv.find((a, i) => !a.startsWith('--') && !['--until', '--db'].includes(argv[i - 1]));
    if (!like || argv.includes('--help')) {
        console.error('usage: node danger_grade.js <label-like> [--until 1200] [--no-ingest] [--db <store>]');
        process.exit(like ? 0 : 2);
    }
    const store = new Store(opt('db', DB));
    if (!argv.includes('--no-ingest')) for (const f of store.ingestAll([LOGS, JOBS].filter(d => fs.existsSync(d))).failed) console.error(`not ingested: ${f.file}: ${f.error}`);
    const { rows, deaths } = load(store, likeOf(like), Number(opt('until', 1200)));
    console.log(text(grade(rows, deaths)));
    store.close();
}

module.exports = { grade, text, load, likeOf, BARS };
