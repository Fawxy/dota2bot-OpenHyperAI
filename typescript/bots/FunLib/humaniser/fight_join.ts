/**
 * The fight join (Track B ticket 4a, `Ours.FightJoin`; doctrine D10). Valve's attack takes an enemy hero beyond the bot's attack
 * range +200 (ranged) or +500 (melee) only when a teammate bot is in attack mode on it (`VALVE-MODES-ENGINE.md` s3), which a human,
 * or a bot trading from laning, team roam or a spell, never is. So a bot stands 1,200 away while its ally trades.
 *
 * The situation: an allied hero A trades with enemy hero E (seen trading `Span` seconds apart inside the last `Window`: one targets
 * or damaged the other, so spells count, not only right-clicks), and bot B of A's team, within `Reach` of E, can stand in range
 * within `Arrive` s.
 * On, `mode_attack_generic` asks `Desire` at every mode choice: `Desire` while B joins, and the file's `Think` is then `Think` here;
 * undefined otherwise, and the file hands both back to Valve (or to the override hero's own). Off, `Shadow` (a Tick step) logs
 * the same lines with `src=shadow`.
 *
 * Lines: one `ev=choice kind=join` per (B, E) slot when the situation opens, and again when its answer turns to go; one
 * `ev=join` at the end of each go with how it ended and whether B damaged E.
 */
import { BotMode, Unit, UnitType, Vector } from "bots/ts_libs/dota";
import * as DangerRead from "bots/FunLib/humaniser/danger_read";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as Drill from "bots/FunLib/humaniser/drill";
import * as HeroHit from "bots/FunLib/humaniser/hero_hit";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import { IsHuman, IsHumanPid } from "bots/FunLib/humaniser/human_on";

export const SETTINGS = {
    /** Valve's widened attack reach for a target a teammate bot attacks (VALVE-MODES-ENGINE s3, read from the binary). */
    Reach: 2000,
    /** An ally and an enemy hero this close can be trading (judgement: a cast range with a step). */
    Pair: 1600,
    /** B must be able to stand in attack range within this many seconds (judgement: half of exchanges last 1 s, 13% 4 s or more). */
    Arrive: 3,
    /** A fight, not a poke: exchanges seen this far apart inside the last `Window` (judgement). One hit stays "recent" for the
     *  damage flag's 1 s, so a poke spans 1 s at most. */
    Span: 1.5,
    Window: 3,
    /** The damage flags' window (s). */
    Recent: 1,
    /** No join under this HP fraction (judgement; the funnel's step). */
    MinHp: 0.4,
    /** The join's attack desire: over laning (0.49 active), team roam's 0.72, ward; under roam's 0.90 tower walk, the decider's
     *  hard 0.98, farm's 1.10 run latch, a leading retreat (judgement, the definition's Hold). */
    Desire: 0.85,
    /** One ping on E per team per this many seconds, only with a human on the team (judgement). */
    PingEvery: 15,
    /** A slot closes after this long without its situation. */
    Gap: 3,
    /** The shadow asks at about the on arm's mode-choice rate. */
    ShadowEvery: 0.3,
};

/** Why B does not join E (first failing check), or `go`. */
export type Why = "go" | "stock" | "hp" | "retreat" | "busy" | "hit" | "lethal" | "tower" | "lethal_there" | "drill";
/** Why a join ended. */
export type End = "gone" | "over" | "far" | "hp" | "retreat" | "busy" | "lethal" | "tower" | "lethal_there" | "drill" | "lost";

interface Seen1 {
    t: number;
    pid: number;
    /** Which of `Via`'s signals held. */
    via: string;
}

interface Exchange {
    /** Per enemy pid, each frame in the last `Window` an allied hero was seen trading with it. */
    obs: Record<number, Seen1[] | undefined>;
    at: number;
}

interface Slot {
    t0: number;
    last: number;
    went: boolean;
}

