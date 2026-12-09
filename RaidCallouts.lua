-- Varuz_Forever: raid callouts (was the RaidCallouts addon).
--   A few seconds before a boss ability goes off, its callout ("SOAK IN 5")
--   shows big in the middle of the screen with the raid warning sound. Only
--   you see it. The timing comes from Deadly Boss Mods' timer bars.
--   /varuz rc opens a window with every callout, by raid and dungeon and by
--   boss. /rc turns the callouts on or off (the "Raid callouts" switch).
--
-- Callouts are matched on the spell ID of DBM's bar: DBM gives many bars
-- generic names ("Adds", "Pools", "Group Soaks"), so the name can't be used.
-- "lead" is how many seconds before the cast the callout shows.
-- While the RaidCallouts addon itself is loaded, it shows the callouts and
-- this one stays quiet (the window still opens).

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("RaidCallouts") -- timed under /varuz perf deep
local isSecret, safe = ns.isSecret, ns.safe
local P = ns.P or "|cffb059ffVaruz|r: "

local function on() return ns.F and ns.F("raidCallouts") end
local function num(v) return type(v) == "number" and not isSecret(v) and v or nil end

---------------------------------------------------------------------------
-- The callouts. Instances in the order they're shown, bosses in the order
-- you meet them. ej: Encounter Journal ids (for names in your language),
-- zone: the instance's map id (for "you're here"). spell is only the name to
-- show when the game hasn't loaded the spell yet; note is shown greyed.
---------------------------------------------------------------------------
local DATA = {
	{ kind = "Raids", name = "The Venomous Abyss", ej = 1320, zone = 3004, bosses = {
		{ name = "Nek'zali the Soulcoiler", ej = 2888, calls = {
			{ id = 1287426, spell = "Essence Rend", say = "Blue arrow to edges in 3 seconds.", lead = 3 },
			{ id = 1295397, spell = "Restless Amani", say = "KILL ADDS IN 5", lead = 5, note = "DBM: \"Adds\" (was 1297630 before Oct 2026)" },
			{ id = 1305421, spell = "Hungering Pyre", say = "SOAK PYRE IN 5", lead = 5 },
			{ id = 1284103, spell = "Possession Barrage", say = "STAY OFF TANK LINE IN 3", lead = 3 },
			{ id = 1298698, spell = "Residual Toll", say = "RAID DAMAGE IN 5", lead = 5 },
		} },
		{ name = "Entombed Sentinels", ej = 2874, calls = {
			{ id = 1284251, spell = "Venom Coagulation", say = "Green boss big add in 5", lead = 5 },
			{ id = 1288232, spell = "Unstable Miasma", say = "Red boss soak in 5", lead = 5 },
			{ id = 1284434, spell = "Toxic Droplets", say = "SOAK ORBS IN 5", lead = 5 },
		} },
		{ name = "The Lost Explorers", ej = 2894, calls = {
			{ id = 1296249, spell = "Explosive Surprise", say = "BOMB IN 3!", lead = 3 },
			{ id = 1292104, spell = "Mushroom Toss", say = "MUSHROOMS IN 3!", lead = 3 },
		} },
		{ name = "Vashnik the Malignant", ej = 2882, calls = {
			{ id = 1282509, spell = "Malignant Catalyst", say = "SOAK IN 5", lead = 5 },
			{ id = 1281907, spell = "Plague Froth", say = "WAVES IN 5", lead = 5 },
			{ id = 1302489, spell = "Stygian Burst", say = "WATCH FEET IN 3", lead = 3 },
		} },
		{ name = "Sszorak", ej = 2871, calls = {
			{ id = 1285425, spell = "Raging Crosswinds", say = "KNOCKBACK DEBUFFS IN 5", lead = 5 },
			{ id = 1305959, spell = "Venomous Surge", say = "SPREAD - CIRCLES IN 5", lead = 5 },
			{ id = 1285732, spell = "Howling Maelstrom", say = "PUSHBACK IN 5", lead = 5 },
		} },
		{ name = "The Twin Fangs", ej = 2887, calls = {
			{ id = 1294293, spell = "Surge", say = "AVOID FRONTAL IN 3", lead = 3 },
			{ id = 1290956, spell = "Stir the Depths", say = "WAVES IN 5", lead = 5 },
			{ id = 1290809, spell = "Coiling Ichor", say = "WATCH FEET IN 3", lead = 3 },
			{ id = 1290516, spell = "Ravenous Feast", say = "SOAK IN 5", lead = 5 },
			{ id = 1291404, spell = "Beckon Progeny", say = "ADDS IN 5", lead = 5 },
			{ id = 1306872, spell = "Barrage", say = "DODGE BARRAGE IN 3", lead = 3 },
		} },
		{ name = "The Coiled Altar", ej = 2883, calls = {
			{ id = 1286918, spell = "Eternal Nightfall", say = "BREAK SHIELD IN 5", lead = 5 },
			{ id = 1283485, spell = "Guillotine", say = "SOAK IN 5", lead = 5 },
			{ id = 1299266, spell = "Grim Guillotine", say = "SOAK IN 5", lead = 5 },
			{ id = 1286895, spell = "Gloombomb", say = "BOMB IN 3", lead = 3 },
			{ id = 1289900, spell = "Deathmarch", say = "MIND CONTROL IN 5", lead = 5 },
			{ id = 1286441, spell = "Spiritcackle", say = "KILL ADDS IN 5", lead = 5 },
			{ id = 1283832, spell = "Axegrinder", say = "DODGE IN 3", lead = 3 },
			{ id = 1299960, spell = "Toxic Deluge", say = "AVOID ORBS IN 3", lead = 3 },
			{ id = 1282487, spell = "Fangs of the Coiled Altar", say = "POOLS IN 3", lead = 3 },
			{ id = 1298381, spell = "Defilement of the Crucible", say = "POOLS IN 3", lead = 3 },
		} },
		{ name = "Ula'Tek", ej = 2895, calls = {
			{ id = 1292188, spell = "Caustic Waves", say = "WAVES in 5 SECONDS!", lead = 5 },
			{ id = 1300751, spell = "Call of the Serpent", say = "PICK UP EGGS IN 5 SECONDS!", lead = 5, note = "DBM: \"Hatch Eggs\"" },
			{ id = 1300530, spell = "Spectral Coils", say = "SOAK IN 5!", lead = 5, note = "DBM: \"Group Soaks\"" },
			{ id = 1286860, spell = "Rage of the Shackled", say = "KILL HEART IN 5", lead = 5 },
			{ id = 1301510, spell = "Circling Prey", say = "MOVE PLATFORMS IN 5", lead = 5, note = "DBM: \"Platform Break\"" },
			{ id = 1295905, spell = "Serpent's Bite", say = "GATHER TO SOAK IN 5", lead = 5 },
			{ id = 1298559, spell = "Gore Rattle", say = "SWITCH TO BIG ADD IN 5", lead = 5, note = "DBM: \"Summon Tail\"; ID unconfirmed" },
			{ id = 1296301, spell = "Mephitic Thrash", say = "DODGE CIRCLE IN 3", lead = 3 },
			{ id = 1302982, spell = "Virulent Spit", say = "DODGE SPIT IN 3", lead = 3 },
			{ id = 1286905, spell = "Fury Unleashed", say = "BURN - BERSERK IN 5", lead = 5, note = "stage 3; unconfirmed" },
			{ id = 1299757, spell = "Toxic Incubation", say = "HELP SOAK IN 5", lead = 5, note = "Mythic only" },
		} },
	} },
	{ kind = "Dungeons", name = "Altar of Fangs", ej = 1322, zone = 2993, bosses = {
		{ name = "Ravi", ej = 2878, calls = {
			{ id = 1309522, spell = "Ssscavenging", say = "BREAK SHIELD IN 5", lead = 5, new = true },
			{ id = 1296220, spell = "Triple Shot", say = "SPREAD IN 5", lead = 5, new = true },
			{ id = 1296050, spell = "Regurgitate", say = "DODGE WAVE IN 3", lead = 3, new = true },
			{ id = 1307894, spell = "Ravenous Stomp", say = "WATCH FEET - CIRCLES IN 3", lead = 3, new = true },
		} },
		{ name = "The Writhing Coil", ej = 2879, calls = {
			{ id = 1299940, spell = "Vindictive Onslaught", say = "AVOID FRONTAL IN 3", lead = 3, new = true },
			{ id = 1299053, spell = "Death Rattle", say = "LINES IN 3", lead = 3, new = true, note = "DBM: \"Lines\"" },
			{ id = 1300686, spell = "Assimilation", say = "SWITCH TARGET IN 5", lead = 5, new = true },
			{ id = 1310547, spell = "Toxic Atrophy", say = "INTERRUPT IN 3", lead = 3, new = true },
		} },
		{ name = "Zul'jan", ej = 2880, calls = {
			{ id = 1300876, spell = "Ritual of the Fang", say = "SOAK LINES IN 5", lead = 5, new = true, note = "DBM: \"Line Soaks\"" },
			{ id = 1301413, spell = "Boneslicer", say = "STAY OFF LINE IN 3", lead = 3, new = true, note = "DBM: \"Line Avoid\"" },
			{ id = 1301111, spell = "Axegrinder", say = "AVOID FRONTAL IN 3", lead = 3, new = true },
		} },
	} },
	{ kind = "Dungeons", name = "Den of Nalorakk", ej = 1311, zone = 2825, bosses = {
		{ name = "The Hoardmonger", ej = 2776, calls = {
			{ id = 1234233, spell = "Spoiled Supplies", say = "SOAK IN 5", lead = 5, new = true, note = "DBM: \"Soaks\"" },
			{ id = 1253268, spell = "Earthshatter Slam", say = "AVOID FRONTAL IN 3", lead = 3, new = true },
			{ id = 1235118, spell = "Ravenous Bellow", say = "RAID DAMAGE IN 5", lead = 5, new = true },
		} },
		{ name = "Sentinel of Winter", ej = 2777, calls = {
			{ id = 1235548, spell = "Glacial Torment", say = "DISPELS IN 5", lead = 5, new = true },
			{ id = 1235623, spell = "Raging Squall", say = "DODGE TORNADOS IN 3", lead = 3, new = true },
			{ id = 1235783, spell = "Shattering Frostspike", say = "ADDS IN 5", lead = 5, new = true },
			{ id = 1235656, spell = "Frozen Tempest", say = "PUSHBACK IN 5", lead = 5, new = true },
		} },
		{ name = "Nalorakk", ej = 2778, calls = {
			{ id = 1242860, spell = "Echoing Maul", say = "SPREAD IN 5", lead = 5, new = true },
			{ id = 1243011, spell = "Fury of the War God", say = "SOAK IN 5", lead = 5, new = true, note = "DBM: \"Soaks\"" },
		} },
	} },
	{ kind = "Dungeons", name = "Murder Row", ej = 1304, zone = 2813, bosses = {
		{ name = "Kystia Manaheart", ej = 2679, calls = {
			{ id = 1264095, spell = "Mirror Images", say = "CC THE IMAGES IN 5", lead = 5, new = true },
			{ id = 1253811, spell = "Fel Spray", say = "AVOID FRONTAL IN 3", lead = 3, new = true },
			{ id = 474240, spell = "Fel Nova", say = "WATCH FEET IN 3", lead = 3, new = true },
		} },
		{ name = "Zaen Bladesorrow", ej = 2680, calls = {
			{ id = 1214357, spell = "Fire Bomb", say = "BOMB IN 3", lead = 3, new = true },
			{ id = 474765, spell = "Same-Day Delivery", say = "WATCH FEET IN 3", lead = 3, new = true },
			{ id = 1218347, spell = "Murder in a Row", say = "BREAK LINE OF SIGHT IN 5", lead = 5, new = true, note = "DBM: \"Lines\"" },
			{ id = 474478, spell = "Killing Spree", say = "RAID DAMAGE IN 5", lead = 5, new = true },
		} },
		{ name = "Xathuux the Annihilator", ej = 2681, calls = {
			{ id = 474197, spell = "Demonic Rage", say = "RAID DAMAGE IN 5", lead = 5, new = true },
			{ id = 1214637, spell = "Axe Toss", say = "AXE TOSS IN 3", lead = 3, new = true, note = "DBM hasn't confirmed its target warning" },
		} },
		{ name = "Lithiel Cinderfury", ej = 2682, calls = {
			{ id = 1218203, spell = "Fingers of Gul'dan", say = "SPREAD - CIRCLES AND ADDS IN 5", lead = 5, new = true },
			{ id = 474408, spell = "Summon Vilefiend", say = "SWITCH TO BIG ADD IN 5", lead = 5, new = true },
			{ id = 1224478, spell = "Malefic Wave", say = "USE THE GATE IN 5", lead = 5, new = true },
		} },
	} },
	{ kind = "Dungeons", name = "The Blinding Vale", ej = 1309, zone = 2859, bosses = {
		{ name = "Lightblossom Trinity", ej = 2769, calls = {
			{ id = 1235564, spell = "Lightblossom Beam", say = "HELP SOAK IN 5", lead = 5, new = true, note = "DBM: \"Soaks\"" },
			{ id = 1234850, spell = "Lightsower Dash", say = "DODGE CHARGE IN 3", lead = 3, new = true },
		} },
		{ name = "Ikuzz the Light Hunter", ej = 2770, calls = {
			{ id = 1236746, spell = "Verdant Stomp", say = "KNOCKBACK IN 5", lead = 5, new = true },
			{ id = 1236709, spell = "Thorncaller Roar", say = "WATCH FEET - ROOTS IN 3", lead = 3, new = true },
			{ id = 1237091, spell = "Bloodthirsty Gaze", say = "FIXATE IN 5", lead = 5, new = true },
		} },
		{ name = "Lightwarden Ruia", ej = 2771, calls = {
			{ id = 1239825, spell = "Lightfire", say = "RUN OUT - POOLS IN 3", lead = 3, new = true },
			{ id = 1240098, spell = "Lightfall", say = "WATCH FEET IN 3", lead = 3, new = true },
			{ id = 1240222, spell = "Pulverizing Strikes", say = "LINES IN 3", lead = 3, new = true },
		} },
		{ name = "Ziekket", ej = 2772, calls = {
			{ id = 1246372, spell = "Awaken Lightbloom", say = "ADDS IN 5", lead = 5, new = true },
			{ id = 1253690, spell = "Lightbeam", say = "STAY OFF TANK LINE IN 3", lead = 3, new = true },
			{ id = 1246858, spell = "Lightbloom's Essence", say = "SOAK ORBS IN 5", lead = 5, new = true },
		} },
	} },
	{ kind = "Dungeons", name = "Voidscar Arena", ej = 1313, zone = 2923, bosses = {
		{ name = "Taz'Rah", ej = 2791, calls = {
			{ id = 1300259, spell = "Black Hole", say = "AVOID ORBS IN 3", lead = 3 },
			{ id = 1296963, spell = "Umbral Rupture", say = "WATCH FEET - POOLS IN 3", lead = 3 },
			{ id = 1222098, spell = "Nether Dash", say = "LINES IN 3 - DON'T STAND IN LINE", lead = 3 },
		} },
		{ name = "Atroxus", ej = 2792, calls = {
			{ id = 1263977, spell = "Noxious Breath", say = "AVOID FRONTAL IN 3", lead = 3 },
			{ id = 1226120, spell = "Poison Splash", say = "WATCH FEET - POOLS IN 3", lead = 3 },
			{ id = 1262497, spell = "Monstrous Roar", say = "RAID DAMAGE IN 3", lead = 3 },
			{ id = 1222371, spell = "Provoke Creeper", say = "SWITCH TO BIG ADD", lead = 3, note = "DBM starts it 3s after Roar: shows as the bar starts" },
		} },
		{ name = "Charonus", ej = 2793, calls = {
			{ id = 1227264, spell = "Cosmic Crash", say = "SPREAD IN 5", lead = 5 },
			{ id = 1282770, spell = "Unstable Singularity", say = "WATCH FEET - ORBS IN 3", lead = 3 },
			{ id = 1222758, spell = "Void Cascade", say = "AVOID BEAM IN 3", lead = 3 },
			{ id = 1263982, spell = "Gravitic Orbs", say = "GRAVITIC ORBS IN 5", lead = 5, note = "placeholder text" },
			{ id = 1311923, spell = "Dark Waves", say = "DARK WAVES IN 5", lead = 5, note = "placeholder text" },
		} },
	} },
	{ kind = "Dungeons", name = "Kings' Rest", ej = 1041, zone = 1762, bosses = {
		{ name = "The Golden Serpent", ej = 2165, calls = {
			{ id = 265773, spell = "Spit Gold", say = "Drop gold in 5", lead = 5, note = "DBM: \"Pools\"" },
			{ id = 265923, spell = "Lucre's Call", say = "Kill gold adds in 5", lead = 5, note = "DBM: \"Adds\"" },
			{ id = 1311987, spell = "Serpentine", say = "PUSHBACK IN 5", lead = 5, new = true },
		} },
		{ name = "Mchimba the Embalmer", ej = 2171, calls = {
			{ id = 1311956, spell = "Burn Corruption", say = "POOLS IN 3", lead = 3, new = true },
			{ id = 267618, spell = "Drain Fluids", say = "DEBUFFS IN 5", lead = 5, new = true },
			{ id = 267702, spell = "Entomb", say = "ENTOMB IN 5 - FREE THEM", lead = 5, new = true },
			{ id = 1312146, spell = "Awakening Slam", say = "RAID DAMAGE IN 5", lead = 5, new = true },
		} },
		{ name = "The Council of Tribes", ej = 2170, calls = {
			{ id = 267494, spell = "Barrel Through", say = "GROUP SOAK IN 5", lead = 5, new = true },
			{ id = 266206, spell = "Whirling Axes", say = "DODGE AXES IN 3", lead = 3, new = true },
			{ id = 266231, spell = "Severing Axe", say = "DEBUFF IN 5", lead = 5, new = true },
			{ id = 267273, spell = "Poison Nova", say = "INTERRUPT IN 3", lead = 3, new = true },
			{ id = 267060, spell = "Totems", say = "SWITCH TO TOTEMS IN 5", lead = 5, new = true },
		} },
		{ name = "Dazar, the First King", ej = 2172, calls = {
			{ id = 1303115, spell = "Aerial Smash", say = "SPREAD IN 5", lead = 5, new = true },
			{ id = 1303327, spell = "Quaking Leap", say = "SPREAD IN 5", lead = 5, new = true },
			{ id = 1303267, spell = "Gilded Destruction", say = "RAID DAMAGE IN 5", lead = 5, new = true },
			{ id = 269369, spell = "Deadly Roar", say = "INTERRUPT IN 3", lead = 3, new = true },
		} },
	} },
	{ kind = "Dungeons", name = "Ruby Life Pools", ej = 1202, zone = 2521, bosses = {
		{ name = "Melidrussa Chillworn", ej = 2488, calls = {
			{ id = 1307308, spell = "Chillstorm", say = "RUN OUT IN 3", lead = 3, new = true },
			{ id = 1307297, spell = "Hailburst", say = "DODGE IN 3", lead = 3, new = true },
		} },
		{ name = "Kokia Blazehoof", ej = 2485, calls = {
			{ id = 372110, spell = "Molten Boulder", say = "DODGE BOULDER IN 3", lead = 3, new = true },
			{ id = 372864, spell = "Ritual of Blazebinding", say = "KILL ADD IN 5", lead = 5, new = true },
		} },
		{ name = "Kyrakka and Erkhart Stormvein", ej = 2503, calls = {
			{ id = 381602, spell = "Inferno Spit", say = "POOLS IN 3", lead = 3, new = true },
			{ id = 381525, spell = "Roaring Firebreath", say = "AVOID BREATH IN 3", lead = 3, new = true },
			{ id = 381517, spell = "Winds of Change", say = "WINDS PUSH %s IN 3", lead = 3, new = true,
				cycle = { "NORTH-WEST", "SOUTH-WEST", "SOUTH-EAST", "NORTH-EAST" }, note = "Always NW, SW, SE, NE, from the pull" },
			{ id = 381516, spell = "Interrupting Cloudburst", say = "STOP CASTING IN 3", lead = 3, new = true },
		} },
	} },
	{ kind = "Dungeons", name = "Temple of Sethraliss", ej = 1030, zone = 1877, bosses = {
		{ name = "Adderis and Aspix", ej = 2142, calls = {
			{ id = 1288049, spell = "Thunder and Lightning", say = "SOAK IN 5", lead = 5 },
			{ id = 1311805, spell = "Tempest Winds", say = "POOLS IN 3", lead = 3 },
			{ id = 1289059, spell = "Gale Force", say = "PUSHBACK IN 5", lead = 5 },
		} },
		{ name = "Merektha", ej = 2143, calls = {
			{ id = 264172, spell = "Burrow", say = "BURROW - PHASE IN 5", lead = 5 },
			{ id = 1290029, spell = "Knot of Snakes", say = "KILL SNAKE KNOTS IN 5", lead = 5 },
			{ id = 1289109, spell = "Thunderspit", say = "RUN OUT - POOLS IN 3", lead = 3 },
			{ id = 1289205, spell = "Hatch", say = "ADDS IN 5", lead = 5 },
			{ id = 1293048, spell = "Serpent Storm", say = "KNOCKBACK IN 5", lead = 5 },
		} },
		{ name = "Galvazzt", ej = 2144, calls = {
			{ id = 1309525, spell = "Induction", say = "RAID DAMAGE IN 5", lead = 5 },
			{ id = 1291618, spell = "Lightning Spire", say = "SOAK BEAM IN 5", lead = 5 },
		} },
		{ name = "Avatar of Sethraliss", ej = 2145, calls = {
			{ id = 1301202, spell = "Defiling Taint", say = "DEFILING TAINT IN 5", lead = 5, note = "placeholder text" },
		} },
	} },
	{ kind = "Lairs", name = "Tidebound Grotto", ej = 1317, zone = 2987, bosses = {
		{ name = "Nymrissa Wavecaller", ej = 2849, calls = {
			{ id = 1276710, spell = "Alluring Bubble", say = "KILL ADDS IN 5", lead = 5, note = "DBM: \"Adds\"" },
		} },
	} },
	{ kind = "Lairs", name = "The Unbinding of Kith'ix", ej = 1324, zone = 3095, bosses = {
		{ name = "Kith'ix", ej = 2896, calls = {
			{ id = 1304424, spell = "Extinguish", say = "MOVE TO YELLOW ORB IN 5", lead = 5 },
			{ id = 1302951, spell = "Suffocating Darkness", say = "FIND SHIELD IN 5", lead = 5 },
			{ id = 1304045, spell = "Unspeakable Horrors", say = "RUN OUT IN 5", lead = 5 },
			{ id = 1308873, spell = "Null Gate", say = "RUN OUT IN 5", lead = 5 },
			{ id = 1301511, spell = "Voidswarm", say = "KILL ADDS IN 5", lead = 5 },
			{ id = 1303681, spell = "Twisted Appendage", say = "DODGE TENTACLES IN 3", lead = 3 },
			{ id = 1301479, spell = "Eightfold Eclipse", say = "BURN BOSS - ECLIPSE IN 5!", lead = 5, note = "phase 2 soft enrage" },
		} },
	} },
}

