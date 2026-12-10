/**
 * Retreat clamp (Track B, `Ours.RetreatClamp`; master BACKLOG [D2]): OHA's retreat formula has no lower clamp, and its
 * subtractions (the laning-phase drop above all) take it below 0. A negative Lua desire runs Valve's C++ retreat desire,
 * which walks a hero at high HP out of lane for about a second. On, the desire is at least 0, so retreat cannot win there.
 * Off, OHA's answer stands. Either way one `ev=clamp` line per run of negative answers, at its end (`on` 0: the shadow).
 */
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /** A run not asked about for this long ended unseen (the hero died, or `Ours.Retreat` answered). */
    Gap: 2,
};

interface Run {
    start: number;
    last: number;
    min: number;
    hp: number;
    hpl: number;
    ret: boolean;
}

const runs: Record<number, Run | undefined> = {};

export function ResetCache(): void {
    for (const k in runs) delete runs[k as unknown as number];
}

function hpPct(bot: Unit): number {
    return math.floor((100 * bot.GetHealth()) / bot.GetMaxHealth());
}

function close(pid: number, at: number, why: string): void {
    const r = runs[pid];
    if (r === undefined) return;
    runs[pid] = undefined;
    Telemetry.Event("clamp", [
        ["pid", pid],
        ["on", Ours.On("RetreatClamp") ? 1 : 0],
        ["secs", math.floor((at - r.start) * 10) / 10],
        ["min", math.floor(r.min * 100) / 100],
        ["hp", r.hp],
        ["hpl", r.hpl],
        ["ret", r.ret ? 1 : 0],
        ["why", why],
    ]);
}

/** Asked with every answer of OHA's retreat GetDesire (only its formula goes below 0); returns the desire to use. */
export function Apply(bot: Unit, desire: number): number {
    const pid = bot.GetPlayerID();
    const now = DotaTime();
    const open = runs[pid];
    if (open !== undefined && now - open.last > SETTINGS.Gap) close(pid, open.last, "gap");
    const r = runs[pid];
    if (desire < 0) {
        const hp = hpPct(bot);
        if (r === undefined) {
            // The first ask's active mode is still the one the previous desire chose, so it is not counted.
            runs[pid] = { start: now, last: now, min: desire, hp, hpl: hp, ret: false };
        } else {
            r.last = now;
            r.min = math.min(r.min, desire);
            r.hpl = math.min(r.hpl, hp);
            r.ret = r.ret || bot.GetActiveMode() === BotMode.Retreat;
        }
        return Ours.On("RetreatClamp") ? 0 : desire;
    }
    if (r !== undefined) close(pid, now, "rose");
    return desire;
}
