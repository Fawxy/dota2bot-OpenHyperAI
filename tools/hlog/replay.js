'use strict';
// `node hlog.js replay <dem | label | log>...  [--game N] [--all] [--until S]`: reads a recorded game's SourceTV replay with the master's
// `unittruth` (docs/team/research/replay-index/tools/unittruth; binary path in UNITTRUTH_EXE or the default below) and writes its rows into
// the store, for the game of the log with the same basename (the .dem dotactl --record keeps beside it): `rp_game`, `rp_unit`, `unit_pos`,
// `unit_hit` (store.js replayTables). It runs only when asked, and again after the log changes or the store is rebuilt (about 1 s a game).
// From then on `@unit_life` reads the game's units from the replay (src and by_src replay), `scene` shows its paths and hits, and
// `@unit_grade` compares the log's units with them (docs/proposals/2026-11-25-scene-and-unit-lives.md s5).
//   rp_game  game_id, dem, size, mtime, until (s), units, hits
//   rp_unit  one per unit that was live, to `until` (720 s, the log's CreepDeathUntil): uid (`<entity>.<n>`: entity indices are reused),
//            ent, kind (lane|neutral), team (2, 3; 4 a neutral), type (melee, ranged, siege, flag, or the neutral's name), name (the unit
//            name), lane (top|mid|bot|base|other: where the creep was 20 s after it spawned, or at its death if sooner; NULL a neutral),
//            wave (floor(t0 / 30); NULL a neutral), camp (the log's camp number of the nearest camp within 700 of a neutral's first spot,
//            camp_boxes.json; NULL when none), t0 x0 y0 (first live), t1 x1 y1 hp (death, set only when end = death; hp the last above 0),
//            maxhp, end (death | gone | alive), by_kind (hero | deny | tower | creep | neutral | unknown; NULL while alive), by_team, by_name,
//            by_pid (a hero or denier), by_illusion, amb (1: two like units died within 0.1 s with different killers, so the killers may be
//            swapped), kdt (s between the death and its combat log entry), by_own (the pid of the hero whose unit made the kill: a boar, a
//            wolf, a spirit, a golem, an illusion of another hero; NULL when the killer is the hero itself. The game credits that hero: a last
//            hit when by_team is not the creep's team, a deny when it is. by_kind and by_pid keep naming the unit, so an owned unit's kill reads
//            `unknown`; `lastHitPid` in replay_check.js is the credit)
//   unit_pos game_id, uid, t (whole seconds), x, y, hp   every live unit, every second
//   unit_hit game_id, t, ak, at, ap, an, tk, tt, tp, tn, dmg, inf   a damage entry with a hero on one side (kind, team, pid, name of the
//            attacker (a) and target (t); the inflictor, empty for an attack)
// From `unittruth --full`, for every replay (ours too; a public or pro one also has orders; times are game seconds, pid the replay's player index 0-9):
//   hero_pos   game_id, t (every 0.2 s while the hero is alive: no row while it is dead), pid, x, y, hp, maxhp, mana, maxmana, lvl, yaw (degrees),
//              alive (always 1), v2, v3 (visible to Radiant / Dire), act (m_NetworkActivity: 1503 an attack), lh, dn (the game's own last-hit and deny
//              counters; they also count an enemy's summons, wards and couriers, which rp_unit does not hold), lat (the hero's m_flLastAttackTime on
//              game time, 0.001 s: when its latest attack was released, not when the swing began: the damage of a melee hero (0.02 s before the combat log's hit),
//              the launch of a ranged hero's projectile. NULL before its first). Whole numbers bar lat
//   hero_order game_id, t, pid, type (DOTA_UNIT_ORDER: 1 move, 2 move to target, 3 attack move, 4 attack target, 5 cast at a point, 6 cast on
//              a target, 8 cast no target, 10 hold, 16 purchase, 21 stop), tp (the target's pid when a hero), tu (its uid when a creep) or tc
//              (its class), x, y (ground point), ab (ability id), q (queued). A local bot demo has none
//   hero_cast  game_id, t, pid, inf (the ability), lvl, tn (target unit name), tp (a hero target's pid)   combat log ABILITY entries
//   hero_item  game_id, t, pid, inf (the item), tn, tp   combat log ITEM entries: an item used
//   hero_buy   game_id, t, pid, item   combat log PURCHASE entries
//   hero_gain  game_id, t, pid, kind (gold | xp), v (signed), reason (the combat log's code: `hlog.js schema` lists the named ones)
//   hero_kill  game_id, t, pid, tn (the target's unit name), tt (its team)   a kill credited to a hero (its own, its unit's or its illusion's) of
//              something that is no rp_unit row: a ward, a courier, a summon. An enemy's (tt not the hero's team) counts in the game's last hits
//   unit_vis   game_id, uid, t, v2, v3   when a lane creep's or neutral's visibility to Radiant / Dire (1 / 0) changes, and its first second:
//              the value at t is the latest row at or before it. Beside unit_pos, whose rows are unchanged
//   rp_tower   game_id, t, team, name, x, y   a tower's death (the `tower` line: a combat log DEATH entry of a tower); x y from map_towers.json
//   creep_hp   game_id, uid, t, hp   a lane creep that died: its HP at every change (tick resolution, 1/30 s), over the last 10 s of its life or from its first
//              tower shot if earlier, with the value in force at the start; hp 0 at the death
//   tower_shot game_id, t, ts, tower (index in map_towers.json; NULL for a tier-4 tower), team, uid, dmg, d   a tower's shot that landed on a lane creep that died:
//              t the tick the damage showed on the creep's HP (the combat log has none), ts the tower's swing start (m_flLastAttackTime), dmg the HP it took,
//              d the tower-to-creep distance at the swing. The tower's own target and swing times are read, then each swing is matched to the first HP drop of
//              40 or more within 0.35 s of ts + (4 + d / 29) ticks; a swing with no such drop (the target died to another hit first) is not a row
//   rs_lane, rs_hero   the per-second derived layer, built from the same lines in the same pass (replay_sec.js holds every column)
//   rp_hero    game_id, pid, hero, team, lane (top | mid | bot), pos (1-5), nw10 (gold gained by 10:00), swap (1: the game's lanes do not
//              hold 2-1-2 for a team; pos is NULL for that team); written only for a game with no log (replay_roles.js)
// A game with no log has a `games` row (label `<arm>_<match id>`, mode replay) and ev_bot rows (pid, hero, team, pos), made by Store.registerReplayGame.
const fs = require('fs');
const path = require('path');
const readline = require('readline');
const { spawn } = require('child_process');
const { laneLabel } = require('./dynamic');
const { REPLAY_FULL } = require('./store');
const { heroRoles } = require('./replay_roles');
const { buildSec, towerIndex } = require('./replay_sec');

