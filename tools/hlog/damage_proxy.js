'use strict';
// A proxy for GetEstimatedDamageToTarget (the `e3`/`e6` of a cut world's `he` rows, which no replay holds): an enemy hero's attacks
// over the window plus the damage of each damaging ability it can cast (learned, off cooldown, affordable), after the target's armour
// and magic resistance. Heroes and abilities from hero_data.json (gen_hero_data.js, the game's own files). Items are not read:
// no bonus damage, attack speed or armour from them, no spell amplification, no cooldown reduction.
// Proxies (each one is a guess the grade in the report measures):
//   attack damage = base min/max mean + the primary attribute (all three at 0.7 for a universal hero) at the level; attack speed =
//   (base attack speed + agility) / (100 x base attack time); armour = base + agility / 6; magic resistance 25%.
//   ability level: the level of its latest cast so far (hero_cast.lvl) if higher than the spread of skill points: a basic ability
//   at ceil(level / 3) of its maximum (a hero's points spread over three basics), an ultimate at floor(level / 6).
//   spells are off by default (see SPELL_CLASSES); when on:
//   cooldown: from the latest cast the replay shows; a spell never cast is ready. mana: abilities taken in order of damage while
//   the mana at that second pays their summed cost.
const DATA = require('./hero_data.json');

const HEROES = DATA.heroes;

function heroKey(name) {
    return String(name || '').replace(/^npc_dota_hero_/, '');
}

/** Level-dependent stats of one hero. */
function statsAt(hero, lvl) {
    const h = HEROES[heroKey(hero)];
    if (!h) return undefined;
    const L = Math.max(1, lvl || 1);
    const str = h.str + h.sg * (L - 1), agi = h.agi + h.ag * (L - 1), int = h.int + h.ig * (L - 1);
    const primary = h.prim === 'DOTA_ATTRIBUTE_STRENGTH' ? str : h.prim === 'DOTA_ATTRIBUTE_AGILITY' ? agi : h.prim === 'DOTA_ATTRIBUTE_INTELLECT' ? int : 0.7 * (str + agi + int);
    const aps = Math.min(7, (h.bas + agi) / (100 * h.bat));
    return { h, avgHit: (h.dmin + h.dmax) / 2 + primary, aps, armor: h.armor + agi / 6, range: h.range, ms: h.ms };
}

/** The share of physical damage that gets through `armor`. */
function physMult(armor) {
    return 1 - (0.06 * armor) / (1 + 0.06 * Math.abs(armor));
}

const MAGIC_MULT = 0.75;
// Which spells add to the total. None by default: graded against 3,693 logged pairs (proxy_grade.js) the spells made the proxy worse, because
// the bot's own figure for an enemy hero is nearly all attacks (hero level 3-6, spells of Lich, Zeus, Sand King not in it). `setSpellClasses(['counted',
// 'left_out', 'unknown'])` counts each damaging spell the hero can cast, by spell-damage/coverage.json's verdict on whether Valve's estimate counts it.
let SPELL_CLASSES = [];
function setSpellClasses(c) { SPELL_CLASSES = c; }

/** The level an ability is read at: see the header. */
function abilityLevel(ab, lvl, seen) {
    const spread = ab.ult ? Math.floor(lvl / 6) : Math.ceil(lvl / 3);
    return Math.min(ab.max, Math.max(seen || 0, spread));
}

/**
 * The damage of `attacker` on `target` over `window` seconds.
 * attacker {hero, lvl, mana, casts: [[t, ability, lvl]] before now, now}; target {hero, lvl}. `detail` true adds the parts.
 */
function estimate(attacker, target, window, detail = false) {
    const a = statsAt(attacker.hero, attacker.lvl);
    const tg = statsAt(target.hero, target.lvl);
    if (!a || !tg) return detail ? { total: 0, attacks: 0, spells: 0 } : 0;
    const attacks = a.avgHit * a.aps * window * physMult(tg.armor);
    const last = new Map();
    for (const [t, name, lvl] of attacker.casts || []) last.set(name, [t, lvl]);
    const options = [];
    for (const ab of a.h.abilities) {
        const seen = last.get(ab.name);
        const lv = abilityLevel(ab, attacker.lvl, seen && seen[1]);
        if (lv < 1) continue;
        if (seen && attacker.now - seen[0] < ab.cd[lv - 1]) continue;
        const base = ab.dmg[lv - 1] * (ab.dot ? window : 1);
        const dealt = base * (ab.type === 2 ? MAGIC_MULT : ab.type === 1 ? physMult(tg.armor) : 1);
        options.push({ dealt, mana: ab.mana[lv - 1], cls: ab.cls });
    }
    options.sort((x, y) => y.dealt - x.dealt);
    let mana = attacker.mana ?? Infinity, spells = 0;
    const by = { counted: 0, left_out: 0, unknown: 0 };
    for (const o of options) {
        if (o.mana > mana) continue;
        mana -= o.mana;
        by[o.cls] += o.dealt;
        if (SPELL_CLASSES.includes(o.cls)) spells += o.dealt;
    }
    const total = attacks + spells;
    return detail ? { total, attacks, spells, by } : total;
}

module.exports = { setSpellClasses, estimate, statsAt, physMult, heroKey, MAGIC_MULT, HEROES };
