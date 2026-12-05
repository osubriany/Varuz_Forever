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

Toys you haven't learned are marked **Learn**. Toys you already know that no vendor buys are marked **Delete**.

At a banker, a Bank / Warband button picks the side you're moving items to:

- Right-click an item to move it to that side.
- Right-click a group name to move the whole group.

The bag window switches itself off while Baganator is loaded.

## VAchieve

VAchieve was the ZAchieve addon. It builds a step-by-step route through your missing Midnight achievements, with a waypoint arrow.

Steps wait for their prerequisites before they're routed. A storyline waits for the campaign quest that unlocks it, and a step that needs a reputation rank waits for that rank. Meanwhile, the steps that raise that reputation stay in the route.

## Install

Copy the `Varuz_Forever` folder into `World of Warcraft/_retail_/Interface/AddOns/`, then restart the game.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
