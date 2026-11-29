#!/usr/bin/env node
'use strict';
// A cut world (tests/humaniser/fixture_drivers/cut_world.lua) for one hero at one second of a replayed game, so the bot's real danger read
// (Danger.At, fixture driver danger_at.lua) runs on a replay frame.
//   node replay_world.js --db <replay store> --game <game_id | label> --pid P --t SECONDS [--place X,Y] [--secs N] [--world]
//       prints the danger parts (--world: the world table) for hero P at game second T. The store is opened read only.
// The replay holds what the world needs except these, which are proxies (each stated in the report of the slice):
//   e3/e6 of an enemy hero: damage_proxy.js. Its range and speed: the hero's base values (no items, no buffs); hull 24.
//   towers: the map's fixed tower spots (map_towers.json), every one standing. A replay holds no tower death row.
//   IsLocationVisible: the team's own heroes (1800 by day, 800 by night; a day is 5 min from 0:00) and lane creeps (800), alive that
//     second, as discs: no terrain, no wards, no buildings. The visibility of an enemy hero itself is the replay's (hero_pos v2/v3).
//   an ally in retreat: no. Enemy heroes alive and never sighted by the team: `hn` (the read's `nos`).
const fs = require('fs');
const path = require('path');
const emit = process.emitWarning;
process.emitWarning = (w, ...a) => { if (!/SQLite/.test(String(w))) emit.call(process, w, ...a); };
const { DatabaseSync } = require('node:sqlite');
const { estimate, statsAt, physMult, heroKey } = require('./damage_proxy');

const TOWERS = JSON.parse(fs.readFileSync(path.join(__dirname, 'map_towers.json'), 'utf8'));
const HULL = 24;
const SIGHT = { hero: [1800, 800], creep: 800 };
// The enemy base a team pushes towards, for ordering creeps along a lane: the midpoint of the enemy's two last towers.
const BASE = {};
for (const team of [2, 3]) {
    const t = TOWERS[team === 2 ? 3 : 2].filter(x => x.i === 9 || x.i === 10);
    BASE[team] = { x: (t[0].x + t[1].x) / 2, y: (t[0].y + t[1].y) / 2 };
}
const LANES = ['top', 'mid', 'bot'];
const other = team => (team === 2 ? 3 : 2);

function openStore(file) {
    return new DatabaseSync(file, { readOnly: true });
}

/** A game's id from an id or a label (`pro_<match id>`) or a log file's basename. */
function gameIdOf(db, game) {
    if (/^\d+$/.test(String(game))) return Number(game);
    const row = db.prepare('SELECT game_id FROM games WHERE label = ? OR file LIKE ? ORDER BY game DESC LIMIT 1').get(game, `%${game}%`);
    if (!row) throw new Error(`no game ${game}`);
    return row.game_id;
}

/**
 * One game's rows up to `until` seconds, in memory: each hero's positions (`pos[pid]`, columns as arrays, 5 Hz while alive), its casts,
 * each team's lane creeps per second, the front of each team's creeps per lane per second, and each hero's last sighting by each team.
 */
