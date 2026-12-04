import { get } from "./adapter";
import { cooldownLeft, returnTime, stepBudget } from "./lasthit";
import { Reason, Result, TaskCreep, TaskUnit, Vec } from "./types";
import { dist, hold, now, StopOpts, stopped, targetLost, vec } from "./verbs_util";

export interface AttackStepOpts extends StopOpts {
    /** Seconds from the attack order to see it fire before giving up with `missed`. */
    confirmFor: number;
    /** Never walk farther than this many game units from where the attack fired. Default: only `budget` limits it. */
    maxStep?: number;
    /** Adapter hold tag reported every frame after the attack fired, while the bot walks or waits for the next attack. */
    hold?: string;
}

export interface AttackStepResult extends Result {
    /** The attack fired: the bot's last attack time rose past its reading at the order. */
    fired: boolean;
    /** The bot's last attack time at the fire (the attack clock's time). */
    firedAt?: number;
    /** Distance from where the attack fired to where the bot is at return. */
    stepped: number;
    /** Seconds by which, at return after `ok`, the time to get back exceeds the cooldown left (0 on time). */
    late: number;
}

function lost(t: TaskCreep): boolean {
    return targetLost(t) || t.GetLocation() === undefined;
}

/**
 * One cycle of attack, then walk until the next attack can start. Orders one attack on `target` and waits for it to fire (never
 * moves before). After it fired, once the cooldown left exceeds the time to be back in reach facing the target (`returnTime`),
 * `to(budget)` is asked once for a point (`budget`: `stepBudget`) and one move order goes toward it, capped at
 * min(budget, `maxStep`) from the bot; then the verb waits until the cooldown left is no longer than the way back and returns, so
 * the caller's next attack order fires as the cooldown ends. `to` answering nothing stands the bot still. A target gone after the
 * attack fired ends `no_target` with success; before it, with failure.
 */
export function* attackStep(
    bot: TaskUnit,
    target: TaskCreep,
    to: (this: void, budget: number) => Vec | undefined,
    opts: AttackStepOpts,
): Generator<void, AttackStepResult, unknown> {
    let firedAt: number | undefined;
    let from: Vec | undefined;
    const finish = (reason: Reason, success: boolean, late = 0): AttackStepResult => ({
        success,
        reason,
        fired: firedAt !== undefined,
        firedAt,
        stepped: from !== undefined ? dist(from, bot.GetLocation()) : 0,
        late,
    });
    if (bot.GetLastAttackTime === undefined || get()!.attackClock === undefined) return finish("unsupported", false);
    let ordered = false;
    let baseline = 0;
    let orderedAt = 0;
    let asked = false;
    while (true) {
        if (!bot.IsAlive()) return finish("dead", false);
        const stop = stopped(opts);
        if (stop !== undefined) return finish(stop.reason, false);
        if (firedAt === undefined) {
            if (!ordered) {
                if (lost(target)) return finish("no_target", false);
                bot.Action_AttackUnit(target, true);
                baseline = bot.GetLastAttackTime();
                orderedAt = now();
                ordered = true;
                yield;
                continue;
            }
            const last = bot.GetLastAttackTime();
            if (last > baseline) {
                firedAt = last;
                from = bot.GetLocation();
            } else if (lost(target)) {
                return finish("no_target", false);
            } else if (now() - orderedAt >= opts.confirmFor) {
                return finish("missed", false);
            } else {
                yield;
                continue;
            }
        }
        if (lost(target)) return finish("no_target", true);
        const back = returnTime(bot, target);
        const left = cooldownLeft(bot);
        if (left <= back) return finish("ok", true, back - left);
        if (!asked) {
            asked = true;
            const budget = stepBudget(bot, target);
            const point = budget > 0 ? to(budget) : undefined;
            if (point !== undefined) {
                const here = bot.GetLocation();
                const d = dist(here, point);
                if (d > 1) {
                    const len = math.min(d, budget, opts.maxStep ?? math.huge);
                    bot.Action_MoveToLocation(vec(here.x + ((point.x - here.x) / d) * len, here.y + ((point.y - here.y) / d) * len, here.z));
                }
            }
        }
        hold(bot, opts.hold);
        yield;
    }
}
