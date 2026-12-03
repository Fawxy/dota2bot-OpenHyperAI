'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;
const read = (name) => fs.readFileSync(path.join(__dirname, '..', 'queries', `${name}.sql`), 'utf8');

function store(lines) {
    const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-assist-')), 'a.log');
    fs.writeFileSync(f, lines.sort((a, b) => Number(a.match(/t=([\d.]+)/)[1]) - Number(b.match(/t=([\d.]+)/)[1])).join('\n') + '\n');
    const s = new Store(':memory:');
    s.ingest(f);
    s.refreshViews();
    return s;
}

const snap = (t, pid, { x = 1000, y = -6000, hp = 80, deaths = 0 }) =>
    line(t, `snap pid=${pid} x=${x} y=${y} alive=1 hp=${hp} mode=laning d=0.3 deaths=${deaths} ln=bot ol=0 ar=500 hit=0`);
const assist = (t, pid, slot, want, why, hep, pick = '') =>
    line(t, `choice pid=${pid} kind=assist go=0 want=${want} why=${why} src=shadow lane=3 slot=${slot} apid=1 hep=${hep} aehp=0.5 ahd=600 apd=150 hhp=0.9 amn=200 amx=300 mode=laning aet=0 aen=1 aal=2 adis=0${pick}`);
const cast = (t, pid, ab) => line(t, `cast pid=${pid} ab=${ab} cl=key`);
// A hero alive from `from` to `at` and back at its fountain (the deaths counter up) 30 s later: its death is dated at `at`.
const dies = (pid, from, at) => [
    ...Array.from({ length: at - from + 1 }, (_, i) => snap(from + i, pid, { hp: 30 })),
    snap(at + 1, pid, { hp: 0 }),
    snap(at + 30, pid, { x: 6928, y: 6372, hp: 100, deaths: 1 }),
];

function lines() {
    const out = [
        line(0, 'bot pid=1 hero=h1 team=2 pos=1'), line(0, 'bot pid=2 hero=h2 team=2 pos=4'), line(0, 'bot pid=3 hero=h3 team=2 pos=5'),
        line(0, 'bot pid=6 hero=h6 team=3 pos=3'), line(0, 'bot pid=7 hero=h7 team=3 pos=4'),
    ];
    // 105: support pid 2's wanted line for a situation that began at 100. Its hex at 101 is before the line and its item is no
    // spell: the impale at 106.5 is the cast. The partner's cast at 107 is pcast3. Enemy 6 dies at 111, inside 8 s of the line
    // and outside 8 s of the slot.
    out.push(assist(105, 2, 100, 1, 'off', 6, ' asl=lion_impale:k:100:0 asp=lion_impale ask=k asc=100 asd=0 aov=-20 aoe=100 aon=100'));
    out.push(cast(101, 2, 'lion_voodoo'), cast(105.5, 2, 'item_magic_stick'), cast(106.5, 2, 'lion_impale'), cast(107, 1, 'h1_spell'));
    out.push(...dies(6, 95, 111));
    // 300: support pid 3's wanted line; its only cast is 4 s later, the partner casts nothing, enemy 7 lives.
    out.push(assist(300, 3, 300, 1, 'off', 7, ' asl=h3_nuke:d:90:0 asp=h3_nuke ask=d asc=90 asd=150 aov=10 aoe=110 aon=110'));
    out.push(cast(304, 3, 'h3_nuke'));
    // 415: pid 2's unwanted line for the slot at 400, written at its close: the joins start at the slot, so the cast at 401 and
    // enemy 7's death at 407 count, neither of which is within reach of the line's own time.
    out.push(assist(415, 2, 400, 0, 'mana', 7, ' acd=1 acr=6.5 amc=100'));
    // 430: pid 3's unwanted line, its spell on cooldown.
    out.push(assist(436, 3, 430, 0, 'cooldown', 6, ' acd=1 acr=3'));
    out.push(cast(401, 2, 'lion_mana_drain'));
    out.push(...dies(7, 290, 407));
    for (const t of [95, 300, 400, 450]) for (const pid of [1, 2, 3]) out.push(snap(t, pid, { x: 500 }));
    return out;
}

test('assist rows: casts and the death are joined from the line when wanted and from the slot when not', () => {
    const s = store(lines());
    const rows = s.query(read('assist_rows'), { like: '%', batch: null, pid: null });
    s.db.close();
    assert.deepStrictEqual(rows.map((r) => [r.pid, r.pos, r.t0, r.want, r.why, r.hep, r.cast3, r.same, r.pcast3, r.died, r.amc]), [
        [2, 4, 105, 1, 'off', 6, 'lion_impale', 1, 'h1_spell', 1, null],
        [3, 5, 300, 1, 'off', 7, null, 0, null, 0, null],
        [2, 4, 400, 0, 'mana', 7, 'lion_mana_drain', 0, null, 1, 100],
        [3, 5, 430, 0, 'cooldown', 6, null, 0, null, 0, null],
    ]);
});

test('assist shadow: per game counts by why, and the wanted ones as shares', () => {
    const s = store(lines());
    const out = s.query(read('assist_shadow'), { like: '%', batch: null });
    s.db.close();
    assert.strictEqual(out.length, 1);
    const r = out[0];
    assert.deepStrictEqual([r.team, r.grp, r.games, r.n, r.want, r.range, r.mana, r.cooldown, r.block, r.nospell, r.disabled], [2, 'supports', 1, 4, 2, 0, 1, 1, 0, 0, 0]);
    assert.deepStrictEqual([r.cast, r.same, r.key, r.over_c, r.over_e, r.died, r.died_cast, r.died_nocast], [0.5, 0.5, 0.5, 0.5, 1, 0.5, 1, 0]);
});
