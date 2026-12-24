# GearAdvisor for retail: plan

The first version covers one spec: Beast Mastery Hunter, patch 12.1.7 (Midnight Season 2). Other specs plug in later as profile files.

## What it answers

1. **The best set:** out of everything I carry, which combination of gear beats what I'm wearing, and by how much?
2. **Each item in my bags:** is it an upgrade, worth keeping as an alternate, or safe to sell?
3. **Why:** a short reason for each item. Examples are "+1.4%: Mastery over Haste", "tier 4-piece", "on-use Agility", "unknown effect: sim it".

## One unit: DPS

Everything is scored in estimated DPS, because damage effects and stats then add up directly.

- **Stats:** SimC stat weights for BM single target from MythicSim (12.1.7, 4 Dec 2026), in DPS per point. Agility 69.25, Mastery 45.91, Crit 44.41, Versatility 37.84, Haste 37.14. The order matches Method's ordering: Agility > Mastery > Haste ≥ Crit > Vers, with Mastery the top secondary.
- **Diminishing returns:** secondary ratings lose value past 30%. A set is scored on its total rating per stat, converted to a percent with the game's own `GetCombatRatingBonusForCombatRatingValue`, which applies the DR. So stacking one stat is scored as worth less, as it is in game.
- **Weapon damage:** Method puts it above Agility. Weapon DPS gets its own weight; the default of 30 DPS per weapon DPS is a guess and can be tuned. Only ranged weapons count for BM.
- **Goals and thresholds:** a spec can set a target percent for a stat. Below the target, rating counts extra; above it, rating counts less. BM has no caps this season (Method gives none), so its list is empty. The hook is there for specs that need one, such as a PvP Versatility cap.

## Effects that aren't stats

- **Tier set:** pieces are counted by the item's set ID. The 2-piece is worth about +1.5% DPS ("nothing amazing" per Method) and the 4-piece about +6% (strong on Cobra Shot). Only 4 of the 5 slots are needed, so a set can drop one tier piece for a better off-piece.
- **Embellishments:** read from the tooltip. At most 2 can be worn, and a set with 3 is invalid. Arcanoweave Lining on the crafted bracers and belt is the recommended pair.
- **Trinkets and other effects:** the tooltip text is read.
  - *Use:* the stat amount × duration ÷ cooldown, × 1.15 when the cooldown can line up with Bestial Wrath (90 s or 2 min).
  - *Proc stat:* assumed up about 25% of the time unless the profile says otherwise.
  - *Damage proc:* damage × an assumed 2 procs a minute.
  - *Known items:* named in the profile, with a multiplier for what the parser can't see. For example, Twisted Horror's Tendril is worth more in AoE, and Voracious Heart of Ula'tek lines up with Bestial Wrath.
  - *Anything unrecognised:* marked "effect not scored: sim it". It is never marked Sell.
- **Sockets:** an empty socket counts as a Mastery/Crit gem.
- **Rules:** unique-equipped items (same name or unique group) and the two ring and trinket slots are respected.

## Best set search

Candidates come from what's equipped plus the bags. Only items this character can use count: armor type, class, and level, using the tooltip's red text. Bank items can be added later.

1. Start from what's equipped.
2. Hill-climb: try every candidate in every slot, and for rings and trinkets the other slot too. Keep the change that raises the whole set's score most, and repeat until nothing helps. Each try scores the whole set, so DR, tier count and the embellishment cap are always counted.
3. Try "tier swaps": drop or add a tier piece, then climb again. A greedy climb can get stuck at 3 or 5 tier pieces otherwise.

## Keep or sell

The user's rule: when weighing a Hero item against a Hero item, keep both, since other combinations may be better later.

An item is **kept** if any of these hold:

- It's in the best set.
- It's the best or second-best option for its slot (top 2 for rings, trinkets and one-handers; otherwise top 1) when swapped into the best set.
- Its upgrade track is the same as or higher than the lowest track worn in that slot.
- It's tier, embellished, has an effect the profile names, or has an effect that wasn't scored.