interface Hold {
    e: Unit;
    epid: number;
    aid: number;
    t0: number;
    hit: boolean;
    /** B's last attack time when the join began. */
    lat: number;
}

const teams: Record<number, Exchange | undefined> = {};
const slots: Record<number, Record<number, Slot | undefined> | undefined> = {};
const holds: Record<number, Hold | undefined> = {};
const pinged: Record<string, number | undefined> = {};
const shadowAt: Record<number, number | undefined> = {};

export function ResetCache(): void {
    for (const k in teams) delete teams[k as unknown as number];
    for (const k in slots) delete slots[k as unknown as number];
    for (const k in holds) delete holds[k as unknown as number];
    for (const k in pinged) delete pinged[k];
    for (const k in shadowAt) delete shadowAt[k as unknown as number];
}

function sane(u: Unit | null | undefined): u is Unit {
    return u !== null && u !== undefined && !u.IsNull() && u.IsAlive();
}

function dist(a: Vector, b: Vector): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

/**
 * Whether A and E are trading now, as the signals that hold (undefined for none): `a` A targets E, `e` E targets A, `h` A was
 * damaged by E within `Recent`, `p` E was damaged by A's player. The damage flags count spells, so a human who opens with a spell
 * is seen; `p` reads an enemy handle, and the join line's `jvia` shows it live.
 */
export function Via(a: Unit, e: Unit): string | undefined {
    const v =
        (a.GetAttackTarget() === e ? "a" : "") +
        (e.GetAttackTarget() === a ? "e" : "") +
        (a.WasRecentlyDamagedByHero(e, SETTINGS.Recent) ? "h" : "") +
        (e.WasRecentlyDamagedByPlayer(a.GetPlayerID(), SETTINGS.Recent) ? "p" : "");
    return v === "" ? undefined : v;
}

/** The team's exchanges, read once a frame (one VM per team) and kept for `Window` seconds. */
function exchangeOf(team: number, now: number): Exchange {
    let x = teams[team];
    if (x === undefined) {
        x = { obs: {}, at: -1 };
        teams[team] = x;
    }
    if (x.at === now) return x;
    x.at = now;
    for (const [epid, list] of pairs(x.obs)) {
        const kept: Seen1[] = [];
        for (const o of list as Seen1[]) if (o.t >= now - SETTINGS.Window) kept.push(o);
        x.obs[epid as number] = kept.length > 0 ? kept : undefined;
    }
    const enemies = GetUnitList(UnitType.EnemyHeroes) ?? [];
    for (let i = 1; i <= 5; i++) {
        const a = GetTeamMember(i);
        if (!sane(a)) continue;
        const at = a.GetLocation();
        for (const e of enemies) {
            if (!sane(e) || e.IsIllusion() || dist(at, e.GetLocation()) > SETTINGS.Pair) continue;
            const via = Via(a, e);
            if (via === undefined) continue;
            const epid = e.GetPlayerID();
            const list = x.obs[epid] ?? [];
            x.obs[epid] = list;
            list.push({ t: now, pid: a.GetPlayerID(), via });
        }
    }
    return x;
}

/**
 * How long heroes of ours other than `except` have been seen trading with `epid` within the last `Window`: the first sighting to
 * the last, 0 for one frame, undefined for none.
 */
export function TradeSpan(x: Exchange, epid: number, except?: number): number | undefined {
    let first: number | undefined;
    let last: number | undefined;
    for (const o of x.obs[epid] ?? []) {
        if (o.pid === except) continue;
        if (first === undefined || o.t < first) first = o.t;
        if (last === undefined || o.t > last) last = o.t;
    }
    return first === undefined || last === undefined ? undefined : last - first;
}

const VIA_ORDER = ["a", "e", "h", "p"];

