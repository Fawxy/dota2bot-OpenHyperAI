#!/usr/bin/env node
'use strict';
// Writes tools/hlog/hero_data.json from the game's own files (the client's pak01_dir.vpk, scripts/npc/heroes/*.txt), for the damage
// proxy of replay_world.js: per hero its base stats and each damaging ability's damage, cooldown and mana cost by level.
// The ability pick is spell-damage/gen.js's (`pick`: the same key the bot's SPELL_DAMAGE and SPELL_ADDED tables use).
//   node tools/hlog/gen_hero_data.js [path/to/pak01_dir.vpk]
const fs = require('fs');
const path = require('path');
const { readVpk, parseKv, pick, DEFAULT_VPK } = require('../spell-damage/gen.js');

const OUT = path.join(__dirname, 'hero_data.json');
const COVERAGE = JSON.parse(fs.readFileSync(path.join(__dirname, '../spell-damage/coverage.json'), 'utf8'));

/** A KeyValues value (a string of space-separated levels, or an object with `value`) as one number per level. */
function levels(v, n) {
    const s = typeof v === 'object' && v !== null ? v.value : v;
    if (typeof s !== 'string') return undefined;
    const a = s.trim().split(/\s+/).map(Number).filter(x => Number.isFinite(x));
    if (!a.length) return undefined;
    while (a.length < n) a.push(a[a.length - 1]);
    return a.slice(0, n);
}

function main() {
    const vpk = process.argv[2] || DEFAULT_VPK;
    const files = readVpk(vpk, 'scripts/npc/heroes/');
    const out = {};
    for (const [file, text] of Object.entries(files)) {
        if (!file.endsWith('.txt')) continue;
        for (const [full, h] of Object.entries(parseKv(text).DOTAHeroes || {})) {
            if (typeof h !== 'object' || !full.startsWith('npc_dota_hero_')) continue;
            const defs = h.AbilityDefinitions || {};
            const abilities = [];
            for (let i = 1; i <= 8; i++) {
                const name = h[`Ability${i}`];
                const ab = defs[name];
                if (!ab || typeof ab !== 'object') continue;
                const p = pick(name, ab);
                if (!p) continue;
                const vals = ab.AbilityValues || {};
                const max = Number(ab.MaxLevel) || (ab.AbilityType === 'DOTA_ABILITY_TYPE_ULTIMATE' ? 3 : 4);
                const dmg = levels(p.key === 'AbilityDamage' ? ab.AbilityDamage : vals[p.key], max);
                if (!dmg) continue;
                abilities.push({
                    name, cls: COVERAGE[name]?.verdict === 'counted' ? 'counted' : COVERAGE[name]?.verdict === 'left_out' ? 'left_out' : 'unknown', ult: ab.AbilityType === 'DOTA_ABILITY_TYPE_ULTIMATE' ? 1 : 0, max, dmg, dot: p.dot ? 1 : 0, type: p.type,
                    cd: levels(ab.AbilityCooldown ?? vals.AbilityCooldown, max) || Array(max).fill(0),
                    mana: levels(ab.AbilityManaCost ?? vals.AbilityManaCost, max) || Array(max).fill(0),
                });
            }
            const n = k => Number(h[k]);
            out[full.slice('npc_dota_hero_'.length)] = {
                id: n('HeroID'), prim: h.AttributePrimary, str: n('AttributeBaseStrength'), sg: n('AttributeStrengthGain'),
                agi: n('AttributeBaseAgility'), ag: n('AttributeAgilityGain'), int: n('AttributeBaseIntelligence'), ig: n('AttributeIntelligenceGain'),
                dmin: n('AttackDamageMin'), dmax: n('AttackDamageMax'), bat: n('AttackRate'), bas: n('BaseAttackSpeed') || 100,
                range: n('AttackRange'), ms: n('MovementSpeed'), armor: n('ArmorPhysical'), abilities,
            };
        }
    }
    const steam = fs.readFileSync(path.join(path.dirname(vpk), 'steam.inf'), 'utf8').match(/ClientVersion=(\d+)/);
    fs.writeFileSync(OUT, JSON.stringify({ client: steam ? steam[1] : '?', heroes: out }));
    console.log(`${Object.keys(out).length} heroes, ${Object.values(out).reduce((s, h) => s + h.abilities.length, 0)} damaging abilities -> ${OUT}`);
}

if (require.main === module) main();
