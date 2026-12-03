#!/usr/bin/env node
'use strict';
// Read 4 of oha-stand-classes: what the enemy sees of a laning hero, why not, what height does, and what attacking does to being seen, over the replay store
// (pro and oha arms; every replay holds hero_pos v2 and v3, the visibility to Radiant and Dire, at 5 Hz).
//   node stand_vision.js --db <replay store> [--arms pro,oha] [--groups melee,mid] [--game <label>] [--json]
// The hero-seconds come from `@stand_class_rows` (the classes of read 2, `unseen` the truth: hero_pos at the whole second; the enemy sees the hero when v3 is 1 for a Radiant hero, v2 for a Dire one).
//   a. unseen share, by reach class and exposure class, and the share of seconds unseen with the next creep due at most 1 s of walk (gap 300 or less) away.
//   b. the model (sight.js `see`) for each second, the viewers being the enemy's live heroes (rs_hero positions; sight 1,800 by day, 800 by night) and lane creeps (unit_pos; 800, day or night): range, height, tree or model-seen
//      for each truly unseen second (the nearest viewer in range sets height or tree); the model's two error rates against the truth. Night is a game second of 300 to 599 (day 0 to 299), the cycle taken from the game clock,
//      not read from the replay. `tower` adds each standing enemy tower (rp_tower deaths; 1,900 by day, 1,100 by night) as a viewer, so that the seen-but-model-unseen seconds a tower explains show.
//   c. height (map.js `height`, the ground of the 64-unit grid): the hero against the nearest enemy hero within 1,200 and the nearest enemy lane creep within 1,200: higher or lower when the ground differs by 64 or more, else level.
//      HP lost to heroes (to lane creeps for the creep) over the next 5 s in each.
//   d. attacks (only in seconds the hero is in its lane, as the rows): a moment is a change of hero_pos.lat (the release of an attack) from 60 s to 600 s. Where the hero was unseen at every 0.2 s sample of the second before it (and has a sample), the share seen at +0.2, 0.4, 0.6, 1, 2
//      and 3 s, the seconds from the attack to the next unseen sample after the first seen one, by target (the hero's attack hit in unit_hit within 1.5 s of the release: hero, lane creep, other, none). The hero's attack last hits
//      (a credited enemy lane creep with its own attack hit at the death) and its attack hits on enemy heroes made from unseen (unseen at every sample of the second before), and the HP it lost to heroes over the next 5 s after
//      a hit on a hero made from unseen against one made seen.
// Consecutive seconds and attacks of one hero are not independent: every figure carries its count and hero-games.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { DatabaseSync } = require('node:sqlite');
const sight = require('./sight');
const map = require(path.join(__dirname, '..', 'map', 'map.js'));
const TOWERS = require('./map_towers.json');

const argv = process.argv.slice(2);
const opt = (k, d) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : d; };
const DB = opt('--db', path.join(process.env.HOME, '.dotactl', 'replays', 'replays.sqlite'));
const ARMS = opt('--arms', 'pro,oha').split(',');
const GROUPS = opt('--groups', 'melee,mid').split(',');
const ONLY = opt('--game', null);
const HERO = { day: 1800, night: 800 }, CREEP = 800, TOWER = { day: 1900, night: 1100 };
const night = s => s % 600 >= 300;
const q = (xs, p) => { const a = [...xs].sort((x, y) => x - y); return a.length ? a[Math.min(a.length - 1, Math.max(0, Math.ceil(a.length * p) - 1))] : null; };
const pct = (a, b) => (b ? (100 * a / b).toFixed(1) + '%' : '-');

const db = new DatabaseSync(DB, { readOnly: true });
const hlog = path.join(__dirname, 'hlog.js');
function secs(arm, grp) {
    const out = execFileSync(process.execPath, [hlog, 'q', '@stand_class_rows', '--db', DB, '--no-ingest', '--p', `arm=${arm}`, '--p', `grp=${grp}`, ...(ONLY ? ['--p', `like=%${ONLY}%`] : []), '--json'], { maxBuffer: 1 << 30, encoding: 'utf8' });
    return JSON.parse(out);
}
const gameId = label => db.prepare('SELECT g.game_id FROM games g JOIN rp_game r ON r.game_id = g.game_id WHERE g.label = ? ORDER BY g.game_id DESC').get(label).game_id;

