# Engine API (lua-tasks v0.2): design

Date: 23/10/2026. Status: work packages 1-4 built and tested offline (fengari + LuaJIT); runner and `attackAndConfirm` verified in-game; cast/item/rune and SimpleHost checks outstanding. Supersedes nothing; extends lua-tasks (now `engine/` in the bot repo) without breaking the
OHA integration (`task`, `Step`, `Tick`, `Cancel`, `Urgent`, `Label`, `Verbs.*` keep their signatures).

## Direction (aligned 28/10/2026 to the master `docs/team/PLAN.md`)
This document describes what is built. The project goal changed after it was written: the end state is a bot script on this SDK
with no OHA code left, and the SDK holds only the kernel, engine facts (each citing a source) and atomic actions (master
`CLAUDE.md` hard rule 3). Nothing below is removed by this note; the sections stay accurate until their replacement lands.
Slice 0b (29/10/2026) moved this package into the bot repo as `engine/`, moved the job verbs (with `campNeutral`, `aggroLead`,
`runeArriveBy`, `runeLeaveAt`, their OHA defaults and wording) to bot code and deleted `Phase`. Slice 5a moved the `nextLastHit` biases to bot
code (`laneTargets` returns the facts; `laneFarm` takes `pick`). The debt row `phase-removal` (02/11/2026) removed `States.SetPrior` (no consumer after `Phase` was deleted). Scheduled to be added: one travel ETA and rune timing (BACKLOG 1.2), kill timing and
incoming damage (2.2), per-patch camp and rune data. Jitter stays in `Skill`. Public verbs and facts will get contracts under
`docs/contracts/`. Where this document names OHA files or values (the friction table, the Adapter table, the job verbs), read them
as the current host's source, not as SDK vocabulary.

## Why
The live-LLM readout is dead (HTTP bridge NO-GO, `BRIDGE_SPIKE.md`). The goal is an ergonomic way to write bot
behaviour: one readable body per behaviour, resumed each frame, built from verbs that check their own effects.
The O2 stack spike (OHA `stack_task.ts`) is the reference consumer. Its friction points drive this design:

| Friction in `stack_task.ts` | v0.2 answer |
|---|---|
| `Tasks.Verbs()!`, `bot as unknown as Lib.TaskUnit` on every verb call | `ctx` passed to the body, with verbs bound to the bot |
| `Tasks.Label(bot, ..)`, `Tasks.Urgent(bot, ..)` | `ctx.label(..)`, `ctx.urgent(..)` |
| `if (!r.success) return r` after every verb | `yield* ctx.must(verb)`: a failed verb ends the task with its result |
| `interruptIf: () => DotaTime() >= until` | `deadline` option on every verb (`timeout` when passed) |
| hand-rolled retry `do { .. } while (..)` | `retry`, `watch`, `withTimeout`, `race` combinators |
| only OHA can host tasks | `SimpleHost`: an `Adapter` plus mode-file glue for any bot script |

## Conventions (all verbs)
- A verb is `function*(bot, ..., opts?) : TaskBody`. It yields once per frame and returns a `Result`.
- It **checks its own effect** (moved, attack landed, cooldown started) and fails with a specific `Reason`
  rather than assuming an order worked.
- Common opts: `deadline?: number` (absolute game time, `now()` clock; fails `timeout` once reached) and
  `interruptIf?: () => boolean` (fails `interrupted`). Verb-specific timeouts stay relative seconds.
- A verb that relies on unverified Dota API behaviour says so in its doc comment (`UNVERIFIED in-game: ...`).
- Optional `TaskUnit`/handle methods are feature-detected; a missing one fails `unsupported`, never errors.

## Task context
```ts
Tasks.task(bot, { name: "stack", host: BotMode.Farm }, (ctx) => body(ctx));

function* body(ctx: Ctx): TaskBody {
    ctx.urgent(true);
    ctx.label("travel");
    yield* ctx.must(ctx.walkTo(stand, { deadline: aggroAt + late }));
    ctx.label("wait");
    yield* ctx.waitUntil(aggroAt, { hold: "lane:job_wait" });
    ...
    return ctx.ok();
}
```
`ctx` holds `bot`, `now()`, `elapsed()`, `label`, `urgent`, `ok()`, `fail(reason, message?)` (a value),
`abort(reason, message?)` (throws: ends the task from any depth), `must(gen)` and every verb bound to the bot.
Bodies that ignore the argument keep working.

`must`/`abort` throw a marked table; the runner's resume `pcall` recognises it and finishes the task with the
carried result instead of `error`. Generators that are not run by the runner (e.g. inside `race`) propagate it.

