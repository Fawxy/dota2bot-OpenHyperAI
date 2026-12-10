'use strict';
// Queries push_lanes and push_tower on one synthetic game, window 600 to 700.
// Radiant pid 0 (pos 1) pushes top 600-619 far from any tower, with pids 1-3 on the same push 600-609; then pushes mid 620-627
// beside Dire's mid tier 1 (id 3, at 524, 652) hitting the tower 620-623, a creep 624-625 and nothing 626-627; Dire pid 5 stands
// beside it from 626. The tower falls at 628; pid 0 logs HP 0 at 628-629 and comes back at its fountain at 641 with a death.
// Radiant's wave front is at the tower from 610 and far from it from 624. pid 4 (pos 5) is dead until 650.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;

function gameLines() {
    const out = [
        line(-90, 'bot pid=0 hero=sniper team=2 pos=1'),
        line(-90, 'bot pid=1 hero=lina team=2 pos=2'),
        line(-90, 'bot pid=2 hero=axe team=2 pos=3'),
        line(-90, 'bot pid=3 hero=bane team=2 pos=4'),
        line(-90, 'bot pid=4 hero=lion team=2 pos=5'),
        line(-90, 'bot pid=5 hero=zuus team=3 pos=1'),
        line(610.1, 'front team=2 top=0.5 topx=0 topy=0 mid=0.6 midx=600 midy=600 bot=0.5 botx=0 boty=0'),
        line(624.1, 'front team=2 top=0.5 topx=0 topy=0 mid=0.4 midx=-2000 midy=-2000 bot=0.5 botx=0 boty=0'),
        line(628.0, 'building_fall team=3 id=3 kind=tower tier=1'),
    ];
    for (let s = 600; s < 700; s++) {
        const t = s + 0.3;
        // pid 0
        if (s < 620) out.push(line(t, `snap pid=0 x=-4000 y=-4000 hp=90 deaths=0 mode=push_top`));
        else if (s < 628) {
            const tgt = s < 624 ? 'npc_dota_badguys_tower1_mid' : s < 626 ? 'npc_dota_creep_badguys_melee' : '';
            out.push(line(t, `snap pid=0 x=600 y=700 hp=80 deaths=0 mode=push_mid${tgt ? ' tgt=' + tgt : ''}`));
        } else if (s < 630) out.push(line(t, `snap pid=0 x=600 y=700 hp=0 deaths=0 mode=push_mid`));
        else if (s >= 641) out.push(line(t, `snap pid=0 x=-7000 y=-6700 hp=100 deaths=1 mode=farm`));
        // pids 1-3 join pid 0's top push for ten seconds
        for (const pid of [1, 2, 3]) out.push(line(t, `snap pid=${pid} x=-4000 y=-4000 hp=90 deaths=0 mode=${s < 610 ? 'push_top' : 'farm'}`));
        out.push(line(t, `snap pid=4 x=-4000 y=-4000 hp=${s < 650 ? 0 : 90} deaths=0 mode=farm`));
        out.push(line(t, `snap pid=5 x=${s >= 626 ? 700 : 5000} y=${s >= 626 ? 700 : 5000} hp=90 deaths=0 mode=defend_tower_mid`));
    }
    return out;
}

function load(lines) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-push-'));
    const file = path.join(dir, '2026-12-10T00-00-00-pv_A_onrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const read = name => fs.readFileSync(path.join(__dirname, '..', 'queries', name), 'utf8');

test('push_lanes: push seconds by lane among living seconds, and the seconds four of a team shared one lane push', () => {
    const rows = load(gameLines()).query(read('push_lanes.sql'), { batch: 'pv', from: 600, until: 700 }).map(r => ({ ...r }));
    const by = Object.fromEntries(rows.map(r => [r.pid, [r.live_s, r.push_s, r.top_s, r.mid_s, r.bot_s, r.stack_s]]));
    // pid 0: alive 600-627 and 641-699; its HP-0 snapshots are not living seconds.
    assert.deepStrictEqual(by[0], [87, 28, 20, 8, 0, 10]);
    assert.deepStrictEqual(by[1], [100, 10, 10, 0, 0, 10]);
    assert.deepStrictEqual(by[4], [50, 0, 0, 0, 0, 0]);
    assert.deepStrictEqual(by[5], [100, 0, 0, 0, 0, 0]);
    assert.strictEqual(rows.find(r => r.pid === 0).side, 'test');
});

test('push_tower: push seconds at a standing enemy tower by target, unopposed, with the wave, and a death within 8 s', () => {
    const rows = load(gameLines()).query(read('push_tower.sql'), { batch: 'pv', from: 600, until: 700 }).map(r => ({ ...r }));
    const r = rows.find(x => x.pid === 0);
    // 620-627 at the tower (the top push was far from any tower; 628 on it is fallen and the hero dead).
    assert.deepStrictEqual([r.at_s, r.tw_s, r.crp_s, r.hero_s, r.bld_s, r.none_s], [8, 4, 2, 0, 0, 2]);
    // pid 5 beside it from 626: 620-625 unopposed. The wave at the tower until the front moved at 624.
    assert.deepStrictEqual([r.open_s, r.open_tw_s, r.open_none_s, r.wave_s, r.died8], [6, 4, 0, 4, 1]);
    assert.strictEqual(rows.find(x => x.pid === 1).at_s, 0);
});