function loadGame(db, gameId, until) {
    const heroes = new Map();
    for (const r of db.prepare('SELECT pid, hero, team, lane, pos, swap FROM rp_hero WHERE game_id = ?').all(gameId)) heroes.set(r.pid, { pid: r.pid, hero: heroKey(r.hero), team: r.team, lane: r.lane, pos: r.pos, swap: r.swap });
    if (!heroes.size) for (const r of db.prepare('SELECT pid, hero, team, pos FROM ev_bot WHERE game_id = ? GROUP BY pid').all(gameId)) heroes.set(r.pid, { pid: r.pid, hero: heroKey(r.hero), team: r.team, lane: null, pos: r.pos, swap: 0 });
    const pos = new Map();
    for (const pid of heroes.keys()) pos.set(pid, { t: [], x: [], y: [], hp: [], mhp: [], mana: [], lvl: [], v: { 2: [], 3: [] } });
    const hp = db.prepare('SELECT pid, t, x, y, hp, maxhp, mana, lvl, v2, v3 FROM hero_pos WHERE game_id = ? AND t <= ? ORDER BY pid, t');
    hp.setReturnArrays?.(true);
    for (const r of hp.all(gameId, until)) {
        const p = pos.get(r[0]);
        if (!p) continue;
        p.t.push(r[1]); p.x.push(r[2]); p.y.push(r[3]); p.hp.push(r[4]); p.mhp.push(r[5]); p.mana.push(r[6]); p.lvl.push(r[7]);
        p.v[2].push(r[8]); p.v[3].push(r[9]);
    }
    // The last row at or before each row that its team saw: the sighting an unseen hero has.
    for (const p of pos.values()) for (const team of [2, 3]) {
        const last = new Int32Array(p.t.length);
        let at = -1;
        for (let i = 0; i < p.t.length; i++) { if (p.v[team][i]) at = i; last[i] = at; }
        p.v[team] = { seen: p.v[team], last };
    }
    const casts = new Map();
    for (const pid of heroes.keys()) casts.set(pid, []);
    const cs = db.prepare('SELECT pid, t, inf, lvl FROM hero_cast WHERE game_id = ? AND t <= ? ORDER BY t');
    cs.setReturnArrays?.(true);
    for (const r of cs.all(gameId, until)) casts.get(r[0])?.push([r[1], r[2], r[3]]);

    const n = Math.floor(until) + 2;
    const creeps = Array.from({ length: n }, () => []);
    const up = db.prepare(`SELECT p.t, p.x, p.y, u.team, u.lane, p.uid FROM unit_pos p JOIN rp_unit u ON u.game_id = p.game_id AND u.uid = p.uid
        WHERE p.game_id = ? AND u.kind = 'lane' AND p.t <= ?`);
    up.setReturnArrays?.(true);
    for (const r of up.all(gameId, until)) { const s = Math.floor(r[0]); if (s >= 0 && s < n) creeps[s].push([r[1], r[2], r[3], r[4], r[5]]); }
    // front[s][team][lane] = the creep of the team nearest the enemy base: [x, y, distance to that base]
    const front = creeps.map(list => {
        const f = { 2: {}, 3: {} };
        for (const [x, y, team, lane] of list) {
            if (!LANES.includes(lane)) continue;
            const b = BASE[team];
            const d = Math.hypot(x - b.x, y - b.y);
            const cur = f[team][lane];
            if (!cur || d < cur[2]) f[team][lane] = [x, y, d];
        }
        return f;
    });
    return { gameId, until, heroes, pos, casts, creeps, front };
}

/** The last row index of `p` at or before `t`, or -1. */
function rowAt(p, t) {
    let lo = 0, hi = p.t.length - 1, at = -1;
    while (lo <= hi) {
        const mid = (lo + hi) >> 1;
        if (p.t[mid] <= t) { at = mid; lo = mid + 1; } else hi = mid - 1;
    }
    return at;
}

/** A hero's row at `t`, or undefined when it has none in the 0.6 s before (dead, or before it spawned). */
function stateAt(G, pid, t) {
    const p = G.pos.get(pid);
    const i = p && rowAt(p, t);
    if (!p || i < 0 || t - p.t[i] > 0.6) return undefined;
    return { p, i, x: p.x[i], y: p.y[i], hp: p.hp[i], mhp: p.mhp[i], mana: p.mana[i], lvl: p.lvl[i] };
}

function castsBefore(G, pid, t) {
    const list = G.casts.get(pid) || [];
    const out = [];
    for (const c of list) { if (c[0] > t) break; out.push(c); }
    return out;
}

/** The proxy's damage of hero `ePid` on hero `tPid` over `window` seconds at `t` (undefined when either has no row). */
function damageOn(G, ePid, tPid, t, window) {
    const e = G.heroes.get(ePid), tg = G.heroes.get(tPid);
    const es = stateAt(G, ePid, t), ts = stateAt(G, tPid, t);
    if (!e || !tg || !es || !ts) return undefined;
    return estimate({ hero: e.hero, lvl: es.lvl, mana: es.mana, casts: castsBefore(G, ePid, t), now: t }, { hero: tg.hero, lvl: ts.lvl }, window);
}

