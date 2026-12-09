'use strict';
// Query won_fight_rows: the winners of each won fight at its end and over the 90 s after. One synthetic game, window 600 to 1000:
// Radiant pids 0-4, Dire pids 5-9. Dire 5 and 6 die beside Radiant's group at 700 and 705, Dire 7 alone in the top lane at 710; Radiant 4
// dies at 690 (net two: won). A death is a 40 s gap in the hero's snapshots, the counter rising at the next one (fragment ep_death).
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;

function hero(pid, death, place, extra = () => '') {
    const out = [];
    for (let t = 590; t <= 1010; t++) {
        if (death !== undefined && t > death && t < death + 40) continue;
        const n = death !== undefined && t >= death + 40 ? 1 : 0;
        const [x, y] = place(t);
        out.push(line(t, `snap pid=${pid} x=${x} y=${y} alive=1 hp=90 deaths=${n}${extra(t)}`));
    }
    return out;
}

function gameLines() {
    const group = () => [500, 500];
    return [
        ...[0, 1, 2, 3, 4].map(p => line(-90, `bot pid=${p} hero=sniper team=2 pos=${p + 1}`)),
        ...[5, 6, 7, 8, 9].map(p => line(-90, `bot pid=${p} hero=zuus team=3 pos=${p - 4}`)),
        // pid 0 pushes mid and hits the Dire mid tier 1 from 730 to 739; pid 1 pushes; pid 2 farms; pid 3 stands under Dire's top
        // tier 2, which is not open while their top tier 1 stands; pid 4 is dead at the fight's end.
        ...hero(0, undefined, group, t => ` mode=${t > 720 ? 'push_mid' : 'attack'}${t >= 730 && t <= 739 ? ' tgt=npc_dota_badguys_tower1_mid' : ''}`),
        ...hero(1, undefined, group, t => ` mode=${t > 720 ? 'push_mid' : 'attack'}`),
        ...hero(2, undefined, group, () => ' mode=farm'),
        ...hero(3, undefined, () => [0, 6000], () => ' mode=laning'),
        ...hero(4, 690, () => [-3000, -3000], () => ' mode=laning'),
        ...hero(5, 700, () => [0, 0]), ...hero(6, 705, () => [1000, 0]), ...hero(7, 710, () => [0, 5000]),
        ...hero(8, undefined, () => [6000, 6000]), ...hero(9, undefined, () => [6000, 6000]),
        line(718, 'front team=2 top=0.5 topx=-2000 topy=6000 mid=0.5 midx=300 midy=300 bot=0.5 botx=6000 boty=-3000'),
        line(760, 'building_fall team=3 id=3 kind=tower tier=1'),
    ];
}

function load(lines) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-wonfight-'));
    const file = path.join(dir, '2026-12-10T00-00-00-wf_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sql = fs.readFileSync(path.join(__dirname, '..', 'queries', 'won_fight_rows.sql'), 'utf8');

test('won_fight_rows: one row a winner; alive, place, the open tower, the wave and the modes after', () => {
    const rows = load(gameLines()).query(sql, { batch: 'wf', from: 600, until: 1000 }).map(r => ({ ...r }));
    assert.deepStrictEqual(rows.map(r => [r.team, r.t, r.pid]), [0, 1, 2, 3, 4].map(p => [2, 700, p]));
    const [r0, r1, r2, r3, r4] = rows;
    assert.deepStrictEqual([r0.built, r0.fall_t, r0.kills, r0.spread], [1, 760, 3, 5000], 'three enemy deaths, one 5,000 from the first');
    assert.deepStrictEqual([r0.alive, r0.fight_d, r0.tw_id, r0.tw_lane, r0.tw_tier, r0.tw_d, r0.wv_d, r0.wv_tw], [1, 707, 3, 'mid', 1, 154, 283, 417]);
    assert.deepStrictEqual([r0.mode0, r0.top_mode, r0.top_s, r0.push_s, r0.snaps, r0.tw_hit_s], ['attack', 'push_mid', 30, 30, 30, 10]);
    assert.deepStrictEqual([r1.push90_s, r1.tw_hit_s], [90, 0]);
    assert.deepStrictEqual([r2.top_mode, r2.push_s], ['farm', 0]);
    assert.deepStrictEqual([r3.tw_id, r3.tw_lane, r3.tw_tier], [0, 'top', 1], "the top tier 2 beside it is not open while their top tier 1 stands");
    assert.deepStrictEqual([r4.alive, r4.x, r4.tw_id, r4.top_mode, r4.snaps], [0, null, null, 'laning', 21], 'dead at the fight end, back at 730: 21 snapshots of the 30 s');
});

test('won_fight_rows: with the own death inside the window making it net one, no fight is won', () => {
    const lines = gameLines().filter(l => !/snap pid=7 /.test(l) || Number(l.match(/t=(\S+)/)[1]) <= 710);
    const kept = lines.concat(hero(7, undefined, () => [0, 5000]).filter(l => Number(l.match(/t=(\S+)/)[1]) > 710));
    assert.deepStrictEqual(load(kept).query(sql, { batch: 'wf', from: 600, until: 1000 }), []);
});
