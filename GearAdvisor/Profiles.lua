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
