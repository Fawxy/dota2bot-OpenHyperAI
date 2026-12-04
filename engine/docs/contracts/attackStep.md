# Contract: `attackStep` (atomic action)

```
name / version / owner:  attackStep / 1 (slice oha-attack-step: first contract) / engine (main loop)
layer:          atomic action
intent:         One cycle of "attack, then walk until the next attack can start": order one attack on `target`, wait for it to
                fire, walk toward the point `to` answers while the cooldown left exceeds the way back, and return so that the
                caller's next attack order fires as the cooldown ends. The verb chooses neither the target nor the point.
applicability:  A bot handle with GetLastAttackTime and an adapter with `attackClock` (else `unsupported`). `target` has a
                location (a TaskCreep handle).
inputs:         target; to(budget) (asked once, after the attack fired and only when a step is possible; answers a point or
                nothing, nothing standing the bot still); opts.confirmFor (s from the order to see the attack fire before
                missed), opts.maxStep (cap on the step, game units), opts.hold (adapter hold tag every frame after the fire),
                deadline, interruptIf.
effect check:   the bot's last attack time rises past its reading at the order (never compared with another clock). The step is
                checked by the clock: the verb returns when `cooldownLeft` is no greater than `returnTime`.
budget:         W = speed * (cooldownLeft - turnTime), past = distance to the target less attackReach (negative inside it);
                budget = max(0, min(W, (W - past) / 2)). Walking straight away from the target, the walk out d and back take
                (d + max(0, past + d)) / speed, which fits the cooldown left minus the turn read now when d <= budget. The turn
                away and the turn back (about 0.15 s each) are not in it: the budget is exact only with the verb's per-frame
                check of cooldownLeft against returnTime.
                speed is the bot's current speed (at least 100, 300 when the handle gives none). `stepBudget` and `returnTime` are exported facts.
step:           one move order, toward the point `to` answered, at min(distance to the point, budget, maxStep) from the bot. Never
                before the attack fired. Not given when the cooldown left is no longer than `returnTime` (the walk back into reach
                plus `turnTime`) at the fire, or the budget is 0, or `to` answers nothing.
return:         the first frame at or after the fire with cooldownLeft <= returnTime. The bot may still be walking; the caller's
                next attack order turns it round. Arrival is then late by `late` = returnTime - cooldownLeft at return, over at
                most two frames after a step (the two close by 2 s per s), more when no step was possible.
outcomes:       ok | no_target (the target is dead, released or out of sight: success when it was after the attack fired, so the
                caller goes on to its next target, failure before it) | missed (no fire within confirmFor of the order) | dead |
                interrupted | timeout | unsupported (no orders given).
result:         fired (bool), firedAt (the last attack time at the fire, the attack clock's time), stepped (distance from where it
                fired to where the bot is at return), late (as above; 0 except after ok).
timing:         one Action_AttackUnit per cycle, never repeated while the attack is under way; at most one Action_MoveToLocation.
skill:          none.
consumers:      bot `clearCamp`'s `step` path (drill n3k). Named: the harass row's hit and back, the farming cycle's camp and wave
                phases.
status:         offline-verified (engine test_attack_step). Not in-game-verified. UNVERIFIED in-game: one turn rate for every hero
                (turnTime's constants).
```