const EXE = process.env.UNITTRUTH_EXE ||
    path.join(__dirname, '../../../../docs/team/research/replay-index/data/bin/unittruth');
const BOXES = JSON.parse(fs.readFileSync(path.join(__dirname, 'camp_boxes.json'), 'utf8'));
const CAMP_R = 700;
const LANE_AFTER = 20;

/**
 * The NDJSON lines unittruth --full writes for a replay, parsed (meta, unit, pos, hs, ord, cast, item, buy, gold, xp, kill, hit, end): one run of
 * the extractor per ingest, its stdout read a line at a time. A `.zst` replay is decoded by the system `zstd` into the extractor's stdin
 * (`unittruth /dev/stdin`), so no decoded file is written.
 */
async function readReplay(dem, until) {
    if (!fs.existsSync(EXE)) throw new Error(`no unittruth at ${EXE}: build it (docs/team/research/replay-index/tools/unittruth, go build -o ../../data/bin/unittruth .) or set UNITTRUTH_EXE`);
    const zst = /\.zst$/.test(dem) ? spawn('zstd', ['-dc', dem], { stdio: ['ignore', 'pipe', 'pipe'] }) : null;
    const args = [zst ? '/dev/stdin' : dem, '--full', ...(until === undefined ? [] : ['--until', String(until)])];
    const child = spawn(EXE, args, { stdio: [zst ? 'pipe' : 'ignore', 'pipe', 'pipe'] });
    if (zst) {
        child.stdin.on('error', () => {}); // EPIPE once the extractor has stopped reading (--until)
        zst.stdout.pipe(child.stdin);
    }
    let err = '';
    for (const c of zst ? [child, zst] : [child]) c.stderr.on('data', d => { if (err.length < 2000) err += d; });
    const done = new Promise(res => { child.on('error', e => { err += e.message; res(-1); }); child.on('close', code => res(code)); });
    const lines = [];
    const reading = (async () => { for await (const l of readline.createInterface({ input: child.stdout, crlfDelay: Infinity })) if (l.startsWith('{')) lines.push(JSON.parse(l)); })();
    const code = await done;
    await reading;
    // zstd would block on a pipe nobody reads when the extractor stopped early (--until); only the extractor's status counts
    zst?.kill();
    if (code !== 0) throw new Error(`unittruth failed on ${dem}: ${err.trim()}`);
    return lines;
}

