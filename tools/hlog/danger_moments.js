#!/usr/bin/env node
'use strict';
// The danger read on walk-ins of replayed games (proposal 2026-11-30-pro-replays.md s6): every time a core hero attacks a target that stands
// past its own team's lane creep front, Danger.At's parts at the place it stood, beside what happened to it there.
//   node danger_moments.js --db <replay store> [--games pro | ours | <label>,<label>...] [--out moments.ndjson] [--until 600]
//       [--past 300] [--max-secs 12] [--no-summary]
//   --games pro: every game with an rp_hero row that is not `swap`, hero rows from `rp_hero` (pos 1-3 are the cores);
//   --games ours: the games of recorded logs in the store (ev_bot: pos 1-3 of the team whose bots ran with ArbiterDrive on).
// A walk-in (pro: `basis order`): a hero_order type 4 (attack target) by a core before --until whose target, an enemy lane creep or an enemy
//   hero, stands more than --past units past the team's front: the front is the team's lane creep nearest the enemy base (map_towers.json's last
//   two towers) in the lane whose front is nearest the target, each second (replay_world.js). A hero's orders while the walk-in lasts are one moment.
//   The place is where the hero stood when its next hit landed (within 10 s of the order, or no moment); the window is the seconds from that hit it
//   stayed ahead of that front (at most --max-secs). Danger.At is asked at the order's second for the walk from there to the place.
// Ours (`basis hit`, no orders in a recorded bot game): a hit of a core on an enemy lane creep; the target is not known, so its place is the hero's
//   plus its attack range towards the enemy base, and it is a walk-in when that is past the front by --past.
// Controls: the same hero's seconds within 300 of its front with no walk-in within 3 s, as many as it has moments, evenly spaced; the window is 4 s.
// Outcome: HP lost to enemy heroes in the window (unit_hit, as a share of max HP) and a death within 5 s after it. Harmed: over 15% or a death.
const fs = require('fs');
const os = require('os');
const { performance } = require('perf_hooks');
const { Worker, isMainThread, parentPort, workerData } = require('worker_threads');
const { openStore, loadGame, worldAt, stateAt, BASE, LANES } = require('./replay_world');
const { replay } = require('./cut');
const { statsAt } = require('./damage_proxy');

const argv = process.argv.slice(2);
const opt = (k, d) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : d; };
const UNTIL = Number(opt('--until', 600));
const PAST = Number(opt('--past', 300));
const MAX_SECS = Number(opt('--max-secs', 12));
const CTRL_NEAR = 300, CTRL_SECS = 4, HARM = 0.15, DEATH_AFTER = 5, HIT_WITHIN = 10;
const other = team => (team === 2 ? 3 : 2);

/** The front of `team` nearest to (x, y) at second s: [x, y, distance to the enemy base] or undefined. */
function frontNear(G, team, s, x, y) {
    const f = G.front[Math.min(G.front.length - 1, Math.max(0, Math.floor(s)))]?.[team];
    let best, bd = Infinity;
    for (const lane of LANES) {
        const c = f?.[lane];
        if (!c) continue;
        const d = Math.hypot(c[0] - x, c[1] - y);
        if (d < bd) { bd = d; best = c; }
    }
    return best && { x: best[0], y: best[1], d: best[2], gap: bd };
}

const dBase = (team, x, y) => Math.hypot(x - BASE[team].x, y - BASE[team].y);

