/**
 * Retreat clamp (Track B, `Ours.RetreatClamp`; master BACKLOG [D2]): OHA's retreat formula has no lower clamp, and its
 * subtractions (the laning-phase drop above all) take it below 0. A negative Lua desire runs Valve's C++ retreat desire,
 * which walks a hero at high HP out of lane for about a second. On, the desire is at least 0, so retreat cannot win there,
 * while the hero's HP is at least `MinHp`: under it OHA's negative stands and C++ retreat keeps walking a hurt hero home (the
 * drop's own HP check is 25% with 5 s of regen added; the smoke games on 82a6a386 and 3638e2a5 lost three heroes walked back into
 * lane at 22 to 32% HP). Off, OHA's answer stands. Either way one `ev=clamp` line per run of negative answers, at its end (`on` 0: the shadow).
 */
import { BotMode, Unit } from "bots/ts_libs/dota";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /** A run not asked about for this long ended unseen (the hero died, or `Ours.Retreat` answered). */
    Gap: 2,
    /** The least HP fraction (raw, no regen) at which the clamp applies (the user's pick, judgement). */
    MinHp: 0.4,
};

interface Run {
    start: number;
    last: number;
    min: number;
    hp: number;
    hpl: number;
    ret: boolean;
    /** Seconds of the run that followed an ask under `MinHp`, and how many asks were. */
    gs: number;
    gn: number;
    guarded: boolean;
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
    if (r.guarded) r.gs += at - r.last;
    Telemetry.Event("clamp", [
        ["pid", pid],
        ["on", Ours.On("RetreatClamp") ? 1 : 0],
        ["secs", math.floor((at - r.start) * 10) / 10],
        ["min", math.floor(r.min * 100) / 100],
        ["hp", r.hp],
        ["hpl", r.hpl],
        ["ret", r.ret ? 1 : 0],
        ["gn", r.gn],
        ["gs", math.floor(r.gs * 10) / 10],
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
        const guarded = bot.GetHealth() < SETTINGS.MinHp * bot.GetMaxHealth();
        if (r === undefined) {
            // The first ask's active mode is still the one the previous desire chose, so it is not counted.
            runs[pid] = { start: now, last: now, min: desire, hp, hpl: hp, ret: false, gs: 0, gn: guarded ? 1 : 0, guarded };
        } else {
            if (r.guarded) r.gs += now - r.last;
            r.last = now;
            r.min = math.min(r.min, desire);
            r.hpl = math.min(r.hpl, hp);
            r.ret = r.ret || bot.GetActiveMode() === BotMode.Retreat;
            if (guarded) r.gn++;
            r.guarded = guarded;
        }
        return Ours.On("RetreatClamp") && !guarded ? 0 : desire;
    }
    if (r !== undefined) close(pid, now, "rose");
    return desire;
}