const A = {}; // accumulators keyed arm|grp
const acc = (arm, grp) => (A[`${arm}|${grp}`] ||= {
    secs: 0, unseenN: 0, unseenD: 0, near: 0, nearUn: 0, cell: {}, why: {}, whyTower: {}, mdlSeenTruthUn: 0, mdlUnTruthSeen: 0, truthSeen: 0, truthSeenTowerFix: 0, hgames: new Set(),
    hr: { hero: {}, creep: {} }, att: { n: 0, byTarget: {}, seenAt: {}, dur: [], revealed: 0 }, lh: { n: 0, un: 0 }, hh: { un: [], seen: [] },
});
const NEAR = new Set(['in_reach', 'w05', 'w1']);

function loadGame(gid) {
    const heroes = new Map(), creeps = new Map(), dead = [];
    for (const r of db.prepare('SELECT t, pid, team, x, y FROM rs_hero WHERE game_id = ? AND t BETWEEN 58 AND 606').all(gid)) { if (!heroes.has(r.t)) heroes.set(r.t, []); heroes.get(r.t).push(r); }
    for (const r of db.prepare(`SELECT u.t, r.team, u.x, u.y FROM unit_pos u JOIN rp_unit r ON r.game_id = u.game_id AND r.uid = u.uid
        WHERE u.game_id = ? AND r.kind = 'lane' AND u.t BETWEEN 58 AND 606`).all(gid)) { if (!creeps.has(r.t)) creeps.set(r.t, []); creeps.get(r.t).push(r); }
    for (const r of db.prepare('SELECT t, x, y FROM rp_tower WHERE game_id = ?').all(gid)) dead.push(r);
    return { heroes, creeps, dead };
}
const towerAlive = (G, tw, s) => !G.dead.some(d => d.x === tw.x && d.y === tw.y && d.t <= s);

function model(G, r, hero) {
    const night_ = night(r.s), eteam = hero.team === 2 ? 3 : 2;
    const me = { x: hero.x, y: hero.y };
    const viewers = [];
    for (const h of G.heroes.get(r.s) || []) if (h.team === eteam) viewers.push({ x: h.x, y: h.y, range: night_ ? HERO.night : HERO.day, src: 'hero' });
    for (const c of G.creeps.get(r.s) || []) if (c.team === eteam) viewers.push({ x: c.x, y: c.y, range: CREEP, src: 'creep' });
    const tw = [];
    for (const t of TOWERS[eteam] || []) if (towerAlive(G, t, r.s)) tw.push({ x: t.x, y: t.y, range: night_ ? TOWER.night : TOWER.day, src: 'tower' });
    const judge = vs => {
        let best = null, anyRange = false;
        for (const v of vs) {
            const d = Math.hypot(v.x - me.x, v.y - me.y);
            if (d > v.range) continue;
            anyRange = true;
            const o = sight.see(v, me, v.range);
            if (o.ok) return 'seen';
            if (!best || d < best.d) best = { d, why: o.why };
        }
        return anyRange ? best.why : 'range';
    };
    return { base: judge(viewers), withTower: judge(viewers.concat(tw)) };
}

function hgt(x, y) { return map.height(x, y); }
const rel = (a, b) => (a === undefined || b === undefined ? null : a - b >= 64 ? 'higher' : a - b <= -64 ? 'lower' : 'level');

