'use strict';
// The per-second derived layer of a replay (docs/proposals/2026-11-30-pro-replays.md s10), built in memory at ingest from the lines
// `unittruth --full` wrote, in whole seconds 0..until:
//   rs_lane  game_id, t, lane (top|mid|bot), team, fx fy (the team's front in the lane: lane_front.js), fd (its distance to the enemy base
//            point), n (the team's lane creeps alive in the lane), cx cy (the clash point: the midpoint of the two teams' fronts when they
//            are within CLASH of each other, else NULL). A lane with no creep of the team has no row for it.
//   rs_hero  game_id, t, pid, team, lane (the lane whose own front is nearest the hero), x y hp mhp, one row per second the hero is alive.
//            own_f, en_f: how far past the own / the enemy front in that lane it stands, towards the enemy base: the front's distance to that
//            base minus the hero's (positive: past it; the danger read's `past`; for the enemy front its own distance to that base is taken). tw_own, tw_en: distance to the nearest own / enemy tower
//            standing. ec500, ac500: enemy / allied lane creeps within 500. ne_pid, ne_d: the nearest enemy hero alive and visible to the
//            hero's team; na_pid, na_d: the nearest allied hero alive. en900, al900: live enemy / allied heroes within 900, seen or not
//            (as hero_sec). c_*: running totals from 0 to the end of the second (events at t in (s-1, s]): c_dmg_out / c_dmg_in damage to
//            and from enemy heroes, c_dmg_creep / c_dmg_tower damage taken from lane creeps and towers, c_lh / c_dn the game's own counters,
//            c_gold the gold gained bar sales (reason 6; no passive gold, hero_gain holds only what the combat log did), c_xp, c_deaths.
//   rp_tower game_id, t, team, name, x, y   a tower's death (from the `tower` line); x y from map_towers.json, NULL when the name does not map.
// A hero with no row at a second is dead (or not yet spawned); a death is read from c_deaths.
const { TOWERS, BASE, LANES, other, computeFronts } = require('./lane_front');

const CLASH = 1000;
const GOLD_SALE = 6;

// npc_dota_<goodguys|badguys>_tower<tier>_<lane> -> the tower's index in map_towers.json (lane * 3 + tier - 1; tier 4 are 9 and 10)
function towerIndex(name, t4) {
    const m = /_tower(\d)(?:_(top|mid|bot))?$/.exec(name);
    if (!m) return undefined;
    const tier = Number(m[1]);
    if (tier === 4) return 9 + Math.min(t4, 1);
    const lane = LANES.indexOf(m[2]);
    return lane < 0 ? undefined : lane * 3 + tier - 1;
}

const dist = (ax, ay, bx, by) => Math.hypot(ax - bx, ay - by);