**Hazard: loops that never yield.** A verb that fails or finishes on its first resume returns without yielding
(e.g. a walk whose `deadline` has passed). A body that loops over such verbs without checking their results
spins forever inside one frame; nothing can preempt it (Dota's VM gives the runner no instruction hook). Loop
only on results: `must` the step that can fail, or `yield` when retrying by hand. `retry` yields between
attempts for the same reason.

## Combinators
- `watch(gen, check)`: steps `gen`; before each step `check()` may return a message to end with `interrupted`.
- `withTimeout(gen, secs)`: `timeout` after `secs`.
- `retry(times, factory, shouldRetry?)`: re-runs `factory()` while it fails and `shouldRetry(result)` allows.
- `race(...gens)`: steps all each frame, returns the first finished result. Only one branch should issue
  actions; the others should be watchers (`waitUntil`, conditions), or the last order of the frame wins.

## Skill and profile (PLAN 2.6, request S3)
Execution quality scales with the bot's skill. The host supplies it through optional adapter fields, read on
every use (never cached by the SDK), so a mid-game difficulty change applies at once:

| Adapter field | OHA source | Default |
|---|---|---|
| `skill(bot): number` in [0, 1] | `Difficulty.GetSkill(bot)` | 1 |
| `profile(bot): { react, jitter, aimError?, lapse? }` | `Profile.Get(bot)`: `reactBase`, `jitter`, `aimError`, `lapseChance` | `{ react: 0, jitter: 0 }` |
| `lastHitError(bot): number` | `LastHitSkill.ErrorWidth(bot)` (pressure x1.5 included) | `lerp(0.15, 0, skill)` |
| `random(): number` in [0, 1) | `RandomFloat(0, 1)` | `math.random()` |
| `attackClock(): number` | `GameTime()` (the clock of `GetLastAttackTime`) | none: attack cooldown not counted |

`ctx.skill()`, `ctx.react()` (one sampled reaction delay, `react * (1 +- jitter/2)`) and `ctx.jitter(secs)`
expose these to bodies. They are functions rather than the plain `ctx.skill` field PLAN 2.6 sketched, so every
read goes through the adapter. Bodies and verbs never read OHA directly.

## lastHit v2 and deny (request S4)
`lastHit(bot, opts)` last-hits an enemy lane creep, `deny(bot, opts)` an allied one. Options: `target`,
`searchRadius` (default attack range + 300), `maxWait` (s to wait for the creep to become due, default 1.5),
`deadline`, `interruptIf`, `hold` (tag passed to the adapter's `hold` while standing in reach), `onPhase(phase, t)`: called once on each change
of the verb's phase from the closed set `walk` (outside attack reach, moving in), `wait` (in reach, no swing ordered yet) and `swing` (the attack
is ordered, not yet confirmed), with the time of the change; `swing` is reported right after the order, on the same frame. A phase the verb never
reaches is never reported, and a bot pushed back out of reach reports `walk` again.

**Attack reach (`Verbs.attackReach(attacker, target, range?)`, a fact).** The centre-to-centre distance within which the
attacker begins an attack on the target without moving: its `GetAttackRange()` (or the `range` the caller already read) plus
both hull radii (`GetBoundingRadius`, 0 for a handle without one). One home for the quantity: `lastHit`/`deny` test the
distance against it before they order a swing (a hero farther away is ordered to walk to the creep), `laneTargets`' `walk`
is the walk to it, and callers (the bot's creep row and read) call it rather than keep a range of their own. Source (slice
oha-creep-reach, commit A): of 21,212 hero attacks on lane creeps in banked games begun within 0.12 s of the creep's death,
they began up to range + 40 from a melee creep (hull 16) and range + 32 from a ranged creep (hull 8), the heroes' hull being
24; 28 began farther. UNVERIFIED: that the hero did not move in those attacks (the logs give its place at the creep's death),
heroes of another hull, siege creeps (none beyond range + 40).

**Choosing.** Without `target`: the creep within `searchRadius` (for `lastHit`, allowed by `lastHitFilter`)
closest to dying to the bot's hit; above skill 0.6, a ranged/siege creep (by unit name) that is killable now
wins over a melee one.

**Lane targets (`Verbs.laneTargets(bot, opts)`, a query, not a verb).** The lane creeps a laner could go for
next, enemy creeps first, then allied ones: `{ creep, kind: "lasthit"|"deny", eta, due, walk, dies, ranged }[]`. Considers enemy creeps (filtered by
`lastHitFilter`) and allied ones (`deny: false` / `lastHit: false` turn a side off) within `radius` (max(800, range
+ 400)) that become killable at most `within` (1 s) after the bot could be in range: `due` = (believed HP at our hit -
own damage) / incoming DPS (0 when killable now), `walk` = into attack reach at the current speed, eta = max(due, walk), `dies` =
when the others kill it at their current DPS (`math.huge` with no one on it); exact (no skill error; the verbs add it when they swing);
`ranged` = a ranged or siege creep (by unit name). Facts only: which one to take is the caller's choice (slice 5a
moved the old `nextLastHit` priority biases to bot code). Contract: `docs/contracts/laneTargets.md`.
Per-frame creep queries are cached per bot.

**HP forecast (`Verbs.hpForecast(bot, creep, horizon)` and `Verbs.forecastHp(f, t)`, facts, not verbs).** A creep's HP
over the next `horizon` seconds from the hits the attacker index sees: `{ hp, regen, horizon, hits, unphased, unphasedTower }`.
`hits` (sorted by `t`, seconds from now; `damage` after armour; `by` tower | creep | hero | self; `attacker` the unit; `commit`
seconds until that attack can no longer be cancelled: 0 in flight, the wind-up left, a repeat's landing less its flight) holds every attack projectile
in flight (the bot's own included; arrival = distance / projectile speed, the distance counting the projectile's height above a point 110 over the creep's origin; a tower's shot not yet fired is taken to drop 150 on its way, measured on the tower-wave rig 01/12/2026: its shots landed a median 0.08 s after the ground-distance time; UNVERIFIED in-game for heroes' and lane creeps' projectiles, the 110 was fitted on tower shots only), every wind-up seen (as `incomingDamage`; but a wind-up landing within half an attack cycle of the same attacker's latest projectile in flight is that projectile, counted once), and for a
tower or lane creep its latest known hit repeated every `GetSecondsPerAttack` while it stays on the creep (heroes are not
repeated: their next attacks are choices). Repeats assume today's distance, so today's flight time. Attackers on the creep with
no hit in flight or wind-up have an unknown phase: their DPS (`unphased`) is spread evenly from 0.45 s on, as `lastHit`'s
belief does, and `unphasedTower` says a tower is among them (its hits are the largest, so the forecast's step times are not
known), and `unphasedHits` lists them one by one (`damage`, `period`, `first` and `last`: the earliest and latest their next hit can land, a wind-up (`attackPoint / attackSpeed`) or one cycle from now,
plus flight).
`forecastHp(f, t, schedule)` = hp + regen t - the hits landed by t - the unknown-phase hits, placed `spread` (default:
unphased max(0, t - 0.45)), `early` (each at `first` and every cycle after) or `late` (at `last` and every cycle after); below 0 once the creep
is dead. The real HP lies between `early` and `late`.
For a caller that plans beyond one swing (the bot's pre-hit under its tower). The horizon is cut to 10 s. Contract: `docs/contracts/hpForecast.md`.

**`laneFarm(bot, spot, opts)` / `ctx.laneFarm`** (posture verb, src/lane.ts): holds `spot()` (holdAt with
`opts.hold`), and while `lastHits()` allows, breaks off for the creep `opts.pick(targets)` chooses from
`laneTargets` (no `pick`: it only holds), swings through
`lastHit`/`deny` (maxWait eta + 1.5 s, dropped beyond `leash` 900 from the spot), then walks back. Labels
`walk`/`hold`/`lasthit`/`deny`/`prehit` (ctx binds the task label); `onAttempt(target, result, contested)` after every
attempt (contested: an enemy hero within `contestRadius` 1000). Scans for the next creep every `scanEvery` (0.1 s), never beyond the leash. Never ends ok by itself. `pick` is asked on every scan, also when laneTargets offers nothing, so it may answer a target of its own: one of kind `prehit` (laneTargets never offers it) is carried out as one `attackAndConfirm` on the creep (findFor 0, confirmFor walk + own hit time + 0.5 s, `aggroConfirms: false`), its attack order cancelled afterwards (a move to the bot's own location: an attack order outlives the one attack, prhchk5), and a `prehit` on the creep an attempt waits for replaces that attempt. With `retarget` (default false) it keeps scanning while an attempt waits for its creep, before the swing: every scan `pick(offered, current)` is asked whether to stay on the creep (while it is still offered, `current` is its fresh facts) or go for another; when it returns another creep, or the creep is no longer offered and `pick(offered)` chooses another, the attempt ends `interrupted` (message ending `sw=1`) and the verb goes straight for the new creep. Whether a switch is worth the attack cooldown is the caller's rule (the bot's `lane_pick.Choose`: only for a creep killable now while the current one is at least an attack cycle away, or a last hit over a deny). `radius` (default laneTargets' own) is passed to laneTargets on every scan. With `dropLost` as well (default false; a function is asked with the waited-on creep's target each time, so a caller may release some attempts and keep others), an attempt whose creep is no longer offered ends `interrupted` (message ending `sw=0`) even when `pick` chooses nothing, and so does one whose creep is still offered when `pick(offered, current)` answers undefined (the caller released it); the verb goes back to holding.

**When to swing.** The verb walks into attack reach (`attackReach`: range and both hulls; the message says `why=range d=<distance left to the reach>`), then each frame computes the own hit time
`t = attackPoint / attackSpeed (+ cooldown left, with attackClock) (+ max(0, dist - 39) / projectileSpeed for
ranged bots)` and fires once `HP + regen * t - incoming(t) <= ownDamage` while `HP + regen * t - incoming(t) >
0` (no swing at a creep someone else kills first). `incoming(t)` counts, after armour
(`GetActualIncomingDamage`): attack projectiles in flight (`GetIncomingTrackingProjectiles`) that arrive within
t, and every visible creep (lane or neutral; neutrals since slice engine-neutrals, 24/11/2026), hero or tower of either team whose attack on the creep is in its wind-up and lands
within t (the wind-up left, `attackPoint / attackSpeed` timed from the first frame the engine read the wind-up, below;
plus projectile travel for ranged attackers; OHA's `GetCreepAttackActivityWillRealDamage`). Only hits landing at least one server tick (0.034 s) before ours count: a
hit in the same tick may be applied after ours. The tick is not the host's think gap (in game the body is stepped
about every 0.167 s): tying the margin to the think gap made the verb ignore every hit in the last 0.2 s before
its own and swing late (lane-only calibration llhscn1, 03/11/2026, 35% of swings late against 8% early). Hits the
attacker index misses still count through the creep's own HP: while it waits the verb reads the creep's HP over the
last 1.5 s as a lower bound on the damage rate (the loss less one hit, the largest single-frame drop), and the part
of that rate the indexed attackers' DPS and the creep's regen do not explain is extrapolated over the horizon. Where
the index sees every attacker the belief is unchanged. Beyond 0.45 s (a creep's attack point) hits that land before
ours have not begun their wind-up, so the DPS of the indexed attackers that are between swings is extrapolated over
the part of the horizon past 0.45 s; an attacker already winding up, or with an attack projectile in flight, is
credited with that hit and, for a tower or creep, its repeats one attack cycle apart within the horizon (assuming it stays
on the creep: UNVERIFIED in-game, as `hpForecast`'s repeats), not with its rate (counting its rate as well read 0.6-1 s horizons 12-30 HP too heavy and half of those swings missed early, llhscn2
03/11/2026; a tower's projectile in flight plus its rate read a ranged core 30-45 HP heavy under its own tower, slice
pre-hit 05/11/2026). With the adapter's `attackClock` the verb does not order a
swing while the attack cooldown has more than the frame margin left (0.034 s, or 1.2x the observed frame time up to
0.3 s: unseen future hits would land inside the longer horizon). `deny` also requires the creep below 50% max HP.
The own hit time includes the turn to face the creep (`turnTime`); tower "tap first" tricks are the body's.

**Outcome after the swing.** `GetLastAttackTime` rises when the attack fires (a ranged hero's projectile
leaving), so the verb judges by the predicted landing time `swingAt + tHit`: last-hit/deny count up -> ok; creep
gone before landing, or gone after it without our attack having fired (a creep killed during our wind-up cancels
the attack) -> `taken_by_other` (`denied` when an enemy hero was on it); gone after landing with our attack fired,
or alive `CONFIRM_SLACK` (0.5 s) past it -> `missed`. Incoming damage reads attackers through one per-frame index by attack
target (attack activities 1503 and 1504); `CanBeSeen` filters enemies only.

**Skill error.** Per bot and creep the verb rolls, once (kept in a weak table until the creep is gone, so
re-calling the verb does not re-roll towards perfect): `eps` in [-1, 1] scaling the believed own damage by
`1 + eps * w`, and a timing shift `(2u - 1) * 2w` seconds, where `w = lastHitError(bot)` (0 at skill 1,
0.24 s at skill 0.2). A lapse (`profile.lapse`, else `lerp(0.15, 0, skill)`) adds 0.15-0.4 s of lateness.
A negative shift shortens the prediction horizon: a late swing, lost to others (`taken_by_other`/`denied`). A
positive shift extends it with the attackers' DPS (hits not yet started): an early swing that lands while the
creep is still too healthy (`missed`). There is no random "don't try": a low-skill bot always swings, badly.

**Results.** `ok` once the bot's last-hit (deny) count rises. `missed`: the creep was still alive at the predicted
landing, or its attack fired (`GetLastAttackTime` rose) and the creep was gone after the landing without the kill, or
nothing resolved within `t + 0.5` s.
`taken_by_other`: the creep died before our hit, including during our wind-up (for `deny`: to an enemy last hit). `denied` (lastHit only): an enemy hero was attacking it as it died.
`timeout`, `no_target`, `etiquette` (every candidate vetoed by `lastHitFilter`), `dead`, `interrupted`,
`unsupported` (no `GetAttackDamage`/`GetAttackPoint`; `deny` also needs `GetDenies`).

**Message** (in-game attribution; slice 5). After a swing: `w=<s waited> hp= pred= mine= t= m= obs= idps= end= dt= fa= lhp= fg=` (what the swing
was based on and how it ended; since slice lane-last-hits the calibration fields: `obs` the lower bound on the creep's observed damage
rate (HP/s) the verb read from its HP while waiting, `idps` the DPS of the attackers the index saw on the creep at the swing (`obs`
well above `idps` means attackers the index misses; `obs` near `idps` with the creep still dying before our hit means their wind-up
timing is misread); `fa` seconds from the order until `GetLastAttackTime` rose, -1 never seen; `lhp` the creep's HP on the first
frame at or past the predicted landing `t`, 0 gone, -1 not reached; `fg` the mean gap in seconds between the frames the verb saw
while it waited, which is how often the host steps the body). When enemy heroes are winding up attacks on the creep that land
inside the relied horizon (hits the belief counts as certain, so a cancelled one would break it), the swing part also carries
`ew=<how many> er=<1: due only because of them> ec=<s to the latest of their attack points> oc=<s from the order to our attack
point>`, placed before `end=` (`oc > ec`: we commit after them and could still see a cancel). The set is the belief's own: enemy
heroes in the attacker index, wind-ups inside the horizon the belief used (a negative skill shift shortens it). When a tower is attacking the creep the swing part also carries how the belief counted it inside that horizon: `tn=<its hits counted> tq=<its projectiles in flight landing inside> tf=<s to the earliest of them, -1 none> tu=<its wind-up left, -1 not winding up> tl=<that wind-up's landing, -1 also when it is the shot already in flight> td=<its flight time by distance and projectile speed, 0 read as no projectile> tr=<repeats counted> tp=<its attack cycle>`; and, when no shot of the tower was in flight at the swing, how its next shot came, placed before `end=`: `tk=<s from the order to the first frame a projectile of its was in flight at the creep, -1 never seen>` (beside `tu`), `tz=<that projectile's time to land on that frame, -1>` (beside `td`), `tg=<1 the tower's attack target was the creep on the last frame watched before that shot, 0 it was not>`, `ty=<that projectile's height above the creep on that frame, -1>`, `th=<s from the order to the first frame, after that shot was seen, on which the creep's HP fell by at least 0.6 of the tower's hit, -1 never: when the shot landed, unless another hit that large came first>`. The belief and `hpForecast` count one shot once: a wind-up whose landing is within half an attack cycle of the same attacker's latest projectile in flight is that projectile (on the frame an attacker fires, both read at once). `ec` reads the
wind-up left as `windupLanding` does and `oc` as `GetAttackPoint() / GetAttackSpeed()` seconds: both the same measured reading
(slice oha-engine-windup). Every message, swung or not, ends with the enemy-hero watch over each frame the verb watched the creep: `hf=<frames an enemy hero's attack target was the creep> hwf=<of those, frames windupLeft read it winding up>` and, when `hf > 0`, `ha=<GetAnimActivity> hc=<GetAnimCycle> hpt=<GetAttackPoint>` of the last such hero (of the last wind-up frame once one was seen). It checks the wind-up reading on enemy heroes in game (verified on our own, below): `hf > 0` with `hwf = 0` across many attempts says the reader never sees a hero's wind-up; `hwf > 0` on `denied`/`taken_by_other` attempts with no swing are the enemy wind-ups a creep was lost to (no `ew`, which only a fired swing carries). After it comes the creep-attacker watch (slice lh-unphased, 20/11/2026): `cf=<readings of the creep's attackers that are not heroes, one per attacker per frame> cwf=<of those, read winding up>` and, when `cf > 0`, `ca=<GetAnimActivity> cc=<GetAnimCycle> cpt=<GetAttackPoint> cs=<GetSecondsPerAttack>` of the last reading. A working reader reads about a lane creep's attack-point share of its cycle (0.47) as wind-up; a share near 0 says the reader misses creep wind-ups in game. Ok before any swing (slice oha-creep-reach): the creep was gone and the bot's last-hit (deny) count had risen above its value at the verb's start, so a swing the host ordered earlier took it; the message is `hit=other w=<s> why=<held>` and the rest as an ended-before-swing one, and no `end=`. Ended before any swing: `w=<s> why=<held>`, what held the swing back on the last frame:
`range d=<units still to walk>`, `cd c=<s of attack cooldown left>`, `hp50` (a deny above half HP), `wait hp= pred= mine=`
(the kill belief not due yet), `start` (ended on the first frame). Every message, swung or not (`dead` after a swing included),
also carries the kill window over the frames before the swing, placed before `hf=` (bug-hunt mark 27, 06/11/2026; attribution only, no
decision reads it): `wo=<s from the attempt's start to the first frame the window was open, -1 never>` (open: a swing ordered on
that frame would be due, `survives` and `hpAtHit <= mine`, judged from wherever the bot stands with its skill error once rolled and
exact before, since rolling early would draw a random number), `wb=<what held the swing on that first open frame>` (`swing` it swung
then; `paused` the frame came after a gap of more than 0.5 s between the frames the verb was stepped at, i.e. the host stopped
stepping the body, such as a mode change, and the window may have opened during the gap; `range` walking in; `cd` the attack
cooldown; `hp50` a deny above half HP; `none` never open), `wn=<open frames>` and `wg=<longest gap in s between the frames the verb
was stepped at, swing and confirmation included>`. A lost creep with `wo >= 0` had a winning window the verb did not take; with
`wo = -1` and a large `wg` the window may have passed during a pause.

Offline (sim, 30 fps, a creep contested by three allied melee creeps, 120 trials): skill 1 lands 100%, 0.6 65%,
0.2 50% with both early and late misses. In game the prediction sees less than the sim, so skill 1 should land
below 100% of contested creeps (the 75-85% target of knowledge.md §1.2).

**The wind-up (verified in game, slice oha-engine-windup).** `GetAttackPoint()` is the base wind-up in seconds: the wind-up
is `GetAttackPoint() / GetAttackSpeed()`, from the first wind-up frame (anim cycle 0 there) to the fire (`GetLastAttackTime`
rising) within two frames on 99.7-100% of 1,774 own-hero swings (probes swingprobe2-4, bot branch oha-deny-free da8b1435;
the earlier reading, attack point as a fraction of `GetSecondsPerAttack`, fired 0.25 s late for melee heroes and 0.14 s for
ranged, swingprobe1). `GetAnimCycle()` runs linearly at attack speed over the unit's own attack animation length, 0.9-1.32 s
at attack speed 1 across 9 heroes (swingwc1, seed 30, 10:00, timescale 8, every frame of 307 fired hero wind-ups), which the
API does not give: so the engine times a wind-up from the first frame it reads it (left = attackPoint / attackSpeed - time
since that read - the cycle then / attackSpeed; per attacker, a new wind-up on a lower cycle or after a 0.25 s gap between
reads). Against the fire on every frame of those wind-ups: within one frame (1/30 s) on 97.7% (melee) and 98.2% (ranged),
within two on 99.1% and 98.4%; first read up to three frames late, within one frame on 93-95%, within two on 97.6-99%.
A second game (swingwc2, seed 25, our heroes, towers and up to three lane creeps at a time): heroes within one frame on
98.2% (melee) and 99.0% (ranged) of wind-up frames; lane creeps 97.5% (melee) and 100% (ranged); towers 97.8% (98.1% within
two). Lane creeps (base attack time 1) read about the same by the old reading; heroes and towers did not (6.8-18% and 46%
within one frame).

UNVERIFIED in-game: projectile `location`/`caster`
fields, and `GetNearbyTowers` returning towers whose `GetAttackTarget` is the creep. Read in game (llhscn1,
03/11/2026, 8x): the body is stepped every 0.167 s (`fg`); for melee heroes `GetLastAttackTime` rises at the
predicted landing (`fa - t` median 0.07 s, the frame quantum); for ranged heroes it also sits at the predicted
landing rather than a projectile flight earlier, so it may rise at landing, not at fire (UNVERIFIED at finer
resolution; without the method a creep alive at the predicted landing and gone later is still `missed`, only a
creep gone at the landing with no attack seen to fire needs it to tell a miss from a kill during our wind-up).

## attackStep (slice oha-attack-step)
`attackStep(bot, target, to, opts)` is one cycle of attack, then walk until the next attack can start: it orders one attack
on `target`, waits for the bot's last attack time to rise past its reading at the order (never a move order before that),
and, if the cooldown left exceeds the way back (`returnTime`: the walk into `attackReach` at the current speed plus
`turnTime`), asks `to(budget)` once for a point (nothing stands still), gives one move order toward it capped at
min(`budget`, `opts.maxStep`) from the bot, and returns once `cooldownLeft` is no longer than `returnTime`, so the caller's
next attack order fires as the cooldown ends. The caller chooses the target and the point. `stepBudget(bot, target)` is the
`budget` (a fact, `returnTime(bot, target)` the other): an upper bound on a walk straight away from the target that still gets
back in reach as the cooldown ends, max(0, min(W, (W - past) / 2)) with W = speed * (`cooldownLeft` - `turnTime`) and `past` the
distance to the target less `attackReach`. It ignores the turn away and the turn back (about 0.15 s each), so a caller that walks
the whole budget out and back is late by about 0.3 s; it is exact only with a per-frame check of `cooldownLeft` against
`returnTime`, as `attackStep` does. Contracts: `docs/contracts/returnTime.md`, `docs/contracts/stepBudget.md`. Options: `confirmFor` (required, s to see the attack fire before `missed`), `maxStep`, `hold`, `deadline`,
`interruptIf`. Needs `attackClock` in the adapter and `GetLastAttackTime` on the bot, else `unsupported` with no order given.
Ends `ok` | `no_target` (the target dead, released or unseen: success once the attack had fired, else failure) | `missed` |
`dead` | `interrupted` | `timeout` | `unsupported`; the result adds `fired`, `firedAt` (the last attack time at the fire),
`stepped` (distance from where it fired to where the bot is at return) and `late` (after `ok`: seconds by which `returnTime`
exceeds `cooldownLeft` at return, 0 on time). A verb that fails on its first resume returns without yielding (Hazard above).
Contract: `docs/contracts/attackStep.md`. UNVERIFIED in-game: one turn rate for every hero (`turnTime`'s constants), that the bot's last attack time rises at the fire for ranged
heroes (see the swing outcome above) and that a move order after the fire does not cancel the attack's backswing.

## Job verbs
Moved to bot code in slice 0b: `typescript/bots/FunLib/humaniser/job_verbs.ts` (reference in the bot's
`docs/HUMANISER_DEV.md`, "Job verbs"). They are built from the verbs, `ownHitTime` and `Skill` below.

## Work packages
1. Core: `ctx`, `must`/`abort`, `deadline`, combinators (`Flow`). Done.
2. Cast/item verbs: `cast`, `useItem`, `pickUpRune` with effect confirmation. Done (`verbs_cast.ts`).
3. `SimpleHost`: adapter and mode-file glue for non-OHA bots, `body(fn)` for Lua-authored bodies, and
   `examples/generic/`. Done.
4. O2 stack body ported to v0.2 (later `Verbs.stack`, WP6). Moved to bot code in slice 0b.
5. Skill/profile on the adapter and `ctx` (S3), `lastHit` v2 and `deny` (S4). Done offline
   (`test_lasthit.lua`); in-game check pending (slice 4).
6. Job verbs and `Skill.timingError`. The job verbs moved to bot code in slice 0b; `Skill.timingError` stays.

## Public surface (bundle `tasks.lua`)
| Export | What |
|---|---|
| `Tasks.task/Step/Tick/Cancel/Urgent/Label/Current/Last/Describe` | runner (unchanged signatures; bodies now receive `ctx`) |
| `Verbs.walkTo/walkPath/wait/waitUntil/retreatTo/lastHit/deny/attackAndConfirm` | movement and combat verbs, all with `deadline` (`attackAndConfirm` confirms on the bot's last attack time rising, the target attacking the bot unless `aggroConfirms: false`, or `confirmed()`) |
| `Verbs.attackStep` and `Verbs.returnTime/stepBudget` | one cycle of attack, then walk until the next attack can start (confirms on the bot's last attack time rising; `ctx.attackStep`), and its facts: the seconds to be back in attack reach facing the target, and the farthest step that still gets back as the cooldown ends |
| `Verbs.hpForecast/forecastHp` | a creep's HP over the next seconds from the hits the attacker index sees (facts) |
| `Verbs.resetLastHitState()` | clears the last-hit module's cross-frame state (the wind-up records, the per-bot skill rolls, the nearby index): for tests or a new game; play needs no call |
| `Verbs.incomingDamage/incomingDps/ownHitTime` | the last-hit prediction, for bodies that pick creeps themselves. `incomingDps` returns `{ dps, between }` since slice lane-last-hits (03/11/2026; it returned the number now in `dps`): `between` is the rate of the attackers whose phase is unknown (no wind-up now and no attack projectile in flight; before slice pre-hit, 05/11/2026, only a wind-up counted as known), the part extrapolated past 0.45 s. Since the same slice `incomingDamage` also counts a phased tower's or lane creep's repeats one attack cycle apart within the horizon (cut to 10 s), assuming it stays on the creep (UNVERIFIED in-game) |
| `Skill.of/profile/react/jitter/lastHitError/random` | skill and human-timing helpers read through the adapter |
| `Verbs.cast/useItem/pickUpRune` | ability, item and rune verbs |
| `Skill.timingError/timingSigma/gauss` | skill-scaled timing error for timed actions |
| `Flow.watch/withTimeout/retry/race/until` | combinators |
| `must`, `abort` | failure propagation |
| `SimpleHost.install/desire/think/onEnd/wrapMode/body/SetEnabled/ClaimOf` | standalone host |
| `init`, `Supported` | adapter injection, coroutine probe |
| `Verbs.holdAt` / `ctx.holdAt` | posture verb: keep near a moving point (tolerance, repath cadence + jitter, scatter, `hold` tag); never ends ok; scattered spots are built by the adapter's optional `vector(x, y, z)`. `step: [min, max]` makes each new spot an idle step of that length from the bot (kept within `scatter` of the point); `follow` (default tolerance/2) is how far the point must move to force a new spot before `repath` |
| `States.define/configure/SetOwned/Tick/Step/Current/Forget` | behaviour states (below) |

## Behaviour states (`States`, team slice 1)
A bot has at most one state; each is `{ name, kind: "posture"|"job", host, floor?, tier?, preemptAfter?,
stallAfter?, score(bot), body, guard?, onEnd? }` (`guard` and `onEnd` are passed to the state's task; `onEnd`
also sees preempts the layer restarts). `States.Tick(bot)` (every frame, before `Tasks.Tick`) selects every `interval`
(0.25 s): highest score wins, the current state gets `+sticky` (0.1); a posture is held `minDwell` (3 s) against
other postures unless its own score turns undefined; a running owned job is only left for a raw score >=
`jobBreak` (0.9) or when its body ends (failure: `cooldown` 5 s). An owned state (`SetOwned(fn(bot, name))`,
read at every selection) runs its body as task `state:<name>` on `host` (floor 0, posture `preemptAfter` 3,
`stallAfter` huge); after an interrupt or death it is restarted on the first frame the host mode is active
(after an error: not before `restart` s). A job whose task is not running (preempted, dead) and whose scorer
has withdrawn it is left at once (`why=n/a`). It never replaces another task. `States.Step(bot, host)` from the
host's Think. Events through the adapter's optional `event(name, fields)` (else `log`): `state` (pid from to
score owned why=start|best|n/a|break|ended|own|disown), `state_start` (pid state n gap after), `state_task`
(pid state result reason msg label steps).

## In-game checks outstanding
Verified on 23/10/2026 (match 9057344728, OHA O2 stack task): bundle loads, a task's claim wins its host
mode, the host's `Think` steps it, `walkPath` drives the bot, labels and `onEnd` report phases.

Verified on 23/10/2026 (dotactl log `2026-10-23T07-11-27-sdk_stack_aggro_diag_3.log`, OHA O2 stack task, camp 2):
`attackAndConfirm` ordered the aggro at 713.4 and finished `ok` at 714.6 with `GetLastAttackTime()` risen
(723.50 to 863.13; it runs on a different clock from `DotaTime()`, which the verb never compares against); the
exit walk ran and the task ended cleanly (OHA: `lane_stack ... aggro=54.6 planned=53.5 stacked=1`). A thrown
error in a body ends the task with `error` and is logged (`stack_task.lua` diag bug). Item 13 answered by OHA's
`SharedStateProbe`: required modules are shared per team (`playersInThisModule=4 bothTeamsInThisModule=false`).

Found while testing (OHA, not SDK): `CampJobs.CampNeutral` needs the neutral strictly inside the spawn box,
but idle neutrals stand just outside it, and from camp 1's stand point the box is out of sight; 22 natural
stack attempts over 3 games ended `mistake:no-camp`. The spike passed with a pick using `Radii.BoxMargin`.
The job verbs' `campNeutral` (bot code since slice 0b, `humaniser/job_verbs`) applies the margin (300) itself; the caller should pass the box, not its pick.

Runner and combat:
1. Done (above).

Cast/item/rune verbs (`verbs_cast.ts`):
2. Cooldown (`GetCooldownTimeRemaining`) or mana drop is visible within a frame of the cast point ending.
3. `IsInAbilityPhase()` holds for the whole cast point (fallback `bot:IsCastingAbility()`, any ability).
4. A stun-cancelled cast starts no cooldown and costs no mana.
5. Re-issuing a cast order before its phase starts is harmless (re-ordered every 0.5 s until seen).
6. Channelled abilities start their cooldown when the channel starts; `ability:IsChanneling()` works.
7. Abilities with no cooldown and no mana cost cannot be confirmed (they time out); charge-based ones rely on mana.
8. `FindItemSlot` returns a main-slot copy with duplicates; TP (15) and neutral (16) slots are not searched.
9. `GetRuneStatus` leaves `AVAILABLE` within a frame of pick-up; `Action_PickUpRune` is harmless once it is gone.
10. A rune vanishing in range with our pick-up ordered is assumed ours unless `confirmed` is passed.

SimpleHost:
11. `GetDesire` is called every frame for every mode, including while the bot is dead.
12. `GetActiveMode()` during `GetDesire` returns the previous frame's mode; `OnEnd` runs before the switch.
13. Done (above): modules are shared per team. SimpleHost keys by player ID, so this is safe.
14. The example: `require(GetScriptDirectory().."/tasks")` loads the bundle, Dota `Vector` works as a verb
    location, and floor 0.75 beats laning at 0:30.
