-------------------------------------------------------------------------------
-- VAchieve route data
-- Source: "Varuz's missing achievements" route guide (Icy Veins / Wowhead /
-- Method), cross-checked against HandyNotes_Midnight node data for exact
-- coordinates, achievement criteria IDs and completion quest IDs.
--
-- Task fields
--   id      unique key                     stop   stop key (see Stops)
--   kind    rare|treasure|lore|moth|chain|event|grind|gated|special
--   name    short name                     tldr   one-line "do this" text
--   note    extra detail (optional)
--   pts     { {mapID, x, y, "what to do at this point"}, ... } in order
--   free    {a, b}  points a..b may be visited in any order (router solves it)
--   ach     achievement ID or exact name   crit   criteria ID / name / list
--   q       hidden completion quest ID (most reliable auto-detect)
--   poi     {mapID, areaPoiID}  task is only doable while this POI is active
--   vig     vignette name that means "it's up right now"
--   indoor  cave/building: no flying for the last leg
--   route   false = not auto-routed (lives in the Ongoing tab until included)
--   renown  {factionID, level} required before it can be done
-------------------------------------------------------------------------------
local _, varuz = ...
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

ns.Stops = {
    {
        key = "coiled", name = "Coiled Isle", short = "Coiled Isle",
        maps = {2512, 2642}, hub = {2512, 59.4, 49.5},
        cats = {"The Coiled Isle"},
        color = {0.25, 0.78, 0.95},
        intro = "One long session. Start at Tokka's Landing. Coiled to Strike, Treasures, Student of Hissstory, Turn the Surge, A Stack of Snacks, Mix Master.",
    },
    {
        key = "vaults", name = "Vaults of Atal'Utek", short = "Vaults",
        maps = {2509, 2613}, hub = {2512, 43.4, 44.2},
        cats = {"Vaults of Atal'Utek"},
        color = {0.45, 0.9, 0.45}, speed = 14, -- no flying inside
        intro = "Assault the Vault meta + Soft Underbelly + Fully Corroded. Eat a Sulfurous Sludgefish (5 min near-invisibility). Check the patrol / strike / incursion lineup every visit.",
    },
    {
        key = "voidstorm", name = "Voidstorm", short = "Voidstorm",
        maps = {2405, 2444, 2527}, hub = {2405, 45, 60},
        cats = {"Voidstorm", "Slayer's Rise"},
        color = {0.72, 0.45, 1.0},
        intro = "Treasures of Voidstorm, The Ultimate Predator, Oh No You Don't!, Thrill of the Chase (do last).",
    },
    {
        key = "harandar", name = "Harandar", short = "Harandar",
        maps = {2413, 2576}, hub = {2413, 51.1, 50.5},
        cats = {"Harandar"},
        color = {1.0, 0.62, 0.25},
        intro = "Treasures of Harandar, Dust 'Em Off (moths), Chronicler of the Haranir. Moth sets unlock at Hara'ti renown 1 / 4 / 9.",
    },
    {
        key = "zulaman", name = "Zul'Aman & Abundance", short = "Zul'Aman",
        maps = {2437, 2536}, hub = {2437, 45, 45},
        cats = {"Zul'Aman"},
        color = {0.95, 0.35, 0.45},
        intro = "Put a Pin in It, Sacred Buffet Devotee, and one Abundant Harvest run in each of the four caves (active cave rotates every 8h).",
    },
    {
        key = "eversong", name = "Eversong Woods", short = "Eversong",
        maps = {2395, 2393, 2424}, hub = {2395, 50, 55},
        cats = {"Eversong Woods"},
        color = {0.98, 0.85, 0.35},
        intro = "Rares, treasures, lore, skyriding glyphs and the Watha'nan Crypts Abundance cave.",
    },
    {
        key = "naigtal", name = "Naigtal (Void Assault)", short = "Naigtal",
        maps = {2600, 2646}, hub = {2600, 50, 50},
        color = {0.55, 0.85, 0.40},
        intro = "Showdown Slugger: Naigtal and Heroic Slugger rares. Only up during the Naigtal void assault.",
    },
    {
        key = "val", name = "Val (Void Assault)", short = "Val",
        maps = {2599}, hub = {2599, 45, 60},
        color = {0.55, 0.80, 1.00},
        intro = "Val void-assault rares. Only up during the Val void assault.",
    },
    {
        key = "arcantina", name = "Arcantina", short = "Arcantina",
        maps = {2541}, hub = {2541, 50, 55},
        cats = {"Arcantina"},
        color = {0.90, 0.55, 0.95},
        intro = "Share a Drink, Old Soldiers, Highly Decorated, New Friends, Well Decorated.",
    },
    {
        key = "delves", name = "Midnight Delves", short = "Delves",
        maps = {2535, 2545, 2506}, hub = {2437, 45, 45},
        color = {0.80, 0.70, 0.50}, speed = 9, -- on foot inside delves
        intro = "Sturdy Chests (Leave No Treasure Unfound) in Atal'Aman, Parhelion Plaza and Shadowguard Point. Chests are inside the delve: run it and follow the arrow.",
    },
    {
        key = "roots", name = "Around Azeroth", short = "Azeroth",
        maps = {198, 2239, 116, 62, 641, 111, 646}, hub = {198, 50, 50},
        color = {0.60, 0.75, 0.55},
        intro = "Old-world errands: Haranir roots (More Than Just Their Roots), Shattrath orphans, Broken Shore lantern.",
    },
    {
        key = "lorewalking", name = "Lorewalking", short = "Lorewalking",
        maps = {84, 85, 2339}, hub = {84, 64.22, 16.12},
        cats = {"Lorewalking"},
        color = {0.95, 0.80, 0.55},
        intro = "Li Li Stormstout's story campaigns. One story at a time: starting another resets the one in progress.",
    },
    {
        -- not a place: a checklist of Midnight achievements that are activities
        -- (delves, Prey, Ritual Sites, Void Assaults, Abundance, Abyss Anglers...)
        key = "features", name = "Midnight features", short = "Features",
        maps = {}, always = true,
        cats = {"Ritual Sites", "Void Assaults", "Prey", "Abundance", "Abyss Anglers", "Altar of Blessings"},
        color = {0.85, 0.85, 0.85},
        intro = "Activity achievements: no fixed route, but every unfinished criterion is listed.",
    },
}