local BY_SPELL = {}
for _, inst in ipairs(DATA) do
	for _, boss in ipairs(inst.bosses) do
		for _, c in ipairs(boss.calls) do BY_SPELL[c.id] = c end
	end
end

-- A callout with a cycle says the next step of a fixed order (Winds of
-- Change's directions). Each pull starts from the first.
local cycleAt = {}
local function sayNow(c)
	if not c.cycle then return c.say end
	local n = cycleAt[c.id] or 0
	cycleAt[c.id] = n + 1
	return c.say:format(c.cycle[n % #c.cycle + 1])
end
-- (the window shows the whole order)
local function sayAll(c)
	if not c.cycle then return c.say end
	return c.say:format(table.concat(c.cycle, " > "))
end
local pullWatch = CreateFrame("Frame")
pullWatch:RegisterEvent("ENCOUNTER_START")
pullWatch:RegisterEvent("ENCOUNTER_END")
pullWatch:SetScript("OnEvent", function() wipe(cycleAt) end)

---------------------------------------------------------------------------
-- The popup: big text in the middle, the raid warning sound.
---------------------------------------------------------------------------
local POPUP_DURATION = 3
local popup = CreateFrame("Frame", nil, UIParent)
popup:SetSize(900, 100)
popup:SetPoint("CENTER", UIParent, "CENTER", 0, 150)
popup:SetFrameStrata("HIGH")
popup:Hide()
local popupText = popup:CreateFontString(nil, "OVERLAY")
popupText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 48, "OUTLINE")
popupText:SetTextColor(1, 1, 1)
popupText:SetPoint("CENTER")
popupText:SetJustifyH("CENTER")

local hideTimer
local function announce(text)
	popupText:SetText(text)
	popup:Show()
	if SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
	if hideTimer then hideTimer:Cancel() end
	hideTimer = C_Timer.NewTimer(POPUP_DURATION, function()
		popup:Hide()
		hideTimer = nil
	end)
end

---------------------------------------------------------------------------
-- DBM's timer bars
---------------------------------------------------------------------------
local active = {} -- DBM bar id -> { callout, ticker }
local function cancel(id)
	local e = active[id]
	if e then
		e.ticker:Cancel()
		active[id] = nil
	end
end

local function schedule(id, c, left)
	cancel(id)
	local delay = left - c.lead
	if delay <= 0 then announce(sayNow(c)) return end
	active[id] = { callout = c, ticker = C_Timer.NewTimer(delay, function()
		active[id] = nil
		if on() then announce(sayNow(c)) end
	end) }
end

-- DBM_TimerBegin: id, msg, timer, icon, simpType, spellId, colorId, modId, keep, fade, name, ...
local function timerBegin(_, id, _, timer, _, _, spellId)
	if not on() or id == nil or isSecret(id) then return end
	local c = num(spellId) and BY_SPELL[spellId]
	local t = num(timer)
	if c and t then schedule(id, c, t) end
end
local function timerStop(_, id)
	if id == nil or isSecret(id) then return end
	cancel(id)
end
local function timerUpdate(_, id, elapsed, total)
	if id == nil or isSecret(id) then return end
	local e = active[id]
	if not e then return end
	schedule(id, e.callout, (num(total) or 0) - (num(elapsed) or 0))
end

local hooked = false
local function hookDBM()
	if hooked or not (DBM and DBM.RegisterCallback) then return end
	-- the RaidCallouts addon itself shows them while it's loaded
	if ns.addonOn and ns.addonOn("RaidCallouts") then return end
	hooked = true
	DBM:RegisterCallback("DBM_TimerBegin", timerBegin)
	DBM:RegisterCallback("DBM_TimerStop", timerStop)
	DBM:RegisterCallback("DBM_TimerUpdate", timerUpdate)
end

---------------------------------------------------------------------------
-- The window: instances and bosses on the left, the boss's callouts on the right.
---------------------------------------------------------------------------
local ACCENT = { 0.69, 0.35, 1 }
local W, LEFT_W, ROW_L, ROW_R = 680, 230, 20, 30
local win, selInst, selBoss
local leftRows, rightRows = {}, {}

local function instName(inst)
	local n = EJ_GetInstanceInfo and safe(EJ_GetInstanceInfo, inst.ej)
	return (type(n) == "string" and not isSecret(n) and n ~= "") and n or inst.name
end
local function bossName(boss)
	local n = EJ_GetEncounterInfo and safe(EJ_GetEncounterInfo, boss.ej)
	return (type(n) == "string" and not isSecret(n) and n ~= "") and n or boss.name
end
local function spellName(c)
	local n = C_Spell and C_Spell.GetSpellName and safe(C_Spell.GetSpellName, c.id)
	return (type(n) == "string" and not isSecret(n) and n ~= "") and n or c.spell
end
local function spellIcon(c)
	local t = C_Spell and C_Spell.GetSpellTexture and safe(C_Spell.GetSpellTexture, c.id)
	if isSecret(t) or not t then return "Interface\\Icons\\INV_Misc_QuestionMark" end
	return t
end

-- The instance you're in, if it has callouts.
local function hereInst()
	if not GetInstanceInfo then return nil end
	local id = num(select(8, safe(GetInstanceInfo)))
	if not id then return nil end
	for _, inst in ipairs(DATA) do if inst.zone == id then return inst end end
end

local function status()
	if ns.addonOn and ns.addonOn("RaidCallouts") then
		return "|cffffd200The RaidCallouts addon is loaded and shows these. Turn it off in AddOns to use this one.|r"
	end
	if not DBM then return "|cffff6666Deadly Boss Mods isn't loaded: callouts need its timer bars.|r" end
	if not on() then return "|cffaaaaaaCallouts are off. Tick the box to turn them on.|r" end
	return "|cff66dd66On: a callout shows the set seconds before the cast.|r"
end

local refresh

local function leftRow(i)
	local r = leftRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, win.left)
	r:SetHeight(ROW_L)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_L)
	r:SetPoint("RIGHT", win.left, "RIGHT", 0, 0)
	r.sel = r:CreateTexture(nil, "BACKGROUND")
	r.sel:SetAllPoints()
	r.sel:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.25)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.text:SetPoint("LEFT", 6, 0)
	r.text:SetPoint("RIGHT", -30, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.count = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.count:SetPoint("RIGHT", -6, 0)
	r:SetScript("OnClick", function(self)
		if self.boss then
			selBoss = self.boss
		elseif self.inst then
			if selInst == self.inst then return end
			selInst, selBoss = self.inst, self.inst.bosses[1]
		end
		refresh()
	end)
	leftRows[i] = r
	return r
end

local function rightRow(i)
	local r = rightRows[i]
	if r then return r end
	r = CreateFrame("Frame", nil, win.right)
	r:SetHeight(ROW_R)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_R)
	r:SetPoint("RIGHT", win.right, "RIGHT", 0, 0)
	r:EnableMouse(true)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(22, 22)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.spell = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	r.spell:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 1)
	r.spell:SetWidth(150)
	r.spell:SetJustifyH("LEFT")
	r.spell:SetWordWrap(false)
	r.note = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.note:SetPoint("TOPLEFT", r.spell, "BOTTOMLEFT", 0, -1)
	r.note:SetWidth(150)
	r.note:SetJustifyH("LEFT")
	r.note:SetWordWrap(false)
	r.say = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.say:SetPoint("LEFT", r.icon, "RIGHT", 164, 0)
	r.say:SetPoint("RIGHT", -88, 0)
	r.say:SetJustifyH("LEFT")
	r.say:SetWordWrap(false)
	r.lead = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.lead:SetPoint("RIGHT", -52, 0)
	r.test = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
	r.test:SetSize(44, 18)
	r.test:SetPoint("RIGHT", -4, 0)
	r.test:SetText("Test")
	r.test:SetScript("OnClick", function() if r.c then announce(sayNow(r.c)) end end)
	r:SetScript("OnEnter", function(self)
		if not self.c then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.c.id) then GameTooltip:AddLine(self.c.spell) end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Callout: |cffffffff" .. sayAll(self.c) .. "|r", 0.69, 0.35, 1, true)
		if self.c.cycle then GameTooltip:AddLine("Each cast says the next one, in that order. Test steps through them.", 0.7, 0.7, 0.7, true) end
		GameTooltip:AddLine(self.c.lead .. " seconds before the cast. Spell " .. self.c.id .. ".", 0.7, 0.7, 0.7, true)
		if self.c.note then GameTooltip:AddLine(self.c.note, 0.7, 0.7, 0.7, true) end
		if self.c.new then GameTooltip:AddLine("Added from DBM's boss module: not tried in a run yet.", 1, 0.82, 0.2, true) end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	rightRows[i] = r
	return r
