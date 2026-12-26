-- GearAdvisor: what to craft (the window's Crafted view). Every epic piece the
-- professions make this season, as it comes out at the highest item level, with the
-- stats, embellishment and gear that fit your set best. Ranked two ways: every piece
-- on its own, and an order to craft them in where each counts the ones before it.
-- At most 2 embellished pieces are worn (what you wear counts): scoreSet throws out
-- any set with more, so nothing here can break that.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor crafts")
local GA = ns.GearAdvisor
if not GA then return end
local safe = ns.safe
local Craft = {}
GA.Craft = Craft

-- Midnight Season 2: 331 with Myth Mistcrests at top quality. Weapons, necks and
-- trinkets go 6 further with 10 Ascendant Venomstones; armor and rings don't.
local TOP, TOP_VENOM = 331, 337
Craft.TOP, Craft.TOP_VENOM = TOP, TOP_VENOM
local VENOM = { NECK = true, TRINKET = true, WEAPON = true, ["2HWEAPON"] = true, WEAPONMAINHAND = true,
	RANGED = true, RANGEDRIGHT = true }

-- s/a/i: main stat; pick: how many secondary stats you choose, `each` how much of
-- each; r: fixed ones; armor/weapon: the kind; smith: a Blacksmithing weapon; prof:
-- the profession it takes to wear it; set: pieces with a 2-piece bonus. At ilvl 331.
local ITEMS = {
	[237828] = { n = "Spellbreaker's March", loc = "FEET", armor = 4, s = 138, i = 138, pick = 2, each = 74 },
	[237829] = { n = "Spellbreaker's Shelter", loc = "CHEST", armor = 4, s = 183, i = 183, pick = 2, each = 99 },
	[237830] = { n = "Spellbreaker's Girdle", loc = "WAIST", armor = 4, s = 138, i = 138, pick = 2, each = 74 },
	[237831] = { n = "Spellbreaker's Rebuke", loc = "SHIELD", s = 92, i = 281, pick = 2, each = 50 },
	[237832] = { n = "Spellbreaker's Cover", loc = "HEAD", armor = 4, s = 183, i = 183, pick = 2, each = 99 },
	[237833] = { n = "Spellbreaker's Legguards", loc = "LEGS", armor = 4, s = 183, i = 183, pick = 2, each = 99 },
	[237834] = { n = "Spellbreaker's Bracers", loc = "WRIST", armor = 4, s = 103, i = 103, pick = 2, each = 56 },
	[237835] = { n = "Spellbreaker's Mantle", loc = "SHOULDER", armor = 4, s = 138, i = 138, pick = 2, each = 74 },
	[237836] = { n = "Spellbreaker's Resolve", loc = "HAND", armor = 4, s = 138, i = 138, pick = 2, each = 74 },
	[237837] = { n = "Farstrider's Mercy", loc = "WEAPON", weapon = 15, a = 92, pick = 2, each = 50, dps = 103.9, smith = true },
	[237838] = { n = "Magister's Ritual Knife", loc = "WEAPON", weapon = 15, i = 534, pick = 2, each = 50, dps = 51.9, smith = true },
	[237839] = { n = "Spellbreaker's Blade", loc = "WEAPON", weapon = 7, s = 92, a = 92, pick = 2, each = 50, dps = 104.2, smith = true },
	[237840] = { n = "Spellbreaker's Warglaive", loc = "WEAPON", weapon = 9, a = 92, i = 442, pick = 2, each = 50, dps = 104, smith = true },
	[237841] = { n = "Spellbreaker's Ultimatum", loc = "WEAPON", weapon = 4, s = 92, a = 92, pick = 2, each = 50, dps = 104.2, smith = true },
	[237842] = { n = "Bloomforged Greataxe", loc = "2HWEAPON", weapon = 1, s = 183, a = 183, pick = 2, each = 99, dps = 137.9, smith = true },
	[237843] = { n = "Magister's Mana Sword", loc = "WEAPON", weapon = 7, i = 534, pick = 2, each = 50, dps = 51.9, smith = true },
	[237844] = { n = "Magister's Cleaver", loc = "WEAPON", weapon = 0, i = 534, pick = 2, each = 50, dps = 52.1, smith = true },
	[237845] = { n = "Bloomforged Claw", loc = "WEAPON", weapon = 13, s = 92, a = 92, pick = 2, each = 50, dps = 104, smith = true },
	[237846] = { n = "Blood Knight's Warblade", loc = "2HWEAPON", weapon = 8, s = 183, pick = 2, each = 99, dps = 137.9, smith = true },
	[237847] = { n = "Blood Knight's Impetus", loc = "2HWEAPON", weapon = 6, s = 183, a = 183, pick = 2, each = 99, dps = 137.9, smith = true },
	[237848] = { n = "Blood Knight's Mercy", loc = "2HWEAPON", weapon = 5, s = 183, a = 183, pick = 2, each = 99, dps = 137.9, smith = true },
	[237849] = { n = "Magister's Valediction", loc = "2HWEAPON", weapon = 5, i = 815, pick = 2, each = 99, dps = 68.9, smith = true },
	[237850] = { n = "Farstrider's Chopper", loc = "WEAPON", weapon = 0, s = 92, a = 92, pick = 2, each = 50, dps = 104.2, smith = true },
	[239648] = { n = "Martyr's Bindings", loc = "WRIST", armor = 1, i = 103, pick = 2, each = 56 },
	[239649] = { n = "Martyr's Waistwrap", loc = "WAIST", armor = 1, i = 138, pick = 2, each = 74 },
	[239650] = { n = "Martyr's Mantle", loc = "SHOULDER", armor = 1, i = 138, pick = 2, each = 74 },
	[239651] = { n = "Martyr's Leggings", loc = "LEGS", armor = 1, i = 183, pick = 2, each = 99 },
	[239652] = { n = "Martyr's Crown", loc = "HEAD", armor = 1, i = 183, pick = 2, each = 99 },
	[239653] = { n = "Martyr's Gloves", loc = "HAND", armor = 1, i = 138, pick = 2, each = 74 },
	[239654] = { n = "Martyr's Slippers", loc = "FEET", armor = 1, i = 138, pick = 2, each = 74 },
	[239655] = { n = "Martyr's Vestments", loc = "CHEST", armor = 1, i = 183, pick = 2, each = 99 },
	[239656] = { n = "Adherent's Silken Shroud", loc = "CLOAK", s = 103, a = 103, i = 103, pick = 2, each = 56 },
	[239657] = { n = "Sunfire Bracers", loc = "WRIST", armor = 1, i = 103, r = { crit = 56, vers = 56 }, emb = true, set = 3 },
	[239658] = { n = "Sunfire Cloak", loc = "CLOAK", i = 103, r = { mastery = 56, vers = 56 }, emb = true, set = 3 },
	[239659] = { n = "Sunfire Treads", loc = "FEET", armor = 1, i = 138, r = { crit = 74, mastery = 74 }, emb = true, set = 3 },
	[239660] = { n = "Arcanoweave Bracers", loc = "WRIST", armor = 1, i = 103, r = { haste = 56, vers = 56 }, emb = true, set = 4 },
	[239661] = { n = "Arcanoweave Cloak", loc = "CLOAK", i = 103, r = { mastery = 56, vers = 56 }, emb = true, set = 4 },
	[239662] = { n = "Arcanoweave Treads", loc = "FEET", armor = 1, i = 138, r = { haste = 74, mastery = 74 }, emb = true, set = 4 },
	[239663] = { n = "Sunfire Sash", loc = "WAIST", armor = 1, i = 138, r = { crit = 74, haste = 74 }, emb = true },
	[239664] = { n = "Arcanoweave Cord", loc = "WAIST", armor = 1, i = 138, r = { crit = 74, haste = 74 }, emb = true },
	[240949] = { n = "Masterwork Sin'dorei Band", loc = "FINGER", pick = 2, each = 199, sockets = 1, unique = true },
	[240950] = { n = "Masterwork Sin'dorei Amulet", loc = "NECK", pick = 2, each = 199, sockets = 1 },
	[241139] = { n = "Thalassian Phoenix Torque", loc = "NECK", r = { haste = 216, mastery = 182 }, sockets = 1, emb = true },
	[241140] = { n = "Signet of Azerothian Blessings", loc = "FINGER", r = { mastery = 273, vers = 125 }, sockets = 1, unique = true, emb = true },
	[241340] = { n = "Magister's Alchemist Stone", loc = "TRINKET", r = { vers = 142 }, emb = true },
	[244179] = { n = "Magister's Grand Focus", loc = "RANGEDRIGHT", weapon = 19, i = 534, pick = 2, each = 50, dps = 52 },
	[244463] = { n = "Murder Row Fleet Feet", loc = "FEET", armor = 4, s = 138, i = 138, pick = 2, each = 74, emb = true },
	[244472] = { n = "Knight-Commander's Palisade", loc = "SHIELD", s = 92, i = 281, pick = 2, each = 50, emb = true },
	[244569] = { n = "Silvermoon Agent's Sneakers", loc = "FEET", armor = 2, a = 138, i = 138, pick = 2, each = 74 },
	[244570] = { n = "Silvermoon Agent's Coat", loc = "CHEST", armor = 2, a = 183, i = 183, pick = 2, each = 99 },
	[244571] = { n = "Silvermoon Agent's Cover", loc = "HEAD", armor = 2, a = 183, i = 183, pick = 2, each = 99 },
	[244572] = { n = "Silvermoon Agent's Mantle", loc = "SHOULDER", armor = 2, a = 138, i = 138, pick = 2, each = 74 },
	[244573] = { n = "Silvermoon Agent's Utility Belt", loc = "WAIST", armor = 2, a = 138, i = 138, pick = 2, each = 74 },
	[244574] = { n = "Silvermoon Agent's Leggings", loc = "LEGS", armor = 2, a = 183, i = 183, pick = 2, each = 99 },
	[244575] = { n = "Silvermoon Agent's Handwraps", loc = "HAND", armor = 2, a = 138, i = 138, pick = 2, each = 74 },
	[244576] = { n = "Silvermoon Agent's Deflectors", loc = "WRIST", armor = 2, a = 103, i = 103, pick = 2, each = 56 },
	[244577] = { n = "Farstrider's Razor Talons", loc = "FEET", armor = 3, a = 138, i = 138, pick = 2, each = 74 },
	[244578] = { n = "Farstrider's Scouting Vest", loc = "CHEST", armor = 3, a = 183, i = 183, pick = 2, each = 99 },
	[244579] = { n = "Farstrider's Unwavering Visage", loc = "HEAD", armor = 3, a = 183, i = 183, pick = 2, each = 99 },
	[244580] = { n = "Farstrider's Brilliant Plumes", loc = "SHOULDER", armor = 3, a = 138, i = 138, pick = 2, each = 74 },
	[244581] = { n = "Farstrider's Trophy Belt", loc = "WAIST", armor = 3, a = 138, i = 138, pick = 2, each = 74 },
	[244582] = { n = "Farstrider's Reinforced Faulds", loc = "LEGS", armor = 3, a = 183, i = 183, pick = 2, each = 99 },
	[244583] = { n = "Farstrider's Sharpened Claws", loc = "HAND", armor = 3, a = 138, i = 138, pick = 2, each = 74 },
	[244584] = { n = "Farstrider's Plated Bracers", loc = "WRIST", armor = 3, a = 103, i = 103, pick = 2, each = 56 },
	[244601] = { n = "World Tree Rootwraps", loc = "FEET", armor = 2, a = 138, i = 138, r = { haste = 85, mastery = 64 }, emb = true },
	[244602] = { n = "Ranger-General's Grips", loc = "HAND", armor = 3, a = 138, i = 138, r = { crit = 85, mastery = 64 }, emb = true },
	[244605] = { n = "Axe-Flingin' Bands", loc = "WRIST", armor = 3, a = 103, i = 103, r = { mastery = 64, vers = 48 }, emb = true },
	[244606] = { n = "Hexwoven Strand", loc = "WAIST", armor = 2, a = 138, i = 138, r = { crit = 85, vers = 64 }, emb = true },
	[244609] = { n = "World Tender's Trunkplate", loc = "CHEST", armor = 3, a = 183, i = 183, r = { crit = 85, haste = 113 }, emb = true, set = 1 },
	[244610] = { n = "World Tender's Rootslippers", loc = "FEET", armor = 3, a = 138, i = 138, r = { crit = 85, vers = 64 }, emb = true, set = 1 },
	[244611] = { n = "World Tender's Barkclasp", loc = "WAIST", armor = 3, a = 138, i = 138, r = { haste = 64, mastery = 85 }, emb = true, set = 1 },
	[244612] = { n = "Row Walker's Deflectors", loc = "WRIST", armor = 2, a = 103, i = 103, r = { mastery = 48, vers = 64 }, emb = true, set = 2 },
	[244613] = { n = "Row Walker's Insurance", loc = "CHEST", armor = 2, a = 183, i = 183, r = { crit = 113, mastery = 85 }, emb = true, set = 2 },
	[244614] = { n = "Row Walker's Swiftgrips", loc = "HAND", armor = 2, a = 138, i = 138, r = { haste = 85, vers = 64 }, emb = true, set = 2 },
	[244679] = { n = "Murder Row Fishhook", loc = "WEAPON", weapon = 15, a = 92, pick = 2, each = 50, dps = 103.9, emb = true },
	[244743] = { n = "Aetherlume Eye Wrap", loc = "HEAD", armor = 1, i = 183, pick = 1, each = 198, prof = 202 },
	[244744] = { n = "Aetherlume Optics", loc = "HEAD", armor = 2, a = 183, i = 183, pick = 1, each = 198, prof = 202 },
	[244745] = { n = "Aetherlume Vision Shroud", loc = "HEAD", armor = 3, a = 183, i = 183, pick = 1, each = 198, prof = 202 },
	[244746] = { n = "Aetherlume Sun Guard", loc = "HEAD", armor = 4, s = 183, i = 183, pick = 1, each = 198, prof = 202 },
	[244747] = { n = "Aetherlume Silken Cuffs", loc = "WRIST", armor = 1, i = 103, pick = 1, each = 112 },
	[244748] = { n = "Aetherlume Bands", loc = "WRIST", armor = 2, a = 103, i = 103, pick = 1, each = 112 },
	[244749] = { n = "Aetherlume Bracelets", loc = "WRIST", armor = 3, a = 103, i = 103, pick = 1, each = 112 },
	[244750] = { n = "Aetherlume Guards", loc = "WRIST", armor = 4, s = 103, i = 103, pick = 1, each = 112 },
	[244771] = { n = "Aetherlume Softsteppers", loc = "FEET", armor = 1, i = 138, pick = 1, each = 149 },
	[244772] = { n = "Aetherlume Runners", loc = "FEET", armor = 2, a = 138, i = 138, pick = 1, each = 149 },
	[244773] = { n = "Aetherlume Clonkers", loc = "FEET", armor = 3, a = 138, i = 138, pick = 1, each = 149 },
	[244774] = { n = "Aetherlume Stompers", loc = "FEET", armor = 4, s = 138, i = 138, pick = 1, each = 149 },
	[245769] = { n = "Aln'hara Lantern", loc = "HOLDABLE", i = 281, pick = 2, each = 50 },
	[245770] = { n = "Aln'hara Cane", loc = "2HWEAPON", weapon = 10, i = 815, pick = 2, each = 99, dps = 69 },
	[245771] = { n = "Aln'hara Pikestaff", loc = "2HWEAPON", weapon = 10, a = 183, pick = 2, each = 99, dps = 137.9 },
	[246304] = { n = "Darkmoon Dominion: Hunt", loc = "TRINKET", s = 174, a = 174, i = 174, unique = true, emb = true },
	[246305] = { n = "Darkmoon Dominion: Blood", loc = "TRINKET", s = 174, a = 174, i = 174, unique = true, emb = true },
	[246306] = { n = "Darkmoon Dominion: Rot", loc = "TRINKET", s = 174, a = 174, i = 174, unique = true, emb = true },
	[246307] = { n = "Darkmoon Dominion: Void", loc = "TRINKET", s = 174, a = 174, i = 174, unique = true, emb = true },
	[251073] = { n = "Voidstone Shielding Array", loc = "NECK", r = { haste = 159, vers = 239 }, sockets = 1, emb = true },
	[251513] = { n = "Loa Worshiper's Band", loc = "FINGER", r = { crit = 228, mastery = 171 }, sockets = 1, unique = true, emb = true },
	[265337] = { n = "Aln'hara Sprigshot", loc = "RANGED", weapon = 2, a = 183, pick = 2, each = 99, dps = 137.8 },
	[268477] = { n = "P.O.W. x3", loc = "RANGEDRIGHT", weapon = 3, a = 183, pick = 1, each = 198, dps = 137.8 },
}

-- What each embellishment does, from its tooltip at 331 and SimulationCraft's spell
-- data for how often it goes off (ppm a minute, hasted: more with Haste). Damage is
-- per proc. A profile's own simmed value (p.embellish / p.known) comes first.
--   up: "refresh" (a new proc renews it), "overlap" (each runs its own time),
--   "random" (one of the four stats each time), or a number: stacks up to it
local FX = {
	[241139] = { dmg = 18520, ppm = 2, hasted = true },                                        -- Phoenix Torque
	[241140] = { stat = "all", n = 23, ppm = 2, dur = 15 },                                    -- Signet
	[239663] = { dmg = 13017, ppm = 3.5, hasted = true },                                      -- Sunfire Sash
	[239664] = { stat = "mastery", n = 136, ppm = 2.5, dur = 12 },                             -- Arcanoweave Cord
	[244601] = { stat = "highest", n = 75, ppm = 2, dur = 15 },                                -- World Tree Rootwraps
	[244602] = { dmg = 15456, ppm = 3, hasted = true },                                        -- Ranger-General's Grips
	[244605] = { stat = "haste", n = 11, ppm = 6, dur = 15, up = 5 },                          -- Axe-Flingin' Bands
	[244606] = { dmg = 3820, ppm = 2, hasted = true, aoe = true },                             -- Hexwoven Strand
	[244679] = { dmg = 2972, ppm = 3, hasted = true },                                         -- Murder Row Fishhook
}
-- 2-piece bonuses. The Haste and Crit of the cloth ones hold while you're above 80% health.
local SETS = {
	{ name = "World Tender", fx = { stat = "avg", n = 159, ppm = 3, dur = 15, up = "random" } },
	{ name = "Row Walker", fx = { dmg = 20000, ppm = 1.8 } }, -- (one of several effects each 30 sec: an average)
	{ name = "Sunfire", fx = { stat = "haste", n = 103, uptime = 0.8 } },
	{ name = "Arcanoweave", fx = { stat = "crit", n = 103, uptime = 0.8 } },
}
-- Embellishments you add while crafting. on: armor (cloaks too), jewel, weapon,
-- held (off-hand items), smith (Blacksmithing weapons). match: the profile's entry.
-- (Left out: those another always beats on the same pieces, such as Sunfire Silk Lining
-- by Arcanoweave and the other Sigils by Hunt, and those that only help an ally.)
local EMBS = {
	{ name = "Arcanoweave Lining", id = 240167, match = "Arcanoweave", on = { armor = true },
		fx = { stat = "agility", n = 67, ppm = 2, dur = 20 }, tip = "main stat, for you and an ally" },
	{ name = "Adorned Fang", match = "Rush of Fangs", on = { armor = true, jewel = true, weapon = true, held = true, smith = true },
		fx = { stat = "haste", n = 18, ppm = 4, dur = 15, up = 3 }, tip = "stacking Haste, more often on low-health targets" },
	{ name = "Prismatic Focusing Iris", on = { armor = true, jewel = true, weapon = true, held = true, smith = true },
		fx = { dmg = 16368, ppm = 3, hasted = true }, tip = "a beam of Arcane damage" },
	{ name = "Stabilizing Gemstone Bandolier", match = "Double the gems", loa = true,
		on = { armor = true, jewel = true, weapon = true, held = true, smith = true }, tip = "doubles Loa Worshiper's Band; nothing without it" },
	{ name = "Devouring Banding", on = { armor = true, weapon = true, held = true, smith = true },
		fx = { dmg = 5240, ppm = 2 }, fx2 = { stat = "highest", n = 91, ppm = 2, dur = 10 }, tip = "Cosmic damage and your highest secondary stat" },
	{ name = "Primal Spore Binding", on = { armor = true, weapon = true, held = true, smith = true },
		fx = { dmg = 15820, ppm = 2, hasted = true, aoe = true }, tip = "Nature damage around your target" },
	{ name = "Polished Ammolite", on = { jewel = true },
		fx = { stat = "crit", n = 27, ppm = 3, dur = 15, up = 5 }, tip = "stacking Critical Strike" },
	{ name = "Coiled Snake-Eye", on = { gun = true },
		fx = { stat = "avg", n = 82, ppm = 6, dur = 15, up = "random" }, tip = "a random secondary stat, your highest on a critical strike" },
	{ name = "Hunter's Ritual Stone", id = 273060, match = "Prey Hunt", on = { smith = true },
		fx = { stat = "avg", n = 101, ppm = 3, dur = 15, up = "random" }, tip = "a random secondary stat" },
	{ name = "Darkmoon Sigil: Hunt", id = 245876, match = "creature", on = { weapon = true, held = true, smith = true },
		fx = { stat = "avg", n = 90, ppm = 4, dur = 15 }, tip = "a secondary stat, by the kind of creature you fight" },
}
local LOA = 251513
local LOA_SHARE = 0.013 -- (what the profiles that have it simmed give it: 1.3-1.7%)
local MISSIVE = { ["haste+vers"] = "Aurora", ["haste+mastery"] = "Feverflare", ["crit+haste"] = "Fireflash",
	["mastery+vers"] = "Harmonious", ["crit+mastery"] = "Peerless", ["crit+vers"] = "Quickblade" }
local COGWHEEL = { crit = "Flux", haste = "Greased", mastery = "Perfected", vers = "Consistent" }
local STAT = { crit = "Crit", haste = "Haste", mastery = "Mastery", vers = "Versatility" }
local PAIRS = { { "crit", "haste" }, { "crit", "mastery" }, { "crit", "vers" }, { "haste", "mastery" }, { "haste", "vers" }, { "mastery", "vers" } }
local SINGLES = { { "crit" }, { "haste" }, { "mastery" }, { "vers" } }
-- a damage proc can crit and gains from Versatility; the tooltip's number doesn't
local DAMAGE_EXTRA = 1.25

---------------------------------------------------------------------------
-- Building a crafted piece the way ReadItem describes one
---------------------------------------------------------------------------
local function uptime(fx, haste)
	if fx.uptime then return fx.uptime end
	local n = fx.ppm * (fx.hasted and 1 + haste or 1) * fx.dur / 60
	if fx.up == "overlap" then return n end
	if fx.up == "random" then return 4 * (1 - math.exp(-n / 4)) end
	local q = 1 - math.exp(-n)
	if type(fx.up) == "number" then -- average stacks, each proc renewing them all
		local sum = 0
		for k = 0, fx.up - 1 do sum = sum + q ^ k end
		return q * sum
	end
	return q
end

local function addEffect(it, fx, p, haste, emb)
	if fx.dmg then
		local v = fx.dmg * fx.ppm * (fx.hasted and 1 + haste or 1) / 60 * DAMAGE_EXTRA * (p.healer and (p.damageWorth or 0) or 1)
		-- (area damage is split, a little more in all for each target)
		it.flat, it.flatAoe = it.flat + v, it.flatAoe + v * (fx.aoe and 1.5 or 1)
	else
		for _, s in ipairs(fx.stat == "all" and { "crit", "haste", "mastery", "vers" } or { fx.stat }) do
			it.procs[#it.procs + 1] = { kind = "stat", stat = s, amount = fx.n, uptime = uptime(fx, haste), emb = emb }
		end
	end
end

local function embOf(p, e)
	for _, em in ipairs(e.match and p.embellish or {}) do
		if em.match == e.match then return em end
	end
end
local function loaShare(p)
	local k = p.known[LOA]
	return k and k.share or LOA_SHARE * (p.healer and 0.5 or 1)
end

local function addEmb(it, e, p, haste)
	it.emb = true
	local em = embOf(p, e)
	if e.loa then
		it.with = GA.PairWith(em and em.with or { items = { LOA }, share = loaShare(p) }, p, 1)
	elseif em and em.share then
		it.flat, it.flatAoe = it.flat + em.share * p.baseDps, it.flatAoe + em.share * p.baseDps
	else
		addEffect(it, e.fx, p, haste, true)
		if e.fx2 then addEffect(it, e.fx2, p, haste, true) end
	end
end

-- can your spec wear it (nil), or why not
local function wearable(d, p, prof)
	local prim = GA.PrimaryName():lower():sub(1, 1)
	if (d.s or d.a or d.i) and not d[prim] then return false end
	if d.armor and d.armor ~= p.armor then return false end
	local loc = "INVTYPE_" .. d.loc
	if (d.weapon or d.loc == "SHIELD" or d.loc == "HOLDABLE") and not p.weapons[loc] then return false end
	if d.weapon and p.weaponSub and not p.weaponSub[d.weapon] then return false end
	if d.prof and not prof[d.prof] then return false end
	return true
end
local function professions()
	local t = {}
	if not (GetProfessions and GetProfessionInfo) then return t end
	local a, b = GetProfessions()
	for _, i in pairs({ a, b }) do
		local _, _, _, _, _, _, line = safe(GetProfessionInfo, i)
		if type(line) == "number" and not (ns.isSecret and ns.isSecret(line)) then t[line] = true end
	end
	return t
end

local function build(id, d, stats, e, p, haste)
	local loc = "INVTYPE_" .. d.loc
	local slots, grip = GA.SlotsFor(p, loc)
	local prim = GA.PrimaryName():lower():sub(1, 1)
	local it = { id = id, name = d.n, ilvl = TOP, slots = slots, equipLoc = loc, usable = true, craft = d, grip = grip,
		wand = d.weapon == 19 or nil, unique = d.unique, emb = d.emb, agi = d[prim] or 0, wdps = d.dps or 0, sockets = d.sockets or 0,
		r = { crit = 0, haste = 0, mastery = 0, vers = 0 }, procs = {}, flat = 0, flatAoe = 0, setProcs = {}, notes = {}, gems = {} }
	for s, v in pairs(d.r or {}) do it.r[s] = v end
	for _, s in ipairs(stats or {}) do it.r[s] = it.r[s] + d.each end
	if p.twoHandShare and d.loc == "2HWEAPON" then
		it.flat, it.flatAoe = p.twoHandShare * p.baseDps, p.twoHandShare * p.baseDps
	end
	local k = p.known[id]
	if k then
		local fx = d.loc == "TRINKET" and (id == 241340 and "main" or id == 246306 and "damage" or "second") or "mixed"
		it.fxRate = GA.RATE[fx]
		local scale = k.ref and id == 246304 and 317 / k.ref or it.fxRate ^ (TOP - (k.refIlvl or TOP))
		it.flat = k.share * p.baseDps * scale
		it.flatAoe = k.aoeShare and k.aoeShare * p.baseDps * scale or it.flat * (k.aoe or 1)
		it.known = k.note
	elseif id == LOA then
		it.flat = loaShare(p) * p.baseDps
		it.flatAoe = it.flat
	elseif FX[id] then addEffect(it, FX[id], p, haste)
	elseif d.emb and not d.set then it.known = "Its own effect protects you: only its stats are counted." end
	if d.set then
		it.setID = "craft" .. d.set
		local s = { flat = 0, flatAoe = 0, procs = {} }
		addEffect(s, SETS[d.set].fx, p, haste)
		it.setProcs[1] = { need = 2, e = s.procs[1] or { kind = "dps", dps = s.flat } }
	end
	if e then addEmb(it, e, p, haste) end
	if VENOM[d.loc] then
		it = GA.GrownCopy(it, TOP_VENOM - TOP)
		it.ilvl = TOP_VENOM
	end
	it.pickStats, it.addEmb = stats, e
	return it
end

-- A crafted piece you have, recrafted without the embellishment that was added to it.
-- nil when it isn't one, or when the embellishment is the item's own.
local function stripped(it)
	local d = ITEMS[it.id or 0]
	if not (it.emb and d) or d.emb then return nil end
	local s = {}
	for k, v in pairs(it) do s[k] = v end
	s.emb, s.with, s.procs = nil, nil, {}
	if it.craft then return nil end -- (one this plan just made keeps what it was given)
	s.flat, s.flatAoe = it.flat - (it.embFlat or 0), it.flatAoe - (it.embFlat or 0)
	for _, e in ipairs(it.procs) do if not e.emb then s.procs[#s.procs + 1] = e end end
	s.stripOf = it
	return s
end
Craft.Stripped = stripped

---------------------------------------------------------------------------
-- The ranking. Runs a few ms a frame, never in combat.
---------------------------------------------------------------------------
local jobs = {} -- mode .. against -> { r, state, armor, other, plan }
local worker = CreateFrame("Frame")
worker:Hide()
local running, co, sliceAt
local function breathe()
	if co and coroutine.running() == co and debugprofilestop() - sliceAt > 5 then coroutine.yield() end
end

-- which embellishments fit a piece
local function kindOf(d)
	if d.smith then return "smith" end
	if d.weapon == 3 then return "gun" end
	if d.weapon then return "weapon" end
	if d.loc == "HOLDABLE" then return "held" end
	if d.loc == "NECK" or d.loc == "FINGER" then return "jewel" end
	return "armor"
end
-- (Engineering's goggles, bracers, boots and guns take their own gadgets, not these)
local function embsFor(d)
	if d.emb or (d.pick ~= 2 and d.weapon ~= 3) then return {} end
	local out, kind = {}, kindOf(d)
	for _, e in ipairs(EMBS) do if e.on[kind] then out[#out + 1] = e end end
	return out
end

local function newContext(mode, p)
	local ctx = { mode = mode, p = p, made = {}, haste = GA.HasteFrac(), defs = {}, planned = {}, plain = {} }
	function ctx.make(id, stats, e)
		local key = id .. ":" .. (stats and table.concat(stats, "+") or "") .. ":" .. (e and e.name or "")
		local it = ctx.made[key]
		if not it then
			it = build(id, ITEMS[id], stats, e, p, ctx.haste)
			ctx.made[key] = it
		end
		return it
	end
	function ctx.score(set) breathe() return (GA.ScoreIn(mode, set)) end
	local prof = professions()
	for id, d in pairs(ITEMS) do if wearable(d, p, prof) then ctx.defs[#ctx.defs + 1] = id end end
	table.sort(ctx.defs)
	return ctx
end

-- The best version of one craft in `set`: which slot, stats and embellishment.
-- keep: slots this may not touch. Returns { score, it, slot, strip = {slot, it}, alts }.
local function bestOf(ctx, set, id, keep, base)
	local d = ITEMS[id]
	local best
	local choices = d.pick == 2 and PAIRS or d.pick == 1 and SINGLES or { false }
	for _, slot in ipairs((GA.SlotsFor(ctx.p, "INVTYPE_" .. d.loc))) do
		-- (an off hand beside a two-hander isn't worn)
		if not keep[slot] and not (slot == 17 and set[16] and GA.TwoHand(set[16])) then
			local old = set[slot]
			local here
			local function try(it, strip)
				local sc = ctx.score(set)
				if sc > -math.huge and (not here or sc > here.score) then here = { score = sc, it = it, slot = slot, old = old, strip = strip } end
				return sc
			end
			-- the piece as it is, or with an older embellishment recrafted away to make room
			local function place(it)
				set[slot] = it
				local top = try(it)
				if it.emb and top == -math.huge then
					for s, o in pairs(set) do
						local st = s ~= slot and (ctx.planned[s] and o.addEmb and ctx.make(o.id, o.pickStats)
							or not keep[s] and stripped(o))
						if st then
							set[s] = st
							top = math.max(top, try(it, { slot = s, it = o }))
							set[s] = o
						end
					end
				end
				return top
			end
			local topStats, topPlain = nil, -math.huge
			for _, stats in ipairs(choices) do
				local it = ctx.make(id, stats or nil)
				local sc = place(it)
				if sc > topPlain or topStats == nil then topStats, topPlain = stats, sc end
			end
			local alts, blocked = {}, ctx.plain[id .. ":" .. slot] or false
			for _, e in ipairs(ctx.plain[id .. ":" .. slot] and {} or embsFor(d)) do
				local sc = place(ctx.make(id, topStats or nil, e))
				if sc > -math.huge then alts[#alts + 1] = { e = e, gain = sc - math.max(topPlain, 0) } else blocked = true end
			end
			set[slot] = old
			if here and (not best or here.score > best.score) then
				table.sort(alts, function(a, b) return a.gain > b.gain end)
				here.alts, here.blocked = alts, blocked
				best = here
			end
		end
	end
	if best then best.gain, best.id = best.score - base, id end
	return best
end

local function apply(set, c)
	set[c.slot] = c.it
	if c.strip then set[c.strip.slot] = stripped(c.strip.it) or c.strip.it end
	if c.slot == 16 and GA.TwoHand(c.it) then set[17] = nil end
end
local function copy(set) local s = {} for k, v in pairs(set) do s[k] = v end return s end

-- Two crafts that only pay off together: two pieces of a crafted set, or a one-hander
-- and an off hand in place of a two-hander.
local function bestPairs(ctx, set, keep, base)
	local out = {}
	local function push(name, list, s)
		local sc = ctx.score(s)
		if sc > base then out[#out + 1] = { name = name, list = list, gain = sc - base, score = sc } end
	end
	for n, info in ipairs(SETS) do
		local ids = {}
		for _, id in ipairs(ctx.defs) do if ITEMS[id].set == n then ids[#ids + 1] = id end end
		for i = 1, #ids do
			for j = i + 1, #ids do
				local a, b = ctx.make(ids[i]), ctx.make(ids[j])
				local sa, sb = a.slots[1], b.slots[1]
				if not (keep[sa] or keep[sb]) then
					local s = copy(set)
					s[sa], s[sb] = a, b
					local one = { it = a, id = ids[i], slot = sa, old = set[sa] }
					local two = { it = b, id = ids[j], slot = sb, old = set[sb] }
					-- both of your two embellished pieces go to these
					for _, c in ipairs({ one, two }) do
						local emb, who = 0, nil
						for slot, o in pairs(s) do
							if o.emb then emb = emb + 1 if slot ~= sa and slot ~= sb and not keep[slot] and stripped(o) then who = slot end end
						end
						if emb > ctx.p.maxEmbellish and who then
							c.strip = { slot = who, it = s[who] }
							s[who] = stripped(s[who])
						end
					end
					push(info.name, { one, two }, s)
				end
			end
		end
	end
	if set[16] and GA.TwoHand(set[16]) and not (keep[16] or keep[17]) then
		local offs, mains = {}, {}
		for _, id in ipairs(ctx.defs) do
			local d = ITEMS[id]
			local slots = GA.SlotsFor(ctx.p, "INVTYPE_" .. d.loc)
			if slots[1] == 16 and d.loc ~= "2HWEAPON" and d.loc ~= "RANGED" and not (d.loc == "RANGEDRIGHT" and d.weapon ~= 19) then mains[#mains + 1] = id end
			if slots[1] == 17 or slots[2] == 17 then offs[#offs + 1] = id end
		end
		if #mains > 0 and #offs > 0 then
			local s = copy(set)
			s[16] = nil
			local function pick(ids, slot)
				local best
				local lock = { [slot == 16 and 17 or 16] = true }
				for k in pairs(keep) do lock[k] = true end
				for _, id in ipairs(ids) do
					local c = bestOf(ctx, s, id, lock, base)
					if c and (not best or c.score > best.score) then best = c end
				end
				if best then apply(s, best) end
				return best
			end
			local one = pick(mains, 16)
			local two = one and pick(offs, 17)
			if two then
				one.old, two.old = set[16], nil
				push("Main hand and off hand", { one, two }, s)
			end
		end
	end
	table.sort(out, function(a, b) return a.gain > b.gain end)
	return out[1]
end

local MAX_PLAN = 10
-- One plan: the crafts and what they add in all. With `trade`, a later craft may ask
-- for an earlier one's embellishment: the plan stops there and names the earlier craft
-- ("id:slot") instead, to be planned again with that one plain. So a finished plan never
-- holds more embellishments than you can wear.
function Craft.Plan(ctx, set, base, locked, least, trade)
	local s, now, keep, have, plan = copy(set), base, {}, {}, {}
	ctx.planned = {}
	for k in pairs(locked) do keep[k] = true end
	local function bestSingle(from, score, kept, used)
		local best
		for _, id in ipairs(ctx.defs) do
			-- (a one-handed weapon can be crafted twice; nothing else)
			if not used[id] or ITEMS[id].loc == "WEAPON" then
				local c = bestOf(ctx, from, id, kept, score)
				if c and c.gain > least and (not best or c.gain > best.gain) then best = c end
			end
		end
		return best
	end
	local function take(c)
		apply(s, c)
		c.extras = Craft.Extras(c, s, ctx.mode)
		keep[c.slot], have[c.id] = true, true
		ctx.planned[c.slot] = trade
		plan[#plan + 1] = c
	end
	while #plan < MAX_PLAN do
		local one = bestSingle(s, now, keep, have)
		if one and one.strip and one.strip.it.craft then
			ctx.planned = {}
			return nil, nil, one.strip.it.id .. ":" .. one.strip.slot
		end
		local pair = bestPairs(ctx, s, keep, now)
		if pair and pair.gain > least * 2 then
			-- better than the best two on their own?
			local two = 0
			if one then
				local t, k, u = copy(s), copy(keep), copy(have)
				apply(t, one)
				k[one.slot], u[one.id] = true, true
				local after = bestSingle(t, one.score, k, u)
				two = one.gain + (after and after.gain or 0)
			end
			if pair.gain > two + least then
				for i, c in ipairs(pair.list) do
					c.gain, c.pair, c.pairGain, c.half = pair.gain / 2, pair.name, pair.gain, i
					take(c)
				end
				now = pair.score
				one = false
			end
		end
		if one == nil then break end
		if one then
			take(one)
			now = one.score
		end
	end
	ctx.planned = {}
	return plan, now - base
end

local function rank(job)
	local p, mode = job.p, job.mode
	local set, base, locked = GA.CraftBase(mode, job.maxed)
	if not set or base == -math.huge then return end
	local ctx = newContext(mode, p)
	local least = GA.MinGain(p)
	-- 1. every piece on its own, against your set
	for _, id in ipairs(ctx.defs) do
		local c = bestOf(ctx, set, id, locked, base)
		if c then
			local d = ITEMS[id]
			local list = (d.weapon or d.loc == "NECK" or d.loc == "FINGER" or d.loc == "TRINKET" or d.loc == "SHIELD" or d.loc == "HOLDABLE") and job.other or job.armor
			list[#list + 1] = c
		elseif ITEMS[id].emb then job.cant[#job.cant + 1] = id end -- (2 embellished already, in other slots)
	end
	local function byGain(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end
	table.sort(job.armor, byGain)
	table.sort(job.other, byGain)
	-- weapons that come out the same share a row
	local rows, i = {}, 1
	while job.other[i] do
		local c, twin = job.other[i], nil
		for _, o in ipairs(rows) do
			if o.it.craft.weapon and c.it.craft.weapon and o.it.equipLoc == c.it.equipLoc and o.gain - c.gain < p.baseDps * 0.0005 then twin = o break end
		end
		if twin then
			twin.same = twin.same or {}
			twin.same[#twin.same + 1] = c.id
		else rows[#rows + 1] = c end
		i = i + 1
	end
	job.other = rows
	-- 2. the order to craft them in: the best one, then the best one beside it, ...
	-- Then again letting a later craft take over an earlier one's embellishment when it
	-- uses it better, and the better of the two plans stays.
	job.plan, job.total = Craft.Plan(ctx, set, base, locked, least)
	for _ = 1, 10 do
		local plan, total, plainer = Craft.Plan(ctx, set, base, locked, least, true)
		if plan then
			if total > job.total + least then job.plan, job.total = plan, total end
			break
		end
		ctx.plain[plainer] = true
	end
	job.embs = {}
	for slot, it in pairs(set) do if it.emb then job.embs[#job.embs + 1] = { slot = slot, it = it } end end
	table.sort(job.embs, function(a, b) return a.slot < b.slot end)
end

-- The gem and enchant that go best on a crafted piece.
function Craft.Extras(c, set, mode)
	local s = copy(set)
	apply(s, c)
	local out = {}
	if (c.it.sockets or 0) > 0 then out.gem = GA.BestExtra("gem", c.slot, c.it, s, mode) end
	out.ench = GA.BestExtra("ench", c.slot, c.it, s, mode)
	-- a socket added to the old piece doesn't come along
	if c.old and (c.old.sockets or 0) > (c.it.sockets or 0) then out.socket = true end
	return out
end

function Craft.Against() return GA.DB().craftNow and "now" or "maxed" end
function Craft.SetAgainst(v) GA.DB().craftNow = v == "now" or nil end

-- The ranking for a mode: { state = "work"|"ready", armor, other, plan, total, embs },
-- nil while your gear isn't read. Starts the work when it's new.
function Craft.Get(mode)
	local p, r = GA.Profile(), GA.Result(mode)
	if not (p and r) then return nil end
	local maxed = Craft.Against() == "maxed"
	local key = mode .. (maxed and ":maxed" or ":now")
	local j = jobs[key]
	if j and j.r == r and j.p == p then return j end
	j = { key = key, r = r, p = p, mode = mode, maxed = maxed, state = "work", armor = {}, other = {}, cant = {}, embs = {}, plan = {}, was = j and j.p == p and (j.state == "ready" and j or j.was) or nil }
	if running and running ~= j then jobs[running.key] = nil end -- (it won't finish: start over when asked)
	jobs[key] = j
	running, co = j, coroutine.create(rank)
	worker:Show()
	return j
end

worker:SetScript("OnUpdate", function(self)
	if not co then self:Hide() return end
	if InCombatLockdown() then return end
	sliceAt = debugprofilestop()
	local ok, err = coroutine.resume(co, running)
	if ok and coroutine.status(co) ~= "dead" then return end
	local j = running
	running, co = nil, nil
	self:Hide()
	j.was = nil
	j.state = ok and "ready" or "failed"
	if not ok then geterrorhandler()(err) end
	if Craft.OnReady then Craft.OnReady() end
end)
if ns.PerfWrap then worker:SetScript("OnUpdate", ns.PerfWrap("GearAdvisor craft ranking", worker:GetScript("OnUpdate"))) end

---------------------------------------------------------------------------
-- Words for the window
---------------------------------------------------------------------------
function Craft.Name(id) return (C_Item.GetItemNameByID and safe(C_Item.GetItemNameByID, id)) or ITEMS[id].n end
-- "Crit + Mastery", and the reagent that picks them
function Craft.StatText(it)
	local st = it.pickStats
	if not st then
		local t = {}
		for _, s in ipairs({ "crit", "haste", "mastery", "vers" }) do if it.r[s] > 0 then t[#t + 1] = STAT[s] end end
		return #t > 0 and table.concat(t, " + ") or nil, nil
	end
	if #st == 1 then return "all " .. STAT[st[1]], COGWHEEL[st[1]] .. " Cogwheel" end
	return STAT[st[1]] .. " + " .. STAT[st[2]], "Missive of the " .. MISSIVE[st[1] .. "+" .. st[2]]
end
function Craft.EmbTip(e) return e.tip end
function Craft.IsTwoHander(it) return it.equipLoc == "INVTYPE_2HWEAPON" or it.equipLoc == "INVTYPE_RANGED" or (it.equipLoc == "INVTYPE_RANGEDRIGHT" and not it.wand) end
Craft.ITEMS, Craft.EMBS = ITEMS, EMBS
