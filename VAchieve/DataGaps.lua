-------------------------------------------------------------------------------
-- VAchieve: guides for the Midnight achievements the route data didn't cover
-- (gap check against Data for Azeroth, 2026-12-10). Each one is a checklist
-- row with a one-line "how" (ns.AchNotes). Sources: Wowhead (criteria and
-- comments), Method, Icy Veins, ExpCarry (Venomous Abyss live strats),
-- WoW Tracker (Slayer's Rise).
-------------------------------------------------------------------------------
local _, varuz = ...
local ns = varuz.VA

-- two always-shown checklist sections for things that aren't places
table.insert(ns.Stops, {
    key = "crafts", name = "Professions, housing & holidays", short = "Crafts",
    maps = {}, always = true,
    color = {0.70, 0.85, 0.55},
    intro = "Profession weeklies and crafting orders (trainers and order table in Silvermoon), housing lumber and coupons, holiday neighborhood activities.",
})
table.insert(ns.Stops, {
    key = "group", name = "Raids, dungeons & collections", short = "Group",
    maps = {}, always = true,
    color = {0.95, 0.55, 0.45},
    intro = "Heroic Voidspire, Venomous Abyss Glory (all doable on Normal), dungeon role achievements, tier sets and mount count.",
})

local N = ns.AchNotes
local function note(id, text) N[id] = text end

-- append to a stop's checklist (DataMore sets the first list)
local function more(key, list)
    for _, s in ipairs(ns.Stops) do
        if s.key == key then
            s.achs = s.achs or {}
            local have = {}
            for _, id in ipairs(s.achs) do have[id] = true end
            for _, id in ipairs(list) do
                if not have[id] then s.achs[#s.achs + 1] = id; have[id] = true end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Professions
-------------------------------------------------------------------------------
local PROF = {
    -- skill achievement, weekly or orders achievement, meta, name, "weekly" or "orders"
    {42788, 62223, 62239, "Alchemy", "orders"},
    {42787, 62233, 62241, "Enchanting", "weekly"},
    {42798, 62234, 62242, "Engineering", "orders"},
    {42793, 62247, 62250, "Herbalism", "weekly"},
    {42796, 62235, 62243, "Inscription", "orders"},
    {42789, 62236, 62244, "Jewelcrafting", "orders"},
    {42786, 62237, 62245, "Leatherworking", "orders"},
    {42792, 62248, 62251, "Mining", "weekly"},
    {42790, 62249, 62252, "Skinning", "weekly"},
    {42794, 62238, 62246, "Tailoring", "orders"},
}
local crafts = {}
for _, p in ipairs(PROF) do
    local skill, demand, meta, name, how = p[1], p[2], p[3], p[4], p[5]
    note(skill, "Raise Midnight " .. name .. " to 100. Gather or craft in Midnight zones; put Knowledge into skill nodes.")
    if how == "weekly" then
        note(demand, "Do the weekly " .. name .. " quest from your trainer in Silvermoon City, 4 weeks (progress is account-wide).")
    else
        note(demand, "Fill 50 Midnight " .. name .. " crafting orders at the Silvermoon order table. Patron orders refresh every few days and are the easiest.")
    end
    note(meta, "Meta: Midnight " .. name .. " to 100 plus " .. name .. "-on-Demand.")
    crafts[#crafts + 1] = skill
    crafts[#crafts + 1] = demand
    crafts[#crafts + 1] = meta
end
note(42797, "Fish in Midnight waters until Midnight Fishing reaches 300.")
note(61440, "Max any five Midnight primary professions (100 each).")
note(61441, "Max every Midnight primary profession (100 each).")
note(60888, "Engineering toy: place the Curious Red Button at the Silvermoon graveyard (45.7, 38.2), take gear off, click it 10 times in a row without dying. Pure luck: res at the spirit healer and retry.")

-------------------------------------------------------------------------------
-- Housing
-------------------------------------------------------------------------------
note(62370, "Chop 250 Thalassian Lumber from trees in Midnight zones (lumber nodes show once housing is unlocked).")
note(62357, "Chop 250 Ironwood Lumber from trees in old-world (Classic) zones.")
note(62377, "Earn 5,000 Community Coupons: do neighborhood Endeavor tasks; the housing weekly pays some too.")
note(63605, "Vacation Season endeavor only: find every Secret Souvenir in your Founder's Point neighborhood.")
note(63441, "Vacation Season endeavor only: find every Secret Souvenir in your Razorwind Shores neighborhood.")
note(63606, "Meta: both Souvenir Seeker achievements (Vacation Season endeavor).")

-------------------------------------------------------------------------------
-- Holidays (neighborhood activities)
-------------------------------------------------------------------------------
note(64372, "Winter Veil: do the neighborhood tree-defense activity once.")
note(64369, "Winter Veil tree defense: punt 100 tree attackers.")
note(64370, "Winter Veil tree defense: stand in front of a Rotten Pummeler and get knocked back 10 times.")
note(64368, "Winter Veil tree defense: pick up Stolen Festive Presents and return them to the tree.")
note(62502, "Winter Veil tree defense: use a power-up 3 times.")
note(64367, "Winter Veil: join the neighborhood carolers and ring your bells on cue.")
note(64371, "Winter Veil: deliver 12 Candy Cane gifts around the housing neighborhoods.")
note(64175, "Winter Veil: use Throw Bow 5 times.")
note(62501, "Hallow's End only: catch 10 ghosts in any neighborhood and deposit them.")
note(63400, "Hallow's End only: visit every Candy Bucket (inns) in the Midnight zones.")
note(62500, "Hallow's End only: the three neighborhood candy-crafting achievements (Duskwood, Drustvar, Felwood).")

local craftsList = {}
for _, id in ipairs(crafts) do craftsList[#craftsList + 1] = id end
for _, id in ipairs({42797, 61440, 61441, 62370, 62357, 62377, 63605, 63441, 63606,
    64372, 64369, 64370, 64368, 62502, 64367, 64371, 64175, 62501, 63400, 62500}) do
    craftsList[#craftsList + 1] = id
end
more("crafts", craftsList)

-------------------------------------------------------------------------------
-- Raids, dungeons, collections
-------------------------------------------------------------------------------
note(61368, "Kill all six Voidspire bosses on Heroic (Premade Groups works).")
-- Glory of the Venomous Raider: all Normal or higher, Raid Finder doesn't count
note(63254, "Meta: the eight Venomous Abyss boss achievements, all on Normal. Reward: Crimson Venomfang.")
note(63418, "Nek'zali: buy Balm of Flies from the Forgotten Attendant at the raid entrance, use it on Kupamanduka (frog before the boss), carry him in, drop him in the Soulcoil Well, then kill the boss.")
note(63250, "Entombed Sentinels: push one Sentinel 50%+ below the other, stop DPS, let Vitriolic Stasis heal it over half its health. Repeat for the other one, then kill.")
note(63397, "Vashnik: keep the venom adds from different altars alive (CC, grips), stack them to form Solidified Snake Venom, kill it, then kill Vashnik.")
note(63391, "Sszorak: click the small incense left of the stairs before the pull; rings appear on wind phases. Everyone flies through every ring, then kill.")
note(63656, "Twin Fangs: four players each pick up a slime (Crunchy Appetizer after Lost Explorers, Sumptuous Soup early, Tasty Blob by the green fountain before Sszorak, Jiggly Dessert on a ledge in the boss room). Feed Ithraz during Ravenous Feast in order: Appetizer, Soup, Blob, Dessert.")
note(63669, "Coiled Altar: stop DPS late, let Dreadmarch spawn Manifestations and keep them alive until every player has Unnerving Fixation, then kill. Smaller raids make this easier.")
note(63609, "Ula'tek: pick up the Greasy Hatchling egg and pass it around (4-5 carriers, short timer, can't re-take right away). Don't let it drop in the poison. Reward: Ula'took pet.")
note(62194, "Clear each of the 8 Midnight dungeons on Mythic (Mythic 0 counts) as a healer.")
note(62195, "Clear each of the 8 Midnight dungeons on Mythic (Mythic 0 counts) as a tank.")
note(62196, "Meta: Midnight Dungeon Damage Dealer, Tank and Healer.")
note(61843, "Collect every piece of one class's Midnight Season 1 tier set appearance (raid, vault or Catalyst).")
note(63472, "Collect every piece of one class's Midnight Season 2 tier set appearance (Venomous Abyss, vault or Catalyst).")
note(61586, "Collect any one Midnight PvP Season 1 armor set appearance (PvP vendors).")
note(62096, "Own 600 mounts usable by this character (Collections > Mounts shows the count).")
note(62103, "Own 600 mounts usable by this character (Collections > Mounts shows the count).")
more("group", {61368, 63254, 63418, 63250, 63397, 63391, 63656, 63669, 63609, 62194, 62195, 62196,
    61843, 63472, 61586, 62096, 62103})

-------------------------------------------------------------------------------
-- World PvP (War Mode) and Slayer's Rise, Voidstorm
-------------------------------------------------------------------------------
local WM = "Turn War Mode on (Masters' Perch in Slayer's Rise, or a capital). "
note(61224, WM .. "Earn 1,000 honor in Voidstorm: kill players and do PvP world quests in Slayer's Rise.")
note(61221, WM .. "Earn 1,000 honor in Eversong Woods: kill players and do PvP world quests there.")
note(61222, WM .. "Earn 1,000 honor in Zul'Aman: kill players and do PvP world quests there.")
note(61223, WM .. "Earn 1,000 honor in Harandar: kill players and do PvP world quests there.")
note(63167, WM .. "Earn 1,000 honor on the Coiled Isle: kill players and do PvP world quests there.")
note(61227, WM .. "Get 50 honorable kills in Slayer's Rise (north Voidstorm). Fights happen at the three Void Posts and the 30-minute events.")
note(61228, WM .. "Get 100 honorable kills in Slayer's Rise (north Voidstorm).")
note(61265, "Slayer's Rise: a Spectral Battle Chest spawns every 30 minutes; be one of the first five to loot it.")
note(61464, WM .. "Do the weekly 'Sparks of War: Voidstorm' (collect 100 Sparks of War) 5 times.")
note(61230, "Slayer's Rise: do 'Collecting Remains' (50 Void-Tainted Remains) 5 times. Remains drop much faster during the Void Scavenge event.")
note(61231, WM .. "Open 5 War Supply Crates in Midnight zones (air drops, marked on the map).")
note(61232, WM .. "Open 25 War Supply Crates in Midnight zones (air drops, marked on the map).")
note(62516, WM .. "In Slayer's Rise, kill a player still flying on their mount on the southern road at Path of Predation (your minimap must say Path of Predation).")
note(62493, "Win one Slayer's Rise epic battleground (Group Finder > PvP). Deminos Darktrance at Masters' Perch has the intro quest.")
note(62517, "Slayer's Rise battleground: kill the enemy faction's ultradon after they summon it at The Husk or Sparring Grounds.")
more("voidstorm", {61224, 61227, 61228, 61265, 61464, 61230, 61231, 61232, 62516, 62493, 62517})
more("eversong", {61221, 62190, 60888})
more("zulaman", {61222})
more("harandar", {61223})

note(62190, "Max reputation with all four Silvermoon Court factions: Blood Knights, Magisters, Farstriders and Shades of the Row. Eversong world quests and Court quests. Reward: Umbral Dragonhawk.")

-------------------------------------------------------------------------------
-- Coiled Isle: Captain Tokka fishing and Zul'jarra's Forces
-------------------------------------------------------------------------------
note(63629, "Fish the Coiled Isle until you've caught all 14 of its fish (Fishing Journal shows which are missing). Some only bite in specific pools.")
note(63632, "Fishing Journal: catch each of the eight listed Coiled Isle fish enough to reach 'Trophy' rank.")
note(63634, "Reach Bloodsworn Crew with Captain Tokka, buy The Coiled Huntress from Second Mate Sluggs (Tokka's Folly), equip it, then talk to Captain Tokka.")
note(63635, "Meta: Angler of The Coiled Isle, Captain Tokka's Crew, Toxic Trophies and Where Did You Get That?")
note(63510, "Fishing Journal: reach 2,500 Midnight Anglin' Score (new fish and bigger catches raise it).")
note(63838, "Zul'jarra's Forces renown 20: Coiled Isle world quests and special assignments, the weekly Bountiful Delve, Lair: Nymrissa Wavecaller. Quartermaster Jan'sari, Tokka's Landing.")
more("coiled", {63629, 63632, 63634, 63635, 63510, 63838, 63167})

-------------------------------------------------------------------------------
-- Kindo'jan's Labyrinth (delve-style, entrance in SE Eversong at 63.1, 72.3)
-------------------------------------------------------------------------------
local LAB = "Labyrinth of Kindo'jan (SE Eversong 63.1, 72.3). "
note(63717, LAB .. "Open every Sturdy Chest. Some sit behind loa seals that open at journey levels 3 and 5, plus a hidden Flooded Chamber with 5 more. Use a chest map.")
note(63720, LAB .. "Hexmasks unlock at journey rank 2: grab all 3 Elemental Hexmasks in one run.")
note(63719, LAB .. "Get the key from the Keeper of the Key and open the hidden locked door, 20 times.")
note(63728, LAB .. "Loot 50 Mislaid Treasures: the locked room has several each run.")
note(63723, LAB .. "Clear 100 chambers in total (a full run is 9).")
more("delves", {63717, 63720, 63719, 63728, 63723})

-------------------------------------------------------------------------------
-- How-to lines for achievements that were already listed but only showed the
-- game's own description
-------------------------------------------------------------------------------
local DELVES = "every Midnight delve (12) on Tier 4+ without running out of lives"
note(61711, "Run " .. DELVES .. " in a damage spec. Tier 4 is easy at current gear.")
note(61712, "Same as Damage Dealer, on a higher tier: check the tier in the criteria.")
note(61713, "Same as Damage Dealer, on a higher tier: check the tier in the criteria.")
note(61714, "Run " .. DELVES .. " in a healer spec (Brann DPS helps).")
note(61715, "Same as Healer, on a higher tier: check the tier in the criteria.")
note(61716, "Same as Healer, on a higher tier: check the tier in the criteria.")
note(61720, "Meta: Midnight Delver Damage Dealer, Tank and Healer (Tier 4+ in each role).")
note(61721, "Meta: the II versions for all three roles.")
note(62206, "Meta: the III versions for all three roles.")
note(61741, "Finish each Midnight delve's Stories achievement: run each delve until you've seen all its story variants (they rotate daily).")
note(61906, "Meta: Delve Loremaster, Curio Fanatic, Leave No Treasure Unfound and the season's Nemesis. Reward: Giganto Manis mount.")
note(61863, "Open every Sturdy Chest in Atal'Aman (VAchieve routes the known spots: follow the arrow inside).")
note(61893, "Open every Sturdy Chest in Parhelion Plaza (follow the arrow inside).")
note(61900, "Open every Sturdy Chest in Shadowguard Point (follow the arrow inside).")
-- Vaults of Atal'Utek
note(63601, "Vaults of Atal'Utek: kill the three Ancient Foes (Congealed Malice, Susarikk, Khu'tulak). One is up each week.")
note(63600, "Vaults: complete each of the six strikes (Purifying Earth and Sky, Underbelly, Overflowing Venom, Ruuk'jar's Clutch, Profane Pyres, Cursed Depths). They rotate.")
note(62600, "Vaults, Summoning Ritual event: deliver one Petrified Egg, one Spirit Urn and one Venomous Ooze.")
note(62649, "Vaults, Earth and Sky event: pick up the big wandering Soul Globes.")
note(62604, "Vaults, Cache of Three event: /dance while defending each stone (Many Faces, Poison, Shackles).")
note(63636, "Vaults: spend Corrosion on every talent at the Altar of Corrosion (earned from patrols, strikes and foes).")
note(63653, "Vaults: complete 250 patrols in total. Reward: Emerald Skyfang mount.")
note(63596, "Vaults: step on 1,000 Insidious Snakes (they swarm the tunnels; just walk over them).")
note(63630, "Meta: all ten Vaults of Atal'Utek achievements. Reward: Venomous Coiler mount.")
-- PvP world quests
note(61225, "Do each of the seven Midnight PvP world quests once (War Mode on for the tokens).")
note(61226, "Do each of the seven Midnight PvP world quests 10 times.")
-- Zul'Aman altar
note(62120, "Altar of Blessings (Zul'Aman): build bonds with all eight loa through their quests to unlock them for worship.")
note(62121, "Altar of Blessings: worship different loa and trigger each listed blessing effect at least once.")
-- zone metas
note(62256, "Meta: The Ultimate Predator, Explore Voidstorm, A Singular Problem, Treasures of Voidstorm, Thrill of the Chase.")
note(62260, "Meta: eight Harandar achievements (treasures, moths, exploration, lore and stories).")
note(61453, "Meta: Treasures and Explore Zul'Aman, Sacred Buffet Devotee, Tallest Tree in the Forest, Prosperous Plentitude.")
note(62386, "Meta: Forever Song plus the Harandar, Zul'Aman and Voidstorm metas. Reward: Brilliant Petalwing.")
