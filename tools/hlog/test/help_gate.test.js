'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Store } = require('../store');

const line = (t, f) => `[HEV] t=${t.toFixed(3)} ev=${f}`;

test('help gate: runs by arm, branch, source mode and lethal', () => {
    const g = (t, f) => line(t, `choice pid=1 kind=help_gate lane=1 ${f}`);
    const lines = [
        line(0, 'bot pid=1 hero=h1 team=2 pos=1'),
        g(600, 'src=own want=1 go=1 slot=600 mode=retreat hpp=0.44 hbr=core dcls=lethal hbid=0.86 htgt=6 dtot=900 dttk=2.1'),
        g(610, 'src=own want=1 go=1 slot=610 mode=retreat hpp=0.40 hbr=core dcls=zone hbid=0.78 htgt=6 dtot=950 dttk=1.9'),
        g(620, 'src=own want=0 go=0 why=zone slot=620 mode=farm hpp=0.9 hbr=ally dcls=zone hbid=0.98 htgt=7 dtot=300'),
        line(630, 'choice pid=1 kind=join src=shadow want=1 go=0 why=off'),
    ];
    const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'hlog-hg-')), 'a.log');
    fs.writeFileSync(f, lines.join('\n') + '\n');
    const s = new Store(':memory:');
    s.ingest(f);
    s.refreshViews();
    const sql = fs.readFileSync(path.join(__dirname, '..', 'queries', 'help_gate.sql'), 'utf8');
    const rows = s.query(sql, { like: 'a.log' }).map(r => [r.src, r.branch, r.mode, r.want, r.go, r.why, r.lines, r.held, r.heroes, r.hpp, r.bid]);
    assert.deepStrictEqual(rows, [
        ['own', 'core', 'retreat', 1, 1, null, 2, 1, 1, 0.42, 0.82],
        ['own', 'ally', 'farm', 0, 0, 'zone', 1, 0, 1, 0.9, 0.98],
    ]);
    s.db.close();
});
