/**
 * OHA retreat's hand-off to Valve (anti-dummy sprint 1, ticket 3; logging only). A Lua `GetDesire` that returns a negative
 * value runs the C++ `GetDesire` in its place (master docs/team/VALVE-MODES-ENGINE.md s2), so while `mode_retreat_generic.lua`'s
 * formula is below zero the hero's retreat is Valve's C++ one. The laning-stage drop (-0.75 while `J.IsInLaningPhase`: before
 * 10:00, or 14:00 under 8,000 net worth) is what usually takes it there.
 *
 * Each stretch of negative returns is one episode: `ev=retreat_fall ph=start` at its first negative return and `ph=end` at the
 * first return of zero or more. Called from that file's `GetDesire` on every call; nothing reads the answer.
 */
import { Unit } from "bots/ts_libs/dota";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

/** The laning-stage drop's size in `mode_retreat_generic.lua` (`nDesire - 0.75`): a negative value with the drop that this
 *  brings back to zero or more was taken below zero by the drop alone. */
const LANING_DROP = 0.75;

interface Episode {
    t: number;
    min: number;
    calls: number;
    pushed: number;
}

const episodes: Record<number, Episode | undefined> = {};

/** Drops the open episodes (tests). */
export function ResetCache(): void {
    for (const [k] of pairs(episodes)) episodes[k as number] = undefined;
}

function round2(v: number): number {
    return math.floor(v * 100 + 0.5) / 100;
}

/**
 * One `GetDesire` result of OHA's retreat. `drop`: the laning-stage drop was applied on this call; `unseen`: OHA's own count of
 * enemy heroes last seen within 3,200 in the last 5 s (`unseenCount`, undefined when the formula returned before it); `visible`:
 * its enemy heroes within 1,600 in sight (`#nEnemyHeroes`).
 */
function note(this: void, bot: Unit, d: unknown, drop: boolean, unseen: number | undefined, visible: number | undefined): void {
    if (!Telemetry.IsEnabled() || type(d) !== "number") return;
    const v = d as number;
    const pid = bot.GetPlayerID();
    const ep = episodes[pid];
    const pushed = drop && v + LANING_DROP >= 0;
    if (v < 0) {
        if (ep !== undefined) {
            ep.calls++;
            if (v < ep.min) ep.min = v;
            if (pushed) ep.pushed++;
            return;
        }
        episodes[pid] = { t: DotaTime(), min: v, calls: 1, pushed: pushed ? 1 : 0 };
        Telemetry.Event("retreat_fall", [
            ["pid", pid],
            ["ph", "start"],
            ["d", round2(v)],
            ["drop", drop ? 1 : 0],
            ["push", pushed ? 1 : 0],
            ["un", unseen],
            ["ne", visible],
            ["hp", math.floor((bot.GetHealth() / bot.GetMaxHealth()) * 100 + 0.5)],
            ["am", HDebug.ModeName(bot.GetActiveMode())],
            ["ad", round2(bot.GetActiveModeDesire())],
        ]);
        return;
    }
    if (ep === undefined) return;
    episodes[pid] = undefined;
    Telemetry.Event("retreat_fall", [
        ["pid", pid],
        ["ph", "end"],
        ["d", round2(v)],
        ["secs", round2(DotaTime() - ep.t)],
        ["dmin", round2(ep.min)],
        ["calls", ep.calls],
        ["npush", ep.pushed],
        ["un", unseen],
        ["ne", visible],
        ["hp", math.floor((bot.GetHealth() / bot.GetMaxHealth()) * 100 + 0.5)],
        ["am", HDebug.ModeName(bot.GetActiveMode())],
        ["ad", round2(bot.GetActiveModeDesire())],
    ]);
}

/** `note`, guarded: called from inside OHA's retreat `GetDesire`, so a fault here is logged (ev=lua_error) and never reaches it. */
export const Note = Telemetry.Guard("RetreatFall.Note", note, () => undefined);
