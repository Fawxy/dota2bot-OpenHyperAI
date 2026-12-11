const test = require('node:test');
const assert = require('node:assert');
const path = require('path');
const ts = require('typescript');
const { runChecks, compare, pruned } = require('../check.js');

const ROOT = '/v';
const HUM = '/v/typescript/bots/FunLib/humaniser';

const DECIDER = 'export interface Row { name: string; wants(): number | undefined; begin(): boolean; step(): boolean; }\n';
const TASKS = 'export function Start(bot: object, opts: { name: string }, body: () => void): boolean { return true; }\nexport function Begin(row: string, f: () => boolean): boolean { return f(); }\n';
const SAFE_GATHER = 'export function gather(): void {}\n';
const BASE = { 'decider.ts': DECIDER, 'tasks.ts': TASKS, 'safe_gather.ts': SAFE_GATHER };

/** Runs every check over virtual humaniser files (`files`: name -> source), Lua files and hlog files. */
function run({ files = {}, lua = [], registry = {}, events, hlog = [] } = {}) {
    const all = { ...BASE, ...files };
    const abs = (name) => path.join(HUM, name);
    const host = ts.createCompilerHost({});
    const read = host.getSourceFile.bind(host);
    const exists = host.fileExists.bind(host);
    host.fileExists = (f) => Object.keys(all).some((n) => abs(n) === f) || exists(f);
    const dirs = host.directoryExists ? host.directoryExists.bind(host) : () => false;
    host.directoryExists = (d) => d === HUM || dirs(d);
    host.realpath = (f) => f;
    host.getSourceFile = (f, target) => {
        const name = Object.keys(all).find((n) => abs(n) === f);
        return name ? ts.createSourceFile(f, all[name], target, true) : read(f, target);
    };
    const program = ts.createProgram(Object.keys(all).map(abs), { strict: true, noEmit: true, target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }, host);
    program.getTypeChecker();
    if (process.env.DBG) console.log(ts.getPreEmitDiagnostics(program).map((d) => ts.flattenDiagnosticMessageText(d.messageText, '\n')));
    return runChecks(program, {
        root: ROOT,
        scope: HUM,
        registry: { rows: registry },
        inBots: (f) => path.resolve(f).startsWith('/v/typescript/bots/'),
        luaFiles: lua.map(([file, text]) => ({ file, text })),
        events,
        eventsFile: 'typescript/bots/FunLib/humaniser/events.ts',
        eventLines: {},
        hlogFiles: hlog.map((text, i) => ({ file: `tools/hlog/f${i}.js`, text })),
    });
}

const names = (findings, check) => findings.filter((f) => f.check === check).map((f) => f.symbol).sort();

// A row file that is clean on every row check; a case adds its one fault to it.
const ROW_OK = [
    'import { Row } from "./decider";',
    'import * as Tasks from "./tasks";',
    'function start(): boolean { return Tasks.Start({}, { name: "x" }, () => {}); }',
    'function rowBegin(): boolean { return start(); }',
    'function rowWants(): number | undefined { return undefined; }',
    'function rowStep(): boolean { return true; }',
    'export const ROW: Row = { name: "x", wants: rowWants, begin: rowBegin, step: rowStep };',
].join('\n');
const REG = { 'x_row.ts': [] };

test('laning-think: a defined Think is flagged, Think = nil and a comment are not', () => {
    const lua = (text) => [['bots/mode_laning_generic.lua', text]];
    assert.deepStrictEqual(names(run({ lua: lua('if own then\n\tfunction Think()\n\tend\nend') }), 'laning-think'), ['function Think']);
    assert.deepStrictEqual(names(run({ lua: lua('local function Think() end') }), 'laning-think'), ['function Think']);
    assert.deepStrictEqual(names(run({ lua: lua('GetDesire, Think = E(GetDesire), E(Think)') }), 'laning-think'), ['Think = <value>']);
    assert.deepStrictEqual(names(run({ lua: lua('-- function Think() end\nThink = nil\nlocal s = "function Think()"\nX.Think = f\nlocal function LastHitThink() end') }), 'laning-think'), []);
});