/** The ally of `pid` seen trading with `epid` most recently (a human first), and every signal seen for that pair in the window. */
function allyOf(x: Exchange, epid: number, pid: number): { pid: number; via: string } | undefined {
    let human: Seen1 | undefined;
    let best: Seen1 | undefined;
    const list = x.obs[epid] ?? [];
    for (const o of list) {
        if (o.pid === pid) continue;
        if (IsHumanPid(o.pid) && (human === undefined || o.t > human.t)) human = o;
        if (best === undefined || o.t > best.t) best = o;
    }
    const who = (human ?? best)?.pid;
    if (who === undefined) return undefined;
    const seen: Record<string, boolean> = {};
    for (const o of list) if (o.pid === who) for (const c of VIA_ORDER) if (string.find(o.via, c, 1, true)[0] !== undefined) seen[c] = true;
    let via = "";
    for (const c of VIA_ORDER) if (seen[c]) via += c;
    return { pid: who, via };
}

/** Where B would stand to hit E: E's place, stepped back towards B by B's attack range. */
function spotOf(bot: Unit, e: Unit): Vector {
    const b = bot.GetLocation();
    const p = e.GetLocation();
    const d = dist(b, p);
    const r = math.min(d, bot.GetAttackRange());
    if (d < 1) return p;
    return Vector(p.x + ((b.x - p.x) * r) / d, p.y + ((b.y - p.y) * r) / d, p.z);
}

function arrival(bot: Unit, e: Unit): number {
    const gap = dist(bot.GetLocation(), e.GetLocation()) - bot.GetAttackRange() - bot.GetBoundingRadius() - e.GetBoundingRadius();
    return math.max(0, gap) / math.max(100, bot.GetCurrentMovementSpeed());
}

/** The checks on B, in the funnel's order; the same for a start and for keeping a join. */
function checks(bot: Unit, e: Unit, holding: boolean): Why {
    if (!holding && bot.GetActiveMode() === BotMode.Attack && bot.GetAttackTarget() === e) return "stock";
    if (bot.GetHealth() < SETTINGS.MinHp * bot.GetMaxHealth()) return "hp";
    if (bot.GetActiveMode() === BotMode.Retreat) return "retreat";
    if (bot.IsChanneling()) return "busy";
    if (!holding && HeroHit.By(bot, 1) > 0 && !bot.WasRecentlyDamagedByHero(e, 1)) return "hit";
    // The join's desire skips Chooser.Gate, so it asks the drill what the Gate would: a held hero (bench, statue, actor, a cast
    // in setup) and a released cast whose rig does not release attack take no join.
    if (Drill.Held(bot) || Drill.InLaneDenies(bot, "attack") || Drill.RigDesire(bot, "attack") === 0) return "drill";
    if (DangerRead.At(bot, bot.GetLocation()).cls === "lethal") return "lethal";
    const there = DangerRead.At(bot, spotOf(bot, e));
    if (there.etw > 0) return "tower";
    if (there.cls === "lethal") return "lethal_there";
    return "go";
}

interface Seen {
    e: Unit;
    ally: number;
    via: string;
    ex: number;
    d: number;
    arr: number;
}

/** The enemy heroes B could join on now (the situation, before B's own checks), nearest first. */
function situations(bot: Unit, now: number): Seen[] {
    const x = exchangeOf(bot.GetTeam(), now);
    const pid = bot.GetPlayerID();
    const out: Seen[] = [];
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!sane(e) || e.IsIllusion() || !e.CanBeSeen()) continue;
        const d = GetUnitToUnitDistance(bot, e);
        if (d > SETTINGS.Reach) continue;
        const epid = e.GetPlayerID();
        const ex = TradeSpan(x, epid, pid);
        if (ex === undefined || ex < SETTINGS.Span) continue;
        const arr = arrival(bot, e);
        if (arr > SETTINGS.Arrive) continue;
        const ally = allyOf(x, epid, pid);
        if (ally === undefined) continue;
        out.push({ e, ally: ally.pid, via: ally.via, ex, d, arr });
    }
    out.sort((a, b) => a.d - b.d);
    return out;
}

