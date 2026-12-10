// The after-10:00 batch readout (master docs/proposals/2026-12-09-after-the-laning-stage.md s3): the per-game rows of query
// after10_line, paired on against off by run, lineup, seat and rep (pressure.js's pairing), as on minus off a team-game with
// a 95% t interval: pooled, by seat, by run and by lineup. The seconds attacking a hero are pressure.js's
// (`pressure.js <runs> --from 600 --to 1200`), not repeated here.
// Usage: node after10.js <run>[,<run>...] [--arm A] [--ref off] [--from 600 --to 1200] [--group run=run,...] [--rep run=+N,...]
//        [--json] [--no-ingest] [--db <store>]
//   --arm, --ref, --group and --rep are pressure.js's. A measure the log cannot give (the creep parts past the creep log's
//   end, assists in a log without ev=snap `as`) is left out of a pair; a row then shows the pairs it had.
//   The last block counts the on arm's camp trips (ev=camp_trip), which the off arm does not have.
'use strict';
const fs = require('fs');
const path = require('path');
const { Store, DB, LOGS, JOBS } = require('./store');
const { pairUp, paired, mapOpt } = require('./pressure');

const SQL = fs.readFileSync(path.join(__dirname, 'queries', 'after10_line.sql'), 'utf8');
const num = k => r => (r[k] === null || r[k] === undefined ? NaN : Number(r[k]));
// [key, name, value of a team's row, side]: side `opp` reads the other team of the same games.
const MEASURES = [
    ['n_lh', 'neutral last hits', num('n_lh')],
    ['t_lh', 'lane last hits', num('t_lh')],
    ['share', 'lane share', num('share')],
    ['lh_tot', 'total last hits', num('lh_tot')],
    ['nw_gain', 'net worth gained', num('nw_gain')],
    ['nw_gain_cores', '  cores', num('nw_gain_cores')],
    ['kills', 'kills', num('kills')],
    ['assists', 'assists', num('assists')],
    ['deaths', 'deaths', num('deaths')],
    ['bldg_lost', 'buildings lost', num('bldg_lost')],
    ['t_none', 'their lane creeps dying with no hero of ours within 1,500', num('t_none')],
    ['c300', 'their lane creeps dying with a core within 300 of reach', num('c300')],
    ['c300_share', '  share of those last-hit', num('c300_share')],
    ['lh_rest', 'last hits the creep log does not place', num('lh_rest')],
    ['opp_n_lh', "the other team's neutral last hits", num('n_lh'), 'opp'],
    ['opp_kills', "the other team's kills", num('kills'), 'opp'],
];

const mean = xs => { const v = xs.filter(Number.isFinite); return v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN; };

/** One cell of pairs as measure rows: { key, name, n, mean, ci, up, down, on, off } (on and off the arms' means over the pairs read). */
function cell(pairs) {
    return MEASURES.map(([key, name, f, side = 'test']) => {
        const on = pairs.map(p => (p.onRows[side] ? f(p.onRows[side]) : NaN));
        const off = pairs.map(p => mean(p.offPool.map(rs => (rs[side] ? f(rs[side]) : NaN))));
        const both = on.map((x, i) => Number.isFinite(x) && Number.isFinite(off[i]));
        return { key, name, ...paired(on.map((x, i) => (both[i] ? x - off[i] : NaN))), on: mean(on.filter((_, i) => both[i])), off: mean(off.filter((_, i) => both[i])) };
    });
}

/** The read as data: per arm, the cells (pooled, each seat, each run, each lineup) and the on games' trips. */
function summarise(pairs) {
    return [...new Set(pairs.map(p => p.arm))].sort().map(arm => {
        const ps = pairs.filter(p => p.arm === arm);
        const by = (label, key) => [...new Set(ps.map(key))].sort().map(v => [`${label} ${v}`, ps.filter(p => key(p) === v)]);
        const cells = [['pooled', ps], ['Radiant', ps.filter(p => p.seat === 2)], ['Dire', ps.filter(p => p.seat === 3)],
            ...by('run', p => p.onRows.test.batch), ...by('lineup', p => p.onRows.test.lineup)]
            .filter(([, c]) => c.length).map(([name, c]) => ({ name, pairs: c.length, rows: cell(c) }));
        const on = ps.map(p => p.onRows.test);
        const sum = k => on.reduce((a, r) => a + Number(r[k] || 0), 0);
        return { arm, pairs: ps.length, cells, trips: { games: on.length, trips: sum('trips'), cleared: sum('trips_cleared'), lane: sum('trips_lane'), lh: sum('trip_lh') } };
    });
}

