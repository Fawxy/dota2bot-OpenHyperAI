'use strict';
// stand_vision.js on a hand-made pro game kept in a store file: pid 0 (Radiant sven, pos 1, bot lane) is unseen by Dire (hero_pos v3 0) until an attack released at 70.2 (hero_pos.lat) on a Dire lane creep
// (unit_hit at 70.25); it is seen from 70.4 to 71.4 and unseen again from 71.6. An attack at 62.2 is made while seen (v3 1 from 60 to 63) and is no moment; one at 90.2 on a hero is made from unseen.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const { Store } = require('../store');

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-vision-'));
const file = path.join(dir, 'replay.sqlite');
const store = new Store(file);
const dem = path.join(dir, 'pro_9.dem');
fs.writeFileSync(dem, '');
const players = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(pid => ({ pid, hero: pid === 0 ? 'sven' : 'tiny', team: pid < 5 ? 2 : 3 }));
const g = store.registerReplayGame(dem, { label: 'pro_9', players });
const db = store.db;
db.prepare('INSERT INTO rp_game (game_id) VALUES (?)').run(g);
for (const p of players) db.prepare('INSERT INTO rp_hero (game_id, pid, hero, team, lane, pos, nw10, swap) VALUES (?, ?, ?, ?, ?, ?, 0, 0)').run(g, p.pid, p.hero, p.team, p.pid === 0 ? 'bot' : 'mid', p.pid === 0 ? 1 : p.pid + 10);
const seenAt = t => (t >= 60 && t <= 63) || (t >= 70.4 && t <= 71.4) || (t >= 90.4 && t <= 91.4);
const latAt = t => (t >= 62.2 ? (t >= 90.2 ? 90.2 : t >= 70.2 ? 70.2 : 62.2) : null);
for (let i = 56 * 5; i <= 100 * 5; i++) {
    const t = Number((i / 5).toFixed(1));
    db.prepare('INSERT INTO hero_pos (game_id, t, pid, x, y, hp, maxhp, alive, v2, v3, act, lat) VALUES (?, ?, 0, 0, 0, 100, 100, 1, 1, ?, 1500, ?)').run(g, t, seenAt(t) ? 1 : 0, latAt(t));
    if (i % 5 === 0) db.prepare("INSERT INTO rs_hero (game_id, t, pid, team, lane, x, y, hp, mhp, tw_en, ec500, c_deaths) VALUES (?, ?, 0, 2, 'bot', 0, 0, 100, 100, 2000, 0, 0)").run(g, t);
}
const hit = db.prepare("INSERT INTO unit_hit (game_id, t, ak, ap, tk, tp, tt, tn, dmg, inf) VALUES (?, ?, 'hero', 0, ?, ?, 3, 'x', 40, '')");
hit.run(g, 62.25, 'lane', null);
hit.run(g, 70.25, 'lane', null);
hit.run(g, 90.25, 'hero', 5);
store.close?.();

test('attacks from unseen: the share seen after, by target, and the time seen; an attack made while seen is no moment', () => {
    const out = JSON.parse(execFileSync(process.execPath, [path.join(__dirname, '..', 'stand_vision.js'), '--db', file, '--arms', 'pro', '--groups', 'melee'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }));
    const a = out['pro|melee'].attacks;
    assert.strictEqual(a.from_unseen, 2);
    assert.deepStrictEqual(Object.keys(a.by_target).sort(), ['creep', 'hero']);
    assert.deepStrictEqual([a.by_target.creep.seen_after['0.2'], a.by_target.creep.seen_after['1'], a.by_target.creep.seen_after['2']], [1, 1, 0]);
    assert.strictEqual(a.by_target.creep.seen_duration_s.median, 1.4);
    assert.deepStrictEqual(out['pro|melee'].attack_hits_on_heroes, { from_unseen_n: 1, seen_n: 0, from_unseen_share: 1, loss5_after_unseen: 0, loss5_after_seen: null });
});
