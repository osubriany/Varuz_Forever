-- Varuz_Forever GearAdvisor: spec profiles. Everything is in estimated DPS.
-- Add a spec by adding an entry keyed by its specialization ID.
--
-- Sources (Beast Mastery, patch 12.1.7, Midnight Season 2):
--   * Stat weights: SimulationCraft via MythicSim, single target, 4 Dec 2026
--     (DPS per point, baseline 265,999 DPS).
--   * Stat order: Method (3 Dec) and Wowhead (27 Nov): Agility, then Mastery
--     and Crit, then Haste and Versatility.
--   * Tier values: Wowhead. 2-piece 1.5% single target / 4% AoE; the 4-piece
--     adds 3% single target / 7% AoE.
--   * Trinket ranks: Wowhead's raid tier list (S/A/B/C/D) and Method's picks.
--     Effect numbers come from each item's own tooltip, so they scale with
--     its item level.
--   * Diminishing returns (level 90): 46 rating = 1% Crit/Mastery, 44 Haste,
--     54 Versatility. Past 30% (from rating, before the penalty) each further
--     10% is worth 10% less: 30-40 x0.9, 40-50 x0.8, 50-60 x0.7, 60-80 x0.6,
--     80-200 x0.5; capped at 126% (Wowhead, MythicDrake, Maxroll).
local ADDON, ns = ...
ns.GearAdvisorProfiles = ns.GearAdvisorProfiles or {}

