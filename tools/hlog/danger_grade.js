#!/usr/bin/env node
'use strict';
// Grades the danger read (danger_read.ts, `ev=danger`) against what happened next. Usage: node danger_grade.js <label-like> [--until 1200] [--no-ingest] [--db <store>]
// <label-like> is a SQL LIKE on a game's file or run label. Written with % it is used as it stands (`%smoke%`); a bare name is an exact run label (`_` is not a wildcard there).
// Reads queries/danger_rows.sql (a row per line, with seconds to the hero's next death, HP lost by t + 5, a retreat entry, a teleport start)
// and danger_deaths.sql. The bars below are the user's (judgement), not measured ones; the numbers are printed beside each.
//   Gate A  death within 5 s: the rate of `lethal` lines at least 5 x the rate of `safe` and `chip` lines together
//   Gate B  recall: of deaths with a visible enemy on one of the hero's lines in the 6 s before, the share with a zone or lethal line 2 to 6 s before
//           (lethal-only recall is printed beside it, no bar)
//   Volume  the share of alive seconds before 10:00 that read lethal (target at most 10%)
//   Precision  as lift over the safe base rate, at least 3 x, in two kinds: hard (a death or at least 25 points of HP lost within 5 s)
//           and soft (a retreat entry or a teleport start within 5 s). Each class's rates are printed.
//   Zone    a diagnostic, no bar: its rates sit in sections 1 and 4
//   Slice   lines with an allied tower holding the hero and HP under 40%, by class
//   Low HP  safe lines under 40% HP and a death within 6 s: after a zone or lethal line of the hero in the 6 s before, after 6 clean
//           seconds (lines covering them, none zone or lethal), against every safe line ([D2]'s stay-in-lane question; no bar)
const fs = require('fs');
const path = require('path');
const { Store, DB, LOGS, JOBS } = require('./store');