/** The pids with no state at `t` that the team never saw by then are `hn` (alive: they have a row within 0.6 s). */
function worldAt(G, pid, t, opts = {}) {
    const me = G.heroes.get(pid);
    const bot = stateAt(G, pid, t);
    if (!me || !bot) return undefined;
    const team = me.team;
    const botStats = statsAt(me.hero, bot.lvl);
    const target = { hero: me.hero, lvl: bot.lvl };
    const he = [], hu = [], ha = [], hn = [];
    const sight = [];
    const r = (t % 600) < 300 ? SIGHT.hero[0] : SIGHT.hero[1];
    for (const h of G.heroes.values()) {
        const s = stateAt(G, h.pid, t);
        if (!s) continue;
        const st = statsAt(h.hero, s.lvl);
        if (h.team === team) {
            sight.push([s.x, s.y, r]);
            if (h.pid !== pid) ha.push({ pid: h.pid, x: s.x, y: s.y, range: st.range, hull: HULL, speed: st.ms, ret: 0 });
            continue;
        }
        const v = s.p.v[team];
        if (v.seen[s.i]) {
            const att = { hero: h.hero, lvl: s.lvl, mana: s.mana, casts: castsBefore(G, h.pid, t), now: t };
            he.push({ pid: h.pid, x: s.x, y: s.y, hp: s.hp, range: st.range, hull: HULL, speed: st.ms, atk: 0, eng: 0,
                e3: Math.round(estimate(att, target, 3)), e6: Math.round(estimate(att, target, 6)), ill: 0 });
        } else if (v.last[s.i] >= 0) {
            const j = v.last[s.i];
            hu.push({ pid: h.pid, x: s.p.x[j], y: s.p.y[j], tss: Math.round((t - s.p.t[j]) * 10) / 10, sp: st.ms });
        } else hn.push(h.pid);
    }
    for (const [x, y, tm2] of G.creeps[Math.min(G.creeps.length - 1, Math.floor(t))] || []) if (tm2 === team) sight.push([x, y, SIGHT.creep]);
    const towers = [];
    // `towersNear`: only the enemy towers that can matter to a read at a place (the danger parts read whether the place is in one's reach)
    const tn = opts.towersNear;
    for (const tt of [2, 3]) for (const k of TOWERS[tt]) {
        if (tn && (tt === team || Math.hypot(k.x - tn.x, k.y - tn.y) > 2500)) continue;
        towers.push({ team: tt, i: k.i, x: k.x, y: k.y, range: k.range, hull: k.hull, tgt: '-' });
    }
    const near = opts.sightNear;
    const world = {
        t, team, pid, ours: {},
        bot: { x: bot.x, y: bot.y, hp: bot.hp, mhp: bot.mhp, range: botStats.range, hull: HULL, speed: botStats.ms, esc: 0, prs: 0, arm: Math.round(1000 * physMult(botStats.armor)) },
        ce: [], ca: [], he, hu, ha, hn, towers,
        sight: near ? sight.filter(d => Math.hypot(d[0] - near.x, d[1] - near.y) <= d[2] + 1500) : sight,
    };
    return world;
}

module.exports = { openStore, gameIdOf, loadGame, worldAt, damageOn, stateAt, rowAt, castsBefore, BASE, TOWERS, LANES, other, HULL };

if (require.main === module) {
    const argv = process.argv.slice(2);
    const opt = k => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : undefined; };
    if (!opt('--db') || !opt('--game') || opt('--pid') === undefined || opt('--t') === undefined) {
        console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(2, 5).map(l => l.replace(/^\/\/ ?/, '')).join('\n'));
        process.exit(1);
    }
    const db = openStore(opt('--db'));
    const gid = gameIdOf(db, opt('--game'));
    const t = Number(opt('--t'));
    const G = loadGame(db, gid, t + 5);
    const pid = Number(opt('--pid'));
    const w = worldAt(G, pid, t);
    if (!w) { console.error('hero not alive at that second'); process.exit(1); }
    const [px, py] = opt('--place') ? opt('--place').split(',').map(Number) : [w.bot.x, w.bot.y];
    w.place = { x: px, y: py };
    if (opt('--secs')) w.secs = Number(opt('--secs'));
    if (argv.includes('--world')) console.log(JSON.stringify(w));
    else console.log(JSON.stringify(require('./cut').replay('danger_at', w).parts));
}
