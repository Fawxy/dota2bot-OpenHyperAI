#!/usr/bin/env node
// Fails the build on a break of the shapes ARCHITECTURE.md and CLAUDE.md state, where a rule can be read off the code.
//
// Findings are { check, file, line, symbol, rule, message }. tools/shape/baseline.json lists the findings that stood when the check
// was added, one entry per check + file + symbol (with a count, never a line number, so an edit above one does not churn it). The
// check fails on a finding the baseline does not hold (or holds fewer of) and on a baseline entry that no longer occurs, so the
// baseline only shrinks. Nothing here writes an entry: `--prune` removes stale ones and lowers counts, `--print` shows the current
// findings for a person to copy by hand.
//
// A call meant as it stands is allowed, for `own-canbeseen` only, by a comment on its line or the line above:
//     // shape-ok: <why the receiver is not the bot's own hero here>
const fs = require('fs');
const path = require('path');
const ts = require('typescript');
const { loadProgram } = require('../anycall/check.js');

const ALLOW = /\/\/\s*shape-ok:\s*\S/;
// The line above counts only when it is a comment of its own, so one call's trailing comment never covers the next call.
const ALLOW_ABOVE = /^\s*\/\/\s*shape-ok:\s*\S/;

const RULES = {
    'laning-think': 'CLAUDE.md: Valve\'s C++ laning Think stays in control, no Lua Think in mode_laning_generic.lua (docs/team/VALVE-MODES-ENGINE.md)',
    'global-think': 'CLAUDE.md: never a global Think (docs/team/VALVE-MODES-ENGINE.md)',
    'attack-desire': 'CLAUDE.md: a Lua attack GetDesire only with a Lua attack Think',
    'own-canbeseen': 'CanBeSeen on the bot\'s own hero is always true, so the call decides nothing',
    'row-registry': 'ARCHITECTURE rule 3: a row file is listed in tools/shape/rows.json with its own helper files',
    'row-imports': 'ARCHITECTURE rule 3: a row does not import another row (or its helpers)',
    'safe-gather': 'ARCHITECTURE rule 3: a row is passed its facts, it keeps no danger gather of its own (rule 18: a read is asked)',
    'row-scans': 'ARCHITECTURE rules 3, 18: a row does not scan the game; its facts come from reads',
    'row-begin': 'ARCHITECTURE rule 16: only the decider starts a row\'s task',
    'phase-keys': 'ARCHITECTURE rule 8: every phase names its hold; a phase outside PHASES holds hard unnoticed',
    'telemetry-consumer': 'ARCHITECTURE rules 14-15: a logged event or field is read by hlog (tools/hlog) or it is not worth logging',
};

const base = (file) => path.basename(file);
const posix = (p) => p.split(path.sep).join('/');

// ---------------------------------------------------------------------------------------------------------------- Lua text

