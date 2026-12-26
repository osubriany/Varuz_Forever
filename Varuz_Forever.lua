-- Varuz_Forever: Zyde Forever's quality of life, for retail.
-- This file is the core every other file leans on:
--   * helpers (secret values, safe calls, level colors, your buffs)
--   * the feature switches (ns.F) and the /varuz options window
--   * hide Blizzard bar art / micro menu / XP bar
--   * One Button Fishing, flight master shortcut, tracking back after death
--   * /varuz errors, and the /varuz command list
-- Ported from Zyde_Forever.lua. Classic-only parts (warrior and hunter reminder
-- icons, quest object alert, Questie) are left out.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Varuz_Forever") -- timed under /varuz perf deep
local playerClass = select(2, UnitClass("player"))
local P = "|cffb059ffVaruz|r: "
ns.P = P

-- The reload dialog names the addon and not the call. Say which function
-- it was, once, so the next reload is enough to find it.
do
	local told = false
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
	watch:SetScript("OnEvent", function(_, _, addon, func)
		if told or addon ~= ADDON then return end
		told = true
		local name = (not ns.isSecret(func) and tostring(func)) or "?"
		local msg = P .. "was blocked calling " .. name
		-- Outside this event. Printing here runs inside the blocked action and taints chat.
		C_Timer.After(0, function() print(msg) end)
	end)
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function isSecret(v)
	return type(issecretvalue) == "function" and issecretvalue(v) or false
end

-- pcall's results without the ok flag (nil on error).
local function passResults(ok, ...)
	if ok then return ... end
	return nil
end

local function safe(fn, ...)
	if type(fn) ~= "function" then return nil end
	return passResults(pcall(fn, ...))
end

local function setCVar(name, value)
	if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, name, value) end
end

local function spellTexture(id, fallback)
	local tex = C_Spell and C_Spell.GetSpellTexture and safe(C_Spell.GetSpellTexture, id)
	if not tex or isSecret(tex) then tex = fallback end
	return tex
end

ns.isSecret, ns.safe, ns.setCVar, ns.spellTexture = isSecret, safe, setCVar, spellTexture

-- A mob's level color. Retail: the game's own GetCreatureDifficultyColor
-- (it knows about level scaling). Bosses ("??", level -1) are red.
--   ns.levelColor(level) -> { r, g, b }
do
	local RED = { r = 1, g = 0.1, b = 0.1 }
	local YELLOW = { r = 1, g = 0.82, b = 0 }
	function ns.levelColor(level)
		if type(level) ~= "number" or isSecret(level) then return YELLOW end
		if level < 0 then return RED end
		if GetCreatureDifficultyColor then
			local c = safe(GetCreatureDifficultyColor, level)
			if type(c) == "table" and c.r and not isSecret(c.r) then return c end
		end
		return YELLOW
	end
end

