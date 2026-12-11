// The pressure a row took (master docs/proposals/2026-12-02-what-a-row-takes.md s3 item 1): the per-game rows of query
// pressure_games, paired on against off by lineup, seat and rep, as on minus off a team-game with a 95% t interval.
// Usage: node pressure.js <run>[,<run>...] [--arm A] [--ref off] [--min-refs N] [--from 0 --to 600] [--group run=run,...]
//        [--rep run=+N,...] [--bar 0.87] [--within] [--no-gold] [--towers] [--json] [--no-ingest] [--db <store>]
//   A pair is a game of --arm (default: every arm but the reference) and the --ref game (default off) with the same group,
//   lineup, seat and rep. --ref takes a comma list (`--ref base,gdeny,nospell`): the reference value of a measure is then the
//   mean over those arms' games in the cell, and the cell counts only when at least --min-refs of them have a game there
//   (default: the number listed less one, at least 1); the header says how many cells were dropped for too few. Use it in a
//   leave-one-out batch, where one arm's own games can be unusual by chance. The group is the run name unless --group maps it (`--group nopull1=ckpt3`: nopull1's games pair
//   with ckpt3's), and --rep shifts a run's rep before matching (`--rep nopull1t=+7`: its rep 1 is the group's rep 8). A
//   reference game with no seat (an all-off arm) pairs on lineup and rep, its test team being the on game's seat.
//   Rows: the test side (the seat the label names) by seat and pooled, and the other side pooled: the pressure taken on us.
//   Tripwire (only against --ref off, and only meaningful when that arm has every switch off: check `ev=bot ours`): the
//   supports' seconds attacking a hero on the test side, the arm's pooled mean over the reference's; under --bar it prints
//   TRIPPED and exits 4. Under 12 pairs it says thin. Both seats should be in the read: Radiant supports attack about half
//   again as long as Dire's in every off arm.
//   A second block, headed `gain`, reads what the row won on the same pairs, at the last snapshot at or before --to (a total
//   from the start of the game: --from does not cut it): the team's net worth, last hits, denies and deaths, the net worth
//   lead (the team's less the other team's; the test cell only, so the other side reads -), the net worth, last hits and
//   deaths of each position (pos 1..5, one hero a side), and the gold from lane creeps (gold.js's ledger, line lane_creep:
//   its per-hero income from creeps the hero last-hit). A game gold.js skips drops out of that row only. --no-gold leaves the
//   lane-creep row out (about 1 s a game). --towers adds query tower_damage's rows over [--from, --to) to the gain block: the
//   other team's tower HP the team took, the part with a hero of the team near, and its towers fallen (a push's line). The
//   tripwire reads the pressure rows only.
//   --within reads no reference arm: each measure is the test side less the other side of the same game (the other side
//   being stock in a one-team arm), averaged over a unit (a lineup and rep's Radiant-seat and Dire-seat games, so the seat
//   cancels) with the t interval over units, beside each side's mean and test over stock. For a batch with no off arm, or a
//   line whose level moves with the enemy's HP in both teams at once. A cell with one seat is left out and counted. No
//   tripwire, no lead row (the net worth row is the lead). It is the read of a per-switch head-to-head (arms `rad` and `dire`
//   setting `Ours.<Switch>=radiant|dire`, the other side being that switch off): the unit's mean is the same sum as
//   (Radiant on less Radiant off + Dire on less Dire off) / 2 over its two games, and the two are one unit, never two pairs,
//   since one game's stomp moves both.
'use strict';
const fs = require('fs');
const path = require('path');
const { Store, DB, LOGS, JOBS } = require('./store');
const { t975 } = require('./nf');
const gold = require('./gold');

const SQL = fs.readFileSync(path.join(__dirname, 'queries', 'pressure_games.sql'), 'utf8');
const TOWER_SQL = fs.readFileSync(path.join(__dirname, 'queries', 'tower_damage.sql'), 'utf8');
// The share of stock's support pressure an arm must keep: 1 - 3 sd of the all-off arms' own spread (judgement, 02/12/2026:
// the pooled test side of ckpt3, ckpt4, ckpt5 and pullrow1 off read 67, 69, 73, 74 s, sd 0.044 of their mean).
const BAR = 0.87;
// Under this many pairs the share has a standard error of about 0.12 (ckpt4, 6 pairs): the tripwire says it is thin.
const THIN = 12;

