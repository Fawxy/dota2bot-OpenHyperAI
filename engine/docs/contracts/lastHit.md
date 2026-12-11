# Contract: `lastHit` and `deny` (atomic actions)

```
name / version / owner:  lastHit, deny / 11 (v11, slice oha-creep-stand, 11/12/2026: opts.stand, an optional spot to walk to and stand on (the caller names its tolerance), and `st sd sk` on the message when it was offered; absent, the orders and timing are v10's; v10, slice oha-frame-step, 01/12/2026: the belief counts one shot once on the frame it fires, flight time counts height, and the swing message says how a tower on the creep was counted; v9, slice oha-creep-swing: opts.onPhase reports the verb's phase (`walk`, `wait`, `swing`) on each change, no change to its orders or timing; v8, slice oha-creep-reach: ok also when the creep is gone before this verb's swing and the bot's last-hit count rose above its value at the start (a swing ordered earlier by the host took it), message `hit=other ...`; v7, slice oha-creep-reach: the range test is attackReach (attack range and both hulls, centre to centre), not the bare attack range, so a hero between the two swings without a move order; v6, slice engine-neutrals, 24/11/2026: neutral creeps join the attacker index, so
                a camp's neutrals on the creep count as incoming damage; v5, slice oha-engine-windup, 24/11/2026: the incoming wind-ups the belief counts
                are timed as attack point / attack speed from the first read, measured in game; v4 slice lh-unphased, 20/11/2026: the creep-attacker watch fields `cf cwf ca cc cpt
                cs` on every message; v3 slice pre-hit, 05/11/2026: an attacker with a wind-up seen or a projectile in flight is phased: its repeats
                within the horizon are counted and its rate is not spread; v2 slice lasthit-windup-logs, 04/11/2026: the enemy-hero watch fields `hf hwf ha hc
                hpt` on every message and an enemy-hero query each frame; v1 slice lane-last-hits, 03/11/2026: first
                contract, written as the kill belief, the outcome rule and the message fields changed) / engine (main loop)
layer:          atomic action (one swing on one lane creep, confirmed on the bot's last-hit or deny count)
intent:         Swing once at a lane creep so the hit lands as the killing blow (lastHit: an enemy creep; deny: an allied
                creep below half HP), waiting in attack reach (attackReach: attack range and both hulls) until the bot believes a swing ordered now does that.
applicability:  A bot handle with GetAttackDamage and GetAttackPoint (deny: also GetDenies); otherwise `unsupported`.
                With `target` given the caller has chosen the creep (laneFarm does, from laneTargets through its
                `pick`); without it the verb picks the creep closest to dying within `searchRadius` (needs
                GetNearbyLaneCreeps, else `unsupported`; no in-game caller omits `target`). The adapter's `lastHitFilter`
                (host etiquette) vetoes enemy creeps for lastHit only: `etiquette` when it vetoes the target or every
                candidate, `no_target` when there is none.
inputs:         target (creep handle); opts.maxWait (s, default 1.5, taste: laneFarm passes eta + 1.5); opts.deadline;
                opts.searchRadius (default attack range + 300, taste); opts.hold (tag for the adapter's hold while
                waiting); opts.interruptIf; opts.onPhase (called on each change of phase with the phase and its time: `walk` outside
                attack reach, `wait` in reach before the swing is ordered, `swing` right after the attack is ordered);
                opts.stand ({ at, tolerance }: `at` a function re-read each frame, returning a point or nothing; the engine holds no value for
                `tolerance`). A point within attackReach of the creep is the walk's destination in place of the creep, ordered each frame as the walk to
                the creep is; in `wait` the bot is ordered to it when more than `tolerance` away, with no wind-up of its own under way (attackClock
                needed) and the walk, at the bot's movement speed (one helper with laneTargets' `walk`), ending before the creep could be due (the eta's
                `due` less one frame margin). A point beyond reach, or none, leaves the walk to the creep; nothing is ordered to a point once the swing
                is. The message then carries `st` frames a move to the point was ordered, `sd` its distance on the last frame offered, `sk` frames in
                `wait` it was not walked to)
                Kill belief (game facts, each frame): own hit time = attack point / attack speed + cooldown left (with the
                adapter's attackClock) + projectile flight for a ranged bot (dist - 39, over projectile speed); incoming
                damage = attack projectiles in flight at the creep plus every visible attacker of either team winding up
                on it (lane creeps, neutral creeps, heroes, towers; a wind-up landing within half an attack cycle of the same
                attacker's latest projectile in flight is that projectile and is not counted again; flight time is the distance over the projectile speed, the distance counting height: a projectile in flight by its height above a point 110 over the creep's origin, a tower's shot not yet fired as dropping 150 on its way, as hpForecast's contract sources it) whose hit lands at least one server tick (0.034 s) before ours, after armour
                (GetActualIncomingDamage); a tower's or creep's hit in flight or winding up repeats one attack cycle
                later within the horizon (its phase is known; the repeat assumes it stays on the creep, UNVERIFIED in-game
                as for hpForecast; slice pre-hit, 05/11/2026); past 0.45 s of horizon the
                DPS of the attackers with no such hit (between swings, phase unknown) is extrapolated over the rest;
                the creep's own HP loss over the last 1.5 s of waiting (less its largest
                single-frame drop) is a lower bound on the rate, and the part of it the indexed attackers and regen do
                not explain is extrapolated over the horizon. Own damage = (attack damage - damage variance) after
                armour. Due when the creep survives the seen hits and the believed HP at our landing <= own damage.
                The wind-up is attack point / attack speed seconds, timed from the frame the engine first reads it (within
                one frame of the fire on 97.7-99.0% of our heroes' wind-ups, lane creeps and towers about the same,
                swingwc1-2); on enemy heroes and neutral creeps it is not measured (UNVERIFIED in-game for neutrals: the
                wind-up reading, the fogged location, CanBeSeen skipped for them).
effect check:   ok once the bot's GetLastHits (GetDenies) count rises, checked each frame until 0.5 s past the predicted
                landing; before the swing, the same count rising above its value at the start when the creep is gone is ok too,
                with the message `hit=other w=<s> why=<held> ...` (the swing was not this verb's).
outcomes:       ok | missed | taken_by_other | denied | timeout | no_target | etiquette | dead | interrupted |
                unsupported. missed: the creep was alive at the predicted landing, or our attack fired and the creep
                was gone after the landing without the kill, or nothing resolved 0.5 s past the landing (early or wrong
                belief). taken_by_other: the creep was gone at or before the predicted landing without our attack
                having fired, including during our wind-up (a late belief); alive at the landing takes precedence
                (missed). denied (lastHit only): taken_by_other with an enemy hero attacking it as it died.
                timeout: not due within maxWait or past the deadline (no swing). dead: the bot died. interrupted:
                interruptIf fired. The per-frame `Skill` error rolls the belief early or late; there is no random
                "don't try".
timing:         one belief per frame while waiting (creep queries cached per bot per frame; enemy heroes queried once
                per frame, cached the same way, for the enemy-hero watch; allied heroes and towers once per frame,
                with the attacker index); at most maxWait of waiting plus own hit time + 0.5 s to resolve.
interruption:   interruptIf and deadline while waiting; once the swing is ordered the verb only watches (the attack
                is not cancelled).
skill:          Skill.lastHitError (width) and the per-creep roll: a negative shift shortens the relied horizon (swings
                late), a positive one extends it with the attackers' DPS (swings early); eps scales own damage. At
                skill 1 the belief is exact.
telemetry:      none of its own besides opts.onPhase; the Result message carries the calibration fields for the caller's ev=lh: `w hp pred
                mine t m obs idps end dt fa lhp fg` (wait, HP and believed HP at the order, own damage, hit time,
                frame margin, observed and indexed damage rate, HP at the end, order-to-end time, order-to-fire time or
                -1, HP on the first frame at or past the landing or -1, mean frame gap), and before `end`, only when the swing
                counted enemy hero wind-ups, `ew er ec oc` (how many, due only because of them, their latest commit
                point and ours, seconds); when a tower is attacking the creep, `tn tq tf tu tl td tr tp` (its hits counted,
                its projectiles in flight landing inside the horizon and the earliest, its wind-up left and that
                wind-up's landing, its flight time, the repeats counted, its attack cycle); and, when none of its shots
                was in flight at the swing, `tk tz tg ty th` (when its next shot was first seen in flight, that shot's time
                to land and height above the creep, whether the tower stayed on the creep, and the first frame after it
                on which the creep's HP fell by at least 0.6 of the tower's hit). Every message, swung or not, ends with the enemy-hero watch over the frames the verb
                watched the creep: `hf hwf` (frames an enemy hero's attack target was the creep, and of those the frames
                the wind-up reader read it winding up) and, when hf > 0, `ha hc hpt` (that hero's GetAnimActivity,
                GetAnimCycle, GetAttackPoint, from the last wind-up frame once one was seen): the in-game check of the
                wind-up reading on enemy heroes (not measured there; verified on our own, swingwc1). Then the creep-attacker watch: `cf cwf` (readings of the creep's
                attackers that are not heroes, one per attacker per frame, and of those the ones read winding up) and, when
                cf > 0, `ca cc cpt cs` (the last one's GetAnimActivity, GetAnimCycle, GetAttackPoint, GetSecondsPerAttack):
                the same check on lane creeps, neutral creeps (slice engine-neutrals) and towers (slice lh-unphased). Read by hlog `@lh_swings`.
fixtures:       engine test_lasthit ("in reach beyond the range", "outside the reach", "laneTargets: the walk to reach"; predict melee, hidden allies, fogged target, variance, turn, long horizon, think
                gap, observed rate, killed in our wind-up, (test_prehit: the fire frame's one shot, the tower drop, the in-flight height), wind-up once, projectile in flight, calibration fields,
                phases reported (walk, wait, swing in order; in reach never walks; a cut walk reports only walk; pushed out of reach while waiting reports walk again; deny of a creep above half hp reports wait, swing), enemy hero wind-ups relied on, not relied on, a neutral on the creep (DPS, forecast, deny, fogged), and under a lapse, hero watch (relied on, idle hero aimed at
                the creep, two heroes with one wind-up frame),
                deny 50% rule, etiquette); bot test_states_laning_body.
evidence:       calibration in lane-only games llhscn1 and llhscn2 (03/11/2026, slice lane-last-hits: relied horizon,
                wind-up double count); the 0.45 s look-ahead sits just under a lane creep's 0.467 s attack point (game
                file); the kill belief is otherwise game-fact maths with no tuned numbers. maxWait, searchRadius, the
                0.5 s resolve slack, the 0.25 s cooldown queue and the frame margin bounds are taste.
consumers:      engine laneFarm (every attempt); the bot creep row (humaniser/creep_row.ts: ctx.lastHit, onPhase for
                its hold per phase, and `standOf`'s `stand` under Ours.CreepStand, the leash read's use 2a, docs/proposals/2026-12-11-leash-read.md s7); the bot job_verbs camp last hit (its `lastHit` hook on camp neutrals); named: the
                deny row (master docs/proposals/2026-11-25-no-creep-unpaid.md).
status:         offline-verified (in-game: the slice's check run, docs/team/slices/lane-last-hits.md)
```
