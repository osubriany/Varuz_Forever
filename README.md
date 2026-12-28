# Varuz Forever

Quality of life for retail World of Warcraft (Midnight, Interface 120105 / 120107). It is the retail port of Zyde Forever.

Type `/varuz` in game to turn features on or off. `/varuz help` lists every command.

## What's in it

- **Interface:** flat unit frames (group members out of range are dimmed, party members elsewhere show their zone) and nameplates, an XP readout, an info bar, tidy action bars, a chat look, and a minimap look with a button bag.
- **Minimap button:** the Varuz Forever button on the minimap gathers the other addons' minimap buttons; click it to spread them out, Ctrl-click for the options, drag it around the minimap to move it. Varuz Forever is also in the game's addon menu by the minimap (click: options; right-click: set up the radial ring).
- **Radial ring:** hold a key (Keybindings > Varuz Forever > Radial ring) to open a ring of your own spells, mounts, macros and items at the mouse; let go over one to use it. Works in combat. `/varuz ring` sets it up: drag things onto its slots. Every ring starts with a random hearthstone slot: it uses one of the hearthstone toys you own, a different one each time (or your Hearthstone if you have none).
- **Bags & loot:** one sorted bag and bank window, covered below. Also selling junk, a loot feed, fast loot and auto repair (guild funds first, then your own gold). At the crest exchange vendor, a panel trades your crests up a tier in two clicks.
- **Groups:** a target marker wheel, raid callouts and a nicer guild roster.
- **Tank route:** in a dungeon while you tank, a map shows this pull in gold and the next in blue with an arrow between them, what is in each, what to interrupt, and the enemy count after it. It moves to the next pull by itself from the enemy count, enemy deaths and boss kills; Next and Back put it right. The map stays up in fights; a switch in `/varuz route` shrinks it to a small strip instead. `/varuz route` picks the route per dungeon, from Mythic Dungeon Tools or pasted; `/varuz route look kings` looks through one from anywhere. Two keys (Keybindings > Varuz Forever) mark this pull (skull, cross, triangle, diamond) and the next one (square, moon, circle, star), before or during a fight: one press per enemy under the mouse. Their nameplates say NOW or NEXT, and NEXT turns into NOW as the route moves on. The dungeon maps and enemies come from the installed Mythic Dungeon Tools, which can be turned off.
- **Tank route test:** the next Mythic+ key you play is recorded by itself, to find out what the game lets addons read in a key (enemy count, boss kills, which enemy is which). Nothing shows on screen. `/varuz route test` lists the answers, also for a key you left early; `/varuz route start` and `/varuz route stop` control it.
- **Raid callouts:** a few seconds before a boss ability, its callout ("SOAK IN 5") shows big in the middle of your screen with the raid warning sound; only you see it. It times them from Deadly Boss Mods' bars. `/varuz rc` lists every callout by raid, dungeon and boss, with a Test button for each; `/rc` turns them on or off. While the old RaidCallouts addon is loaded, it shows them instead.
- **Pull and break timers:** `/pull 10` and `/break 5` (minutes) for the whole group, seen by DBM and BigWigs users and by people with neither; `0` cancels. Off while DBM or BigWigs is loaded.
- **Group finder:** a Best groups panel beside the game's finder. It ranks the groups you searched for by loot, score to gain, how realistic they are for you, who's in them, how full and how fresh. **Gear** and **Score** also rank the season's dungeons: Gear by your upgrades there, Score by the points a realistic next key would add. Click dungeons to look for only those, double-click a group to sign up (shift for a note), right-click for more. While your own group is listed it ranks the applicants. Key levels and points are estimates from your item level, your best keys and your score; addons can't read the key level in a group's title, so it tells you which levels to type in the game's search box (like `8-10`), and **My level** hides groups whose leader's score and best key look far above yours.
- **Resurrect list:** who's dead in your group; click a name to resurrect them, with your battle rez during a fight.
- **Quests and small helpers:** take and hand in every quest you're offered (off to start with), hide talking heads, and jump to release your spirit.
- **Travel:** map markers, guild-shared markers, a flight master shortcut, keeping tracking on after death, one-button fishing, a random favorite mount key, and number keys for NPC dialogs.
- **Achievements:** VAchieve (`/va`), covered below.

## Bag window

Your bags are sorted into six sections:

| Section | Groups |
|---|---|
| Junk | Grays and anything you marked as junk |
| General | Perma, Quest, Toys, Container, Keys, Housing, Misc, Other |
| Gear | Gear, Crafted, Warband (Warbound until equipped), BoE |
| Gear to sell | Gear marked Sell |
| Prep | Food, Potions, Consumable |
| Profession | Cooking, Herb, Leather, Ores, Cloth and the rest |