const sum = (r, ks) => ks.reduce((a, k) => a + Number(r[k]), 0);
const MEASURES = [
    ['sup_atk', "supports' seconds attacking a hero", r => sum(r, ['atk_p4', 'atk_p5'])],
    ['atk_p4', '  pos 4', r => Number(r.atk_p4)],
    ['atk_p5', '  pos 5', r => Number(r.atk_p5)],
    ['core_atk', "cores' seconds attacking a hero", r => sum(r, ['atk_p1', 'atk_p2', 'atk_p3'])],
    ['hp', 'HP their heroes lost to heroes', r => (r.hp === null ? NaN : Number(r.hp))],
    ['hp_top', '  in top', r => (r.hp === null ? NaN : Number(r.hp_top))],
    ['hp_mid', '  in mid', r => (r.hp === null ? NaN : Number(r.hp_mid))],
    ['hp_bot', '  in bot', r => (r.hp === null ? NaN : Number(r.hp_bot))],
    ['hp_away', '  away from the lanes', r => (r.hp === null ? NaN : Number(r.hp_away))],
    ['ka', 'kill attempts', r => Number(r.ka)],
    ['ka_sup', '  a support took part', r => Number(r.ka_sup)],
    ['ka_core', '  a core took part', r => Number(r.ka_core)],
    ['ka_killed', '  killed', r => Number(r.ka_killed)],
    ['kills', 'kills (the counter)', r => Number(r.kills)],
];
// What the row won (query columns nw .. lh_p5, and lane_gold from gold.js): NULL where a game logs no such snapshot.
const num = k => r => (r[k] === null || r[k] === undefined ? NaN : Number(r[k]));
const GAIN = [
    ['nw', 'net worth', num('nw')],
    ['lh', 'last hits', num('lh')],
    ['dn', 'denies', num('dn')],
    ['deaths', 'deaths', num('deaths')],
    { key: 'nw_lead', name: 'net worth lead', pair: (t, o) => num('nw')(t) - num('nw')(o) },
    ...[1, 2, 3, 4, 5].flatMap(p => [[`nw_p${p}`, `  net worth, pos ${p}`, num(`nw_p${p}`)]]),
    ...[1, 2, 3, 4, 5].flatMap(p => [[`lh_p${p}`, `  last hits, pos ${p}`, num(`lh_p${p}`)]]),
    ...[1, 2, 3, 4, 5].flatMap(p => [[`deaths_p${p}`, `  deaths, pos ${p}`, num(`deaths_p${p}`)]]),
    ['lane_gold', 'gold from lane creeps', num('lane_gold')],
    // With --towers (query tower_damage): what the team did to the other team's towers over [--from, --to), not a total.
    ['tw_lost', 'enemy tower HP lost', num('tw_lost')],
    ['tw_near', '  with a hero of the team near', num('tw_near')],
    ['tw_fallen', 'enemy towers fallen', num('tw_fallen')],
];
const OPTIONAL = { lane_gold: 'lane_gold', tw_lost: 'tw_lost', tw_near: 'tw_lost', tw_fallen: 'tw_lost' };
/** GAIN less the measures no test row carries (lane_gold under --no-gold, the tower rows without --towers). */
const gainFor = tests => GAIN.filter(m => !Array.isArray(m) || !OPTIONAL[m[0]] || tests.some(r => r && r[OPTIONAL[m[0]]] !== undefined));

/** `a=b,c=d` into { a: 'b', c: 'd' }. */
function mapOpt(s) {
    const out = {};
    for (const part of String(s || '').split(',').filter(Boolean)) {
        const m = part.match(/^([^=]+)=(.+)$/);
        if (!m) throw new Error(`${part}: expected run=value`);
        out[m[1]] = m[2];
    }
    return out;
}

