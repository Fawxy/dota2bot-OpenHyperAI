/**
 * A hero's measured price of a camp clear (slice oha-camp-price; master what-a-row-takes s10, 07/12/2026): factors a hero learns this
 * game, each its clears' actual over the clear model's answer (camp_clear.ts) for the neutrals in the camp at the engage. Seconds take one
 * factor a hero for any camp; HP one a camp type, from the hero's clears of that type: a hero's large-camp HP factor ran a median 1.55 times
 * its small-camp one (prc1; the seconds factor 1.00), and replayed over prc1's cleared trips one HP factor a hero missed 0.094 on small
 * camps where one a type missed 0.040. Clears that spent mana and clears that did not are kept apart for the seconds: a hero with less mana
 * than its casting clears spent is priced from the clears without casts. A hero with no factor yet is priced from the type's table with a
 * margin on its HP: the model's HP over-reads a right-click clear (camp-clear rig 04/12/2026, three small neutrals at level 6: model 0.28 to
 * 0.67 of max HP, real 0 to 0.59), so with a margin on it no first clear would pass the farm loop's HP bars and no factor would ever be learned.
 * A hero with a seconds factor and no clear of the camp's type takes the seconds from the model and the HP from the table.
 * Read by the farm loop (farm_loop.ts) and the camp-clear rig.
 */
import { Unit } from "bots/ts_libs/dota";
import * as CampClear from "bots/FunLib/humaniser/camp_clear";
import * as Camps from "bots/FunLib/humaniser/camps";

export const SETTINGS = {
    /** Clears a factor is taken over (`judgement`: a safe-lane core makes about ten trips by 15:00, so three follows its items and levels). */
    Recent: 3,
    /** With no factor, under the table's fitted levels (CampClear HPRefLevel), the table's HP is taken times this (`judgement`: the first
     *  smoke's clears at levels 2 to 4 cost 0.48 to 0.67 of max HP against table plans of 0.29 to 0.55; a self-damaging hero two to three
     *  times its plan, which the guard bounds). From those levels the table is taken as it is: it over-read cyc1 and cyc1d's cleared trips
     *  (large 0.25 planned, 0.18 lost), and with the margin a large camp, 0.35 x 0.6 x 1.5 at best, is over the farm loop's 0.3 at every level
     *  (smoke 07/12/2026: the mid, with only large camps in reach, never took one). */
    FirstHP: 1.5,
    /** Mana spent over a clear, net of regen, from which it counts as a clear with casts (`judgement`: under the cheapest key spells). */
    CastMana: 30,
    /** A clear that killed under this share of the camp's HP pool teaches nothing (`judgement`). */
    MinShare: 0.3,
    /** The model's gross HP share is read as at least this when a factor is formed: a camp that barely hits the hero gives no ratio. */
    GrossFloor: 0.01,
};

/** One clear as measured: the model's seconds and gross HP share at the engage, and the actual ones, over `share` of the camp's HP pool. */
export interface Measured {
    /** The camp's type (Camps.Spawner `type`). */
    type: string;
    msecs: number;
    mgross: number;
    secs: number;
    gross: number;
    share: number;
    /** Mana spent, net of regen. */
    spend: number;
}

interface Clear {
    fs: number;
    spend: number;
}

/** The factors a price uses: `set` `on` (clears with casts), `off` (without), or `none` (no factor yet: `PlanFor` prices from the table, HP times FirstHP). */
export interface Factors {
    fs: number;
    /** Undefined with no clear of the camp's type yet. */
    fh: number | undefined;
    /** Clears the seconds factor came from. */
    n: number;
    /** Clears of the type the HP factor came from. */
    nh: number;
    set: "on" | "off" | "none";
    /** The mean mana the hero's casting clears spent, when it has any. */
    spend?: number;
}

const book: Record<number, { on: Clear[]; off: Clear[]; hp: Record<string, number[]> } | undefined> = {};

export function ResetCache(): void {
    for (const [k] of pairs(book)) book[k as number] = undefined;
}

/** One clear's own ratios: seconds and gross HP, actual over the model's for the part of the pool killed. Undefined when it teaches nothing. */
export function RatiosOf(m: Measured): { fs: number; fh: number } | undefined {
    if (m.share < SETTINGS.MinShare || m.msecs <= 0) return undefined;
    return { fs: m.secs / (m.msecs * m.share), fh: m.gross / math.max(m.mgross * m.share, SETTINGS.GrossFloor) };
}