local T = {}
ns.Tasks = T
local function add(t) T[#T + 1] = t end

-- Achievement IDs (from HandyNotes_Midnight)
local COILED_RARES, COILED_TREASURE, HISSSTORY = 63358, 63359, 63662
local TURN_SURGE, ANCIENT_FOES, UNDERBELLY = 63390, 63601, 62601
local VS_RARES, VS_TREASURE = 62130, 62126
local HA_TREASURE = 61263
local PROSPEROUS = 61943
local PIN_IN_IT = 62199
local HARATI = 2704

-------------------------------------------------------------------------------
-- STOP 1: COILED ISLE (2512)
-------------------------------------------------------------------------------
local C = 2512
-- Step 1: southwest sweep
add{id="ci_incense", stop="coiled", kind="treasure", name="Smoldering Incense", tldr="Loot the Smoldering Incense.",
    pts={{C, 29.54, 67.23}}, ach=COILED_TREASURE, crit=115302, q=95855}
add{id="ci_lockjaw", stop="coiled", kind="rare", name="Lockjaw", tldr="Kill the rare Lockjaw.",
    pts={{C, 31.66, 56.72}}, ach=COILED_RARES, crit=115284, q=96456, vig="Lockjaw"}
add{id="ci_forum", stop="coiled", kind="lore", name="Forum Rules", tldr="Read the Forum Rules lore object.",
    pts={{C, 25.02, 67.75}}, ach=HISSSTORY, crit=116708, q=98305}
add{id="ci_karizah", stop="coiled", kind="rare", name="Kari'zah the Forgotten", tldr="Kill the rare Kari'zah the Forgotten.",
    pts={{C, 24.89, 73.54}}, ach=COILED_RARES, crit=115784, q=97122, vig="Kari'zah the Forgotten"}
add{id="ci_vase", stop="coiled", kind="treasure", name="Possessed Vase", tldr="Loot the Possessed Vase.",
    pts={{C, 31.43, 83.49}}, ach=COILED_TREASURE, crit=115295, q=96985}
add{id="ci_bottle", stop="coiled", kind="lore", name="Message in a Bottle", tldr="Read the Message in a Bottle.",
    pts={{C, 31.62, 83.74}}, ach=HISSSTORY, crit=116706, q=98303}
-- Step 2
add{id="ci_plaque", stop="coiled", kind="lore", name="Profaned Plaque", tldr="Go INSIDE the building and read the Profaned Plaque.",
    pts={{C, 32.56, 63.66}}, ach=HISSSTORY, crit=116711, q=98308, indoor=true}
add{id="ci_mason", stop="coiled", kind="lore", name="Head Mason's Tablet", tldr="Go inside the passage down to the Vaults and read the Head Mason's Tablet.",
    pts={{C, 42.43, 65.02}}, ach=HISSSTORY, crit=116702, q=96946, indoor=true}
add{id="ci_ritual", stop="coiled", kind="treasure", name="Profane Ritual Spoils", tldr="Click the 4 Mysterious Trinkets on the table: top-right, top-left, bottom-right, bottom-left.",
    note="Order matters. Then loot the Profane Ritual Spoils.",
    pts={{C, 43.64, 67.38}}, ach=COILED_TREASURE, crit=115292, q=95941}
add{id="ci_fangsack", stop="coiled", kind="treasure", name="Fangbound Sack", tldr="Loot the Fangbound Sack.",
    pts={{C, 45.91, 66.28}}, ach=COILED_TREASURE, crit=115313, q=95938}
add{id="ci_abtablet", stop="coiled", kind="lore", name="Abandoned Tablet", tldr="Read the Abandoned Tablet.",
    pts={{C, 50.75, 68.20}}, ach=HISSSTORY, crit=116705, q=98302}
-- Step 3: south coast
add{id="ci_siltmouth", stop="coiled", kind="rare", name="Siltmouth", tldr="Kill the rare Siltmouth.",
    pts={{C, 50.00, 69.07}}, ach=COILED_RARES, crit=115280, q=97112, vig="Siltmouth"}
add{id="ci_farthik", stop="coiled", kind="rare", name="Farthik the Plunderer", tldr="Click the Unguarded Chest to spawn Farthik the Plunderer, then kill him.",
    pts={{C, 53.77, 72.04}}, ach=COILED_RARES, crit=115279, q=96491, vig="Farthik the Plunderer"}
add{id="ci_skully", stop="coiled", kind="rare", name="Coin-Eye Skully", tldr="Kill Coin-Eye Skully (swims in a circle around here).",
    pts={{C, 57.21, 64.17}}, ach=COILED_RARES, crit=115285, q=94619, vig="Coin-Eye Skully"}
add{id="ci_exile", stop="coiled", kind="lore", name="Amani Exile's Words", tldr="Read Amani Exile's Words.",
    pts={{C, 57.35, 80.36}}, ach=HISSSTORY, crit=116703, q=96947}
-- Step 4: southeast
add{id="ci_mask", stop="coiled", kind="treasure", name="Forgotten Mask", tldr="Loot the Forgotten Mask.",
    pts={{C, 64.91, 78.89}}, ach=COILED_TREASURE, crit=115314, q=95591}
add{id="ci_brine", stop="coiled", kind="chain", name="Brine-Crusted Chest", tldr="Pearl -> Nacretta -> key -> chest.",
    pts={
        {C, 71.9, 82.8, "Dive: open a Bubbling Clam on the sea floor, take the Luminescent Pearl."},
        {C, 70.6, 77.1, "Give the pearl to Nacretta and loot her key."},
        {C, 70.63, 76.63, "Open the Brine-Crusted Chest with the key."},
    }, ach=COILED_TREASURE, crit=115294, q=95995}
-- Step 5
add{id="ci_privateer", stop="coiled", kind="chain", name="Amani Privateer's Cache", tldr="Fish -> feed dolphin -> 2 key halves -> cache.",
    pts={
        {C, 73.4, 66.1, "Fish the Grisly Cod Pool for a Grisly Morsel, feed it to the dolphin. Stay underwater from here."},
        {C, 73.1, 67.0, "Underwater: loot key half #1 from the Waterlogged Crate."},
        {C, 72.4, 68.4, "Loot key half #2 from the Broken Urn, combine the halves."},
        {C, 71.88, 66.66, "Open the Abandoned Amani Privateer's Cache."},
    }, ach=COILED_TREASURE, crit=115289, q=94569}
-- Step 6: east shore
add{id="ci_staff", stop="coiled", kind="treasure", name="Malfunctioning Staff", tldr="Loot the Malfunctioning Staff.",
    pts={{C, 75.37, 68.33}}, ach=COILED_TREASURE, crit=115306, q=95164}
add{id="ci_spirit", stop="coiled", kind="chain", name="Lost Spirit", tldr="Trinket -> Lost Spirit.",
    pts={
        {C, 70.2, 64.5, "Loot the Forgotten Trinket."},
        {C, 68.05, 65.90, "Give the trinket to the Lost Spirit."},
    }, ach=COILED_TREASURE, crit=115310, q=95571}
add{id="ci_worn", stop="coiled", kind="lore", name="Worn Tablet", tldr="Read the Worn Tablet.",
    pts={{C, 70.00, 65.97}}, ach=HISSSTORY, crit=116704, q=96945}
add{id="ci_bigmon", stop="coiled", kind="rare", name="Big Mon", tldr="Kill the rare Big Mon (patrols nearby).",
    pts={{C, 70.03, 63.44}}, ach=COILED_RARES, crit=115286, q=93829, vig="Big Mon"}
add{id="ci_urn", stop="coiled", kind="treasure", name="Crumbling Urn", tldr="Loot the Crumbling Urn.",
    pts={{C, 73.44, 56.61}}, ach=COILED_TREASURE, crit=115308, q=95558}
add{id="ci_jaktu", stop="coiled", kind="treasure", name="Jaktu's Cursed Blade", tldr="Loot Jaktu's Cursed Blade.",
    pts={{C, 60.43, 59.46}}, ach=COILED_TREASURE, crit=115309, q=95566}
add{id="ci_skull", stop="coiled", kind="treasure", name="Cracked Skull", tldr="Loot the Cracked Skull.",
    pts={{C, 58.14, 43.55}}, ach=COILED_TREASURE, crit=115312, q=95594}
-- Step 7
add{id="ci_narzira", stop="coiled", kind="rare", name="Nar'zira", tldr="Enter the Tomb of the Lost Priest and kill Nar'zira.",
    pts={
        {C, 52.4, 43.1, "Enter the tomb here."},
        {2642, 63.22, 62.29, "Kill Nar'zira deep inside the tomb."},
    }, ach=COILED_RARES, crit=115283, q=94860, vig="Nar'zira", indoor=true}
-- Step 8
add{id="ci_grave", stop="coiled", kind="chain", name="Grave of Someone Forgotten", tldr="Grave -> 3 spirits -> grave.",
    pts={
        {C, 67.26, 48.46, "Talk to the grave, then the ghost."},
        {C, 70.4, 58.4, "Talk to the spirit of Zan'ja."},
        {C, 66.4, 57.2, "Talk to the spirit of Ru'ko."},
        {C, 69.1, 52.7, "Talk to the spirit of Zuzan."},
        {C, 67.26, 48.46, "Return to the grave and loot it."},
    }, free={2, 4}, ach=COILED_TREASURE, crit=115291, q=95956}
-- Step 9: central / north
add{id="ci_garsecg", stop="coiled", kind="rare", name="Garsecg", tldr="Kill the rare Garsecg.",
    pts={{C, 70.17, 45.29}}, ach=COILED_RARES, crit=118221, q=94856, vig="Garsecg"}
add{id="ci_logbook", stop="coiled", kind="lore", name="Zandalari Logbook", tldr="Read the Zandalari Logbook.",
    pts={{C, 71.94, 44.92}}, ach=HISSSTORY, crit=116710, q=98307}
add{id="ci_vulzahn", stop="coiled", kind="chain", name="Vul'zahn's Smuggled Treasure", tldr="Vul'zahn -> Cook -> Dezi -> Cook -> Vul'zahn.",
    pts={
        {C, 58.19, 45.72, "Talk to Vul'zahn."},
        {C, 58.0, 48.8, "Talk to the Witherbark Cook."},
        {C, 57.2, 48.5, "Talk to Apothecary Dezi."},
        {C, 58.0, 48.8, "Talk to the Witherbark Cook again."},
        {C, 58.19, 45.72, "Talk to Vul'zahn again and loot the treasure."},
    }, ach=COILED_TREASURE, crit=115293, q=95976}
add{id="ci_vessel", stop="coiled", kind="treasure", name="Stinking Vessel", tldr="Loot the Stinking Vessel.",
    pts={{C, 53.09, 43.10}}, ach=COILED_TREASURE, crit=115300, q=95841}
add{id="ci_oily", stop="coiled", kind="lore", name="Oily Black Stone", tldr="Read the Oily Black Stone.",
    pts={{C, 45.77, 47.93}}, ach=HISSSTORY, crit=116707, q=98304}
add{id="ci_hisstara", stop="coiled", kind="rare", name="Hisstara", tldr="Kill the rare Hisstara.",
    pts={{C, 43.85, 50.86}}, ach=COILED_RARES, crit=115281, q=96464, vig="Hisstara"}
-- Step 10: north loop
add{id="ci_sssalik", stop="coiled", kind="rare", name="Sss'alik", tldr="Kill Sss'alik (patrols the path here).",
    pts={{C, 57.3, 40.4}}, ach=COILED_RARES, crit=115287, q=95447, vig="Sss'alik"}
add{id="ci_venomjade", stop="coiled", kind="treasure", name="Venomjade Necklace", tldr="Loot the Venomjade Necklace.",
    pts={{C, 64.72, 36.65}}, ach=COILED_TREASURE, crit=115298, q=95835}
add{id="ci_ornate", stop="coiled", kind="treasure", name="Ornate Bottle", tldr="Loot the Ornate Bottle.",
    pts={{C, 66.91, 28.06}}, ach=COILED_TREASURE, crit=115299, q=95836}
add{id="ci_glaive", stop="coiled", kind="treasure", name="Tarnished Amani Glaive", tldr="Loot the Tarnished Amani Glaive.",
    pts={{C, 55.21, 37.96}}, ach=COILED_TREASURE, crit=115307, q=95563}
add{id="ci_destra", stop="coiled", kind="rare", name="Destra", tldr="Kill the rare Destra.",
    pts={{C, 52.05, 32.29}}, ach=COILED_RARES, crit=115288, q=95452, vig="Destra"}
add{id="ci_basket", stop="coiled", kind="treasure", name="Waterlogged Basket", tldr="Loot the Waterlogged Basket.",
    pts={{C, 49.48, 31.98}}, ach=COILED_TREASURE, crit=115301, q=95854}
add{id="ci_loatrinket", stop="coiled", kind="treasure", name="Damaged Loa Trinket", tldr="Loot the Damaged Loa Trinket.",
    pts={{C, 46.86, 29.57}}, ach=COILED_TREASURE, crit=115296, q=95596}
add{id="ci_zuljan", stop="coiled", kind="treasure", name="Zul'jan's Stash", tldr="Loot Zul'jan's Stash.",
    pts={{C, 43.90, 26.54}}, ach=COILED_TREASURE, crit=115297, q=95727}
add{id="ci_journals", stop="coiled", kind="lore", name="Survival Journals", tldr="Read the Survival Journals.",
    pts={{C, 34.10, 36.45}}, ach=HISSSTORY, crit=116709, q=98306}
-- Step 11
add{id="ci_diver", stop="coiled", kind="treasure", name="Sunken Diver's Chest", tldr="Kill Glittering Grouper Brinetail until you have 3 Diver's Key Fragments, combine, open the chest.",
    pts={{C, 65.44, 5.60}}, ach=COILED_TREASURE, crit=115290, q=95907}
-- Steps 13-15: events and grinds (Ongoing tab)
-- A Stack of Snacks: world quest 94967 "Ki'clak Snack Attack" (one feed per time it's up).
-- Appears in the route automatically, at the front, whenever the world quest is active.
add{id="ci_snacks", stop="coiled", kind="event", name="Ki'clak Snack Attack", tldr="World quest is up: ectoplasm -> buy snack -> feed Ki'clak.",
    note="A Stack of Snacks needs 5 feeds, one per time this world quest is up.",
    pts={
        {C, 68.00, 54.25, "Kill Frayed Defenders, Scouts, Priestesses and Soulcoiler Cultists until you have 10 Swirling Ectoplasm.", 1},
        {C, 69.25, 52.21, "Talk to Mab'jul: 'I'd like to buy snacks for Ki'clak.' Buy a Ki'clak Snack.", 2},
        {C, 69.29, 52.40, "Click Ki'clak (he wanders around here) to feed him."},
    }, ach="A Stack of Snacks", wq=94967, urgent=true, repeatable=true}
add{id="ci_cursebreaker", stop="coiled", kind="grind", name="Cursebreaker", tldr="Complete Curse Surge events (150 total).",
    note="Rotating events across the isle. Work them whenever one is up.", ach="Cursebreaker", route=false}
local surges = {
    {"Looming Mutagenitor", 26.4, 64.8, 115368, 93718},
    {"Vassti, the Exalted Broodmother", 45.2, 28.4, 115369, 93676},
    {"Ss'akrithos", 71.2, 31.3, 115370, 93715},
    {"Venom Lancer Ori'kassi", 67.2, 77.4, 115371, 93722},
    {"Malformed Leviathan", 46.9, 62.2, 111353, 93673},
}
for i, s in ipairs(surges) do
    add{id="ci_surge" .. i, stop="coiled", kind="event", name=s[1], tldr="Curse Surge up: kill " .. s[1] .. ".",
        note="Turn the Surge needs each named Curse Surge boss once. Only spawns during its Curse Surge.",
        pts={{C, s[2], s[3]}}, ach=TURN_SURGE, crit=s[4], vig=s[1], route=false}
end
-- Mysterious Mix Master: Ofi the Sly turns 3 ingredients into one of 10 offerings.
-- Recipes (order doesn't matter) from the MysteriousMixHelper addon / Wowhead,
-- first five also match Zygor. The Mixing Mysteries quest is repeatable (no daily lockout).
local PEARL, FEATHER, BONE = 276117, 276126, 276124
add{id="ci_mix_unlock", stop="coiled", kind="gated", name="Unlock Ofi's cauldron", tldr="Loot a Handful of Esoteric Ingredients, turn in 'Esoteric Ingredients' to Ofi the Sly.",
    note="Needs the Coiled Isle campaign done. Ofi patrols around her hut; also tell her about the big cauldron at Tokka's Landing.",
    pts={{C, 57.42, 48.69}}, q=97026, route=false}
-- Routed only while your bags can't cover the offerings you still miss; the
-- text says exactly how many of each are short (see ns:MixPlan below).
local mixFarm = {id="ci_mix_farm", stop="coiled", kind="grind", name="Mix Master ingredients", tldr="Open small treasures: Canopic Jars (Knucklebone), Singing Shells (Pearl), Venom-Clotted Baubles (Feather).",
    note="Fly around the Coiled Isle and open the small treasures: Cracked Canopic Jars (Ancient Knucklebone), Singing Shells (Clouded Blood-Pearl), Venom-Clotted Baubles (Serpent's Feather). All three are on the auction house too.",
    pts={{C, 57.3, 48.6, "Open small treasures anywhere on the isle, then come back to Ofi."}},
    ach="Mysterious Mix Master", after=97026, afterName="'Esoteric Ingredients'"}
add(mixFarm)
local mixes = {
    {"Choleric",    {Pearl = 3}},
    {"Virulent",    {Pearl = 2, Feather = 1}},
    {"Volatile",    {Pearl = 2, Bone = 1}},
    {"Phlegmatic",  {Feather = 3}},
    {"Odious",      {Pearl = 1, Feather = 2}},
    {"Pestilent",   {Feather = 2, Bone = 1}},
    {"Melancholic", {Bone = 3}},
    {"Fragile",     {Pearl = 1, Bone = 2}},
    {"Eerie",       {Feather = 1, Bone = 2}},
    {"Balanced",    {Pearl = 1, Feather = 1, Bone = 1}},
}
local ITEM = {Pearl = PEARL, Feather = FEATHER, Bone = BONE}
local LABEL = {Pearl = "Clouded Blood-Pearl", Feather = "Serpent's Feather", Bone = "Ancient Knucklebone"}
for _, m in ipairs(mixes) do
    local need, parts = {}, {}
    for _, k in ipairs({"Pearl", "Feather", "Bone"}) do
        local n = m[2][k]
        if n then
            need[ITEM[k]] = n
            parts[#parts + 1] = n .. "x " .. LABEL[k]
        end
    end
    local recipe = table.concat(parts, " + ")
    add{id="ci_mix_" .. m[1]:lower(), stop="coiled", kind="chain", name=m[1] .. " Offering", tldr="Mix " .. m[1] .. ": " .. recipe .. ".",
        note="Choose 'I have potent ingredients to offer you', then offer the three ingredients one at a time (any order).",
        pts={
            {C, 57.42, 48.69, "Ofi the Sly: accept Mixing Mysteries, offer " .. recipe .. "."},
            {C, 57.44, 48.71, "Click the Mysterious Offering at the cauldron, loot it, turn in Mixing Mysteries."},
        }, ach="Mysterious Mix Master", crit=m[1] .. " Offering", need=need, mix=true, after=97026, afterName="'Esoteric Ingredients'"}
end
local mixTasks = {}
for _, t in ipairs(T) do if t.mix then mixTasks[#mixTasks + 1] = t end end

-- Shares the ingredients you carry between the offerings you still miss, so
-- only the ones your bags can actually cover are routed (two recipes that both
-- want your last 2 pearls don't both show), and works out what is short.
local plan, planAt = nil, -1
function ns:MixPlan()
    local now = GetTime()
    if plan and now - planAt < 1 then return plan end
    local stock = {}
    for k, id in pairs(ITEM) do stock[id] = ns.itemCount(id) end
    local missing = {}
    for _, t in ipairs(mixTasks) do
        if not self:IsDone(t) then missing[#missing + 1] = t end
    end
    -- recipes that lean on what you have most of go first
    local function score(t)
        local s = 0
        for id, n in pairs(t.need) do s = s + n / (stock[id] + 1) end
        return s
    end
    table.sort(missing, function(a, b) return score(a) < score(b) end)
    local left, can, short = {}, {}, {}
    for id, n in pairs(stock) do left[id] = n end
    for _, t in ipairs(missing) do
        local ok = true
        for id, n in pairs(t.need) do if left[id] < n then ok = false end end
        if ok then
            for id, n in pairs(t.need) do left[id] = left[id] - n end
            can[t.id] = true
        else
            for id, n in pairs(t.need) do
                local use = math.min(left[id], n)
                left[id] = left[id] - use
                short[id] = (short[id] or 0) + (n - use)
            end
        end
    end
    local parts = {}
    for _, k in ipairs({"Pearl", "Feather", "Bone"}) do
        local n = short[ITEM[k]]
        if n and n > 0 then parts[#parts + 1] = n .. " " .. LABEL[k] .. (n > 1 and "s" or "") end
    end
    plan = {can = can, missing = #missing, short = parts}
    planAt = now
    return plan
end
function ns:MixReady(t) return self:MixPlan().can[t.id] or false end
-- the farm step: routed while something is short, and says what
mixFarm.gate = function(self)
    local p = self:MixPlan()
    if #p.short == 0 then return false end
    mixFarm.tldr = "Still short for " .. p.missing .. " offering" .. (p.missing > 1 and "s" or "") .. ": " .. table.concat(p.short, ", ") .. "."
    return true
end

-- Captain Tokka's Crew: reach Bloodsworn Crew (8,400 rep) with Captain Tokka.
-- Sources: daily quests on Tokka's Folly, Open Sea Fishing world quest (500),
-- 10 one-time fished-up items (150 each, also "Treasures of the Damned"),
-- Master Grenadier Birdie while fishing (50). Coordinates from Zygor's dailies guide.
local TOKKA = "Captain Tokka's Crew"
local DAILIES = {94804, 94796, 94805, 94802, 94803, 94798, 94800, 94806, 97557, 97562, 97571}
add{id="tk_unlock", stop="coiled", kind="gated", name="Unlock Tokka's dailies", tldr="Finish 'Venom Fishing: My Second-Best' in the Tokka's Crew questline (starts with Captain Tokka).",
    note="The questline starts with 'Venom Fishing: Proof Is In The Ooze' from Captain Tokka.",
    pts={{C, 57.21, 48.63}}, ach=TOKKA, route=false}
add{id="tk_pickup", stop="coiled", kind="chain", name="Pick up Tokka dailies", tldr="Pick up today's Captain Tokka dailies on Tokka's Folly.",
    pts={
        {C, 51.64, 49.78, "Talk to Second Mate Sluggs: accept every daily he offers."},
        {C, 51.66, 50.22, "Talk to Brinedrinker Gills: accept the fishing daily."},
    }, ach=TOKKA, pickup=DAILIES, repeatable=true}
add{id="tk_turnin", stop="coiled", kind="chain", name="Turn in Tokka dailies", tldr="Turn in finished Tokka dailies to Sluggs and Gills.",
    pts={
        {C, 51.64, 49.78, "Turn in your dailies to Second Mate Sluggs."},
        {C, 51.66, 50.22, "Turn in the fishing daily to Brinedrinker Gills."},
    }, ach=TOKKA, turnin=DAILIES, repeatable=true}
local tokkaDailies = {
    {94805, "The New Hoard, Poached", "Kill 9 Children of Ula'tek (poachers, snatchers, venomspitters).", 53.66, 45.20},
    {94804, "A Collection of Rot", "Kill Hegvosh the Hoarder.", 63.64, 56.79},
    {94803, "Going for the Crown", "Kill Scaleskin naga and Devouring Writhes for 7 Vibrant Crownfeathers.", 48.49, 64.60},
    {94806, "Wriggling and Wet", "Kill Sludgeback Leeches and Sludglings for 36 Pungent Leech Legs.", 60.59, 37.95},
    {94800, "Crushed Crabs", "Click Shattered Crab Traps for 8 Crab Trap Pieces.", 49.71, 80.32},
    {94796, "Curing Curse Resistance", "Kill Uncursed Groupers and Healthy Finnows for 6 Whole Uncursed Livers.", 41.64, 89.08},
    {97557, "Tailing the Tlhapi", "Fish here for 13 Toxic Tlhapi.", 63.33, 61.02},
    {97562, "Culling the Killifish", "Fish here for 13 Spotted Killifish.", 63.33, 61.02},
    {97571, "Dogging the Darters", "Fish here for 13 Dirty Darters.", 63.33, 61.02},
}
for _, d in ipairs(tokkaDailies) do
    add{id="tk_" .. d[1], stop="coiled", kind="event", name="Daily: " .. d[2], tldr=d[3],
        pts={{C, d[4], d[5]}}, ach=TOKKA, quest=d[1], repeatable=true}
end
add{id="tk_94798", stop="coiled", kind="event", name="Daily: Ssak'mozek's Desire", tldr="Place the Hydra Lure, then kill Ssak'mozek.",
    pts={
        {C, 70.68, 46.50, "Click the Discarded Dish to place the Hydra Lure (skip if Ssak'mozek is already up).", 1},
        {C, 70.87, 46.61, "Kill Ssak'mozek."},
    }, ach=TOKKA, quest=94798, repeatable=true}
add{id="tk_94802", stop="coiled", kind="event", name="Daily: Death from the Dead", tldr="Inside the Crypt of the Lost Mason: kill Spirit-Bound Blades, click Shimmering Vases for 8 Ethereal Bead Strands.",
    pts={{"Crypt of the Lost Mason", 40.47, 35.85}}, ach=TOKKA, quest=94802, repeatable=true}
add{id="tk_seafishing", stop="coiled", kind="event", name="Open Sea Fishing (500 rep)", tldr="World quest: mount Tokka's Battered Vessel and kill Nageressies.",
    note="Use the vessel's first ability for damage, the second for a shield. Usually up about once a week.",
    pts={{C, 65.88, 31.88, "Mount Tokka's Battered Vessel."}}, ach=TOKKA, wq=95931, urgent=true, repeatable=true}
add{id="tk_fishing", stop="coiled", kind="grind", name="Fish for Tokka rep", tldr="Fish around the Coiled Isle between dailies.",
    note="10 one-time fished-up quest items give 150 rep each (once per warband; also 'Treasures of the Damned'). Master Grenadier Birdie can spawn while you fish (50 rep).",
    ach=TOKKA, route=false}

-------------------------------------------------------------------------------
-- STOP 2: VAULTS OF ATAL'UTEK (2509 / 2613)
-------------------------------------------------------------------------------
local V, U = 2509, 2613
add{id="va_szarith", stop="vaults", kind="rare", name="Szarith the Fanged", tldr="Enter The Underbelly and kill Szarith the Fanged.",
    note="Counts for Coiled to Strike AND Soft Underbelly.",
    pts={
        {V, 47.3, 11.2, "Enter The Underbelly here."},
        {U, 39.5, 27.4, "Kill Szarith the Fanged."},
    }, ach=COILED_RARES, crit=115282, q=96030, vig="Szarith the Fanged", indoor=true}
add{id="va_vserix", stop="vaults", kind="rare", name="Vserix the Sneaky", tldr="Kill Vserix the Sneaky (use /tar Vserix).",
    note="First-room alcove next to Min'zu the Fangbound, or near a throne right of Szarith's room. Credit is kept.",
    pts={
        {V, 47.3, 11.2, "Enter The Underbelly here."},
        {U, 40.0, 67.9, "Find Vserix (/tar Vserix) and kill it."},
    }, ach=UNDERBELLY, crit=113662, vig="Vserix the Sneaky", indoor=true}
add{id="va_trio", stop="vaults", kind="event", name="Underbelly strike trio", tldr="Underbelly strike: kill Champion -> Priest -> Guardian in ONE run.",
    note="Tag Champion of the Scale in the first room immediately, then Priest of the First Rattle up the stairs, then Guardian of the Sacrifice in the marked room. Be at the entrance before the strike starts.",
    pts={{V, 47.3, 11.2, "Wait at the Underbelly entrance for the strike."}},
    ach=UNDERBELLY, crit={113557, 113558, 113556}, route=false, vig="Champion of the Scale"}
add{id="va_venom", stop="vaults", kind="event", name="Patrol: Congealed Venom", tldr="Congealed Venom patrol: gather 8 Congealed Venom.",
    note="Patrol types rotate twice a week.", ach="Roll the Patrol", crit="Congealed Venom", route=false}
add{id="va_dragged", stop="vaults", kind="event", name="Patrol: Dragged Below", tldr="Dragged Below patrol: rope-rescue 5 Desperate Warriors.",
    note="Patrol types rotate twice a week.", ach="Roll the Patrol", crit="Dragged Below", route=false}
add{id="va_ruukjar", stop="vaults", kind="event", name="Strike: Ruuk'jar's Clutch", tldr="Do the Ruuk'jar's Clutch strike.",
    note="Strikes run as two trios that flip MID-WEEK, not at reset.", ach="Spike the Strike", crit="Ruuk'jar's Clutch", route=false}
add{id="va_wanderer", stop="vaults", kind="event", name="A Lone Wanderer", tldr="Purifying Earth and Sky: become the eagle at the Shrine of Sky, catch one LARGE blue orb.",
    note="Stand in the green circle, press the extra action button. Small orbs don't count. Go straight there before the raid finishes the event.",
    pts={{V, 50.95, 16.28}}, ach="A Lone Wanderer", route=false}
add{id="va_urn", stop="vaults", kind="event", name="Ritual: Spirit Urn", tldr="Summoning Ritual: carry the Spirit Urn to the cauldron.",
    note="One item at a time. Carry buff lasts 10 min; mounting works.",
    pts={
        {V, 54.0, 49.0, "Pick up the Spirit Urn (white outline)."},
        {V, 47.0, 54.0, "Deliver it to the cauldron."},
    }, ach="Ritual Behavior", crit="Spirit Urn", route=false}
add{id="va_ooze", stop="vaults", kind="event", name="Ritual: Venomous Ooze", tldr="Summoning Ritual: kill a Venomous Giant, take its Venomous Ooze to the cauldron.",
    note="Venomous Giants are in the middle venom area. Right-click the drop.",
    pts={{V, 47.0, 54.0, "Deliver the Venomous Ooze to the cauldron."}}, ach="Ritual Behavior", crit="Venomous Ooze", route=false}
add{id="va_dance1", stop="vaults", kind="event", name="Dance: Many Faces Stone", tldr="Cache of the Three: /dance at the Many Faces Stone with NOTHING targeted.",
    pts={{V, 52.7, 21.4}}, ach="Dance While Everyone Watches", crit="Many Faces", route=false}
add{id="va_dance2", stop="vaults", kind="event", name="Dance: Poison Stone", tldr="Cache of the Three: /dance at the Poison Stone with NOTHING targeted.",
    pts={{V, 47.2, 46.2}}, ach="Dance While Everyone Watches", crit="Poison", route=false}
add{id="va_susarikk", stop="vaults", kind="event", name="Ancient Foe: Susarikk", tldr="Susarikk week: finish any incursion, then kill Susarikk.",
    note="The Ancient Foe rotates weekly.", ach=ANCIENT_FOES, crit=116327, route=false, vig="Susarikk"}
add{id="va_amulet", stop="vaults", kind="gated", name="Relic: Lost Med'jai Amulet", tldr="Get the Dispelling Charm from High Priest Jin'tal.",
    note="Fully Corroded relic turn-in.", pts={{2638, 36.26, 23.70}}, ach="Fully Corroded", route=false}
add{id="va_feather", stop="vaults", kind="gated", name="Relic: Feather of Tok'jara", tldr="Turn in the Feather of Tok'jara (needs Spirit Loupe from an Ancient Foe).",
    pts={{V, 48.50, 25.76}}, ach="Fully Corroded", route=false}
add{id="va_eye", stop="vaults", kind="gated", name="Relic: Eye of Szarith", tldr="Turn in the Eye of Szarith (needs Excising Knife from incursions).",
    pts={{U, 68.60, 15.66}}, ach="Fully Corroded", route=false}
add{id="va_corroded", stop="vaults", kind="grind", name="Fully Corroded", tldr="Spend coins at the Altar of Corrosion every visit (20 points).",
    note="14 from Er'inye coin exchanges, 2 from renown 8/14, 4 from relics. Every 5 points raises coin gains.", ach="Fully Corroded", route=false}
add{id="va_snakes", stop="vaults", kind="grind", name="Snake Stompin'", tldr="Autorun into the corner and stomp Insidious Snakes (moving!).",
    note="Also: wall (42.9, 61.6) facing north, bone pile (44.5, 64.4). ~15 min per 100 solo.",
    pts={{V, 50.11, 67.02}}, ach="Snake Stompin'", route=false}
add{id="va_patroller", stop="vaults", kind="grind", name="Pro Poison Patroller", tldr="Do every patrol you pass (250 total).",
    note="Tank spec + Sulfurous Sludgefish skips trash. Emerald Skyfang mount.", ach="Pro Poison Patroller", route=false}

-------------------------------------------------------------------------------
-- STOP 3: VOIDSTORM (2405 / 2444 / 2527)
-------------------------------------------------------------------------------
local VS, VS2 = 2405, 2444
add{id="vs_exaliburn", stop="voidstorm", kind="treasure", name="Exaliburn", tldr="Drink the Potion of Unquestionable Strength next to it, then pull Exaliburn.",
    pts={{VS, 28.33, 72.90}}, ach=VS_TREASURE, crit=111873, q=93498}
add{id="vs_tomb", stop="voidstorm", kind="chain", name="Void-Shielded Tomb", tldr="Potion -> key in south building -> tomb.",
    pts={
        {VS, 25.76, 67.28, "Drink the Potion of Dissociation on the table."},
        {VS, 25.9, 68.6, "South building: loot the Key of Fused Darkness."},
        {VS, 25.76, 67.28, "Open the Void-Shielded Tomb."},
    }, ach=VS_TREASURE, crit=111864, q=92414}
add{id="vs_tremora", stop="voidstorm", kind="rare", name="Tremora", tldr="Kill Tremora (in a cave).",
    pts={{VS, 36.16, 83.55}}, ach=VS_RARES, crit=111879, q=91048, vig="Tremora", indoor=true}
add{id="vs_voidscythe", stop="voidstorm", kind="rare", name="Territorial Voidscythe", tldr="Kill the Territorial Voidscythe.",
    pts={{VS, 34.05, 81.98}}, ach=VS_RARES, crit=111878, q=91050, vig="Territorial Voidscythe"}
add{id="vs_lotus", stop="voidstorm", kind="rare", name="Lotus Darkblossom", tldr="Kill Lotus Darkblossom (on the cliff).",
    pts={{VS, 37.89, 71.77}}, ach=VS_RARES, crit=111883, q=93947, vig="Lotus Darkblossom"}
add{id="vs_viscera", stop="voidstorm", kind="treasure", name="Half-Digested Viscera", tldr="Loot the Half-Digested Viscera (TOP level of the cave).",
    pts={{VS, 37.69, 69.76}}, ach=VS_TREASURE, crit=111876, q=93467, indoor=true}
add{id="vs_quiver", stop="voidstorm", kind="treasure", name="Faindel's Quiver", tldr="Loot Faindel's Quiver on the cliff top.",
    pts={{VS, 43.01, 81.94}}, ach=VS_TREASURE, crit=111875, q=93493}
add{id="vs_eruundi", stop="voidstorm", kind="rare", name="Eruundi", tldr="Kill Eruundi (patrols this area).",
    pts={{VS, 39.2, 92.5}}, ach=VS_RARES, crit=111888, q=91047, vig="Eruundi"}
add{id="vs_predaxas", stop="voidstorm", kind="treasure", name="Final Clutch of Predaxas", tldr="Walk the electrified egg maze (you're silenced) and loot the Final Clutch.",
    pts={{VS, 49.94, 79.36}}, ach=VS_TREASURE, crit=111863, q=93237}
add{id="vs_researcher", stop="voidstorm", kind="treasure", name="Forgotten Researcher's Cache", tldr="Enter the Den of Predaxas, loot the cache on the LOWEST level.",
    pts={
        {VS, 47.93, 78.51, "Cave entrance."},
        {2527, 23.74, 83.69, "Lowest level: loot the Forgotten Researcher's Cache."},
    }, ach=VS_TREASURE, crit=111869, q=94454, indoor=true}
add{id="vs_vilebloods", stop="voidstorm", kind="rare", name="Bane of the Vilebloods", tldr="Kill the Bane of the Vilebloods.",
    pts={{VS, 47.05, 80.63}}, ach=VS_RARES, crit=111881, q=93946, vig="Bane of the Vilebloods"}
add{id="vs_spear", stop="voidstorm", kind="treasure", name="Embedded Spear", tldr="Loot the Embedded Spear.",
    pts={{VS, 55.37, 75.42}}, ach=VS_TREASURE, crit=111871, q=93553}
add{id="vs_queen", stop="voidstorm", kind="rare", name="Queen o' War", tldr="Kill Queen o' War.",
    pts={{VS, 55.72, 79.45}}, ach=VS_RARES, crit=111884, q=93934, vig="Queen o' War"}
add{id="vs_sack", stop="voidstorm", kind="treasure", name="Bloody Sack", tldr="Feed the Forgotten Oubliette 4 pieces of nearby meat, loot the Bloody Sack.",
    pts={{VS, 64.53, 75.47}}, ach=VS_TREASURE, crit=111866, q=93431}
add{id="vs_ohno", stop="voidstorm", kind="special", name="Oh, No You Don't!", tldr="Tag a Roaming Shredclaw; when the Harrower grabs it, follow to the nest.",
    note="You must tag the Shredclaw yourself. Pulling a burrowed mob at the same time may help.",
    pts={
        {VS, 61.4, 57.2, "Pull mobs and TAG a Roaming Shredclaw. Wait for the Opportunistic Harrower to grab it."},
        {VS, 43.8, 51.7, "Mount up, follow the Harrower to its nest and stay near it."},
    }, ach="Oh, No You Don't!"}
add{id="vs_aeonelle", stop="voidstorm", kind="rare", name="Aeonelle Blackstar", tldr="Kill Aeonelle Blackstar (in a cave).",
    pts={{VS, 39.23, 63.92}}, ach=VS_RARES, crit=111882, q=93944, vig="Aeonelle Blackstar", indoor=true}
add{id="vs_screammaxa", stop="voidstorm", kind="rare", name="Screammaxa the Matriarch", tldr="Kill Screammaxa on top of the mountain.",
    pts={{VS, 43.66, 51.54}}, ach=VS_RARES, crit=111880, q=93966, vig="Screammaxa the Matriarch"}
add{id="vs_ravengerus", stop="voidstorm", kind="rare", name="Ravengerus", tldr="Kill Ravengerus (elite) in the Voidspire.",
    pts={{VS, 48.81, 53.26}}, ach=VS_RARES, crit=111885, q=93895, vig="Ravengerus"}
add{id="vs_farthana", stop="voidstorm", kind="rare", name="Far'thana the Mad", tldr="Kill Far'thana the Mad (elite) on the Voidspire cliff.",
    pts={{VS, 53.94, 62.72}}, ach=VS_RARES, crit=111890, q=93896, vig="Far'thana the Mad"}
add{id="vs_malignant", stop="voidstorm", kind="treasure", name="Malignant Chest", tldr="In the cave, activate the 4 Malignant Nodes in the corners, then loot the chest.",
    pts={{VS, 53.36, 42.66}}, ach=VS_TREASURE, crit=111867, q=93840, indoor=true}
add{id="vs_sundereth", stop="voidstorm", kind="rare", name="Sundereth the Caller", tldr="Kill Sundereth the Caller.",
    pts={{VS, 29.51, 50.08}}, ach=VS_RARES, crit=111877, q=90805, vig="Sundereth the Caller"}
add{id="vs_egg", stop="voidstorm", kind="treasure", name="Quivering Egg", tldr="Loot the Quivering Egg.",
    pts={{VS, 31.50, 44.51}}, ach=VS_TREASURE, crit=111872, q=93500}
add{id="vs_bilemaw", stop="voidstorm", kind="rare", name="Bilemaw the Gluttonous", tldr="Kill Bilemaw in the LOWER cave.",
    pts={{VS, 35.49, 50.23}}, ach=VS_RARES, crit=111887, q=93884, vig="Bilemaw the Gluttonous", indoor=true}
add{id="vs_pike", stop="voidstorm", kind="treasure", name="Discarded Energy Pike", tldr="Loot the Discarded Energy Pike inside the ship.",
    pts={{VS, 35.77, 41.41}}, ach=VS_TREASURE, crit=111874, q=93496}
add{id="vs_nightbrood", stop="voidstorm", kind="rare", name="Nightbrood", tldr="Kill Nightbrood (patrols).",
    pts={{VS, 40.17, 41.30}}, ach=VS_RARES, crit=111889, q=91051, vig="Nightbrood"}
add{id="vs_stellar", stop="voidstorm", kind="treasure", name="Stellar Stash", tldr="Pull the 3 objects (the third unlocks it), loot the Stellar Stash.",
    pts={{VS2, 53.13, 32.28}}, ach=VS_TREASURE, crit=111868, q=93996}
add{id="vs_scout", stop="voidstorm", kind="treasure", name="Scout's Pack", tldr="Loot the Scout's Pack on top of the NW pillar of Voidscar Arena.",
    pts={{VS2, 49.05, 20.12}}, ach=VS_TREASURE, crit=111870, q=94387}
add{id="vs_rakshur", stop="voidstorm", kind="rare", name="Rakshur the Bonegrinder", tldr="Kill Rakshur in Slayer's Rise (PvP zone, expect flagging).",
    pts={{VS2, 46.33, 40.94}}, ach=VS_RARES, crit=111886, q=93953, vig="Rakshur the Bonegrinder"}
add{id="vs_voidburrow", stop="voidstorm", kind="event", name="Abundant Voidburrow", tldr="Abundant Harvest is up here: finish one 3-minute run.",
    pts={{VS, 38.9, 53.4}}, ach=PROSPEROUS, crit=111434, poi={VS, 8526}}
add{id="vs_thrill", stop="voidstorm", kind="special", name="Thrill of the Chase", tldr="Skyride to the map edge, survive the Hungering Presence for 60s.",
    note="Start between Obscurion Citadel and Nexus-Point Xenas. /stopwatch when targeted. Fly slightly downward to keep Thrill of the Skies; Whirling Surge for emergencies. If it catches you, you die.",
    ach="Thrill of the Chase", route=false}

-------------------------------------------------------------------------------
-- STOP 4: HARANDAR (2413)
-------------------------------------------------------------------------------
local H = 2413
add{id="ha_altars", stop="harandar", kind="chain", name="Gift of the Cycle", tldr="3 items -> 3 altars -> talk to spirits -> underwater chest.",
    pts={
        {H, 51.1, 50.5, "Pick up A Tattered Ball."},
        {H, 51.15, 47.55, "Place it on the Altar of Innocence, talk to the spirit."},
        {H, 45.1, 54.1, "Pick up the Lost Hunting Knife."},
        {H, 47.18, 53.14, "Place it on the Altar of Vigor, talk to the spirit."},
        {H, 51.4, 56.0, "Pick up the Rolled-Up Pillow."},
        {H, 51.15, 58.56, "Place it on the Altar of Wisdom, talk to the spirit."},
        {H, 51.2, 52.9, "Dive: loot the Gift of the Cycle chest (underwater)."},
    }, ach=HA_TREASURE, crit=110254, q=93144}
add{id="ha_branch", stop="harandar", kind="treasure", name="Burning Branch of the World Tree", tldr="Loot the Burning Branch of the World Tree.",
    pts={{H, 47.06, 50.25}}, ach=HA_TREASURE, crit=109034, q=92426}
add{id="ha_brush", stop="harandar", kind="treasure", name="Reliquary's Lost Paintbrush", tldr="Loot the Lost Paintbrush on the river island.",
    pts={{H, 62.90, 51.24}}, ach=HA_TREASURE, crit=109036, q=92431}
add{id="ha_kemet", stop="harandar", kind="treasure", name="Kemet's Simmering Cauldron", tldr="Loot Kemet's Simmering Cauldron on the island.",
    pts={{H, 55.69, 39.43}}, ach=HA_TREASURE, crit=109037, q=92436}
add{id="ha_satchel", stop="harandar", kind="treasure", name="Failed Shroom Jumper's Satchel", tldr="Loot the satchel on the cliff above the river.",
    pts={{H, 71.68, 31.00}}, ach=HA_TREASURE, crit=109033, q=92424}
add{id="ha_sporelord", stop="harandar", kind="treasure", name="Sporelord's Fight Prize", tldr="Loot the Sporelord's Fight Prize on the cliff.",
    pts={{H, 73.65, 65.35}}, ach=HA_TREASURE, crit=109035, q=92427}
add{id="ha_gong", stop="harandar", kind="chain", name="Sporespawned Cache", tldr="Mallet -> gong -> cache.",
    pts={
        {H, 41.3, 67.9, "Take the Fungal Mallet from the fallen mushroom."},
        {H, 46.65, 67.78, "Bang the Mycelium Gong, loot the Sporespawned Cache."},
    }, ach=HA_TREASURE, crit=110256, q=93650}
add{id="ha_gourd", stop="harandar", kind="treasure", name="Impenetrably Sealed Gourd", tldr="Cave: bottom level grab Purple + Red Fluid, combine, melt the container up top.",
    pts={{H, 26.73, 67.59}}, ach=HA_TREASURE, crit=110255, q=93508, indoor=true}
add{id="ha_peculiar", stop="harandar", kind="gated", name="Peculiar Cauldron", tldr="Collect 150 Crystalized Resin Fragments from Flame-Hardened Sap, open the cauldron.",
    note="Underwater east of Har'mara. Include it in the route once you have the fragments.",
    pts={{H, 40.64, 28.02}}, ach=HA_TREASURE, crit=110257, q=93587, route=false}
add{id="ha_grotto", stop="harandar", kind="event", name="Floaret Grotto", tldr="Abundant Harvest is up here: finish one 3-minute run.",
    pts={{H, 66.2, 61.7}}, ach=PROSPEROUS, crit=111433, poi={H, 8527}}
local lore = {
    {"Wey'nan's Ward", 43.2, 37.3, 41.5, 35.9, 42.3, 35.5},
    {"Cauldron of Echoes", 60.0, 20.9, 59.7, 18.5, 61.2, 16.0},
    {"Echoless Flame", 64.9, 38.5, 61.4, 35.0, 62.6, 35.7},
    {"Russula's Outreach", 63.4, 40.1, 61.1, 39.0, 61.4, 37.2},
    {"Aln'hara's Bloom", 53.7, 67.0, 55.0, 66.3, 55.9, 66.9},
    {"Root of the World", 40.8, 36.3, 41.5, 34.2, 40.5, 34.7},
    {"Sky's Hope", 71.9, 58.9, 73.5, 58.2, 73.5, 57.5},
}
for i, l in ipairs(lore) do
    add{id="ha_lore" .. i, stop="harandar", kind="lore", name="Legend: " .. l[1], tldr="This week's Legend: click the 3 magnifying-glass lore objects.",
        note="Weekly scenario. Some objects only appear in stage 2 or the final stage. Include this when it's your active storyline.",
        pts={
            {H, l[2], l[3], "Lore object 1 (magnifying glass on minimap)."},
            {H, l[4], l[5], "Lore object 2."},
            {H, l[6], l[7], "Lore object 3."},
        }, free={1, 3}, ach="Chronicler of the Haranir", route=false}
end
-- Dust 'Em Off: all 120 Glowing Moths. Completed ones vanish automatically.
local moths = {
    {2413,36.35,48.39,92196,1}, {2413,36.11,26.39,92197,1}, {2413,49.88,25.51,92198,1}, 
    {2413,55.00,27.55,92199,1}, {2413,66.30,62.82,92200,1}, {2413,33.37,63.49,92201,1}, 
    {2413,33.37,75.61,92202,1}, {2413,31.84,81.76,92203,1}, {2413,42.19,66.51,92204,1}, 
    {2413,52.41,80.78,92205,1}, {2413,59.44,54.33,92206,1}, {2413,38.33,47.44,92207,1}, 
    {2413,33.95,44.04,92208,1}, {2413,60.34,48.58,92209,1}, {2413,43.21,53.65,92210,1}, 
    {2413,30.31,73.39,92211,1}, {2413,32.62,84.77,92212,1}, {2413,32.06,67.08,92213,1}, 
    {2413,71.38,58.63,92215,1}, {2413,63.74,41.45,92216,4}, {2413,61.28,35.17,92217,4,'in_cave'}, 
    {2413,55.79,66.64,92218,4,'in_cave'}, {2413,55.61,64.29,92219,4}, {2413,74.00,57.23,92220,4,'in_cave'}, 
    {2413,71.71,58.82,92221,4}, {2413,60.34,17.77,92222,4,'in_cave'}, {2413,44.02,38.12,92223,4}, 
    {2413,43.06,39.45,92224,4}, {2413,46.38,24.88,92225,1}, {2413,62.34,37.14,92226,1}, 
    {2413,55.14,32.88,92227,1}, {2413,66.96,56.57,92228,1}, {2413,53.76,59.10,92229,1}, 
    {2413,41.61,40.12,92230,1}, {2413,47.63,46.96,92231,1}, {2413,50.35,33.60,92232,1}, 
    {2413,68.69,36.33,92233,1}, {2413,50.26,69.66,92234,1}, {2413,49.26,75.52,92235,1}, 
    {2413,44.78,35.69,92236,4}, {2413,51.38,20.32,92237,4,'in_cave'}, {2413,58.67,30.20,92238,4}, 
    {2413,73.71,68.30,92239,4}, {2413,73.71,61.73,92240,4}, {2413,41.95,37.72,92241,4}, 
    {2413,43.26,40.35,92242,4}, {2413,46.86,48.47,92243,4}, {2413,61.42,37.12,92244,4,'in_cave'}, 
    {2413,62.43,40.85,92245,4}, {2413,41.34,66.13,92246,4}, {2413,35.89,74.26,92247,4}, 
    {2413,30.80,63.65,92248,4}, {2413,36.09,81.44,92249,4}, {2413,51.88,76.62,92250,4}, 
    {2413,48.27,50.58,92251,4}, {2413,61.24,50.46,92252,4}, {2413,62.49,44.32,92254,4}, 
    {2413,54.49,38.85,92255,4}, {2413,36.97,48.30,92256,4}, {2413,67.97,19.99,92257,4,'in_cave'}, 
    {2413,54.49,52.06,92258,4}, {2413,42.19,22.26,92259,4}, {2413,72.87,37.19,92260,4}, 
    {2413,65.89,44.71,92261,4}, {2413,63.99,48.63,92262,4}, {2413,62.49,58.67,92263,4}, 
    {2413,65.30,57.74,92264,4,'in_cave'}, {2413,41.34,68.07,92265,4}, {2413,39.09,55.10,92266,4}, 
    {2413,47.24,66.10,92267,9}, {2413,47.73,32.85,92268,9}, {2413,52.42,29.21,92269,9}, 
    {2413,54.54,31.76,92270,9}, {2413,71.17,39.10,92271,9}, {2413,67.04,48.39,92272,9}, 
    {2413,45.01,58.08,92273,9}, {2413,54.00,73.03,92274,9}, {2413,50.10,80.17,92275,9,'in_cave'}, 
    {2413,46.10,71.84,92276,9}, {2413,43.18,27.34,92278,9}, {2413,66.50,33.10,92279,9}, 
    {2413,72.04,33.14,92280,9}, {2413,68.25,27.78,92281,9}, {2413,48.49,28.27,92283,9}, 
    {2413,47.76,23.38,92284,9}, {2413,34.63,24.22,92285,9}, {2413,44.43,45.18,92286,9}, 
    {2413,27.39,70.32,92287,9,'in_cave'}, {2413,29.84,87.65,92288,9}, {2413,65.14,50.85,92289,9}, 
    {2413,62.57,64.63,92290,9}, {2413,71.73,67.45,92291,9}, {2413,69.35,62.94,92292,9}, 
    {2413,48.55,26.23,92293,9}, {2413,49.04,70.69,92294,9}, {2413,34.61,48.54,92295,9}, 
    {2413,34.48,68.99,92296,9}, {2413,39.21,18.35,92297,9}, {2413,56.58,47.65,92299,1}, 
    {2413,40.44,34.46,92300,1}, {2413,41.59,27.44,92301,1}, {2413,50.63,40.62,92302,1}, 
    {2413,65.43,27.12,92303,1}, {2413,69.03,31.20,92304,1}, {2413,59.98,43.05,92305,1}, 
    {2413,67.73,68.86,92306,1}, {2413,48.54,55.35,92307,1}, {2413,39.36,61.37,92308,9}, 
    {2413,56.58,57.16,92309,9}, {2413,74.09,53.39,92310,9}, {2413,62.51,53.75,92311,9,'in_cave'}, 
    {2413,28.83,66.91,92312,9,'in_cave'}, {2413,40.88,51.52,92313,9}, {2413,41.06,67.35,92314,9}, 
    {2413,69.44,48.98,92315,9,'in_cave'}, {2413,75.83,50.15,92316,9},
    {2413,60.72,45.40,92253,4,'in_waterfall_cave'}, {2413,56.02,24.52,92282,9,'in_waterfall_cave'},
    {2576,61.27,32.28,92214,1}, {2576,61.75,74.88,92277,9},
}
for i, m in ipairs(moths) do
    add{id="ha_moth" .. m[4], stop="harandar", kind="moth", name="Glowing Moth #" .. i,
        tldr=(m[6] and "Glowing Moth (inside the " .. (m[6]:find("waterfall") and "waterfall cave" or "cave") .. ")") or "Click the Glowing Moth.",
        pts={{m[1], m[2], m[3]}}, q=m[4], acct=true, renown={HARATI, m[5]}, indoor=m[6] and true or nil, work=4}
end

-------------------------------------------------------------------------------
-- STOP 5: ZUL'AMAN (2437) + Abundance caves
-------------------------------------------------------------------------------
local Z = 2437
add{id="za_pin", stop="zulaman", kind="chain", name="Put a Pin in It", tldr="Chu'ke -> Kalika (button) -> Possessed Dolls.",
    pts={
        {Z, 59.24, 71.09, "Talk to Chu'ke on the east-coast island."},
        {Z, 38.66, 23.78, "Talk to Kalika: pick the 'button the size of an eye' line. Loot the Forgotten Button behind the jade statue on her right."},
        {Z, 37.80, 90.11, "At the Possessed Dolls: talk to Chu'ke, pick 'Yes, go ahead.'"},
    }, ach=PIN_IN_IT, q=95046}
add{id="za_loaknit", stop="zulaman", kind="event", name="Loaknit Den", tldr="Abundant Harvest is up here: finish one 3-minute run.",
    pts={{Z, 31.6, 26.1}}, ach=PROSPEROUS, crit=111432, poi={Z, 8525}}
add{id="za_crypts", stop="eversong", kind="event", name="Watha'nan Crypts", tldr="Abundant Harvest is up here: finish one 3-minute run.",
    pts={{2395, 56.7, 65.8}}, ach=PROSPEROUS, crit=111431, poi={2395, 8528}}
-- Altar of Blessings: Sacred Buffet Devotee (62121): 24 blessings, each a
-- major loa + a lesser loa picked at the altar (Du'gal the Altar Keeper,
-- Amani'Zar Village). A step waits until its lesser loa is unlocked
-- (The Penitent Troll, DataMore.lua). Listed major loa by major loa, so you
-- only swap the lesser one between steps.
do
    local BUFFET = "Altar of Blessings: Sacred Buffet Devotee"
    local AX, AY = 43.2, 69.2 -- the altar / Du'gal
    local LOA_TASK = { Kulzi = "pt_kulzi", Filo = "pt_filo", ["Mot'amra"] = "pt_motamra", ["Wila'ma"] = "pt_wilama",
        Shadra = "pt_shadra", Puul = "pt_puul", Oe = "pt_oe", Dundun = "pt_dundun" }
    local HOW = {
        auto   = "It triggers the moment you pick it.",
        hit    = "Fight anything and keep hitting until it procs (a Turnip Punching Bag by the altar works).",
        brief  = "Enter combat for a few seconds (any mob or a Turnip Punching Bag).",
        kill   = "Enter combat and kill one enemy.",
        cast   = "Cast any spell or ability.",
        gather = "Herb, mine, skin or fish in Zul'Aman until it triggers.",
    }
    local list = {
        -- name, major, lesser, how (key or text)
        {"Speed of Victory",      "Akil'zon", "Kulzi",    "auto"},
        {"Relaxing Flow",         "Akil'zon", "Filo",     "auto"},
        {"Victor's Presence",     "Akil'zon", "Mot'amra", "hit"},
        {"Victorious Tactic",     "Akil'zon", "Shadra",   "brief"},
        {"Burst of the Victorious", "Akil'zon", "Wila'ma", "Find a Packpeddle of Victory (mammoth vendor wandering Zul'Aman) and talk to it. Don't swap blessings first."},
        {"Neverending Hunt",      "Halazzi",  "Kulzi",    "kill"},
        {"Moment of Simplicity",  "Halazzi",  "Filo",     "hit"},
        {"Guaranteed Yield",      "Halazzi",  "Mot'amra", "hit"},
        {"Honed Edge",            "Halazzi",  "Shadra",   "brief"},
        {"Predator's Gamble",     "Halazzi",  "Puul",     "auto"},
        {"Patient Hunter",        "Halazzi",  "Oe",       "hit"},
        {"Burst of the Ambusher", "Halazzi",  "Wila'ma",  "Find a Packpeddle of the Hunt (mammoth vendor wandering Zul'Aman) and talk to it. Don't swap blessings first."},
        {"Flame of Ether",        "Jan'alai", "Kulzi",    "auto"},
        {"Flowing Flame",         "Jan'alai", "Filo",     "cast"},
        {"Ensorcelled by Flame",  "Jan'alai", "Mot'amra", "hit"},
        {"Creeping Flame",        "Jan'alai", "Shadra",   "brief"},
        {"Glorious Pace!",        "Jan'alai", "Dundun",   "gather"},
        {"Burst of the Efficient", "Jan'alai", "Wila'ma", "Find a Packpeddle of Fire (mammoth vendor wandering Zul'Aman) and talk to it. Don't swap blessings first."},
        {"Persist!",              "Nalorakk", "Kulzi",    "Enter combat and let your health drop to 15% or lower (pull a pack, don't heal)."},
        {"Guard Shift Change",    "Nalorakk", "Filo",     "Enter combat and let your health drop to 50% or lower."},
        {"War-Spoiled",           "Nalorakk", "Mot'amra", "hit"},
        {"Preparations Proved",   "Nalorakk", "Shadra",   "brief"},
        {"Permanence Plentitude", "Nalorakk", "Dundun",   "Herb, mine, skin or fish in Zul'Aman until you get its buff, then enter combat and get hit."},
        {"Burst of the Berserker", "Nalorakk", "Wila'ma", "Find a Packpeddle of War (mammoth vendor wandering Zul'Aman) and talk to it. Don't swap blessings first."},
    }
    for i, b in ipairs(list) do
        local name, major, lesser, how = b[1], b[2], b[3], b[4]
        local loaTask = LOA_TASK[lesser]
        add{id=("za_buffet%02d"):format(i), stop="zulaman", kind="grind", name=name,
            tldr=("Altar: pick %s + %s. %s"):format(major, lesser, HOW[how] or how),
            pts={{Z, AX, AY, ("At the Altar of Blessings (Du'gal) pick %s + %s. %s"):format(major, lesser, HOW[how] or how)}},
            note="Step " .. i .. " of 24. No altar yet? Unlock any lesser loa, then do Du'gal the Altar Keeper's quest here. A blessing needs its lesser loa unlocked first (The Penitent Troll).",
            ach=BUFFET, crit=name, route=false,
            -- waits until the lesser loa is unlocked
            gate=function(self) local l = loaTask and ns.TaskById[loaTask] return not l or self:IsDone(l) end}
    end
end