function nearestCamp(x, y) {
    let best;
    for (const [idx, b] of Object.entries(BOXES)) {
        const d = Math.hypot(b.x - x, b.y - y);
        if (d <= CAMP_R && (!best || d < best.d)) best = { idx: Number(idx), d };
    }
    return best?.idx ?? null;
}

/** The `--full` lines (hs, ord, cast, item, buy, gold, xp, and the visibility on each creep's pos row) as the hero_* tables and unit_vis. */
function fillHeroTables(db, gameId, lines, ins) {
    const flag = v => (v === undefined ? null : v ? 1 : 0);
    const rows = { hero_pos: [], hero_order: [], hero_cast: [], hero_item: [], hero_buy: [], hero_gain: [], hero_kill: [], unit_vis: [], creep_hp: [], tower_shot: [] };
    const seen = new Map(); // uid -> 'v2,v3' last written
    // The extractor emits ~8% of a game's orders twice: the same message at the same net tick from the same sender, identical in every field
    // including the unit list (hlog does not store `units`, so a pair whose lists differ is kept). One order is the first of them.
    const orders = new Set();
    for (const l of lines) {
        if (l.k === 'hs') for (const [pid, x, y, hp, maxhp, mana, maxmana, lvl, yaw, alive, v2, v3, act, lh, dn, lat] of l.h) {
            if (alive) rows.hero_pos.push([gameId, l.t, pid, Math.round(x), Math.round(y), Math.round(hp), Math.round(maxhp), Math.round(mana), Math.round(maxmana), lvl, Math.round(yaw), 1, v2, v3, act, lh, dn, lat]);
        } else if (l.k === 'hpt') for (const [t, hp] of l.h) rows.creep_hp.push([gameId, l.uid, t, hp]);
        else if (l.k === 'tshot') {
            // t4 is the second tier-4 tower's index only by name order; a tier-4 shot is none a mid funnel reads
            rows.tower_shot.push([gameId, l.t, l.ts, towerIndex(l.name, 0), l.team, l.uid, l.dmg, l.d]);
        } else if (l.k === 'ord') {
            const key = JSON.stringify(l);
            if (orders.has(key)) continue;
            orders.add(key);
            rows.hero_order.push([gameId, l.t, l.pid, l.type, l.tp, l.tu, l.tc, l.x, l.y, l.ab, flag(l.q)]);
        } else if (l.k === 'cast') rows.hero_cast.push([gameId, l.t, l.pid, l.inf, l.lvl, l.tn, l.tp]);
        else if (l.k === 'item') rows.hero_item.push([gameId, l.t, l.pid, l.inf, l.tn, l.tp]);
        else if (l.k === 'buy') rows.hero_buy.push([gameId, l.t, l.pid, l.item]);
        else if (l.k === 'kill') rows.hero_kill.push([gameId, l.t, l.pid, l.tn, l.tt]);
        else if (l.k === 'gold' || l.k === 'xp') rows.hero_gain.push([gameId, l.t, l.pid, l.k, l.v, l.r]);
        else if (l.k === 'pos') for (const [uid, , , , v2, v3] of l.u) {
            if (v2 === undefined) continue;
            const key = `${v2},${v3}`;
            if (seen.get(uid) !== key) { seen.set(uid, key); rows.unit_vis.push([gameId, uid, l.t, v2, v3]); }
        }
    }
    const marks = n => Array(n).fill('?').join(', ');
    ins(`INSERT INTO hero_pos VALUES (${marks(18)})`, rows.hero_pos);
    ins('INSERT INTO creep_hp VALUES (?, ?, ?, ?)', rows.creep_hp);
    ins('INSERT INTO tower_shot VALUES (?, ?, ?, ?, ?, ?, ?, ?)', rows.tower_shot);
    ins(`INSERT INTO hero_order VALUES (${marks(11)})`, rows.hero_order);
    ins(`INSERT INTO hero_cast VALUES (${marks(7)})`, rows.hero_cast);
    ins(`INSERT INTO hero_item VALUES (${marks(6)})`, rows.hero_item);
    ins(`INSERT INTO hero_buy VALUES (${marks(4)})`, rows.hero_buy);
    ins(`INSERT INTO hero_gain VALUES (${marks(6)})`, rows.hero_gain);
    ins(`INSERT INTO hero_kill VALUES (${marks(5)})`, rows.hero_kill);
    ins(`INSERT INTO unit_vis VALUES (${marks(5)})`, rows.unit_vis);
}