It's marked **Sell** only when none of those hold, and the bag's tier rule agrees: enough better-track pieces for that slot.

## Where it shows

- **Bags:** a green arrow on upgrades (in the best set and not worn). Sell is hidden on anything the advisor wants kept.
- **Tooltips:** "GearAdvisor: +1.8% (best set)", "keep: 2nd best for Ring", or "-3.1% vs worn". Each comes with the main reason.
- **`/varuz gear` window:**
  - the current score and the best set's score;
  - each swap, with its gain and reason;
  - an "Equip best set" button, out of combat only.

## Later

- Other specs: more profile files.
- An AoE/M+ weight set, chosen in the window. Method: Crit above Haste in AoE.
- Bank and Warband bank candidates, from a snapshot taken at the banker.
- Import of SimC or Raidbots Top Gear weights, to replace the default numbers.
- Upgrade advice: which item to spend Ascendant Venomstone or crests on. Method's order: Myth weapon > crafted weapon > trinkets > neck.

## Research update (5 Dec 2026)

### Diminishing returns

DR is now computed with the published level-90 numbers instead of trusting the game call.

- **Rating per 1%:** 46 for Crit and Mastery, 44 for Haste, 54 for Versatility. The rate is read from the game when it looks sane.
- **Bands:** these are on percent from rating, before the penalty.

  | Percent from rating | Worth |
  |---|---|
  | 0-30% | full |
  | 30-40% | ×0.9 |
  | 40-50% | ×0.8 |
  | 50-60% | ×0.7 |
  | 60-80% | ×0.6 |
  | 80-200% | ×0.5 |

  That gives 30 / 39 / 47 / 54 / 66 / 126% after the penalty, which matches Wowhead, MythicDrake and Maxroll. The JS check in the session reproduces those numbers.
- **What counts toward the totals:** non-gear rating counts (enchants, gems, flask and food). It's measured as the character's current rating minus the gear's rating.
- **Procs and on-use stats** are valued against the set's own totals: (value at total + X) − (value at total), times uptime. A Mastery burst on top of a lot of Mastery is worth less.
- **Venomcursed items** ("+X to one stat, −Y to the other three"): the −Y is scored too.
- **The window** shows each stat's percent and how much is lost to DR, for the worn set and the best set.

### Effects that aren't stats

- **Tier:** Wowhead's numbers. The 2-piece is +1.5% single target / +4% AoE. The 4-piece adds +3% / +7%.
- **Trinkets:** each one Wowhead ranks for BM (raid tier list) has a calibrated effect value. Whole trinkets of the same item level then land in its order: S ≈ 9% of DPS, A ≈ 7.5%, B ≈ 6.5%, C ≈ 5.5%, D ≈ 4.5%, counting the trinket's own stats.
  - The value scales with this copy's own effect number from its tooltip, so a Hero copy is worth less than a Myth one.
  - Items whose first number isn't the effect size (Vashnik, the War Banner, Gebbo) scale by item level instead (by kind: main stat +0.94% a level, secondary +0.43%, rings and necks +0.63%, damage +1.45%).
  - AoE multipliers: Tendril ×1.3, Font ×1.25, Vashnik ×1.5, Swarmcaller ×3, Zul'jin ×0.8.
- **Cantrip items** Wowhead calls out: Aqirbane Reliquary (neck), Caustic Repose Greatbow, Band of the Swarmcaller.
- **Embellishments:** recognised from their text. Arcanoweave Lining is worth about 0.9%. Hunter's Ritual Stone and Darkmoon Sigil: Hunt are parsed as procs. The cap of 2 still applies.
- **Tooltip parsing:** handles sums in tooltips such as "(1 * 1360484)" and thousands separators.
- **"Never unscored" lines:** text that doesn't change damage, such as "damage taken from Deadly Venom", stamina, leech, avoidance and healing.

### Still estimates

- Proc uptimes are 25%, or ×2 when "applications may overlap". Venomcursed is 30%, and damage procs are 2 per minute.
- Weapon DPS weight (30).
- The calibrated trinket shares.

A Raidbots Top Gear run would replace all of these.

