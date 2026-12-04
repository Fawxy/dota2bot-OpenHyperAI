# Contract: `returnTime` (fact)

```
name / version / owner:  returnTime / 1 (slice oha-attack-step) / engine (main loop)
layer:          game fact (no choice, no action)
intent:         Seconds for the bot to be in attack reach of a target and facing it, so `attackStep` and its callers time the
                walk back against one definition.
applicability:  A bot handle and a target with a location; GetCurrentMovementSpeed and GetFacing are optional.
inputs:         bot, target.
sources:        attackReach (range and both hulls); the distance from the bot to the target; GetCurrentMovementSpeed (at least
                100, the game's floor; 300 when the handle gives none); turnTime (GetFacing, one turn rate of 0.6 radians per
                0.03 s and a 0.2 radian slack, UNVERIFIED in-game: one turn rate for every hero).
outcomes:       seconds: max(0, distance - attackReach) / speed + turnTime. 0 when in reach and facing the target.
timing:         pure arithmetic on reads of this frame; no per-frame state.
interruption:   n/a.
skill:          none.
consumers:      attackStep (its wait and `late`). Named: the harass row's hit and back, the farming cycle's camp and wave phases.
status:         offline-verified (engine test_attack_step). Not in-game-verified.
```