test('laning-think: only the laning mode file is held to it', () => {
    assert.deepStrictEqual(names(run({ lua: [['bots/mode_farm_generic.lua', 'function Think() end']] }), 'laning-think'), []);
});

test('global-think: _G.Think in Lua and TS is flagged; clearing it and a mode file\'s own Think are not', () => {
    const lua = [
        ['bots/FunLib/a.lua', '_G.Think = function() end'],
        ['bots/FunLib/b.lua', '_G["Think"] = f'],
        ['bots/FunLib/c.lua', 'rawset(_G, "Think", f)'],
        ['bots/FunLib/clear.lua', 'rawset(_G, "Think", nil)\n_G.Think = nil\n-- _G.Think = f'],
        ['bots/mode_ward_generic.lua', 'function Think() end'],
    ];
    const f = run({ lua, files: { 'g.ts': 'declare const _G: any; (_G as any).Think = () => 1;\n_G["Think"] = 1;\nrawset(_G, "Think", () => 1);\ndeclare function rawset(t: any, k: string, v: any): void;' } });
    assert.deepStrictEqual(
        f.filter((x) => x.check === 'global-think').map((x) => x.file),
        ['bots/FunLib/a.lua', 'bots/FunLib/b.lua', 'bots/FunLib/c.lua', 'typescript/bots/FunLib/humaniser/g.ts', 'typescript/bots/FunLib/humaniser/g.ts', 'typescript/bots/FunLib/humaniser/g.ts'],
    );
    const clean = run({ files: { 'g.ts': 'declare const _G: any; declare function rawset(t: any, k: string, v: any): void;\nrawset(_G, "Think", undefined);\n_G.Think = undefined;' } });
    assert.deepStrictEqual(names(clean, 'global-think'), []);
});

test('attack-desire: a GetDesire with no Think is flagged, the pair is not', () => {
    const lua = (text) => [['bots/mode_attack_generic.lua', text]];
    assert.deepStrictEqual(names(run({ lua: lua('function GetDesire() return 0 end\nGetDesire, Think = E(GetDesire), E(Think)') }), 'attack-desire'), ['GetDesire without Think']);
    assert.deepStrictEqual(names(run({ lua: lua('if o then\n\tfunction GetDesire() end\n\tfunction Think() end\nend') }), 'attack-desire'), []);
    assert.deepStrictEqual(names(run({ lua: lua('-- function GetDesire() end') }), 'attack-desire'), []);
});

test('own-canbeseen: the bot\'s own CanBeSeen is flagged unless marked; another unit\'s is not', () => {
    const src = [
        'declare function GetBot(): { CanBeSeen(): boolean };',
        'declare const bot: { CanBeSeen(): boolean };',
        'declare const enemy: { CanBeSeen(): boolean };',
        'export function a() { return bot.CanBeSeen(); }',
        'export function b() { return GetBot().CanBeSeen(); }',
        'export function c() { return enemy.CanBeSeen(); }',
        'export function d() { return bot.CanBeSeen(); } // shape-ok: bot is the enemy in this scope',
        '// shape-ok: same here',
        'export function e() { return bot.CanBeSeen(); }',
        '// shape-ok:',
        'export function f() { return bot.CanBeSeen(); }',
    ].join('\n');
    assert.deepStrictEqual(names(run({ files: { 'c.ts': src } }), 'own-canbeseen'), ['a:bot.CanBeSeen', 'b:GetBot().CanBeSeen', 'f:bot.CanBeSeen']);
});

