/**
 * The chance to add a spell to a partner's attack on an enemy hero, read and logged as a shadow (slice oha-assist-shadow): no row acts
 * on it. For a bot hero H in the laning phase with an allied hero P within `PartnerRadius` whose attack target is an enemy hero E (seen,
 * alive, no illusion) within `Reach` of H: one slot per H and E, opened the first frame that holds and closed when it has not held for
 * `Gap` seconds. One `ev=choice kind=assist src=shadow go=0` line a slot: `want=1` at the first frame some spell that can target a
 * hero is ready, in range and paid for, else `want=0` at the close with what was missing. Orders nothing.
 */
import { Unit, UnitType } from "bots/ts_libs/dota";
import * as AbilityClasses from "bots/FunLib/humaniser/ability_classes";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as LaneConfig from "bots/FunLib/humaniser/lane_config";
import * as SpellReady from "bots/FunLib/humaniser/spell_ready";
import * as SpellSecure from "bots/FunLib/humaniser/spell_secure";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Threat from "bots/FunLib/humaniser/threat";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";

export const SETTINGS = {
    /** The partner is within this of the hero (judgement: the slice's definition). */
    PartnerRadius: 1600,
    /** The enemy hero is within this of the hero (judgement: the slice's definition). */
    Reach: 1400,
    /** A slot closes after this many seconds without the situation (judgement). */
    Gap: 5,
    /** Heroes are counted this far from the hero (enemies) and from the enemy (allies). */
    Near: 1000,
    /** Towers are read this far from the hero. */
    TowerRadius: 2500,
    /** The longest spell list logged. */
    ListMax: 6,
};

interface Vec {
    x: number;
    y: number;
}

type Disableable = Unit & { IsStunned?(): boolean; IsRooted?(): boolean; IsHexed?(): boolean };

interface Pair {
    p: Unit;
    e: Unit;
}

interface Slot {
    t0: number;
    lastHeld: number;
    lane: number;
    written: boolean;
    /** The last held frame's line; written at the close when no frame had a spell to add. */
    fields: Telemetry.Fields<"choice">;
}

const slots: Record<number, Record<number, Slot | undefined> | undefined> = {};
const frames: Record<number, { t: number; list: Pair[] } | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(slots)) slots[k as number] = undefined;
    for (const [k] of pairs(frames)) frames[k as number] = undefined;
}

function dist(a: Vec, b: Vec): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

function r1(x: number): number {
    return math.floor(x * 10 + 0.5) / 10;
}

function r2(x: number): number {
    return math.floor(x * 100 + 0.5) / 100;
}

function whole(x: number): number {
    return math.floor(x + 0.5);
}

/** The team's heroes attacking a valid enemy hero, read once a frame per team (every bot of it asks). */
function attackers(team: number, now: number): Pair[] {
    const known = frames[team];
    if (known !== undefined && known.t === now) return known.list;
    const list: Pair[] = [];
    for (let i = 1; i <= 5; i++) {
        const m = GetTeamMember(i);
        if (m === undefined || m === null || m.IsNull() || !m.IsAlive()) continue;
        const tg = m.GetAttackTarget();
        if (tg === null || tg === undefined || tg.IsNull() || !tg.IsHero() || tg.GetTeam() === team) continue;
        if (!tg.IsAlive() || tg.IsIllusion() || !tg.CanBeSeen()) continue;
        list.push({ p: m, e: tg });
    }
    frames[team] = { t: now, list };
    return list;
}

/** The enemy nearest the hero within reach and the nearest partner on it within the partner radius. */
function situation(bot: Unit, list: Pair[]): Pair | undefined {
    const me = bot.GetLocation();
    let e: Unit | undefined;
    let ed = math.huge;
    for (const c of list) {
        if (c.p === bot) continue;
        if (dist(me, c.p.GetLocation()) > SETTINGS.PartnerRadius) continue;
        const d = dist(me, c.e.GetLocation());
        if (d <= SETTINGS.Reach && d < ed) {
            ed = d;
            e = c.e;
        }
    }
    if (e === undefined) return undefined;
    const at = e.GetLocation();
    let p: Unit | undefined;
    let pd = math.huge;
    for (const c of list) {
        if (c.e !== e || c.p === bot) continue;
        if (dist(me, c.p.GetLocation()) > SETTINGS.PartnerRadius) continue;
        const d = dist(at, c.p.GetLocation());
        if (d < pd) {
            pd = d;
            p = c.p;
        }
    }
    return p !== undefined ? { p, e } : undefined;
}