/** Records one clear of hero `pid`; returns its ratios and whether it counted as a clear with casts, or undefined when it teaches nothing. */
export function Learn(pid: number, m: Measured): { fs: number; fh: number; casts: boolean } | undefined {
    const r = RatiosOf(m);
    if (r === undefined) return undefined;
    const casts = m.spend >= SETTINGS.CastMana;
    const rec = (book[pid] ??= { on: [], off: [], hp: {} });
    const list = casts ? rec.on : rec.off;
    list.push({ fs: r.fs, spend: m.spend });
    while (list.length > SETTINGS.Recent) list.shift();
    const hp = (rec.hp[m.type] ??= []);
    hp.push(r.fh);
    while (hp.length > SETTINGS.Recent) hp.shift();
    return { fs: r.fs, fh: r.fh, casts };
}

/** The seconds factor is the mean of the set's recent clears; the HP factor the worst of the recent clears of the type, either set. */
function of(list: Clear[], hp: number[] | undefined, set: "on" | "off", spend: number | undefined): Factors {
    let fs = 0;
    for (const c of list) fs += c.fs;
    let fh: number | undefined;
    for (const h of hp ?? []) fh = math.max(fh ?? h, h);
    return { fs: fs / list.length, fh, n: list.length, nh: hp?.length ?? 0, set, spend };
}

/** The factors for hero `pid` holding `mana`, for a camp of `type`: its casting clears' when it has the mana they spent, else its clears without casts, else none. */
export function FactorsFor(pid: number, mana: number, type: string): Factors {
    const rec = book[pid];
    let spend: number | undefined;
    if (rec !== undefined && rec.on.length > 0) {
        spend = 0;
        for (const c of rec.on) spend += c.spend;
        spend /= rec.on.length;
        if (mana >= spend) return of(rec.on, rec.hp[type], "on", spend);
    }
    if (rec !== undefined && rec.off.length > 0) return of(rec.off, rec.hp[type], "off", spend);
    return { fs: 1, fh: SETTINGS.FirstHP, n: 0, nh: 0, set: "none", spend };
}

/** The model's answer (seconds, gross HP share) scaled by `f`, less what the hero's `regen` (HP a second) gives back over the scaled seconds. */
export function Price(secs: number, gross: number, f: { fs: number; fh: number }, regen: number, maxHP: number): { secs: number; hp: number } {
    const s = secs * f.fs;
    return { secs: s, hp: math.max(0, gross * f.fh - (regen * s) / math.max(maxHP, 1)) };
}

/**
 * The guard during a clear, asked at a neutral's death: the HP share the rest will cost, `cost` (the share lost since the engage) over the
 * pool killed times the pool left. Undefined while nothing is killed.
 */
export function RestCost(cost: number, killed: number, left: number): number | undefined {
    if (killed <= 0) return undefined;
    return (math.max(0, cost) * math.max(0, left)) / killed;
}

/** A clear's plan as the farm loop uses it: seconds, share of max HP, where the neutrals came from (`PlanRead`'s path), the model's own answer, the factors. */
export interface PlanUsed {
    secs: number;
    hp: number;
    path: string;
    count: number;
    msecs: number;
    mhp: number;
    f: Factors;
    /** `model` (the model times the factors), `table` (no factor yet, or no neutrals known) or `tablehp` (seconds from the model, HP from the table: no clear of the type yet). */
    base: "model" | "table" | "tablehp";
}

/**
 * The plan for `bot` clearing a camp holding `n` neutrals on the record (`stacks` stacks): the clear model's answer for the camp's neutrals
 * times the hero's factors; with no factor yet, or no neutrals known, the type's table, its HP times FirstHP while the hero has no factor
 * and is under the table's fitted levels.
 */
export function PlanFor(bot: Unit, spawner: Camps.Spawner, n: number, stacks: number): PlanUsed {
    const m = CampClear.PlanRead(bot, spawner, n, stacks);
    const f = FactorsFor(bot.GetPlayerID(), bot.GetMana(), spawner.type);
    if (m.path === "table" || f.set === "none" || f.fh === undefined) {
        const t = CampClear.TablePlan(bot, spawner, stacks);
        const first = f.set === "none" || f.fh === undefined;
        const margin = first && bot.GetLevel() < CampClear.SETTINGS.HPRefLevel ? SETTINGS.FirstHP : 1;
        if (m.path === "table" || f.set === "none") return { secs: t.secs, hp: t.hp * margin, path: m.path, count: m.count, msecs: m.secs, mhp: m.hp, f, base: "table" };
        return { secs: m.secs * f.fs, hp: t.hp * margin, path: m.path, count: m.count, msecs: m.secs, mhp: m.hp, f, base: "tablehp" };
    }
    const p = Price(m.secs, m.gross, { fs: f.fs, fh: f.fh }, bot.GetHealthRegen(), bot.GetMaxHealth());
    return { secs: p.secs, hp: p.hp, path: m.path, count: m.count, msecs: m.secs, mhp: m.hp, f, base: "model" };
}