function readSeconds(arm, grp, rows) {
    const a = acc(arm, grp);
    const byGame = new Map();
    for (const r of rows) { if (!byGame.has(r.game)) byGame.set(r.game, []); byGame.get(r.game).push(r); }
    for (const [label, rs] of byGame) {
        if (ONLY && label !== ONLY) continue;
        const gid = gameId(label), G = loadGame(gid);
        for (const r of rs) {
            a.secs++; a.hgames.add(`${label}|${r.pid}`);
            const team = r.team;
            const hero = (G.heroes.get(r.s) || []).find(h => h.pid === r.pid);
            if (!hero || r.unseen === null) continue;
            a.unseenN++; a.unseenD += r.unseen;
            const key = `${r.reach}|${r.expo}`;
            const c = (a.cell[key] ||= [0, 0]); c[0]++; c[1] += r.unseen;
            if (NEAR.has(r.reach)) { a.near++; a.nearUn += r.unseen; }
            const m = model(G, r, hero);
            if (r.unseen) {
                a.why[m.base] = (a.why[m.base] || 0) + 1;
                a.whyTower[m.withTower] = (a.whyTower[m.withTower] || 0) + 1;
                if (m.base === 'seen') a.mdlSeenTruthUn++;
            } else {
                a.truthSeen++;
                if (m.base !== 'seen') a.mdlUnTruthSeen++;
                if (m.withTower !== 'seen') a.truthSeenTowerFix++;
            }
            // c. height
            const eh = (G.heroes.get(r.s) || []).filter(h => h.team !== hero.team).map(h => ({ h, d: Math.hypot(h.x - hero.x, h.y - hero.y) })).filter(o => o.d <= 1200).sort((x, y) => x.d - y.d)[0];
            const ec = (G.creeps.get(r.s) || []).filter(h => h.team !== hero.team).map(h => ({ h, d: Math.hypot(h.x - hero.x, h.y - hero.y) })).filter(o => o.d <= 1200).sort((x, y) => x.d - y.d)[0];
            const me = hgt(hero.x, hero.y);
            for (const [kind, o, loss] of [['hero', eh, r.hl_h], ['creep', ec, r.hl_c]]) {
                if (!o) continue;
                const k = rel(me, hgt(o.h.x, o.h.y));
                if (!k) continue;
                const t = (a.hr[kind][k] ||= [0, 0]); t[0]++; t[1] += loss;
            }
        }
    }
}

function readAttacks(arm, grp, rows) {
    const a = acc(arm, grp);
    const seen = new Map(), lane = new Set();
    for (const r of rows) lane.add(`${r.game}|${r.pid}|${r.s}`);
    for (const r of rows) seen.set(`${r.game}|${r.pid}`, r.team);
    for (const [k, team] of seen) {
        const [label, pidS] = k.split('|'); const pid = Number(pidS);
        if (ONLY && label !== ONLY) continue;
        const gid = gameId(label);
        const pos = db.prepare('SELECT t, v2, v3, lat FROM hero_pos WHERE game_id = ? AND pid = ? AND t BETWEEN 55 AND 612 ORDER BY t').all(gid, pid);
        const un = new Map(pos.map(p => [Math.round(p.t * 5), team === 2 ? 1 - p.v3 : 1 - p.v2]));
        const hits = db.prepare("SELECT t, tk, inf, dmg FROM unit_hit WHERE game_id = ? AND ap = ? AND ak = 'hero' AND t BETWEEN 59 AND 603 ORDER BY t").all(gid, pid);
        const taken = db.prepare("SELECT t, dmg FROM unit_hit WHERE game_id = ? AND tp = ? AND ak = 'hero' AND tk = 'hero' AND t BETWEEN 59 AND 612 ORDER BY t").all(gid, pid);
        const loss = (t0) => taken.filter(h => h.t > t0 && h.t <= t0 + 5).reduce((s, h) => s + h.dmg, 0);
        const inLane = t => lane.has(`${label}|${pid}|${Math.floor(t)}`);
        const unseenBefore = t => { for (let i = 5; i >= 1; i--) { const v = un.get(Math.round(t * 5) - i); if (v !== 1) return false; } return true; };
        let prev = null;
        for (const p of pos) {
            if (p.lat !== null && p.lat !== prev && prev !== null && p.lat >= 60 && p.lat < 600 && inLane(p.lat)) {
                const ta = p.lat;
                if (unseenBefore(ta)) {
                    a.att.n++; a.hgames.add(k);
                    const h = hits.find(x => x.t >= ta - 0.05 && x.t <= ta + 1.5 && (x.inf || '') === '');
                    const tgt = !h ? 'none' : h.tk === 'hero' ? 'hero' : h.tk === 'lane' ? 'creep' : 'other';
                    const bt = (a.att.byTarget[tgt] ||= { n: 0, seenAt: {}, dur: [], never: 0 });
                    bt.n++;
                    for (const d of [0.2, 0.4, 0.6, 1, 2, 3]) {
                        const v = un.get(Math.round((ta + d) * 5));
                        if (v === undefined) continue;
                        const s = (bt.seenAt[d] ||= [0, 0]); s[0]++; s[1] += v === 0 ? 1 : 0;
                    }
                    let firstSeen = null, back = null;
                    for (let i = 1; i <= 50; i++) {
                        const v = un.get(Math.round(ta * 5) + i);
                        if (v === undefined) break;
                        if (firstSeen === null && v === 0) firstSeen = i;
                        else if (firstSeen !== null && v === 1) { back = i; break; }
                    }
                    if (firstSeen === null) bt.never++; else if (back !== null) bt.dur.push(back / 5);
                    else bt.dur.push(10);
                }
            }
            if (p.lat !== null) prev = p.lat;
        }
        // attack last hits and attack hits on heroes, from unseen or not
        for (const u of db.prepare(`SELECT t1, name, team FROM rp_unit WHERE game_id = ? AND kind = 'lane' AND end = 'death' AND t1 BETWEEN 60 AND 600 AND team <> ?
            AND ((by_kind = 'hero' AND by_pid = ?) OR by_own = ?)`).all(gid, team, pid, pid)) {
            if (!inLane(u.t1) || !hits.some(h => Math.abs(h.t - u.t1) <= 0.06 && h.tk === 'lane' && (h.inf || '') === '')) continue;
            a.lh.n++; if (unseenBefore(u.t1)) a.lh.un++;
        }
        for (const h of hits) {
            if (h.tk !== 'hero' || (h.inf || '') !== '' || h.t < 60 || h.t >= 600 || !inLane(h.t)) continue;
            (unseenBefore(h.t) ? a.hh.un : a.hh.seen).push(loss(h.t));
        }
    }
}