test('row-registry: a ROW of the decider\'s Row type must be registered; another Row type is ignored; a stale entry fails', () => {
    const other = 'export interface Row { name: string }\nexport const ROW: Row = { name: "lane" };';
    const f = run({ files: { 'x_row.ts': ROW_OK, 'lane_table.ts': other } });
    assert.deepStrictEqual(names(f, 'row-registry'), ['unregistered:x_row.ts']);
    assert.deepStrictEqual(names(run({ files: { 'x_row.ts': ROW_OK }, registry: REG }), 'row-registry'), []);
    assert.deepStrictEqual(names(run({ files: { 'x_row.ts': ROW_OK }, registry: { ...REG, 'gone_row.ts': [] } }), 'row-registry'), ['stale:gone_row.ts']);
});

test('safe-gather, row-imports and row-scans: flagged in a row and its helper, not in a file that is no row\'s', () => {
    const files = {
        'x_row.ts': ROW_OK.replace('import * as Tasks', 'import * as SafeGather from "./safe_gather";\nimport * as YHelper from "./y_helper";\nimport * as Tasks') + '\nexport function g(u: any) { SafeGather.gather(); YHelper.h(); return u.GetNearbyHeroes(1200, true, 0); }',
        'x_help.ts': 'export function scan(u: any) { return GetUnitList(1); }\ndeclare function GetUnitList(n: number): any[];',
        'y_row.ts': ROW_OK.replace('"x"', '"y"') + '\nimport * as YHelper from "./y_helper";',
        'y_helper.ts': 'export function h() {}',
        'free.ts': 'export function s(u: any) { return u.GetNearbyHeroes(1, true, 0); }',
    };
    const f = run({ files, registry: { 'x_row.ts': ['x_help.ts'], 'y_row.ts': ['y_helper.ts'] } });
    assert.deepStrictEqual(names(f, 'safe-gather'), ['import:safe_gather']);
    assert.deepStrictEqual(names(f, 'row-imports'), ['import:y_helper.ts']);
    assert.deepStrictEqual(names(f, 'row-scans'), ['g:GetNearbyHeroes', 'scan:GetUnitList']);
});

test('row-begin: a Row\'s begin called outside the decider, and a start outside the begin path, are flagged', () => {
    const wantsStarts = ROW_OK.replace('function rowWants(): number | undefined { return undefined; }', 'function rowWants(): number | undefined { Tasks.Start({}, { name: "x" }, () => {}); return undefined; }');
    const files = {
        'x_row.ts': wantsStarts,
        'caller.ts': 'import { ROW } from "./x_row";\nexport function go() { return ROW.begin(); }',
        'decider_user.ts': 'import { Begin } from "./tasks";\nexport function d() { return Begin("x", () => true); }',
    };
    const f = run({ files, registry: REG });
    assert.deepStrictEqual(names(f, 'row-begin').sort(), ['Tasks.Begin:d', 'Tasks.Start:rowWants', 'begin:go']);
    // `start` is shared by begin and wants here, so it is no longer the begin path alone.
    const shared = ROW_OK.replace('function rowWants(): number | undefined { return undefined; }', 'function rowWants(): number | undefined { start(); return undefined; }');
    assert.deepStrictEqual(names(run({ files: { 'x_row.ts': shared }, registry: REG }), 'row-begin'), ['Tasks.Start:start']);
});

test('row-begin: a start of a row\'s task by name from a file that is no row is flagged, another task is not; the decider may begin', () => {
    const files = {
        'x_row.ts': ROW_OK,
        'job.ts': 'import * as Tasks from "./tasks";\nexport function a() { Tasks.Start({}, { name: "x" }, () => {}); Tasks.Start({}, { name: "rune" }, () => {}); }',
        'decider.ts': DECIDER + 'import * as Tasks from "./tasks";\nimport { Row as R } from "./decider";\nexport function b(r: R) { return Tasks.Begin("x", () => r.begin()); }',
    };
    assert.deepStrictEqual(names(run({ files, registry: REG }), 'row-begin'), ['Tasks.Start:a:x']);
});

test('row-begin: a clean row passes all row checks', () => {
    const f = run({ files: { 'x_row.ts': ROW_OK }, registry: REG });
    assert.deepStrictEqual(f, []);
});