/** Writes one game's replay rows (the parsed lines), replacing any it had. `stat`: the .dem's {size, mtimeMs}. */
function ingestReplay(store, gameId, dem, lines, stat = { size: null, mtimeMs: null }) {
    const units = lines.filter(l => l.k === 'unit');
    const end = lines.find(l => l.k === 'end');
    const until = lines.find(l => l.k === 'meta')?.until ?? null;
    const at = new Map(); // uid -> [[t, x, y]]
    for (const l of lines) if (l.k === 'pos') for (const [uid, x, y] of l.u) { if (!at.has(uid)) at.set(uid, []); at.get(uid).push([l.t, x, y]); }
    const laneOf = u => {
        if (u.kind !== 'lane') return null;
        const track = at.get(u.uid) || [];
        const tl = Math.min(u.t0 + LANE_AFTER, u.t1 ?? Infinity);
        const p = track.find(r => r[0] >= tl) || track[track.length - 1];
        return laneLabel(p ? [p[1], p[2]] : [u.x0, u.y0]);
    };
    const lanes = new Map(units.map(u => [u.uid, laneOf(u)]));
    const creepOf = new Map(units.filter(u => u.kind === 'lane').map(u => [u.uid, [u.team, lanes.get(u.uid)]]));
    const sec = buildSec(lines, creepOf, Math.floor(end?.t ?? until ?? 720));
    const db = store.db;
    db.exec('BEGIN IMMEDIATE');
    try {
        for (const t of ['rp_game', 'rp_unit', 'unit_pos', 'unit_hit', ...REPLAY_FULL]) db.prepare(`DELETE FROM ${t} WHERE game_id = ?`).run(gameId);
        const bind = v => (v === undefined || v === null ? null : typeof v === 'number' && Number.isSafeInteger(v) && Number.isInteger(v) ? BigInt(v) : v);
        const ins = (sql, rows) => { const st = db.prepare(sql); for (const r of rows) st.run(...r.map(bind)); };
        ins(`INSERT INTO rp_unit VALUES (${Array(27).fill('?').join(', ')})`, units.map(u => {
            const dead = u.end === 'death';
            return [gameId, u.uid, u.ent, u.kind, u.team, u.type, u.name, lanes.get(u.uid), u.kind === 'lane' ? Math.floor(u.t0 / 30) : null,
                u.kind === 'neutral' ? nearestCamp(u.x0, u.y0) : null, u.t0, u.x0, u.y0, dead ? u.t1 : null, dead ? u.x1 : null, dead ? u.y1 : null,
                u.hp ?? null, u.maxhp, u.end, dead ? u.by_kind ?? 'unknown' : null, u.by_team, u.by_name, u.by_pid, u.by_illusion, u.amb, u.kdt, u.by_own];
        }));
        const pos = [];
        for (const l of lines) if (l.k === 'pos') for (const [uid, x, y, hp] of l.u) pos.push([gameId, uid, l.t, x, y, hp]);
        ins('INSERT INTO unit_pos VALUES (?, ?, ?, ?, ?, ?)', pos);
        const hits = lines.filter(l => l.k === 'hit');
        ins('INSERT INTO unit_hit VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', hits.map(h => [gameId, h.t, h.ak, h.at, h.ap, h.an, h.tk, h.tt, h.tp, h.tn, h.dmg, h.inf]));
        fillHeroTables(db, gameId, lines, ins);
        ins('INSERT INTO rs_lane VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)', sec.laneRows.map(r => [gameId, ...r]));
        ins(`INSERT INTO rs_hero VALUES (${Array(30).fill('?').join(', ')})`, sec.heroRows.map(r => [gameId, ...r]));
        ins('INSERT INTO rp_tower VALUES (?, ?, ?, ?, ?, ?)', sec.towerRows.map(r => [gameId, ...r]));
        db.prepare('INSERT INTO rp_game VALUES (?, ?, ?, ?, ?, ?, ?)').run(gameId, dem, bind(stat.size), stat.mtimeMs, until, units.length, hits.length);
        db.exec('COMMIT');
    } catch (e) {
        db.exec('ROLLBACK');
        throw e;
    }
    return { units: units.length, positions: store.db.prepare('SELECT count(*) AS n FROM unit_pos WHERE game_id = ?').get(gameId).n, hits: lines.filter(l => l.k === 'hit').length, end };
}

const ARMS = ['pro', 'pub'];

/** The arm of a replay with no log: `--arm`, else the folder `replay_fetch.js` filed it under (replays/pro, replays/pub). */
function armOf(dem, arm) {
    const a = arm ?? path.basename(path.dirname(dem));
    return ARMS.includes(a) ? a : undefined;
}