end

function refresh()
	if not (win and win:IsShown()) then return end
	local here = hereInst()
	selInst = selInst or here or DATA[1]
	selBoss = selBoss or selInst.bosses[1]

	-- left: Raids / Dungeons / Lairs, each instance; the open one's bosses under it
	local n, lastKind = 0, nil
	local function add() n = n + 1 local r = leftRow(n) r.inst, r.boss = nil, nil r:Enable() r.count:SetText("") r.sel:Hide() r:Show() return r end
	for _, inst in ipairs(DATA) do
		if inst.kind ~= lastKind then
			lastKind = inst.kind
			local r = add()
			r:Disable()
			r.text:SetText(inst.kind)
			r.text:SetFontObject("GameFontNormalSmall")
			r.text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
			r.text:SetPoint("LEFT", 4, -3)
		end
		local r = add()
		r.inst = inst
		r.text:SetFontObject("GameFontHighlightSmall")
		r.text:SetPoint("LEFT", 12, 0)
		local open = inst == selInst
		r.text:SetText((open and "- " or "+ ") .. instName(inst) .. (inst == here and "  |cff66dd66(here)|r" or ""))
		r.text:SetTextColor(1, 1, 1)
		local total = 0
		for _, b in ipairs(inst.bosses) do total = total + #b.calls end
		r.count:SetText(total)
		if open then
			for _, boss in ipairs(inst.bosses) do
				local br = add()
				br.boss = boss
				br.text:SetFontObject("GameFontHighlightSmall")
				br.text:SetPoint("LEFT", 26, 0)
				br.text:SetText(bossName(boss))
				br.text:SetTextColor(boss == selBoss and 1 or 0.8, boss == selBoss and 0.82 or 0.8, boss == selBoss and 0.2 or 0.8)
				br.count:SetText(#boss.calls)
				br.sel:SetShown(boss == selBoss)
			end
		end
	end
	for i = n + 1, #leftRows do leftRows[i]:Hide() end

	-- right: the boss's callouts
	win.bossTitle:SetText(bossName(selBoss))
	win.bossSub:SetText(instName(selInst) .. "  -  " .. #selBoss.calls .. (#selBoss.calls == 1 and " callout" or " callouts"))
	for i, c in ipairs(selBoss.calls) do
		local r = rightRow(i)
		r.c = c
		r.icon:SetTexture(spellIcon(c))
		r.spell:SetText(spellName(c))
		r.note:SetText(c.note or "")
		if c.note then
			r.spell:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 3)
		else
			r.spell:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -5)
		end
		r.say:SetText(sayAll(c))
		r.lead:SetText(c.lead .. "s")
		r:Show()
	end
	for i = #selBoss.calls + 1, #rightRows do rightRows[i]:Hide() end

	win.check:SetChecked(ns.featureWanted and ns.featureWanted("raidCallouts"))
	win.status:SetText(status())
