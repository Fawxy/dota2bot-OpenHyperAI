/** @noSelfInFile */
import { Result, TaskCreep, TaskUnit, Vec } from "./types";
import { StopOpts } from "./verbs_util";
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
/**
 * One cycle of attack, then walk until the next attack can start. Orders one attack on `target` and waits for it to fire (never
 * moves before). After it fired, once the cooldown left exceeds the time to be back in reach facing the target (`returnTime`),
 * `to(budget)` is asked once for a point (`budget`: `stepBudget`) and one move order goes toward it, capped at
 * min(budget, `maxStep`) from the bot; then the verb waits until the cooldown left is no longer than the way back and returns, so
 * the caller's next attack order fires as the cooldown ends. `to` answering nothing stands the bot still. A target gone after the
 * attack fired ends `no_target` with success; before it, with failure.
 */
export declare function attackStep(bot: TaskUnit, target: TaskCreep, to: (this: void, budget: number) => Vec | undefined, opts: AttackStepOpts): Generator<void, AttackStepResult, unknown>;