function loadEvents(db, gid, until) {
    const hits = new Map(), taken = new Map(), orders = new Map();
    const h = db.prepare("SELECT t, ap, tk, tt, tp, dmg, ak FROM unit_hit WHERE game_id = ? AND t <= ? AND (ak = 'hero' OR tk = 'hero')");
    h.setReturnArrays?.(true);
    for (const [t, ap, tk, tt, tp, dmg, ak] of h.all(gid, until)) {
        if (ak === 'hero' && ap !== null) { if (!hits.has(ap)) hits.set(ap, []); hits.get(ap).push({ t, tk, tt, tp, dmg }); }
        if (tk === 'hero' && ak === 'hero' && tp !== null) { if (!taken.has(tp)) taken.set(tp, []); taken.get(tp).push({ t, dmg }); }
    }
    const o = db.prepare('SELECT t, pid, tp, tu FROM hero_order WHERE game_id = ? AND type = 4 AND t < ? ORDER BY t');
    o.setReturnArrays?.(true);
    for (const [t, pid, tp, tu] of o.all(gid, until)) { if (!orders.has(pid)) orders.set(pid, []); orders.get(pid).push({ t, tp, tu }); }
    const bld = db.prepare("SELECT MIN(t) AS t FROM hero_gain WHERE game_id = ? AND kind = 'gold' AND reason = 11").get(gid);
    return { hits, taken, orders, building: bld?.t ?? Infinity };
}

/** Death seconds of a hero: a gap of over a second in its 5 Hz rows. */
function deathsOf(G, pid) {
    const p = G.pos.get(pid), out = [];
    for (let i = 1; i < p.t.length; i++) if (p.t[i] - p.t[i - 1] > 1) out.push(p.t[i - 1]);
    if (p.t.length && p.t[p.t.length - 1] < G.until - 3) out.push(p.t[p.t.length - 1]);
    return out;
}

function targetPlace(G, order, team, pid) {
    const s = Math.floor(order.t);
    if (order.tp !== null && order.tp !== undefined) {
        const th = G.heroes.get(order.tp);
        const st = th && th.team !== team ? stateAt(G, order.tp, order.t) : undefined;
        return st && { x: st.x, y: st.y };
    }
    for (const c of G.creeps[Math.min(G.creeps.length - 1, s)] || []) if (c[4] === order.tu) return c[2] !== team ? { x: c[0], y: c[1] } : undefined;
    return undefined;
}

/** How long hero `pid` stays ahead of its front from `th`: the window's seconds. */
function windowFrom(G, pid, team, th) {
    let s = Math.ceil(th);
    for (; s < th + MAX_SECS; s++) {
        const st = stateAt(G, pid, s);
        if (!st) break;
        const f = frontNear(G, team, s, st.x, st.y);
        if (!f || dBase(team, st.x, st.y) >= f.d) break;
    }
    return Math.max(1, Math.min(MAX_SECS, s - th));
}

function walkIns(G, ev, pid, mode) {
    const team = G.heroes.get(pid).team, out = [];
    let busy = -1;
    const hits = ev.hits.get(pid) || [];
    const nextHit = t => { for (const h of hits) if (h.t >= t) return h; return undefined; };
    if (mode === 'pro') {
        for (const o of ev.orders.get(pid) || []) {
            if (o.t < busy || o.t < 31) continue;
            const tp = targetPlace(G, o, team, pid);
            if (!tp) continue;
            const f = frontNear(G, team, o.t, tp.x, tp.y);
            if (!f) continue;
            const past = f.d - dBase(team, tp.x, tp.y);
            if (past <= PAST) continue;
            const hit = nextHit(o.t);
            if (!hit || hit.t - o.t > HIT_WITHIN) continue;
            const at = stateAt(G, pid, hit.t);
            if (!at) continue;
            const secs = windowFrom(G, pid, team, hit.t);
            out.push({ t0: o.t, th: hit.t, secs, x: at.x, y: at.y, past });
            busy = hit.t + secs;
        }
    } else {
        for (const h of hits) {
            if (h.t < busy || h.t < 31 || h.t >= UNTIL || h.tk !== 'lane' || h.tt === team) continue;
            const st = stateAt(G, pid, h.t);
            if (!st) continue;
            const f = frontNear(G, team, h.t, st.x, st.y);
            if (!f) continue;
            const past = f.d - (dBase(team, st.x, st.y) - G.range.get(pid));
            if (past <= PAST) continue;
            const secs = windowFrom(G, pid, team, h.t);
            out.push({ t0: h.t, th: h.t, secs, x: st.x, y: st.y, past });
            busy = h.t + secs;
        }
    }
    return out;
}