function humanOnTeam(): boolean {
    for (let i = 1; i <= 5; i++) {
        const m = GetTeamMember(i);
        if (m !== null && m !== undefined && !m.IsNull() && IsHuman(m)) return true;
    }
    return false;
}

const r1 = (v: number): number => math.floor(v * 10 + 0.5) / 10;

function line(bot: Unit, s: Seen, why: Why, on: boolean, slot: Slot, aid?: number, ping?: boolean): void {
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["aid", aid],
        ["kind", "join"],
        ["src", on ? "own" : "shadow"],
        ["want", why === "go" ? 1 : 0],
        ["go", on && why === "go" ? 1 : 0],
        ["why", why === "go" ? (on ? undefined : "off") : why],
        ["slot", r1(slot.t0)],
        ["lane", bot.GetAssignedLane()],
        ["jt", s.e.GetPlayerID()],
        ["ja", s.ally],
        ["jh", IsHumanPid(s.ally) ? 1 : 0],
        ["jd", math.floor(s.d)],
        ["jar", r1(s.arr)],
        ["jex", r1(s.ex)],
        ["jvia", s.via],
        ["hpp", math.floor((100 * bot.GetHealth()) / bot.GetMaxHealth()) / 100],
        ["mode", HDebug.ModeName(bot.GetActiveMode())],
        ["png", ping === true ? 1 : undefined],
    ]);
}

/** Opens or refreshes (B, E)'s slot and writes its line when it opens, or when its answer first turns to go. */
function note(bot: Unit, s: Seen, why: Why, on: boolean, now: number, aid?: number, ping?: boolean): void {
    const pid = bot.GetPlayerID();
    const mine = slots[pid] ?? {};
    slots[pid] = mine;
    const epid = s.e.GetPlayerID();
    let slot = mine[epid];
    if (slot !== undefined && now - slot.last > SETTINGS.Gap) slot = undefined;
    if (slot === undefined) {
        slot = { t0: now, last: now, went: why === "go" };
        mine[epid] = slot;
        line(bot, s, why, on, slot, aid, ping);
        return;
    }
    slot.last = now;
    if (why === "go" && !slot.went) {
        slot.went = true;
        line(bot, s, why, on, slot, aid, ping);
    }
}

function finish(bot: Unit, h: Hold, why: End, now: number): void {
    holds[bot.GetPlayerID()] = undefined;
    Telemetry.Event("join", [
        ["pid", bot.GetPlayerID()],
        ["aid", h.aid],
        ["tgt", h.epid],
        ["secs", r1(now - h.t0)],
        ["hit", h.hit ? 1 : 0],
        ["why", why],
    ]);
}

/** Whether the join still stands, and why not. */
function keep(bot: Unit, h: Hold, now: number): End | undefined {
    const e = h.e;
    if (!sane(e) || !e.CanBeSeen()) return "gone";
    if (GetUnitToUnitDistance(bot, e) > SETTINGS.Reach) return "far";
    const x = exchangeOf(bot.GetTeam(), now);
    if (TradeSpan(x, h.epid) === undefined) return "over";
    const why = checks(bot, e, true);
    return why === "go" ? undefined : (why as End);
}

/**
 * Asked by mode_attack_generic's GetDesire, switch on, at every mode choice (0.2 to 0.4 s). The join's desire while B joins, else
 * undefined: the file then returns Valve's (or the override hero's) answer and hands its Think back at the same call.
 */