const DEM = /\.dem(\.zst)?$/;

/** Whether the store already holds this replay's rows for the game as the file is now (same size and mtime, same `until`, hero tables filled). */
function current(store, gameId, stat, until) {
    const r = store.db.prepare('SELECT size, mtime, until FROM rp_game WHERE game_id = ?').get(gameId);
    return !!r && Number(r.size) === stat.size && r.mtime === stat.mtimeMs && (until === undefined || Number(r.until) === until)
        && store.db.prepare('SELECT 1 FROM hero_pos WHERE game_id = ? LIMIT 1').get(gameId) !== undefined
        && store.db.prepare('SELECT 1 FROM rs_hero WHERE game_id = ? LIMIT 1').get(gameId) !== undefined
        && store.db.prepare('SELECT 1 FROM creep_hp WHERE game_id = ? LIMIT 1').get(gameId) !== undefined;
}

/** `hlog.js replay` for one .dem or .dem.zst: its log (same basename, .log, or game.log beside a remote job's replay) is ingested, then the last
 *  game of it (or `game`) gets the replay's rows. With no log, `arm` (pro | pub, default the folder name) makes a game of it: label
 *  `<arm>_<match id>` from the file name, a stub game row and the ten heroes (store.registerReplayGame). A replay already in the store as it is
 *  now is skipped unless `force`. Returns a line of what was written. */
async function replayDem(store, dem, { game, until, arm, force } = {}) {
    dem = path.resolve(dem);
    const st = fs.statSync(dem);
    const log = dem.replace(DEM, '.log');
    let gameId, gameNo, lines, roles;
    if (fs.existsSync(log)) {
        store.ingest(log);
        const games = store.query('SELECT game_id, game FROM games WHERE file = ? ORDER BY game', log);
        const g = game === undefined ? games[games.length - 1] : games.find(r => r.game === Number(game));
        if (!g) throw new Error(`no game ${game ?? ''} in ${log}`);
        ({ game_id: gameId, game: gameNo } = g);
        if (!force && current(store, gameId, st, until)) return `${path.basename(dem)} game ${gameNo}: in the store already (--force to read it again)`;
        lines = await readReplay(dem, until);
    } else {
        const a = armOf(dem, arm);
        if (!a) throw new Error(`no log beside ${dem} (${path.basename(log)}): a replay of a game with no log needs --arm pro|pub`);
        const id = path.basename(dem).match(/^(\d+)/)?.[1];
        if (!id) throw new Error(`${path.basename(dem)} does not start with a match id`);
        const old = store.query('SELECT game_id FROM games WHERE file = ?', dem)[0];
        if (!force && old && current(store, old.game_id, st, until)) return `${path.basename(dem)} game 1: in the store already (--force to read it again)`;
        lines = await readReplay(dem, until);
        roles = heroRoles(lines);
        gameId = store.registerReplayGame(dem, { label: `${a}_${id}`, players: roles.heroes, maxT: lines.find(l => l.k === 'end')?.t, swap: roles.swap });
        gameNo = 1;
    }
    const r = ingestReplay(store, gameId, dem, lines, st);
    if (roles) {
        const ins = store.db.prepare('INSERT INTO rp_hero VALUES (?, ?, ?, ?, ?, ?, ?, ?)');
        for (const h of roles.heroes) ins.run(...[gameId, h.pid, h.hero, h.team, h.lane, h.pos, h.nw10, roles.swap ? 1 : 0].map(v => (Number.isInteger(v) ? BigInt(v) : v)));
    }
    return `${path.basename(dem)} game ${gameNo}: ${r.units} units, ${r.positions} positions, ${r.hits} hits to ${r.end ? Math.round(r.end.t) : '?'} s`
        + `; ${r.end ? `${r.end.deathMatched} unit deaths matched to a combat log death entry (of ${r.end.deathEntries}, wards and summons among them)` : ''}`;
}

/** The .dem a `replay` argument names: a path to a .dem, a log (its sibling), or a run label of one log in the store. */
function demOf(store, arg, logOf) {
    if (DEM.test(arg)) return arg;
    const log = /\.log$/.test(arg) ? arg : logOf(store, arg);
    const dem = path.resolve(log).replace(/\.log$/, '.dem');
    if (!fs.existsSync(dem)) throw new Error(`no replay beside ${log} (${path.basename(dem)}): the game was not recorded`);
    return dem;
}

module.exports = { readReplay, ingestReplay, replayDem, demOf, EXE };