function controlsFor(G, pid, count, walk) {
    const team = G.heroes.get(pid).team, cands = [];
    for (let s = 31; s < UNTIL; s++) {
        const st = stateAt(G, pid, s);
        if (!st) continue;
        const f = frontNear(G, team, s, st.x, st.y);
        if (!f || f.gap > CTRL_NEAR) continue;
        if (walk.some(w => s >= w.t0 - 3 && s <= w.th + w.secs + 3)) continue;
        cands.push(s);
    }
    const out = [], n = Math.min(count, cands.length);
    for (let i = 0; i < n; i++) {
        const s = cands[Math.floor((i + 0.5) * cands.length / n)];
        const st = stateAt(G, pid, s);
        out.push({ t0: s, th: s, secs: CTRL_SECS, x: st.x, y: st.y, past: 0 });
    }
    return out;
}

function outcome(G, ev, pid, deaths, m) {
    const st = stateAt(G, pid, m.t0);
    let lost = 0;
    for (const h of ev.taken.get(pid) || []) if (h.t > m.th && h.t <= m.th + m.secs) lost += h.dmg;
    let pressed = 0;
    for (const h of ev.taken.get(pid) || []) if (h.t > m.t0 - 3 && h.t <= m.t0) { pressed = 1; break; }
    const died = deaths.some(d => d > m.th && d <= m.th + m.secs + DEATH_AFTER) ? 1 : 0;
    const frac = lost / Math.max(1, st.mhp);
    return { lost: Math.round(frac * 1000) / 1000, died, harmed: frac > HARM || died ? 1 : 0, pressed };
}

function partsRow(parts) {
    const reach = parts.reach, away = parts.away;
    return {
        dn: parts.dn, dbu: Math.round(parts.dbu * 1000) / 1000, dal: parts.dal, dtw: parts.dtw, nos: parts.nos,
        exp_sum: Math.round(reach.reduce((a, r) => a + r.exp, 0) * 10) / 10, exp_max: Math.round(Math.max(0, ...reach.map(r => r.exp)) * 10) / 10,
        dmg_max: Math.round(Math.max(0, ...reach.map(r => r.dmg))), away: away.length,
        away_tss_min: away.length ? Math.round(Math.min(...away.map(a => a.tss)) * 10) / 10 : null,
        away_dist_min: away.length ? Math.round(Math.min(...away.map(a => a.dist))) : null,
        away_near: away.filter(a => a.tss <= 10 && a.dist <= 2000).length,
    };
}

function gamesOf(db, which) {
    if (which === 'ours') return db.prepare("SELECT g.game_id, g.file AS label FROM games g WHERE g.bots > 0 AND g.game_id IN (SELECT game_id FROM rp_game) AND g.game_id NOT IN (SELECT game_id FROM rp_hero) AND g.game = (SELECT MAX(game) FROM games g2 WHERE g2.file = g.file) ORDER BY g.game_id").all().map(r => ({ ...r, label: r.label.split('/').pop().replace(/\.log$/, '') }));
    const rows = db.prepare("SELECT game_id, label FROM games WHERE label LIKE 'pro\\_%' ESCAPE '\\' AND game_id IN (SELECT game_id FROM rp_hero) AND game_id NOT IN (SELECT game_id FROM rp_hero WHERE swap = 1) ORDER BY game_id").all();
    return which === 'pro' ? rows : rows.filter(r => which.split(',').includes(r.label));
}