## Two sets, and GearAdvisor in the game's windows (5 Dec 2026)

### Single target and AoE

Some raid bosses want a single-target build and others want AoE, and Mythic+ wants AoE. So there are always two best sets.

- **Solving:** both sets come from the same gear, each with its own weights, tier values (2-piece 1.5% / 4%, 4-piece +3% / +7%) and trinket AoE multipliers.
- **Keep or sell:** an item is kept if either set wants it, and Sell needs both sets to agree. The reason names the set ("best AoE spare for Trinket").
- **Equipment sets:** "Equip and save" saves each set as a Blizzard equipment set ("Varuz Single Target", "Varuz AoE"). Items in a saved set are never marked Sell (the bag code already checks that).
- **Which set when:**
  - The talent loadout's name decides first. AoE: "AoE", "M+", "Mythic", "Dungeon", "Cleave". Single target: "ST", "Single", "Boss", "Raid".
  - Any other name, such as "Ulatek", can be tagged with `/varuz gear loadout st|aoe`.
  - Otherwise a Mythic+ key means AoE.
  - In a raid only the loadout decides, since bosses differ.
  - It suggests by default; `/varuz gear auto on` equips the matching set out of combat.

### In the game's windows

- **Character sheet:** an arrow on each slot a set changes (green for the set on view, yellow for the other set only). Hovering it lists every owned item for that slot, ranked, with a breakdown. A GearAdvisor button sits left of the weapon slot.
- **New-upgrade alert:** a chat line, an on-screen line and a sound when a new bag item joins either best set. Not on the first look after login.
- **Quest rewards:** each choice shows its gain for both sets, and the best one is marked "Best". This applies to the quest log too.
- **Great Vault:** each reward's gain, once the vault has real items. Before that the vault only shows example items, which can't be scored.
- **Item Upgrade window:** a side panel ranks one upgrade step on each best-set piece. It assumes about 3 item levels a step, with stats growing 1.2% per item level (an estimate). The window's "upgrades" view shows the same list.
- **Adventure Guide loot:** each drop shows its gain for both sets, at the difficulty picked in the guide.
- **Window views:** the set, by slot (every owned item for each slot, ranked, with its breakdown: Agility, secondary stats after DR, effect, tier, socket), and upgrades. The body scrolls.

### From the SimC export (5 Dec)