const BARS = { gateA: 5, gateB: 0.7, volume: 0.1, lift: 3, lost: 25, early: 600 };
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

    const ZL = ['zone', 'lethal'];
    const L = ['lethal'];
    const hit = (lines, set, lo, hi, t) => lines.some(l => set.includes(l.cls) && l.t >= t - lo && l.t <= t - hi);
    const recall = { all: { n: 0, w26: 0, w38: 0, l26: 0, l38: 0 }, visible: { n: 0, w26: 0, w38: 0, l26: 0, l38: 0 } };
    for (const d of deaths) {
        const lines = by[`${d.game_id}/${d.pid}`] ?? [];
        const seen = lines.some(l => l.vis >= 1 && l.t >= d.t - 6 && l.t <= d.t);
        for (const k of seen ? ['all', 'visible'] : ['all']) {
            recall[k].n++;
            if (hit(lines, ZL, 6, 2, d.t)) recall[k].w26++;
            if (hit(lines, ZL, 8, 3, d.t)) recall[k].w38++;
            if (hit(lines, L, 6, 2, d.t)) recall[k].l26++;
            if (hit(lines, L, 8, 3, d.t)) recall[k].l38++;
        }
    }
    const b = { ...recall, pass: recall.visible.n > 0 && recall.visible.w26 / recall.visible.n >= BARS.gateB };

    const early = rows.filter(r => r.t < BARS.early);
    const volume = { lines: early.length, lethal: early.filter(r => r.cls === 'lethal').length };
    volume.share = ratio(volume.lethal, volume.lines);

    const hard = r => (r.to_death != null && r.to_death <= 5) || (r.lost5 != null && r.lost5 >= BARS.lost);
    const soft = r => !!r.retreat5 || !!r.tp5;
    const precision = Object.fromEntries(CLASSES.map(c => [c, { lines: 0, hard: 0, soft: 0 }]));
    for (const r of rows) {
        const p = precision[r.cls];
        if (!p) continue;
        p.lines++;
        if (hard(r)) p.hard++;
        if (soft(r)) p.soft++;
    }
    // A safe base rate of 0 passes on any lethal follow-up, as Gate A does.
    const lift = k => {
        const on = ratio(precision.lethal[k], precision.lethal.lines);
        const base = ratio(precision.safe[k], precision.safe.lines);
        const x = base === 0 ? (on > 0 ? Infinity : NaN) : on / base;
        return { rate: on, base, lift: x, pass: x >= BARS.lift };
    };
    precision.liftHard = lift('hard');
    precision.liftSoft = lift('soft');

    const slice = Object.fromEntries(CLASSES.map(c => [c, { lines: 0, deaths: 0, lost: 0 }]));
    for (const r of rows) {
        if (!(r.otw >= 1 && r.hpp < 40) || !slice[r.cls]) continue;
        const s = slice[r.cls];
        s.lines++;
        if (r.to_death != null && r.to_death <= 5) s.deaths++;
        if (r.lost5 != null && r.lost5 >= BARS.lost) s.lost++;
    }
    const lowHp = { after: { lines: 0, deaths: 0 }, clean: { lines: 0, deaths: 0 }, gap: { lines: 0, deaths: 0 }, safe: { lines: 0, deaths: 0 } };
    const died6 = r => r.to_death != null && r.to_death <= 6;
    for (const list of Object.values(by)) {
        list.sort((x, y) => x.t - y.t);
        let lo = 0;
        for (let i = 0; i < list.length; i++) {
            const r = list[i];
            if (r.cls !== 'safe') continue;
            lowHp.safe.lines++;
            if (died6(r)) lowHp.safe.deaths++;
            if (!(r.hpp < 40)) continue;
            while (list[lo].t < r.t - 6) lo++;
            let hot = false;
            for (let j = lo; j < i; j++) if (list[j].cls === 'zone' || list[j].cls === 'lethal') hot = true;
            // Clean needs the 6 s covered: a line at least 5 s back (lines are about a second apart), so a respawn is not read as clean.
            const k = hot ? 'after' : lo < i && list[lo].t <= r.t - 5 ? 'clean' : 'gap';
            lowHp[k].lines++;
            if (died6(r)) lowHp[k].deaths++;
        }
    }
    return { lines: rows.length, deaths: deaths.length, cls, a, b, volume, precision, slice, lowHp };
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
        say(`  ${k.padEnd(8)} deaths ${String(r.n).padStart(4)}  zone or lethal: 2-6 s ${pct(ratio(r.w26, r.n))} (${r.w26})  3-8 s ${pct(ratio(r.w38, r.n))} (${r.w38})`
            + `  lethal only: 2-6 s ${pct(ratio(r.l26, r.n))} (${r.l26})  3-8 s ${pct(ratio(r.l38, r.n))} (${r.l38})`);
    }
    say(`  Gate B (visible recall at 2-6 s >= ${BARS.gateB * 100}%, ${g.b.visible.w26} of ${g.b.visible.n}): ${verdict(g.b.pass)}`);
    say(`\n3. Volume: lethal share of alive seconds before 10:00: ${pct(g.volume.share)} (${g.volume.lethal} of ${g.volume.lines}; target <= ${BARS.volume * 100}%): ${verdict(g.volume.share <= BARS.volume)}`);
    say(`\n4. Precision: lines followed within 5 s, hard (a death or ${BARS.lost}+ points lost) and soft (a retreat entry or a teleport start); zone is a diagnostic`);
    for (const c of CLASSES) {
        const p = g.precision[c];
        say(`  ${c.padEnd(7)} lines ${String(p.lines).padStart(6)}  hard ${pct(ratio(p.hard, p.lines))} (${p.hard})  soft ${pct(ratio(p.soft, p.lines))} (${p.soft})`);
    }
    for (const [k, l] of [['hard', g.precision.liftHard], ['soft', g.precision.liftSoft]]) {
        const x = Number.isFinite(l.lift) ? `${l.lift.toFixed(1)} x` : String(l.lift);
        say(`  ${k} lift, lethal over safe (target >= ${BARS.lift} x): ${x} (${pct(l.rate)} vs ${pct(l.base)}): ${verdict(l.pass)}`);
    }
    say('\n5. Slice: an allied tower on the hero and HP under 40%');
    for (const c of CLASSES) say(`  ${c.padEnd(7)} lines ${String(g.slice[c].lines).padStart(5)}  death in 5 s ${String(g.slice[c].deaths).padStart(4)}  ${BARS.lost}+ points lost in 5 s ${String(g.slice[c].lost).padStart(4)}`);
    say('\n6. Low HP: safe lines under 40% HP, death within 6 s, by what the hero\'s lines read in the 6 s before');
    const LOW = [['after', 'after a zone or lethal line'], ['clean', '6 clean seconds'], ['gap', 'fewer than 6 s of lines'], ['safe', 'every safe line, any HP']];
    for (const [k, name] of LOW) {
        const r = g.lowHp[k];
        say(`  ${name.padEnd(28)} lines ${String(r.lines).padStart(6)}  death in 6 s ${String(r.deaths).padStart(4)}  ${pct(ratio(r.deaths, r.lines))}`);
    }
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