export function DisabledNow(e: Unit): boolean {
    const u = e as Disableable;
    return u.IsStunned?.() === true || u.IsRooted?.() === true || u.IsHexed?.() === true;
}

export interface Offer {
    want: boolean;
    /**
     * `off` when wanted, else: with a ready spell, `range`, `mana` or `disabled`; with none, `mana` (a waiting spell off cooldown costs
     * more than the hero has), `cooldown`, `block` (a waiting spell off cooldown and paid for, yet not castable: silenced, stunned) or
     * `nospell` (no eligible spell learned).
     */
    why: string;
    /** Waiting spells on cooldown, the shortest cooldown left among them, and the cheapest off cooldown and over the mana (absent: none). */
    cdN?: number;
    cdLeft?: number;
    minCost?: number;
    /** The ready spells that can target a hero, escapes left out, as `name:kind:cost:gap`. */
    list: string | undefined;
    pick?: SpellReady.CreepSpell;
    /** Mana left after the pick over the creep rule's reserve, over the escape-only reserve and over none. */
    over?: number;
    overEscape?: number;
    overNone?: number;
}

/** What a hero with `mana` could add on an enemy `d` away: the spells (HeroSpellsOf), E's disabled state, and the pick among them. */
export function Offer(spells: SpellReady.CreepSpells, mana: number, d: number, disabled: boolean): Offer {
    const ready: { s: SpellReady.CreepSpell; gap: number }[] = [];
    for (const s of spells.spells) if (!AbilityClasses.IsEscape(s.name)) ready.push({ s, gap: math.max(0, d - s.range) });
    const names: string[] = [];
    for (const r of ready) {
        if (names.length >= SETTINGS.ListMax) break;
        names.push(`${r.s.name}:${r.s.key ? "k" : "d"}:${whole(r.s.mana)}:${whole(r.gap)}`);
    }
    const list = names.length > 0 ? names.join(";") : undefined;
    let cdN = 0;
    let cdLeft: number | undefined;
    let minCost: number | undefined;
    let blocked = 0;
    for (const w of spells.waiting) {
        if (AbilityClasses.IsEscape(w.name)) continue;
        if (w.cd > 0) {
            cdN++;
            if (cdLeft === undefined || w.cd < cdLeft) cdLeft = w.cd;
        } else if (w.mana > mana) {
            if (minCost === undefined || w.mana < minCost) minCost = w.mana;
        } else blocked++;
    }
    let inRange = 0;
    let paid = 0;
    let key: SpellReady.CreepSpell | undefined;
    let dmg: SpellReady.CreepSpell | undefined;
    for (const r of ready) {
        if (r.gap > 0) continue;
        inRange++;
        if (r.s.mana > mana) continue;
        paid++;
        if (r.s.key) {
            if (key === undefined) key = r.s;
        } else if (dmg === undefined || r.s.dmg > dmg.dmg) dmg = r.s;
    }
    const pick = key !== undefined && !disabled ? key : dmg;
    if (pick === undefined) {
        let why: string;
        if (ready.length > 0) why = inRange === 0 ? "range" : paid === 0 ? "mana" : "disabled";
        else if (minCost !== undefined) why = "mana";
        else if (cdN > 0) why = "cooldown";
        else if (blocked > 0) why = "block";
        else why = "nospell";
        return { want: false, why, list, cdN: cdN > 0 ? cdN : undefined, cdLeft, minCost };
    }
    let escape = 0;
    for (const [name, cost] of pairs(spells.keys)) if (name !== pick.name && AbilityClasses.IsEscape(name) && cost > escape) escape = cost;
    return {
        want: true,
        why: "off",
        list,
        cdN: cdN > 0 ? cdN : undefined,
        cdLeft,
        minCost,
        pick,
        over: SpellSecure.OverReserve(mana, pick, spells.keys),
        overEscape: mana - pick.mana - escape,
        overNone: mana - pick.mana,
    };
}

function towerOn(bot: Unit, e: Unit): boolean {
    const at = e.GetLocation();
    const hull = e.GetBoundingRadius();
    for (const t of bot.GetNearbyTowers(SETTINGS.TowerRadius, true) ?? []) {
        const tl = t.GetLocation();
        if (tl === null || tl === undefined) continue;
        if (dist(at, tl) <= WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) + hull) return true;
    }
    return false;
}