-- Your buffs, read once and shared. Read again when your buffs change, a fight
-- starts or ends, or after a second at most.
--   ns.PlayerBuffs() -> { list = { aura... }, hidden = bool } or nil
-- Fields are nil where the game hides them; hidden is true when any buff came
-- back hidden or the read was refused (in a fight, in an instance).
do
	local snap, readAt, dirty = nil, 0, true
	local function plainOf(v) if isSecret(v) then return nil end return v end
	local function read()
		if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
		local s = { list = {}, hidden = false }
		for i = 1, 40 do
			local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not ok then s.hidden = true break end
			if not a then break end
			local b = { name = plainOf(a.name), spellId = plainOf(a.spellId), expirationTime = plainOf(a.expirationTime),
				duration = plainOf(a.duration), applications = plainOf(a.applications) }
			if b.name == nil and b.spellId == nil then s.hidden = true end
			s.list[#s.list + 1] = b
		end
		return s
	end
	function ns.PlayerBuffs()
		local now = GetTime()
		if dirty or now - readAt > 1 then
			snap, readAt, dirty = read(), now, false
		end
		return snap
	end
	local ev = CreateFrame("Frame")
	ev:RegisterUnitEvent("UNIT_AURA", "player")
	for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD", "ENCOUNTER_START", "ENCOUNTER_END" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function() dirty = true end)
end

---------------------------------------------------------------------------
-- Features: each can be turned on or off in the /varuz window, saved in
-- VaruzForeverDB.features. A feature with `conflict` is off while that addon
-- is loaded; one with `needs` is off without it.
---------------------------------------------------------------------------
local FEATURES = {
	-- Interface
	{ key = "unitFrames", short = "flat health boxes", label = "Unit frames", desc = "Flat player, target, party and raid frames with buffs and debuffs, power on party frames, raid markers and role icons. Group members out of range are dimmed, and a party member in another zone shows which one. In combat your portrait flashes red and the combat swords show. Shift-drag a frame to move it", reload = true },
	{ key = "targetTarget", short = "small frame by target", label = "Target of target", desc = "A small frame beside the target frame showing who your target is targeting (with the Varuz unit frames on). Shift-drag it to move it" },
	{ key = "unitAuras", short = "icons on your frames", label = "Unit frame buffs / debuffs", desc = "Buff and debuff icons with time left on the Varuz unit frames: the target's debuffs (yours first) and buffs, your debuffs and buffs, and your pet's" },
	{ key = "plates", short = "flat enemy nameplates", label = "Nameplates", desc = "Flat enemy nameplates in the unit frames' style, your target's health percent rolling down as it drops, coloured by what the mob is: bosses blue, high priority (mini-bosses, a level above you) purple, elite casters magenta, other elites cyan, non-elites gray, and mobs you need for a quest orange. Out in the world your threat colours them during a fight; in dungeons the type colour stays. Full name above, level badge, raid marker, your debuffs with time left, and an aggro warning (AGGRO / LOOSE). Cast bars: channels blue, casts yellow, important casts orange-red with a white glow, uninterruptible dark gray, and a green border while your interrupt is ready, with who it is aimed at (YOU in red). Friendly nameplates keep the game's look. Off while Plater is loaded", conflict = "Plater", reload = true },
	{ key = "plateQuestCount", short = "kills / loot left", label = "Quest count on nameplate", desc = "Out in the world, a mob you still need for a quest shows beside its nameplate a skull (kill it) or a bag (loot something from it) and your count, like 3/8 (or 45% for a progress bar). Read from the mob's tooltip, so it updates as you kill and loot (with Varuz nameplates on)" },
	{ key = "comboPoints", short = "pips on your target", label = "Combo points on nameplate", desc = "Rogues and druids in cat form: a row of pips above your target's nameplate, one per combo point, gold to red, all red when full (with Varuz nameplates on)" },
	{ key = "xp", short = "compact XP display", label = "XP readout", desc = "Small draggable XP % with rested XP, time to level and tooltip (replaces the XP bar). Hidden at max level", reload = true },
	{ key = "restedWatch", short = "full rested alerts", label = "Rested XP watch", desc = "Remembers each character's rested XP and whether it logged out resting. At login: a note when this character's rested XP is full, and which of your other characters should be full by now. /varuz rested lists them all" },
	{ key = "infoBar", short = "location, gold, bags", label = "Info bar", desc = "One line you can drag: where you are, gold, bag space and gear durability. Travel opens a second line with steps, yards swum, yards mounted, and jumps (kept for this character). Mining and Herbalism, once learned, open a count of each ore or herb in your bags. Ctrl+click a line to paste it into chat" },
	{ key = "questTracker", short = "this zone first, by level", label = "Quest list", desc = "Replaces the game's objective tracker with Zyde's list (the game's tracker only shows dungeon, delve and scenario objectives while this is on): this zone, then other zones folded away; finished quests stay in their zone's list, marked Ready to turn in. The mark on each heading cycles that list: nearest, highest level, lowest level. Finished objective lines are hidden, each quest has a level badge, and it dims in a fight. Click a quest to follow it, right-click to open it, shift-click to link it. World bosses and other group quests get the eye button that searches for a group. World quests and bonus objectives you're in (and world quests you watch) get their own group on top with progress and time left. Quest items get a click button beside the quest, timed quests show the time left, and a finished auto-complete quest completes with a click. Scenarios, achievements and professions stay in the game's tracker, which sits just below this list. Off while Kaliel's Tracker is loaded", conflict = "!KalielsTracker", reload = true },
	{ key = "hideBars", short = "cleaner action bars", label = "Hide Blizzard bar art", desc = "Hides the action bar art and the bag bar", reload = true },
	{ key = "hideMicroMenu", short = "game menu buttons", label = "Hide micro menu", desc = "Hides the row of small game menu buttons (character, spellbook, talents, quest log...). Their keybinds still work", reload = true, defaultOff = true },
	{ key = "barTidy", short = "short keys, no empty slots", label = "Tidy action bars", desc = "Short keybind labels on action buttons (a-1 becomes A1, Mouse Button 4 becomes M4) and empty slots hidden - they show again while you drag a spell or item" },
	{ key = "chatSkin", short = "flat chat look", label = "Chat look", desc = "Chat in Varuz's look: a flat dark panel with a thin edge, flat tabs and a flat input box. The chat buttons column is hidden: scroll with the mouse wheel, right-click a tab for the rest. Turning it off needs a /reload", reload = true, defaultOff = true },
	{ key = "chatShort", short = "[T] [G] [P]", label = "Short channel names", desc = "Channel names cut down: [2. Trade - City] becomes [T], [Guild] [G], [Party] [P], and whispers read « Name: (from) and » Name: (to). Still clickable" },
	{ key = "chatWhisper", short = "pink pulsing tab", label = "Whisper alert", desc = "A whisper that comes in while you aren't typing turns its chat tab pink and pulsing until you click the tab or start typing" },
	{ key = "minimap", short = "zone and local time", label = "Minimap", desc = "A few looks for the minimap: Round, Gilded, or Square. Shift-drag the map to move it (/varuz minimapreset puts it back). The zone name sits under it, with your local time below. Off while SexyMap is loaded", conflict = "SexyMap", defaultOff = true },
	{ key = "buttonBag", short = "one button, a key for the rest", label = "Minimap button bag", desc = "Gathers the other addon buttons on the minimap onto one button. Click that button to spread them out. Drag it around the minimap to move it. Hold Buttons at cursor (Keybindings > Varuz Forever) to open tradeskills, the game menu, and those buttons at the mouse. Ctrl-click it for these options" },
	-- Groups
	{ key = "radial", short = "your spells in a ring", label = "Radial ring", desc = "A ring of your own spells, mounts, macros and items. Hold: hold the Radial ring key (Keybindings > Varuz Forever), move toward a slot, and let go to use it. Click: hold the key to show the ring, click a slot to use it, and let go of the key to close it. Pick which with Use. Let go in the middle to cancel, in Hold. Works in combat. Set up puts things on it (or /varuz ring)" },
	{ key = "markerWheel", short = "marks on the target", label = "Target markers", desc = "Hold the marker key and two rows of four icons show just under your cursor. Click one to mark your target. The red button removes the mark on your target, the gold ALL button removes every mark. World markers are a separate key: press it to show or hide the squares, click a square, then the ground" },
	{ key = "raidCallouts", short = "boss warnings on screen", label = "Raid callouts", desc = "A few seconds before a boss ability, its callout (\"SOAK IN 5\") shows big in the middle of the screen with the raid warning sound. Only you see it. Timed from Deadly Boss Mods' bars. Browse lists every callout by raid, dungeon and boss (or /varuz rc); /rc turns them on or off", conflict = "RaidCallouts" },
	{ key = "guildRoster", short = "class colors, levels, zones", label = "Guild member list", desc = "In the Guild & Communities window: online members' names in class colors, each member's level at the right, and their zone when you hover them" },
	{ key = "defensiveReminder", short = "defensive before deadly hits", label = "Defensive before deadly abilities", desc = "Hunter. About 3 seconds before a boss ability the game's encounter timeline marks Deadly, a Survival of the Fittest icon shows beside your character with the seconds left (Aspect of the Turtle while Survival is on cooldown). Shift-drag to move the column. Test: /varuz remind timeline" },
	{ key = "feignReminder", short = "Feign Death for poison/disease", label = "Feign Death for poisons and diseases", desc = "Hunter. While a poison or disease is on you and Feign Death is ready, its icon shows beside your character: with Emergency Salve, Feign Death clears them. Test: /varuz remind test" },
	{ key = "potionReminder", short = "potion during Bloodlust", label = "Light's Potential during Bloodlust", desc = "While Bloodlust (or Heroism, Time Warp, Primal Rage, drums...) is on you, you carry Light's Potential, it is off cooldown and you have not drunk one, its icon shows beside your character" },
	{ key = "auraReminder", short = "paladin with no aura on", label = "Paladin aura missing", desc = "Paladin. While none of your own auras (Devotion, Concentration, Crusader) is on, a No aura icon shows beside your character, in and out of fights. Another paladin's aura doesn't count. Hidden while you are dead or on a flight path. Test: /varuz remind test" },
	{ key = "petReminder", short = "hunter pet missing or dead", label = "Hunter pet missing or dead", desc = "Hunter. While you have no pet out, or it is dead, an icon shows beside your character, in and out of fights. Marksmanship only gets it with the Unbreakable Bond talent. Hidden while you are mounted, in a vehicle, on a flight path or dead. Test: /varuz remind test" },
	{ key = "stanceReminder", short = "warrior in the wrong stance", label = "Warrior in the wrong stance", desc = "Warrior. An icon shows beside your character when you are in Defensive Stance as Arms or Fury, out of Defensive Stance as Protection, or in no stance. In a fight, Arms and Fury get 10 seconds first, since Defensive Stance is also a way to survive a hit. Test: /varuz remind test" },
	{ key = "shoutReminder", short = "Battle Shout missing", label = "Battle Shout missing", desc = "Warrior. While you or a group member near you lacks Battle Shout, its icon shows beside your character with who needs it. Only between fights: in combat, and during a whole Mythic+ key, the game hides buffs from addons. Quiet while mounted, and in towns when you are alone. Test: /varuz remind test" },
	{ key = "fightReport", short = "grades after each boss", label = "Fight report", desc = "After each dungeon or raid boss (and at the end of a Mythic+ key) a report grades you and every group member: damage for your item level, avoidable damage taken, time alive, interrupts and dispels. It says where the team lost the most (worst mechanics and who got hit, deaths and what killed them, kick share) and who struggled with what. Every report is kept per boss and key, so Trends shows how you, the team and the people you play with are improving. Reads the game's damage meter after the fight. /varuz report, /varuz trends" },
	{ key = "healerFrames", short = "click to heal", label = "Healer frames", desc = "Click-to-heal party and raid frames, only while your spec is a healer: left heal, right group heal, middle heal over time or shield, Shift-left emergency heal, Shift-right external, Ctrl-left dispel. Shows dispellable debuffs, your heals over time, incoming heals and range. /varuz heal sets the clicks, size and spot; /varuz heal test 5, 20 or 40 previews them. While they're up, the Varuz party and raid frames step aside" },
	{ key = "pullTimer", short = "/pull and /break", label = "Pull and break timers", desc = "/pull 10 starts a pull timer the whole group sees: people with DBM, with BigWigs or with neither. /break 5 calls a 5 minute break that DBM and BigWigs users see too. 0 cancels either. A bar shows the time left, whoever started it; Shift-drag moves it. Off while DBM or BigWigs is loaded, which show the same timers. Takes a reload to turn on", conflict = { "DBM-Core", "BigWigs" } },
	{ key = "groupFinder", short = "best groups, ranked for you", label = "Group finder: best groups", desc = "Beside the game's group finder, the groups you searched for are ranked for you. Gear puts the dungeons with your best loot first (from GearAdvisor), Score the ones that would raise your Mythic+ score most, both at key levels that are realistic for your item level and past keys. Click dungeons to look for only those, filter with one click, and double-click a group to sign up. While your own group is listed, it ranks the applicants" },
	{ key = "tankRoute", short = "this pull and the next", label = "Tank route", desc = "In a dungeon, while you tank: a map with this pull in gold, the next in blue and an arrow between them, what is in each, what to interrupt, and the enemy count after it. It moves on by itself from the enemy count, deaths and boss kills; Next and Back put it right. Follows Mythic Dungeon Tools routes: pick or paste them in Routes. Two keys mark this pull and the next one (Keybindings > Varuz Forever). Needs Mythic Dungeon Tools installed (it can be turned off)" },
	{ key = "rezList", short = "click a name to rez", label = "Resurrect list", desc = "In a group, for classes that can resurrect: whoever is dead shows in a small list. Click a name to resurrect them: your battle rez in a fight, your normal one otherwise. The number is the group's battle rezzes left. Drag it outside fights to move it", conflict = "AutoQuest" },
	{ key = "brezReminder", short = "battle rez when someone dies", label = "Battle rez when someone is dead", desc = "While you or a group member is dead (not released) and a Druid, Death Knight, Warlock or Paladin in the group is alive, a battle rez icon shows beside your character with who died. In raids, Mythic+ and boss fights it shows the shared charges, or the time until the next one. Elsewhere it shows your own battle rez cooldown, or who can rez. Test: /varuz remind test" },
	-- Bags & loot
	{ key = "bagWindow", short = "one bag, sorted for you", label = "One bag window", desc = "All your bags in one window, sorted into sections: Junk; General (Perma, Quest, Toys, Container, Keys, Housing, Misc, Other); Gear (Gear, Crafted, Warband = Warbound until equipped, BoE); Prep (Food, Potions, Consumable); Profession (Cooking, Herb, Leather, Ores, Cloth..., Reagents, Recipes). Items work as in the normal bags. Alt-click an item to put it in Perma or take it out. Double-click a heading to fold it. At a banker the bank gets the same window, with a Bank / Warband button: right-click an item in your bags to move it to the side shown, or right-click a group name (Warband, Crafted...) to move all of it. Off while Baganator is loaded", conflict = "Baganator", reload = true },
	{ key = "bagOrder", short = "slots as packed", label = "Bag order", desc = "Under One bag window. Each bag's own slots in the order the bag holds them, empty ones included, instead of sections. Alt+right-click marks an item Keep, Useful or Important; Restack packs those first", defaultOff = true },
	{ key = "sellJunk", short = "grays sold for you", label = "Sell junk at vendors", desc = "When you talk to a vendor, every gray item, and anything you marked as junk, that's worth something is sold for you (never Perma items), and chat says how much you got. They can be bought back from the vendor" },
	{ key = "lootFeed", short = "loot beside you", label = "Loot beside you", desc = "What you loot shows left of your character for a few seconds (+3 Bismuth), fading in and out, with your coin too. More of the same item adds to its line. Quest items are gold with a !. Shift-drag a line to move them" },
	{ key = "lootUpgradeAlert", short = "their drop, your upgrade", label = "Upgrade looted by someone else", desc = "In a dungeon or raid, when someone else in your group loots gear that would be an upgrade for you (GearAdvisor's scoring), a card pops up with the item, who got it, and how much it would add for you. Whisper asks them for it with the item linked (Shift-click to edit the message first). Drag a card to move them; they close after two minutes. Test: /varuz gear lootalert" },
	{ key = "lootSummary", short = "what dropped, who got it", label = "Loot summary", desc = "After a dungeon or raid boss (and the Mythic+ chest) one window lists everything that dropped: who got it, every roll on it (Need, Off-spec, Transmog, Greed or Pass, and the number), a countdown while rolls are open, and who it's an upgrade for: your gain from GearAdvisor, and for the others the item level against what they wear (from inspecting them). If you got something that isn't an upgrade for you but is for someone else, it says who to trade it to. Opens by itself when loot drops; < > page through the last 15. /varuz loot, /varuz loot demo" },
	{ key = "upgradeToast", short = "who just got an upgrade", label = "Upgrade toast", desc = "A flashy toast with the level-up sound when you, or someone in your party or raid, loots or wins an upgrade. Yours shows GearAdvisor's % against what you're wearing, both fully upgraded. Others are judged by item level once they've been inspected (out of combat, in range). Test: /varuz gear toast" },
	{ key = "lootRollGain", short = "upgrade % on rolls", label = "Upgrade on loot rolls", desc = "When loot drops to roll on, the roll window says above the item name how much it would add for you (GearAdvisor's scoring, single target and AoE), or that it is not an upgrade" },
	{ key = "fastLoot", short = "take it all at once", label = "Fast loot", desc = "When a loot window opens, everything in it is taken at once. The window stays only when your bags are full or an item needs you to confirm. Hold Shift while looting to get the normal window" },
	{ key = "auctionSell", short = "what to sell, one click", label = "Auction sell list", desc = "On the Auction House's Sell tab, a panel to the right lists everything in your bags you can auction, most valuable first. Click one to put it in the sell frame at its full quantity (Shift-click: one). Prices the auction house showed you are remembered, with their age, and the list says when a vendor pays more. After you post, the next item goes in by itself. Right-click to hide an item from the list" },
	{ key = "autoRepair", short = "repair at vendors", label = "Auto repair", desc = "When you open a vendor that repairs, your damaged gear is repaired. Guild funds first, under this, pays from the guild bank" },
	{ key = "crestConvert", short = "trade crests up, two clicks", label = "Crest conversion", desc = "At the crest exchange vendor, a panel beside the vendor window trades your crests up a tier (30 Hero for 10 Myth), one tier at a time or all of them. The first click shows what it will do, the second does it. It tells you when gear you wear could still use the crests. Drag it where you like" },
	{ key = "guildRepair", short = "guild bank pays", label = "Guild funds first", desc = "Under Auto repair. Repairs with guild bank funds when your guild lets you and today's allowance covers the bill; otherwise your own gold pays" },
	-- Travel
	{ key = "mapNotes", short = "alt-click to mark", label = "Map markers", desc = "Your own named markers on the world map, kept between sessions. Alt-click the map to drop one and name it, alt-click a marker to remove it, right-click to rename it" },
	{ key = "mapShare", short = "markers from the guild", label = "Guild markers", desc = "Every 15 minutes your map markers go out on the guild addon channel. Other people's markers are added to your map. Off: yours are not sent and theirs are not added" },
	{ key = "flight", short = "skip flight chat", label = "Flight master shortcut", desc = "Flight masters open the map directly (hold Shift to talk)" },
	{ key = "waypoint", short = "a beam to what you track", label = "Waypoints", desc = "In place of the game's small tracking marker: far away, a beam of light with the target's icon, the distance and when you'll get there; close by, a label with its name and what to do there (Ready for turn-in, the objective, VAchieve's step, X/Y for a map pin). Works for quests, map pins, VAchieve steps, your corpse and rares. Right-click it to stop tracking. /way x y [name] sets a map pin (TomTom's format; TomTom keeps /way when it's loaded). /varuz waypoint scale or near to size it" },
	{ key = "waypointNavigator", short = "arrow when off screen", label = "Off-screen arrow", desc = "Under Waypoints. When what you track is behind you or off the screen, an arrow near the middle of the screen points to it" },
	{ key = "waypointSound", short = "sound when close", label = "Sounds", desc = "Under Waypoints. A sound when you get close, and another when you reach a map pin" },
	{ key = "waypointClear", short = "pins clear on arrival", label = "Clear pins on arrival", desc = "Under Waypoints. A map pin you reach clears itself (VAchieve's own pins move on by themselves)" },
	{ key = "waypointAutoTrack", short = "track new pins", label = "Track new pins", desc = "Under Waypoints. A map pin you place, or one from a chat link you click, is tracked right away" },
	{ key = "waypointCombatFade", short = "faint in fights", label = "Fade in combat", desc = "Under Waypoints. The marker turns faint while you're in combat" },
	{ key = "waypointHideVAArrow", short = "one arrow, not two", label = "Hide VAchieve's arrow", desc = "Under Waypoints. VAchieve's own arrow stays hidden: its steps show with this marker instead", defaultOff = true },
	{ key = "levelPlanner", short = "best next quests by XP per minute", label = "Level planner", desc = "While leveling: measures your XP per hour in quests, dungeons, delves and Timewalking, and plans the next 45 minutes of quests in your zone by XP per minute, travel included. It is planned again whenever something changes, from the game's own quest data and AllTheThings when that's on, so patches don't outdate it. /lp shows or hides the list and an arrow to the next step (drag it to move it): hover a step for why, click to point there, right-click to skip. Compare weighs zones and activities" },
	{ key = "levelPin", short = "track the next step", label = "Point the way", desc = "Under Level planner. The next step is tracked for you: your own quests are tracked as usual, a quest giver gets a map pin. A pin you or VAchieve placed is left alone" },
	{ key = "levelAuto", short = "accepts and turns in for you", label = "Take and hand in quests", desc = "Under Level planner. While its list is showing, quests in it are accepted and handed in when you talk to the NPC. With a choice of rewards, the biggest upgrade is taken; if none is an upgrade you pick. An NPC that offers to skip quests is left to you. Hold Shift to do it by hand" },
	{ key = "flightTimer", short = "time left on flights", label = "Flight timer", desc = "On a flight: a panel near the middle of the screen with where you're going, the time left and a progress bar (drag it to move it; /varuz flighttimer reset puts it back). The flight map's tooltips show each flight's time. Retail has no published times here, so each route is timed on your first flight and known from then on" },
	{ key = "rares", short = "flash + sound", label = "Rare announcer", desc = "When a rare or rare elite shows up (on a nameplate, as your target or mouseover, or on the minimap), its name flashes on screen, a line goes to chat and a sound plays. Each rare is announced once, then again only after 5 minutes out of sight. Rares you've just seen come first for the quest mob target key" },
	{ key = "rareMapPins", short = "skull on the map, 5 min", label = "Rares on the map", desc = "Under Rare announcer. Each rare spotted gets a skull on the world map for 5 minutes: at its minimap marker when the game has one, else where you were when you saw it. Click the skull to set a waypoint" },
	{ key = "questMobKey", short = "a key targets them", label = "Quest mob target key", desc = "A key targets the nearest enemy you still need for a quest objective, or a rare you've just seen (Keybindings > Varuz Forever: Target nearest quest mob or rare; Shift-T on first login if it was free). It reads the nameplates near you, so enemy nameplates must be on. The list is rebuilt out of a fight only" },
	{ key = "tracking", short = "re-enable after death", label = "Keep tracking after death", desc = "Turns Find Minerals, Find Herbs... back on after you die" },
	{ key = "fishing", short = "one-key fishing", label = "One Button Fishing", desc = "Same key casts and reels in (set the key in Keybindings > Varuz Forever; a Better Fishing key carries over). While the line is out the splash is louder: music, ambience and pet sounds go quiet, effects go to full, and the bobber can be reeled from further away. Off while Better Fishing is loaded", conflict = "BetterFishing" },
	{ key = "mounts", short = "random favorite mount", label = "Favorite mounts", desc = "A key summons a random mount from the ones you tick with Choose. Tick none and it uses every mount you know. Set the key in Keybindings > Varuz Forever: Random favorite mount" },
	-- Achievements
	{ key = "vachieve", short = "step-by-step achievement route", label = "VAchieve", desc = "Routes your missing Midnight achievements in the fastest order from where you stand: a step list, a waypoint arrow, the Week and Progress tabs, tooltip hints on what you still need, and the Hunt Table helper. /va opens it, /va help lists the rest. This was the ZAchieve addon: its saved routes come over the first time", reload = true },
	{ key = "questAll", short = "not just your guide's", label = "Take and hand in every quest", desc = "Every quest an NPC offers is accepted, and finished ones are handed in, as you talk to them - not just the ones in the level planner or VAchieve. An NPC's quest line of talk is picked too, if there's just one. The biggest upgrade is taken; with no upgrade among the rewards you pick. Hold Shift to do it by hand. Offers to skip quests, quests that flag you for PvP and hand-ins that cost gold are left to you", defaultOff = true, conflict = "AutoQuest" },
	{ key = "noTalkingHead", short = "no pop-up portraits", label = "Hide talking heads", desc = "The portrait that pops up with a speech at the bottom of the screen stays hidden. You still hear the voice" },
	{ key = "jumpRelease", short = "space to release", label = "Jump to release spirit", desc = "When you're dead, press jump (space) to release your spirit. Not in the first second and a half, not while someone is resurrecting you, and not in a group during a boss fight, when a battle rez may come" },
	{ key = "npcKeys", short = "press 1-9 to choose", label = "Number keys for NPC options", desc = "In an NPC's dialog, each choice (quests, gossip lines) gets a small gold number. Press 1-9 to pick it, like a click. Not in a fight. Off while DialogKey is loaded", conflict = "DialogKey_Numy" },
}
ns.FEATURES = FEATURES
local FEATURE_BY_KEY = {}
for _, f in ipairs(FEATURES) do FEATURE_BY_KEY[f.key] = f end

-- Is another addon loaded? "yes" is remembered for good, "no" until the next
-- addon loads (some load after Varuz or on demand).
local addonOn
do
	local known = {}
	local watcher = CreateFrame("Frame")
	watcher:RegisterEvent("ADDON_LOADED")
	watcher:SetScript("OnEvent", function()
		for name, on in pairs(known) do
			if not on then known[name] = nil end
		end
	end)
	function addonOn(name)
		local v = known[name]
		if v == nil then
			v = C_AddOns and C_AddOns.IsAddOnLoaded and safe(C_AddOns.IsAddOnLoaded, name) and true or false
			known[name] = v
		end
		return v
	end
end
ns.addonOn = addonOn

-- Other addons some features step aside for (listed in the /varuz window).
ns.ADDONS = {
	{ name = "Plater", title = "Plater", used = "While Plater is loaded, Varuz nameplates stay off.", plain = true },
	{ name = "Baganator", title = "Baganator", used = "While Baganator is loaded, the Varuz bag window stays off.", plain = true },
	{ name = "SexyMap", title = "SexyMap", used = "While SexyMap is loaded, the Varuz minimap look stays off.", plain = true },
	{ name = "!KalielsTracker", title = "Kaliel's Tracker", used = "While Kaliel's Tracker is loaded, the Varuz quest list stays off.", plain = true },
	{ name = "RaidCallouts", title = "RaidCallouts", used = "While RaidCallouts is loaded, it shows the raid callouts and the Varuz ones stay off.", plain = true },
	{ name = "DBM-Core", title = "Deadly Boss Mods", used = "Raid callouts are timed from its bars. While it's loaded it shows the pull and break timers and Varuz's stay off.", plain = true },
	{ name = "BigWigs", title = "BigWigs", used = "While BigWigs is loaded it shows the pull and break timers and Varuz's stay off.", plain = true },
	{ name = "AutoQuest", title = "AutoQuestHelper", used = "While AutoQuestHelper is loaded, Every quest and the Resurrect list stay off. Varuz has all it does now.", plain = true },
	{ name = "DialogKey_Numy", title = "DialogKey", used = "While DialogKey is loaded, Varuz number keys for NPC options stay off.", plain = true },
}

-- "on" (loaded), "off" (installed but disabled) or "missing".
function ns.addonState(name)
	if addonOn(name) then return "on" end
	if C_AddOns and C_AddOns.GetAddOnInfo then
		local ok, _, _, _, _, reason = pcall(C_AddOns.GetAddOnInfo, name)
		if ok and reason ~= "MISSING" then return "off" end
	end
	return "missing"
end

-- Why a feature can't run right now ("Plater already does this"), or nil.
local function conflictOf(f)
	if type(f.conflict) ~= "table" then return f.conflict and addonOn(f.conflict) and f.conflict or nil end
	for _, name in ipairs(f.conflict) do if addonOn(name) then return name end end
end
local function featureBlocked(key)
	local f = FEATURE_BY_KEY[key]
	if not f then return nil end
	if f.needs and not addonOn(f.needs) then return "needs " .. f.needs end
	local other = conflictOf(f)
	if other then return (other == "AutoQuest" and "AutoQuestHelper" or other:match("^[^_]+")) .. " already does this" end
	return nil
end
ns.featureBlocked = featureBlocked

-- Was turned on by the player (saved), regardless of other addons.
local function featureWanted(key)
	local saved = VaruzForeverDB and VaruzForeverDB.features
	if saved and saved[key] ~= nil then return saved[key] end
	local f = FEATURE_BY_KEY[key]
	if f and f.defaultOff then return false end
	return true
end
ns.featureWanted = featureWanted

-- On: wanted and nothing blocks it.
local function F(key)
	if not featureWanted(key) then return false end
	local f = FEATURE_BY_KEY[key]
	if f and ((f.needs and not addonOn(f.needs)) or conflictOf(f)) then return false end
	return true
end
ns.F = F

local featureListeners = {}
function ns.OnFeatureChanged(fn) featureListeners[#featureListeners + 1] = fn end

local function setFeature(key, on)
	VaruzForeverDB = VaruzForeverDB or {}
	VaruzForeverDB.features = VaruzForeverDB.features or {}
	VaruzForeverDB.features[key] = on and true or false
	for _, fn in ipairs(featureListeners) do pcall(fn, key, on) end
end
ns.setFeature = setFeature

---------------------------------------------------------------------------
-- Hide Blizzard bars
---------------------------------------------------------------------------
local hidden = CreateFrame("Frame", "VaruzForeverHidden", UIParent)
hidden:Hide()

-- Move a whole frame into an always-hidden parent.
local function stash(frame)
	if not frame or frame:GetParent() == hidden then return end
	if frame.IsProtected and frame:IsProtected() and InCombatLockdown() then return end
	frame:SetParent(hidden)
end

-- Make decorative art invisible without touching protected visibility logic.
local function fade(region)
	if region and region.SetAlpha then
		region:SetAlpha(0)
		if not region.varuzHooked then
			region.varuzHooked = true
			hooksecurefunc(region, "SetAlpha", function(self, a)
				if a ~= 0 then self:SetAlpha(0) end
			end)
		end
	end
end
ns.stash, ns.fade = stash, fade

-- Hidden where it is (Edit Mode keeps it under its own manager), and hidden
-- again whenever the game shows it, while `key` is on.
local function keepHidden(c, key)
	if not c or (c.IsProtected and c:IsProtected() and InCombatLockdown()) then return end
	if not c.varuzKeepHidden then
		c.varuzKeepHidden = true
		hooksecurefunc(c, "Show", function(self) if F(key) and not InCombatLockdown() then self:Hide() end end)
		hooksecurefunc(c, "SetShown", function(self, shown) if shown and F(key) and not InCombatLockdown() then self:Hide() end end)
	end
	c:Hide()
end

local function hideBlizzardBars()
	if F("xp") then
		for _, c in ipairs({ MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer }) do
			keepHidden(c, "xp")
		end
	end
	if F("hideMicroMenu") then
		keepHidden(MicroMenuContainer or MicroMenu, "hideMicroMenu")
	end
	if F("hideBars") then
		local bar = MainActionBar or MainMenuBar
		if bar then
			fade(bar.EndCaps)
			fade(bar.BorderArt)
			fade(bar.Background)
			fade(bar.ActionBarPageNumber)
		end
		keepHidden(BagsBar, "hideBars")
	end
end
ns.HideBlizzardBars = hideBlizzardBars

---------------------------------------------------------------------------
-- One Button Fishing
-- Press 1: casts Fishing. While the line is out, the same key is
-- temporarily rebound to "Interact With Target", which reels in the bobber.
---------------------------------------------------------------------------
BINDING_HEADER_VARUZFOREVER = "Varuz Forever"
_G["BINDING_NAME_CLICK VaruzForeverFishButton:LeftButton"] = "One Button Fishing"

do
local FISH_BINDING = "CLICK VaruzForeverFishButton:LeftButton"
local FISHING_SPELL = 131474 -- retail Fishing
local FISHING_IDS = { [131474] = true, [131476] = true, [131490] = true, [7620] = true }

local function fishingName()
	local n = C_Spell and C_Spell.GetSpellName and safe(C_Spell.GetSpellName, FISHING_SPELL)
	if n and not isSecret(n) then return n end
	return "Fishing"
end

local fishButton = CreateFrame("Button", "VaruzForeverFishButton", UIParent, "SecureActionButtonTemplate")
fishButton:SetSize(1, 1)
fishButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
fishButton:SetAlpha(0)
fishButton:SetAttribute("type", "macro")
fishButton:SetAttribute("macrotext", "")

local fishOwner = CreateFrame("Frame") -- owns the temporary override bindings
local fishing = false
local savedSoftInteract
-- While the line is out: hear the splash (as Better Fishing does), and reach
-- the bobber from further off. Old values come back when the cast ends.
local FISH_CVARS = {
	Sound_EnableAllSound = 1, Sound_EnableSFX = 1, Sound_SFXVolume = 1, Sound_MasterVolume = 1,
	Sound_EnableSoundWhenGameIsInBG = 1, Sound_MusicVolume = 0, Sound_EnableAmbience = 0, Sound_EnablePetSounds = 0,
	SoftTargetInteractArc = 2, SoftTargetInteractRange = 60,
}
local savedCVars

-- Better Fishing's key carries over: remembered while it is loaded, bound
-- to this button once it is gone and nothing else holds that key.
local function adoptBetterFishingKeys()
	if InCombatLockdown() then return end
	VaruzForeverDB = VaruzForeverDB or {}
	if ns.addonOn and ns.addonOn("BetterFishing") then
		local keys = { GetBindingKey("BETTERFISHINGKEY") }
		if #keys > 0 then VaruzForeverDB.betterFishingKeys = keys end
		return
	end
	local keys = VaruzForeverDB.betterFishingKeys
	if not keys or GetBindingKey(FISH_BINDING) then return end
	local done = false
	for _, key in ipairs(keys) do
		local action = GetBindingAction(key)
		if action == "" or action == "BETTERFISHINGKEY" then
			SetBinding(key, FISH_BINDING)
			done = true
		end
	end
	if done then
		SaveBindings(GetCurrentBindingSet())
		print("|cff40c8f0Varuz Forever|r: One Button Fishing now uses your Better Fishing key (" .. table.concat(keys, ", ") .. ").")
	end
	VaruzForeverDB.betterFishingKeys = nil
end

local function setupFishButton()
	if InCombatLockdown() then return end
	fishButton:SetAttribute("macrotext", F("fishing") and ("/cast " .. fishingName()) or "")
	-- Fire on key down or key up to match the game's "cast on key down" option, never both.
	local down = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
	fishButton:RegisterForClicks(down and "AnyDown" or "AnyUp")
end

local function isFishingChannel(spellID)
	if spellID and not isSecret(spellID) and FISHING_IDS[spellID] then return true end
	local name = UnitChannelInfo and UnitChannelInfo("player")
	return name ~= nil and not isSecret(name) and name == fishingName()
end

ns.OnFeatureChanged(function(key) if key == "fishing" then setupFishButton() end end)

local function startReelMode()
	if fishing or InCombatLockdown() or not F("fishing") then return end
	fishing = true
	local cur = GetCVar and tonumber(GetCVar("SoftTargetInteract"))
	if cur and cur < 3 then
		savedSoftInteract = cur
		setCVar("SoftTargetInteract", 3)
	end
	for _, key in ipairs({ GetBindingKey(FISH_BINDING) }) do
		SetOverrideBinding(fishOwner, true, key, "INTERACTTARGET")
	end
	savedCVars = {}
	for name, value in pairs(FISH_CVARS) do
		savedCVars[name] = GetCVar(name)
		setCVar(name, value)
	end
end

local function stopReelMode()
	if not fishing then return end
	fishing = false
	if not InCombatLockdown() then ClearOverrideBindings(fishOwner) end
	if savedSoftInteract then
		setCVar("SoftTargetInteract", savedSoftInteract)
		savedSoftInteract = nil
	end
	if savedCVars then
		for name, value in pairs(savedCVars) do
			if value ~= nil then setCVar(name, value) end
		end
		savedCVars = nil
	end
end

local fishEvents = CreateFrame("Frame")
fishEvents:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
fishEvents:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
fishEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
fishEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
fishEvents:RegisterEvent("PLAYER_LOGIN")
fishEvents:RegisterEvent("CVAR_UPDATE")
fishEvents:RegisterEvent("PLAYER_LOGOUT")
fishEvents:SetScript("OnEvent", function(_, event, _, _, spellID)
	if event == "PLAYER_LOGOUT" then
		stopReelMode() -- never leave the music off
		return
	end
	if event == "PLAYER_LOGIN" then adoptBetterFishingKeys() end
	if event == "UNIT_SPELLCAST_CHANNEL_START" then
		if isFishingChannel(spellID) then startReelMode() end
	elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
		stopReelMode()
	elseif event == "PLAYER_REGEN_DISABLED" then
		stopReelMode() -- pulled into combat: give the key back right away
	else
		if not fishing then setupFishButton() end
		if event == "PLAYER_REGEN_ENABLED" and not fishing then ClearOverrideBindings(fishOwner) end
	end
end)
end -- fishing

---------------------------------------------------------------------------
-- Flight master: skip the "I need a ride" chat and open the flight map.
-- Skipped when the NPC also has quests for you, or if you hold Shift.
---------------------------------------------------------------------------
do
local TAXI_ICONS = {
	[132057] = true,
	["interface\\gossipframe\\taxigossipicon"] = true,
	["interface/gossipframe/taxigossipicon"] = true,
}

local function isTaxiOption(opt)
	if opt.type == "taxi" then return true end
	local icon = opt.icon
	if icon and not isSecret(icon) then
		if type(icon) == "string" then icon = icon:lower() end
		if TAXI_ICONS[icon] then return true end
	end
	return false
end

local function hasQuests()
	local avail = safe(C_GossipInfo.GetAvailableQuests)
	local active = safe(C_GossipInfo.GetActiveQuests)
	return (type(avail) == "table" and #avail > 0) or (type(active) == "table" and #active > 0)
end

local taxiEvents = CreateFrame("Frame")
taxiEvents:RegisterEvent("GOSSIP_SHOW")
taxiEvents:SetScript("OnEvent", function()
	if not F("flight") or IsShiftKeyDown() or not (C_GossipInfo and C_GossipInfo.GetOptions) then return end
	if hasQuests() then return end
	local options = safe(C_GossipInfo.GetOptions)
	if type(options) ~= "table" then return end
	-- Only when taxi is the one thing on offer: retail flight masters with other
	-- options (a profession quest, a vendor) keep their dialog.
	local taxi, others = nil, 0
	for _, opt in ipairs(options) do
		if isTaxiOption(opt) then taxi = taxi or opt else others = others + 1 end
	end
	if not taxi or others > 0 then return end
	if taxi.gossipOptionID then C_GossipInfo.SelectOption(taxi.gossipOptionID) end
end)
end -- flight master

---------------------------------------------------------------------------
-- Keep tracking through death (Find Minerals, Find Herbs, ...).
-- What was on while you were alive is switched back on once you're alive
-- again. Turning tracking off yourself while alive is respected.
---------------------------------------------------------------------------
do
local function trackingInfo(i)
	local a = safe(C_Minimap.GetTrackingInfo, i)
	if type(a) == "table" then return a.name, a.active end
	return nil, nil
end

local function readTracking()
	local on = {}
	for i = 1, safe(C_Minimap.GetNumTrackingTypes) or 0 do
		local name, active = trackingInfo(i)
		if type(name) == "string" and not isSecret(name) and active == true then on[name] = true end
	end
	return on
end

local restoringUntil = 0
local function isDeadNow() return safe(UnitIsDeadOrGhost, "player") == true end

local function saveTracking()
	if isDeadNow() then return end
	if GetTime() < restoringUntil then
		C_Timer.After(restoringUntil - GetTime() + 0.5, saveTracking)
		return
	end
	VaruzForeverDB = VaruzForeverDB or {}
	VaruzForeverDB.tracking = readTracking()
end

local function restoreTracking()
	local want = VaruzForeverDB and VaruzForeverDB.tracking
	if not want or isDeadNow() then return end
	for i = 1, safe(C_Minimap.GetNumTrackingTypes) or 0 do
		local name, active = trackingInfo(i)
		if name and want[name] and active ~= true then safe(C_Minimap.SetTracking, i, true) end
	end
end

local trackEvents = CreateFrame("Frame")
for _, e in ipairs({ "MINIMAP_UPDATE_TRACKING", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD" }) do
	pcall(trackEvents.RegisterEvent, trackEvents, e)
end
trackEvents:SetScript("OnEvent", function(_, event)
	if not (C_Minimap and C_Minimap.GetNumTrackingTypes) or not F("tracking") then return end
	if event == "MINIMAP_UPDATE_TRACKING" then
		-- Tracking is cleared right as you die, before the game reports you dead.
		C_Timer.After(1.5, saveTracking)
		return
	end
	if isDeadNow() then return end -- PLAYER_ALIVE also fires on release
	restoringUntil = GetTime() + 8
	restoreTracking()
	for _, t in ipairs({ 0.5, 2, 5 }) do C_Timer.After(t, restoreTracking) end
	C_Timer.After(1, saveTracking)
end)
end -- tracking

---------------------------------------------------------------------------
-- The last few Lua errors (any addon), so /varuz errors can show their text
-- even with the game's error pop-ups off. The game's own handling still runs.
---------------------------------------------------------------------------
local recentErrors = {}
do
	local previous = geterrorhandler()
	seterrorhandler(function(msg, ...)
		local text = tostring(msg)
		local last = recentErrors[#recentErrors]
		if last and last.text == text then
			last.count = last.count + 1
		else
			recentErrors[#recentErrors + 1] = { text = text, count = 1, at = date("%H:%M:%S") }
			if #recentErrors > 10 then table.remove(recentErrors, 1) end
		end
		if previous then return previous(msg, ...) end
	end)
end
ns.RecentErrors = recentErrors

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING",
	"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "EDIT_MODE_LAYOUTS_UPDATED" }) do
	pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		VaruzForeverDB = VaruzForeverDB or {}
		if ns.PlaceXP then ns.PlaceXP() end
	end
	if event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "UPDATE_EXHAUSTION"
		or event == "PLAYER_UPDATE_RESTING" then
		if event == "PLAYER_XP_UPDATE" and ns.RecordXP then ns.RecordXP() end
		if ns.UpdateXP then
			ns.UpdateXP()
			C_Timer.After(0.5, ns.UpdateXP) -- PLAYER_LEVEL_UP fires before UnitXPMax changes
		end
		return
	end
	if ns.UpdateXP then ns.UpdateXP() end
	pcall(hideBlizzardBars)
end)

---------------------------------------------------------------------------
-- Options window (/varuz): turn each feature on or off. Saved per account.
-- Tabs by category; related options sit on one indented line under their
-- parent, and each row's details are in its tooltip.
---------------------------------------------------------------------------
local PURPLE = { 0.69, 0.35, 1 }
local options
local ROW = 24
local COL_W = 330

-- Each category is a tab: { name, entries }. An entry is a feature key, or
--   { key, children = {...} }     a feature with options under it
--   { group = "Name", children }  a name with several features on one line
-- choosers = { ... } adds drop-down lines under a feature (CHOOSERS below).
local CATEGORIES = {
	{ "Interface", {
		{ "unitFrames", children = { "unitAuras", "targetTarget" }, choosers = { "frameStyle", "playerAuras" } },
		{ "plates", children = { "plateQuestCount", "comboPoints" } },
		{ "xp", children = { "restedWatch" } },
		"infoBar",
		{ "questTracker", children = {}, choosers = { "questFont" } },
		{ group = "Action bars", children = { "hideBars", "hideMicroMenu", "barTidy" } },
		{ group = "Chat", children = { "chatSkin", "chatShort", "chatWhisper" } },
		{ "minimap", children = {}, choosers = { "minimapLook" } },
		"buttonBag",
		{ "radial", children = {}, choosers = { "radialUse" }, button = { label = "Set up", click = function() if ns.Radial then ns.Radial.ToggleEditor() end end } },
	} },
	{ "Bags & loot", {
		{ "bagWindow", children = { "bagOrder" }, choosers = { "bagStacks", "bankStacks" } },
		"sellJunk", "auctionSell", "lootFeed", "fastLoot", "lootSummary", "upgradeToast", "lootUpgradeAlert", "lootRollGain",
		{ "autoRepair", children = { "guildRepair" } }, "crestConvert",
	} },
	{ "Groups", {
		"markerWheel",
		{ "raidCallouts", children = {}, button = { label = "Browse", click = function() if ns.RaidCallouts then ns.RaidCallouts.Toggle() end end } },
		"guildRoster",
		"defensiveReminder", "feignReminder", "potionReminder", "auraReminder", "petReminder", "stanceReminder", "shoutReminder", "brezReminder", "groupFinder",
		{ "tankRoute", children = {}, button = { label = "Routes", click = function() if ns.TankRoute then ns.TankRoute.TogglePicker() end end } },
		"rezList", "pullTimer", "fightReport",
		{ "healerFrames", children = {}, button = { label = "Set up", click = function() if ns.HealerFrames and ns.HealerFrames.Toggle then ns.HealerFrames.Toggle() end end } },
	} },
	{ "Travel", {
		{ "waypoint", children = { "waypointNavigator", "waypointSound", "waypointClear", "waypointAutoTrack", "waypointCombatFade", "waypointHideVAArrow" } },
		{ "levelPlanner", children = { "levelPin", "levelAuto" }, button = { label = "Open", click = function() if ns.LV and ns.LV.Command then ns.LV.Command("") end end } },
		"mapNotes", "mapShare", "flight", "flightTimer", "tracking", "fishing", "npcKeys", "questAll", "noTalkingHead", "jumpRelease", { "rares", children = { "rareMapPins" } }, "questMobKey",
		{ "mounts", children = {}, button = { label = "Choose", click = function() if ns.Mounts then ns.Mounts.Toggle() end end } },
	} },
	{ "Achievements", {
		{ "vachieve", children = {}, button = { label = "Open", click = function() if ns.VA and ns.VA.UI and not ns.VA.Off() then ns.VA.UI:Toggle() end end } },
	} },
}

local CHILD_LABEL = {
	unitAuras = "Buffs / debuffs", targetTarget = "Target of target", plateQuestCount = "Quest count", rareMapPins = "Skull on the map (5 min)", comboPoints = "Combo points",
	hideBars = "Hide bar art", hideMicroMenu = "Hide micro menu", barTidy = "Tidy keys & slots",
	chatSkin = "Flat look", chatShort = "Short names", chatWhisper = "Whisper alert",
	restedWatch = "Rested XP watch", guildRepair = "Guild funds first", bagOrder = "Bag order",
	levelPin = "Point the way", levelAuto = "Take & hand in quests",
	waypointNavigator = "Off-screen arrow", waypointSound = "Sounds", waypointClear = "Clear pins on arrival",
	waypointAutoTrack = "Track new pins", waypointCombatFade = "Fade in combat", waypointHideVAArrow = "Hide VAchieve's arrow",
}

-- Bags / bank: Combined (one tile per item) or Each slot.
local function stackChooser(dbKey, label, what)
	return {
		label = label, parent = "bagWindow", width = 120,
		desc = what .. ". Combined draws every stack of an item as one tile. Each slot keeps every slot as its own tile.",
		options = function()
			return {
				{ key = "combined", label = "Combined", desc = "Stacks of the same item become one tile. Using or dragging it takes from the smallest stack." },
				{ key = "slot", label = "Each slot", desc = "Every slot stays its own tile, with that slot's count on it." },
			}
		end,
		get = function() return (VaruzForeverDB and VaruzForeverDB[dbKey] == "slot") and "slot" or "combined" end,
		set = function(k)
			VaruzForeverDB[dbKey] = k == "slot" and "slot" or nil
			if ns.BagWindowRestack then ns.BagWindowRestack() end
		end,
		changed = function() return false end,
	}
end

local CHOOSERS = {
	questFont = {
		label = "Text size", parent = "questTracker", width = 90,
		desc = "How big the quest list's text is (13 is the game's size). The list grows with it.",
		options = function()
			local out = {}
			for _, n in ipairs({ 11, 12, 13, 14, 15, 16, 18, 20 }) do
				out[#out + 1] = { key = n, label = tostring(n) .. (n == 13 and " (normal)" or "") }
			end
			return out
		end,
		get = function() return ns.QuestTracker and ns.QuestTracker.GetFontSize() or 13 end,
		set = function(k) if ns.QuestTracker then ns.QuestTracker.SetFontSize(k) end end,
		changed = function() return false end,
	},
	frameStyle = {
		label = "Style", parent = "unitFrames",
		desc = "How the player, target and party frames look. Takes a reload.",
		options = function() return ns.UnitFrames and ns.UnitFrames.STYLES or {} end,
		get = function() return ns.UnitFrames and ns.UnitFrames.GetStyle() end,
		set = function(k) if ns.UnitFrames then ns.UnitFrames.SetStyle(k) end end,
		changed = function()
			local UF = ns.UnitFrames
			return UF and UF.styleAtLoad and UF.styleAtLoad ~= UF.GetStyle() or false
		end,
	},
	playerAuras = {
		label = "Your auras", parent = "unitFrames", width = 168,
		desc = "What is drawn above your own frame. Applies right away, while buffs / debuffs are on.",
		options = function() return ns.UnitFrames and ns.UnitFrames.AURA_MODES or {} end,
		get = function() return ns.UnitFrames and ns.UnitFrames.GetPlayerAuras() or "all" end,
		set = function(k) if ns.UnitFrames then ns.UnitFrames.SetPlayerAuras(k) end end,
		changed = function() return false end,
	},
	radialUse = {
		label = "Use", parent = "radial", width = 110,
		desc = "Hold uses whatever you let go of the key over. Click shows the ring only while the key is held, and a slot runs when you click it.",
		options = function()
			return {
				{ key = "hold", label = "Hold", desc = "Hold the key, move toward a slot, and let go to use it. Let go in the middle to cancel." },
				{ key = "click", label = "Click", desc = "Hold the key to show the ring. Click a slot to use it. Let go of the key to close it." },
			}
		end,
		get = function() return (VaruzForeverDB and VaruzForeverDB.radialUse == "click") and "click" or "hold" end,
		set = function(k)
			VaruzForeverDB = VaruzForeverDB or {}
			VaruzForeverDB.radialUse = k == "click" and "click" or "hold"
			if ns.Radial and ns.Radial.Apply then ns.Radial.Apply() end
		end,
		changed = function() return false end,
	},
	bagStacks = stackChooser("bagStacks", "Stacks", "Your bags"),
	bankStacks = stackChooser("bankStacks", "Bank", "The bank window"),
	minimapLook = {
		label = "Look", parent = "minimap", width = 120,
		desc = "Round, Gilded, or Square. The zone name and your local time stay under the map.",
		options = function() return ns.MinimapLook and ns.MinimapLook.LOOKS or {} end,
		get = function() return ns.MinimapLook and ns.MinimapLook.Get() or "round" end,
		set = function(k) if ns.MinimapLook then ns.MinimapLook.Set(k) end end,
		changed = function() return false end,
	},
}

local function buildOptions()
	local function visible(key)
		local f = FEATURE_BY_KEY[key]
		if not f then return false end
		if f.class and f.class ~= playerClass then return false end
		return true
	end

	local o = CreateFrame("Frame", "VaruzForeverOptions", UIParent, "BackdropTemplate")
	o:SetPoint("CENTER")
	o:SetFrameStrata("DIALOG")
	o:SetMovable(true)
	o:EnableMouse(true)
	o:RegisterForDrag("LeftButton")
	o:SetScript("OnDragStart", o.StartMoving)
	o:SetScript("OnDragStop", o.StopMovingOrSizing)
	o:SetClampedToScreen(true)
	o:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	o:SetBackdropColor(0.07, 0.07, 0.08, 0.95)
	o:SetBackdropBorderColor(PURPLE[1], PURPLE[2], PURPLE[3], 0.9)
	tinsert(UISpecialFrames, "VaruzForeverOptions") -- Escape closes it

	local title = o:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetText("Varuz Forever")
	title:SetTextColor(PURPLE[1], PURPLE[2], PURPLE[3])
	local sub = o:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	sub:SetText("Hover an option for details.")

	local close = CreateFrame("Button", nil, o, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	local cmds = CreateFrame("Button", nil, o, "UIPanelButtonTemplate")
	cmds:SetSize(108, 22)
	cmds:SetPoint("RIGHT", close, "LEFT", -4, 0)
	cmds:SetText("Commands")
	cmds:SetScript("OnClick", function() ns.ToggleCommandList() end)

	o.rows, o.choosers = {}, {}
	local host = o

	local function tooltip(owner, feat)
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
		GameTooltip:AddLine(feat.label)
		GameTooltip:AddLine(feat.desc, 1, 1, 1, true)
		local blocked = featureBlocked(feat.key)
		if blocked then GameTooltip:AddLine("Off: " .. blocked .. ".", 1, 0.4, 0.3, true) end
		if feat.reload then GameTooltip:AddLine("Turning it off fully takes a /reload.", 0.7, 0.7, 0.7, true) end
		GameTooltip:Show()
	end

	local function checkbox(feat, x, y, small, parentKey)
		local cb = CreateFrame("CheckButton", nil, host, "UICheckButtonTemplate")
		cb:SetSize(small and 20 or 24, small and 20 or 24)
		cb:SetPoint("TOPLEFT", x, small and y - 2 or y)
		cb.label = cb:CreateFontString(nil, "OVERLAY", small and "GameFontHighlightSmall" or "GameFontHighlight")
		cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
		cb.label:SetText(small and (CHILD_LABEL[feat.key] or feat.label) or feat.label)
		cb.baseLabel = cb.label:GetText()
		cb.label:SetJustifyH("LEFT")
		cb.note = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		cb.note:SetPoint("LEFT", cb.label, "RIGHT", 6, 0)
		cb.feat, cb.parentKey, cb.small = feat, parentKey, small
		cb:SetScript("OnClick", function(self)
			setFeature(feat.key, self:GetChecked())
			if feat.key == "xp" or feat.key == "hideBars" or feat.key == "hideMicroMenu" then pcall(hideBlizzardBars) end
			o:Refresh()
		end)
		cb:SetScript("OnEnter", function(self) tooltip(self, feat) end)
		cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
		o.rows[#o.rows + 1] = cb
		return cb
	end

	-- "Style  [ Gilded Slant  v ]": click for the list, hover a choice for what it looks like.
	local function chooserRow(def, x, y)
		local wide = def.width or 150
		local c = CreateFrame("Button", nil, host, "BackdropTemplate")
		c.def = def
		c.label = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		c.label:SetPoint("TOPLEFT", x + 4, y - 6)
		c.label:SetText(def.label)
		c:SetSize(wide, 20)
		c:SetPoint("LEFT", c.label, "RIGHT", 10, 0)
		c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		c:SetBackdropColor(0, 0, 0, 0.6)
		c:SetBackdropBorderColor(PURPLE[1], PURPLE[2], PURPLE[3], 0.5)
		c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		c.text:SetPoint("LEFT", 6, 0)
		c.text:SetPoint("RIGHT", -16, 0)
		c.text:SetJustifyH("LEFT")
		c.text:SetWordWrap(false)
		local arrow = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		arrow:SetPoint("RIGHT", -7, 0)
		arrow:SetText("v")
		c.note = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		c.note:SetPoint("LEFT", c, "RIGHT", 8, 0)

		local menu = CreateFrame("Frame", nil, c, "BackdropTemplate")
		menu:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -2)
		menu:SetFrameLevel(o:GetFrameLevel() + 40)
		menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		menu:SetBackdropColor(0.05, 0.05, 0.06, 0.98)
		menu:SetBackdropBorderColor(PURPLE[1], PURPLE[2], PURPLE[3], 0.8)
		menu:Hide()
		c.menu = menu
		local list = def.options()
		for i, opt in ipairs(list) do
			local b = CreateFrame("Button", nil, menu)
			b:SetSize(wide - 2, 20)
			b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
			local hl = b:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(PURPLE[1], PURPLE[2], PURPLE[3], 0.3)
			b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			b.text:SetPoint("LEFT", 6, 0)
			b.text:SetPoint("RIGHT", -4, 0)
			b.text:SetJustifyH("LEFT")
			b.text:SetWordWrap(false)
			b.text:SetText(opt.label)
			b:SetScript("OnClick", function()
				def.set(opt.key)
				menu:Hide()
				o:Refresh()
			end)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:AddLine(opt.label)
				if opt.desc then GameTooltip:AddLine(opt.desc, 1, 1, 1, true) end
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
		menu:SetSize(wide, #list * 20 + 2)
		c:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
		c:SetScript("OnHide", function() menu:Hide() end)
		c:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(def.label)
			GameTooltip:AddLine(def.desc, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		o.choosers[#o.choosers + 1] = c
	end

	-- One indented line of children, wrapping onto a new line when it would run past `right`.
	local INDENT = 26
	local function childLine(children, x, y, parentKey, right)
		local start = x + INDENT
		local cx, lines = start, 0
		for _, k in ipairs(children) do
			if visible(k) then
				lines = math.max(lines, 1)
				local cb = checkbox(FEATURE_BY_KEY[k], cx, y - (lines - 1) * ROW, true, parentKey)
				local w = 24 + math.ceil(cb.label:GetStringWidth())
				if right and cx > start and cx + w > right then
					lines = lines + 1
					cx = start
					cb:ClearAllPoints()
					cb:SetPoint("TOPLEFT", cx, y - (lines - 1) * ROW - 2)
				end
				cx = cx + w + 14
			end
		end
		return lines
	end

	local function paintTab(b, on)
		if on then
			b:SetBackdropColor(PURPLE[1], PURPLE[2], PURPLE[3], 0.45)
			b:SetBackdropBorderColor(PURPLE[1], PURPLE[2], PURPLE[3], 1)
			b.text:SetTextColor(1, 0.82, 0.2)
		else
			b:SetBackdropColor(0, 0, 0, 0.45)
			b:SetBackdropBorderColor(PURPLE[1], PURPLE[2], PURPLE[3], 0.35)
			b.text:SetTextColor(0.72, 0.72, 0.72)
		end
	end

	local pages, maxH, tabX = {}, 8, 12
	for i, cat in ipairs(CATEGORIES) do
		local tab = CreateFrame("Button", nil, o, "BackdropTemplate")
		tab:SetHeight(22)
		tab:SetFrameLevel(o:GetFrameLevel() + 8)
		tab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		tab.text:SetPoint("CENTER")
		tab.text:SetText(cat[1])
		tab:SetWidth(math.max(64, math.ceil(tab.text:GetStringWidth() + 20)))
		tab:SetPoint("TOPLEFT", o, "TOPLEFT", tabX, -46)
		tabX = tabX + tab:GetWidth() + 4
		tab:SetScript("OnClick", function() o:SelectTab(i) end)

		local page = CreateFrame("Frame", nil, o)
		page:SetPoint("TOPLEFT", 12, -76)
		page:SetWidth(COL_W)
		host = page
		local y = 0
		for _, e in ipairs(cat[2]) do
			if type(e) == "string" then
				if visible(e) then
					checkbox(FEATURE_BY_KEY[e], 0, y)
					y = y - ROW
				end
			elseif e.group then
				local name = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
				name:SetPoint("TOPLEFT", 4, y - 5)
				name:SetText(e.group)
				local lines = childLine(e.children, math.max(84, math.ceil(name:GetStringWidth()) + 14) - INDENT, y, nil, COL_W - 16)
				y = y - ROW * math.max(1, lines)
			elseif visible(e[1]) then
				checkbox(FEATURE_BY_KEY[e[1]], 0, y)
				if e.button then
					local b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
					b:SetSize(72, 20)
					b:SetPoint("TOPRIGHT", host, "TOPLEFT", COL_W - 24, y - 2)
					b:SetText(e.button.label)
					b:SetScript("OnClick", e.button.click)
				end
				y = y - ROW
				y = y - ROW * childLine(e.children or {}, 0, y, e[1], COL_W - 16)
				for _, key in ipairs(e.choosers or {}) do
					if CHOOSERS[key] then
						chooserRow(CHOOSERS[key], INDENT, y)
						y = y - ROW
					end
				end
			end
		end
		local h = math.max(8, -y + 8)
		if h > maxH then maxH = h end
		page:SetHeight(h)
		page:Hide()
		pages[i] = { name = cat[1], frame = page, tab = tab }
	end
	host = o
	o:SetSize(math.max(24 + 2 * COL_W, tabX + 12), 76 + maxH + 72)

	function o:SelectTab(index)
		if index < 1 or index > #pages then index = 1 end
		for i, p in ipairs(pages) do
			p.frame:SetShown(i == index)
			paintTab(p.tab, i == index)
		end
		for _, c in ipairs(self.choosers) do c.menu:Hide() end
		VaruzForeverDB.optionsTab = pages[index].name
	end

	-- Who else is running Varuz (Presence.lua).
	o.users = CreateFrame("Button", nil, o)
	o.users:SetPoint("BOTTOMLEFT", 12, 46)
	o.users:SetSize(420, 18)
	o.users:SetFrameLevel(o:GetFrameLevel() + 20)
	o.usersLabel = o.users:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	o.usersLabel:SetPoint("LEFT", 2, 0)
	o.usersLabel:SetTextColor(1, 0.82, 0.2)
	local usersHl = o.users:CreateTexture(nil, "HIGHLIGHT")
	usersHl:SetAllPoints()
	usersHl:SetColorTexture(1, 0.82, 0.2, 0.12)
	o.users:SetScript("OnClick", function()
		if ns.VaruzPresence and ns.VaruzPresence.IsWatcher() then ns.VaruzPresence.ToggleList() end
	end)

	-- Bottom: addons some features step aside for.
	o.addonLine = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	o.addonLine:SetPoint("BOTTOMLEFT", 14, 22)
	o.addonLine:SetJustifyH("LEFT")
	local hover = CreateFrame("Frame", nil, o)
	hover:SetPoint("TOPLEFT", o.addonLine, "TOPLEFT", -2, 2)
	hover:SetPoint("BOTTOMRIGHT", o.addonLine, "BOTTOMRIGHT", 2, -2)
	hover:EnableMouse(true)
	hover:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Addons Varuz steps aside for")
		for _, a in ipairs(ns.ADDONS) do
			local on = ns.addonState(a.name) == "on"
			GameTooltip:AddDoubleLine(a.title, on and "Loaded" or "Not loaded", 1, 1, 1, on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
			GameTooltip:AddLine(a.used, 0.7, 0.7, 0.7, true)
		end
		GameTooltip:Show()
	end)
	hover:SetScript("OnLeave", function() GameTooltip:Hide() end)

	local reload = CreateFrame("Button", nil, o, "UIPanelButtonTemplate")
	reload:SetSize(110, 22)
	reload:SetPoint("BOTTOMRIGHT", -12, 12)
	reload:SetText("Reload UI")
	reload:SetScript("OnClick", function() ReloadUI() end)
	o.reload = reload
	o.reloadHint = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	o.reloadHint:SetPoint("RIGHT", reload, "LEFT", -8, 0)
	o.reloadHint:SetText("Some changes need a reload")

	function o:Refresh()
		local needReload = false
		for _, cb in ipairs(self.rows) do
			local feat = cb.feat
			local blocked = featureBlocked(feat.key)
			local parentOff = cb.parentKey and not featureWanted(cb.parentKey)
			local changed = feat.reload and self.startState[feat.key] ~= featureWanted(feat.key)
			needReload = needReload or changed
			if blocked then
				cb:SetChecked(false)
				cb:Disable()
				cb.label:SetTextColor(0.5, 0.5, 0.5)
				cb.note:SetText("|cffff6650" .. blocked .. "|r")
			else
				cb:SetChecked(featureWanted(feat.key))
				if parentOff then cb:Disable() else cb:Enable() end
				local v = parentOff and 0.5 or 1
				cb.label:SetTextColor(v, v, v)
				if cb.small then
					cb.label:SetText(changed and ("|cffffd200" .. cb.baseLabel .. "*|r") or cb.baseLabel)
					cb.note:SetText("")
				else
					cb.note:SetText(changed and "|cffffd200reload to apply|r" or "")
				end
			end
		end
		for _, c in ipairs(self.choosers) do
			local cur, label = c.def.get(), nil
			for _, opt in ipairs(c.def.options()) do if opt.key == cur then label = opt.label end end
			c.text:SetText(label or "-")
			local live = not c.def.parent or F(c.def.parent)
			if live then c:Enable() else c:Disable() c.menu:Hide() end
			local v = live and 1 or 0.5
			c.label:SetTextColor(v, v, v)
			c:SetAlpha(live and 1 or 0.5)
			local changed = c.def.changed()
			needReload = needReload or changed
			c.note:SetText(changed and "|cffffd200reload to apply|r" or "")
		end
		self.reload:SetShown(needReload)
		self.reloadHint:SetShown(needReload)
		local parts = {}
		for _, a in ipairs(ns.ADDONS) do
			parts[#parts + 1] = (ns.addonState(a.name) == "on" and "|cffffd100" or "|cff999999") .. a.title .. "|r"
		end
		self.addonLine:SetText("Steps aside for:  " .. table.concat(parts, "  "))
		if ns.VaruzPresence then
			self.usersLabel:SetText(ns.VaruzPresence.Line())
			local watch = ns.VaruzPresence.IsWatcher()
			self.users:EnableMouse(watch)
		else
			self.usersLabel:SetText("")
		end
	end
	o:SetScript("OnShow", function(self) self:Refresh() end)
	local openTab = 1
	for i, p in ipairs(pages) do
		if p.name == VaruzForeverDB.optionsTab then openTab = i end
	end
	o:SelectTab(openTab)
	o:Hide()
	return o
end

-- What each reload-only feature was when the UI loaded.
local startState = {}
local startStateEvents = CreateFrame("Frame")
startStateEvents:RegisterEvent("PLAYER_LOGIN")
startStateEvents:SetScript("OnEvent", function()
	for _, f in ipairs(FEATURES) do startState[f.key] = featureWanted(f.key) end
end)

local function toggleOptions()
	if InCombatLockdown() then print(P .. "the options window opens after the fight") return end
	VaruzForeverDB = VaruzForeverDB or {}
	if not options then
		options = buildOptions()
		options.startState = startState
	end
	options:SetShown(not options:IsShown())
end
ns.ToggleOptions = toggleOptions

-- The game's addon menu (the button by the minimap clock): Varuz Forever's
-- entry opens the options. Named in the .toc (AddonCompartmentFunc).
function VaruzForever_OnCompartmentClick(_, button)
	if button == "RightButton" and ns.Radial then ns.Radial.ToggleEditor() return end
	toggleOptions()
end
function VaruzForever_OnCompartmentEnter(_, frame)
	GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
	GameTooltip:AddLine("Varuz Forever")
	GameTooltip:AddLine("Click: options", 1, 1, 1)
	GameTooltip:AddLine("Right-click: set up the radial ring", 1, 1, 1)
	GameTooltip:Show()
end
function VaruzForever_OnCompartmentLeave() GameTooltip:Hide() end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
ns.VaruzCommands = {
	{ cmd = "/varuz", about = "Open the options window: turn features on or off." },
	{ cmd = "/varuz help", about = "Print this list in chat." },
	{ cmd = "/varuz unlock", about = "Unlock the player, target, party and raid frames so you can drag them." },
	{ cmd = "/varuz lock", about = "Lock those frames in place. Combat locks them too." },
	{ cmd = "/varuz resetframes", about = "Put the unit frames back in their default spots." },
	{ cmd = "/varuz resetxp", about = "Move the XP readout back to the top of the screen." },
	{ cmd = "/varuz rested", about = "Every character's rested XP, resting or not, and how long until it's full." },
	{ cmd = "/varuz bank", about = "Open the bank from your last visit. At a banker this opens the real bank. Your bags stay open." },
	{ cmd = "/varuz waypoint", about = "Waypoint marker size and label distance: /varuz waypoint scale 1.2, /varuz waypoint near 60. /way x y [name] sets a map pin." },
	{ cmd = "/varuz perf", about = "Which part of Varuz Forever was slowest since login (for stutter reports). /varuz perf reset clears it; /varuz perf deep times every part (for a stutter Varuz can't name)." },
	{ cmd = "/varuz errors", about = "Show the last Lua errors from any addon, even with error pop-ups turned off." },
	{ cmd = "/varuz groups", about = "Open the group finder with the Best groups panel. /varuz groups reset puts the panel back beside the finder." },
	{ cmd = "/varuz loot", about = "Loot summary: what the last boss or chest dropped, who got it, every roll, and who it's an upgrade for. /varuz loot demo shows made-up drops." },
	{ cmd = "/lp", about = "Level planner: show or hide the best next quests by XP per minute, and the arrow. /lp arrow, compare, data, unskip, reset, help (same as /varuz level)." },
	{ cmd = "/varuz heal", about = "Healer frames: set each click per spec, size, spot and raid order. /varuz heal test 5 | 20 | 40 previews them; /varuz heal unlock to drag, lock when done." },
	{ cmd = "/varuz report", about = "Fight report: the last boss or key graded, player by player. /varuz trends shows how you and the team are doing over time." },
	{ cmd = "/varuz night", about = "Tonight's raid or dungeon night at a glance: every boss, pulls, deaths, you pull by pull. Click a boss for its wipe review: what killed you, who died first, what to fix." },
	{ cmd = "/varuz rc", about = "Raid callouts: every callout by raid, dungeon and boss, with a Test button. /rc turns them on or off." },
	{ cmd = "/pull <seconds>", about = "Pull timer for the group; works with DBM and BigWigs. /pull is 10 seconds, /pull 0 cancels." },
	{ cmd = "/break <minutes>", about = "Break timer for the group; works with DBM and BigWigs. /break 0 cancels." },
	{ cmd = "/varuz route", about = "Tank routes: pick or paste a Mythic Dungeon Tools route for each dungeon. /varuz route show, hide, next, back, reset (the panel's spot)." },
	{ cmd = "/varuz route look <dungeon>", about = "Look through a dungeon's tank route from anywhere, with Next and Back. Part of the name is enough: /varuz route look kings." },
	{ cmd = "/varuz route test", about = "What the game let addons read in your last recorded Mythic+ key. /varuz route start and stop turn the recording on and off." },
	{ cmd = "/varuz ring", about = "Set up the radial ring: drag spells, mounts, macros and items onto it." },
	{ cmd = "/varuz minimapreset", about = "Put the minimap back in the top-right corner." },
	{ cmd = "/varuz minimapdebug", about = "Where the minimap and its cluster are, and the saved spot." },
	{ cmd = "/varuz mapnotes", about = "How many map markers you have. Alt-click the map to add one." },
	{ cmd = "/varuz mapnotes clear", about = "Remove every marker on the map you have open." },
	{ cmd = "/varuz bossdebug", about = "Target a mob: what the game tells addons about it." },
	{ cmd = "/varuz markdebug", about = "What the game says about your target's raid marker." },
	{ cmd = "/varuz wheeldebug", about = "Whether the marker wheel's macro lines ran." },
	{ cmd = "/varuz gear [aoe | st | equip [st|aoe] | auto on|off | loadout st|aoe|clear | reset | weight <stat> <n>]", about = "GearAdvisor: your best single-target and AoE sets from what you carry, what to keep, and Apply buttons for the gems and enchants in your bags (Beast Mastery Hunter, Frost Mage, Havoc Demon Hunter, Holy Priest, all three Warrior specs, Retribution and Protection Paladin, and all three Death Knight specs)." },
	{ cmd = "/varuz flighttimer [reset]", about = "What the flight timer knows; reset puts its panel back in the middle." },
	{ cmd = "/varuz questheight <pixels>", about = "The tallest the quest list gets before it scrolls. 0 goes to the bottom of the screen." },
	{ cmd = "/varuz resetquests", about = "Put the quest list back in its default spot." },
	{ cmd = "/va", about = "VAchieve: open the achievement route. /va help lists its commands (/za still works)." },
}

ns.ToggleCommandList = function()
	local w = ns.commandWindow
	if w then
		w:SetShown(not w:IsShown())
		if w:IsShown() then w:Raise() end
		return
	end
	local GOLD = { 1, 0.82, 0.2 }
	local CROW = 46
	w = CreateFrame("Frame", "VaruzForeverCommands", UIParent, "BackdropTemplate")
	ns.commandWindow = w
	w:SetSize(540, 520)
	w:SetPoint("CENTER", 40, 0)
	w:SetFrameStrata("DIALOG")
	w:SetFrameLevel(50)
	w:SetMovable(true)
	w:EnableMouse(true)
	w:RegisterForDrag("LeftButton")
	w:SetScript("OnDragStart", w.StartMoving)
	w:SetScript("OnDragStop", w.StopMovingOrSizing)
	w:SetClampedToScreen(true)
	w:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	w:SetBackdropColor(0.07, 0.07, 0.08, 0.97)
	w:SetBackdropBorderColor(PURPLE[1], PURPLE[2], PURPLE[3], 0.9)
	tinsert(UISpecialFrames, "VaruzForeverCommands")
	local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetText("Varuz commands")
	title:SetTextColor(PURPLE[1], PURPLE[2], PURPLE[3])
	local sub = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
	sub:SetText("Ctrl-click a line to put it in the chat box.")
	local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	local scroll = CreateFrame("ScrollFrame", nil, w, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -48)
	scroll:SetPoint("BOTTOMRIGHT", -30, 14)
	local content = CreateFrame("Frame", nil, scroll)
	local list = ns.VaruzCommands
	local width = 480
	content:SetSize(width, #list * CROW)
	scroll:SetScrollChild(content)
	for i, c in ipairs(list) do
		local b = CreateFrame("Button", nil, content)
		b:SetSize(width, CROW - 4)
		b:SetPoint("TOPLEFT", 4, -((i - 1) * CROW))
		b:RegisterForClicks("AnyUp")
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(PURPLE[1], PURPLE[2], PURPLE[3], 0.16)
		local cmd = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		cmd:SetPoint("TOPLEFT", 8, -4)
		cmd:SetText(c.cmd)
		cmd:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		local about = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		about:SetPoint("TOPLEFT", cmd, "BOTTOMLEFT", 0, -1)
		about:SetPoint("RIGHT", b, "RIGHT", -8, 0)
		about:SetJustifyH("LEFT")
		about:SetText(c.about)
		about:SetTextColor(0.82, 0.82, 0.82)
		b:SetScript("OnClick", function()
			if IsControlKeyDown() and ChatFrame_OpenChat then ChatFrame_OpenChat(c.paste or c.cmd) end
		end)
	end
	w:Show()
end

SLASH_VARUZFOREVER1 = "/varuz"
SLASH_VARUZFOREVER2 = "/vf"
SlashCmdList.VARUZFOREVER = function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "" or msg == "options" or msg == "config" then
		toggleOptions()
	elseif (msg == "unlock" or msg == "lock" or msg == "resetframes") and ns.UnitFrames then
		ns.UnitFrames.Command(msg)
	elseif msg == "resetxp" then
		VaruzForeverDB.xpPos = nil
		if ns.PlaceXP then ns.PlaceXP() end
		print(P .. "XP display moved back to the top of the screen")
	elseif msg:match("^gear") then
		if ns.GearCommand then ns.GearCommand(msg:match("^gear%s*(.*)$")) end
	elseif msg:match("^waypoint") then
		if ns.Waypoint then ns.Waypoint.Command(msg:match("^waypoint%s*(.*)$")) end
	elseif msg == "level" or msg:match("^level ") then
		if ns.LV and ns.LV.Command then ns.LV.Command(msg:match("^level%s+(%S+)") or "") end
	elseif msg == "groups" or msg == "groups reset" then
		if ns.GroupFinder and ns.GroupFinder.Command then ns.GroupFinder.Command(msg == "groups reset") end
	elseif msg:match("^flighttimer") then
		if ns.FlightTimerCommand then ns.FlightTimerCommand(msg:match("^flighttimer%s+(%S+)")) end
	elseif msg:match("^questheight") then
		if ns.QuestTracker and ns.QuestTracker.SetMaxHeight then ns.QuestTracker.SetMaxHeight(tonumber(msg:match("^questheight%s+(%d+)"))) end
	elseif msg == "resetquests" and ns.QuestTracker then
		ns.QuestTracker.ResetPosition()
	elseif msg == "bank" then
		if ns.OpenBankWindow then ns.OpenBankWindow() end
	elseif msg == "rested" then
		if ns.RestedReport then ns.RestedReport() end
	elseif msg == "perf" or msg == "perf reset" or msg == "perf deep" then
		if ns.Perf then ns.Perf.Command(msg:match("^perf%s+(%S+)")) end
	elseif msg == "errors" then
		if #recentErrors == 0 then
			print(P .. "no Lua errors since the last /reload")
		else
			print(P .. "last " .. #recentErrors .. " Lua errors (newest last):")
			for _, e in ipairs(recentErrors) do
				print(("  |cffff6650%s%s|r %s"):format(e.at, e.count > 1 and (" x" .. e.count) or "", e.text))
			end
		end
	elseif msg == "remind" or msg:match("^remind ") then
		if ns.Reminders then ns.Reminders.Command(msg:match("^remind%s+(.+)$")) end
	elseif msg == "report" or msg == "trends" or msg == "night" or msg == "wipes" or msg == "report demo" then
		if msg == "wipes" then msg = "night" end
		if ns.FightReport then ns.FightReport.Command(msg == "report demo" and "demo" or msg) end
	elseif msg == "heal" or msg:match("^heal ") then
		if ns.HealerFrames and ns.HealerFrames.Command then ns.HealerFrames.Command(msg:match("^heal%s+(.+)$")) end
	elseif msg == "loot" or msg == "loot demo" then
		if ns.LootSummary then ns.LootSummary.Command(msg == "loot demo" and "demo" or nil) end
	elseif msg == "rc" or msg == "callouts" then
		if ns.RaidCallouts then ns.RaidCallouts.Toggle() end
	elseif msg == "route" or msg:match("^route ") then
		if ns.TankRoute then ns.TankRoute.Command(msg:match("^route%s+(.+)$")) end
	elseif msg == "ring" then
		if ns.Radial then ns.Radial.ToggleEditor() end
	elseif msg == "minimapreset" then
		if ns.MinimapReset then ns.MinimapReset() end
	elseif msg == "minimapdebug" then
		if ns.MinimapDebug then ns.MinimapDebug() end
	elseif msg == "mapnotes" or msg == "mapnotes clear" then
		if ns.MapNotesCommand then ns.MapNotesCommand(msg:match("^mapnotes%s+(%S+)")) end
	elseif msg == "bossdebug" then
		if ns.BossDebug then ns.BossDebug() end
	elseif msg == "markdebug" then
		if ns.MarkDebug then ns.MarkDebug() end
	elseif msg == "wheeldebug" and ns.MarkerWheel then
		ns.MarkerWheel.ToggleDebug()
	else
		if msg ~= "help" then print(P .. "unknown command \"" .. msg .. "\"") end
		print(P .. "commands:")
		for _, c in ipairs(ns.VaruzCommands) do
			print(("  |cffffd200%s|r - %s"):format(c.cmd, c.about))
		end
		print("  Keybinds (fishing, target markers, world markers, random mount, buttons at cursor): Options > Keybindings > Varuz Forever")
	end
end