for (const arm of ARMS) for (const grp of GROUPS) {
    const rows = secs(arm, grp);
    readSeconds(arm, grp, rows);
    readAttacks(arm, grp, rows);
}

const out = {};
for (const [k, a] of Object.entries(A)) {
    const hhU = a.hh.un, hhS = a.hh.seen;
    const mean = x => (x.length ? x.reduce((s, y) => s + y, 0) / x.length : null);
    out[k] = {
        hero_games: a.hgames.size, seconds: a.secs, unseen_share: a.unseenD / a.unseenN, unseen_n: a.unseenN,
        near_secs: a.near, near_unseen_of_near: a.nearUn / a.near, unseen_and_near_of_all: a.nearUn / a.unseenN, unseen_and_near_n: a.nearUn,
        why_unseen: a.why, why_unseen_with_towers: a.whyTower,
        model_error: { truth_unseen_model_seen: a.mdlSeenTruthUn / a.unseenD, truth_seen_model_unseen: a.mdlUnTruthSeen / a.truthSeen, truth_seen_model_unseen_with_towers: a.truthSeenTowerFix / a.truthSeen, n_unseen: a.unseenD, n_seen: a.truthSeen },
        cells: Object.fromEntries(Object.entries(a.cell).map(([c, v]) => [c, { n: v[0], unseen: v[1] / v[0] }])),
        height: Object.fromEntries(['hero', 'creep'].map(kind => [kind, Object.fromEntries(Object.entries(a.hr[kind]).map(([r, v]) => [r, { n: v[0], mean_loss: v[1] / v[0] }]))])),
        attacks: { from_unseen: a.att.n, by_target: Object.fromEntries(Object.entries(a.att.byTarget).map(([t, b]) => [t, {
            n: b.n, seen_after: Object.fromEntries(Object.entries(b.seenAt).map(([d, v]) => [d, v[1] / v[0]])), never_seen_within_10s: b.never,
            seen_duration_s: { n: b.dur.length, q1: q(b.dur, 0.25), median: q(b.dur, 0.5), q3: q(b.dur, 0.75) } }])) },
        attack_last_hits: { n: a.lh.n, from_unseen: a.lh.un / a.lh.n },
        attack_hits_on_heroes: { from_unseen_n: hhU.length, seen_n: hhS.length, from_unseen_share: hhU.length / (hhU.length + hhS.length), loss5_after_unseen: mean(hhU), loss5_after_seen: mean(hhS) },
    };
}
console.log(JSON.stringify(out, null, 1));