/**
 * The pairs of the rows: [{ on, off, offs, seat, onRows: {test, opp}, offRows: {test, opp}, offPool: [{test, opp}] }].
 * rows: pressure_games rows. o: { arm (null: every arm but the reference), ref (an arm or a list of arms), minRefs (default
 * the number of reference arms less one, at least 1), group: {run: group}, rep: {run: shift} }. off and offRows are the
 * first reference game's; offPool holds every reference game of the cell. A cell with some reference games but fewer than
 * minRefs is counted in `dropped`, one with none is in `unpaired`. Returns { pairs, unpaired, dropped }.
 */
function pairUp(rows, o) {
    const refArms = [].concat(o.ref);
    const minRefs = o.minRefs ?? Math.max(1, refArms.length - 1);
    const games = new Map();
    for (const r of rows) {
        if (!games.has(r.file)) games.set(r.file, { file: r.file, batch: r.batch, lineup: r.lineup, arm: r.arm, seat: r.seat_team, rep: r.rep, teams: {} });
        games.get(r.file).teams[r.team] = r;
    }
    const key = (g, seat) => `${o.group[g.batch] || g.batch}|${g.lineup}|${seat ?? '-'}|${Number(g.rep) + Number(o.rep[g.batch] || 0)}`;
    const refs = new Map(refArms.map(a => [a, new Map()]));
    for (const g of games.values()) if (refs.has(g.arm)) {
        const m = refs.get(g.arm);
        const k = key(g, g.seat);
        if (m.has(k)) throw new Error(`two ${g.arm} games share ${k}: ${m.get(k).file} and ${g.file}`);
        m.set(k, g);
    }
    const pairs = [];
    const unpaired = [];
    const dropped = [];
    const used = new Set();
    for (const g of games.values()) {
        if (refs.has(g.arm) || (o.arm && g.arm !== o.arm) || g.seat === null) continue;
        const offs = refArms.map(a => refs.get(a).get(key(g, g.seat)) || refs.get(a).get(key(g, null))).filter(Boolean);
        if (!offs.length) { unpaired.push(g.file); continue; }
        if (offs.length < minRefs) { dropped.push(g.file); continue; }
        // A reference with no seat is the reference of both seats.
        for (const off of offs) {
            const both = `${off.file}|${g.arm}|${g.seat}`;
            if (used.has(both)) throw new Error(`${off.file} pairs twice with arm ${g.arm} on one seat: name the arm (--arm) or the group`);
            used.add(both);
        }
        const other = 5 - g.seat;
        const sides = off => ({ test: off.teams[g.seat], opp: off.teams[other] });
        pairs.push({
            on: g.file, off: offs[0].file, offs: offs.map(x => x.file), arm: g.arm, seat: g.seat,
            onRows: { test: g.teams[g.seat], opp: g.teams[other] }, offRows: sides(offs[0]), offPool: offs.map(sides),
        });
    }
    return { pairs, unpaired, dropped };
}

/** Mean, 95% t half-width and pairs up of a list of paired differences (NaN entries dropped). */
function paired(xs) {
    const v = xs.filter(x => Number.isFinite(x));
    const n = v.length;
    const mean = n ? v.reduce((a, b) => a + b, 0) / n : NaN;
    const sd = n > 1 ? Math.sqrt(v.reduce((a, b) => a + (b - mean) ** 2, 0) / (n - 1)) : NaN;
    return { n, mean, ci: n > 1 ? t975(n - 1) * sd / Math.sqrt(n) : NaN, up: v.filter(x => x > 0).length, down: v.filter(x => x < 0).length };
}

