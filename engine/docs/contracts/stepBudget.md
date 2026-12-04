# Contract: `stepBudget` (fact)

```
name / version / owner:  stepBudget / 1 (slice oha-attack-step) / engine (main loop)
layer:          game fact (no choice, no action)
intent:         An upper bound on how far the bot can walk straight away from a target and still be back in attack reach as
                its cooldown ends, handed to the caller's `to(budget)` in `attackStep`.
applicability:  A bot handle with the adapter's `attackClock` (else cooldownLeft reads 0 and the budget is 0).
inputs:         bot, target.
sources:        cooldownLeft (GetLastAttackTime, GetSecondsPerAttack, the attack point, attackClock); turnTime (GetFacing; one
                turn rate of 0.6 radians per 0.03 s, a 0.2 radian slack, UNVERIFIED in-game: one turn rate for every hero);
                attackReach; GetCurrentMovementSpeed (at least 100, the game's floor; 300 when the handle gives none).
outcomes:       game units: max(0, min(W, (W - past) / 2)) with W = speed * (cooldownLeft - turnTime) and past = distance to the
                target less attackReach (negative inside it). The walk out d and back take (d + max(0, past + d)) / speed.
                It reads the turn now (about 0 just after an attack) and leaves out the turn away and the turn back (about
                0.15 s each), so a caller that walks the whole budget out and back is late by about 0.3 s. It is exact only with
                a per-frame check of cooldownLeft against returnTime, as `attackStep` does.
timing:         pure arithmetic on reads of this frame; no per-frame state.
interruption:   n/a.
skill:          none.
consumers:      attackStep (the `budget` it passes `to` and caps the step at). Named: the harass row's hit and back, the farming
                cycle's camp and wave phases.
status:         offline-verified (engine test_attack_step "budget"). Not in-game-verified.
```