/** `lines`: the parsed --full lines; `creepOf`: uid -> [team, lane] for each lane creep; `until`: last second. */
function buildSec(lines, creepOf, until) {
    const N = until + 1;
    const sec = t => Math.min(N - 1, Math.max(0, Math.ceil(t - 1e-6)));
    const creeps = Array.from({ length: N }, () => []);
    const snap = Array.from({ length: N }, () => new Map()); // pid -> hs row at the whole second
    const deaths = new Map(), alive = new Map();
    const acc = {}; // per-pid per-second buckets of events
    const bucket = (pid, k) => ((acc[pid] ??= {})[k] ??= new Float64Array(N));
    const towerDeaths = [];
    for (const l of lines) {
        if (l.k === 'pos') {
            const s = Math.floor(l.t);
            if (s < 0 || s >= N) continue;
            for (const [uid, x, y] of l.u) { const c = creepOf.get(uid); if (c) creeps[s].push([x, y, c[0], c[1]]); }
        } else if (l.k === 'hs') {
            const r = Math.round(l.t);
            const whole = r >= 0 && r < N && Math.abs(l.t - r) < 0.01;
            for (const h of l.h) {
                const pid = h[0], up = !!h[9];
                if (alive.get(pid) === true && !up) { if (!deaths.has(pid)) deaths.set(pid, []); deaths.get(pid).push(l.t); }
                alive.set(pid, up);
                if (up && whole) snap[r].set(pid, h);
            }
        } else if (l.k === 'hit') {
            const s = sec(l.t);
            if (l.tk === 'hero' && l.ak === 'hero' && l.at !== l.tt) {
                if (l.ap != null) bucket(l.ap, 'dmg_out')[s] += l.dmg;
                if (l.tp != null) bucket(l.tp, 'dmg_in')[s] += l.dmg;
            } else if (l.tk === 'hero' && l.tp != null && l.ak === 'lane') bucket(l.tp, 'dmg_creep')[s] += l.dmg;
            else if (l.tk === 'hero' && l.tp != null && l.ak === 'tower') bucket(l.tp, 'dmg_tower')[s] += l.dmg;
        } else if (l.k === 'gold') {
            if (l.r !== GOLD_SALE) bucket(l.pid, 'gold')[sec(l.t)] += l.v;
        } else if (l.k === 'xp') bucket(l.pid, 'xp')[sec(l.t)] += l.v;
        else if (l.k === 'tower') towerDeaths.push(l);
    }
    for (const [pid, ts] of deaths) for (const t of ts) bucket(pid, 'deaths')[sec(t)] += 1;
    const cum = {};
    for (const [pid, ks] of Object.entries(acc)) {
        cum[pid] = {};
        for (const [k, a] of Object.entries(ks)) { for (let i = 1; i < N; i++) a[i] += a[i - 1]; cum[pid][k] = a; }
    }
    const C = (pid, k, s) => cum[pid]?.[k]?.[s] ?? 0;

    // Standing towers: [team] -> list of {x, y}; a tower is out from the second of its death on.
    towerDeaths.sort((a, b) => a.t - b.t);
    const gone = { 2: [], 3: [] }, towerRows = [];
    const t4 = { 2: 0, 3: 0 };
    for (const d of towerDeaths) {
        const i = towerIndex(d.name, t4[d.team] ?? 0);
        if (/_tower4/.test(d.name)) t4[d.team]++;
        const tw = i === undefined ? undefined : TOWERS[d.team]?.find(k => k.i === i);
        if (tw) gone[d.team].push({ i, s: sec(d.t) });
        towerRows.push([d.t, d.team, d.name, tw?.x ?? null, tw?.y ?? null]);
    }
    const standing = (team, s) => TOWERS[team].filter(k => !gone[team].some(g => g.i === k.i && g.s <= s));

    const front = computeFronts(creeps);
    const laneRows = [], heroRows = [];
    for (let s = 0; s < N; s++) {
        const f = front[s];
        const count = { 2: {}, 3: {} };
        for (const [, , team, lane] of creeps[s]) count[team][lane] = (count[team][lane] || 0) + 1;
        for (const lane of LANES) {
            const a = f[2][lane], b = f[3][lane];
            const clash = a && b && dist(a[0], a[1], b[0], b[1]) <= CLASH;
            for (const team of [2, 3]) {
                const fr = f[team][lane];
                if (!fr) continue;
                laneRows.push([s, lane, team, Math.round(fr[0]), Math.round(fr[1]), Math.round(fr[2]), count[team][lane],
                    clash ? Math.round((a[0] + b[0]) / 2) : null, clash ? Math.round((a[1] + b[1]) / 2) : null]);
            }
        }
        const rows = [...snap[s].values()];
        const stand = { 2: standing(2, s), 3: standing(3, s) };
        for (const h of rows) {
            const [pid, x, y, hp, mhp] = h;
            const team = pid < 5 ? 2 : 3, foe = other(team);
            let lane = null, own = null, bd = Infinity;
            for (const ln of LANES) {
                const fr = f[team][ln];
                if (!fr) continue;
                const d = dist(fr[0], fr[1], x, y);
                if (d < bd) { bd = d; lane = ln; own = fr; }
            }
            const dB = dist(x, y, BASE[team].x, BASE[team].y);
            const en = lane && f[foe][lane];
            let ec = 0, ac = 0;
            for (const [cx, cy, ct] of creeps[s]) if (Math.abs(cx - x) <= 500 && Math.abs(cy - y) <= 500 && dist(cx, cy, x, y) <= 500) { if (ct === team) ac++; else ec++; }
            let nePid = null, neD = Infinity, naPid = null, naD = Infinity, en900 = 0, al900 = 0;
            for (const o of rows) {
                if (o[0] === pid) continue;
                const d = dist(o[1], o[2], x, y);
                if ((o[0] < 5 ? 2 : 3) === team) {
                    if (d < naD) { naD = d; naPid = o[0]; }
                    if (d <= 900) al900++;
                } else {
                    if (d <= 900) en900++;
                    if (o[team === 2 ? 10 : 11] && d < neD) { neD = d; nePid = o[0]; }
                }
            }
            const twd = list => { let m = null; for (const k of list) { const d = dist(k.x, k.y, x, y); if (m === null || d < m) m = d; } return m === null ? null : Math.round(m); };
            heroRows.push([s, pid, team, lane, Math.round(x), Math.round(y), Math.round(hp), Math.round(mhp),
                own ? Math.round(own[2] - dB) : null, en ? Math.round(dist(en[0], en[1], BASE[team].x, BASE[team].y) - dB) : null, twd(stand[team]), twd(stand[foe]),
                ec, ac, nePid, nePid === null ? null : Math.round(neD), naPid, naPid === null ? null : Math.round(naD), en900, al900,
                Math.round(C(pid, 'dmg_out', s)), Math.round(C(pid, 'dmg_in', s)), Math.round(C(pid, 'dmg_creep', s)), Math.round(C(pid, 'dmg_tower', s)),
                h[13], h[14], C(pid, 'gold', s), C(pid, 'xp', s), C(pid, 'deaths', s)]);
        }
    }
    return { laneRows, heroRows, towerRows };
}

module.exports = { buildSec, CLASH, towerIndex };