/** Blanks comments (and, with `blankStrings`, string contents) in Lua source, keeping every character position and newline. */
function stripLua(text, blankStrings) {
    let out = '';
    let i = 0;
    const n = text.length;
    const blank = (s) => s.replace(/[^\n]/g, ' ');
    const longOpen = (at) => /^\[(=*)\[/.exec(text.slice(at, at + 40));
    while (i < n) {
        const c = text[i];
        if (c === '-' && text[i + 1] === '-') {
            const m = /^--\[(=*)\[/.exec(text.slice(i, i + 40));
            let end;
            if (m) {
                const close = ']' + m[1] + ']';
                end = text.indexOf(close, i + m[0].length);
                end = end < 0 ? n : end + close.length;
            } else {
                end = text.indexOf('\n', i);
                if (end < 0) end = n;
            }
            out += blank(text.slice(i, end));
            i = end;
        } else if (c === '"' || c === "'") {
            let j = i + 1;
            while (j < n && text[j] !== c && text[j] !== '\n') j += text[j] === '\\' ? 2 : 1;
            const s = text.slice(i, j + 1);
            out += blankStrings ? c + blank(s.slice(1, -1)) + (s.length > 1 ? c : '') : s;
            i = j + 1;
        } else if (c === '[' && longOpen(i)) {
            const m = longOpen(i);
            const close = ']' + m[1] + ']';
            let end = text.indexOf(close, i + m[0].length);
            end = end < 0 ? n : end + close.length;
            const s = text.slice(i, end);
            out += blankStrings ? blank(s) : s;
            i = end;
        } else {
            out += c;
            i++;
        }
    }
    return out;
}

const lineAt = (text, index) => text.slice(0, index).split('\n').length;

// A `Think` the file defines: `function Think(`, `local function Think(`, or `Think = <not nil>` (also `a, Think = ...`).
const THINK_DEF = /(?<![\w.:])function\s+Think\s*\(/g;
const THINK_ASSIGN = /(?<![\w.:])Think\s*=(?!=)\s*([^\n]*)/g;
const DESIRE_DEF = /(?<![\w.:])function\s+GetDesire\s*\(|(?<![\w.:])GetDesire\s*=(?!=)\s*function\b/;
const THINK_FUNCTION_DEF = /(?<![\w.:])function\s+Think\s*\(|(?<![\w.:])Think\s*=(?!=)\s*function\b/;

function luaThinkDefs(code) {
    const found = [];
    for (const m of code.matchAll(THINK_DEF)) found.push({ index: m.index, symbol: 'function Think' });
    for (const m of code.matchAll(THINK_ASSIGN)) if (!/^nil\b/.test(m[1])) found.push({ index: m.index, symbol: 'Think = <value>' });
    return found.sort((a, b) => a.index - b.index);
}

function checkLaningThink(luaFiles) {
    const findings = [];
    for (const f of luaFiles) {
        if (base(f.file) !== 'mode_laning_generic.lua') continue;
        const code = stripLua(f.text, true);
        for (const d of luaThinkDefs(code)) {
            findings.push({ check: 'laning-think', file: f.file, line: lineAt(code, d.index), symbol: d.symbol, message: `mode_laning_generic.lua defines Think (${d.symbol})` });
        }
    }
    return findings;
}

function checkAttackDesire(luaFiles) {
    const findings = [];
    for (const f of luaFiles) {
        if (base(f.file) !== 'mode_attack_generic.lua') continue;
        const code = stripLua(f.text, true);
        const desire = DESIRE_DEF.exec(code);
        if (desire && !THINK_FUNCTION_DEF.test(code)) {
            findings.push({ check: 'attack-desire', file: f.file, line: lineAt(code, desire.index), symbol: 'GetDesire without Think', message: 'mode_attack_generic.lua defines GetDesire and no Think' });
        }
    }
    return findings;
}

function checkGlobalThinkLua(luaFiles) {
    const findings = [];
    for (const f of luaFiles) {
        const code = stripLua(f.text, false);
        const assigns = [
            ...code.matchAll(/(?<![\w.:])_G\s*(?:\.\s*Think|\[\s*["']Think["']\s*\])\s*=(?!=)\s*([^\n]*)/g),
            ...code.matchAll(/(?<![\w.:])rawset\s*\(\s*_G\s*,\s*["']Think["']\s*,\s*([^\n)]*)/g),
        ];
        for (const m of assigns) {
            if (/^nil\b/.test(m[1])) continue;
            findings.push({ check: 'global-think', file: f.file, line: lineAt(code, m.index), symbol: '_G.Think', message: 'assigns _G.Think' });
        }
    }
    return findings;
}

// ---------------------------------------------------------------------------------------------------------------- TS helpers

function relFile(root, file) {
    return posix(path.relative(root, file));
}

function lineOf(sourceFile, node) {
    return sourceFile.getLineAndCharacterOfPosition(node.getStart(sourceFile)).line + 1;
}

/** The nearest named function around `node` (its name), or '<module>'. */
function enclosingName(node) {
    for (let n = node.parent; n; n = n.parent) {
        if ((ts.isFunctionDeclaration(n) || ts.isMethodDeclaration(n)) && n.name) return n.name.getText();
        if ((ts.isArrowFunction(n) || ts.isFunctionExpression(n)) && n.parent) {
            if (ts.isVariableDeclaration(n.parent) && ts.isIdentifier(n.parent.name)) return n.parent.name.text;
            if (ts.isPropertyAssignment(n.parent) && n.parent.name) return n.parent.name.getText();
        }
    }
    return '<module>';
}

/** Names of the top-level function-valued declarations of a file, and what a call in a top-level statement belongs to. */
function topLevelFunctions(sourceFile) {
    const fns = new Map();
    for (const st of sourceFile.statements) {
        if (ts.isFunctionDeclaration(st) && st.name) fns.set(st.name.text, st);
        else if (ts.isVariableStatement(st)) {
            for (const d of st.declarationList.declarations) {
                if (ts.isIdentifier(d.name) && d.initializer && (ts.isArrowFunction(d.initializer) || ts.isFunctionExpression(d.initializer))) fns.set(d.name.text, d);
            }
        }
    }
    return fns;
}

function topLevelNameOf(node, fns) {
    let top = node;
    while (top.parent && !ts.isSourceFile(top.parent)) top = top.parent;
    for (const [name, decl] of fns) if (decl === top || (ts.isVariableStatement(top) && top.declarationList.declarations.includes(decl))) return name;
    return '<module>';
}

/** Names of the file's top-level functions reachable by name from the nodes `starts` (any mention of the name counts). */
function reachable(starts, fns) {
    const seen = new Set();
    const queue = [];
    const mention = (node) => {
        const visit = (n) => {
            if (ts.isIdentifier(n) && fns.has(n.text) && !seen.has(n.text)) {
                seen.add(n.text);
                queue.push(n.text);
            }
            ts.forEachChild(n, visit);
        };
        visit(node);
    };
    starts.forEach(mention);
    while (queue.length > 0) mention(fns.get(queue.shift()));
    return seen;
}

function resolvedSymbol(checker, node) {
    let symbol = checker.getSymbolAtLocation(node);
    if (symbol && symbol.flags & ts.SymbolFlags.Alias) symbol = checker.getAliasedSymbol(symbol);
    return symbol;
}

function declaredIn(symbol, fileBase) {
    return !!symbol && (symbol.declarations || []).some((d) => base(d.getSourceFile().fileName) === fileBase);
}

/** `Tasks.Start(...)`-like call: its callee is a member (or import) named one of `names` declared in tasks.ts. */
function isTasksCall(checker, call, names) {
    const callee = ts.skipOuterExpressions(call.expression);
    const nameNode = ts.isPropertyAccessExpression(callee) ? callee.name : ts.isIdentifier(callee) ? callee : undefined;
    return nameNode !== undefined && names.includes(nameNode.text) && declaredIn(resolvedSymbol(checker, nameNode), 'tasks.ts');
}

function exportedSymbol(checker, sourceFile, name) {
    const moduleSymbol = checker.getSymbolAtLocation(sourceFile);
    return moduleSymbol ? checker.getExportsOfModule(moduleSymbol).find((s) => s.name === name) : undefined;
}

/** The decider's `Row`, by declaration: an interface named Row in decider.ts (states/lane_table.ts has another). */
function isDeciderRow(type) {
    const symbol = type && type.symbol;
    return !!symbol && symbol.name === 'Row' && declaredIn(symbol, 'decider.ts');
}

function varDeclOf(symbol) {
    return (symbol.declarations || []).find(ts.isVariableDeclaration);
}

// ---------------------------------------------------------------------------------------------------------------- rows

/** Every file exporting a `ROW` of the decider's Row type: { sourceFile, decl, name (the row's task name), members }. */
function findRows(program, checker, inScope) {
    const rows = [];
    for (const sourceFile of program.getSourceFiles()) {
        if (sourceFile.isDeclarationFile || !inScope(sourceFile.fileName)) continue;
        const symbol = exportedSymbol(checker, sourceFile, 'ROW');
        const decl = symbol && varDeclOf(symbol);
        if (!decl || !isDeciderRow(checker.getTypeAtLocation(decl.name))) continue;
        const members = new Map();
        let taskName;
        if (decl.initializer && ts.isObjectLiteralExpression(decl.initializer)) {
            for (const p of decl.initializer.properties) {
                if (!p.name) continue;
                members.set(p.name.getText(), ts.isShorthandPropertyAssignment(p) ? p.name : p.initializer);
                if (p.name.getText() === 'name' && ts.isPropertyAssignment(p)) {
                    const t = checker.getTypeAtLocation(p.initializer);
                    taskName = literalOf(p.initializer) ?? (t.isStringLiteral() ? t.value : undefined);
                }
            }
        }
        rows.push({ sourceFile, decl, taskName, members });
    }
    return rows;
}

function checkRows(program, checker, ctx) {
    const { root, scope, registry } = ctx;
    const findings = [];
    const inScope = (file) => path.resolve(file).startsWith(scope + path.sep);
    const rows = findRows(program, checker, inScope);
    const rowByFile = new Map(rows.map((r) => [path.resolve(r.sourceFile.fileName), r]));
    const registered = registry.rows || {};
    const registryPath = (rel) => path.resolve(scope, rel);

    for (const r of rows) {
        const rel = path.relative(scope, r.sourceFile.fileName);
        if (!(posix(rel) in registered)) {
            findings.push({ check: 'row-registry', file: relFile(root, r.sourceFile.fileName), line: lineOf(r.sourceFile, r.decl), symbol: `unregistered:${posix(rel)}`, message: `exports a Row but ${posix(rel)} is not in tools/shape/rows.json` });
        }
    }
    for (const rel of Object.keys(registered)) {
        if (!rowByFile.has(registryPath(rel))) {
            findings.push({ check: 'row-registry', file: 'tools/shape/rows.json', line: 1, symbol: `stale:${rel}`, message: `${rel} is registered but exports no ROW of the decider's Row type` });
        }
        for (const h of registered[rel]) {
            if (!program.getSourceFiles().some((s) => path.resolve(s.fileName) === registryPath(h))) {
                findings.push({ check: 'row-registry', file: 'tools/shape/rows.json', line: 1, symbol: `missing-helper:${h}`, message: `helper ${h} of ${rel} is not a source file` });
            }
        }
    }

    // The files of each row: its own and its registered helpers.
    const owner = new Map();
    const filesOf = new Map();
    for (const r of rows) {
        const rel = posix(path.relative(scope, r.sourceFile.fileName));
        if (!(rel in registered)) continue;
        const own = [path.resolve(r.sourceFile.fileName), ...registered[rel].map(registryPath)];
        filesOf.set(r, own);
        own.forEach((f) => owner.set(f, rel));
    }

    const rowNames = new Set(rows.map((r) => r.taskName).filter((n) => n !== undefined));
    for (const r of rows) {
        const own = filesOf.get(r);
        if (!own) continue;
        const myRel = owner.get(path.resolve(r.sourceFile.fileName));
        for (const file of own) {
            const sourceFile = program.getSourceFiles().find((s) => path.resolve(s.fileName) === file);
            if (!sourceFile) continue;
            const rel = relFile(root, sourceFile.fileName);
            const seen = new Set();
            const visit = (node) => {
                if ((ts.isImportDeclaration(node) || ts.isExportDeclaration(node)) && node.moduleSpecifier) {
                    const target = checker.getSymbolAtLocation(node.moduleSpecifier);
                    const decl = target && (target.declarations || [])[0];
                    if (decl) {
                        const targetFile = path.resolve(decl.getSourceFile().fileName);
                        const targetBase = base(targetFile);
                        const line = lineOf(sourceFile, node);
                        if (targetBase === 'safe_gather.ts') {
                            findings.push({ check: 'safe-gather', file: rel, line, symbol: 'import:safe_gather', message: 'imports safe_gather' });
                        } else if (owner.has(targetFile) && owner.get(targetFile) !== myRel) {
                            findings.push({ check: 'row-imports', file: rel, line, symbol: `import:${base(targetFile)}`, message: `imports ${base(targetFile)}, a file of the ${owner.get(targetFile)} row` });
                        }
                    }
                }
                if (ts.isCallExpression(node)) {
                    const callee = ts.skipOuterExpressions(node.expression);
                    const name = ts.isPropertyAccessExpression(callee) ? callee.name.text : ts.isIdentifier(callee) ? callee.text : undefined;
                    if (name !== undefined && SCAN_CALL.test(name)) {
                        findings.push({ check: 'row-scans', file: rel, line: lineOf(sourceFile, node), symbol: `${enclosingName(node)}:${name}`, message: `${name}(...) scans the game inside ${enclosingName(node)}` });
                    }
                }
                ts.forEachChild(node, visit);
            };
            visit(sourceFile);
            void seen;
        }
    }

    findings.push(...checkBegin(program, checker, ctx, rows, rowNames, filesOf));
    findings.push(...checkPhases(program, checker, ctx, rows));
    return findings;
}

// The engine's scans of the world: GetNearby* on a unit, GetUnitList. A wrapper of our own (a read) is the way to ask for one.
const SCAN_CALL = /^(GetNearby\w+|GetUnitList)$/;

/** Rule 16: a Row's `begin` called outside decider.ts, and a start of a row's task outside the row's own begin. */
function checkBegin(program, checker, ctx, rows, rowNames) {
    const { root } = ctx;
    const findings = [];
    const rowSources = new Map(rows.map((r) => [r.sourceFile, r]));
    for (const sourceFile of program.getSourceFiles()) {
        if (sourceFile.isDeclarationFile || !ctx.inBots(sourceFile.fileName)) continue;
        const isDecider = base(sourceFile.fileName) === 'decider.ts';
        const row = rowSources.get(sourceFile);
        let fns;
        let beginReach;
        let otherReach;
        if (row) {
            fns = topLevelFunctions(sourceFile);
            const starts = (key) => (row.members.has(key) ? [row.members.get(key)] : []);
            beginReach = reachable(starts('begin'), fns);
            otherReach = reachable(['wants', 'step', 'tick', 'who', 'soft'].flatMap(starts), fns);
        }
        const rel = relFile(root, sourceFile.fileName);
        const visit = (node) => {
            if (ts.isCallExpression(node) && !isDecider) {
                const callee = ts.skipOuterExpressions(node.expression);
                if (ts.isPropertyAccessExpression(callee) && callee.name.text === 'begin' && isDeciderRow(checker.getTypeAtLocation(callee.expression))) {
                    findings.push({ check: 'row-begin', file: rel, line: lineOf(sourceFile, node), symbol: `begin:${enclosingName(node)}`, message: `calls a Row's begin in ${enclosingName(node)}` });
                } else if (isTasksCall(checker, node, ['Begin'])) {
                    findings.push({ check: 'row-begin', file: rel, line: lineOf(sourceFile, node), symbol: `Tasks.Begin:${enclosingName(node)}`, message: `calls Tasks.Begin in ${enclosingName(node)}` });
                } else if (isTasksCall(checker, node, ['Start'])) {
                    if (row) {
                        const home = topLevelNameOf(node, fns);
                        if (!(beginReach.has(home) && !otherReach.has(home))) {
                            findings.push({ check: 'row-begin', file: rel, line: lineOf(sourceFile, node), symbol: `Tasks.Start:${home}`, message: `starts a task in ${home}, which is not only reached from the row's begin` });
                        }
                    } else {
                        const opts = node.arguments[1];
                        const nameProp = opts && ts.isObjectLiteralExpression(opts) ? opts.properties.find((p) => ts.isPropertyAssignment(p) && p.name.getText() === 'name') : undefined;
                        const t = nameProp && checker.getTypeAtLocation(nameProp.initializer);
                        const taskName = nameProp && (literalOf(nameProp.initializer) ?? (t.isStringLiteral() ? t.value : undefined));
                        if (taskName !== undefined && rowNames.has(taskName)) {
                            findings.push({ check: 'row-begin', file: rel, line: lineOf(sourceFile, node), symbol: `Tasks.Start:${enclosingName(node)}:${taskName}`, message: `starts the ${taskName} row's task outside its begin` });
                        }
                    }
                }
            }
            ts.forEachChild(node, visit);
        };
        visit(sourceFile);
    }
    return findings;
}

// ---------------------------------------------------------------------------------------------------------------- phases

/** A string literal, or undefined. */
const literalOf = (node) => (node && (ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node)) ? node.text : undefined);

const isPhaseAccess = (node) => !!node && ts.isPropertyAccessExpression(node) && (node.name.text === 'phase' || node.name.text === 'label');

/** Rule 8: the phase names a row file uses are keys of its PHASES, and every key is used. */
function checkPhases(program, checker, ctx, rows) {
    const { root } = ctx;
    const findings = [];
    const verbLabels = new Set();
    for (const s of program.getSourceFiles()) {
        if (base(s.fileName) !== 'job_verbs.ts' || !ctx.inBots(s.fileName)) continue;
        const visit = (n) => {
            if (ts.isCallExpression(n)) {
                const callee = ts.skipOuterExpressions(n.expression);
                const name = ts.isPropertyAccessExpression(callee) ? callee.name.text : ts.isIdentifier(callee) ? callee.text : undefined;
                const lit = name === 'label' ? literalOf(n.arguments[0]) : undefined;
                if (lit !== undefined) verbLabels.add(lit);
            }
            ts.forEachChild(n, visit);
        };
        visit(s);
    }
    for (const r of rows) {
        const symbol = exportedSymbol(checker, r.sourceFile, 'PHASES');
        const decl = symbol && varDeclOf(symbol);
        if (!decl || !decl.initializer || !ts.isObjectLiteralExpression(decl.initializer)) continue;
        const keys = new Map(decl.initializer.properties.filter((p) => p.name).map((p) => [p.name.getText().replace(/^["']|["']$/g, ''), p]));
        const used = [];
        const everyLiteral = new Set();
        const rel = relFile(root, r.sourceFile.fileName);
        const note = (node, lit) => lit !== undefined && used.push({ node, lit });
        const visit = (n) => {
            if (n === decl.initializer) return;
            const lit = literalOf(n);
            if (lit !== undefined) everyLiteral.add(lit);
            if (ts.isBinaryExpression(n)) {
                const op = n.operatorToken.kind;
                const compare = [ts.SyntaxKind.EqualsEqualsEqualsToken, ts.SyntaxKind.ExclamationEqualsEqualsToken, ts.SyntaxKind.EqualsEqualsToken, ts.SyntaxKind.ExclamationEqualsToken].includes(op);
                if (compare && isPhaseAccess(n.left)) note(n.right, literalOf(n.right));
                if (compare && isPhaseAccess(n.right)) note(n.left, literalOf(n.left));
                if (op === ts.SyntaxKind.EqualsToken && isPhaseAccess(n.left)) note(n.right, literalOf(n.right));
            } else if (ts.isPropertyAssignment(n) && (n.name.getText() === 'phase' || n.name.getText() === 'label')) {
                note(n.initializer, literalOf(n.initializer));
            } else if (ts.isCaseClause(n) && ts.isSwitchStatement(n.parent.parent) && isPhaseAccess(n.parent.parent.expression)) {
                note(n.expression, literalOf(n.expression));
            } else if (ts.isCallExpression(n)) {
                const callee = ts.skipOuterExpressions(n.expression);
                const name = ts.isPropertyAccessExpression(callee) ? callee.name.text : ts.isIdentifier(callee) ? callee.text : undefined;
                if (name === 'label') note(n.arguments[0], literalOf(n.arguments[0]));
            } else if (ts.isReturnStatement(n) && n.expression && /^phase/i.test(enclosingName(n))) {
                note(n.expression, literalOf(n.expression));
            }
            ts.forEachChild(n, visit);
        };
        visit(r.sourceFile);
        const reported = new Set();
        for (const u of used) {
            if (keys.has(u.lit) || reported.has(u.lit)) continue;
            reported.add(u.lit);
            findings.push({ check: 'phase-keys', file: rel, line: lineOf(r.sourceFile, u.node), symbol: `unlisted:${u.lit}`, message: `phase "${u.lit}" is not a key of PHASES, so it holds hard unnoticed` });
        }
        for (const [key, node] of keys) {
            if (everyLiteral.has(key) || verbLabels.has(key)) continue;
            findings.push({ check: 'phase-keys', file: rel, line: lineOf(r.sourceFile, node), symbol: `unused:${key}`, message: `PHASES key "${key}" is used nowhere in the file or as a verb label in job_verbs.ts` });
        }
    }
    return findings;
}

// ---------------------------------------------------------------------------------------------------------------- bot-wide TS

function isOwnBot(node) {
    const e = ts.skipOuterExpressions(node);
    if (ts.isNonNullExpression(e)) return isOwnBot(e.expression);
    if (ts.isIdentifier(e)) return e.text === 'bot';
    return ts.isCallExpression(e) && ts.isIdentifier(e.expression) && e.expression.text === 'GetBot' && e.arguments.length === 0;
}

function checkTsFiles(program, ctx) {
    const { root } = ctx;
    const findings = [];
    for (const sourceFile of program.getSourceFiles()) {
        if (sourceFile.isDeclarationFile || !ctx.inBots(sourceFile.fileName)) continue;
        const rel = relFile(root, sourceFile.fileName);
        const lines = sourceFile.text.split('\n');
        const visit = (node) => {
            if (ts.isCallExpression(node)) {
                const callee = ts.skipOuterExpressions(node.expression);
                if (ts.isPropertyAccessExpression(callee) && callee.name.text === 'CanBeSeen' && isOwnBot(callee.expression)) {
                    const line = sourceFile.getLineAndCharacterOfPosition(node.getStart(sourceFile)).line;
                    const marked = ALLOW.test(lines[line] || '') || (line > 0 && ALLOW_ABOVE.test(lines[line - 1] || ''));
                    if (!marked) {
                        findings.push({ check: 'own-canbeseen', file: rel, line: line + 1, symbol: `${enclosingName(node)}:${callee.expression.getText()}.CanBeSeen`, message: `${callee.expression.getText()}.CanBeSeen() is always true; mark a deliberate call with '// shape-ok: <why>'` });
                    }
                }
            }
            if (ts.isBinaryExpression(node) && node.operatorToken.kind === ts.SyntaxKind.EqualsToken && isGlobalThink(node.left) && !isNil(node.right)) {
                findings.push({ check: 'global-think', file: rel, line: lineOf(sourceFile, node), symbol: '_G.Think', message: 'assigns _G.Think' });
            }
            if (ts.isCallExpression(node) && ts.isIdentifier(node.expression) && node.expression.text === 'rawset' && node.arguments.length >= 3) {
                const [target, key, value] = node.arguments;
                if (isGlobalTable(target) && literalOf(key) === 'Think' && !isNil(value)) {
                    findings.push({ check: 'global-think', file: rel, line: lineOf(sourceFile, node), symbol: '_G.Think', message: 'rawset(_G, "Think", ...) with a value' });
                }
            }
            ts.forEachChild(node, visit);
        };
        visit(sourceFile);
    }
    return findings;
}

const isNil = (node) => {
    const e = ts.skipOuterExpressions(node);
    return e.kind === ts.SyntaxKind.NullKeyword || (ts.isIdentifier(e) && e.text === 'undefined');
};
const isGlobalTable = (node) => {
    const e = ts.skipOuterExpressions(node);
    return ts.isIdentifier(e) && e.text === '_G';
};
const isGlobalThink = (node) => {
    if (ts.isPropertyAccessExpression(node)) return node.name.text === 'Think' && isGlobalTable(node.expression);
    if (ts.isElementAccessExpression(node)) return literalOf(node.argumentExpression) === 'Think' && isGlobalTable(node.expression);
    return false;
};

// ---------------------------------------------------------------------------------------------------------------- telemetry

const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * An event kind is read when its table name (`ev_<kind>`, how store.js names it), `ev=<kind>` or the kind as a quoted string appears in
 * a file of tools/hlog. A field is read when its name appears as a word anywhere there (case-insensitive: SQLite column names are).
 * Fields of one or two characters are skipped: their names are words everywhere, so a match would say nothing. A reference by name is
 * all this can see: a query that reads a field through `SELECT *` or builds a column name in code is not found.
 */
function checkTelemetry(ctx) {
    const { events, hlogFiles, eventsFile } = ctx;
    if (!events) return [];
    const blob = hlogFiles.map((f) => f.text).join('\n');
    const words = new Set((blob.match(/\w+/g) || []).map((w) => w.toLowerCase()));
    const findings = [];
    const lines = ctx.eventLines || {};
    for (const [kind, fields] of Object.entries(events)) {
        const line = (lines[kind] || {})._ || 1;
        const table = `ev_${kind.replace(/\W/g, '_')}`.toLowerCase();
        if (!words.has(table) && !new RegExp(`\\bev=${escapeRe(kind)}\\b|["'\`]${escapeRe(kind)}["'\`]`).test(blob)) {
            findings.push({ check: 'telemetry-consumer', file: eventsFile, line, symbol: kind, message: `event ${kind} is read nowhere under tools/hlog` });
        }
        for (const field of Object.keys(fields)) {
            if (field.length <= 2 || words.has(field.toLowerCase())) continue;
            findings.push({ check: 'telemetry-consumer', file: eventsFile, line: (lines[kind] || {})[field] || line, symbol: `${kind}.${field}`, message: `field ${kind}.${field} is read nowhere under tools/hlog` });
        }
    }
    return findings;
}

/** Line numbers of the events and their own fields in events.ts: { kind: { _: line, field: line } }. Best effort: a spread field has none. */
function eventLinesOf(program, eventsPath) {
    const sourceFile = program.getSourceFiles().find((s) => path.resolve(s.fileName) === eventsPath);
    const out = {};
    if (!sourceFile) return out;
    for (const st of sourceFile.statements) {
        if (!ts.isVariableStatement(st)) continue;
        for (const d of st.declarationList.declarations) {
            if (d.name.getText() !== 'EVENTS') continue;
            let init = d.initializer;
            while (init && (ts.isAsExpression(init) || ts.isSatisfiesExpression(init))) init = init.expression;
            if (!init || !ts.isObjectLiteralExpression(init)) continue;
            for (const p of init.properties) {
                if (!p.name || !ts.isPropertyAssignment(p)) continue;
                const kind = p.name.getText().replace(/^["']|["']$/g, '');
                out[kind] = { _: lineOf(sourceFile, p) };
                if (ts.isObjectLiteralExpression(p.initializer)) {
                    for (const f of p.initializer.properties) if (f.name) out[kind][f.name.getText().replace(/^["']|["']$/g, '')] = lineOf(sourceFile, f);
                }
            }
        }
    }
    return out;
}

// ---------------------------------------------------------------------------------------------------------------- baseline

const keyOf = (f) => `${f.check}|${f.file}|${f.symbol}`;

/**
 * Compares findings with the baseline: { fresh: findings the baseline does not cover, stale: entries (with `now`, the count found)
 * that no longer occur at their count, covered: the number of findings the baseline holds }.
 */
function compare(findings, baseline) {
    const groups = new Map();
    for (const f of findings) groups.set(keyOf(f), [...(groups.get(keyOf(f)) || []), f]);
    const held = new Map((baseline.entries || []).map((e) => [`${e.check}|${e.file}|${e.symbol}`, e]));
    const fresh = [];
    let covered = 0;
    for (const [key, found] of groups) {
        const entry = held.get(key);
        const allowed = entry ? entry.count : 0;
        covered += Math.min(allowed, found.length);
        if (found.length > allowed) fresh.push(...found);
    }
    const stale = [];
    for (const [key, entry] of held) {
        const now = (groups.get(key) || []).length;
        if (now < entry.count) stale.push({ ...entry, now });
    }
    return { fresh, stale, covered };
}

function entriesOf(findings) {
    const counts = new Map();
    for (const f of findings) {
        const key = keyOf(f);
        counts.set(key, { check: f.check, file: f.file, symbol: f.symbol, count: (counts.get(key) ? counts.get(key).count : 0) + 1 });
    }
    return [...counts.values()].sort((a, b) => a.check.localeCompare(b.check) || a.file.localeCompare(b.file) || a.symbol.localeCompare(b.symbol));
}

/** The baseline without what no longer occurs, counts lowered to what occurs; an entry is never added or raised. */
function pruned(baseline, findings) {
    const now = new Map(entriesOf(findings).map((e) => [`${e.check}|${e.file}|${e.symbol}`, e.count]));
    return baseline.entries.flatMap((e) => {
        const n = Math.min(e.count, now.get(`${e.check}|${e.file}|${e.symbol}`) || 0);
        return n > 0 ? [{ ...e, count: n }] : [];
    });
}

function formatBaseline(entries) {
    return `{\n"entries": [\n${entries.map((e) => JSON.stringify(e)).join(',\n')}\n]\n}\n`;
}

// ---------------------------------------------------------------------------------------------------------------- run

/**
 * Every finding. `ctx`: { root, scope (the humaniser dir), registry, inBots(file), luaFiles: [{file (relative), text}], events,
 * eventsFile, eventLines, hlogFiles: [{file, text}] }.
 */
function runChecks(program, ctx) {
    const checker = program.getTypeChecker();
    const findings = [
        ...checkLaningThink(ctx.luaFiles),
        ...checkAttackDesire(ctx.luaFiles),
        ...checkGlobalThinkLua(ctx.luaFiles),
        ...checkTsFiles(program, ctx),
        ...checkRows(program, checker, ctx),
        ...checkTelemetry(ctx),
    ];
    return findings.sort((a, b) => a.file.localeCompare(b.file) || a.line - b.line || a.check.localeCompare(b.check));
}

function walk(dir, accept, out = []) {
    if (!fs.existsSync(dir)) return out;
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
        const p = path.join(dir, e.name);
        if (e.isDirectory()) {
            if (e.name !== 'node_modules') walk(p, accept, out);
        } else if (accept(e.name, p)) out.push(p);
    }
    return out;
}

const HLOG_SKIP = new Set(['events.json', 'EVENTS.md', 'legacy_events.json', 'gen_events.js']);

function buildContext(root, program) {
    program.getTypeChecker(); // binds the files, which sets the parent of every node
    const scope = path.join(root, 'typescript/bots/FunLib/humaniser');
    const botsTs = path.join(root, 'typescript/bots') + path.sep;
    const hlogDir = path.join(root, 'tools/hlog');
    const eventsFile = 'typescript/bots/FunLib/humaniser/events.json'.replace('events.json', 'events.ts');
    const eventsJsonPath = path.join(hlogDir, 'events.json');
    return {
        root,
        scope,
        registry: JSON.parse(fs.readFileSync(path.join(__dirname, 'rows.json'), 'utf8')),
        inBots: (file) => path.resolve(file).startsWith(botsTs),
        luaFiles: walk(path.join(root, 'bots'), (n) => n.endsWith('.lua')).map((p) => ({ file: relFile(root, p), text: fs.readFileSync(p, 'utf8') })),
        events: fs.existsSync(eventsJsonPath) ? JSON.parse(fs.readFileSync(eventsJsonPath, 'utf8')).events : undefined,
        eventsFile,
        eventLines: eventLinesOf(program, path.join(root, eventsFile)),
        hlogFiles: walk(hlogDir, (n, p) => /\.(js|sql)$/.test(n) && !HLOG_SKIP.has(n) && !relFile(hlogDir, p).startsWith('test/')).map((p) => ({ file: relFile(root, p), text: fs.readFileSync(p, 'utf8') })),
    };
}

function main(argv) {
    const root = path.resolve(__dirname, '..', '..');
    const flags = argv.filter((a) => a.startsWith('--'));
    const rest = argv.filter((a) => !a.startsWith('--'));
    const program = loadProgram(path.resolve(root, rest[0] || 'tsconfig-tstl.json'));
    const findings = runChecks(program, buildContext(root, program));
    const baselinePath = path.join(__dirname, 'baseline.json');
    const baseline = JSON.parse(fs.readFileSync(baselinePath, 'utf8'));

    if (flags.includes('--print')) {
        process.stdout.write(formatBaseline(entriesOf(findings)));
        return;
    }
    const { fresh, stale, covered } = compare(findings, baseline);
    if (flags.includes('--prune')) {
        const kept = pruned(baseline, findings);
        fs.writeFileSync(baselinePath, formatBaseline(kept));
        console.log(`shape: pruned ${baseline.entries.length - kept.length} entries, ${fresh.length} new violation(s) remain`);
        if (fresh.length > 0) process.exitCode = 1;
        return;
    }
    for (const f of fresh) console.error(`${f.file}:${f.line}: error SHAPE [${f.check}] ${f.message}. ${RULES[f.check]}`);
    for (const e of stale) {
        const was = e.now === 0 ? 'no longer occurs' : `now occurs ${e.now} time(s), the baseline holds ${e.count}`;
        console.error(`tools/shape/baseline.json: error SHAPE stale [${e.check}] ${e.file} ${e.symbol} ${was}: fixed, remove it from baseline.json (or lower its count).`);
    }
    const bad = fresh.length + stale.length;
    console.log(`shape: ${bad === 0 ? 'ok' : 'FAILED'}: ${fresh.length} new, ${stale.length} stale, ${covered} baselined`);
    if (bad > 0) process.exit(1);
}

module.exports = { runChecks, compare, entriesOf, pruned, stripLua };
if (require.main === module) main(process.argv.slice(2));