- **Loadouts:** "ST New" (single target), "12.1 M+" (AoE) and "Ulatek" (to be tagged).
- **Tier:** 4-piece worn (Skulking Viper's head, chest, hands, legs). Jaws of the Skulking Viper (shoulders, 308) is in the bags, so a tier swap can pick between them.
- **Parser fixes from the bag items' tooltips:**
  - Sylvan Wakrapuku's proc hits three times.
  - Aln'hara Sprigshot's sigil says "creature's type".
  - World Tender's Barkclasp + Rootslippers have a 2-piece set bonus ("(2) Set: 159 of a random secondary stat"), now read as a set bonus. Both pieces are embellished, so with the Sprigshot it's 3 embellishments, over the cap.
- **Still "sim it":** Lost Idol of the Hash'ey and Loa Worshiper's Band. Their effects are a random Loa buff or avatar with no published numbers.
- **Raidbots:** the export can be pasted into Raidbots Top Gear (with the bag items) to check GearAdvisor's picks.

### To discuss later

- **#7, a value for unscored effects:** let the user enter a value (for example "worth 2%") for an item GearAdvisor can't score, saved per item ID. Parked until we talk it through.

## Proc rates (5 Dec 2026)

The user gathered rates from Wowhead spell tooltips (patch 12.1.x). These are average procs a minute (RPPM).

- **Model:** a proc buff lasting D seconds at a given ppm.
  - If a new proc refreshes the buff, uptime is 1 − e^(−ppm·D/60).
  - If copies overlap, the average copies up is ppm·D/60, capped at the "up to N" stack limit.
  - A damage proc is worth damage × ppm / 60.
  - Hasted rates go up by your current Haste.
- **Rates by item:**

  | Item | Procs a minute |
  |---|---|
  | Tendril | 20, hasted |
  | Keeper's Seething Core | 6, hasted |
  | Gebbo's Bottomless Bag | 3 |
  | Zul'jin's Guillotine Technique | 3 |
  | Ruby Whelp Shell | 2 |
  | Tiny Electromental | 20 |
  | Vashnik's Sanguine Rancor | 1 eruption |
  | Voracious Heart passive | 18, hasted |

- **Embellishments:** Arcanoweave 2, Hunter's Ritual Stone 3.
- **Unknown rate:** 2 a minute by default, for example Darkmoon Sigil: Hunt. 15 s at 2 a minute is about 39% uptime; the old flat guess was 25%. A text with no duration still uses the old 25%.
- **Calibrated trinkets** (Wowhead tier ranks) keep their calibrated value. The rates apply when an effect is read from the tooltip.
- **Not used yet:** Adorned Fang ~4, Snakeskin Lining ~3, Polished Ammolite ~3, Coiled Snake-Eye ~6 (guns only). These need their tooltip text to match on.

## Gems and enchants (5 Dec 2026)

The user compared against Ask Mr. Robot, whose "+1.62%" includes re-gems, enchants and an upgrade.

- **Comparing sets:** gems and enchants are treated as going with the slot, as Mr. Robot does. The worn ones stay in the measured non-gear rating, and every socket counts as a gem. So items compare on their own stats.
- **The finishing step** runs once per set, after the set is chosen. It works from the set's totals minus the gems and enchants you wear now. It fills every socket and enchant slot greedily, best gain first, so diminishing returns pick the stats.
  - **One diamond.** The Powerful Eversong Diamond gives +0.15% crit effectiveness per unique gem color. Before any colors are in, it's credited with up to 4.
  - **Crit effectiveness** (crits deal X% more) is worth crit chance × 2·X% / (1 + crit chance).
- **The to-do list** compares the plan with what's there:
  - add a gem to an empty socket;
  - re-gem X to Y;
  - enchant a slot;
  - re-enchant X to Y;
  - Avoidance-only enchants (head, shoulders, feet), shown grey: no damage.
  - The total gain shows as "Gems and enchants: +x% once done".
- **Data** (Wowhead BM Gems & Enchants, 12.1.7, item tooltips):
  - Flawless gems give +16 of one stat and +7 of another: Deadly or Quick Amethyst, Masterful Lapis, Garnet and Peridot.
  - Powerful Eversong Diamond: +23 Agility and 0.15% per color. Indecipherable Eversong Diamond: +32 Agility.
  - Rings: +29 of one secondary stat, or Eyes of the Eagle (+2% crit effectiveness).
  - Chest +50 Agility (Mark of the Worldsoul); legs +41 Agility (Forest Hunter's Armor Kit); weapon Rite of the Hash'ey.
- **Where it shows:**
  - the window's set view;
  - item tooltips (purple lines);
  - a socket icon on character-sheet slots with a to-do, with the list on hover.
- **Not yet:** gem slots added by Hero/Myth upgrades, and enchant ranks below the top one.

## Performance (5 Dec 2026)

StutterAlert showed 100-600 ms, 4-20 MB hitches while gear changed, on ITEM_DATA_LOAD_RESULT, PLAYER_EQUIPED_SPELLS_CHANGED and CURSOR_CHANGED.

- **Cause:** the game refreshes item tooltips on those events. GearAdvisor's tooltip line called GA.Result, which solved both sets on the spot. Each scoreSet call made 6+ fresh tables (sets, uniques, ratings, weights) across thousands of calls.
- **Fixes:**
  - **No solving on demand:** GA.Result starts a background solve and returns the last result. Tooltips and bags never solve.
  - **Background solve:** a coroutine runs about 6 ms each frame, and pauses in combat.
  - **When it re-solves:** once bags and gear have been quiet for 1.5 s, so equipping a set gives one solve.
  - **Table reuse:** scoreSet reuses scratch tables, the set-of-items table is reused, and weights are cached per mode.