function processGame(db, g, mode, tm) {
    const rows = [];
    let t = performance.now();
    const G = loadGame(db, g.game_id, UNTIL + MAX_SECS + DEATH_AFTER + 1);
    const ev = loadEvents(db, g.game_id, UNTIL + MAX_SECS + DEATH_AFTER + 1);
    G.range = new Map();
    for (const h of G.heroes.values()) G.range.set(h.pid, statsAt(h.hero, 1)?.range ?? 150);
    tm.load += performance.now() - t;
    let cores;
    if (mode === 'pro') cores = [...G.heroes.values()].filter(h => h.pos >= 1 && h.pos <= 3);
    else {
        const bots = db.prepare('SELECT pid, pos, ours FROM ev_bot WHERE game_id = ? GROUP BY pid').all(g.game_id);
        const ourPids = new Set(bots.filter(b => /ArbiterDrive:1/.test(b.ours || '')).map(b => b.pid));
        cores = [...G.heroes.values()].filter(h => ourPids.has(h.pid) && h.pos >= 1 && h.pos <= 3);
    }
    for (const h of cores) {
        const deaths = deathsOf(G, h.pid);
        const walk = walkIns(G, ev, h.pid, mode);
        const ctrl = controlsFor(G, h.pid, walk.length, walk);
        for (const [kind, list] of [['walkin', walk], ['control', ctrl]]) for (const m of list) {
            let t = performance.now();
            const w = worldAt(G, h.pid, m.t0, { sightNear: { x: m.x, y: m.y }, towersNear: { x: m.x, y: m.y } });
            if (!w) continue;
            w.place = { x: m.x, y: m.y };
            w.secs = m.secs;
            tm.build += performance.now() - t;
            t = performance.now();
            const parts = replay('danger_at', w).parts;
            const dt = performance.now() - t;
            tm.run += dt; tm.reads++; tm.worst = Math.max(tm.worst, dt); tm.each.push(dt);
            rows.push({ game: g.label, pid: h.pid, hero: h.hero, pos: h.pos, team: h.team, kind, basis: mode === 'pro' ? 'order' : 'hit',
                t: Math.round(m.t0 * 10) / 10, secs: Math.round(m.secs * 10) / 10, x: Math.round(m.x), y: Math.round(m.y), past: Math.round(m.past),
                ...partsRow(parts), ...outcome(G, ev, h.pid, deaths, m), after_building: m.t0 > ev.building ? 1 : 0 });
        }
    }
    return rows;
}

const newTiming = () => ({ load: 0, read: 0, reads: 0, build: 0, run: 0, worst: 0, each: [] });

if (!isMainThread) {
    const { dbFile, games, mode } = workerData;
    const db = openStore(dbFile), tm = newTiming(), rows = [];
    for (const g of games) rows.push(...processGame(db, g, mode, tm));
    parentPort.postMessage({ rows, tm });
} else if (require.main === module) {
    main().catch(e => { console.error(e); process.exit(1); });
}

async function main() {
    const dbFile = opt('--db');
    const db = openStore(dbFile);
    const which = opt('--games', 'pro');
    const mode = which === 'ours' ? 'hit' : 'pro';
    const games = gamesOf(db, which);
    const jobs = Math.max(1, Math.min(games.length, Number(opt('--jobs', Math.min(8, os.cpus().length - 2)))));
    const t00 = performance.now();
    let rows = [];
    const tm = newTiming();
    if (jobs === 1) for (const g of games) rows.push(...processGame(db, g, mode, tm));
    else {
        const parts = Array.from({ length: jobs }, () => []);
        games.forEach((g, i) => parts[i % jobs].push(g));
        const results = await Promise.all(parts.map(list => new Promise((res, rej) => {
            const w = new Worker(__filename, { workerData: { dbFile, games: list, mode }, argv: process.argv.slice(2) });
            w.on('message', res); w.on('error', rej);
        })));
        for (const r of results) {
            rows.push(...r.rows);
            for (const k of ['load', 'reads', 'build', 'run']) tm[k] += r.tm[k];
            tm.worst = Math.max(tm.worst, r.tm.worst);
            tm.each.push(...r.tm.each);
        }
    }
    tm.total = performance.now() - t00;
    tm.jobs = jobs;
    rows.sort((a, b) => (a.game < b.game ? -1 : a.game > b.game ? 1 : a.pid - b.pid || a.kind.localeCompare(b.kind) || a.t - b.t));
    if (opt('--out')) fs.writeFileSync(opt('--out'), rows.map(r => JSON.stringify(r)).join('\n') + '\n');
    if (!argv.includes('--no-summary')) require('./danger_summary').print(rows, { games: games.length, timing: tm, basis: mode });
    return rows;
}

module.exports = { main };