export function Desire(bot: Unit): number | undefined {
    if (!Ours.On("FightJoin") || !bot.IsBot() || !sane(bot)) return undefined;
    const now = DotaTime();
    const pid = bot.GetPlayerID();
    const h = holds[pid];
    if (h !== undefined) {
        // The slot stays fresh while the join holds, so its `Gap` runs from the join's end, not its start (review: a join held
        // over 3 s and then lost opened a new slot and went again at once).
        const held = slots[pid]?.[h.epid];
        if (held !== undefined) held.last = now;
        // An attack fired at E since the join began. Not E's damage flags: on an enemy handle they read false (rig2: seven attacks
        // on the Dire pos1 logged hit=0).
        if (!h.hit && bot.GetAttackTarget() === h.e && bot.GetLastAttackTime() > h.lat) h.hit = true;
        // The mode choice before this one gave the hero to another mode: the join has lost it.
        if (now - h.t0 > 0.5 && bot.GetActiveMode() !== BotMode.Attack) {
            finish(bot, h, "lost", now);
            return undefined;
        }
        const end = keep(bot, h, now);
        if (end === undefined) return SETTINGS.Desire;
        finish(bot, h, end, now);
        return undefined;
    }
    for (const s of situations(bot, now)) {
        // One go per slot: a join that ended (lost to another mode, the fight over) is not started again on the same E until the
        // situation has been gone `Gap` seconds, so a mode choice that keeps outbidding it cannot start one every round.
        const open = slots[pid]?.[s.e.GetPlayerID()];
        if (open !== undefined && open.went && now - open.last <= SETTINGS.Gap) {
            open.last = now;
            continue;
        }
        const why = checks(bot, s.e, false);
        if (why !== "go") {
            note(bot, s, why, true, now);
            continue;
        }
        const aid = Telemetry.NextAid(pid);
        const key = `${bot.GetTeam()}:${s.e.GetPlayerID()}`;
        const last = pinged[key];
        let ping = false;
        if (humanOnTeam() && (last === undefined || now - last >= SETTINGS.PingEvery)) {
            const at = s.e.GetLocation();
            bot.ActionImmediate_Ping(at.x, at.y, true);
            pinged[key] = now;
            ping = true;
        }
        note(bot, s, why, true, now, aid, ping);
        holds[pid] = { e: s.e, epid: s.e.GetPlayerID(), aid, t0: now, hit: false, lat: bot.GetLastAttackTime() };
        return SETTINGS.Desire;
    }
    return undefined;
}

/** Read once at load by mode_attack_generic: off, the file defines nothing of ours and Valve's attack mode is untouched. */
export function Enabled(): boolean {
    return Ours.On("FightJoin");
}

/** Whether B is joining now (the file's Think is this module's). */
export function Joining(bot: Unit): boolean {
    return holds[bot.GetPlayerID()] !== undefined;
}

/** The join's Think: aim Valve's target at E for OHA's spells (`J.GetProperTarget`) and attack it, never over a cast or a channel. */
export function Think(bot: Unit): void {
    const h = holds[bot.GetPlayerID()];
    if (h === undefined || !sane(h.e) || !h.e.CanBeSeen()) return;
    bot.SetTarget(h.e);
    if (bot.IsChanneling() || bot.IsCastingAbility() || bot.IsUsingAbility()) return;
    if (bot.GetAttackTarget() === h.e) return;
    bot.Action_AttackUnit(h.e, false);
}

/** The hand-back: Valve's attack keeps no target of ours (its OnEnd clears it only when the mode changes). */
export function Release(bot: Unit): void {
    bot.SetTarget(undefined as unknown as Unit);
}

/** Switch off: the same situations and checks, logged as `src=shadow`, every bot hero, ordered nothing. Telemetry on only. */
export function Shadow(bot: Unit): void {
    if (!Telemetry.IsEnabled() || Ours.On("FightJoin") || !bot.IsBot() || !sane(bot) || bot.IsIllusion()) return;
    const now = DotaTime();
    if (now < 0) return;
    // At the on arm's rate (a mode choice every 0.2 to 0.4 s), so both arms open the same slots.
    const pid = bot.GetPlayerID();
    const last = shadowAt[pid];
    if (last !== undefined && now - last < SETTINGS.ShadowEvery) return;
    shadowAt[pid] = now;
    for (const s of situations(bot, now)) note(bot, s, checks(bot, s.e, false), false, now);
}

