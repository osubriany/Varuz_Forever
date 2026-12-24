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