Things you can click to collect are marked **Learn**: toys, housing decor, cosmetic appearances, ensembles, mounts, pets, recipes you can use, and profession knowledge you can study. Ones you already have that no vendor buys are marked **Delete**.

A soulbound piece of gear is marked **Sell**, with a gold coin, when you already own enough gear for that slot on a better upgrade track (Explorer < Adventurer < Veteran < Champion < Hero < Myth). Rings, trinkets and one-handers need two better ones; other slots need one. Pieces saved in an equipment set are never marked.

At a banker, a Bank / Warband button picks the side you're moving items to:

- Right-click an item to move it to that side.
- Right-click a group name to move the whole group.

The bag window switches itself off while Baganator is loaded.

The bottom line shows your gold and the upgrade crests you can still spend: a tier shows while something you wear is on that track and not fully upgraded.

## Waypoints

Varuz Forever replaces the game's small tracking marker. It works for quests, map pins, VAchieve steps, your corpse and rares.

- **Far away:** a beam of light, a diamond with the target's icon, the distance, and an arrival time at your current pace.
- **Close by:** a label with the target's name and what to do there ("Ready for turn-in", the current objective, the VAchieve step, or X/Y for a map pin), plus chevrons pointing at the spot.
- **Off screen:** an arrow near the middle of the screen points to it.

The marker colors match the target: grey for quests in progress, gold when ready to turn in, purple for important quests, blue for repeatable and world quests, teal for VAchieve steps.

It hides inside the quest's own area and when you're at the spot. Right-click the far marker or the off-screen arrow to stop tracking.

`/way x y [name]`, `/way #mapID x y` and `/way Zone Name x y` set a map pin (TomTom's format; TomTom keeps `/way` when it's loaded). Map pins you reach clear themselves, and new pins are tracked right away.

The options are under Travel in `/varuz`: off-screen arrow, sounds, clearing on arrival, tracking new pins, fading in combat, and hiding VAchieve's own arrow. `/varuz waypoint scale 1.2` and `/varuz waypoint near 60` set the size and the label distance.

## Auction sell list

On the Auction House Sell tab, a panel to the right lists everything in your bags you can auction, most valuable first.

- Click an item to put it in the sell frame at its full quantity. Shift-click puts in just one.
- Right-click an item to skip it. The "Skipped (N)" button at the bottom lists skipped items; click one there to bring it back.
- The lowest price the auction house showed you is remembered, with its age. The list warns when a vendor pays more.
- After you post, the next item goes into the sell frame by itself. Turn this off with "Next after posting".

Posting stays with Blizzard's own Post button.

## GearAdvisor

`/varuz gear` opens it. It works out two best sets from what you wear and carry: one for single-target raid bosses and one for AoE (Mythic+ and cleave bosses). It lists each swap with its gain.

- Scores: estimated DPS from SimC stat weights, with the game's own diminishing returns on secondary stats. Tier 2/4-piece, the 2-embellishment cap, sockets and trinket effects are included.
- Upgrades you can pay for count: every piece on an upgrade track, worn or in your bags, is also weighed upgraded as far as the crests you hold allow (20 crests a rank, of the track's own tier; 10 on a track another of your characters has finished, and free up to the highest item level this character has reached in that slot. The upgrade vendor's own prices are noted when you put an item in, and win). A bag piece that beats what you wear once upgraded is suggested with its cost, and the Plan lists the worn pieces worth upgrading. The gear icon (or `/varuz gear crests off`) weighs pieces as they are.
- **Catalyst:** your charges are part of the plan. It tries every mix of set pieces, converted pieces and other pieces over the five set slots, beside the rest of your gear and your crests, and lists what to convert and what that gains together. A converted piece keeps its own stats, sockets and effect. It says what your next charge or two would be for, and when to save them. The gear icon (or `/varuz gear catalyst off`) leaves it out.
- Tooltips say which set an item is an upgrade for, keep (and why), or not needed. Bags show a green arrow on upgrades for either set.
- **Equip and save** puts a set on and saves it as the equipment set "Varuz Single Target" or "Varuz AoE", so the equipment manager can swap them with one click.
- Switching talent loadouts suggests the matching set: names with "AoE", "M+", "Mythic", "Dungeon" or "Cleave" mean AoE; "ST", "Single", "Boss" or "Raid" mean single target. Tag any other loadout with `/varuz gear loadout st` or `aoe`. A Mythic+ key suggests the AoE set. `/varuz gear auto on` equips it for you, out of combat.
- The window has three tabs, with a **Single / AoE** switch at the top (Raid / Mythic+ for healers). Each opens on a verdict: how much the set on view gains over what you wear, with one button to equip it all (or save it); point at it for a breakdown.
  - **Plan** is one list of what to do now, biggest gain first: pieces to swap in, Catalyst conversions, crests to spend, gems and enchants. Under it, **Later** (which piece to upgrade next as you earn crests, and what your next Catalyst charge is for) and **Stats and set details** are folded up until you click them.
  - **Craft** is what to craft, in order (below). **Loot** is where to get it (below).
  - Each item is one line: what to do and what it's worth. Point at it for its tooltip and details, click it to open them in the list, shift-click to link it. **Equip** puts on just that piece.
  - The gear icon has Re-check, how it decides, and switches for crests, the Catalyst, and **Show all details** (every row and section open).