/** The read as data: per arm, the measure rows by cell (Radiant, Dire, pooled test side; pooled other side), and the tripwire. */
function summarise(pairs, bar = BAR, ref = 'off') {
    const arms = [...new Set(pairs.map(p => p.arm))].sort();
    return arms.map(arm => {
        const ps = pairs.filter(p => p.arm === arm);
        const cells = { rad: ps.filter(p => p.seat === 2), dire: ps.filter(p => p.seat === 3), test: ps, opp: ps };
        const mean = xs => { const v = xs.filter(Number.isFinite); return v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN; };
        const read = m => {
            const [key, name, f] = Array.isArray(m) ? m : [m.key, m.name];
            const out = { key, name };
            for (const [cell, cps] of Object.entries(cells)) {
                const side = cell === 'opp' ? 'opp' : 'test';
                // A pair measure (the lead) reads both teams of a game and has no other-side cell.
                const val = rs => (m.pair ? (side === 'test' && rs.test && rs.opp ? m.pair(rs.test, rs.opp) : NaN) : rs[side] ? f(rs[side]) : NaN);
                // A reference game with no value for the measure leaves that game out of the cell's mean.
                const refVal = p => mean(p.offPool.map(val));
                const d = paired(cps.map(p => val(p.onRows) - refVal(p)));
                out[cell] = { ...d, ref: mean(cps.map(refVal)) };
            }
            return out;
        };
        const rows = MEASURES.map(read);
        const gain = gainFor(ps.map(p => p.onRows.test)).map(read);
        const sup = rows.find(r => r.key === 'sup_atk').test;
        const share = sup.ref > 0 ? (sup.ref + sup.mean) / sup.ref : NaN;
        const tripwire = ref === 'off' ? { share, bar, tripped: share < bar, thin: ps.length < THIN } : null;
        return { arm, pairs: ps.length, rad: cells.rad.length, dire: cells.dire.length, rows, gain, tripwire };
    });
}

const f0 = x => (Number.isFinite(x) ? (Math.abs(x) >= 10 ? x.toFixed(0) : x.toFixed(1)) : '-');
const cellText = c => (c.n ? `${c.mean >= 0 ? '+' : ''}${f0(c.mean)} ± ${f0(c.ci)}${Math.abs(c.mean) > c.ci ? ' *' : ''} (${c.up}/${c.n})` : '-');

function text(arms, o) {
    const out = [`${o.runs.join(',')}: on minus off a team-game, ${o.from} to ${o.to} s; ± is the 95% t interval of the paired differences, `
        + `* marks one that excludes 0, (k/n) the pairs up; ref is the reference arm's mean`];
    if (o.ref.includes(',')) {
        out[0] += ` (the mean of the reference arms' games in the cell)`;
        out.push(`reference arms ${o.ref}, a cell needing ${o.minRefs} of ${o.ref.split(',').length}: ${o.dropped ?? 0} cells dropped for too few`);
    }
    for (const a of arms) {
        out.push('', `arm ${a.arm} against ${o.ref}: ${a.pairs} pairs (Radiant ${a.rad}, Dire ${a.dire})`);
        const lines = [['measure', 'test Radiant', 'test Dire', 'test pooled', 'ref', 'other side pooled', 'ref']];
        const block = [...a.rows, { gain: true }, ...a.gain];
        for (const r of block) if (r.gain) lines.push(['gain', '', '', '', '', '', '']); else lines.push([r.name, cellText(r.rad), cellText(r.dire), cellText(r.test), f0(r.test.ref), cellText(r.opp), f0(r.opp.ref)]);
        const w = lines[0].map((_, i) => Math.max(...lines.map(l => l[i].length)));
        for (const l of lines) out.push(l.map((c, i) => (i === 0 ? c.padEnd(w[i]) : c.padStart(w[i]))).join(' | '));
        const t = a.tripwire;
        if (!t) out.push(`tripwire: not read (the reference is ${o.ref}, not off)`);
        else out.push(`tripwire: the supports keep ${Number.isFinite(t.share) ? t.share.toFixed(2) : '-'} of the reference's seconds attacking a hero `
            + `(bar ${t.bar}): ${t.tripped ? 'TRIPPED' : 'pass'}${t.thin ? ` (thin: ${a.pairs} pairs, under ${THIN})` : ''}`);
    }
    return out.join('\n');
}

/**
 * The units of a within-game read: [{ key, arm, games: [{ file, seat, test, opp }] }], one per arm, group, lineup and rep,
 * holding that cell's Radiant-seat and Dire-seat games. A cell with one seat only is in `oneSeat` and not in `units`: Radiant
 * out-attacks and out-farms Dire whoever plays it, and only the two seats together cancel that. o: { arm (null: every arm
 * with a seat), group, rep } as pairUp's.
 */