test('phase-keys: a phase outside PHASES and an unused key are flagged; verb labels count as use', () => {
    const rowWithPhases = (phases, body) =>
        ROW_OK + `\nexport const PHASES: Record<string, string> = ${phases};\ninterface P { label?: string; phase?: string }\nexport function f(p: P, ctx: { label(l: string): void }) {\n${body}\n}`;
    const body = 'if (p.label === "walk") return; p.phase = "go"; ctx.label("lurk");';
    const f = run({ files: { 'x_row.ts': rowWithPhases('{ walk: "hard", go: "hard", idle: "hard" }', body) }, registry: REG });
    assert.deepStrictEqual(names(f, 'phase-keys'), ['unlisted:lurk', 'unused:idle']);
    const verbs = 'declare const h: { label?: (l: string) => void };\nexport function v() { h.label?.("idle"); }';
    const g = run({ files: { 'x_row.ts': rowWithPhases('{ walk: "hard", go: "hard", idle: "hard" }', 'if (p.label === "walk") return; p.phase = "go";'), 'job_verbs.ts': verbs }, registry: REG });
    assert.deepStrictEqual(names(g, 'phase-keys'), []);
});

test('phase-keys: a line-kind literal passed to a log helper is not a phase', () => {
    const src = ROW_OK + '\nexport const PHASES: Record<string, string> = { walk: "hard" };\nexport function jobLine(phase: string) { return phase === "start" ? "s" : "walk"; }\nexport function w(p: { label?: string }) { return p.label === "walk"; }';
    assert.deepStrictEqual(names(run({ files: { 'x_row.ts': src }, registry: REG }), 'phase-keys'), []);
});

test('telemetry-consumer: an event nothing in hlog names, and a field it does not, are flagged', () => {
    const events = { snap: { pid: 'num', hite: 'num', hvx: 'num' }, orphan: { why: 'str' }, bar: { n: 'num' }, quoted: { aa: 'num' } };
    const hlog = ['SELECT pid, hite FROM ev_snap', "if (ev === 'quoted') {}", 'ev=bar rows', 'const hvx_total = 1'];
    const f = run({ events, hlog });
    assert.deepStrictEqual(names(f, 'telemetry-consumer'), ['orphan', 'orphan.why', 'snap.hvx']);
});

test('compare: a violation the baseline lacks fails, an entry that no longer occurs fails, a lowered count is stale', () => {
    const finding = (symbol) => ({ check: 'row-scans', file: 'a.ts', line: 1, symbol, message: '' });
    const baseline = { entries: [{ check: 'row-scans', file: 'a.ts', symbol: 'f:GetUnitList', count: 2 }, { check: 'row-scans', file: 'a.ts', symbol: 'gone', count: 1 }] };
    const r = compare([finding('f:GetUnitList'), finding('f:GetUnitList'), finding('new')], baseline);
    assert.deepStrictEqual(r.fresh.map((f) => f.symbol), ['new']);
    assert.deepStrictEqual(r.stale.map((e) => [e.symbol, e.now]), [['gone', 0]]);
    const more = compare([finding('f:GetUnitList'), finding('f:GetUnitList'), finding('f:GetUnitList')], { entries: [baseline.entries[0]] });
    assert.deepStrictEqual(more.fresh.length, 3);
    const less = compare([finding('f:GetUnitList')], { entries: [baseline.entries[0]] });
    assert.deepStrictEqual(less.stale.map((e) => [e.symbol, e.now]), [['f:GetUnitList', 1]]);
});

test('pruned: drops and lowers entries, never adds one', () => {
    const finding = (symbol) => ({ check: 'row-scans', file: 'a.ts', line: 1, symbol, message: '' });
    const baseline = { entries: [{ check: 'row-scans', file: 'a.ts', symbol: 'f', count: 3 }, { check: 'row-scans', file: 'a.ts', symbol: 'gone', count: 1 }] };
    assert.deepStrictEqual(pruned(baseline, [finding('f'), finding('new'), finding('f')]), [{ check: 'row-scans', file: 'a.ts', symbol: 'f', count: 2 }]);
});
