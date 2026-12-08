/**
 * The poke (`Ours.LaneThink`; master proposal 2026-12-09-route-a-laning-think.md s2, Probe 3): what Valve's laning does to an
 * enemy hero, for a hero whose laning Think is ours. One right-click on the nearest seen enemy hero from a short step in, when
 * no enemy hero is attacking ours, the swing is ready by the end of the step and the stand is outside their towers' reach. The
 * lane's creeps come first: the row sits under the host's last hit and deny (states/lane_table). Before the wind-up the start's
 * rule is asked again every frame; past it the click is finished. No hold: the row gives a frame's order only while laning is
 * the active mode.
 */
import type * as Lib from "bots/FunLib/engine/tasks";
import { BotMode, Unit, UnitType } from "bots/ts_libs/dota";
import { ForOurs as Tasks } from "bots/FunLib/humaniser/tasks";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";
import * as Threat from "bots/FunLib/humaniser/threat";
import * as WorldFacts from "bots/FunLib/humaniser/world_facts";

export const SETTINGS = {
    /** Units past its attack reach a hero steps in from. Fitted: 94% of Valve's pokes begin within reach + 200 (Probe 3). */
    StepIn: 200,
    /** Own HP share under which a hero does not start. `judgement`: Valve's pokes average 80 to 89% by role. */
    OwnHp: 0.7,
    /** Enemy heroes and towers are read within this of the hero. */
    Radius: 1600,
    /** Seconds past the expected fire after which an unfired click is dropped; a logged backstop (`end=late`). `judgement`. */
    Late: 1,
    /** Seconds with no step after which another mode is taken to have had the hero (`end=cut`): two Think frames at timescale 8. */
    Gap: 0.6,
};

/** The attack animations (engine lasthit.ts). */
const ACTIVITY_ATTACK = 1503;
const ACTIVITY_ATTACK2 = 1504;

/** Reads the typed Unit does not declare. */
interface Swinger {
    GetAnimActivity(): number;
    GetAttackPoint(): number;
    GetAttackSpeed(): number;
    GetLastAttackTime(): number;
    GetBoundingRadius(): number;
}

export interface In {
    /** Own HP share. */
    hp: number;
    /** Distance to the enemy hero and the hero's attack reach on it. */
    dist: number;
    reach: number;
    speed: number;
    /** Seconds until the hero can start a swing. */
    cooldown: number;
    /** An enemy hero's attack target is this hero. */
    targeted: boolean;
    /** From where the hero would attack, the distance to the nearest enemy tower's reach (0 or less: inside it); undefined with none near. */
    towerGap: number | undefined;
}

/** Why a hero does not start a poke; undefined when it does. `cooldown` is asked at the start only (`started` leaves it out). */
export function Refusal(this: void, i: In, started?: boolean): string | undefined {
    if (i.hp < SETTINGS.OwnHp) return "hp";
    if (i.targeted) return "targeted";
    const step = math.max(0, i.dist - i.reach);
    if (step > SETTINGS.StepIn) return "far";
    if (i.towerGap !== undefined && i.towerGap <= 0) return "tower";
    if (started !== true && i.cooldown > step / math.max(100, i.speed)) return "cooldown";
    return undefined;
}

interface Click {
    enemy: Unit;
    t0: number;
    /** GetLastAttackTime at the start: a later value is the fire. */
    last0: number;
    fireBy: number;
    /** The last frame the row gave the order. */
    at: number;
    d: number;
    rch: number;
    hp: number;
    ehp: number;
}
const clicks: Record<number, Click | undefined> = {};

export function Reset(): void {
    for (const k in clicks) clicks[k] = undefined;
}

function seen(e: Unit): boolean {
    return !e.IsNull() && e.IsAlive() && e.CanBeSeen();
}

function between(a: { x: number; y: number }, b: { x: number; y: number }): number {
    return math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
}

function nearest(bot: Unit): Unit | undefined {
    const at = bot.GetLocation();
    let best: Unit | undefined;
    let bd = SETTINGS.Radius;
    for (const e of GetUnitList(UnitType.EnemyHeroes) ?? []) {
        if (!seen(e) || e.IsIllusion()) continue;
        const d = between(at, e.GetLocation());
        if (d < bd) {
            bd = d;
            best = e;
        }
    }
    return best;
}