const f = x => (Number.isFinite(x) ? (Math.abs(x) >= 100 ? x.toFixed(0) : Math.abs(x) >= 10 ? x.toFixed(1) : x.toFixed(2)) : '-');
const diff = r => (r.n > 1 ? `${r.mean >= 0 ? '+' : ''}${f(r.mean)} (${f(r.mean - r.ci)} to ${f(r.mean + r.ci)})${Math.abs(r.mean) > r.ci ? ' *' : ''}` : r.n ? `${r.mean >= 0 ? '+' : ''}${f(r.mean)}` : '-');

function text(arms, o) {
    const out = [`${o.runs.join(',')}: on minus off a team-game, ${o.from} to ${o.to} s, with the 95% t interval of the paired differences; `
        + `* marks one that excludes 0, up/n the pairs up`];
    for (const a of arms) {
        for (const c of a.cells) {
            // The splits print the line and its first guards only.
            const rows = (c.name === 'pooled' ? c.rows : c.rows.slice(0, 9)).filter(r => r.n);
            out.push('', `arm ${a.arm} against ${o.ref}, ${c.name}: ${c.pairs} pairs`);
            const lines = [['measure', 'on', 'off', 'on minus off', 'up/n'], ...rows.map(r => [r.name, f(r.on), f(r.off), diff(r), `${r.up}/${r.n}`])];
            const w = lines[0].map((_, i) => Math.max(...lines.map(l => l[i].length)));
            for (const l of lines) out.push(l.map((x, i) => (i === 0 ? x.padEnd(w[i]) : x.padStart(w[i]))).join(' | '));
        }
        const t = a.trips;
        out.push('', `arm ${a.arm}, its ${t.games} paired games: ${t.trips} camp trips (${f(t.trips / t.games)} a game), ${t.cleared} cleared, ${t.lane} from a lane front, ${t.lh} last hits on trips`);
    }
    return out.join('\n');
}

function read(store, runs, o) {
    const rows = [];
    for (const run of runs) {
        const got = store.query(SQL, { like: null, batch: run, from: o.from, until: o.to });
        if (!got.length) throw new Error(`no games of ${run} (an exact run name: base1 is not h2hbase1)`);
        rows.push(...got);
    }
    return rows;
}

if (require.main === module) {
    const argv = process.argv.slice(2);
    const opt = (k, d) => (argv.includes(`--${k}`) ? argv[argv.indexOf(`--${k}`) + 1] : d);
    const valued = ['--db', '--arm', '--ref', '--from', '--to', '--group', '--rep'];
    const runs = argv.filter((a, i) => !a.startsWith('--') && !valued.includes(argv[i - 1])).flatMap(a => a.split(','));
    if (!runs.length || argv.includes('--help')) {
        console.log(fs.readFileSync(__filename, 'utf8').split('\n').filter(l => l.startsWith('//')).map(l => l.slice(3)).join('\n'));
        process.exit(runs.length ? 0 : 2);
    }
    const o = { runs, arm: opt('arm', null), ref: opt('ref', 'off'), from: Number(opt('from', 600)), to: Number(opt('to', 1200)), group: mapOpt(opt('group')), rep: mapOpt(opt('rep')) };
    const store = new Store(opt('db', DB));
    if (!argv.includes('--no-ingest')) for (const x of store.ingestAll([LOGS, JOBS].filter(d => fs.existsSync(d))).failed) console.error(`not ingested: ${x.file}: ${x.error}`);
    const { pairs, unpaired } = pairUp(read(store, runs, o), { ...o, ref: o.ref.split(',') });
    if (unpaired.length) console.error(`${unpaired.length} games with no ${o.ref} game to pair: ${unpaired.map(x => path.basename(x)).join(', ')}`);
    const arms = summarise(pairs);
    if (!arms.length) { console.error('no pairs'); process.exit(1); }
    console.log(argv.includes('--json') ? JSON.stringify({ arms, pairs: pairs.map(({ on, off, arm, seat }) => ({ on, off, arm, seat })) }, null, 1) : text(arms, o));
}

module.exports = { summarise, cell, text, MEASURES };