function withinUnits(rows, o) {
    const games = new Map();
    for (const r of rows) {
        if (r.seat_team === null || r.seat_team === undefined || (o.arm && r.arm !== o.arm)) continue;
        if (!games.has(r.file)) games.set(r.file, { file: r.file, batch: r.batch, lineup: r.lineup, arm: r.arm, seat: r.seat_team, rep: r.rep, teams: {} });
        games.get(r.file).teams[r.team] = r;
    }
    const cells = new Map();
    for (const g of games.values()) {
        const key = `${g.arm}|${o.group[g.batch] || g.batch}|${g.lineup}|${Number(g.rep) + Number(o.rep[g.batch] || 0)}`;
        if (!cells.has(key)) cells.set(key, { key, arm: g.arm, games: [] });
        const cell = cells.get(key);
        if (cell.games.some(x => x.seat === g.seat)) throw new Error(`two games share ${key} on seat ${g.seat}: ${cell.games.find(x => x.seat === g.seat).file} and ${g.file}`);
        cell.games.push({ file: g.file, seat: g.seat, test: g.teams[g.seat], opp: g.teams[5 - g.seat] });
    }
    const all = [...cells.values()];
    return { units: all.filter(u => u.games.length === 2), oneSeat: all.filter(u => u.games.length !== 2).map(u => u.games[0].file) };
}

/**
 * The within-game read as data: per arm, each measure's test side less the other side of the same game, averaged over the
 * unit's two games, with the t interval over units; `test` and `stock` are the two sides' means and `ratio` test over stock.
 * A pair measure (the lead) is left out: the net worth row here is the lead. A unit with no value in either game drops out
 * of that measure only.
 */
function summariseWithin(units) {
    const mean = xs => { const v = xs.filter(Number.isFinite); return v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN; };
    return [...new Set(units.map(u => u.arm))].sort().map(arm => {
        const us = units.filter(u => u.arm === arm);
        const read = ([key, name, f]) => {
            const side = s => us.map(u => mean(u.games.map(g => (g[s] ? f(g[s]) : NaN))));
            const test = side('test');
            const stock = side('opp');
            const both = test.map((t, i) => Number.isFinite(t) && Number.isFinite(stock[i]));
            const t = mean(test.filter((_, i) => both[i]));
            const s = mean(stock.filter((_, i) => both[i]));
            return { key, name, ...paired(test.map((x, i) => (both[i] ? x - stock[i] : NaN))), test: t, stock: s, ratio: s > 0 ? t / s : NaN };
        };
        const measures = [...MEASURES, ...gainFor(us.flatMap(u => u.games.map(g => g.test))).filter(Array.isArray)];
        return { arm, units: us.length, rows: measures.map(read) };
    });
}

function textWithin(arms, o) {
    const out = [`${o.runs.join(',')}: the test side less the other side of the same game, ${o.from} to ${o.to} s, a unit being a lineup and rep's `
        + `Radiant-seat and Dire-seat games; ± is the 95% t interval over units, * marks one that excludes 0, (k/n) the units up`];
    if (o.oneSeat) out.push(`${o.oneSeat} cells with one seat only are left out`);
    for (const a of arms) {
        out.push('', `arm ${a.arm}: ${a.units} units`);
        const lines = [['measure', 'test less stock', 'test', 'stock', 'test over stock']];
        for (const r of a.rows) lines.push([r.name, cellText(r), f0(r.test), f0(r.stock), Number.isFinite(r.ratio) ? r.ratio.toFixed(2) : '-']);
        const w = lines[0].map((_, i) => Math.max(...lines.map(l => l[i].length)));
        for (const l of lines) out.push(l.map((c, i) => (i === 0 ? c.padEnd(w[i]) : c.padStart(w[i]))).join(' | '));
    }
    return out.join('\n');
}

/** Sets lane_gold on each row: the team's gold from lane creeps to `at` by gold.js's ledger; null for a game it skips. */
function addLaneGold(store, rows, at) {
    for (const game of new Set(rows.map(r => r.game_id))) {
        const a = gold.analyseGame(store, { game_id: game }, at);
        for (const r of rows.filter(x => x.game_id === game)) {
            r.lane_gold = a.skip ? null : a.heroes.filter(h => h.hero.team === r.team).reduce((s, h) => s + h.rec.lines.lane_creep, 0);
        }
    }
}

