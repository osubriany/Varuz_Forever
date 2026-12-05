# Varuz Forever

Quality of life for retail World of Warcraft (Midnight, Interface 120105 / 120107). It is the retail port of Zyde Forever.

Type `/varuz` in game to turn features on or off. `/varuz help` lists every command.

## What's in it

- **Interface:** flat unit frames and nameplates, an XP readout, an info bar, tidy action bars, a chat look, and a minimap look with a button bag.
- **Bags & loot:** one sorted bag and bank window, covered below. Also selling junk, a loot feed, fast loot and auto repair.
- **Groups:** a target marker wheel and a nicer guild roster.
- **Travel:** map markers, guild-shared markers, a flight master shortcut, keeping tracking on after death, one-button fishing, a random favorite mount key, and number keys for NPC dialogs.
- **Achievements:** VAchieve (`/va`), covered below.

## Bag window

Your bags are sorted into five sections:

| Section | Groups |
|---|---|
| Junk | Grays and anything you marked as junk |
| General | Perma, Quest, Toys, Container, Keys, Housing, Misc, Other |
| Gear | Gear, Crafted, Warband (Warbound until equipped), BoE |
| Prep | Food, Potions, Consumable |
| Profession | Cooking, Herb, Leather, Ores, Cloth and the rest |

Things you can click to collect are marked **Learn**: toys, housing decor, cosmetic appearances, ensembles, mounts, pets, and recipes you can use. Ones you already have that no vendor buys are marked **Delete**.

A soulbound piece of gear is marked **Sell**, with a gold coin, when you already own enough gear for that slot on a better upgrade track (Explorer < Adventurer < Veteran < Champion < Hero < Myth). Rings, trinkets and one-handers need two better ones; other slots need one. Pieces saved in an equipment set are never marked.

At a banker, a Bank / Warband button picks the side you're moving items to:

- Right-click an item to move it to that side.
- Right-click a group name to move the whole group.

The bag window switches itself off while Baganator is loaded.

## GearAdvisor

`/varuz gear` opens it. It works out two best sets from what you wear and carry: one for single-target raid bosses and one for AoE (Mythic+ and cleave bosses). It lists each swap with its gain.

- Scores: estimated DPS from SimC stat weights, with the game's own diminishing returns on secondary stats. Tier 2/4-piece, the 2-embellishment cap, sockets and trinket effects are included.
- Tooltips say which set an item is an upgrade for, keep (and why), or not needed. Bags show a green arrow on upgrades for either set.
- **Equip and save** puts a set on and saves it as the equipment set "Varuz Single Target" or "Varuz AoE", so the equipment manager can swap them with one click.
- Switching talent loadouts suggests the matching set: names with "AoE", "M+", "Mythic", "Dungeon" or "Cleave" mean AoE; "ST", "Single", "Boss" or "Raid" mean single target. Tag any other loadout with `/varuz gear loadout st` or `aoe`. A Mythic+ key suggests the AoE set. `/varuz gear auto on` equips it for you, out of combat.
- The window has three views: the set, every item you own for each slot (ranked, with why), and which piece to upgrade first.
- Character sheet: an arrow on each slot a set would change (green for the set on view, yellow for the other); hover it for the options. A GearAdvisor button sits by the weapon slot.
- Quest reward choices, Great Vault rewards and Adventure Guide loot show their gain for both sets. The Item Upgrade window gets an "upgrade first" list.
- A new upgrade in your bags is announced in chat.
- Gems and enchants: for each set it picks the best gem for every socket and enchant for every slot (diminishing returns decide the stats) and lists what to add or change, with the gain. A socket icon marks those slots on the character sheet.
- Sell is never shown on an item either set wants kept: the best spares for each slot (two for rings and trinkets), anything on the same upgrade track as what you wear, tier, embellished pieces, and effects it can't score.
- Only Beast Mastery Hunter has a profile so far. See GearAdvisor/PLAN.md.

## VAchieve

VAchieve was the ZAchieve addon. It builds a step-by-step route through your missing Midnight achievements, with a waypoint arrow.

Steps wait for their prerequisites before they're routed. A storyline waits for the campaign quest that unlocks it, and a step that needs a reputation rank waits for that rank. Meanwhile, the steps that raise that reputation stay in the route.

Once you're partway through a storyline, the step follows the part you're on and points at that quest's own map marker.

**Completionist mode** adds your other quests to the route. These are the quests in your log that have a map location (their objectives, then the turn-in) and the world quests that are up. The optimizer fits them in with the achievement steps. To toggle it, use the "Completionist" button above Up Next, the checkbox in Options, or `/va completionist`.

## Install

Copy the `Varuz_Forever` folder into `World of Warcraft/_retail_/Interface/AddOns/`, then restart the game.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
