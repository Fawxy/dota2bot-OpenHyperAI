'use strict';
// replay_check.js: last hits are credited the way the game credits them: to the owner of a unit that made the kill (by_own), not the unit's
// name or an illusion's hero, and a kill of the creep's own team is a deny, never a last hit.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');
const { ingestReplay } = require('../replay');
const { check } = require('../replay_check');

const unit = (uid, team, extra) => ({ k: 'unit', uid, ent: 1, kind: 'lane', team, type: 'melee', name: 'n', t0: 60, x0: 0, y0: 0, maxhp: 500, end: 'death', t1: 100, x1: 0, y1: 0, hp: 5, kdt: 0, ...extra });

test('a boar\'s kill is its owner\'s last hit, an illusion\'s the illusion owner\'s, and a deny is neither; the replay\'s counter is read as given', () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-rpc-'));
    const dem = path.join(dir, '1.dem');
    fs.writeFileSync(dem, '');
    fs.writeFileSync(path.join(dir, '1.json'), JSON.stringify({ heroes: [{ slot: 0, lh10: 3 }, { slot: 3, lh10: 1 }, { slot: 129, lh10: 0 }] }));
    const store = new Store(':memory:');
    const gameId = store.registerReplayGame(dem, { label: 'pro_1', players: [0, 3, 6].map(pid => ({ pid, hero: `h${pid}`, team: pid < 5 ? 2 : 3 })), maxT: 700 });
    ingestReplay(store, gameId, dem, [
        unit('1.0', 3, { by_kind: 'hero', by_team: 2, by_pid: 0 }),
        unit('2.0', 3, { by_kind: 'unknown', by_team: 2, by_name: 'boar', by_own: 0 }),
        unit('3.0', 2, { by_kind: 'unknown', by_team: 2, by_name: 'boar', by_own: 0 }),
        unit('4.0', 3, { by_kind: 'hero', by_team: 2, by_pid: 6, by_illusion: 1, by_own: 3 }),
        unit('5.0', 3, { by_kind: 'hero', by_team: 2, by_pid: 0, t1: 650 }),
        { k: 'kill', t: 120, pid: 0, tn: 'ward', tt: 3 },
        { k: 'kill', t: 130, pid: 0, tn: 'ward', tt: 2 },
        { k: 'kill', t: 650, pid: 0, tn: 'ward', tt: 3 },
        { k: 'hs', t: 599.8, h: [[0, 0, 0, 1, 1, 1, 1, 1, 0, 1, 0, 0, 0, 4, 1]] },
        { k: 'hs', t: 700, h: [[0, 0, 0, 1, 1, 1, 1, 1, 0, 1, 0, 0, 0, 9, 1]] },
        { k: 'end', netTick: 1, t: 720, deathEntries: 0, deathMatched: 0 },
    ]);
    const rows = Object.fromEntries(check(store).map(r => [r.pid, r]));
    assert.deepStrictEqual([0, 3, 6].map(p => rows[p].lh_lane), [2, 1, 0]);
    assert.strictEqual(rows[0].lh_full, 3, 'an enemy ward within 600 s adds one; the hero\'s own team\'s ward and a later one do not');
    assert.deepStrictEqual([rows[0].lh_ctr, rows[3].lh_ctr], [4, null], 'the counter at 600 s, none for a hero with no row');
});

test('a store made before by_own, lh and dn existed gets the columns when opened, with its rows kept', () => {
    const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-rpm-')), 'old.sqlite');
    let store = new Store(file);
    store.db.exec("INSERT INTO rp_unit (game_id, uid) VALUES (1, 'a'); ALTER TABLE rp_unit DROP COLUMN by_own; ALTER TABLE hero_pos DROP COLUMN lh; ALTER TABLE hero_pos DROP COLUMN dn");
    store.close();
    store = new Store(file);
    const cols = t => store.db.prepare(`PRAGMA table_info(${t})`).all().map(c => c.name);
    assert.deepStrictEqual([cols('rp_unit').at(-1), cols('hero_pos').slice(-2)], ['by_own', ['lh', 'dn']]);
    assert.strictEqual(store.query('SELECT count(*) AS n FROM rp_unit')[0].n, 1);
    store.close();
});
