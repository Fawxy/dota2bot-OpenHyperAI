'use strict';
// Query hero_activity (not the view hero_minute, a row per hero and minute): a hero's seconds by what it was doing, the order its categories are tested in, and the window. A synthetic log: Radiant
// sniper (pid 0, pos 2) and lion (pid 1, pos 5) in the seat `rad`, Dire zuus (pid 5, pos 2). Window from 600 to 720, bands of 60 s.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const CREEP = 'npc_dota_creep_badguys_melee';

/** One snapshot a second from t0 over the segments, plus the closing one. A segment: n seconds with these fields; dx moves the hero that far a second. */
function run(pid, t0, segs, { lh = 0, nw = 0, lhAt = [], nwStep = 0 } = {}) {
    const out = [];
    let t = t0, x, y, last;
    const snap = (s) => {
        const hits = lh + lhAt.filter(a => a <= t).length;
        out.push(line(t, `snap pid=${pid} x=${x} y=${y} alive=${s.alive ?? 1} hp=90 mode=${s.mode ?? 'laning'}${s.tgt ? ` tgt=${s.tgt}` : ''} lh=${hits} nw=${nw + nwStep * (t - t0)}`));
    };
    for (const s of segs) {
        for (let i = 0; i < s.n; i++, t++) {
            if (x === undefined || i === 0) [x, y] = s.at ?? [x, y];
            snap(s);
            x += s.dx ?? 0;
            last = s;
        }
    }
    snap(last);
    return out;
}

function gameLines() {
    const mid = [0, 0];
    return [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=2'), line(-90, 'bot pid=1 hero=lion team=2 pos=5'), line(-90, 'bot pid=5 hero=zuus team=3 pos=2'),
        // Before `from` and after `until`: an interval starting outside the window is not read.
        ...run(0, 590, [{ n: 10, tgt: CREEP, at: mid }]).slice(0, 10),
        ...run(0, 600, [
            { n: 21, tgt: CREEP, mode: 'retreat', at: mid },             // a creep target is tested before retreat
            { n: 10, tgt: CREEP, at: mid },
            { n: 5, tgt: 'npc_dota_neutral_ogre_seal', at: mid },
            { n: 2, tgt: 'npc_dota_hero_ogre_magi', at: mid },           // a hero whose name holds a neutral word is a hero
            { n: 1, tgt: 'npc_dota_badguys_tower1_mid', mode: 'attack', at: mid }, // attack mode is tested before the building
            { n: 2, tgt: 'npc_dota_badguys_tower1_mid', at: mid },
            { n: 2, mode: 'retreat', at: mid },
            { n: 3, mode: 'farm', at: mid },
            { n: 3, mode: 'farm', dx: 100 },
            { n: 3, mode: 'push_mid', dx: 100 },
            { n: 2, mode: 'defend_ally', dx: 100 },
            { n: 5, tgt: CREEP, at: [-6900, -6400] },                     // its own fountain: base, before the creep
            { n: 1, tgt: CREEP, alive: 0, at: mid },                      // dead before everything
            { n: 60, mode: 'laning', at: mid },                           // 660 to 720: stands
        ], { lh: 5, lhAt: [610, 620, 630], nw: 1000, nwStep: 10 }),
        ...run(0, 721, [{ n: 5, tgt: 'npc_dota_neutral_ogre_seal', at: mid }]),
        // Lion: 20 s on a creep, a 10 s gap (a dead bot logs nothing), then standing.
        ...run(1, 600, [{ n: 20, tgt: CREEP, at: mid }]),
        ...run(1, 630, [{ n: 90, mode: 'laning', at: mid }]),
        // Dire's zuus: standing at Radiant's fountain is no base; at Dire's it is; then it walks.
        ...run(5, 600, [
            { n: 10, mode: 'farm', at: [-6900, -6400] },
            { n: 5, mode: 'farm', at: [6900, 6300] },
            { n: 45, mode: 'farm', dx: 100, at: [0, 0] },
            { n: 60, mode: 'farm', dx: 100 },
        ]),
    ];
}

function load() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-hero-minute-'));
    const file = path.join(dir, '2026-12-09T00-00-00-hm_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, gameLines().sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sql = fs.readFileSync(path.join(__dirname, '..', 'queries', 'hero_activity.sql'), 'utf8');
const rows = (store, p = {}) => store.query(sql, { batch: 'hm', from: 600, until: 720, band: 60, ...p }).map(r => ({ ...r }));
const pick = (r, ...k) => k.map(c => r[c]);
const cols = ['s_creep', 's_neutral', 's_building', 's_hero', 's_walk', 's_walk_lane', 's_walk_farm', 's_walk_other', 's_stand', 's_retreat', 's_base', 's_dead'];

test('hero_activity: each category in its order, by role, side and band; nothing outside the window', () => {
    const r = rows(load());
    assert.deepStrictEqual(r.map(x => [x.arm, x.side, x.role, x.band]), [
        ['off', 'opp', 'core', 600], ['off', 'opp', 'core', 660],
        ['off', 'test', 'core', 600], ['off', 'test', 'core', 660],
        ['off', 'test', 'supp', 600], ['off', 'test', 'supp', 660],
    ]);
    const get = (side, role, band) => r.find(x => x.side === side && x.role === role && x.band === band);
    const core = get('test', 'core', 600);
    assert.deepStrictEqual([core.hero_games, core.hero_secs], [1, 60], 'the second before `from` and the ones after `until` are not read');
    assert.deepStrictEqual(pick(core, ...cols), [31, 5, 2, 3, 8, 3, 3, 2, 3, 2, 5, 1]);
    assert.deepStrictEqual(pick(core, 'lh_min', 'nw_min'), [3, 600]);
    assert.deepStrictEqual(pick(get('test', 'core', 660), 's_stand', 's_neutral', 'lh_min', 'nw_min'), [60, 0, 0, 600]);
    assert.deepStrictEqual(pick(get('test', 'supp', 600), 's_creep', 's_dead', 's_stand'), [20, 10, 30], 'a gap in the snapshots is dead time');
    const dire = get('opp', 'core', 600);
    assert.deepStrictEqual(pick(dire, 's_base', 's_stand', 's_walk_farm'), [5, 9, 46], 'each team has its own fountain');
    assert.strictEqual(get('opp', 'core', 660).s_walk_farm, 60);
});

test('hero_activity: defaults are 600 to 1200 in bands of 300', () => {
    const r = load().query(sql, { batch: 'hm' }).map(x => ({ ...x }));
    assert.deepStrictEqual([...new Set(r.map(x => x.band))], [600]);
});
