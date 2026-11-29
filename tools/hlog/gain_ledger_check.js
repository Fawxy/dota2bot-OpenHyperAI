'use strict';
// `node gain_ledger_check.js <store file>`: @gain_ledger (per=hero) total gold at minute 10 of each pro or public hero (every source but sales and
// death loss, plus passive) against OpenDota's gold_t[10] in the `.json` beside its replay, the same grade as replay_check.js's gold column:
// prints the share within 3% and 5%, and how many heroes differ from replay_check's own sum by more than 1 gold.
const fs = require('fs');
const path = require('path');
const { Store } = require('./store');
const { check } = require('./replay_check');

const slotOf = pid => (pid < 5 ? pid : 128 + pid - 5);

if (require.main === module) {
    const store = new Store(path.resolve(process.argv[2]));
    const sql = fs.readFileSync(path.join(__dirname, 'queries', 'gain_ledger.sql'), 'utf8');
    const rows = store.query(sql, { per: 'hero', arm: 'pro,pub' }).filter(r => r.minute === 10 && r.source === 'total');
    const files = new Map(store.query('SELECT label, file FROM games').map(g => [g.label, g.file]));
    const ref = new Map(check(store).map(r => [`${r.label}:${r.pid}`, r.gold_model]));
    const errs = [];
    let apart = 0;
    for (const r of rows) {
        const side = files.get(r.game).replace(/\.dem(\.zst)?$/, '.json');
        if (!fs.existsSync(side)) continue;
        const h = JSON.parse(fs.readFileSync(side, 'utf8')).heroes.find(x => x.slot === slotOf(Number(r.pid)));
        if (!h || h.gold10 === null) continue;
        errs.push(Math.abs(r.gold - h.gold10) / h.gold10);
        if (Math.abs(r.gold - ref.get(`${r.game}:${r.pid}`)) > 1) apart++;
    }
    const within = x => errs.filter(e => e <= x).length;
    console.log(`${errs.length} heroes in ${new Set(rows.map(r => r.game)).size} games: within 3% ${within(0.03)}, within 5% ${within(0.05)}; ${apart} differ from replay_check by more than 1 gold`);
    store.close();
}