- **Voidcore** (a switch in Loot, under Change): scores everything as a Nebulous Voidcore bonus roll gives it, at the Great Vault's item level for that key or difficulty, and ranks the dungeons and raid bosses by what one roll is worth to you on average. Items your rolls already won there this season are taken off (it logs your rolls, and reads the ones the SimulationCraft addon logged). Tier tokens are left out.
- **Loot:** press **Change** and pick the highest Mythic+ key and raid difficulty you can do. It reads this season's loot for your spec from the Adventure Guide at those levels and scores every drop against your set. **Best drops** lists the drops that would help most, with where they drop; **By source** ranks each dungeon and raid boss by what one of its drops is worth to you on average, and how many are upgrades; **Every boss** goes through each dungeon and raid boss by boss, in the Adventure Guide's order, with the upgrades each boss drops under it. The verdict names the place to farm, with a button that opens it in the Adventure Guide. Tier tokens count as your tier piece for that slot, set bonus included. "Fully upgraded" scores drops at the top of their upgrade track. Each key level shows its end-of-run and Great Vault item levels.
- **Craft:** what to craft at the highest item level (331; weapons, necks and trinkets 337 with Ascendant Venomstones). **Craft in this order** picks the best craft, then the best one beside it, and so on, embellished and plain ones together, never more than 2 embellished pieces (the ones you wear count). Each row gives the stats to pick (and the missive or cogwheel), the embellishment, the piece it replaces, and the gem and enchant to add; if an older craft should give up its embellishment to make room, it says so. Below that, folded up, every craftable armor piece, then weapons, jewelry and trinkets, each ranked on its own. "Against" switches between your gear fully upgraded and your gear today. Embellishments use the profile's simmed value where it has one, otherwise an estimate from their tooltips and SimulationCraft's spell data.
- Gems and enchants: the ones you already have in your bags come first, with an Apply button that puts them on (or keep pressing the one on the Gems and enchants line until it is done). Replacing a gem destroys the old one, so that asks twice; the game asks before it replaces an enchant. In your bags, their tiles say where they go ("Neck", "Ring") and the tooltip names the piece.
- Character sheet: an arrow on each slot a set would change (green for the set on view, yellow for the other); hover it for the options. A GearAdvisor button sits by the weapon slot.
- Quest reward choices, Great Vault rewards and Adventure Guide loot show their gain for both sets. The Item Upgrade window gets an "upgrade first" list.
- A new upgrade in your bags is announced in chat.
- Gems and enchants: for each set it picks the best gem for every socket and enchant for every slot (diminishing returns decide the stats) and lists what to add or change, with the gain. A socket icon marks those slots on the character sheet.
- Sell is never shown on an item either set wants kept: the best spares for each slot (two for rings and trinkets), anything on the same upgrade track as what you wear, tier, embellished pieces, and effects it can't score.
- Beast Mastery Hunter, Frost Mage, Havoc Demon Hunter, Holy Priest, all three Warrior specs, Retribution and Protection Paladin, and all three Death Knight specs have profiles. See GearAdvisor/PLAN.md.

## VAchieve

VAchieve was the ZAchieve addon. It builds a step-by-step route through your missing Midnight achievements, with a waypoint arrow.

Steps wait for their prerequisites before they're routed. A storyline waits for the campaign quest that unlocks it, and a step that needs a reputation rank waits for that rank. Meanwhile, the steps that raise that reputation stay in the route.

Once you're partway through a storyline, the step follows the part you're on and points at that quest's own map marker.

**One achievement only:** Alt-click an achievement in the game's achievement window and the route holds only its steps: the achievement itself, any achievements it needs, and the steps that unlock them, in the best order. The route's header shows "Only: (name)". Click **Re-plan** (or `/va replan`) to get your full route back; it also comes back by itself once the achievement is done.

**Completionist mode** adds your other quests to the route. These are the quests in your log that have a map location (their objectives, then the turn-in) and the world quests that are up. The optimizer fits them in with the achievement steps. To toggle it, use the "Completionist" button above Up Next, the checkbox in Options, or `/va completionist`.

## Install

Copy the `Varuz_Forever` folder into `World of Warcraft/_retail_/Interface/AddOns/`, then restart the game.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
