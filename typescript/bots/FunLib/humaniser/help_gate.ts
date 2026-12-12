/**
 * Help gate (Track B, `Ours.HelpGate`; doctrine D1, master BACKLOG [D3]): OHA's team roam has two help bids,
 * `ConsiderHelpAlly` (0.98 above 60% HP) and `X.ConsiderHelpWhenCoreIsTargeted` (1.96 x HP, capped at 0.98). Both refuse
 * while team roam holds the hero (`not J.IsGoingOnSomeone`), so a bid wins one round and drops to 0, and the mode it took the
 * hero from takes it back: a retreating hero turns, stalls and turns again. On, a bid stands down while the danger read where
 * the hero stands says it would die (`cls` lethal: enemy damage over the read's window at least its HP), and team roam goes on
 * to its next branch as stock does when the bid is false. A lethal read of the gate's own stands for `Hold` seconds: near the
 * line the read flickers between lethal and zone or chip within a second. Only the gate's reads count (they are taken at a
 * bid), never the `ev=danger` line, which runs only with telemetry on; so a bid that comes with no gate read in the second
 * before it and reads zone or chip passes, even 0.8 s after a lethal line (batch hg1: 3 such bids, 1 turn).
 * Off, OHA's answer stands; the shadow read still fills DangerRead's caches (unseen-enemy estimates, reach), as on.
 *
 * Both arms write one `ev=choice kind=help_gate` line when a run of one branch's bids opens (no bid of it for `Gap` seconds) and
 * again when its answer changes (wanted or not): `src` own with the switch on, else shadow; `want` 1 at lethal; `go` 1 when the
 * gate made the bid stand down; `why` the danger class when not wanted, `off` on a wanted shadow line.
 */
import { Unit } from "bots/ts_libs/dota";
import * as DangerRead from "bots/FunLib/humaniser/danger_read";
import * as HDebug from "bots/FunLib/humaniser/debug";
import * as Ours from "bots/FunLib/humaniser/ours";
import * as Telemetry from "bots/FunLib/humaniser/telemetry";

export const SETTINGS = {
    /** A branch not bidding for this long ends its run; the next bid opens a new line (s). judgement. */
    Gap: 1,
    /** A hero's danger read is reused for this long between bids (s): the read is a team frame and a walk per enemy. judgement. */
    Fresh: 0.25,
    /** A lethal read of the gate's own still stands down a bid this long after it (s). judgement: the read's flicker. */
    Hold: 1,
};

export type Branch = "ally" | "core";

interface Run {
    last: number;
    want: boolean;
}

const runs: Record<string, Run | undefined> = {};
const reads: Record<number, { t: number; d: DangerRead.Danger } | undefined> = {};
/** By pid: when the gate last read the hero lethal. */
const lethalAt: Record<number, number | undefined> = {};

export function ResetCache(): void {
    for (const k in runs) delete runs[k];
    for (const k in reads) delete reads[k as unknown as number];
    for (const k in lethalAt) delete lethalAt[k as unknown as number];
}

function readOf(bot: Unit, now: number): DangerRead.Danger {
    const pid = bot.GetPlayerID();
    const r = reads[pid];
    if (r !== undefined && now - r.t >= 0 && now - r.t < SETTINGS.Fresh) return r.d;
    const d = DangerRead.At(bot, bot.GetLocation());
    reads[pid] = { t: now, d };
    if (d.cls === "lethal") lethalAt[pid] = now;
    return d;
}

const r1 = (v: number): number => math.floor(v * 10 + 0.5) / 10;

function line(bot: Unit, br: Branch, bid: number, target: Unit | undefined, d: DangerRead.Danger, want: boolean, on: boolean, now: number): void {
    const tgt = target !== undefined && !target.IsNull() && target.IsHero() ? target.GetPlayerID() : undefined;
    Telemetry.Event("choice", [
        ["pid", bot.GetPlayerID()],
        ["kind", "help_gate"],
        ["src", on ? "own" : "shadow"],
        ["want", want ? 1 : 0],
        ["go", on && want ? 1 : 0],
        ["why", want ? (on ? undefined : "off") : d.cls],
        ["dcls", d.cls],
        ["slot", r1(now)],
        ["lane", bot.GetAssignedLane()],
        ["mode", HDebug.ModeName(bot.GetActiveMode())],
        ["hpp", math.floor((100 * bot.GetHealth()) / bot.GetMaxHealth()) / 100],
        ["hbr", br],
        ["hbid", math.floor(bid * 100 + 0.5) / 100],
        ["htgt", tgt],
        ["dtot", math.floor(d.tot + 0.5)],
        ["dttk", d.tttk === undefined ? undefined : r1(d.tttk)],
    ]);
}

/**
 * Asked by team roam's GetDesireHelper when branch `br` would bid `bid` on `target`; true lets the bid stand (always with the
 * switch off), false makes it stand down (the branch answers as if it had not fired).
 */
export function Allow(bot: Unit, br: Branch, bid: number, target?: Unit): boolean {
    const now = DotaTime();
    const d = readOf(bot, now);
    const last = lethalAt[bot.GetPlayerID()];
    const want = d.cls === "lethal" || (last !== undefined && now - last >= 0 && now - last <= SETTINGS.Hold);
    const on = Ours.On("HelpGate");
    const key = `${bot.GetPlayerID()}:${br}`;
    const run = runs[key];
    if (run === undefined || now - run.last > SETTINGS.Gap || run.want !== want) {
        runs[key] = { last: now, want };
        line(bot, br, bid, target, d, want, on, now);
    } else {
        run.last = now;
    }
    return !(on && want);
}