function fieldsOf(bot: Unit, s: Pair, t0: number, lane: number): { fields: Telemetry.Fields<"choice">; want: boolean } {
    const me = bot.GetLocation();
    const at = s.e.GetLocation();
    const d = dist(me, at);
    const mana = bot.GetMana();
    const o = Offer(SpellReady.HeroSpellsOf(bot), mana, d, DisabledNow(s.e));
    const team = bot.GetTeam();
    let enemies = 0;
    for (const u of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (u.IsNull() || !u.IsAlive() || !u.CanBeSeen() || u.IsIllusion() || u.GetTeam() === team) continue;
        if (dist(me, u.GetLocation()) <= SETTINGS.Near) enemies++;
    }
    let allies = 0;
    for (let i = 1; i <= 5; i++) {
        const m = GetTeamMember(i);
        if (m === undefined || m === null || m.IsNull() || !m.IsAlive()) continue;
        if (dist(at, m.GetLocation()) <= SETTINGS.Near) allies++;
    }
    const pick = o.pick;
    const fields: Telemetry.Fields<"choice"> = [
        ["pid", bot.GetPlayerID()],
        ["kind", "assist"],
        ["go", 0],
        ["want", o.want ? 1 : 0],
        ["why", o.why],
        ["src", "shadow"],
        ["lane", lane],
        ["slot", r1(t0)],
        ["apid", s.p.GetPlayerID()],
        ["hep", s.e.GetPlayerID()],
        ["aehp", r2(s.e.GetHealth() / math.max(1, s.e.GetMaxHealth()))],
        ["ahd", whole(d)],
        ["apd", whole(dist(at, s.p.GetLocation()))],
        ["hhp", r2(bot.GetHealth() / math.max(1, bot.GetMaxHealth()))],
        ["amn", whole(mana)],
        ["amx", whole(bot.GetMaxMana())],
        ["mode", HDebug.ModeName(bot.GetActiveMode())],
        ["asl", o.list],
        ["asp", pick?.name],
        ["ask", pick !== undefined ? (pick.key ? "k" : "d") : undefined],
        ["asc", pick !== undefined ? whole(pick.mana) : undefined],
        ["asd", pick !== undefined ? whole(pick.dmg) : undefined],
        ["aov", o.over !== undefined ? whole(o.over) : undefined],
        ["aoe", o.overEscape !== undefined ? whole(o.overEscape) : undefined],
        ["aon", o.overNone !== undefined ? whole(o.overNone) : undefined],
        ["aet", towerOn(bot, s.e) ? 1 : 0],
        ["aen", enemies],
        ["aal", allies],
        ["adis", DisabledNow(s.e) ? 1 : 0],
        ["acd", o.cdN],
        ["acr", o.cdLeft !== undefined ? r1(o.cdLeft) : undefined],
        ["amc", o.minCost !== undefined ? whole(o.minCost) : undefined],
    ];
    return { fields, want: o.want };
}

/** The shadow's step, each tick per bot hero. Reads and logs; nothing is ordered. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || !bot.IsBot()) return;
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const list = attackers(bot.GetTeam(), now);
    const mine = slots[pid];
    if (list.length === 0 && mine === undefined) return;
    let held: Pair | undefined;
    if (list.length > 0 && bot.IsAlive() && LaneConfig.InLaningPhase()) held = situation(bot, list);
    if (mine !== undefined) {
        for (const [epid, slot] of pairs(mine)) {
            if (slot === undefined || now - slot.lastHeld < SETTINGS.Gap) continue;
            mine[epid as number] = undefined;
            if (!slot.written) Telemetry.Event("choice", slot.fields);
        }
    }
    if (held === undefined) return;
    const epid = held.e.GetPlayerID();
    const all = mine ?? {};
    slots[pid] = all;
    const known = all[epid];
    if (known !== undefined && known.written) {
        known.lastHeld = now;
        return;
    }
    // The slot is stored only with its fields, so a close never writes an empty line (fieldsOf may throw).
    const t0 = known !== undefined ? known.t0 : now;
    const lane = known !== undefined ? known.lane : bot.GetAssignedLane();
    const f = fieldsOf(bot, held, t0, lane);
    const slot: Slot = known ?? { t0, lastHeld: now, lane, written: false, fields: f.fields };
    all[epid] = slot;
    slot.lastHeld = now;
    slot.fields = f.fields;
    if (f.want) {
        slot.written = true;
        Telemetry.Event("choice", f.fields);
    }
}