function targeted(bot: Unit): boolean {
    for (const e of bot.GetNearbyHeroes(SETTINGS.Radius, true, BotMode.None) ?? []) {
        if (e.IsAlive() && e.GetAttackTarget() === bot) return true;
    }
    return false;
}

function read(bot: Unit, enemy: Unit): In {
    const at = bot.GetLocation();
    const eAt = enemy.GetLocation();
    const dist = between(at, eAt);
    const reach = Tasks.Verbs()!.attackReach(bot as unknown as Lib.TaskUnit, enemy as unknown as Lib.TaskCreep);
    // Where the swing starts from: the hero's place inside reach, else the point at reach on the line to the enemy.
    const k = dist > reach ? reach / dist : 1;
    const stand = { x: eAt.x + (at.x - eAt.x) * k, y: eAt.y + (at.y - eAt.y) * k };
    const hull = (bot as unknown as Swinger).GetBoundingRadius();
    let towerGap: number | undefined;
    for (const t of bot.GetNearbyTowers(SETTINGS.Radius, true) ?? []) {
        const g = between(stand, t.GetLocation()) - WorldFacts.TowerReach(t, Threat.SETTINGS.TowerReach) - hull;
        if (towerGap === undefined || g < towerGap) towerGap = g;
    }
    return {
        hp: bot.GetHealth() / math.max(1, bot.GetMaxHealth()),
        dist,
        reach,
        speed: bot.GetCurrentMovementSpeed(),
        cooldown: Tasks.Verbs()!.cooldownLeft(bot as unknown as Lib.TaskUnit),
        targeted: targeted(bot),
        towerGap,
    };
}

function windingUp(bot: Unit, enemy: Unit): boolean {
    const act = (bot as unknown as Swinger).GetAnimActivity();
    return (act === ACTIVITY_ATTACK || act === ACTIVITY_ATTACK2) && bot.GetAttackTarget() === enemy;
}

/** Why the open click is over; undefined while it goes on. */
function over(bot: Unit, c: Click, now: number): string | undefined {
    if (now - c.at > SETTINGS.Gap) return "cut";
    if ((bot as unknown as Swinger).GetLastAttackTime() > c.last0) return "fire";
    if (!seen(c.enemy)) return "gone";
    if (windingUp(bot, c.enemy)) return undefined;
    if (now > c.fireBy + SETTINGS.Late) return "late";
    return Refusal(read(bot, c.enemy), true);
}

function close(bot: Unit, c: Click, why: string, now: number): void {
    clicks[bot.GetPlayerID()] = undefined;
    Telemetry.Event("poke", [
        ["pid", bot.GetPlayerID()],
        ["epid", c.enemy.IsNull() ? undefined : c.enemy.GetPlayerID()],
        ["d", math.floor(c.d)],
        ["rch", math.floor(c.rch)],
        ["hp", math.floor(c.hp * 100) / 100],
        ["ehp", math.floor(c.ehp * 100) / 100],
        ["dur", math.floor((now - c.t0) * 100) / 100],
        ["end", why],
    ]);
}

/** Whether the poke has this laning frame: a click under way that is not over, or a new one that passes the start's rule. */
export function Wants(bot: Unit): boolean {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const open = clicks[pid];
    if (open !== undefined) {
        const why = over(bot, open, now);
        if (why === undefined) return true;
        close(bot, open, why, now);
    }
    if (bot.IsChanneling() || bot.IsUsingAbility() || bot.IsCastingAbility()) return false;
    const enemy = nearest(bot);
    if (enemy === undefined) return false;
    const i = read(bot, enemy);
    if (Refusal(i) !== undefined) return false;
    const s = bot as unknown as Swinger;
    clicks[pid] = {
        enemy,
        t0: now,
        last0: s.GetLastAttackTime(),
        fireBy: now + math.max(0, i.dist - i.reach) / math.max(100, i.speed) + s.GetAttackPoint() / math.max(0.01, s.GetAttackSpeed()),
        at: now,
        d: i.dist,
        rch: i.reach,
        hp: i.hp,
        ehp: enemy.GetHealth() / math.max(1, enemy.GetMaxHealth()),
    };
    return true;
}

/** The frame's order for the open click: the attack, given once. */
export function Step(bot: Unit): boolean {
    const c = clicks[bot.GetPlayerID()];
    if (c === undefined) return false;
    c.at = DotaTime();
    bot.Action_AttackUnit(c.enemy, true);
    return true;
}