end

local function build()
	-- tall enough for the longest list on either side, so nothing scrolls
	local leftMax, rightMax = 0, 0
	local kinds = {}
	for _, inst in ipairs(DATA) do
		kinds[inst.kind] = true
		leftMax = math.max(leftMax, #inst.bosses)
		for _, b in ipairs(inst.bosses) do rightMax = math.max(rightMax, #b.calls) end
	end
	local nKinds = 0
	for _ in pairs(kinds) do nKinds = nKinds + 1 end
	local leftH = (nKinds + #DATA + leftMax) * ROW_L
	local rightH = 44 + rightMax * ROW_R
	local H = 60 + math.max(leftH, rightH) + 52

	win = CreateFrame("Frame", "VaruzForeverRaidCallouts", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	win:SetSize(W, H)
	win:SetPoint("CENTER")
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	if win.SetBackdrop then
		win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		win:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
		win:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)
	end
	tinsert(UISpecialFrames, "VaruzForeverRaidCallouts")
	win:Hide()

	win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	win.title:SetPoint("TOPLEFT", 12, -10)
	win.title:SetText("Raid callouts")
	win.title:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	local help = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	help:SetPoint("TOPLEFT", 12, -30)
	help:SetPoint("RIGHT", -12, 0)
	help:SetJustifyH("LEFT")
	help:SetText("A few seconds before each ability, its callout shows big in the middle of your screen, with the raid warning sound. Only you see it. Hover a row for the spell; Test shows its callout.")

	win.left = CreateFrame("Frame", nil, win)
	win.left:SetPoint("TOPLEFT", 10, -60)
	win.left:SetSize(LEFT_W, leftH)
	local divider = win:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.3)
	divider:SetPoint("TOPLEFT", win.left, "TOPRIGHT", 8, 0)
	divider:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", LEFT_W + 18, 44)
	divider:SetWidth(1)

	win.bossTitle = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	win.bossTitle:SetPoint("TOPLEFT", win.left, "TOPRIGHT", 20, 0)
	win.bossSub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.bossSub:SetPoint("TOPLEFT", win.bossTitle, "BOTTOMLEFT", 0, -3)
	local function heading(text, x, anchor)
		local h = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		h:SetPoint(anchor or "TOPLEFT", win.left, "TOPRIGHT", x, -34)
		h:SetText(text)
		return h
	end
	heading("Ability", 52)
	heading("Callout", 52 + 160)
	local lh = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	lh:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12 - 52, -94)
	lh:SetText("Lead")

	win.right = CreateFrame("Frame", nil, win)
	win.right:SetPoint("TOPLEFT", win.left, "TOPRIGHT", 20, -48)
	win.right:SetPoint("RIGHT", win, "RIGHT", -12, 0)
	win.right:SetHeight(rightMax * ROW_R)

	win.check = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
	win.check:SetSize(24, 24)
	win.check:SetPoint("BOTTOMLEFT", 8, 12)
	local cl = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cl:SetPoint("LEFT", win.check, "RIGHT", 2, 0)
	cl:SetText("Show callouts in fights")
	win.check:SetScript("OnClick", function(self)
		if ns.setFeature then ns.setFeature("raidCallouts", self:GetChecked() and true or false) end
		refresh()
	end)
	win.status = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	win.status:SetPoint("LEFT", cl, "RIGHT", 16, 0)
	win.status:SetPoint("RIGHT", win, "RIGHT", -12, 0)
	win.status:SetJustifyH("LEFT")

	win:SetScript("OnShow", function() refresh() end)
	win:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	win:SetScript("OnEvent", function(self) if self:IsShown() then refresh() end end)
end

local function toggle()
	if not win then build() end
	if win:IsShown() then win:Hide() return end
	-- open on the instance you're in, when it has callouts
	local here = hereInst()
	if here and here ~= selInst then selInst, selBoss = here, here.bosses[1] end
	win:Show()
	win:Raise()
end

---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
	hookDBM()
	-- /rc turns them on and off, like the RaidCallouts addon did (it keeps /rc while it's loaded)
	if not (ns.addonOn and ns.addonOn("RaidCallouts")) and not SlashCmdList.RAIDCALLOUTS then
		SLASH_VARUZRAIDCALLOUTS1 = "/rc"
		SlashCmdList.VARUZRAIDCALLOUTS = function(msg)
			msg = (msg or ""):lower():match("^%s*(.-)%s*$")
			if msg == "show" or msg == "list" then toggle() return end
			local now = not (ns.featureWanted and ns.featureWanted("raidCallouts"))
			if ns.setFeature then ns.setFeature("raidCallouts", now) end
			print(P .. "raid callouts are now " .. (now and "|cff66dd66on|r" or "|cffff6666off|r") .. ". /varuz rc lists them.")
		end
	end
end)
ns.OnFeatureChanged(function(k, v)
	if k ~= "raidCallouts" then return end
	if v then hookDBM() else for id in pairs(active) do cancel(id) end end
	if win and win:IsShown() then refresh() end
end)

ns.RaidCallouts = { Toggle = toggle, Announce = announce, DATA = DATA }
