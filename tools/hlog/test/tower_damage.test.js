'use strict';
// Query tower_damage: the enemy tower HP a team took, all of it and with a hero of its near. One synthetic game, window 600 to 1000.
// Dire's mid tier 1 (id 3, at 524, 652) loses 300 to creeps alone at 650; 100 at 670, with Radiant pid 1 at 1,300 from it all game
// and pid 0 arriving a second after; 400 with pid 0 beside it at 700; and falls at 760, two seconds after pid 0 left. Its top tier 1
// (id 0) is hit before the window and rises once (no drop). Radiant's top tier 1 loses 200 to Dire pid 5, whose snapshot shows it dead.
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
        line(-90, 'bot pid=1 hero=lion team=2 pos=5'),
        line(-90, 'bot pid=5 hero=zuus team=3 pos=1'),
        line(1, 'tower_hp team=3 id=3 hp=1800 mx=1800'),
        line(1, 'tower_hp team=3 id=0 hp=1800 mx=1800'),
        line(1, 'tower_hp team=2 id=0 hp=1800 mx=1800'),
        line(550, 'tower_hp team=3 id=0 hp=1500 mx=1800'),
        line(620, 'tower_hp team=3 id=0 hp=1550 mx=1800'),
        line(650, 'tower_hp team=3 id=3 hp=1500 mx=1800'),
        line(670, 'tower_hp team=3 id=3 hp=1400 mx=1800'),
        line(700, 'tower_hp team=3 id=3 hp=1000 mx=1800'),
        line(760, 'tower_hp team=3 id=3 hp=0'),
        line(760, 'building_fall team=3 id=3 kind=tower tier=1'),
        line(800, 'tower_hp team=2 id=0 hp=1600 mx=1800'),
    ];
    for (let t = 590; t <= 1000; t++) {
        // pid 0 stands beside the mid tower from 671 to 757; pid 5 stands at Radiant's top tier 1 but is dead (hp 0) at 800.
        const [x, y] = t >= 671 && t <= 757 ? [600, 700] : [-4000, -4000];
        out.push(line(t, `snap pid=0 x=${x} y=${y} hp=90`));
        out.push(line(t, `snap pid=1 x=1824 y=652 hp=90`));
        out.push(line(t, `snap pid=5 x=-6300 y=1800 hp=${t >= 795 && t <= 805 ? 0 : 90}`));
    }
    return out;
}

function load(lines) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-towerdmg-'));
    const file = path.join(dir, '2026-12-10T00-00-00-td_A_offrad_1.log');
    const at = l => Number(l.match(/t=(\S+)/)[1]);
    fs.writeFileSync(file, lines.sort((x, y) => at(x) - at(y)).join('\n') + '\n');
    const store = new Store(':memory:');
    store.ingest(file);
    store.refreshViews();
    return store;
}
const sql = fs.readFileSync(path.join(__dirname, '..', 'queries', 'tower_damage.sql'), 'utf8');

test('tower_damage: drops between a tower\'s lines in the window, the share with a hero near, and towers fallen', () => {
    const rows = load(gameLines()).query(sql, { batch: 'td', from: 600, until: 1000 }).map(r => ({ ...r }));
    const by = Object.fromEntries(rows.map(r => [r.team, [r.hp_lost, r.hp_near, r.fallen]]));
    // Radiant: only the 400 at 700 is near. Not the 670 drop (pid 1 at 1,300 is past the radius, pid 0 came after) nor the fall (pid 0
    // gone two seconds before); the 300 before 600 and the rise are not counted.
    assert.deepStrictEqual(by[2], [1800, 400, 1]);
    // Dire: 200 off Radiant's top tier 1, its only hero there dead in the second before.
    assert.deepStrictEqual(by[3], [200, 0, 0]);
});