/** Reads the runs from the store, one run at a time: `like` names the run's files, so hero_sec is filled for them first. */
/** Sets tw_lost, tw_near and tw_fallen on each team row from query tower_damage (its team is the attacker, as here). */
function addTowers(store, rows, run, o) {
    const by = new Map(store.query(TOWER_SQL, { like: `%-${run}_%`, batch: run, from: o.from, until: o.to }).map(t => [`${t.file}|${t.team}`, t]));
    for (const r of rows) {
        const t = by.get(`${r.file}|${r.team}`);
        r.tw_lost = t ? t.hp_lost : null;
        r.tw_near = t ? t.hp_near : null;
        r.tw_fallen = t ? t.fallen : null;
    }
}

function read(store, runs, o) {
    const rows = [];
    for (const run of runs) {
        const got = store.query(SQL, { like: `%-${run}_%`, batch: run, from: o.from, to: o.to });
        if (!got.length) throw new Error(`no games of ${run} (an exact run name: base1 is not h2hbase1)`);
        if (o.gold !== false) addLaneGold(store, got, o.to);
        if (o.towers) addTowers(store, got, run, o);
        rows.push(...got);
    }
    return rows;
}

if (require.main === module) {
    const argv = process.argv.slice(2);
    const opt = (k, d) => (argv.includes(`--${k}`) ? argv[argv.indexOf(`--${k}`) + 1] : d);
    const valued = ['--db', '--arm', '--ref', '--from', '--to', '--group', '--rep', '--bar', '--min-refs'];
    const runs = argv.filter((a, i) => !a.startsWith('--') && !valued.includes(argv[i - 1])).flatMap(a => a.split(','));
    if (!runs.length || argv.includes('--help')) {
        console.log(fs.readFileSync(__filename, 'utf8').split('\n').filter(l => l.startsWith('//')).map(l => l.slice(3)).join('\n'));
        process.exit(runs.length ? 0 : 2);
    }
    const ref = opt('ref', 'off');
    const nRefs = ref.split(',').length;
    const o = {
        runs, arm: opt('arm', null), ref, minRefs: Number(opt('min-refs', Math.max(1, nRefs - 1))), from: Number(opt('from', 0)), to: Number(opt('to', 600)),
        group: mapOpt(opt('group')), rep: mapOpt(opt('rep')), bar: Number(opt('bar', BAR)), gold: !argv.includes('--no-gold'),
        towers: argv.includes('--towers'),
    };
    const store = new Store(opt('db', DB));
    if (!argv.includes('--no-ingest')) for (const f of store.ingestAll([LOGS, JOBS].filter(d => fs.existsSync(d))).failed) console.error(`not ingested: ${f.file}: ${f.error}`);
    if (argv.includes('--within')) {
        const { units, oneSeat } = withinUnits(read(store, runs, o), o);
        if (!units.length) { console.error('no unit with both seats'); process.exit(1); }
        const within = summariseWithin(units);
        console.log(argv.includes('--json') ? JSON.stringify({ arms: within, oneSeat }, null, 1) : textWithin(within, { ...o, oneSeat: oneSeat.length }));
        process.exit(0);
    }
    const { pairs, unpaired, dropped } = pairUp(read(store, runs, o), { ...o, ref: ref.split(',') });
    o.dropped = dropped.length;
    if (unpaired.length) console.error(`${unpaired.length} games with no ${o.ref} game to pair: ${unpaired.map(f => path.basename(f)).join(', ')}`);
    const arms = summarise(pairs, o.bar, o.ref);
    if (!arms.length) { console.error('no pairs'); process.exit(1); }
    console.log(argv.includes('--json') ? JSON.stringify({ arms, pairs: pairs.map(({ on, off, arm, seat }) => ({ on, off, arm, seat })) }, null, 1) : text(arms, o));
    process.exit(arms.some(a => a.tripwire && a.tripwire.tripped) ? 4 : 0);
}

module.exports = { pairUp, paired, summarise, text, withinUnits, summariseWithin, textWithin, mapOpt, MEASURES, GAIN, BAR, THIN };