ns.GearAdvisorProfiles[253] = {
	name = "Beast Mastery",
	baseDps = 265999,
	weights = {
		agility = 69.25, mastery = 45.91, crit = 44.41, vers = 37.84, haste = 37.14,
		-- Weapon damage is first in both guides; no published number. A guess,
		-- per point of the weapon's DPS (tune: /varuz gear weight wdps <n>).
		wdps = 30,
	},
	-- AoE / Mythic+: Crit moves above Haste and Versatility (Method).
	aoeWeights = { agility = 69.25, mastery = 45.91, crit = 44.41, vers = 36.5, haste = 36.5, wdps = 30 },
	-- Stat targets: none for BM this season (no caps or breakpoints published).
	-- Shape: { stat = { pct = 30, below = 1.3, above = 0.6 } }
	goals = {},
	armor = 3,                                   -- Mail
	weapons = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true },
	-- Tier (Wowhead): each step's share of DPS, added when reached.
	tier = { [2] = 0.015, [4] = 0.03 },
	aoeTier = { [2] = 0.04, [4] = 0.07 },
	socket = 0.004,      -- an empty socket: a Mastery/Crit gem, share of DPS
	syncCooldowns = { [90] = true, [120] = true }, -- line up with Bestial Wrath
	syncBonus = 1.15,
	-- Effects nobody has published a proc rate for:
	procUptime = 0.25,     -- "chance to grant X" with no duration in the text
	defaultPpm = 2,        -- procs a minute when nothing is known (the listed rates run 2-6)
	venomUptime = 0.30,    -- Venomcursed "+X to one stat, -Y to the others for 12 sec"
	procsPerMinute = 2,    -- "chance to deal X damage", rate unknown
	aoeTargets = 4,        -- AoE mode: enemies an AoE effect hits
	maxEmbellish = 2,
	-- Gems and enchants (Wowhead BM "Gems & Enchants", 12.1.7, and the items'
	-- own tooltips). The finishing step picks among these for each socket and
	-- slot against the set's totals, so diminishing returns choose the stats.
	-- Wowhead's pick: one Powerful Eversong Diamond, one each of the four
	-- colors (the diamond adds 0.15% crit effectiveness per unique color),
	-- the rest Deadly or Quick Amethyst.
	diamondCritEffPerColor = 0.15,
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
	},
	-- by slot (11 = both rings). critEff: crits deal X% more. noDps: no damage
	-- (still listed when the slot has no enchant at all).
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Forest Hunter's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		-- 139 of a random secondary for 15 sec (highest when above 80% health); rate unknown
		[16] = { { name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.002 } },
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,       -- item levels per upgrade step (estimate)
	crestsPerStep = 20,    -- crests one upgrade rank costs (Midnight Season 1)

	-- Known items, by item ID. share: what the effect alone is worth (as a
	-- share of DPS) at refIlvl. The item's own stats are scored separately.
	-- Calibrated so whole trinkets of equal item level land in Wowhead's
	-- order: S about 9% of DPS in all, A 7.5%, B 6.5%, C 5.5%, D 4.5%.
	-- ref: the first number in the item's effect text at refIlvl; the effect
	-- scales with this item's own number (nil: by item level instead).
	-- aoe: multiplier in AoE mode.
	known = {
		[281215] = { share = 0.043, ref = 35, refIlvl = 341, aoe = 1.3, rank = "S", note = "S tier (Wowhead), Method's top passive: stacking Crit, best in AoE" },
		[270175] = { share = 0.066, ref = 480, refIlvl = 344, aoe = 1.0, rank = "S", note = "S tier on-use Agility: line it up with Bestial Wrath" },
		[270168] = { share = 0.062, ref = 1360484, refIlvl = 344, aoe = 1.25, rank = "S", note = "S tier burst on-use (4 min): use at the end of Liquid Luster" },
		[270165] = { share = 0.026, ref = 131, refIlvl = 341, aoe = 1.0, rank = "A", note = "A tier: stacking Haste proc" },
		[270173] = { share = 0.025, ref = 50541, refIlvl = 344, aoe = 0.8, rank = "A", note = "A tier: execute-scaling damage proc (single target)" },
		[159617] = { share = 0.025, ref = 709, refIlvl = 341, aoe = 1.0, rank = "A", note = "A tier on-use Versatility" },
		[273796] = { share = 0.024, ref = 992, refIlvl = 341, aoe = 1.0, rank = "A", note = "A tier on-use random secondary" },
		[270164] = { share = 0.024, refIlvl = 341, aoe = 1.0, rank = "A", note = "A tier: random secondary procs (not readable from the tooltip)" },
		[250215] = { share = 0.024, ref = 709, refIlvl = 341, aoe = 1.0, rank = "A", note = "A tier on-use Crit" },
		[270166] = { share = 0.016, refIlvl = 341, aoe = 1.5, rank = "B", note = "B tier: damage burst every 15 attacks, better in AoE" },
		[273797] = { share = 0.015, refIlvl = 341, aoe = 1.1, rank = "B", note = "B tier on-use banner (stand within 12 yd)" },
		[250228] = { share = 0.015, ref = 199, refIlvl = 341, aoe = 1.0, rank = "B", note = "B tier: stacking Crit proc" },
		[193757] = { share = 0.014, refIlvl = 341, aoe = 1.0, rank = "B", note = "B tier: Ruby Whelpling helper" },
		[246304] = { share = 0.015, ref = 144, refIlvl = 246, aoe = 1.0, rank = "B", note = "B tier crafted Darkmoon trinket (counts as an embellishment)" },
		[274493] = { share = 0.006, ref = 395, refIlvl = 328, aoe = 1.0, rank = "C", note = "C tier" },
		[250214] = { share = 0.006, ref = 118, refIlvl = 341, aoe = 1.0, rank = "C", note = "C tier Mastery stick (more in its light beam)" },
		[250259] = { share = 0.005, refIlvl = 341, rank = "C", note = "C tier" },
		[250225] = { share = 0.005, refIlvl = 341, rank = "C", note = "C tier" },
		[158374] = { share = 0.005, refIlvl = 341, rank = "C", note = "C tier" },
		[246305] = { share = 0.005, refIlvl = 246, rank = "C", note = "C tier crafted Darkmoon trinket" },
		[246307] = { share = 0.005, refIlvl = 246, rank = "C", note = "C tier crafted Darkmoon trinket" },
		[274496] = { share = 0.005, refIlvl = 341, rank = "C", note = "C tier" },
		[274497] = { share = 0.005, refIlvl = 341, rank = "C", note = "C tier" },
		[241340] = { share = 0.0, refIlvl = 341, rank = "D", note = "D tier: little for BM" },
		[246306] = { share = 0.0, refIlvl = 246, rank = "D", note = "D tier crafted Darkmoon trinket" },
		[280123] = { share = 0.0, refIlvl = 341, rank = "D", note = "D tier" },
		-- Non-trinkets Wowhead calls out ("cantrip items" worth crests):
		[268265] = { share = 0.012, ref = 434, refIlvl = 344, aoe = 1.0, note = "Aqirbane Reliquary: BiS neck (random secondary proc)" },
		[268207] = { share = 0.010, ref = 378, refIlvl = 344, aoe = 1.0, note = "Caustic Repose Greatbow: BiS weapon (Crit proc)" },
		-- From your bags (Wowhead tooltips, 5 Dec): unranked; parsed from their text.
		--   Sylvan Wakrapuku: 3 hits a proc (parser counts "three times").
		--   Lost Idol of the Hash'ey, Loa Worshiper's Band: random Loa buff/avatar, no numbers: "sim it".
		--   World Tender's Barkclasp + Rootslippers: their 2-piece is read as a set bonus.
		[281029] = { share = 0.003, ref = 6884, refIlvl = 334, aoe = 3.0, note = "Band of the Swarmcaller: AoE damage proc" },
	},
	-- Proc rates (procs a minute, average; RPPM), from Wowhead spell tooltips
	-- for 12.1.x, gathered by the user's research (5 Dec). hasted: the rate
	-- rises with Haste. Calibrated items above keep their calibrated value;
	-- these rates are used when an item's effect is read from its tooltip.
	rppm = {
		[281215] = { ppm = 20, hasted = true },  -- Twisted Horror's Tendril (stacking Crit, 15 s)
		[270165] = { ppm = 6, hasted = true },   -- Keeper's Seething Core (12 s Haste, overlaps)
		[270164] = { ppm = 3 },                  -- Gebbo's Bottomless Bag (750 ms ICD)
		[270173] = { ppm = 3 },                  -- Zul'jin's Guillotine Technique
		[193757] = { ppm = 2 },                  -- Ruby Whelp Shell (was ~1 before 22 Sep)
		[158374] = { ppm = 20 },                 -- Tiny Electromental in a Jar (charges; bolt every 12)
		[270166] = { ppm = 1 },                  -- Vashnik's Sanguine Rancor: ~15 stacks a minute, 1 eruption
		[270175] = { ppm = 18, hasted = true },  -- Voracious Heart of Ula'tek (passive, during its 20 s buff)
	},
	-- Embellishments, by words in their effect text (crafted gear). ppm as above.
	-- Known rates without verified text to match (not used yet): Adorned Fang ~4
	-- (Haste), Snakeskin Lining ~3 (DoT), Polished Ammolite ~3 (stacking Crit),
	-- Coiled Snake-Eye ~6 (guns only).
	embellish = {
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: primary stat proc for you and an ally (Wowhead's top BM embellishment)" },
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone (+50% while on a Prey Hunt outdoors)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Holy Priest (patch 12.1.7, Midnight Season 2). Everything is in estimated HPS.
-- The two sets are raid ("st") and Mythic+ ("aoe").
--
-- Sources:
--   * Stat order: Method (Grafe, 10 Dec 2026). Raid: Crit > Mastery >
--     Versatility > Haste. Mythic+: Haste > Versatility = Crit > Mastery.
--     Item level (Intellect) matters most.
--   * No published sim stat weights for Holy (MythicSim shows none). The
--     weights below are ESTIMATES in Method's order, scaled like the BM sim's
--     (main stat to secondaries); tune with /varuz gear weight <stat> <n>.
--   * Baseline: MythicSim's Holy profile, 16,606 HPS at item level 334.
--   * Trinkets: Method's raid tier list (S/A/B) and its Mythic+ picks.
--     Effect values are estimates on the BM calibration (S ~5%, A ~3%,
--     B ~2% of healing for the effect alone), scaled by item level.
--   * Tier: Method. 2-piece: each Renew target +2% crit chance, up to 6%;
--     4-piece: Renew +10% and Prayer of Mending leaves a Renew. Values are
--     estimates.
--   * Gems and enchants: Method's stats page.
ns.GearAdvisorProfiles[257] = {
	name = "Holy",
	healer = true,
	primary = "intellect",
	modeNames = { st = "raid", aoe = "Mythic+" },
	weightSource = "It weighs what you wear and carry: estimated stat weights in Method's Holy order (no sim publishes Holy weights),",
	baseDps = 16606, -- HPS
	weights = { intellect = 4.3, crit = 2.85, mastery = 2.7, vers = 2.5, haste = 2.3, wdps = 0 },
	aoeWeights = { intellect = 4.3, haste = 2.85, vers = 2.6, crit = 2.6, mastery = 2.2, wdps = 0 },
	goals = {},
	armor = 1,                                   -- Cloth
	weapons = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_HOLDABLE = true },
	weaponSub = { [4] = true, [10] = true, [15] = true }, -- one-hand maces, staves, daggers
	tier = { [2] = 0.03, [4] = 0.025 },
	aoeTier = { [2] = 0.025, [4] = 0.02 },
	socket = 0.004,
	syncCooldowns = { [120] = true, [180] = true }, -- Apotheosis, Divine Hymn
	syncBonus = 1.1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- Mythic+: allies a group heal reaches
	damageWorth = 0.05,    -- damage effects: a little (Mythic+ damage), mostly nothing
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	gems = {
		-- Method's unique gem (extra mana on long fights): mana isn't scored, so it's given a flat value that keeps it first
		{ id = 240969, name = "Telluric Eversong Diamond", diamond = true, flatShare = 0.009 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240894, name = "Flawless Versatile Peridot", color = "Peridot", r = { haste = 16, vers = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
	},
	enchants = {
		-- (agi = the main stat, Intellect here)
		[5] = {
			{ name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 },
			{ name = "Mark of the Magister", match = "Magister", flatShare = 0.004 }, -- extra mana: an estimate
		},
		[7] = { { name = "Arcanoweave Spellthread", match = "Spellthread", agi = 41 } }, -- Intellect amount estimated like the armor kit
		[11] = {
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		[16] = { { name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.004 } }, -- Method's pick; value estimated
		[1] = {
			{ name = "Rune of Avoidance", match = "Avoidance", noDps = true },
			{ name = "Hex of Leeching", match = "Leeching", noDps = true },
		},
		[3] = {
			{ name = "Silvermoon's Mending", match = "Mending", noDps = true },
			{ name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true },
		},
		[8] = {
			{ name = "Lynx's Dexterity", match = "Lynx", noDps = true },
			{ name = "Shaladrassil's Roots", match = "Shaladrassil", noDps = true },
		},
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		-- Method raid S tier
		[270162] = { share = 0.050, refIlvl = 334, aoe = 0.75, rank = "S", note = "S tier for raid (Method): 5 absorb shields, use on cooldown" },
		[270164] = { share = 0.045, refIlvl = 334, aoe = 1.0, rank = "S", note = "S tier (Method): random effects, but strong" },
		[270167] = { share = 0.040, refIlvl = 334, aoe = 0.9, rank = "S", note = "S tier (Method): passive stats that cycle up and down" },
		-- A tier; Lightspire Core and Freightrunner's Flask are Method's Mythic+ pair
		[270169] = { share = 0.030, refIlvl = 334, aoe = 0.9, rank = "A", note = "A tier on-use (Method): stronger the longer you hold it" },
		[250214] = { share = 0.030, refIlvl = 334, aoe = 1.5, rank = "A", note = "A tier, Method's Mythic+ pick: stand in its light beam; procs off damage spells" },
		[250215] = { share = 0.030, refIlvl = 334, aoe = 1.5, rank = "A", note = "A tier, Method's Mythic+ pick: 1.5 min on-use" },
		-- B tier
		[248583] = { share = 0.020, refIlvl = 321, aoe = 1.0, rank = "B", note = "B tier delve trinket (Method): pick your best stat" },
		[274493] = { share = 0.018, refIlvl = 321, aoe = 1.0, rank = "B", note = "B tier (Method): random stats and tertiaries" },
		[251792] = { share = 0.018, refIlvl = 321, aoe = 1.0, rank = "B", note = "B tier delve trinket (Method): raises your highest secondary" },
		[250248] = { share = 0.020, refIlvl = 334, aoe = 1.0, rank = "B", note = "B tier (Method): decent passive heal" },
		[250224] = { share = 0.020, refIlvl = 334, aoe = 1.3, rank = "B", note = "MythicSim's top cleave pick (its numbers weren't readable): unranked by Method" },
	},
	rppm = {},
	embellish = {
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (Method's second embellishment)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (Method puts it on Aln'hara Lantern, the off-hand)" },
	},
}

-- Frost Mage (patch 12.1.7, Midnight Season 2). Everything is in estimated DPS.
--
-- Sources (read 23 Dec 2026):
--   * Stat weights: SimulationCraft via MythicSim, 19 Dec 2026: single target
--     (baseline 238943) and 3-target cleave (277,085; scaled here to the
--     single-target baseline). Noxxic's own SimC run agrees within 4% (Intellect
--     66.7, Mastery 44.1, Haste 37.9, Versatility 36.3, Crit 36.2). Wowhead and
--     Method also put Mastery first, but Crit above Haste; the sims have the
--     three others within 2% of each other.
--   * Trinkets: MythicSim's 45-trinket sims, single target and cleave. Its gain
--     is for the whole trinket, so the item's own stats at these weights are
--     taken off here: share is the effect alone. Ranks are Wowhead's.
--     NOT simmed: Twisted Horror's Tendril, first pick in both guides (an
--     estimate that keeps it first); Stormbound Emblem of Dazar, which sims below
--     its own stats (channel misused?) but is A tier on Wowhead (set between).
--   * Tier: Noxxic (SimC, single target): 2-piece 5.6%, 4-piece 4.5% more. No
--     cleave number is published: the same is used.
--   * Enchants: MythicSim's enchant sims. Both sims put Rite of the Hash'ey above
--     Acuity of the Ren'dorei, the guides' pick. Gems: Wowhead.
--   * Arcanoweave and the item effects at the end: estimates.
ns.GearAdvisorProfiles[64] = {
	name = "Frost",
	primary = "intellect",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim, Frost, 12.1.7),",
	baseDps = 238943,
	weights = { intellect = 64.60, mastery = 42.96, haste = 36.50, crit = 36.25, vers = 36.05, wdps = 0 },
	aoeWeights = { intellect = 64.76, mastery = 43.95, crit = 36.20, vers = 36.05, haste = 35.54, wdps = 0 },
	goals = {},
	armor = 1,                                   -- Cloth
	weapons = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_HOLDABLE = true, INVTYPE_RANGEDRIGHT = true },
	weaponSub = { [7] = true, [10] = true, [15] = true, [19] = true }, -- one-hand swords, staves, daggers, wands
	tier = { [2] = 0.056, [4] = 0.045 },
	aoeTier = { [2] = 0.056, [4] = 0.045 },
	socket = 0.004,
	syncCooldowns = {},    -- Wowhead: on-use trinkets no longer need lining up
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0078, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.56%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
	},
	enchants = {
		-- (agi = the main stat, Intellect here)
		[5] = {
			{ name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 },
			{ name = "Mark of the Magister", match = "Magister", flatShare = 0.0114 },
		},
		[7] = {
			{ name = "Sunfire Silk Spellthread", match = "Sunfire", agi = 41 },
			{ name = "Arcanoweave Spellthread", match = "Arcanoweave", agi = 41 },
		},
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		[16] = {
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0148 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0133 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0111 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0105 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0024 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[281215] = { share = 0.0390, refIlvl = 334, aoe = 1.30, rank = "S", note = "S tier (Wowhead), Method's best trinket, strongest in Mythic+: stacking Crit. Not simmed: an estimate" },
		[270164] = { share = 0.0366, refIlvl = 334, aoe = 1.01, rank = "S", note = "S tier (Wowhead), simmed +8.5%. Gebbo's Bottomless Bag: passive, random stats" },
		[270167] = { share = 0.0567, refIlvl = 334, aoe = 1.00, rank = "S", note = "S tier (Wowhead), simmed +7.8%. Wavecaller's Seastone: passive Intellect that builds up and down" },
		[270168] = { share = 0.0590, refIlvl = 334, aoe = 0.94, rank = "A", note = "A tier (Wowhead), simmed +8.5%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[270170] = { share = 0.0347, refIlvl = 334, aoe = 1.01, rank = "A", note = "A tier (Wowhead), simmed +8.3%. Vexhul's Everflowing Gland: on-use burst, best on a target at full health" },
		[273796] = { share = 0.0305, refIlvl = 334, aoe = 1.03, rank = "A", note = "A tier (Wowhead), simmed +7.9%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[250224] = { share = 0.0775, refIlvl = 334, aoe = 1.026, rank = "A", note = "A tier (Wowhead), simmed +7.8%. Mindpiercer's Sigil: Intellect and damage procs, no stats of its own" },
		[250215] = { share = 0.0272, refIlvl = 334, aoe = 1.02, rank = "A", note = "A tier (Wowhead), simmed +7.6%. Freightrunner's Flask: 1.5 min on-use Crit" },
		[250214] = { share = 0.0323, refIlvl = 334, aoe = 1.00, rank = "B", note = "B tier (Wowhead), simmed +8.1%. Lightspire Core: Mastery; the sim assumes you stand in its light" },
		[250259] = { share = 0.0267, refIlvl = 334, aoe = 0.97, rank = "B", note = "B tier (Wowhead), simmed +7.5%. Sapling of the Dawnroot: summons a helper" },
		[270161] = { share = 0.0229, refIlvl = 334, aoe = 1.11, rank = "B", note = "B tier (Wowhead), simmed +7.1%. Fang of Umbral Malignance: stacking damage over time" },
		[270169] = { share = 0.0463, refIlvl = 334, aoe = 1.01, rank = "B", note = "B tier (Wowhead), simmed +6.8%. Hex Lord's Dooming Idol: on-use, stronger the longer you hold it" },
		[193757] = { share = 0.0159, refIlvl = 334, aoe = 1.02, rank = "B", note = "B tier (Wowhead), simmed +6.4%. Ruby Whelp Shell: a helper you can train" },
		[251792] = { share = 0.0275, refIlvl = 321, aoe = 1.01, rank = "B", note = "B tier (Wowhead), simmed +7.0%. Glorious Crusader's Keepsake (delves): highest secondary procs" },
		[274493] = { share = 0.0291, refIlvl = 321, aoe = 0.96, rank = "B", note = "B tier (Wowhead), simmed +7.2%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[248583] = { share = 0.0228, refIlvl = 321, aoe = 1.03, rank = "B", note = "B tier (Wowhead), simmed +6.6%. Drum of Renewed Bonds (delves): set it to Mastery" },
		[246304] = { share = 0.0383, refIlvl = 331, aoe = 1.01, rank = "B", note = "B tier (Wowhead), simmed +8.5%. Darkmoon Dominion: Hunt (crafted): simmed first, but uses an embellishment" },
		[246305] = { share = 0.0354, refIlvl = 331, aoe = 1.03, rank = "B", note = "B tier (Wowhead), simmed +8.2%. Darkmoon Dominion: Blood (crafted): uses an embellishment" },
		[246307] = { share = 0.0302, refIlvl = 331, aoe = 1.06, rank = "C", note = "C tier (Wowhead), simmed +7.7%. Darkmoon Dominion: Void (crafted): uses an embellishment" },
		[246306] = { share = 0.0142, refIlvl = 331, aoe = 0.94, rank = "C", note = "C tier (Wowhead), simmed +6.1%. Darkmoon Dominion: Rot (crafted): uses an embellishment" },
		[241340] = { share = 0.0549, refIlvl = 331, aoe = 1.01, rank = "C", note = "C tier (Wowhead), simmed +7.6%. Magister's Alchemist Stone (crafted): uses an embellishment" },
		[273794] = { share = 0.0227, refIlvl = 334, aoe = 0.93, rank = "C", note = "C tier (Wowhead), simmed +7.1%. Knot of Writhing Serpents: damage procs" },
		[158368] = { share = 0.0316, refIlvl = 334, aoe = 0.93, rank = "C", note = "C tier (Wowhead), simmed +8.0%. Sethraliss' Defiled Relic: 2 min damage over time; simmed well above Wowhead's rank" },
		[251785] = { share = 0.0211, refIlvl = 321, aoe = 0.85, rank = "C", note = "C tier (Wowhead), simmed +6.4%. Void-Reaper's Libram (delves)" },
		[251784] = { share = 0.0173, refIlvl = 321, aoe = 1.01, rank = "C", note = "C tier (Wowhead), simmed +6.0%. Sylvan Wakrapuku (delves)" },
		[251786] = { share = 0.0155, refIlvl = 321, aoe = 1.04, rank = "C", note = "C tier (Wowhead), simmed +5.8%. Ever-Collapsing Void Fissure (delves): on-use Haste, slows you" },
		[251783] = { share = 0.0515, refIlvl = 321, aoe = 1.04, rank = "C", note = "C tier (Wowhead), simmed +5.2%. Lost Idol of the Hash'ey (delves): random Loa buffs" },
		[274496] = { share = 0.0187, refIlvl = 308, aoe = 1.05, rank = "C", note = "C tier (Wowhead), simmed +3.8%. Ophidian Bone Whistle" },
		[274497] = { share = 0.0000, refIlvl = 308, aoe = 1.00, rank = "C", note = "C tier (Wowhead), simmed +1.9%. Spirit-Rending Poison" },
		[251787] = { share = 0.0000, aoeShare = 0.0191, refIlvl = 321, note = "simmed +4.0% on one target, +6.2% in cleave. Sealed Chaos Urn (delves): fears you unless something dies in time" },
		[264878] = { share = 0.0207, refIlvl = 321, aoe = 0.93, note = "simmed +6.4%. Astalor's Anguish Agitator (delves): 2 min damage" },
		[252957] = { share = 0.0113, refIlvl = 321, aoe = 0.95, note = "simmed +3.2%. Tangle of Vibrant Vines (delves)" },
		[270602] = { share = 0.0339, refIlvl = 298, aoe = 0.97, note = "simmed +5.3%. Gladiator's Badge: 1 min on-use Intellect" },
		[264507] = { share = 0.0109, refIlvl = 295, aoe = 1.04, note = "simmed +4.5%. Crucible of Erratic Energies" },
		[280123] = { share = 0.0032, refIlvl = 282, aoe = 1.13, note = "simmed +3.3%. Sharp Axe Holster" },
		[245829] = { share = 0.0193, refIlvl = 220, aoe = 1.02, note = "simmed +3.6%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0170, refIlvl = 220, aoe = 1.05, note = "simmed +3.4%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0142, refIlvl = 220, aoe = 1.07, note = "simmed +3.1%. Darkmoon Deck: Void" },
		[245846] = { share = 0.0034, refIlvl = 220, aoe = 1.22, note = "simmed +2.0%. Darkmoon Deck: Rot" },
		[273649] = { share = 0.0120, refIlvl = 334, aoe = 1.00, rank = "A", note = "A tier (Wowhead), but simmed at only +4.4%: scored in between. Stormbound Emblem of Dazar: 2 sec channel for Haste" },
		-- not trinkets (estimates)
		[268265] = { share = 0.0120, refIlvl = 334, aoe = 1.00, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[271092] = { share = 0.0070, refIlvl = 334, aoe = 1.00, note = "Jan'thrazet, the Soul Fang: the guides' best weapon (Haste proc)" },
		[281029] = { share = 0.0030, refIlvl = 334, aoe = 3.00, note = "Band of the Swarmcaller: AoE damage proc" },
	},
	rppm = {},
	embellish = {
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (best for Frost, Wowhead and Method)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (Wowhead: only on a crafted weapon)" },
	},
}

-- Havoc Demon Hunter (patch 12.1.7, Midnight Season 2). Everything is in estimated DPS.
--
-- Sources (read 24 Dec 2026):
--   * Stat weights: SimulationCraft via MythicSim, 19 Dec 2026: single target
--     (baseline 264,137) and 3-target cleave (304,860; scaled here to the
--     single-target baseline). Wowhead and Method give the same single-target
--     order: Crit, Mastery, Haste, Versatility. Noxxic's own SimC run (23 Dec)
--     agrees on Agility 70.5, Crit 46.8, Versatility 36.0, but has Haste 41.8
--     just above Mastery 40.6.
--   * Weapon damage: Noxxic's SimC run, 354.8 DPS per point of main-hand DPS and
--     43.0 for the off hand, scaled by the two runs' Agility (67.6 / 70.5). So the
--     weapon with the higher DPS belongs in the main hand.
--   * Trinkets: MythicSim's sims, single target and cleave. Its gain is for the
--     whole trinket, so the item's own stats at these weights are taken off here:
--     share is the effect alone. Ranks
--     are Wowhead's. NOT simmed: Twisted Horror's Tendril (an estimate, just under
--     the three best, as both guides place it).
--   * Tier: Noxxic (SimC, single target): 2-piece 6.0%, 4-piece 4.5% more; Method
--     says about 10% in all. No cleave number is published: the same is used.
--   * Enchants: MythicSim's enchant sims (main hand and off hand). Gems: Method
--     and Wowhead; the finishing step picks among them.
--   * Weapon, neck, ring and chest effects at the end, and Arcanoweave: estimates.
ns.GearAdvisorProfiles[577] = {
	name = "Havoc",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim and Noxxic, Havoc, 12.1.7),",
	baseDps = 264137,
	weights = { agility = 67.60, crit = 47.15, mastery = 44.05, haste = 37.74, vers = 34.90, wdps = 340, ohdps = 41 },
	aoeWeights = { agility = 66.53, crit = 46.11, mastery = 42.95, vers = 35.45, haste = 30.78, wdps = 335, ohdps = 41 },
	goals = {},
	armor = 2,                                   -- Leather
	dualWield = true,                            -- a weapon in each hand
	weapons = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true },
	weaponSub = { [0] = true, [7] = true, [9] = true, [13] = true }, -- one-hand axes and swords, warglaives, fist weapons
	tier = { [2] = 0.060, [4] = 0.045 },
	aoeTier = { [2] = 0.060, [4] = 0.045 },
	socket = 0.004,
	syncCooldowns = {},    -- Wowhead: on-use trinkets are used on cooldown, not held for Metamorphosis
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0079, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.58%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Forest Hunter's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		-- (both hands)
		[16] = {
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0156 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0120 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0100 },
			{ name = "Worldsoul's Tenacity", match = "Tenacity", flatShare = 0.0094 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0030 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270173] = { share = 0.0702, aoeShare = 0.0939, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +11.6%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health. Its set bonus with Aman'muso hits a second enemy" },
		[270168] = { share = 0.0882, aoeShare = 0.0997, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +11.2%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[270175] = { share = 0.0815, aoeShare = 0.0780, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +10.7%. Voracious Heart of Ula'tek: 1.5 min on-use Agility; use it on cooldown" },
		[281215] = { share = 0.0482, aoeShare = 0.0549, refIlvl = 334, rank = "A", note = "A tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		[270166] = { share = 0.0439, aoeShare = 0.0415, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +9.0%. Vashnik's Sanguine Rancor: damage burst every 15 attacks" },
		[270165] = { share = 0.0396, aoeShare = 0.0368, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.5%. Keeper's Seething Core: stacking Haste" },
		[270164] = { share = 0.0435, aoeShare = 0.0434, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.9%. Gebbo's Bottomless Bag: passive, random stats" },
		[250225] = { share = 0.0378, aoeShare = 0.0355, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.4%. Void Execution Mandate: 2 min on-use Haste, then Crit" },
		[250214] = { share = 0.0422, aoeShare = 0.0425, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.8%. Lightspire Core: Mastery; the sim assumes you stand in its light" },
		[159617] = { share = 0.0423, aoeShare = 0.0428, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.8%. Lustrous Golden Plumage: 2 min on-use Versatility" },
		[273796] = { share = 0.0416, aoeShare = 0.0408, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.7%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[158374] = { share = 0.0326, aoeShare = 0.0368, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.8%. Tiny Electromental in a Jar: lightning every 12 charges" },
		[250228] = { share = 0.0335, aoeShare = 0.0342, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.9%. Resonant Bellowstone: stacking Crit" },
		[246304] = { share = 0.0357, aoeShare = 0.0473, refIlvl = 331, rank = "C", note = "C tier (Wowhead), simmed +8.0%. Darkmoon Dominion: Hunt (crafted): uses an embellishment" },
		[193757] = { share = 0.0224, aoeShare = 0.0223, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.8%. Ruby Whelp Shell: a helper you can train" },
		[250259] = { share = 0.0428, aoeShare = 0.0396, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +8.9%. Sapling of the Dawnroot: summons a helper; Method lists it, and it sims well above Wowhead's rank" },
		[251785] = { share = 0.0287, aoeShare = 0.0272, refIlvl = 321, rank = "D", note = "D tier (Wowhead), simmed +6.9%. Void-Reaper's Libram (delves)" },
		[274493] = { share = 0.0346, aoeShare = 0.0337, refIlvl = 321, rank = "D", note = "D tier (Wowhead), simmed +7.5%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[250215] = { share = 0.0360, aoeShare = 0.0347, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +8.2%. Freightrunner's Flask: 1.5 min on-use Crit" },
		[246307] = { share = 0.0231, aoeShare = 0.0358, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +6.8%. Darkmoon Dominion: Void (crafted): uses an embellishment" },
		[246305] = { share = 0.0286, aoeShare = 0.0398, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.3%. Darkmoon Dominion: Blood (crafted): uses an embellishment" },
		[273797] = { share = 0.0320, aoeShare = 0.0366, refIlvl = 334, rank = "F", note = "F tier (Wowhead), simmed +7.8%. Tattered Amani War Banner: stay within 12 yd of it" },
		[251784] = { share = 0.0197, aoeShare = 0.0204, refIlvl = 321, rank = "F", note = "F tier (Wowhead), simmed +6.0%. Sylvan Wakrapuku (delves)" },
		[251783] = { share = 0.0550, aoeShare = 0.0544, refIlvl = 321, rank = "F", note = "F tier (Wowhead), simmed +5.5%. Lost Idol of the Hash'ey (delves): random Loa buffs" },
		[274497] = { share = 0.0020, aoeShare = 0.0011, refIlvl = 308, rank = "F", note = "F tier (Wowhead), simmed +2.0%. Spirit-Rending Poison" },
		[274496] = { share = 0.0230, aoeShare = 0.0237, refIlvl = 308, rank = "F", note = "F tier (Wowhead), simmed +4.6%. Ophidian Bone Whistle" },
		[241340] = { share = 0.0467, aoeShare = 0.0575, refIlvl = 331, rank = "F", note = "F tier (Wowhead), simmed +6.5%. Magister's Alchemist Stone (crafted): uses an embellishment" },
		[246306] = { share = 0.0093, aoeShare = 0.0198, refIlvl = 331, rank = "F", note = "F tier (Wowhead), simmed +5.4%. Darkmoon Dominion: Rot (crafted): uses an embellishment" },
		[250245] = { share = 0.0387, aoeShare = 0.0404, refIlvl = 334, note = "simmed +8.4%. Tumor of the Swarm: damage procs that heal you" },
		[265657] = { share = 0.0337, aoeShare = 0.0346, refIlvl = 321, note = "simmed +7.4%. Fiber of Living Agony (delves): Crit procs" },
		[251792] = { share = 0.0336, aoeShare = 0.0346, refIlvl = 321, note = "simmed +7.4%. Glorious Crusader's Keepsake (delves): highest secondary procs" },
		[251782] = { share = 0.0511, aoeShare = 0.0506, refIlvl = 321, note = "simmed +7.0%. Withered Saptor's Paw (delves): Agility procs" },
		[248583] = { share = 0.0296, aoeShare = 0.0301, refIlvl = 321, note = "simmed +7.0%. Drum of Renewed Bonds (delves): set it to Mastery" },
		[251787] = { share = 0.0178, aoeShare = 0.0180, refIlvl = 321, note = "simmed +5.8%. Sealed Chaos Urn (delves): fears you unless something dies in time" },
		[270602] = { share = 0.0357, aoeShare = 0.0369, refIlvl = 298, note = "simmed +5.8%. Gladiator's Badge: 1 min on-use Agility" },
		[159618] = { share = 0.0113, aoeShare = 0.0117, refIlvl = 334, note = "simmed +5.7%. Mchimba's Ritual Bandages: a shield, no damage" },
		[270174] = { share = 0.0332, aoeShare = 0.0322, refIlvl = 334, note = "simmed +5.7%. Idol of the Howling Nexus: a tank trinket" },
		[250243] = { share = 0.0110, aoeShare = 0.0117, refIlvl = 334, note = "simmed +5.7%. Manaheart's Binding Flame: a shield that bursts" },
		[270160] = { share = 0.0109, aoeShare = 0.0113, refIlvl = 334, note = "simmed +5.7%. First Mate's Shellward: a shield" },
		[251791] = { share = 0.0100, aoeShare = 0.0104, refIlvl = 321, note = "simmed +5.1%. Holy Retributor's Order (delves)" },
		[264507] = { share = 0.0153, aoeShare = 0.0158, refIlvl = 295, note = "simmed +4.7%. Crucible of Erratic Energies" },
		[274499] = { share = 0.0085, aoeShare = 0.0092, refIlvl = 308, note = "simmed +4.5%. Toxiferous Transfusion: only when you take damage" },
		[280047] = { share = 0.0070, aoeShare = 0.0068, refIlvl = 282, note = "simmed +3.5%. Feathered Bell: a shield" },
		[280123] = { share = 0.0068, aoeShare = 0.0068, refIlvl = 282, note = "simmed +3.5%. Sharp Axe Holster" },
		[252957] = { share = 0.0095, aoeShare = 0.0082, refIlvl = 321, note = "simmed +3.4%. Tangle of Vibrant Vines (delves)" },
		[250224] = { share = 0.0326, aoeShare = 0.0338, refIlvl = 334, note = "simmed +3.3%. Mindpiercer's Sigil: its Intellect does nothing for you" },
		[270169] = { share = 0.0024, aoeShare = 0.0012, refIlvl = 334, note = "simmed +2.3%. Hex Lord's Dooming Idol: its Intellect does nothing for you" },
		[270167] = { share = 0.0014, aoeShare = 0.0018, refIlvl = 334, note = "simmed +2.2%. Wavecaller's Seastone: its Intellect does nothing for you" },
		[274498] = { share = 0.0005, aoeShare = 0.0005, refIlvl = 308, note = "simmed +1.7%. Spirit Ward: a shield" },
		[250244] = { share = 0.0032, aoeShare = 0.0021, refIlvl = 334, note = "simmed +0.3%. Permafrost Essence: only when you take damage" },
		[245829] = { share = 0.0229, aoeShare = 0.0232, refIlvl = 220, note = "simmed +3.9%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0188, aoeShare = 0.0186, refIlvl = 220, note = "simmed +3.5%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0161, aoeShare = 0.0163, refIlvl = 220, note = "simmed +3.2%. Darkmoon Deck: Void" },
		[245846] = { share = 0.0066, aoeShare = 0.0059, refIlvl = 220, note = "simmed +2.3%. Darkmoon Deck: Rot" },
		-- not trinkets (estimates)
		[268209] = { share = 0.0100, aoeShare = 0.0250, refIlvl = 334, note = "Aman'muso, Warlord's Vengeance: the guides' best main hand (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0120, refIlvl = 334, aoe = 1.00, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281236] = { share = 0.0050, refIlvl = 334, aoe = 2.50, note = "Chestwrap of Palpable Terror: the guides' best chest beside your tier pieces (AoE damage proc)" },
		[281029] = { share = 0.0030, refIlvl = 334, aoe = 3.00, note = "Band of the Swarmcaller: AoE damage proc" },
	},
	rppm = {},
	embellish = {
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: the guides' first craft, on the off-hand warglaive" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' second embellishment)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Warrior (patch 12.1.7, Midnight Season 2): Arms, Fury, Protection. Everything is in estimated DPS.
--
-- Sources (read 24 Dec 2026):
--   * Stat weights: SimulationCraft via MythicSim, 19-20 Dec 2026, single target and
--     3-target cleave (scaled here to the single-target baseline).
--     Checked against Noxxic's own SimC runs (23 Dec).
--   * Weapon damage: Noxxic's SimC runs, scaled by the two runs' Strength.
--   * Trinkets: MythicSim's sims of 50+ trinkets, single target and cleave. Its gain is
--     for the whole trinket, so the item's own stats are taken off: share is the effect
--     alone. Gains are read in DPS, not percent: those sims start from a lower total.
--     Ranks are Wowhead's. NOT simmed: Twisted Horror's Tendril (an estimate, level with
--     the two others of its rank) and Lightbearer's Shield Fragment (counted as no damage).
--   * Tier: Noxxic (SimC, single target). No cleave number is published: the same is used.
--   * Enchants: MythicSim's enchant sims; Jan'alai's Precision and Berserker's Rage are
--     Noxxic's, scaled so both sources agree on Rite of the Hash'ey. Gems: from the weights; the finishing step picks among them.
--   * Weapon, neck and ring effects at the end, and Arcanoweave: estimates.

-- Arms: Crit, Mastery, Versatility and Haste sim within 4% of each other, so item level decides; Wowhead puts Haste
--     second, Noxxic's own run agrees with MythicSim.
ns.GearAdvisorProfiles[71] = {
	name = "Arms",
	primary = "strength",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim and Noxxic, Arms, 12.1.7),",
	baseDps = 255964,
	weights = { strength = 56.65, crit = 46.08, haste = 44.46, mastery = 45.49, vers = 44.89, wdps = 323 },
	aoeWeights = { strength = 57.01, crit = 46.55, haste = 42.1, mastery = 45.67, vers = 44.42, wdps = 325 },
	goals = {},
	armor = 4,                                   -- Plate
	weapons = { INVTYPE_2HWEAPON = true },
	weaponSub = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true }, -- two-hand axes, maces, swords, polearms, staves
	tier = { [2] = 0.033, [4] = 0.042 },
	aoeTier = { [2] = 0.033, [4] = 0.042 },
	socket = 0.0041,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0072, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.44%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240906, name = "Flawless Quick Garnet", color = "Garnet", r = { crit = 16, haste = 7 } },
		{ id = 240902, name = "Flawless Versatile Amethyst", color = "Amethyst", r = { mastery = 16, vers = 7 } },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
		},
		[16] = {
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0153 },
			{ name = "Jan'alai's Precision", match = "Jan'alai", flatShare = 0.0136 },
			{ name = "Berserker's Rage", match = "Berserker", flatShare = 0.0126 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0120 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0111 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0087 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0021 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270173] = { share = 0.0366, aoeShare = 0.0448, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +9.1%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Maze-roa hits a second enemy" },
		[270175] = { share = 0.0445, aoeShare = 0.0412, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +8.4%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Avatar" },
		[246304] = { share = 0.0276, aoeShare = 0.0271, refIlvl = 331, note = "simmed +7.9%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[270164] = { share = 0.0265, aoeShare = 0.0242, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +7.9%. Gebbo's Bottomless Bag: passive, random stats" },
		[246305] = { share = 0.0264, aoeShare = 0.0243, refIlvl = 331, note = "simmed +7.8%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[270165] = { share = 0.0250, aoeShare = 0.0235, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.7%. Keeper's Seething Core: stacking Haste" },
		[273795] = { share = 0.0239, aoeShare = 0.0239, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.6%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[270168] = { share = 0.0360, aoeShare = 0.0303, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.3%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[241340] = { share = 0.0359, aoeShare = 0.0355, refIlvl = 331, note = "simmed +7.3%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[270163] = { share = 0.0209, aoeShare = 0.0223, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.2%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[246307] = { share = 0.0220, aoeShare = 0.0212, refIlvl = 331, note = "simmed +7.2%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[250259] = { share = 0.0193, aoeShare = 0.0142, refIlvl = 334, note = "simmed +7.0%. Sapling of the Dawnroot: summons a helper" },
		[250228] = { share = 0.0186, aoeShare = 0.0176, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.0%. Resonant Bellowstone: stacking Crit" },
		[273796] = { share = 0.0183, aoeShare = 0.0165, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.9%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[265657] = { share = 0.0213, aoeShare = 0.0200, refIlvl = 321, note = "simmed +6.8%. Fiber of Living Agony: delves: Crit procs" },
		[250238] = { share = 0.0168, aoeShare = 0.0128, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +6.8%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[274493] = { share = 0.0206, aoeShare = 0.0192, refIlvl = 321, note = "simmed +6.7%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[250245] = { share = 0.0158, aoeShare = 0.0136, refIlvl = 334, note = "simmed +6.6%. Tumor of the Swarm: damage procs that heal you" },
		[250229] = { share = 0.0293, aoeShare = 0.0289, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +6.6%. Idol of the War Loa: Strength procs" },
		[273797] = { share = 0.0145, aoeShare = 0.0137, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.5%. Tattered Amani War Banner: stay within 12 yd of it" },
		[251792] = { share = 0.0187, aoeShare = 0.0176, refIlvl = 321, note = "simmed +6.4%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[251782] = { share = 0.0295, aoeShare = 0.0288, refIlvl = 321, note = "simmed +6.3%. Withered Saptor's Paw: delves: Strength procs" },
		[193757] = { share = 0.0097, aoeShare = 0.0075, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +5.9%. Ruby Whelp Shell: a helper you can train" },
		[248583] = { share = 0.0134, aoeShare = 0.0105, refIlvl = 321, note = "simmed +5.8%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[193762] = { share = 0.0232, aoeShare = 0.0211, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +5.8%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[246306] = { share = 0.0062, aoeShare = 0.0043, refIlvl = 331, note = "simmed +5.3%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[251783] = { share = 0.0436, aoeShare = 0.0416, refIlvl = 321, note = "simmed +5.2%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[270602] = { share = 0.0192, aoeShare = 0.0180, refIlvl = 298, note = "simmed +4.9%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[270174] = { share = 0.0157, aoeShare = 0.0164, refIlvl = 334, note = "simmed +4.9%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[159618] = { share = -0.0005, aoeShare = -0.0030, refIlvl = 334, note = "simmed +4.7%. Mchimba's Ritual Bandages: a shield, no damage" },
		[270160] = { share = -0.0010, aoeShare = -0.0024, refIlvl = 334, note = "simmed +4.6%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[250243] = { share = -0.0011, aoeShare = -0.0027, refIlvl = 334, note = "simmed +4.6%. Manaheart's Binding Flame: a shield that bursts" },
		[158367] = { share = -0.0012, aoeShare = 0.0023, refIlvl = 334, note = "simmed +4.6%. Merektha's Fang: 2 min on-use poison cone" },
		[264507] = { share = 0.0070, aoeShare = 0.0048, refIlvl = 295, note = "simmed +4.2%. Crucible of Erratic Energies" },
		[274496] = { share = 0.0111, aoeShare = 0.0090, refIlvl = 308, note = "simmed +4.1%. Ophidian Bone Whistle" },
		[251791] = { share = -0.0017, aoeShare = -0.0017, refIlvl = 321, note = "simmed +4.0%. Holy Retributor's Order: delves" },
		[252957] = { share = 0.0062, aoeShare = 0.0026, refIlvl = 321, note = "simmed +3.7%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[274499] = { share = -0.0005, aoeShare = -0.0016, refIlvl = 308, note = "simmed +3.7%. Toxiferous Transfusion: only when you take damage" },
		[245829] = { share = 0.0155, aoeShare = 0.0148, refIlvl = 220, note = "simmed +3.5%. Darkmoon Deck: Hunt" },
		[251787] = { share = -0.0086, aoeShare = 0.0109, refIlvl = 321, note = "simmed +3.2%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[245855] = { share = 0.0127, aoeShare = 0.0123, refIlvl = 220, note = "simmed +3.2%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0120, aoeShare = 0.0103, refIlvl = 220, note = "simmed +3.1%. Darkmoon Deck: Void" },
		[280123] = { share = 0.0003, aoeShare = -0.0019, refIlvl = 282, note = "simmed +3.0%. Sharp Axe Holster" },
		[280047] = { share = -0.0003, aoeShare = -0.0017, refIlvl = 282, note = "simmed +2.9%. Feathered Bell: a shield" },
		[250215] = { share = 0.0234, aoeShare = 0.0207, refIlvl = 334, note = "simmed +2.8%. Freightrunner's Flask: its main stat isn't Strength" },
		[250214] = { share = 0.0221, aoeShare = 0.0208, refIlvl = 334, note = "simmed +2.6%. Lightspire Core: its main stat isn't Strength" },
		[250225] = { share = 0.0197, aoeShare = 0.0183, refIlvl = 334, note = "simmed +2.4%. Void Execution Mandate: its main stat isn't Strength" },
		[274498] = { share = -0.0029, aoeShare = -0.0045, refIlvl = 308, note = "simmed +2.3%. Spirit Ward: a shield" },
		[274497] = { share = -0.0042, aoeShare = -0.0053, refIlvl = 308, note = "simmed +2.2%. Spirit-Rending Poison" },
		[245846] = { share = 0.0021, aoeShare = 0.0005, refIlvl = 220, note = "simmed +1.9%. Darkmoon Deck: Rot" },
		[273794] = { share = 0.0158, aoeShare = 0.0123, refIlvl = 334, note = "simmed +1.9%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[250244] = { share = -0.0012, aoeShare = -0.0005, refIlvl = 334, note = "simmed +-0.1%. Permafrost Essence: only when you take damage" },
		[281215] = { share = 0.0218, aoeShare = 0.0205, refIlvl = 334, rank = "A", note = "A tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		-- not trinkets (estimates)
		[268213] = { share = 0.0100, aoeShare = 0.0250, refIlvl = 334, note = "Maze-roa, Warlord's Fury: the guides' best main hand (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0120, refIlvl = 334, aoe = 1.00, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0030, refIlvl = 334, aoe = 3.00, note = "Band of the Swarmcaller: AoE damage proc" },
	},
	rppm = {},
	embellish = {
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Fury: Haste is far ahead, nearly worth Strength; Versatility, Mastery and Crit follow. Wowhead also
--     has Haste first (then Mastery); Noxxic's own run agrees with MythicSim.
ns.GearAdvisorProfiles[72] = {
	name = "Fury",
	primary = "strength",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim and Noxxic, Fury, 12.1.7),",
	baseDps = 261278,
	weights = { strength = 56.81, crit = 41.4, haste = 55.42, mastery = 43.6, vers = 44.47, wdps = 207, ohdps = 77 },
	aoeWeights = { strength = 56.05, crit = 40.76, haste = 55.03, mastery = 43.05, vers = 44.51, wdps = 204, ohdps = 76 },
	goals = {},
	armor = 4,                                   -- Plate
	dualWield = true, titanGrip = true,          -- a two-hander in each hand
	weapons = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true },
	weaponSub = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true }, -- anything a Warrior holds: Titan's Grip says any two-hander
	tier = { [2] = 0.082, [4] = 0.033 },
	aoeTier = { [2] = 0.082, [4] = 0.033 },
	socket = 0.0046,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0066, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.32%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240894, name = "Flawless Versatile Peridot", color = "Peridot", r = { haste = 16, vers = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240916, name = "Flawless Quick Lapis", color = "Lapis", r = { vers = 16, haste = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240906, name = "Flawless Quick Garnet", color = "Garnet", r = { crit = 16, haste = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
		{ id = 240902, name = "Flawless Versatile Amethyst", color = "Amethyst", r = { mastery = 16, vers = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
		},
		[16] = { -- (both hands)
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0150 },
			{ name = "Berserker's Rage", match = "Berserker", flatShare = 0.0134 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0114 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0113 },
			{ name = "Jan'alai's Precision", match = "Jan'alai", flatShare = 0.0097 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0078 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0027 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270173] = { share = 0.0407, aoeShare = 0.0595, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +9.6%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Maze-roa hits a second enemy" },
		[270165] = { share = 0.0310, aoeShare = 0.0297, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.4%. Keeper's Seething Core: stacking Haste" },
		[270175] = { share = 0.0454, aoeShare = 0.0443, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +8.2%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Avatar" },
		[270164] = { share = 0.0241, aoeShare = 0.0244, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +7.6%. Gebbo's Bottomless Bag: passive, random stats" },
		[270163] = { share = 0.0237, aoeShare = 0.0300, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.5%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[246304] = { share = 0.0246, aoeShare = 0.0247, refIlvl = 331, note = "simmed +7.5%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[246305] = { share = 0.0242, aoeShare = 0.0241, refIlvl = 331, note = "simmed +7.5%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[250259] = { share = 0.0228, aoeShare = 0.0215, refIlvl = 334, note = "simmed +7.4%. Sapling of the Dawnroot: summons a helper" },
		[273795] = { share = 0.0218, aoeShare = 0.0261, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.3%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[246307] = { share = 0.0210, aoeShare = 0.0210, refIlvl = 331, note = "simmed +7.1%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[241340] = { share = 0.0345, aoeShare = 0.0341, refIlvl = 331, note = "simmed +7.0%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[250245] = { share = 0.0191, aoeShare = 0.0203, refIlvl = 334, note = "simmed +7.0%. Tumor of the Swarm: damage procs that heal you" },
		[251782] = { share = 0.0277, aoeShare = 0.0274, refIlvl = 321, note = "simmed +6.8%. Withered Saptor's Paw: delves: Strength procs" },
		[273796] = { share = 0.0168, aoeShare = 0.0151, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.7%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[250228] = { share = 0.0156, aoeShare = 0.0150, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.5%. Resonant Bellowstone: stacking Crit" },
		[274493] = { share = 0.0196, aoeShare = 0.0188, refIlvl = 321, note = "simmed +6.5%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[273797] = { share = 0.0147, aoeShare = 0.0158, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.4%. Tattered Amani War Banner: stay within 12 yd of it" },
		[193762] = { share = 0.0227, aoeShare = 0.0203, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +6.4%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[250238] = { share = 0.0136, aoeShare = 0.0141, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +6.3%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[251792] = { share = 0.0178, aoeShare = 0.0179, refIlvl = 321, note = "simmed +6.3%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[270168] = { share = 0.0282, aoeShare = 0.0288, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.3%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[265657] = { share = 0.0168, aoeShare = 0.0173, refIlvl = 321, note = "simmed +6.2%. Fiber of Living Agony: delves: Crit procs" },
		[250229] = { share = 0.0264, aoeShare = 0.0271, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +5.9%. Idol of the War Loa: Strength procs" },
		[193757] = { share = 0.0096, aoeShare = 0.0096, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +5.8%. Ruby Whelp Shell: a helper you can train" },
		[248583] = { share = 0.0117, aoeShare = 0.0121, refIlvl = 321, note = "simmed +5.5%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[246306] = { share = 0.0072, aoeShare = 0.0067, refIlvl = 331, note = "simmed +5.4%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[270174] = { share = 0.0178, aoeShare = 0.0173, refIlvl = 334, note = "simmed +5.0%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[251783] = { share = 0.0410, aoeShare = 0.0413, refIlvl = 321, note = "simmed +4.9%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[158367] = { share = -0.0010, aoeShare = 0.0048, refIlvl = 334, note = "simmed +4.5%. Merektha's Fang: 2 min on-use poison cone" },
		[270160] = { share = -0.0016, aoeShare = -0.0012, refIlvl = 334, note = "simmed +4.5%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[250243] = { share = -0.0018, aoeShare = -0.0014, refIlvl = 334, note = "simmed +4.5%. Manaheart's Binding Flame: a shield that bursts" },
		[159618] = { share = -0.0022, aoeShare = -0.0014, refIlvl = 334, note = "simmed +4.4%. Mchimba's Ritual Bandages: a shield, no damage" },
		[270602] = { share = 0.0159, aoeShare = 0.0161, refIlvl = 298, note = "simmed +4.3%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[251791] = { share = -0.0019, aoeShare = -0.0008, refIlvl = 321, note = "simmed +3.9%. Holy Retributor's Order: delves" },
		[264507] = { share = 0.0046, aoeShare = 0.0053, refIlvl = 295, note = "simmed +3.8%. Crucible of Erratic Energies" },
		[274499] = { share = -0.0013, aoeShare = -0.0007, refIlvl = 308, note = "simmed +3.5%. Toxiferous Transfusion: only when you take damage" },
		[274496] = { share = 0.0085, aoeShare = 0.0096, refIlvl = 308, note = "simmed +3.5%. Ophidian Bone Whistle" },
		[252957] = { share = 0.0064, aoeShare = 0.0054, refIlvl = 321, note = "simmed +3.4%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[245829] = { share = 0.0134, aoeShare = 0.0128, refIlvl = 220, note = "simmed +3.2%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0128, aoeShare = 0.0127, refIlvl = 220, note = "simmed +3.2%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0105, aoeShare = 0.0115, refIlvl = 220, note = "simmed +2.9%. Darkmoon Deck: Void" },
		[280047] = { share = -0.0013, aoeShare = -0.0011, refIlvl = 282, note = "simmed +2.7%. Feathered Bell: a shield" },
		[280123] = { share = -0.0013, aoeShare = -0.0003, refIlvl = 282, note = "simmed +2.7%. Sharp Axe Holster" },
		[274497] = { share = -0.0051, aoeShare = -0.0054, refIlvl = 308, note = "simmed +2.6%. Spirit-Rending Poison" },
		[250214] = { share = 0.0201, aoeShare = 0.0205, refIlvl = 334, note = "simmed +2.4%. Lightspire Core: its main stat isn't Strength" },
		[250225] = { share = 0.0191, aoeShare = 0.0170, refIlvl = 334, note = "simmed +2.3%. Void Execution Mandate: its main stat isn't Strength" },
		[273794] = { share = 0.0182, aoeShare = 0.0180, refIlvl = 334, note = "simmed +2.2%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[274498] = { share = -0.0049, aoeShare = -0.0046, refIlvl = 308, note = "simmed +2.0%. Spirit Ward: a shield" },
		[250215] = { share = 0.0162, aoeShare = 0.0165, refIlvl = 334, note = "simmed +1.9%. Freightrunner's Flask: its main stat isn't Strength" },
		[245846] = { share = 0.0016, aoeShare = 0.0016, refIlvl = 220, note = "simmed +1.8%. Darkmoon Deck: Rot" },
		[251787] = { share = -0.0224, aoeShare = -0.0007, refIlvl = 321, note = "simmed +1.5%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[250244] = { share = -0.0008, aoeShare = -0.0004, refIlvl = 334, note = "simmed +-0.1%. Permafrost Essence: only when you take damage" },
		[281215] = { share = 0.0233, aoeShare = 0.0224, refIlvl = 334, rank = "A", note = "A tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		-- not trinkets (estimates)
		[268213] = { share = 0.0100, aoeShare = 0.0250, refIlvl = 334, note = "Maze-roa, Warlord's Fury: the guides' best main hand (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0120, refIlvl = 334, aoe = 1.00, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0030, refIlvl = 334, aoe = 3.00, note = "Band of the Swarmcaller: AoE damage proc" },
	},
	rppm = {},
	embellish = {
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Protection: Versatility and Crit, then Mastery, then Haste, for DAMAGE; Noxxic's own run agrees. Wowhead puts
--     Haste first, for survival (Shield Block and Ignore Pain more often).
ns.GearAdvisorProfiles[73] = {
	name = "Protection",
	primary = "strength",
	weightSource = "It ranks by DAMAGE, not survival (shield trinkets score low), and weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim and Noxxic, Protection, 12.1.7),",
	baseDps = 176941,
	weights = { strength = 41.6, crit = 29.88, haste = 24.74, mastery = 28, vers = 30.11, wdps = 235 },
	aoeWeights = { strength = 40.86, crit = 29.44, haste = 24.12, mastery = 27.18, vers = 29.79, wdps = 231 },
	goals = {},
	armor = 4,                                   -- Plate
	weapons = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_SHIELD = true },
	weaponSub = { [0] = true, [4] = true, [7] = true, [13] = true, [15] = true }, -- one-hand axes, maces, swords, fist weapons, daggers
	tier = { [2] = 0.010, [4] = 0.029 },
	aoeTier = { [2] = 0.010, [4] = 0.029 },
	socket = 0.0039,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0061, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.22%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240902, name = "Flawless Versatile Amethyst", color = "Amethyst", r = { mastery = 16, vers = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240916, name = "Flawless Quick Lapis", color = "Lapis", r = { vers = 16, haste = 7 } },
		{ id = 240894, name = "Flawless Versatile Peridot", color = "Peridot", r = { haste = 16, vers = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
		},
		[16] = {
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0129 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0119 },
			{ name = "Jan'alai's Precision", match = "Jan'alai", flatShare = 0.0111 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0105 },
			{ name = "Berserker's Rage", match = "Berserker", flatShare = 0.0095 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0083 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0035 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270173] = { share = 0.0343, aoeShare = 0.0487, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +9.2%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Aman'muso hits a second enemy" },
		[270175] = { share = 0.0515, aoeShare = 0.0484, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +9.1%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Avatar" },
		[250245] = { share = 0.0244, aoeShare = 0.0259, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.0%. Tumor of the Swarm: damage procs that heal you" },
		[246305] = { share = 0.0247, aoeShare = 0.0256, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.9%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[246304] = { share = 0.0244, aoeShare = 0.0257, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.9%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[270164] = { share = 0.0222, aoeShare = 0.0230, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +7.8%. Gebbo's Bottomless Bag: passive, random stats" },
		[273795] = { share = 0.0211, aoeShare = 0.0240, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +7.6%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[270163] = { share = 0.0205, aoeShare = 0.0248, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.5%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[246307] = { share = 0.0212, aoeShare = 0.0219, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.5%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[270174] = { share = 0.0395, aoeShare = 0.0405, refIlvl = 334, note = "simmed +7.5%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[241340] = { share = 0.0378, aoeShare = 0.0378, refIlvl = 331, rank = "C", note = "C tier (Wowhead), simmed +7.5%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[270165] = { share = 0.0192, aoeShare = 0.0195, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +7.4%. Keeper's Seething Core: stacking Haste" },
		[250259] = { share = 0.0184, aoeShare = 0.0159, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.3%. Sapling of the Dawnroot: summons a helper" },
		[250228] = { share = 0.0170, aoeShare = 0.0181, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +7.1%. Resonant Bellowstone: stacking Crit" },
		[273796] = { share = 0.0156, aoeShare = 0.0159, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.0%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[265657] = { share = 0.0189, aoeShare = 0.0202, refIlvl = 321, note = "simmed +6.8%. Fiber of Living Agony: delves: Crit procs" },
		[270168] = { share = 0.0334, aoeShare = 0.0328, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +6.8%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[274493] = { share = 0.0174, aoeShare = 0.0183, refIlvl = 321, note = "simmed +6.6%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[250229] = { share = 0.0299, aoeShare = 0.0309, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.5%. Idol of the War Loa: Strength procs" },
		[250238] = { share = 0.0116, aoeShare = 0.0135, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.5%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[193762] = { share = 0.0334, aoeShare = 0.0317, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +6.4%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[158367] = { share = 0.0112, aoeShare = 0.0171, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.4%. Merektha's Fang: 2 min on-use poison cone" },
		[273797] = { share = 0.0091, aoeShare = 0.0127, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.2%. Tattered Amani War Banner: stay within 12 yd of it" },
		[193757] = { share = 0.0090, aoeShare = 0.0091, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.2%. Ruby Whelp Shell: a helper you can train" },
		[246306] = { share = 0.0099, aoeShare = 0.0094, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +6.1%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[251792] = { share = 0.0132, aoeShare = 0.0137, refIlvl = 321, note = "simmed +6.1%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[251782] = { share = 0.0307, aoeShare = 0.0316, refIlvl = 321, note = "simmed +6.0%. Withered Saptor's Paw: delves: Strength procs" },
		[248583] = { share = 0.0090, aoeShare = 0.0099, refIlvl = 321, note = "simmed +5.6%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[270602] = { share = 0.0206, aoeShare = 0.0208, refIlvl = 298, note = "simmed +5.0%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[250243] = { share = -0.0015, aoeShare = -0.0005, refIlvl = 334, note = "simmed +4.9%. Manaheart's Binding Flame: a shield that bursts" },
		[270160] = { share = -0.0015, aoeShare = -0.0006, refIlvl = 334, note = "simmed +4.9%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[159618] = { share = -0.0018, aoeShare = -0.0008, refIlvl = 334, note = "simmed +4.9%. Mchimba's Ritual Bandages: a shield, no damage" },
		[251783] = { share = 0.0399, aoeShare = 0.0400, refIlvl = 321, note = "simmed +4.8%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[251791] = { share = -0.0014, aoeShare = -0.0008, refIlvl = 321, note = "simmed +4.3%. Holy Retributor's Order: delves" },
		[264507] = { share = 0.0054, aoeShare = 0.0063, refIlvl = 295, note = "simmed +4.2%. Crucible of Erratic Energies" },
		[274499] = { share = -0.0011, aoeShare = -0.0005, refIlvl = 308, note = "simmed +3.9%. Toxiferous Transfusion: only when you take damage" },
		[252957] = { share = 0.0088, aoeShare = 0.0083, refIlvl = 321, note = "simmed +3.8%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[274496] = { share = 0.0090, aoeShare = 0.0095, refIlvl = 308, note = "simmed +3.7%. Ophidian Bone Whistle" },
		[251787] = { share = -0.0077, aoeShare = 0.0149, refIlvl = 321, note = "simmed +3.6%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[245829] = { share = 0.0128, aoeShare = 0.0141, refIlvl = 220, note = "simmed +3.3%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0128, aoeShare = 0.0138, refIlvl = 220, note = "simmed +3.3%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0114, aoeShare = 0.0117, refIlvl = 220, note = "simmed +3.1%. Darkmoon Deck: Void" },
		[280047] = { share = -0.0014, aoeShare = -0.0005, refIlvl = 282, note = "simmed +3.0%. Feathered Bell: a shield" },
		[280123] = { share = -0.0015, aoeShare = -0.0000, refIlvl = 282, note = "simmed +2.9%. Sharp Axe Holster" },
		[250244] = { share = 0.0202, aoeShare = 0.0206, refIlvl = 334, note = "simmed +2.4%. Permafrost Essence: only when you take damage" },
		[250214] = { share = 0.0183, aoeShare = 0.0190, refIlvl = 334, note = "simmed +2.2%. Lightspire Core: its main stat isn't Strength" },
		[250215] = { share = 0.0182, aoeShare = 0.0179, refIlvl = 334, note = "simmed +2.2%. Freightrunner's Flask: its main stat isn't Strength" },
		[274498] = { share = -0.0039, aoeShare = -0.0034, refIlvl = 308, note = "simmed +2.1%. Spirit Ward: a shield" },
		[250225] = { share = 0.0176, aoeShare = 0.0179, refIlvl = 334, note = "simmed +2.1%. Void Execution Mandate: its main stat isn't Strength" },
		[245846] = { share = 0.0023, aoeShare = 0.0019, refIlvl = 220, note = "simmed +2.0%. Darkmoon Deck: Rot" },
		[273794] = { share = 0.0148, aoeShare = 0.0145, refIlvl = 334, note = "simmed +1.8%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[274497] = { share = -0.0040, aoeShare = -0.0040, refIlvl = 308, note = "simmed +1.7%. Spirit-Rending Poison" },
		[281215] = { share = 0.0181, aoeShare = 0.0188, refIlvl = 334, rank = "A", note = "A tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		[280617] = { share = 0, aoeShare = 0, refIlvl = 334, rank = "A", note = "A tier (Wowhead). Lightbearer's Shield Fragment: a big shield, 3 min; no damage, so its score is only its stats" },
		-- not trinkets (estimates)
		[268209] = { share = 0.0100, aoeShare = 0.0250, refIlvl = 334, note = "Aman'muso, Warlord's Vengeance: the guides' best weapon (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0120, refIlvl = 334, aoe = 1.00, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0030, refIlvl = 334, aoe = 3.00, note = "Band of the Swarmcaller: AoE damage proc" },
	},
	rppm = {},
	embellish = {
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Paladin (patch 12.1.7, Midnight Season 2): Retribution and Protection. Everything is in estimated DPS.
--
-- Sources (read 25 Dec 2026):
--   * Stat weights: SimulationCraft via MythicSim, 19 Dec 2026, single target and
--     3-target cleave (scaled here to the single-target baseline).
--     Checked against Noxxic's own SimC runs (23 Dec).
--   * Weapon damage: Noxxic's SimC runs, scaled by the two runs' Strength.
--   * Trinkets: MythicSim's sims of 65 trinkets, single target and cleave. Its gain is
--     for the whole trinket, so the item's own stats are taken off: share is the effect
--     alone. Gains are read in DPS, not percent: those sims start from a lower total.
--     Ranks are Wowhead's. NOT simmed: Twisted Horror's Tendril (an estimate, level with
--     two like it) and Lightbearer's Shield Fragment (counted as no damage).
--   * Zul'jin's Guillotine Technique: those sims wear the Bite of Zul'jan axe, whose set
--     bonus hits a second enemy. That part only counts here with the axe on (with = ...).
--   * Tier: Noxxic (SimC, single target). No cleave number is published: the same is used.
--   * Enchants: MythicSim's enchant sims (3 targets); Jan'alai's Precision and Berserker's
--     Rage are Noxxic's, scaled so both sources agree on Rite of the Hash'ey.
--   * Loa Worshiper's Band, the Gemstone Bandolier, Aqirbane Reliquary, Swarmcaller, the
--     Bite of Zul'jan axes and Adorned Fang: no sim is published, so they are worked out
--     from SimC's spell data (proc rate x uptime x size x these weights).
--     The band counts a Peridot socketed (primary stat or Haste procs), as Wowhead advises.
--     Arcanoweave: an estimate.

-- Retribution: Haste, then Crit, Mastery and Versatility (MythicSim). Noxxic's own run puts Crit just ahead
--     of Haste. Wowhead's guide says Mastery first; neither set of sims agrees.
ns.GearAdvisorProfiles[70] = {
	name = "Retribution",
	primary = "strength",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim and Noxxic, Retribution, 12.1.7),",
	baseDps = 232085,
	weights = { strength = 56.32, crit = 38.14, haste = 40.23, mastery = 36.19, vers = 32.74, wdps = 307 },
	aoeWeights = { strength = 55.62, crit = 37.54, haste = 40.75, mastery = 35.93, vers = 32.68, wdps = 303 },
	goals = {},
	armor = 4,                                   -- Plate
	weapons = { INVTYPE_2HWEAPON = true },
	weaponSub = { [1] = true, [5] = true, [6] = true, [8] = true }, -- two-hand axes, maces, swords, polearms
	tier = { [2] = 0.074, [4] = 0.106 },
	aoeTier = { [2] = 0.074, [4] = 0.106 },
	socket = 0.0039,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0064, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.28%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240906, name = "Flawless Quick Garnet", color = "Garnet", r = { crit = 16, haste = 7 } },
		{ id = 240894, name = "Flawless Versatile Peridot", color = "Peridot", r = { haste = 16, vers = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240916, name = "Flawless Quick Lapis", color = "Lapis", r = { vers = 16, haste = 7 } },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		[16] = {
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0135 },
			{ name = "Jan'alai's Precision", match = "Jan'alai", flatShare = 0.0120 },
			{ name = "Berserker's Rage", match = "Berserker", flatShare = 0.0109 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0108 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0092 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0086 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0026 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270175] = { share = 0.0632, aoeShare = 0.0592, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +10.7%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Avenging Wrath" },
		[270173] = { share = 0.0400, aoeShare = 0.0345, refIlvl = 334, with = { items = { 268209, 268213 }, share = 0, aoeShare = 0.0201 }, rank = "S", note = "S tier (Wowhead), simmed +10.3%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Maze-roa hits a second enemy" },
		[273795] = { share = 0.0273, aoeShare = 0.0310, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +8.7%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[273796] = { share = 0.0270, aoeShare = 0.0228, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.7%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[270165] = { share = 0.0250, aoeShare = 0.0251, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.4%. Keeper's Seething Core: stacking Haste" },
		[193762] = { share = 0.0433, aoeShare = 0.0410, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.4%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[270163] = { share = 0.0231, aoeShare = 0.0285, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.2%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[246304] = { share = 0.0237, aoeShare = 0.0145, refIlvl = 331, rank = "C", note = "C tier (Wowhead), simmed +8.1%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[246305] = { share = 0.0235, aoeShare = 0.0157, refIlvl = 331, rank = "C", note = "C tier (Wowhead), simmed +8.1%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[250259] = { share = 0.0222, aoeShare = 0.0194, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.1%. Sapling of the Dawnroot: summons a helper" },
		[270164] = { share = 0.0219, aoeShare = 0.0233, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.1%. Gebbo's Bottomless Bag: passive, random stats" },
		[270168] = { share = 0.0425, aoeShare = 0.0430, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.0%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[250245] = { share = 0.0196, aoeShare = 0.0195, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.8%. Tumor of the Swarm: damage procs that heal you" },
		[246307] = { share = 0.0193, aoeShare = 0.0110, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.6%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[250238] = { share = 0.0164, aoeShare = 0.0139, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +7.4%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[241340] = { share = 0.0395, aoeShare = 0.0306, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.3%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[273797] = { share = 0.0160, aoeShare = 0.0153, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.3%. Tattered Amani War Banner: stay within 12 yd of it" },
		[250228] = { share = 0.0150, aoeShare = 0.0149, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.2%. Resonant Bellowstone: stacking Crit" },
		[274493] = { share = 0.0178, aoeShare = 0.0181, refIlvl = 321, rank = "C", note = "C tier (Wowhead), simmed +7.0%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[265657] = { share = 0.0169, aoeShare = 0.0169, refIlvl = 321, note = "simmed +6.8%. Fiber of Living Agony: delves: Crit procs" },
		[251782] = { share = 0.0318, aoeShare = 0.0308, refIlvl = 321, note = "simmed +6.8%. Withered Saptor's Paw: delves: Strength procs" },
		[251792] = { share = 0.0160, aoeShare = 0.0167, refIlvl = 321, rank = "C", note = "C tier (Wowhead), simmed +6.7%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[250229] = { share = 0.0301, aoeShare = 0.0298, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.6%. Idol of the War Loa: Strength procs" },
		[270602] = { share = 0.0319, aoeShare = 0.0278, refIlvl = 298, note = "simmed +6.4%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[158367] = { share = 0.0073, aoeShare = 0.0134, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.3%. Merektha's Fang: 2 min on-use poison cone" },
		[248583] = { share = 0.0119, aoeShare = 0.0120, refIlvl = 321, note = "simmed +6.2%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[193757] = { share = 0.0061, aoeShare = 0.0061, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +6.1%. Ruby Whelp Shell: a helper you can train" },
		[246306] = { share = 0.0072, aoeShare = -0.0019, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +6.1%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[270174] = { share = 0.0211, aoeShare = 0.0211, refIlvl = 334, note = "simmed +5.4%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[270160] = { share = -0.0012, aoeShare = -0.0004, refIlvl = 334, note = "simmed +5.2%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[159618] = { share = -0.0014, aoeShare = -0.0007, refIlvl = 334, note = "simmed +5.2%. Mchimba's Ritual Bandages: a shield, no damage" },
		[250243] = { share = -0.0014, aoeShare = -0.0006, refIlvl = 334, note = "simmed +5.2%. Manaheart's Binding Flame: a shield that bursts" },
		[251783] = { share = 0.0418, aoeShare = 0.0415, refIlvl = 321, note = "simmed +5.2%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[251791] = { share = -0.0010, aoeShare = -0.0004, refIlvl = 321, note = "simmed +4.6%. Holy Retributor's Order: delves" },
		[251787] = { share = -0.0012, aoeShare = 0.0176, refIlvl = 321, note = "simmed +4.6%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[264507] = { share = 0.0051, aoeShare = 0.0054, refIlvl = 295, note = "simmed +4.4%. Crucible of Erratic Energies" },
		[274499] = { share = -0.0007, aoeShare = -0.0005, refIlvl = 308, note = "simmed +4.1%. Toxiferous Transfusion: only when you take damage" },
		[274496] = { share = 0.0097, aoeShare = 0.0103, refIlvl = 308, note = "simmed +3.8%. Ophidian Bone Whistle" },
		[252957] = { share = 0.0057, aoeShare = 0.0039, refIlvl = 321, note = "simmed +3.5%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[245829] = { share = 0.0126, aoeShare = 0.0132, refIlvl = 220, note = "simmed +3.4%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0123, aoeShare = 0.0123, refIlvl = 220, note = "simmed +3.4%. Darkmoon Deck: Blood" },
		[280047] = { share = -0.0000, aoeShare = -0.0010, refIlvl = 282, note = "simmed +3.3%. Feathered Bell: a shield" },
		[250225] = { share = 0.0258, aoeShare = 0.0240, refIlvl = 334, note = "simmed +3.2%. Void Execution Mandate: its main stat isn't Strength" },
		[280123] = { share = -0.0015, aoeShare = -0.0003, refIlvl = 282, note = "simmed +3.1%. Sharp Axe Holster" },
		[245750] = { share = 0.0101, aoeShare = 0.0096, refIlvl = 220, note = "simmed +3.1%. Darkmoon Deck: Void" },
		[250215] = { share = 0.0239, aoeShare = 0.0204, refIlvl = 334, note = "simmed +3.0%. Freightrunner's Flask: its main stat isn't Strength" },
		[250224] = { share = 0.0237, aoeShare = 0.0242, refIlvl = 334, note = "simmed +2.9%. Mindpiercer's Sigil: for casters" },
		[270171] = { share = -0.0034, aoeShare = -0.0034, refIlvl = 334, note = "simmed +2.5%. Preternatural Antivenom: for healers" },
		[193748] = { share = -0.0038, aoeShare = -0.0039, refIlvl = 334, note = "simmed +2.4%. Kyrakka's Searing Embers: for healers" },
		[270169] = { share = -0.0051, aoeShare = -0.0055, refIlvl = 334, note = "simmed +2.4%. Hex Lord's Dooming Idol: for casters" },
		[250214] = { share = 0.0194, aoeShare = 0.0194, refIlvl = 334, note = "simmed +2.4%. Lightspire Core: its main stat isn't Strength" },
		[270167] = { share = -0.0054, aoeShare = -0.0055, refIlvl = 334, note = "simmed +2.4%. Wavecaller's Seastone: for casters" },
		[274497] = { share = -0.0044, aoeShare = -0.0051, refIlvl = 308, note = "simmed +2.2%. Spirit-Rending Poison" },
		[273794] = { share = 0.0176, aoeShare = 0.0163, refIlvl = 334, note = "simmed +2.2%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[245846] = { share = 0.0021, aoeShare = 0.0018, refIlvl = 220, note = "simmed +2.1%. Darkmoon Deck: Rot" },
		[274494] = { share = -0.0031, aoeShare = -0.0025, refIlvl = 308, note = "simmed +2.1%. Chiral Marrowgrafter: for healers" },
		[274498] = { share = -0.0039, aoeShare = -0.0038, refIlvl = 308, note = "simmed +1.8%. Spirit Ward: a shield" },
		[273649] = { share = 0.0109, aoeShare = 0.0096, refIlvl = 334, note = "simmed +1.4%. Stormbound Emblem of Dazar: for casters" },
		[250248] = { share = 0.0006, aoeShare = 0.0006, refIlvl = 334, note = "simmed +0.1%. Mycolic Medicine: for healers" },
		[250244] = { share = 0.0006, aoeShare = 0.0002, refIlvl = 334, note = "simmed +0.1%. Permafrost Essence: only when you take damage" },
		[250255] = { share = 0.0006, aoeShare = 0.0002, refIlvl = 334, note = "simmed +0.1%. Unstable Felheart Crystal: for healers" },
		[250254] = { share = 0.0004, aoeShare = 0.0000, refIlvl = 334, note = "simmed +0.1%. Seed of Radiant Hope: for healers" },
		[280091] = { share = 0.0002, aoeShare = 0.0005, refIlvl = 282, note = "simmed +0.0%. Latent Purifier: for healers" },
		[274495] = { share = 0.0001, aoeShare = 0.0002, refIlvl = 308, note = "simmed +0.0%. Pulse Seeker's Oculus: for healers" },
		[270162] = { share = -0.0125, aoeShare = -0.0078, refIlvl = 334, note = "simmed +-1.5%. Soulcoiler Ritual Vessel: for healers" },
		[281215] = { share = 0.0200, aoeShare = 0.0200, refIlvl = 334, rank = "B", note = "B tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		-- not trinkets (worked out from spell data, see above)
		[268213] = { share = 0.0042, aoeShare = 0.0058, refIlvl = 334, note = "Maze-roa, Warlord's Fury: the guides' best weapon (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0107, aoeShare = 0.0107, refIlvl = 334, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0023, aoeShare = 0.0059, refIlvl = 334, note = "Band of the Swarmcaller: AoE damage proc" },
		[251513] = { share = 0.0133, aoeShare = 0.0134, refIlvl = 331, note = "Loa Worshiper's Band: Loa procs, the guides' first craft; keep a Peridot socketed for its Haste" },
	},
	rppm = {
		[281239] = { ppm = 4, hasted = true },   -- Corroded Hulk's Skullcap (AoE damage)
	},
	embellish = {
		{ match = "Double the gems", with = { items = { 251513 }, share = 0.0133, aoeShare = 0.0134 }, note = "Stabilizing Gemstone Bandolier: doubles Loa Worshiper's Band, worth nothing without it" },
		{ match = "Rush of Fangs", share = 0.008, note = "Adorned Fang: stacking Haste procs, more on low-health targets" },
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Protection: all four secondaries sim within 2% of each other for DAMAGE, so item level decides; Noxxic's
--     own run agrees. Wowhead puts Haste first, for survival and Holy Power.
ns.GearAdvisorProfiles[66] = {
	name = "Protection",
	primary = "strength",
	weightSource = "It ranks by DAMAGE, not survival (shield trinkets score low), and weighs what you wear and carry: stat weights and trinkets from SimC (MythicSim and Noxxic, Protection, 12.1.7),",
	baseDps = 172090,
	weights = { strength = 44.05, crit = 27.71, haste = 27.42, mastery = 27.26, vers = 27.84, wdps = 246 },
	aoeWeights = { strength = 43.77, crit = 28.19, haste = 26.84, mastery = 27.28, vers = 28.09, wdps = 245 },
	goals = {},
	armor = 4,                                   -- Plate
	weapons = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_SHIELD = true },
	weaponSub = { [0] = true, [4] = true, [7] = true }, -- one-hand axes, maces, swords
	tier = { [2] = 0.033, [4] = 0.072 },
	aoeTier = { [2] = 0.033, [4] = 0.072 },
	socket = 0.0037,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,        -- cleave: what the sims used
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0057, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 1.14%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
		{ id = 240916, name = "Flawless Quick Lapis", color = "Lapis", r = { vers = 16, haste = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
		{ id = 240906, name = "Flawless Quick Garnet", color = "Garnet", r = { crit = 16, haste = 7 } },
		{ id = 240894, name = "Flawless Versatile Peridot", color = "Peridot", r = { haste = 16, vers = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240902, name = "Flawless Versatile Amethyst", color = "Amethyst", r = { mastery = 16, vers = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
		},
		[16] = {
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0144 },
			{ name = "Jan'alai's Precision", match = "Jan'alai", flatShare = 0.0127 },
			{ name = "Berserker's Rage", match = "Berserker", flatShare = 0.0119 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0109 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0101 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0100 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0031 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270175] = { share = 0.0623, aoeShare = 0.0614, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +10.5%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Avenging Wrath" },
		[270173] = { share = 0.0371, aoeShare = 0.0330, refIlvl = 334, with = { items = { 268209, 268213 }, share = 0, aoeShare = 0.0175 }, rank = "S", note = "S tier (Wowhead), simmed +10.2%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Aman'muso hits a second enemy" },
		[193762] = { share = 0.0501, aoeShare = 0.0470, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +9.0%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[273796] = { share = 0.0260, aoeShare = 0.0252, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.8%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[273795] = { share = 0.0255, aoeShare = 0.0285, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.8%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[250245] = { share = 0.0252, aoeShare = 0.0257, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.7%. Tumor of the Swarm: damage procs that heal you" },
		[270165] = { share = 0.0226, aoeShare = 0.0218, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +8.4%. Keeper's Seething Core: stacking Haste" },
		[270163] = { share = 0.0216, aoeShare = 0.0261, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.3%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[270164] = { share = 0.0212, aoeShare = 0.0211, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +8.2%. Gebbo's Bottomless Bag: passive, random stats" },
		[250259] = { share = 0.0206, aoeShare = 0.0174, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.2%. Sapling of the Dawnroot: summons a helper" },
		[158367] = { share = 0.0173, aoeShare = 0.0154, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.8%. Merektha's Fang: 2 min on-use poison cone" },
		[270168] = { share = 0.0403, aoeShare = 0.0332, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +7.8%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[273797] = { share = 0.0171, aoeShare = 0.0184, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.7%. Tattered Amani War Banner: stay within 12 yd of it" },
		[250238] = { share = 0.0153, aoeShare = 0.0141, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.5%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[246305] = { share = 0.0157, aoeShare = 0.0140, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.4%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[270174] = { share = 0.0373, aoeShare = 0.0365, refIlvl = 334, note = "simmed +7.4%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[250228] = { share = 0.0132, aoeShare = 0.0128, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +7.3%. Resonant Bellowstone: stacking Crit" },
		[246304] = { share = 0.0144, aoeShare = 0.0148, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.3%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[274493] = { share = 0.0179, aoeShare = 0.0174, refIlvl = 321, note = "simmed +7.2%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[265657] = { share = 0.0167, aoeShare = 0.0167, refIlvl = 321, note = "simmed +7.1%. Fiber of Living Agony: delves: Crit procs" },
		[251792] = { share = 0.0158, aoeShare = 0.0158, refIlvl = 321, note = "simmed +7.0%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[270602] = { share = 0.0360, aoeShare = 0.0358, refIlvl = 298, note = "simmed +6.9%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[241340] = { share = 0.0322, aoeShare = 0.0308, refIlvl = 331, rank = "C", note = "C tier (Wowhead), simmed +6.8%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[246307] = { share = 0.0106, aoeShare = 0.0103, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +6.8%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[250229] = { share = 0.0321, aoeShare = 0.0313, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.8%. Idol of the War Loa: Strength procs" },
		[251782] = { share = 0.0331, aoeShare = 0.0339, refIlvl = 321, note = "simmed +6.7%. Withered Saptor's Paw: delves: Strength procs" },
		[193757] = { share = 0.0066, aoeShare = 0.0072, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.5%. Ruby Whelp Shell: a helper you can train" },
		[248583] = { share = 0.0115, aoeShare = 0.0106, refIlvl = 321, note = "simmed +6.4%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[246306] = { share = 0.0024, aoeShare = 0.0008, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +5.8%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[159618] = { share = -0.0008, aoeShare = -0.0010, refIlvl = 334, note = "simmed +5.5%. Mchimba's Ritual Bandages: a shield, no damage" },
		[250243] = { share = -0.0009, aoeShare = -0.0021, refIlvl = 334, note = "simmed +5.5%. Manaheart's Binding Flame: a shield that bursts" },
		[270160] = { share = -0.0020, aoeShare = -0.0015, refIlvl = 334, note = "simmed +5.4%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[251783] = { share = 0.0410, aoeShare = 0.0418, refIlvl = 321, note = "simmed +5.0%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[251791] = { share = -0.0009, aoeShare = -0.0007, refIlvl = 321, note = "simmed +4.9%. Holy Retributor's Order: delves" },
		[251787] = { share = -0.0015, aoeShare = 0.0125, refIlvl = 321, note = "simmed +4.8%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[264507] = { share = 0.0060, aoeShare = 0.0051, refIlvl = 295, note = "simmed +4.7%. Crucible of Erratic Energies" },
		[274499] = { share = -0.0006, aoeShare = -0.0008, refIlvl = 308, note = "simmed +4.4%. Toxiferous Transfusion: only when you take damage" },
		[250224] = { share = 0.0311, aoeShare = 0.0323, refIlvl = 334, note = "simmed +3.8%. Mindpiercer's Sigil: for casters" },
		[274496] = { share = 0.0101, aoeShare = 0.0107, refIlvl = 308, note = "simmed +3.8%. Ophidian Bone Whistle" },
		[252957] = { share = 0.0087, aoeShare = 0.0064, refIlvl = 321, note = "simmed +3.8%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[245829] = { share = 0.0126, aoeShare = 0.0122, refIlvl = 220, note = "simmed +3.5%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0119, aoeShare = 0.0123, refIlvl = 220, note = "simmed +3.4%. Darkmoon Deck: Blood" },
		[280123] = { share = -0.0006, aoeShare = 0.0000, refIlvl = 282, note = "simmed +3.4%. Sharp Axe Holster" },
		[280047] = { share = -0.0009, aoeShare = -0.0005, refIlvl = 282, note = "simmed +3.4%. Feathered Bell: a shield" },
		[245750] = { share = 0.0105, aoeShare = 0.0099, refIlvl = 220, note = "simmed +3.3%. Darkmoon Deck: Void" },
		[273649] = { share = 0.0223, aoeShare = 0.0210, refIlvl = 334, note = "simmed +2.7%. Stormbound Emblem of Dazar: for casters" },
		[250215] = { share = 0.0222, aoeShare = 0.0224, refIlvl = 334, note = "simmed +2.7%. Freightrunner's Flask: its main stat isn't Strength" },
		[250225] = { share = 0.0215, aoeShare = 0.0202, refIlvl = 334, note = "simmed +2.6%. Void Execution Mandate: its main stat isn't Strength" },
		[193748] = { share = -0.0032, aoeShare = -0.0037, refIlvl = 334, note = "simmed +2.4%. Kyrakka's Searing Embers: for healers" },
		[270171] = { share = -0.0032, aoeShare = -0.0030, refIlvl = 334, note = "simmed +2.4%. Preternatural Antivenom: for healers" },
		[245846] = { share = 0.0038, aoeShare = 0.0017, refIlvl = 220, note = "simmed +2.4%. Darkmoon Deck: Rot" },
		[250214] = { share = 0.0189, aoeShare = 0.0193, refIlvl = 334, note = "simmed +2.3%. Lightspire Core: its main stat isn't Strength" },
		[270169] = { share = -0.0041, aoeShare = -0.0049, refIlvl = 334, note = "simmed +2.3%. Hex Lord's Dooming Idol: for casters" },
		[270167] = { share = -0.0044, aoeShare = -0.0048, refIlvl = 334, note = "simmed +2.3%. Wavecaller's Seastone: for casters" },
		[274498] = { share = -0.0031, aoeShare = -0.0043, refIlvl = 308, note = "simmed +2.2%. Spirit Ward: a shield" },
		[250244] = { share = 0.0174, aoeShare = 0.0170, refIlvl = 334, note = "simmed +2.1%. Permafrost Essence: only when you take damage" },
		[274494] = { share = -0.0034, aoeShare = -0.0029, refIlvl = 308, note = "simmed +2.1%. Chiral Marrowgrafter: for healers" },
		[274497] = { share = -0.0042, aoeShare = -0.0044, refIlvl = 308, note = "simmed +2.0%. Spirit-Rending Poison" },
		[273794] = { share = 0.0155, aoeShare = 0.0146, refIlvl = 334, note = "simmed +1.9%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[274495] = { share = 0.0004, aoeShare = -0.0001, refIlvl = 308, note = "simmed +0.1%. Pulse Seeker's Oculus: for healers" },
		[280091] = { share = 0.0004, aoeShare = 0.0004, refIlvl = 282, note = "simmed +0.1%. Latent Purifier: for healers" },
		[250254] = { share = 0.0003, aoeShare = -0.0002, refIlvl = 334, note = "simmed +0.0%. Seed of Radiant Hope: for healers" },
		[250248] = { share = 0.0001, aoeShare = 0.0011, refIlvl = 334, note = "simmed +0.0%. Mycolic Medicine: for healers" },
		[250255] = { share = 0.0001, aoeShare = 0.0001, refIlvl = 334, note = "simmed +0.0%. Unstable Felheart Crystal: for healers" },
		[270162] = { share = -0.0091, aoeShare = -0.0142, refIlvl = 334, note = "simmed +-1.1%. Soulcoiler Ritual Vessel: for healers" },
		[281215] = { share = 0.0179, aoeShare = 0.0173, refIlvl = 334, rank = "A", note = "A tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		[280617] = { share = 0, aoeShare = 0, refIlvl = 334, rank = "A", note = "A tier (Wowhead). Lightbearer's Shield Fragment: a big shield, 3 min; no damage, so its score is only its stats" },
		-- not trinkets (worked out from spell data, see above)
		[268209] = { share = 0.0056, aoeShare = 0.0081, refIlvl = 334, note = "Aman'muso, Warlord's Vengeance: the guides' best weapon (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0108, aoeShare = 0.0108, refIlvl = 334, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0031, aoeShare = 0.0082, refIlvl = 334, note = "Band of the Swarmcaller: AoE damage proc" },
		[251513] = { share = 0.0129, aoeShare = 0.0129, refIlvl = 331, note = "Loa Worshiper's Band: Loa procs; keep a Peridot socketed for its Haste" },
	},
	rppm = {
		[281239] = { ppm = 4, hasted = true },   -- Corroded Hulk's Skullcap (AoE damage)
	},
	embellish = {
		{ match = "Double the gems", with = { items = { 251513 }, share = 0.0129, aoeShare = 0.0129 }, note = "Stabilizing Gemstone Bandolier: doubles Loa Worshiper's Band, worth nothing without it" },
		{ match = "Rush of Fangs", share = 0.007, note = "Adorned Fang: stacking Haste procs, more on low-health targets" },
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Death Knight (patch 12.1.7, Midnight Season 2): Blood, Frost and Unholy. Everything is in estimated DPS.
--
-- Sources (read 26 Dec 2026):
--   * Stat weights: SimulationCraft via MythicSim, 19-20 Dec 2026, single target.
--     Checked against Noxxic's own SimC runs (23 Dec).
--   * NO cleave sims are published for Death Knights ("soon" on MythicSim), so the AoE set uses
--     the single-target stat weights and tier values. A trinket's AoE value is an ESTIMATE: its
--     single-target effect, changed by as much as cleave changes it for the other Strength
--     specs that do have those sims (Blood: the two Protection specs).
--   * Weapon damage: Noxxic's SimC runs, scaled by the two runs' Strength.
--   * Trinkets: MythicSim's sims of 56 trinkets. Its gain is for the whole trinket, so the
--     item's own stats are taken off: share is the effect alone. Gains are read in DPS, not
--     percent: those sims start from a lower total. Ranks are Wowhead's. NOT simmed: Twisted
--     Horror's Tendril (an estimate, level with two like it).
--   * Tier: Noxxic (SimC, single target).
--   * Runeforges: which one goes where is Wowhead's and Noxxic's advice. Nobody publishes sims of
--     them, so the values are rough: Fallen Crusader from SimC's spell data (15% Strength, up about
--     60% of the time), the guides' pick set just above it, the others below. They replace a
--     weapon enchant, and are worth several times the best one (Rite of the Hash'ey).
--   * Loa Worshiper's Band, Aqirbane Reliquary, Swarmcaller, the Zul'jan axes and Ula'tek's sword:
--     no sims either; worked out from the Paladin numbers with these weights. Arcanoweave and
--     Adorned Fang: estimates.

-- Blood: Mastery, Critical Strike and Versatility sim within 2% of each other for DAMAGE, Haste behind;
--     Noxxic's own run agrees. Wowhead puts Haste first for San'layn builds and last for Deathbringer.
ns.GearAdvisorProfiles[250] = {
	name = "Blood",
	primary = "strength",
	weightSource = "It ranks by DAMAGE, not survival (shield trinkets score low), and weighs what you wear and carry: stat weights and trinkets from single-target SimC (MythicSim and Noxxic, Blood, 12.1.7; the AoE side is an estimate),",
	baseDps = 128687,
	weights = { strength = 28.82, crit = 23, haste = 19.43, mastery = 23.03, vers = 22.74, wdps = 147 },
	aoeWeights = { strength = 28.82, crit = 23, haste = 19.43, mastery = 23.03, vers = 22.74, wdps = 147 }, -- (no cleave sims: the same)
	goals = {},
	armor = 4,                                   -- Plate
	weapons = { INVTYPE_2HWEAPON = true },
	weaponSub = { [1] = true, [5] = true, [6] = true, [8] = true }, -- two-hand axes, maces, swords, polearms
	tier = { [2] = 0.021, [4] = 0.019 },
	aoeTier = { [2] = 0.021, [4] = 0.019 },
	socket = 0.0041,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0040, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 0.80%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240902, name = "Flawless Versatile Amethyst", color = "Amethyst", r = { mastery = 16, vers = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
		{ id = 240918, name = "Flawless Masterful Lapis", color = "Lapis", r = { vers = 16, mastery = 7 } },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
	},
	runes = { -- the runeforge for each weapon: the first line that fits
		-- (Fallen Crusader is as good for Deathbringer on big pulls: left alone when it's on)
		{ main = "Sanguination", also = "Fallen Crusader" },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
		},
		[16] = { -- (what a worn one is worth; "runes" picks)
			{ name = "Rune of Sanguination", match = "Sanguination", rune = true, flatShare = 0.0850 },
			{ name = "Rune of the Fallen Crusader", match = "Fallen Crusader", rune = true, flatShare = 0.0800 },
			{ name = "Rune of the Stoneskin Gargoyle", match = "Stoneskin Gargoyle", rune = true, flatShare = 0.0450 },
			{ name = "Rune of Razorice", match = "Razorice", rune = true, flatShare = 0.0300 },
			{ name = "Rune of the Apocalypse", match = "Apocalypse", rune = true, flatShare = 0.0100 },
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0129 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0102 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0091 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0070 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0044 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270175] = { share = 0.0673, aoeShare = 0.0649, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +11.7%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Dancing Rune Weapon" },
		[270173] = { share = 0.0496, aoeShare = 0.0441, refIlvl = 334, with = { items = { 268209, 268213 }, share = 0, aoeShare = 0.0175 }, rank = "S", note = "S tier (Wowhead), simmed +11.3%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Maze-roa hits a second enemy" },
		[250245] = { share = 0.0354, aoeShare = 0.0369, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +9.5%. Tumor of the Swarm: damage procs that heal you" },
		[270168] = { share = 0.0494, aoeShare = 0.0442, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +9.4%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[273795] = { share = 0.0288, aoeShare = 0.0324, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.7%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[270163] = { share = 0.0281, aoeShare = 0.0340, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.6%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[250259] = { share = 0.0268, aoeShare = 0.0229, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.4%. Sapling of the Dawnroot: summons a helper" },
		[158367] = { share = 0.0255, aoeShare = 0.0291, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.3%. Merektha's Fang: 2 min on-use poison cone" },
		[246304] = { share = 0.0260, aoeShare = 0.0272, refIlvl = 331, note = "simmed +8.2%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[273796] = { share = 0.0242, aoeShare = 0.0239, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.1%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[246305] = { share = 0.0248, aoeShare = 0.0243, refIlvl = 331, note = "simmed +8.0%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[250238] = { share = 0.0235, aoeShare = 0.0242, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.0%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[270164] = { share = 0.0232, aoeShare = 0.0236, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.0%. Gebbo's Bottomless Bag: passive, random stats" },
		[270165] = { share = 0.0232, aoeShare = 0.0229, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.0%. Keeper's Seething Core: stacking Haste" },
		[241340] = { share = 0.0347, aoeShare = 0.0340, refIlvl = 331, note = "simmed +7.5%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[246307] = { share = 0.0204, aoeShare = 0.0206, refIlvl = 331, note = "simmed +7.5%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[273797] = { share = 0.0166, aoeShare = 0.0198, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.2%. Tattered Amani War Banner: stay within 12 yd of it" },
		[250228] = { share = 0.0164, aoeShare = 0.0168, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +7.1%. Resonant Bellowstone: stacking Crit" },
		[193762] = { share = 0.0335, aoeShare = 0.0315, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +6.9%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[246306] = { share = 0.0159, aoeShare = 0.0132, refIlvl = 331, note = "simmed +6.9%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[274493] = { share = 0.0189, aoeShare = 0.0191, refIlvl = 321, rank = "A", note = "A tier (Wowhead), simmed +6.9%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[265657] = { share = 0.0182, aoeShare = 0.0188, refIlvl = 321, note = "simmed +6.8%. Fiber of Living Agony: delves: Crit procs" },
		[270174] = { share = 0.0272, aoeShare = 0.0273, refIlvl = 334, note = "simmed +6.7%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[250229] = { share = 0.0270, aoeShare = 0.0271, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.6%. Idol of the War Loa: Strength procs" },
		[251792] = { share = 0.0149, aoeShare = 0.0152, refIlvl = 321, note = "simmed +6.4%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[251782] = { share = 0.0290, aoeShare = 0.0297, refIlvl = 321, note = "simmed +6.2%. Withered Saptor's Paw: delves: Strength procs" },
		[193757] = { share = 0.0079, aoeShare = 0.0083, refIlvl = 334, note = "simmed +6.0%. Ruby Whelp Shell: a helper you can train" },
		[248583] = { share = 0.0105, aoeShare = 0.0105, refIlvl = 321, note = "simmed +5.8%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[270602] = { share = 0.0209, aoeShare = 0.0209, refIlvl = 298, note = "simmed +5.4%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[251783] = { share = 0.0413, aoeShare = 0.0418, refIlvl = 321, rank = "B", note = "B tier (Wowhead), simmed +5.2%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[270160] = { share = -0.0010, aoeShare = -0.0003, refIlvl = 334, note = "simmed +4.9%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[250243] = { share = -0.0015, aoeShare = -0.0016, refIlvl = 334, note = "simmed +4.9%. Manaheart's Binding Flame: a shield that bursts" },
		[159618] = { share = -0.0024, aoeShare = -0.0020, refIlvl = 334, note = "simmed +4.8%. Mchimba's Ritual Bandages: a shield, no damage" },
		[252957] = { share = 0.0130, aoeShare = 0.0109, refIlvl = 321, note = "simmed +4.7%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[274496] = { share = 0.0120, aoeShare = 0.0127, refIlvl = 308, note = "simmed +4.4%. Ophidian Bone Whistle" },
		[251791] = { share = -0.0011, aoeShare = -0.0007, refIlvl = 321, note = "simmed +4.3%. Holy Retributor's Order: delves" },
		[264507] = { share = 0.0053, aoeShare = 0.0053, refIlvl = 295, note = "simmed +4.2%. Crucible of Erratic Energies" },
		[251787] = { share = -0.0024, aoeShare = 0.0159, refIlvl = 321, note = "simmed +4.2%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[274499] = { share = -0.0019, aoeShare = -0.0017, refIlvl = 308, note = "simmed +3.7%. Toxiferous Transfusion: only when you take damage" },
		[250215] = { share = 0.0291, aoeShare = 0.0290, refIlvl = 334, note = "simmed +3.7%. Freightrunner's Flask: its main stat isn't Strength" },
		[245829] = { share = 0.0141, aoeShare = 0.0146, refIlvl = 220, note = "simmed +3.5%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0129, aoeShare = 0.0136, refIlvl = 220, note = "simmed +3.4%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0111, aoeShare = 0.0110, refIlvl = 220, note = "simmed +3.1%. Darkmoon Deck: Void" },
		[280047] = { share = -0.0004, aoeShare = 0.0003, refIlvl = 282, note = "simmed +3.1%. Feathered Bell: a shield" },
		[280123] = { share = -0.0010, aoeShare = 0.0001, refIlvl = 282, note = "simmed +3.0%. Sharp Axe Holster" },
		[273794] = { share = 0.0212, aoeShare = 0.0203, refIlvl = 334, note = "simmed +2.7%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[250214] = { share = 0.0204, aoeShare = 0.0210, refIlvl = 334, note = "simmed +2.6%. Lightspire Core: its main stat isn't Strength" },
		[245846] = { share = 0.0040, aoeShare = 0.0028, refIlvl = 220, note = "simmed +2.3%. Darkmoon Deck: Rot" },
		[274498] = { share = -0.0053, aoeShare = -0.0057, refIlvl = 308, note = "simmed +2.2%. Spirit Ward: a shield" },
		[250225] = { share = 0.0167, aoeShare = 0.0163, refIlvl = 334, note = "simmed +2.1%. Void Execution Mandate: its main stat isn't Strength" },
		[250244] = { share = 0.0160, aoeShare = 0.0160, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +2.0%. Permafrost Essence: only when you take damage" },
		[274497] = { share = -0.0050, aoeShare = -0.0051, refIlvl = 308, note = "simmed +1.8%. Spirit-Rending Poison" },
		[281215] = { share = 0.0198, aoeShare = 0.0198, refIlvl = 334, note = "not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		[280617] = { share = 0, aoeShare = 0, refIlvl = 334, note = "Lightbearer's Shield Fragment: a big shield, 3 min; no damage, so its score is only its stats" },
		-- not trinkets (worked out, see above)
		[268213] = { share = 0.0075, aoeShare = 0.0105, refIlvl = 334, note = "Maze-roa, Warlord's Fury: the guides' best weapon (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0116, aoeShare = 0.0116, refIlvl = 334, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0041, aoeShare = 0.0106, refIlvl = 334, note = "Band of the Swarmcaller: AoE damage proc" },
		[251513] = { share = 0.0132, aoeShare = 0.0132, refIlvl = 331, note = "Loa Worshiper's Band: Loa procs; keep an Amethyst socketed for its extra stats" },
	},
	rppm = {
		[281239] = { ppm = 4, hasted = true },   -- Corroded Hulk's Skullcap (AoE damage)
	},
	embellish = {
		{ match = "Double the gems", with = { items = { 251513 }, share = 0.0132, aoeShare = 0.0132 }, note = "Stabilizing Gemstone Bandolier: doubles Loa Worshiper's Band, worth nothing without it" },
		{ match = "Rush of Fangs", share = 0.007, note = "Adorned Fang: stacking Haste procs, more on low-health targets" },
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Frost: Critical Strike far ahead, nearly worth Strength, then Haste, Mastery and Versatility; Noxxic's own
--     run agrees. Wowhead has Mastery ahead of Haste.
ns.GearAdvisorProfiles[251] = {
	name = "Frost",
	primary = "strength",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from single-target SimC (MythicSim and Noxxic, Frost, 12.1.7; the AoE side is an estimate),",
	baseDps = 263280,
	weights = { strength = 71.86, crit = 64.59, haste = 48.14, mastery = 44.31, vers = 34.06, wdps = 215, ohdps = 63 },
	aoeWeights = { strength = 71.86, crit = 64.59, haste = 48.14, mastery = 44.31, vers = 34.06, wdps = 215, ohdps = 63 }, -- (no cleave sims: the same)
	goals = {},
	armor = 4,                                   -- Plate
	dualWield = true,
	twoHandShare = -0.05,  -- a two-hander is usable, but the guides call it not competitive this season (the set speeds up auto attacks); size estimated
	weapons = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true },
	weaponSub = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true }, -- axes, maces, swords, polearms
	tier = { [2] = 0.043, [4] = 0.025 },
	aoeTier = { [2] = 0.043, [4] = 0.025 },
	socket = 0.0052,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0049, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 0.97%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240906, name = "Flawless Quick Garnet", color = "Garnet", r = { crit = 16, haste = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
		{ id = 240916, name = "Flawless Quick Lapis", color = "Lapis", r = { vers = 16, haste = 7 } },
	},
	runes = { -- the runeforge for each weapon: the first line that fits
		-- with Shattering Blade: Razorice in the main hand, so it lands on what you Frost Strike
		{ hands = 2, talent = 207057, main = "Razorice", off = "Fallen Crusader" },
		{ hands = 2, main = "Fallen Crusader", off = "Stoneskin Gargoyle", either = true },
		{ main = "Fallen Crusader" },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		[16] = { -- (what a worn one is worth; "runes" picks)
			{ name = "Rune of Razorice", match = "Razorice", rune = true, flatShare = 0.0850 },
			{ name = "Rune of the Fallen Crusader", match = "Fallen Crusader", rune = true, flatShare = 0.0800 },
			{ name = "Rune of the Stoneskin Gargoyle", match = "Stoneskin Gargoyle", rune = true, flatShare = 0.0450 },
			{ name = "Rune of Sanguination", match = "Sanguination", rune = true, flatShare = 0.0200 },
			{ name = "Rune of the Apocalypse", match = "Apocalypse", rune = true, flatShare = 0.0100 },
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0145 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0108 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0083 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0083 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0023 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270175] = { share = 0.0712, aoeShare = 0.0673, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +13.4%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; line it up with Pillar of Frost" },
		[270173] = { share = 0.0304, aoeShare = 0.0263, refIlvl = 334, with = { items = { 268209, 268213 }, share = 0, aoeShare = 0.0201 }, rank = "S", note = "S tier (Wowhead), simmed +10.0%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Aman'muso hits a second enemy" },
		[246304] = { share = 0.0278, aoeShare = 0.0243, refIlvl = 331, note = "simmed +9.5%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[270165] = { share = 0.0247, aoeShare = 0.0239, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +9.3%. Keeper's Seething Core: stacking Haste" },
		[250228] = { share = 0.0238, aoeShare = 0.0230, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +9.2%. Resonant Bellowstone: stacking Crit" },
		[270164] = { share = 0.0238, aoeShare = 0.0236, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +9.2%. Gebbo's Bottomless Bag: passive, random stats" },
		[246305] = { share = 0.0228, aoeShare = 0.0197, refIlvl = 331, note = "simmed +8.9%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[273796] = { share = 0.0207, aoeShare = 0.0181, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.8%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[265657] = { share = 0.0259, aoeShare = 0.0255, refIlvl = 321, note = "simmed +8.7%. Fiber of Living Agony: delves: Crit procs" },
		[273795] = { share = 0.0193, aoeShare = 0.0215, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +8.6%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[250229] = { share = 0.0329, aoeShare = 0.0329, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +8.6%. Idol of the War Loa: Strength procs" },
		[273797] = { share = 0.0187, aoeShare = 0.0185, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.5%. Tattered Amani War Banner: stay within 12 yd of it" },
		[270163] = { share = 0.0175, aoeShare = 0.0209, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +8.4%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[250238] = { share = 0.0169, aoeShare = 0.0147, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.3%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[246307] = { share = 0.0173, aoeShare = 0.0148, refIlvl = 331, note = "simmed +8.2%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[250259] = { share = 0.0152, aoeShare = 0.0130, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +8.1%. Sapling of the Dawnroot: summons a helper" },
		[274493] = { share = 0.0196, aoeShare = 0.0190, refIlvl = 321, note = "simmed +8.0%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[250245] = { share = 0.0135, aoeShare = 0.0132, refIlvl = 334, note = "simmed +7.9%. Tumor of the Swarm: damage procs that heal you" },
		[241340] = { share = 0.0431, aoeShare = 0.0393, refIlvl = 331, note = "simmed +7.8%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[251792] = { share = 0.0173, aoeShare = 0.0172, refIlvl = 321, note = "simmed +7.7%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[251782] = { share = 0.0351, aoeShare = 0.0343, refIlvl = 321, note = "simmed +7.6%. Withered Saptor's Paw: delves: Strength procs" },
		[193762] = { share = 0.0315, aoeShare = 0.0291, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.3%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[193757] = { share = 0.0083, aoeShare = 0.0076, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +7.2%. Ruby Whelp Shell: a helper you can train" },
		[270168] = { share = 0.0303, aoeShare = 0.0290, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.8%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[270602] = { share = 0.0232, aoeShare = 0.0214, refIlvl = 298, note = "simmed +6.7%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[246306] = { share = 0.0052, aoeShare = 0.0026, refIlvl = 331, note = "simmed +6.7%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[248583] = { share = 0.0093, aoeShare = 0.0087, refIlvl = 321, note = "simmed +6.6%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[158367] = { share = -0.0006, aoeShare = 0.0046, refIlvl = 334, rank = "D", note = "D tier (Wowhead), simmed +6.1%. Merektha's Fang: 2 min on-use poison cone" },
		[159618] = { share = -0.0018, aoeShare = -0.0021, refIlvl = 334, note = "simmed +5.9%. Mchimba's Ritual Bandages: a shield, no damage" },
		[270174] = { share = 0.0226, aoeShare = 0.0226, refIlvl = 334, note = "simmed +5.9%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[250243] = { share = -0.0023, aoeShare = -0.0024, refIlvl = 334, note = "simmed +5.9%. Manaheart's Binding Flame: a shield that bursts" },
		[270160] = { share = -0.0023, aoeShare = -0.0024, refIlvl = 334, note = "simmed +5.9%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[251783] = { share = 0.0442, aoeShare = 0.0435, refIlvl = 321, note = "simmed +5.6%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[251791] = { share = -0.0014, aoeShare = -0.0009, refIlvl = 321, note = "simmed +5.3%. Holy Retributor's Order: delves" },
		[264507] = { share = 0.0074, aoeShare = 0.0069, refIlvl = 295, note = "simmed +5.2%. Crucible of Erratic Energies" },
		[274496] = { share = 0.0061, aoeShare = 0.0060, refIlvl = 308, note = "simmed +4.7%. Ophidian Bone Whistle" },
		[251787] = { share = -0.0063, aoeShare = 0.0137, refIlvl = 321, note = "simmed +4.7%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[274499] = { share = -0.0016, aoeShare = -0.0017, refIlvl = 308, note = "simmed +4.7%. Toxiferous Transfusion: only when you take damage" },
		[252957] = { share = 0.0017, aoeShare = 0.0011, refIlvl = 321, note = "simmed +4.4%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[250215] = { share = 0.0331, aoeShare = 0.0300, refIlvl = 334, note = "simmed +4.2%. Freightrunner's Flask: its main stat isn't Strength" },
		[245829] = { share = 0.0154, aoeShare = 0.0152, refIlvl = 220, note = "simmed +4.1%. Darkmoon Deck: Hunt" },
		[280047] = { share = -0.0012, aoeShare = -0.0020, refIlvl = 282, note = "simmed +3.6%. Feathered Bell: a shield" },
		[280123] = { share = -0.0015, aoeShare = -0.0015, refIlvl = 282, note = "simmed +3.6%. Sharp Axe Holster" },
		[245855] = { share = 0.0111, aoeShare = 0.0109, refIlvl = 220, note = "simmed +3.5%. Darkmoon Deck: Blood" },
		[245750] = { share = 0.0077, aoeShare = 0.0075, refIlvl = 220, note = "simmed +3.1%. Darkmoon Deck: Void" },
		[250225] = { share = 0.0245, aoeShare = 0.0225, refIlvl = 334, note = "simmed +3.1%. Void Execution Mandate: its main stat isn't Strength" },
		[250214] = { share = 0.0190, aoeShare = 0.0188, refIlvl = 334, note = "simmed +2.4%. Lightspire Core: its main stat isn't Strength" },
		[245846] = { share = 0.0005, aoeShare = -0.0001, refIlvl = 220, note = "simmed +2.2%. Darkmoon Deck: Rot" },
		[274497] = { share = -0.0061, aoeShare = -0.0068, refIlvl = 308, note = "simmed +2.2%. Spirit-Rending Poison" },
		[273794] = { share = 0.0127, aoeShare = 0.0115, refIlvl = 334, note = "simmed +1.6%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[274498] = { share = -0.0039, aoeShare = -0.0043, refIlvl = 308, note = "simmed +1.6%. Spirit Ward: a shield" },
		[250244] = { share = -0.0006, aoeShare = -0.0004, refIlvl = 334, note = "simmed +-0.1%. Permafrost Essence: only when you take damage" },
		[281215] = { share = 0.0243, aoeShare = 0.0243, refIlvl = 334, rank = "S", note = "S tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		-- not trinkets (worked out, see above)
		[268209] = { share = 0.0037, aoeShare = 0.0051, refIlvl = 334, note = "Aman'muso, Warlord's Vengeance: the guides' best main hand (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268202] = { share = 0.0112, aoeShare = 0.0112, refIlvl = 334, note = "Jaw of the Shackled Goddess: the guides' other best weapon (Haste proc that takes a little of your other stats)" },
		[268265] = { share = 0.0122, aoeShare = 0.0122, refIlvl = 334, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0020, aoeShare = 0.0052, refIlvl = 334, note = "Band of the Swarmcaller: AoE damage proc" },
		[251513] = { share = 0.0174, aoeShare = 0.0174, refIlvl = 331, note = "Loa Worshiper's Band: Loa procs; keep a Garnet socketed for its extra stats" },
	},
	rppm = {
		[281239] = { ppm = 4, hasted = true },   -- Corroded Hulk's Skullcap (AoE damage)
	},
	embellish = {
		{ match = "Double the gems", with = { items = { 251513 }, share = 0.0174, aoeShare = 0.0174 }, note = "Stabilizing Gemstone Bandolier: doubles Loa Worshiper's Band, worth nothing without it" },
		{ match = "Rush of Fangs", share = 0.008, note = "Adorned Fang: stacking Haste procs, more on low-health targets" },
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}

-- Unholy: Critical Strike, then Haste close behind, Mastery and Versatility. Noxxic's own run has the same order,
--     with Haste nearer Mastery; Wowhead has Mastery ahead of Haste.
ns.GearAdvisorProfiles[252] = {
	name = "Unholy",
	primary = "strength",
	weightSource = "It weighs what you wear and carry: stat weights and trinkets from single-target SimC (MythicSim and Noxxic, Unholy, 12.1.7; the AoE side is an estimate),",
	baseDps = 244026,
	weights = { strength = 59.3, crit = 54.73, haste = 51.53, mastery = 37.74, vers = 33.6, wdps = 323 },
	aoeWeights = { strength = 59.3, crit = 54.73, haste = 51.53, mastery = 37.74, vers = 33.6, wdps = 323 }, -- (no cleave sims: the same)
	goals = {},
	armor = 4,                                   -- Plate
	weapons = { INVTYPE_2HWEAPON = true },
	weaponSub = { [1] = true, [5] = true, [6] = true, [8] = true }, -- two-hand axes, maces, swords, polearms
	tier = { [2] = 0.043, [4] = 0.059 },
	aoeTier = { [2] = 0.043, [4] = 0.059 },
	socket = 0.0051,
	syncCooldowns = {},    -- the sims already count on-use trinkets
	syncBonus = 1,
	procUptime = 0.25,
	defaultPpm = 2,
	venomUptime = 0.30,
	procsPerMinute = 2,
	aoeTargets = 3,
	maxEmbellish = 2,
	diamondCritEffPerColor = 0.15,
	critEffShare = 0.0045, -- DPS per 1% crit effectiveness (Eyes of the Eagle, 2%, sims at 0.90%)
	gems = {
		{ id = 240967, name = "Powerful Eversong Diamond", diamond = true, agi = 23, critEffPerColor = 0.15 },
		{ id = 240983, name = "Indecipherable Eversong Diamond", diamond = true, agi = 32 },
		{ id = 240906, name = "Flawless Quick Garnet", color = "Garnet", r = { crit = 16, haste = 7 } },
		{ id = 240890, name = "Flawless Deadly Peridot", color = "Peridot", r = { haste = 16, crit = 7 } },
		{ id = 240908, name = "Flawless Masterful Garnet", color = "Garnet", r = { crit = 16, mastery = 7 } },
		{ id = 240910, name = "Flawless Versatile Garnet", color = "Garnet", r = { crit = 16, vers = 7 } },
		{ id = 240892, name = "Flawless Masterful Peridot", color = "Peridot", r = { haste = 16, mastery = 7 } },
		{ id = 240898, name = "Flawless Deadly Amethyst", color = "Amethyst", r = { mastery = 16, crit = 7 } },
		{ id = 240900, name = "Flawless Quick Amethyst", color = "Amethyst", r = { mastery = 16, haste = 7 } },
		{ id = 240914, name = "Flawless Deadly Lapis", color = "Lapis", r = { vers = 16, crit = 7 } },
		{ id = 240916, name = "Flawless Quick Lapis", color = "Lapis", r = { vers = 16, haste = 7 } },
	},
	runes = { -- the runeforge for each weapon: the first line that fits
		{ main = "Apocalypse" },
	},
	enchants = {
		[5] = { { name = "Mark of the Worldsoul", match = "Worldsoul", agi = 50 } },
		[7] = { { name = "Blood Knight's Armor Kit", match = "Armor Kit", agi = 41 } },
		[11] = {
			{ name = "Eyes of the Eagle", match = "Eagle", critEff = 2 },
			{ name = "Nature's Fury", match = "Nature's Fury", r = { crit = 29 } },
			{ name = "Silvermoon's Alacrity", match = "Alacrity", r = { haste = 29 } },
			{ name = "Zul'jin's Mastery", match = "Zul'jin's Mastery", r = { mastery = 29 } },
			{ name = "Silvermoon's Tenacity", match = "Tenacity", r = { vers = 29 } },
		},
		[16] = { -- (what a worn one is worth; "runes" picks)
			{ name = "Rune of the Apocalypse", match = "Apocalypse", rune = true, flatShare = 0.0850 },
			{ name = "Rune of the Fallen Crusader", match = "Fallen Crusader", rune = true, flatShare = 0.0800 },
			{ name = "Rune of the Stoneskin Gargoyle", match = "Stoneskin Gargoyle", rune = true, flatShare = 0.0450 },
			{ name = "Rune of Razorice", match = "Razorice", rune = true, flatShare = 0.0300 },
			{ name = "Rune of Sanguination", match = "Sanguination", rune = true, flatShare = 0.0200 },
			{ name = "Rite of the Hash'ey", match = "Hash'ey", flatShare = 0.0127 },
			{ name = "Arcane Mastery", match = "Arcane Mastery", flatShare = 0.0087 },
			{ name = "Worldsoul Tenacity", match = "Tenacity", flatShare = 0.0078 },
			{ name = "Acuity of the Ren'dorei", match = "Ren'dorei", flatShare = 0.0074 },
			{ name = "Flames of the Sin'dorei", match = "Sin'dorei", flatShare = 0.0015 },
		},
		[1] = { { name = "Empowered Rune of Avoidance", match = "Avoidance", noDps = true } },
		[3] = { { name = "Amirdrassil's Grace", match = "Amirdrassil", noDps = true } },
		[8] = { { name = "Lynx's Dexterity", match = "Lynx", noDps = true } },
	},
	upgradeStep = 3,
	crestsPerStep = 20,
	known = {
		[270175] = { share = 0.0720, aoeShare = 0.0680, refIlvl = 334, rank = "S", note = "S tier (Wowhead), simmed +13.0%. Voracious Heart of Ula'tek: 1.5 min on-use Strength; use it with your burst cooldowns" },
		[270173] = { share = 0.0309, aoeShare = 0.0266, refIlvl = 334, with = { items = { 268209, 268213 }, share = 0, aoeShare = 0.0201 }, rank = "S", note = "S tier (Wowhead), simmed +9.3%. Zul'jin's Guillotine Technique: damage procs that grow as the target loses health; a set bonus with Maze-roa hits a second enemy" },
		[270165] = { share = 0.0290, aoeShare = 0.0280, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +9.1%. Keeper's Seething Core: stacking Haste" },
		[270164] = { share = 0.0252, aoeShare = 0.0250, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.6%. Gebbo's Bottomless Bag: passive, random stats" },
		[273796] = { share = 0.0252, aoeShare = 0.0221, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.6%. Vile Vial of Volatile Venom: 2 min on-use random secondary" },
		[246304] = { share = 0.0263, aoeShare = 0.0230, refIlvl = 331, note = "simmed +8.6%. Darkmoon Dominion: Hunt: crafted: uses an embellishment" },
		[273795] = { share = 0.0226, aoeShare = 0.0251, refIlvl = 334, note = "simmed +8.3%. Coiled Fangstone: 1 min on-use damage, split between enemies" },
		[246305] = { share = 0.0233, aoeShare = 0.0202, refIlvl = 331, note = "simmed +8.2%. Darkmoon Dominion: Blood: crafted: uses an embellishment" },
		[273797] = { share = 0.0218, aoeShare = 0.0216, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +8.2%. Tattered Amani War Banner: stay within 12 yd of it" },
		[193762] = { share = 0.0347, aoeShare = 0.0321, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +8.1%. Blazebinder's Hoof: 2 min on-use stacking Strength" },
		[265657] = { share = 0.0248, aoeShare = 0.0244, refIlvl = 321, note = "simmed +7.9%. Fiber of Living Agony: delves: Crit procs" },
		[250228] = { share = 0.0190, aoeShare = 0.0184, refIlvl = 334, rank = "A", note = "A tier (Wowhead), simmed +7.8%. Resonant Bellowstone: stacking Crit" },
		[250229] = { share = 0.0304, aoeShare = 0.0304, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +7.8%. Idol of the War Loa: Strength procs" },
		[250238] = { share = 0.0182, aoeShare = 0.0159, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.7%. Seed of the Devouring Wild: 1.5 min on-use damage, then Mastery" },
		[270163] = { share = 0.0179, aoeShare = 0.0214, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.7%. Sszorak's Ferocity: follow-up strikes, more with several enemies" },
		[246307] = { share = 0.0182, aoeShare = 0.0156, refIlvl = 331, note = "simmed +7.6%. Darkmoon Dominion: Void: crafted: uses an embellishment" },
		[270168] = { share = 0.0373, aoeShare = 0.0357, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.4%. Font of Venomous Rage: 2 sec channel, 4 min cooldown" },
		[251782] = { share = 0.0305, aoeShare = 0.0298, refIlvl = 321, rank = "C", note = "C tier (Wowhead), simmed +7.4%. Withered Saptor's Paw: delves: Strength procs" },
		[241340] = { share = 0.0393, aoeShare = 0.0358, refIlvl = 331, rank = "D", note = "D tier (Wowhead), simmed +7.3%. Magister's Alchemist Stone: crafted: uses an embellishment" },
		[274493] = { share = 0.0201, aoeShare = 0.0195, refIlvl = 321, rank = "C", note = "C tier (Wowhead), simmed +7.3%. Effigy of Ula'tek's Faithful: random secondary procs" },
		[250245] = { share = 0.0140, aoeShare = 0.0137, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +7.2%. Tumor of the Swarm: damage procs that heal you" },
		[251792] = { share = 0.0165, aoeShare = 0.0164, refIlvl = 321, rank = "B", note = "B tier (Wowhead), simmed +6.9%. Glorious Crusader's Keepsake: delves: highest secondary procs" },
		[193757] = { share = 0.0104, aoeShare = 0.0095, refIlvl = 334, rank = "B", note = "B tier (Wowhead), simmed +6.7%. Ruby Whelp Shell: a helper you can train" },
		[250259] = { share = 0.0086, aoeShare = 0.0074, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +6.5%. Sapling of the Dawnroot: summons a helper" },
		[270602] = { share = 0.0230, aoeShare = 0.0212, refIlvl = 298, note = "simmed +6.3%. Venomous Gladiator's Badge of Ferocity: 1 min on-use Strength" },
		[248583] = { share = 0.0107, aoeShare = 0.0100, refIlvl = 321, note = "simmed +6.2%. Drum of Renewed Bonds: delves: set it to your best stat" },
		[246306] = { share = 0.0060, aoeShare = 0.0030, refIlvl = 331, note = "simmed +6.0%. Darkmoon Dominion: Rot: crafted: uses an embellishment" },
		[251787] = { share = 0.0083, aoeShare = 0.0283, refIlvl = 321, rank = "D", note = "D tier (Wowhead), simmed +5.9%. Sealed Chaos Urn: delves: fears you unless something dies in time" },
		[158367] = { share = 0.0024, aoeShare = 0.0076, refIlvl = 334, rank = "C", note = "C tier (Wowhead), simmed +5.7%. Merektha's Fang: 2 min on-use poison cone" },
		[250215] = { share = 0.0441, aoeShare = 0.0400, refIlvl = 334, note = "simmed +5.5%. Freightrunner's Flask: its main stat isn't Strength" },
		[270174] = { share = 0.0217, aoeShare = 0.0218, refIlvl = 334, note = "simmed +5.5%. Idol of the Howling Nexus: Strength when you dodge, parry or block" },
		[270160] = { share = -0.0009, aoeShare = -0.0010, refIlvl = 334, note = "simmed +5.3%. First Mate's Shellward: a big shield; the sim counts no survival" },
		[159618] = { share = -0.0015, aoeShare = -0.0018, refIlvl = 334, note = "simmed +5.3%. Mchimba's Ritual Bandages: a shield, no damage" },
		[250243] = { share = -0.0018, aoeShare = -0.0019, refIlvl = 334, note = "simmed +5.2%. Manaheart's Binding Flame: a shield that bursts" },
		[251783] = { share = 0.0414, aoeShare = 0.0407, refIlvl = 321, rank = "B", note = "B tier (Wowhead), simmed +5.2%. Lost Idol of the Hash'ey: delves: random Loa buffs" },
		[264507] = { share = 0.0077, aoeShare = 0.0072, refIlvl = 295, note = "simmed +4.8%. Crucible of Erratic Energies" },
		[274496] = { share = 0.0085, aoeShare = 0.0084, refIlvl = 308, rank = "C", note = "C tier (Wowhead), simmed +4.7%. Ophidian Bone Whistle" },
		[251791] = { share = -0.0016, aoeShare = -0.0010, refIlvl = 321, rank = "D", note = "D tier (Wowhead), simmed +4.6%. Holy Retributor's Order: delves" },
		[274499] = { share = -0.0007, aoeShare = -0.0008, refIlvl = 308, note = "simmed +4.2%. Toxiferous Transfusion: only when you take damage" },
		[252957] = { share = 0.0002, aoeShare = 0.0002, refIlvl = 321, note = "simmed +3.8%. Tangle of Vibrant Vines: delves: damage and a shield" },
		[245829] = { share = 0.0147, aoeShare = 0.0145, refIlvl = 220, rank = "A", note = "A tier (Wowhead), simmed +3.7%. Darkmoon Deck: Hunt" },
		[245855] = { share = 0.0125, aoeShare = 0.0123, refIlvl = 220, rank = "B", note = "B tier (Wowhead), simmed +3.4%. Darkmoon Deck: Blood" },
		[250225] = { share = 0.0264, aoeShare = 0.0242, refIlvl = 334, note = "simmed +3.3%. Void Execution Mandate: its main stat isn't Strength" },
		[280047] = { share = -0.0010, aoeShare = -0.0017, refIlvl = 282, note = "simmed +3.2%. Feathered Bell: a shield" },
		[280123] = { share = -0.0013, aoeShare = -0.0013, refIlvl = 282, rank = "C", note = "C tier (Wowhead), simmed +3.2%. Sharp Axe Holster" },
		[245750] = { share = 0.0089, aoeShare = 0.0086, refIlvl = 220, rank = "C", note = "C tier (Wowhead), simmed +3.0%. Darkmoon Deck: Void" },
		[274497] = { share = -0.0065, aoeShare = -0.0072, refIlvl = 308, rank = "B", note = "B tier (Wowhead), simmed +2.6%. Spirit-Rending Poison" },
		[250214] = { share = 0.0181, aoeShare = 0.0178, refIlvl = 334, note = "simmed +2.3%. Lightspire Core: its main stat isn't Strength" },
		[245846] = { share = 0.0013, aoeShare = 0.0007, refIlvl = 220, rank = "D", note = "D tier (Wowhead), simmed +2.0%. Darkmoon Deck: Rot" },
		[274498] = { share = -0.0041, aoeShare = -0.0045, refIlvl = 308, note = "simmed +1.7%. Spirit Ward: a shield" },
		[273794] = { share = 0.0128, aoeShare = 0.0116, refIlvl = 334, note = "simmed +1.6%. Knot of Writhing Serpents: its main stat isn't Strength" },
		[250244] = { share = 0.0004, aoeShare = 0.0006, refIlvl = 334, note = "simmed +0.1%. Permafrost Essence: only when you take damage" },
		[281215] = { share = 0.0240, aoeShare = 0.0240, refIlvl = 334, rank = "S", note = "S tier (Wowhead), not simmed: an estimate. Twisted Horror's Tendril: stacking Crit" },
		-- not trinkets (worked out, see above)
		[268213] = { share = 0.0040, aoeShare = 0.0055, refIlvl = 334, note = "Maze-roa, Warlord's Fury: the guides' best weapon (poison procs; set bonus with Zul'jin's Guillotine Technique)" },
		[268265] = { share = 0.0123, aoeShare = 0.0123, refIlvl = 334, note = "Aqirbane Reliquary: the guides' best neck (random secondary proc)" },
		[281029] = { share = 0.0022, aoeShare = 0.0056, refIlvl = 334, note = "Band of the Swarmcaller: AoE damage proc" },
		[251513] = { share = 0.0157, aoeShare = 0.0157, refIlvl = 331, note = "Loa Worshiper's Band: Loa procs; keep a Garnet socketed for its extra stats" },
	},
	rppm = {
		[281239] = { ppm = 4, hasted = true },   -- Corroded Hulk's Skullcap (AoE damage)
	},
	embellish = {
		{ match = "Double the gems", with = { items = { 251513 }, share = 0.0157, aoeShare = 0.0157 }, note = "Stabilizing Gemstone Bandolier: doubles Loa Worshiper's Band, worth nothing without it" },
		{ match = "Rush of Fangs", share = 0.008, note = "Adorned Fang: stacking Haste procs, more on low-health targets" },
		{ match = "Prey Hunt", ppm = 3, note = "Hunter's Ritual Stone: just ahead of Darkmoon Sigil: Hunt on a crafted weapon" },
		{ match = "Arcanoweave", ppm = 2, share = 0.009, note = "Arcanoweave Lining: main stat proc for you and an ally (the guides' pick for crafted bracers and boots)" },
		{ match = "creature", note = "Darkmoon Sigil: Hunt (stats by the target's creature type)" },
	},
}
