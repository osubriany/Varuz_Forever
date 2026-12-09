-------------------------------------------------------------------------------
-- MORE MIDNIGHT ACHIEVEMENTS (from Varuz's Simple Armory missing list, 29 Nov 2026)
-- Steps use criteria names, so anything already green in the achievement
-- window is skipped automatically.
-------------------------------------------------------------------------------
local _, varuz = ...
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA
local T = ns.Tasks
local function add(t) T[#T + 1] = t end
local C, Z = 2512, 2437

-- Snake Charmed, I'm Sure: optional Coiled Isle storylines (criteria = storyline name)
local SNAKE = 63641
-- Each storyline's first NPC only shows up once a campaign quest is turned in
-- (from AllTheThings' quest data, 5 Dec 2026):
--   Come With Me (93024), the end of 'An Island of Fangs'
--   Down With the Skies (92920), earlier in 'An Island of Fangs'
--   The Summoning of Ula'tek (92936), in 'Original Sin'
local FANGS = {93024, "'Come With Me'"}
local SKIES = {92920, "'Down With the Skies'"}
local SIN = {92936, "'The Summoning of Ula'tek'"}
-- Scout Oma'ema's camp quest needs more than ATT lists: Zygor's guide picks it
-- up right after 'Nature of Her Wounds' (93419), the end of the Altar of Fangs
-- chain (Awakened Evil 92937 -> Altar of Fangs 93417 -> 93419).
local WOUNDS = {{93024, 93419}, "'Nature of Her Wounds'"}
-- {criteria, tldr, point, gate, chain}; the id stays sn_<index> so saved marks still match.
local stories = {
    {"Strange Friends in Odd Places", "Talk to Ofi the Sly at her swamp hut: 'Dealing with Pests'.", {C, 61.1, 32.9}, SKIES},
    {"Tokka's Crew", "Captain Tokka: the last two quests. 'Cursed Angler' (rank 3) opens the next one, 'Venom Trawler' (rank 4) the finale.", {C, 57.2, 48.6}, SIN},
    {"Ancient Anthropology", "Kul'amara the Fierce: 'Thirst for Knowledge'. In the crypt: Charm, Mortar and Pestle, Urn, then Bones.", {C, 57.9, 46.7}, FANGS},
    {"Bone Deep", "Loa Speaker Yl'mul at the Wreck of Gral's Belly: take all three bone quests.", {C, 59.1, 68.0}, SKIES},
    {"Don't be Afrayed", "Olawu: 'Ghosts of the Ring'. Also unlocks Ki'clak Snack Attack.", {C, 58.6, 47.2}, FANGS},
    {"A Bond of Brothers", "Aol'ggin: escort him and Tekkan north.", {C, 56.5, 43.1}, FANGS},
    {"The Troubles of Mlurkkr Mire", "Ra'kamu: 'Trouble in the Swamp'.", {C, 57.5, 47.4}, FANGS},
    {"Somethin' Bad Inside", "Scout Oma'ema: 'Somethin's Not Right', then Apothecary Dezi (57.2, 48.4).", {C, 57.0, 48.0}, WOUNDS,
        -- the storyline's quests in order (Wowhead): the step follows whichever you're on
        {96089, 96090, 96091, 96092, 96093, 96094, 96095, 96096, 96097, 96098, 96099}},
    {"Living Legend", "Kehiah at the campfire: 'Living Legend' scenario.", {C, 59.4, 50.9}, SKIES},
    {"The Monster's Mother", "Kul'amara: 'Gone Dark' (missing scouts in the Blistering Terrace tomb).", {C, 57.9, 46.7}, FANGS},
}
for i, s in ipairs(stories) do
    local gate = s[4]
    add{id="sn_" .. i, stop="coiled", kind="quest", name=s[1], tldr=s[2],
        note="Snake Charmed, I'm Sure: only the storyline's final turn-in counts. Its NPC shows up after the campaign quest " .. gate[2] .. ".",
        pts={s[3]}, ach=SNAKE, crit=s[1], after=gate[1], afterName=gate[2], chain=s[5]}
end
-- The campaign chapters that open them (The Curse of Ula'tek, 62297). Routed
-- only until the gate quest is turned in; follow the campaign quest in your log.
add{id="cmp_fangs", stop="coiled", kind="chain", name="Campaign: An Island of Fangs", tldr="Keep going with the Curse of Ula'tek campaign up to 'Come With Me' (Zul'jarra). It opens 6 Snake Charmed storylines.",
    note="'Down With the Skies' partway through opens Strange Friends, Bone Deep and Living Legend. Follow the campaign quest in your quest log: this point is where the chapter ends.",
    pts={{C, 44.8, 27.9, "Zul'jarra: 'Come With Me'."}}, q=FANGS[1]}
add{id="cmp_sin", stop="coiled", kind="chain", name="Campaign: Original Sin", tldr="Curse of Ula'tek campaign: 'Original Sin' up to 'The Summoning of Ula'tek'. It opens Tokka's Crew.",
    note="Follow the campaign quest in your quest log: this point is where 'The Summoning of Ula'tek' is handed in.",
    pts={{C, 69.2, 64.2, "'The Summoning of Ula'tek'."}}, q=SIN[1]}
-- After Original Sin: the Altar of Fangs chain, which opens Somethin' Bad Inside.
add{id="cmp_awaken", stop="coiled", kind="chain", name="Campaign: Awakened Evil", tldr="Curse of Ula'tek campaign: hand in 'Awakened Evil'. Next is the Altar of Fangs in the Vaults.",
    pts={{C, 57.5, 49.1, "Hand in 'Awakened Evil'."}}, q=92937, after=SIN[1], afterName=SIN[2]}
add{id="cmp_altar", stop="coiled", kind="chain", name="Campaign: Altar of Fangs", tldr="'The Vaults of Atal'Utek: Altar of Fangs'. Clear the Vaults chain, then hand in to Lady Liadrin.",
    note="Inside the Vaults: 'Into the Vaults', 'One Coin Too Many', 'The Altar of Corrosion' and 'A Toxic Tour'. Follow the campaign quest in your log.",
    pts={{C, 57.3, 48.6, "Lady Liadrin: hand in 'Altar of Fangs'."}}, q=93417, after=92937, afterName="'Awakened Evil'"}
add{id="cmp_wounds", stop="coiled", kind="chain", name="Campaign: Nature of Her Wounds", tldr="Lady Liadrin: 'Nature of Her Wounds'. Place, then destroy the Fang of Ula'tek next to her. Opens Somethin' Bad Inside.",
    pts={{C, 57.35, 48.62, "Fang of Ula'tek, then Zul'jarra."}}, q=93419, after=93417, afterName="'Altar of Fangs'"}
-- Tokka's Crew opens with three quests you can do at any reputation
-- (96110, 98343, 96111); the finale waits for Venom Trawler. Until then the
-- Tokka dailies (Data.lua) are what raise it.
add{id="sn_2a", stop="coiled", kind="quest", name="Tokka's Crew (first quests)", tldr="Captain Tokka: 'Venom Fishing' quests up to the third one. The rest needs more Tokka reputation.",
    pts={{C, 57.2, 48.6}}, ach=SNAKE, q=96111, after=SIN[1], afterName=SIN[2]}
for _, t in ipairs(T) do
    if t.id == "sn_2" then -- the finale
        t.after, t.afterName = {SIN[1], 96111}, "the first Tokka quests"
        t.friend = {2773, 4, "Venom Trawler"}
    end
end
add{id="sn_medjai", stop="vaults", kind="quest", name="The Honored Med'jai", tldr="Vaults storyline: gem -> Me'si -> Thaze'ala's statue.",
    note="Then 'Worthy of the Past' (blue orbs from 5 Soulcoiler Revenants), 'The Unremembered', 'An Ancient Foe' (High Priest Jin'tal), 'A Worthy Vigil' back to Me'si.",
    pts={
        {2509, 48.0, 51.8, "Pick up the Faintly Glowing Gem: 'The Med'jai Medallion'."},
        {2509, 48.9, 64.2, "Bring it to Me'si."},
        {2509, 38.4, 34.4, "Wake Thaze'ala's statue, then follow the storyline."},
    }, ach=SNAKE, crit="The Honored Med'jai"}

-- Altar of Blessings: The Penitent Troll (criteria = Loa name)
local TROLL = 62120
add{id="pt_filo", stop="zulaman", kind="quest", name="Loa: Filo", tldr="Witherbark Bluffs: start 'A Quiet Walk Interrupted' (Filo storyline).",
    pts={{Z, 38.7, 23.8}}, ach=TROLL, crit="Filo"}
add{id="pt_shadra", stop="zulaman", kind="quest", name="Loa: Shadra", tldr="Witherbark Bluffs: start 'Far from the Hinterlands' (needs a Maisara Caverns run; follower mode works).",
    pts={{Z, 38.7, 23.8}}, ach=TROLL, crit="Shadra"}
add{id="pt_dundun", stop="zulaman", kind="gated", name="Loa: Dundun", tldr="Buy the Idol of Abundance from Chel the Chip (1,600 Unalloyed Abundance).",
    pts={{Z, 45.1, 67.6}}, ach=TROLL, crit="Dundun"}
add{id="pt_kulzi", stop="zulaman", kind="quest", name="Loa: Kulzi", tldr="Amani'zar Village: start 'Loa Disturbance' (Kulzi storyline).", ach=TROLL, crit="Kulzi"}
add{id="pt_wilama", stop="zulaman", kind="gated", name="Loa: Wila'ma", tldr="Reach Renown 8 with the Amani Tribe (unlocks automatically).", ach=TROLL, crit="Wila'ma"}
add{id="pt_motamra", stop="zulaman", kind="gated", name="Loa: Mot'amra", tldr="Loot the Idol of Pestilence from the end chest of the Twilight Crypts delve.", ach=TROLL, crit="Mot'amra"}
add{id="pt_puul", stop="zulaman", kind="grind", name="Loa: Puul", tldr="Fish open water in any Midnight zone for the Idol of Peril (~0.8% per cast).", ach=TROLL, crit="Puul"}
add{id="pt_oe", stop="zulaman", kind="gated", name="Loa: Oe", tldr="Kill the world boss Cragpine and loot the Idol of Growth (quest item), then use it.", ach=TROLL, crit="Oe"}
-- routing Sacred Buffet Devotee (Alt-click) brings in the loa you still need
for _, t in ipairs(T) do if t.ach == TROLL then t.alsoFor = 62121 end end

-- Arcantina (map 2541). Enter with the Personal Key to the Arcantina toy, or the portal in Wayfarer's Rest (Silvermoon).
local ARC = 2541
add{id="ar_spear", stop="arcantina", kind="collect", name="Display: Scarred Spear", tldr="Get the Scarred Spear in Hellfire Ramparts (left of the path to the 2nd boss), place it here.",
    pts={{ARC, 67.0, 52.6, "Place it on the bench under the tiki masks (right side room)."}}, ach=61083, crit="Scarred Spear", partial=true}
add{id="ar_banner", stop="arcantina", kind="collect", name="Display: Ebon Banner", tldr="Get the Ebon Banner in Icecrown Citadel (left side of Lady Deathwhisper's room), place it here.",
    pts={{ARC, 39.67, 49.7, "Place it above the barrels in the center room."}}, ach=61083, crit="Ebon Banner", partial=true}
add{id="ar_lantern", stop="roots", kind="collect", name="Display: Corrupted Lantern", tldr="Broken Shore: take the Corrupted Lantern on the floor (don't enter the portal), then place it in the Arcantina's right side room.",
    pts={{646, 48.86, 55.23, "Pick up the Corrupted Lantern."}}, ach=61083, crit="Corrupted Lantern", partial=true}
add{id="ar_scroll", stop="arcantina", kind="collect", name="Display: Ancient Zandalari Scroll", tldr="Throne of Thunder: the quest item drops from the 3rd boss (council). Place it in the hallway left of the main room.",
    ach=61083, crit="Zandalari Scroll", partial=true}
add{id="ar_toysword", stop="arcantina", kind="chain", name="Display: Wooden Toy Sword", tldr="Shattrath orphanage -> Arcantina pillar.",
    pts={
        {111, 74.2, 52.6, "Shattrath: take the Wooden Toy Sword under the blue canopy south of the orphanage."},
        {ARC, 56.2, 60.3, "Place it on the main-room pillar near Wrathion."},
    }, ach=63620, crit="Toy Sword"}
add{id="ar_brewlantern", stop="arcantina", kind="collect", name="Display: Stormstout Brewery Lantern", tldr="Stormstout Brewery: after Ook-Ook, take the lantern above his exit doorway. Place it above the eastern-room doorway.",
    pts={{ARC, 63.0, 45.1, "Place the Stormstout Brewery Lantern above the doorway."}}, ach=63620, crit="Lantern"}
add{id="ar_orphans", stop="roots", kind="chain", name="New Friends: Hope for the Orphans", tldr="Accept 'Hope for the Orphans' from Vanessa VanCleef first, then find 3 hidden orphans in Shattrath.",
    note="Talk to the orphan to start hide-and-seek. Return to Vanessa in the Arcantina. The visiting pair changes weekly.",
    pts={
        {111, 69.7, 16.4, "Find a hidden orphan."},
        {111, 62.4, 62.1, "Find the orphan behind the tree."},
        {111, 58.6, 45.8, "Find the orphan behind the hay near Riha (Terrace of Light)."},
    }, free={1, 3}, ach=63619, crit="Vanessa", partial=true}
add{id="ar_chen", stop="arcantina", kind="quest", name="New Friends: Moments in a Mug", tldr="Chen Stormstout's quest: take Khadgar's portal, collect 6 Stormstout Ingredients in Stormstout Brewery (before the 1st boss).",
    ach=63619, crit="Chen", partial=true}

-- Delves: Sturdy Chests (coordinates are inside the delve map)
local chests = {
    {2535, 61863, "Atal'Aman", {{48.34, 50.51, 94014}, {53.06, 57.95, 94000}, {53.00, 65.34, 94038}}},
    {2545, 61893, "Parhelion Plaza", {{9.63, 50.31, 94019}, {22.44, 61.08, 94015}, {41.16, 86.79, 94033}}},
    {2506, 61900, "Shadowguard Point", {{41.80, 53.75, 94017}, {58.26, 41.51, 94025}, {58.63, 60.52, 94044}}},
}
for _, d in ipairs(chests) do
    for i, c in ipairs(d[4]) do
        add{id="dv_" .. c[3], stop="delves", kind="treasure", name=d[3] .. " Sturdy Chest #" .. i,
            tldr="Inside the " .. d[3] .. " delve: open Sturdy Chest #" .. i .. ".",
            note="Leave No Treasure Unfound. Only routable while you're inside the delve.",
            pts={{d[1], c[1], c[2]}}, ach=d[2], q=c[3], indoor=true}
    end
end

-- Abyss Anglers hub (Zul'Aman island)
add{id="aa_hub", stop="zulaman", kind="grind", name="Abyss Anglers dive", tldr="Depthdiver Jeju: 'Suit up for a dive'. Harpoon fish, swim through schools, collect relics.",
    note="Oxygen vents at 67,26 (seabed) and 65,18 (ravine). Mythic Champion of Pahk near 65,25. Buy upgrades from Jeju; Tu'nakit sells the Idol and Ka'bubb.",
    pts={{Z, 68.2, 20.0}}, ach=62217, partial=true, route=false}

-------------------------------------------------------------------------------
-- How-to notes for achievements that are activities (shown in the checklist)
-------------------------------------------------------------------------------
ns.AchNotes = {
    [60891] = "Extra storyline 'The Crimson Rogue' (Zygor: Leveling > Midnight > Extra Storylines).",
    [63519] = "Finish 'The Promise of Tomorrow' campaign (Zygor has a guide).",
    [42278] = "Legends of the Haranir side questline: The Listener -> In the Name of the Goddess -> A Legend to Know -> The Empty Cradle. Weekly-gated (7+ resets).",
    [61942] = "Create a NEW Haranir character and level it to 50 (boosts may not count).",
    [62105] = "Voidstorm world quest 'Precision Excision' with zero missed shots: aim at the target's feet (shots arc). One try per WQ cycle.",
    [62385] = "Fully unlock the Voidstorm Research Console: weekly quest from Void Researcher Anomander gives Uncontaminated Void Samples. Unlocking 'Wings of the Void' awards it.",
    [61912] = "Stormarion Assault (Voidstorm tower defense): build one of each defense type with Stormarion Cores. Shadowtrade Mercenary needs Singularity renown 11.",
    [61081] = "Buy Toasting Brew from Bartender Bob (Arcantina) and toast every race. Toasting yourself counts, so alts and trial characters work.",
    [61082] = "Do every visiting pair's quest in the Arcantina, with bonus objectives. Visitors rotate weekly (5+ resets).",
    [61083] = "Retrieve and display 11 relics in the Arcantina (relic quests rotate).",
    [63619] = "Complete Chen's 'Moments in a Mug' and Vanessa's 'Hope for the Orphans'.",
    [63620] = "Display the Stormstout Brewery Lantern and the Wooden Toy Sword.",
    [63435] = "Level Valeera to 80: run Bountiful delves and grab Mislaid Curiosities.",
    [61725] = "Parhelion Plaza: complete each story variant (rotates weekly). Entrance at 48, 42, take the stairs down.",
    [61901] = "Open every Sturdy Chest in every Midnight delve (VAchieve routes the chests inside each delve).",
    [42283] = "Earn all four 'Artisan of ...' Abundance achievements.",
    [61681] = "Reach 1,000,000 lifetime Abundance (keep doing Abundant Harvest runs).",
    [61937] = "250,000 Abundance at Watha'nan Crypts (Eversong 56.7, 65.8).",
    [61938] = "250,000 Abundance at Loaknit Den (Zul'Aman 31.6, 26.3).",
    [61939] = "250,000 Abundance at Floaret Grotto (Harandar 66.1, 61.7).",
    [61940] = "250,000 Abundance at the Abundant Voidburrow (Voidstorm 38.9, 53.3).",
    [62266] = "10,000,000 lifetime Abundance in the Voidstorm scenario: big raid group, stand in the middle ring.",
    [62268] = "Harvest an Artisan node during an event with a matching profession at 25+ (Cooking in Loaknit Den is easiest).",
    [62324] = "Score in all 5 categories in one event (needs a Shard of Dundun and a matching profession at 25).",
    [62325] = "Trigger the Treasure Dundun bonus at all 4 caves (fill the bar to 10k in a busy run).",
    [62326] = "Trigger the Golden Glow bonus at all 4 caves.",
    [62329] = "Trigger the Runaways bonus at all 4 caves.",
    [62330] = "Trigger the Gigantic Harvest bonus at all 4 caves.",
    [62331] = "Trigger the Rain of Abundance bonus at all 4 caves.",
    [62332] = "Earn all five bonus achievements at all four caves.",
    [62333] = "10,000 Materials Harvested in one event (Zul'Aman mammoth loop with a group).",
    [62336] = "10,000 Materials Contributed in one event: pick up dropped orbs and deposit them.",
    [62337] = "10,000 Basic Nodes in one event (~25 nodes; Floaret Grotto buds need no profession).",
    [62338] = "10,000 Artisan Nodes in one event (4 Artisan nodes matching your profession).",
    [62340] = "10,000 Large Orbs in one event (40-player raid in Harandar or Eversong).",
    [62341] = "Every Abundance achievement (currently reported as possibly unobtainable).",
    [62118] = "Catch 25 bubble fish, buy Finnow Chum, then Plecofin Bait from Jeju.",
    [62119] = "Catch 50 bubble fish, then buy Murkskimmer Meat from Jeju.",
    [62209] = "Harpoon 500 fish, buy Depth Grease, then Pahk Trench Fins.",
    [62211] = "Catch the 8 named species, then buy the Used Tank and Fathom-Tested Tank.",
    [62212] = "Catch the 6 deep species, then buy Nalorakk's Breath Tank.",
    [62213] = "Discover 50 Sunken Relics, then buy the Shallows Net.",
    [62214] = "Collect 10 Ancient Relics (needs Pressurized Eyeglass), then buy the Triple-Thread Net.",
    [62217] = "Finish the ten intro Abyss Anglers achievements, then buy the Idol from Tu'nakit.",
    [62221] = "Swim through 25 schools in ONE dive (start near 72,18, head to the ravine at 65,19).",
    [62271] = "Harpoon 100 fish across dives.",
    [62272] = "250,000 total dive score.",
    [62342] = "Capture a Mythic creature 3 times (Champion of Pahk near 65,25).",
    [62343] = "Capture a Mythic creature 6 times (Champion of Pahk near 65,25).",
    [62761] = "1,000,000 total dive score.",
    [62762] = "Swim through 250 schools across dives.",
    [62763] = "Collect 250 relics across dives.",
    [62772] = "Collect 100 fish from Abyss Bubbles.",
    [62773] = "Trench Berserker + Top of the Class + Vintage Collector + Now That's Anglin'.",
    [62775] = "With nets: Barbed Crawler and Thorny Seahorse (Shallows), Deep Whelk and Bilejelly (Triple-Thread).",
    [62776] = "One fish of each rarity. Epic: Sightless Skipper ~64.3, 17.9. Legendary: Gemscale Nymph ~63.7, 16.7.",
    [62777] = "Buy all twelve upgrades from Jeju.",
    [62778] = "Catch an Epic fish from an Abyss Bubble (after Murkskimmer Meat).",
    [62832] = "A dive where every point is Mythic: go straight to Champion of Pahk (~65,25), capture, stop.",
}

-------------------------------------------------------------------------------
-- RITUAL SITES / VOID ASSAULTS / PREY (researched 29 Nov 2026: Warcraft Wiki,
-- Reins of Pain). Activities, so most steps stay in Ongoing until you add them.
-------------------------------------------------------------------------------
local SM = "Silvermoon City" -- resolved to a map ID in game
local E = 2395

-- Ritual Sites
add{id="rs_unlock", stop="eversong", kind="gated", name="Ritual Sites: unlock", tldr="Silvermoon Bazaar (upper level): Lady Darkglen - 'Ritual Interest' then 'Ritual Problems'.",
    note="Needs level 90 plus 'Ranger Captain's Summons' and 'Void Strike'. Ranger Captain Lilatha is next to her (48.2, 49.6).",
    pts={{SM, 47.74, 49.76}}, ach=62622, partial=true, route=false}
add{id="rs_dagger", stop="eversong", kind="event", name="Ritual Site: Daggerspine Point", tldr="Use the Curious Obelisk (only when it's the active site). Pick Tier and challenges.",
    note="Challenge: Tier 3 + 8 challenges. Extreme: Tier 5 + 8. Rogue: Tier 5 + 8 with NO party. Watch: Tier 4 + 2, party of 3+. Team: Tier 4 + 8, party of 3+.",
    pts={{E, 34.9, 65.4}}, ach=62527, partial=true, route=false}
add{id="rs_throne", stop="zulaman", kind="event", name="Ritual Site: Broken Throne", tldr="Use the Curious Obelisk (only when it's the active site). Pick Tier and challenges.",
    note="Challenge: Tier 3 + 8 challenges. Extreme: Tier 5 + 8. Rogue: Tier 5 + 8 with NO party. Watch: Tier 4 + 2, party of 3+. Team: Tier 4 + 8, party of 3+.",
    pts={{Z, 29.7, 78.2}}, ach=62524, partial=true, route=false}

-- Void Assaults / Showdowns
add{id="va_maella", stop="eversong", kind="gated", name="Showdowns: unlock", tldr="Silvermoon: Riftblade Maella - 'The Time to Strike' chain, ending 'To the Voidstorm and Beyond!'.",
    pts={{SM, 47.6, 51.0}}, ach=62873, partial=true, route=false}
add{id="va_portal", stop="voidstorm", kind="event", name="Greater Void Portal (Val / Naigtal)", tldr="Enter the Greater Void Portal. Pick Heroic in its menu for Heroic achievements (re-confirm each entry).",
    note="Val and Naigtal alternate weekly. No flying there: 'Prepared for a Showdown' unlocks mushrooms, grappler, translocators and portal bridges.",
    pts={{2405, 51.4, 71.3}}, ach=63264, partial=true, route=false}
add{id="va_bridges", stop="val", kind="chain", name="Spatial Reasoning: portal bridges", tldr="Activate the four Portal Bridges in Val.",
    pts={
        {2599, 60.76, 16.35, "Portal Bridge 1."},
        {2599, 64.44, 69.42, "Portal Bridge 2."},
        {2599, 46.70, 71.46, "Portal Bridge 3."},
        {2599, 30.50, 68.21, "Portal Bridge 4."},
    }, free={1, 4}, ach=63384, crit="Spatial Reasoning"}
local naig = {"Manaforge Reconnaissance", "Pilfered Technology", "A Cryptic Mystery"}
for i, ch in ipairs(naig) do
    add{id="va_naig" .. i, stop="naigtal", kind="quest", name="Naigtal: " .. ch, tldr="Archmage Y'mera: do the '" .. ch .. "' chapter.",
        note="A Hal'hadar Walks into a Swamp. The Vilaldoun crypt step (27.9, 50.0) is a fight.",
        pts={{2600, 47.74, 81.99}}, ach=63385, crit=ch}
end
add{id="va_pertinax", stop="val", kind="event", name="World boss: Imperator Pertinax", tldr="HEROIC GROUP, Val week: portal to the Void Acropolis, kill Imperator Pertinax.",
    pts={{2599, 49.60, 96.99}}, ach=62909, crit="Pertinax", route=false}
add{id="va_lethir", stop="naigtal", kind="event", name="World boss: Nexus-Captain Leth'ir", tldr="HEROIC GROUP, Naigtal week: Command Point Primos, kill Nexus-Captain Leth'ir.",
    pts={{2600, 77.0, 70.0}}, ach=62909, crit="Leth'ir", route=false}

-- Prey
add{id="py_sanctum", stop="eversong", kind="grind", name="Prey: Hunt Table", tldr="Astalor's Sanctum: pick a target and difficulty at the Hunt Table (Hard/Nightmare are solo).",
    note="Magister Astalor Bloodsworn. Random Hunts unlock at Journey rank 2, Preferential Killing at rank 10.",
    pts={{SM, 55.0, 63.4}}, ach=42703, partial=true, route=false}
add{id="py_scratch", stop="eversong", kind="chain", name="'Tis But A Scratch", tldr="Pet Lord Viscera (Cat Scratch, 30 min), then kill a NIGHTMARE Prey target before it wears off.",
    note="Start a Nightmare hunt (not random/weekly), kill the boss within 30 minutes, leave via a portal to your capital, hand in.",
    pts={
        {SM, 56.01, 64.49, "Pet Lord Viscera for the Cat Scratch debuff."},
        {SM, 55.0, 63.4, "Pick a Nightmare target at the Hunt Table and go kill it within 30 minutes."},
    }, ach=62403, route=false}
add{id="py_ralkala", stop="coiled", kind="grind", name="Ral'kala (Nine, Ten, Never Sleep Again)", tldr="Talk to the Image of Astalor to unlock Curse of the Isle, then summon Ral'kala at Haunted Braziers (50 kills).",
    note="Needs a Coiled Isle Nightmare hunt or Curse of the Isle active. Pool Ossified Relics with a group.",
    pts={{C, 58.22, 48.70}}, ach=63454, route=false}

local more = {
    -- Ritual Sites
    [62562] = "Meta: Ritual Sites 320 (a Tier 3 run), unlock all 8 challenges, and Ritual Renown 8.",
    [62941] = "Tier 6 with all 8 challenges on BOTH Broken Throne and Daggerspine Point. Becomes a Feat of Strength when Midnight ends.",
    [63182] = "Six Tier 6 studies from Lady Darkglen, one at a time (two Tier 6 runs each with the named challenges, 6+ challenges).",
    [62533] = "Complete any Ritual Site with 8 challenges (Tier 3 is enough).",
    [62543] = "Tier 3+ Ritual Site with the Patrols challenge on.",
    [62551] = "Tier 5, 4+ challenges including Patrols.",
    [62558] = "Tier 5 with Patrols: kill 3+ roaming elite patrols in one run (pull them away from packs).",
    [62561] = "Tier 5, 4+ challenges incl. Reinforced: kill MORE than 50 enemies in one run.",
    [62524] = "Broken Throne (Zul'Aman 29.7, 78.2): Tier 3 with all 8 challenges.",
    [62525] = "Broken Throne: Tier 5 with all 8 challenges.",
    [62534] = "Broken Throne: Tier 5 with all 8 challenges, NOT in a party.",
    [62536] = "GROUP of 3+: Broken Throne Tier 4 with 2+ challenges.",
    [62537] = "GROUP of 3+: Broken Throne Tier 4 with all 8 challenges.",
    [62527] = "Daggerspine Point (Eversong 34.9, 65.4): Tier 3 with all 8 challenges.",
    [62528] = "Daggerspine Point: Tier 5 with all 8 challenges.",
    [62535] = "Daggerspine Point: Tier 5 with all 8 challenges, NOT in a party.",
    [62538] = "GROUP of 3+: Daggerspine Point Tier 4 with 2+ challenges.",
    [62539] = "GROUP of 3+: Daggerspine Point Tier 4 with all 8 challenges.",
    [62622] = "Ritual Sites renown 8: repeat any tier you clear quickly (Ritual Site Reports give renown).",
    -- Void Assaults
    [62563] = "Meta: the Void Strike achievements (Eradicators, Cosmic Exterminator, ...).",
    [62873] = "Val meta: Into the Stars, Prepared for a Showdown, Frosty Domanaar Politics, Climate Strange, Slugger and Success in Val.",
    [62874] = "Naigtal meta: Hal'hadar storyline, Climate Strange, Slugger and Success in Naigtal.",
    [63264] = "Heroic meta: Worlds Ahead, Pain of Command, both Heroic Climate Strange, Heroic Slugger, Power Creep.",
    [62518] = "Kill 100 Apex-Corrupted wildlife during Void Rift strikes (Bitter Bark in Zul'Aman; Tranquil Repose / Sunstrider Isle in Eversong).",
    [62569] = "Trade 100 Dark Particles for a Field Accolade Pouch (Maren Silverwing / Triam Dawnsetter, Silvermoon Bazaar), then do the 4 drop-started chains.",
    [62570] = "Kill 15 advanced-corruption Void Ritual bosses (Springclaw/Croaker in Eversong weeks, Grizzly in Zul'Aman).",
    [62571] = "Rescue 50 Forces of Azeroth (Stillwhisper Pond in Eversong, Spiritpaw prisons in Zul'Aman's Rage Machines).",
    [62572] = "Zul'Aman Battery Rush: throw 50 batteries at Siphoning Pylons (don't mount while carrying).",
    [63349] = "Val world quest 'Until it is Done': drive the Ultradon Slayer and kill 100 enemies.",
    [62508] = "25 Void Strikes in Eversong Woods.",
    [62509] = "50 Void Strikes in Eversong Woods.",
    [62511] = "25 Void Strikes in Zul'Aman.",
    [62512] = "50 Void Strikes in Zul'Aman.",
    [63384] = "Seven travel unlocks across Val and Naigtal (portal bridges, mushrooms, Aerospores, Grappler, translocator...).",
    [63385] = "Naigtal storyline from Archmage Y'mera (47.7, 82.0): three chapters.",
    [63386] = "Val storyline: Victory Within Hindsight, A Shot at the Dark, Umbral Title Bout (via the Glacial Reservoir portal).",
    [62887] = "Any 15 of the 26 Heroic world quests in Val/Naigtal (solo or party; NOT in a raid).",
    [62882] = "8 different Naigtal world quests (Flying Debris: 12 Remote Detonators near 54.7, 38.8).",
    [63348] = "Kill 15 different rares on Heroic in Val/Naigtal (VAchieve routes the rares).",
    [62883] = "Kill 6 different Naigtal rares (VAchieve routes them during Naigtal week).",
    [62909] = "HEROIC GROUP: Pertinax (Val week) and Leth'ir (Naigtal week).",
    [62903] = "Val: clear 5 storms (kill 8 Rampaging Ice Elementals per storm).",
    [62917] = "Val Heroic: clear 5 storms.",
    [62904] = "Naigtal: clear 5 Spore Storms (destroy 10 Spore-Spewing Shrooms each).",
    [62919] = "Naigtal Heroic: clear 5 Spore Storms.",
    -- Prey
    [62351] = "Meta: Gotta Hunt Them All, 100 Nightmare fish, 100 trap interactions, 50 ripostes, 100 Nightmare cooks, hunt in all four zones, 100 ambushes.",
    [62383] = "Kill each of the 30 named Prey targets on any difficulty.",
    [63642] = "Hard/Nightmare with Toxic Snare: survive 100 barrages (keep moving off the circles).",
    [63643] = "Hard/Nightmare with Pack Ambush: kill 150 Pack Scouts.",
    [63644] = "Hard/Nightmare with exploding corpse snakes: kill 200 Venom-Bloated Pythons.",
    [62142] = "50 ripostes: when an ambush flees into red smoke, walk into it within 60s.",
    [62136] = "War Mode: kill 50 players during a Nightmare hunt (Slayer's Rise during a Voidstorm).",
    [42701] = "All 30 targets on Normal (higher difficulties don't count).",
    [42702] = "All 30 targets on Hard (also gives Normal III).",
    [62156] = "Hard: kill Jo'zolo the Breaker or Zadu, Fist of Nalorakk.",
    [62162] = "Hard: kill Executor Kaenius or Imperator Enigmalia.",
    [62165] = "Hard: kill Thornspeaker Edgath or Thorn-Witch Liset.",
    [42703] = "All 30 targets on Nightmare (also gives Hard and Normal III).",
    [62177] = "Nightmare: kill Petyoll the Razorleaf or Lamyne of the Undercroft.",
    [62183] = "Nightmare: kill Thornspeaker Edgath or Thorn-Witch Liset.",
    [63454] = "Kill Ral'kala 50 times with Curse of the Isle / Coiled Isle Nightmare hunt active.",
    [62403] = "Pet Lord Viscera, then kill a Nightmare target within 30 minutes and hand in.",
}
for id, note in pairs(more) do ns.AchNotes[id] = note end

-------------------------------------------------------------------------------
-- LOREWALKING (Expansions > Lorewalking). Li Li Stormstout (formerly
-- Lorewalker Cho) tells each story; the achievement = finish the campaign.
-- Coordinates: Zygor's Midnight Lorewalking guide. ptsHorde swaps in at login.
-------------------------------------------------------------------------------
local SW, OG, DG = 84, 85, 2339
local LILI_A = {SW, 64.22, 16.12, "Talk to Li Li Stormstout: '(Lorewalking) What stories can you tell me?'"}
local LILI_H = {OG, 54.27, 56.55, "Talk to Li Li Stormstout: '(Lorewalking) What stories can you tell me?'"}
local LORE_NOTE = "One story at a time: starting a different story resets the one in progress, and other quests pause while you're Lorewalking. 'Ask a Question' (under the minimap) pauses or exits."
local stories = {
    {42187, "Ethereal Wisdom", "Pick 'Tell me about the Protectorate.' Chapters: The Protectorate -> Locus-Walker -> The Brokers.",
        {DG, 49.65, 31.53, "Dornogal: talk to Lorewalker Cho, pick 'Tell me about the Protectorate.'"},
        {OG, 54.25, 56.60, "Talk to Lorewalker Cho, pick 'Tell me about the Protectorate.'"},
        "Reward decor comes from Lali the Assistant in the Vale of Eternal Blossoms afterwards."},
    {61467, "The Elves of Quel'Thalas", "Pick 'Tell me about the Blood Elves.' Chapters: Children of the Blood -> Children of the Void.",
        nil, nil,
        "If the last quest doesn't award it, turn it in to Lorewalker Cho in Dornogal. If Lady Liadrin is missing in the Void Elf part, leave and talk to Cho in Dornogal; if the exit portal is missing, go to Stormwind first."},
    {61442, "The Loa", "Pick The Loa. Chapters: The Loa of Kings -> Death of the Drakkari Loa -> The Blood Loa -> The Hash'ey.",
        nil, nil,
        "Use the Whisker of Har'koa on the cursed panthers near the altar. In The Hash'ey, 'Travel with Lukou' reaches the pillars; destroy four Tzadah's Empowerment totems."},
    {63604, "Tyr", "Pick Tyr's story (new in 12.1.7).", nil, nil, "Brand-new story: no community guide yet. VAchieve shows its criteria as you go."},
    {63691, "Thrall", "Pick Thrall's story (new in 12.1.7).", nil, nil, "Brand-new story: no community guide yet. VAchieve shows its criteria as you go."},
    {63710, "Titans", "Pick the Titans story (new in 12.1.7).", nil, nil, "Brand-new story (about ten steps). VAchieve shows its criteria as you go."},
    {63712, "Jaina", "Pick Jaina's story (new in 12.1.7).", nil, nil, "Brand-new story: no community guide yet. VAchieve shows its criteria as you go."},
}
for _, s in ipairs(stories) do
    add{id="lw_" .. s[1], stop="lorewalking", kind="quest", name="Lorewalking: " .. s[2], tldr=s[3],
        note=(s[6] and (s[6] .. " ") or "") .. LORE_NOTE,
        pts={s[4] or LILI_A}, ptsHorde={s[5] or LILI_H}, ach=s[1]}
end
ns.AchNotes[42187] = "Lorewalker Cho in Dornogal: 'Tell me about the Protectorate.' Then Locus-Walker and The Brokers."
ns.AchNotes[61467] = "Li Li: 'Tell me about the Blood Elves.' Children of the Blood, then Children of the Void."
ns.AchNotes[61442] = "Li Li: The Loa. Four chapters ending with The Hash'ey."
ns.AchNotes[63604] = "Li Li Stormstout (Stormwind, Orgrimmar, Silvermoon or Dornogal): Tyr's story."
ns.AchNotes[63691] = "Li Li Stormstout: Thrall's story."
ns.AchNotes[63710] = "Li Li Stormstout: the Titans story."
ns.AchNotes[63712] = "Li Li Stormstout: Jaina's story."

-- Missing achievements per area that aren't routable steps (checklist rows)
local function stopAchs(key, list)
    for _, s in ipairs(ns.Stops) do if s.key == key then s.achs = list end end
end
stopAchs("harandar", {42278, 61942})
stopAchs("voidstorm", {62105, 62385, 61912})
stopAchs("arcantina", {61081, 61082, 61083, 63619, 63620})
stopAchs("delves", {61906, 61741, 61720, 61721, 62206, 61711, 61712, 61713, 61714, 61715, 61716, 61725, 61901, 63435})
stopAchs("features", {
    -- campaign / metas
    60891, 63519, 62386, 61453, 62260, 62256, 63630,
    -- Abundance
    42283, 61681, 61937, 61938, 61939, 61940, 62266, 62268, 62324, 62325, 62326, 62329, 62330, 62331,
    62332, 62333, 62336, 62337, 62338, 62340, 62341,
    -- Abyss Anglers
    62118, 62119, 62209, 62211, 62212, 62213, 62214, 62217, 62221, 62271, 62272, 62342, 62343, 62761,
    62762, 62763, 62772, 62773, 62775, 62776, 62777, 62778, 62832,
    -- Ritual Sites
    62562, 62941, 63182, 62533, 62543, 62551, 62558, 62561, 62524, 62525, 62534, 62536, 62537,
    62527, 62528, 62535, 62538, 62539, 62622,
    -- Void Assaults
    62563, 62873, 62874, 63264, 62518, 62569, 62570, 62571, 62572, 63349, 62508, 62509, 62511, 62512,
    63384, 63385, 63386, 62887, 62882, 63348, 62883, 62909, 62903, 62917, 62904, 62919,
    -- Prey
    62351, 62383, 63642, 63643, 63644, 62142, 62136, 42701, 42702, 62156, 62162, 62165, 42703,
    62177, 62183, 63454, 62403,
})

-------------------------------------------------------------------------------
-- MORE ROUTABLE MIDNIGHT ACHIEVEMENTS (researched 7 Dec 2026: Wowhead
-- comments, AllTheThings, HandyNotes_Midnight). Before this, Alt-clicking
-- these in the achievement window had nothing to route.
-------------------------------------------------------------------------------
do
    local E, SMC, ZA, H, VS, CI = 2395, 2393, 2437, 2413, 2405, 2512

    -- one step per named criteria (explore areas, runestones...)
    local function spots(prefix, stop, kind, ach, list, tldrFmt, extra)
        for i, s in ipairs(list) do
            local t = {id = prefix .. i, stop = stop, kind = kind, name = s[1],
                tldr = tldrFmt:format(s[1]), pts = {{s[2], s[3], s[4]}}, ach = ach, crit = s[5] or s[1]}
            for k, v in pairs(extra or {}) do t[k] = v end
            add(t)
        end
    end

    -- Explore <zone>: fly over each area (criteria = area name)
    local EXPLORE = "Fly over %s until the map reveals it."
    spots("ex_e", "eversong", "collect", 61855, {
        {"Amani Pass", E, 54.03, 81.16}, {"Fairbreeze Village", E, 46.57, 43.26},
        {"Sunstrider Isle", E, 42.91, 20.97}, {"Windrunner Spire", E, 36.80, 79.79},
        {"Brightwing Estate", E, 62.96, 34.32}, {"Goldenmist Village", E, 39.36, 57.14},
        {"Suncrown Village", E, 52.41, 61.87}, {"Tranquillien", E, 48.46, 63.39},
        {"Silvermoon City", SMC, 50.0, 60.0},
    }, EXPLORE)
    spots("ex_z", "zulaman", "collect", 61856, {
        {"Atal'Aman", ZA, 27.28, 24.20}, {"Temple of Akil'zon", ZA, 50.24, 76.42},
        {"Temple of Jan'alai", ZA, 49.64, 24.58}, {"Witherbark Bluffs", ZA, 38.09, 27.84},
        {"Maisara Deeps", ZA, 42.40, 44.15}, {"Amani'Zar Village", ZA, 45.63, 63.17},
        {"Temple of Halazzi", ZA, 30.90, 31.61}, {"Den of Nalorakk", ZA, 31.13, 82.34},
        {"Broken Throne", ZA, 28.48, 78.10}, {"Strait of Hexx'alor", ZA, 53.27, 54.06},
    }, EXPLORE)
    spots("ex_h", "harandar", "collect", 61520, {
        {"Har'Kuai", H, 66.38, 26.92}, {"The Den of Echoes", H, 37.27, 46.91},
        {"Fungara Village", H, 43.83, 64.29}, {"Vale of Mists", H, 61.84, 50.46},
        {"Gloom Mire", H, 51.33, 67.80}, {"Har'alnor", H, 32.50, 65.93},
        {"Blooming Lattice", H, 55.03, 29.66}, {"Har'mara", H, 36.52, 25.63},
        {"Har'athir", H, 69.90, 51.98}, {"The Den", H, 51.12, 50.82},
        {"The Grudge Pit", H, 70.60, 65.32}, {"The Blinding Bloom", H, 32.87, 76.32},
        {"The Rift of Aln", H, 61.61, 58.93},
    }, EXPLORE)
    spots("ex_v", "voidstorm", "collect", 61857, {
        {"Nexus-Point Antius", VS, 29.58, 53.58}, {"Shadowguard Point", VS, 37.75, 47.07},
        {"Howling Ridge", VS, 51.78, 70.03}, {"Nexus-Point Mid'Ar", VS, 39.82, 83.32},
        {"Obscurion Citadel", VS, 55.74, 77.01}, {"Stormarion Citadel", VS, 26.52, 67.09},
        {"The Ingress", VS, 35.87, 57.89}, {"The Voidspire", VS, 51.41, 56.06},
        {"Nexus-Point Xenas", VS, 64.00, 61.77},
        -- the listed spot on the Slayer's Rise map misleads TomTom: go north from Master's Perch
        {"Slayer's Rise", VS, 43.29, 70.29},
    }, EXPLORE)
    spots("ex_c", "coiled", "collect", 63640, {
        {"Blistering Terrace", CI, 50.56, 35.33}, {"Gate of the Eastern Fang", CI, 46.45, 61.37},
        {"Gate of the Serpent's Eye", CI, 46.68, 45.41}, {"Gnarldor Isle", CI, 63.12, 78.89},
        {"Mlurkkr Mire", CI, 66.17, 39.35}, {"The Forum", CI, 26.66, 64.45},
        {"The Serpent's Tail", CI, 52.53, 42.82}, {"The Whispering Marsh", CI, 67.58, 60.97},
        {"Tokka's Landing", CI, 58.69, 50.16}, {"Wreck of Paku's Talon", CI, 70.60, 48.80},
    }, EXPLORE)

    -- The Highest Peaks (62057): five telescopes per zone, one achievement each.
    -- The criteria have no names to match, so mark each telescope done (or
    -- click it with the arrow on it: autoInteract advances the step).
    local PEAK = "Click the purple telescope on the peak (some sit on low cliffs)."
    local peaks = {
        {62288, "eversong", E, {{42.98, 29.97}, {40.41, 10.10}, {37.41, 47.89}, {54.58, 51.01}, {50.19, 85.43}}},
        -- (another list has 18.5, 70.5 for the first Zul'Aman telescope)
        {62289, "zulaman", ZA, {{27.79, 70.01}, {53.02, 81.97}, {57.69, 21.23}, {24.63, 58.30}, {41.86, 41.64}}},
        {62290, "harandar", H, {{69.17, 46.38}, {68.16, 25.97}, {49.41, 75.92}, {69.40, 63.39}, {53.49, 58.56}}},
        {62291, "voidstorm", VS, {{39.68, 61.16}, {36.50, 44.30}, {55.46, 67.17}, {41.76, 70.22}, {37.81, 54.97}}},
    }
    for _, z in ipairs(peaks) do
        for i, p in ipairs(z[4]) do
            add{id = ("hp_%d_%d"):format(z[1], i), stop = z[2], kind = "collect", name = "Highest Peak telescope " .. i,
                tldr = PEAK, pts = {{z[3], p[1], p[2]}}, ach = z[1],
                note = "The Highest Peaks counts a zone at 5/5 only once every telescope there is clicked: if it shows 5/5 without the achievement, revisit them."}
        end
    end

    -- Runestone Rush (61961): one runestone is up at a time (it rotates)
    spots("rr_", "eversong", "event", 61961, {
        {"Elrendar River Runestone", E, 47.36, 58.64}, {"Ath'ran Runestone", E, 39.13, 56.85},
        {"Dawnstar Spire Runestone", E, 61.76, 61.72}, {"Sanctum of the Moon Runestone", E, 41.15, 73.81},
        {"Sunstrider Isle Runestone", E, 40.46, 13.59},
    }, "Defend the %s: turn in Latent Arcana to 100%%, then kill mobs / use objects until its named boss spawns and dies.",
        {route = false, note = "Only one runestone is up at a time (they rotate; look for the runestone icon on the map). Needs the Runestone Rumbles questline done first. Pairs with The Party Must Go On's weekly 'Fortify the Runestones' quest."})

    -- The Party Must Go On (62186): one faction per week at Saltheril's Haven
    add{id = "party_start", stop = "eversong", kind = "quest", name = "The Party Must Go On: invitations",
        tldr = "Silvermoon: Jonas Everdawn's quest, then Lord Saltheril's 'Party' quest at Saltheril's Haven.",
        pts = {{SMC, 45.66, 62.58, "Jonas Everdawn: pick up the first party quest."},
            {E, 42.68, 47.31, "Lord Saltheril: pick up the next quest, talk to the vendors, then come back."}},
        ach = 62186, q = 91629}
    local PARTY = "Lord Saltheril: choose %s for this week and use all three invitations on that faction's weekly quests."
    for i, f in ipairs({"Blood Knights", "Magisters", "Farstriders", "Shades of the Row"}) do
        add{id = "party_" .. i, stop = "eversong", kind = "gated", name = "Invite the " .. f, tldr = PARTY:format("the " .. f),
            pts = {{E, 42.68, 47.31}}, ach = 62186, crit = f, after = 91629, afterName = "Lord Saltheril's party quest",
            note = "One faction per week (4 weeks). Spending invitations on two factions in one week wastes the week."}
    end

    -- Zul'Aman
    add{id = "za_violent", stop = "zulaman", kind = "grind", name = "A Most Violent Loa",
        tldr = "Kill 100 Kapara and Kapara pups (anywhere in Zul'Aman; the pool by Feevra has plenty). Filo then spawns.",
        pts = {{ZA, 32.32, 22.39}}, ach = 62267,
        note = "Finish any Prey hunt first: Filo won't appear while one is active. Big Kapara can turn enraged and hit hard."}
    add{id = "za_altarkeeper", stop = "zulaman", kind = "quest", name = "Altar of Blessings: Du'gal's quest",
        tldr = "Unlock any lesser loa, then do Du'gal the Altar Keeper's quest at the Altar of Blessings.",
        pts = {{ZA, 43.2, 69.2}}, ach = 62270}
    add{id = "za_curious", stop = "zulaman", kind = "quest", name = "Amani Curious: unlock a loa",
        tldr = "Unlock any one lesser loa. Quickest: Filo's storyline ('A Quiet Walk Interrupted') at Witherbark Bluffs, or Wila'ma at Amani Tribe renown 8.",
        pts = {{ZA, 38.7, 23.8}}, ach = 62269,
        note = "Every loa and how to unlock it: route The Penitent Troll."}

    -- Harandar
    add{id = "ha_paws", stop = "harandar", kind = "event", name = "No Time to Paws",
        tldr = "World quest 'Claw Enforcement': ride the Swift Grimlynx, trample vermin to 15+ stacks of Predator's Pursuit, then finish the quest.",
        pts = {{H, 52.9, 52.3}}, ach = 61219, wq = 92085,
        note = "Do it solo: a group shares kill credit. If the buff drops, join a raid group to keep stacking without progressing the quest, then leave and finish."}
    add{id = "ha_cradle", stop = "harandar", kind = "special", name = "From The Cradle to the Grave",
        tldr = "Above The Den: fly straight up as high as you can until you're teleported.",
        pts = {{H, 51.2, 53.7}}, ach = 61860}
    add{id = "ha_strider", stop = "harandar", kind = "special", name = "\"Hold aggro, I got this\"",
        tldr = "Let the Fungal Strider (big purple giant patrolling the rivers) kill you.",
        pts = {{H, 58.4, 34.1}}, ach = 61917, note = "It patrols: also seen near 60.7, 32 and 47.8, 39.6."}

    -- Voidstorm
    add{id = "vs_lysikas", stop = "voidstorm", kind = "event", name = "Lysikas Would Be Proud",
        tldr = "World quest 'Special Assignment: Precision Excision' with zero missed shots: aim at the feet (shots arc).",
        pts = {{VS, 35.8, 70.4}}, ach = 62105, wq = 93438,
        note = "No time limit: line up with the right mouse button and follow the dotted arc. One try per world-quest cycle."}
    add{id = "vs_console", stop = "voidstorm", kind = "gated", name = "Staring Into The Void",
        tldr = "Void Researcher Anomander's weekly 'Research Console: Exploring the Void' for Uncontaminated Void Samples; spend them at the Research Console.",
        pts = {{VS, 52.6, 72.9}}, ach = 62385,
        note = "Weekly-gated. The mount reward can arrive by mail after a zone change."}
    local STORM = {VS, 26.52, 67.09}
    add{id = "vs_storm_waves", stop = "voidstorm", kind = "event", name = "A Singular Problem",
        tldr = "Stormarion Assault: hold out through all three waves.", pts = {STORM}, ach = 61913, route = false,
        note = "Wave 1 sometimes doesn't count: repeat the event if so."}
    add{id = "vs_storm_defenses", stop = "voidstorm", kind = "event", name = "Anchoring the Defense",
        tldr = "Stormarion Assault: build one of each defense (Black Eye, Light Barrier, Shock Pylon, Shadowtrade Mercenary).",
        pts = {STORM}, ach = 61912, route = false,
        note = "Shadowtrade Mercenary needs Singularity renown 11. Doesn't count inside the Sunkiller Sanctum delve."}
    add{id = "vs_storm_anchor", stop = "voidstorm", kind = "event", name = "Ninety Percent is Good Enough",
        tldr = "Stormarion Assault: finish with the Singularity Anchor at 90% health or more.", pts = {STORM}, ach = 61922, route = false}
    for _, t in ipairs(T) do
        if t.id == "vs_thrill" then
            -- the guide had no place for it: any high point works, this one is open sky
            t.pts = {{VS, 67, 67, "Fly up high; when the Hungering Presence comes, dive slightly and circle (turn + strafe) for 60s."}}
        end
    end

    -- Coiled Isle: It's Definitely Something (63382)
    add{id = "ci_mother", stop = "coiled", kind = "event", name = "It's Definitely Something",
        tldr = "During the Forum's Curse Surge (Looming Mutagenitor), get the gestation debuff and let it run out.",
        pts = {{CI, 26.6, 64.6}}, ach = 63382, poi = {CI, 8936},
        note = "Curse Surges rotate between five places every 45 min; the Forum has to be the active one (map Events tab). Holy priests: Spirit of Redemption can stop it counting."}

    -- Silvermoon: Goal! (63343)
    add{id = "sm_goal", stop = "eversong", kind = "special", name = "Goal!",
        tldr = "Equip a Tabard of Participation (Richmond sells it), kick a Kickable Practice Ball from the center into a goal. Three goals.",
        pts = {{SMC, 39.4, 59.2}}, ach = 63343, note = "The tabard must be equipped, not just transmogged. Each ball has a 1-minute cooldown."}

    -- Abundance: the per-cave bonus achievements. A cave's step only shows
    -- while its Abundant Harvest is up (caves rotate every 8 hours).
    local caves = {
        -- stop, map, x, y, areaPOI, crit index into each list below
        {"zulaman", ZA, 31.6, 26.1, 8525, "Loaknit Den"},
        {"eversong", E, 56.7, 65.8, 8528, "Watha'nan Crypts"},
        {"voidstorm", VS, 38.9, 53.4, 8526, "Abundant Voidburrow"},
        {"harandar", H, 66.2, 61.7, 8527, "Floaret Grotto"},
    }
    local function caveUp(self, t)
        if not next(self.poiActive) then return true end -- not scanned yet
        return self.poiActive[t.poi[2]] and true or false
    end
    local bonus = {
        {62325, "Treasures Aplenty", "trigger the Treasure Dundun bonus (fill the bar to 10k in a busy run)", {112531, 112530, 112533, 112532}},
        {62326, "Golden Opportunities", "trigger the Golden Glow bonus", {112535, 112534, 112537, 112536}},
        {62329, "Squash the Competition", "trigger the Runaways bonus", {112539, 112538, 112541, 112540}},
        {62330, "One Bite at a Time", "trigger the Gigantic Harvest bonus", {112543, 112542, 112545, 112544}},
        {62331, "Drops of Prosperity", "trigger the Rain of Abundance bonus", {112547, 112546, 112549, 112548}},
        {"artisan", "Artisan", "earn 250,000 Abundance here (lifetime)", {111422, 111421, 111424, 111423}},
    }
    local ARTISAN = {61938, 61937, 61940, 61939} -- Loaknit, Mausoloa, Loanite, Floaret
    for ci, c in ipairs(caves) do
        for _, b in ipairs(bonus) do
            local ach = b[1] == "artisan" and ARTISAN[ci] or b[1]
            add{id = ("ab_%s_%d"):format(tostring(b[1]), ci), stop = c[1], kind = b[1] == "artisan" and "grind" or "event",
                name = ("%s: %s"):format(b[2], c[6]), tldr = ("Abundant Harvest at %s: %s."):format(c[6], b[3]),
                pts = {{c[2], c[3], c[4]}}, ach = ach, crit = b[4][ci], poi = {c[2], c[5]}, gate = caveUp,
                note = "Only while this cave's Abundant Harvest is up (rotates every 8 hours)."}
        end
        -- one-event achievements: any active cave works
        for _, a in ipairs({
            {62268, "Professionals Only", "harvest an Artisan node with a matching profession at 25+ (Cooking in Loaknit Den is easiest)"},
            {62324, "Loa of all Trades", "score in all 5 categories in one event (needs a Shard of Dundun and a matching profession at 25)"},
            {62333, "Harvester", "10,000 Materials Harvested in one event"},
            {62336, "Contributor", "10,000 Materials Contributed in one event (pick up dropped orbs and deposit them)"},
            {62337, "Professional", "10,000 from Basic Nodes in one event (~25 nodes)"},
            {62338, "Artisan", "10,000 from Artisan Nodes in one event (4 nodes matching your profession)"},
            {62340, "Investor", "10,000 from Large Orbs in one event (a big group helps)"},
        }) do
            add{id = ("ab_%d_%d"):format(a[1], ci), stop = c[1], kind = "event", name = ("%s: %s"):format(a[2], c[6]),
                tldr = ("Abundant Harvest at %s: %s."):format(c[6], a[3]), pts = {{c[2], c[3], c[4]}}, ach = a[1],
                poi = {c[2], c[5]}, gate = caveUp, note = "Any cave counts; this one shows while its Abundant Harvest is up."}
        end
    end
end
