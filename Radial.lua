-- Varuz_Forever: a radial ring of your own spells, macros and items.
--   Hold (the usual way): hold the ring key, move toward a slot, let go to use
--   it. Let go near the middle to cancel. Click (Use, in /varuz): hold the key
--   to show the ring, click a slot to use it, and let go of the key to close it.
--   Set the key in Options > Keybindings > Varuz Forever > "Radial ring (hold)".
--   /varuz ring (or the Set up button in /varuz) opens the setup window: drag a
--   spell, macro or item onto a slot, right-click a slot to empty it.
--   A "random hearthstone" slot is on every ring to start with: it uses one of
--   your hearthstone toys, a different one after each use.
--   Each character has its own ring. The key can be the same on all of them.
--
-- Casting has to come from a secure click, so the key is a secure action
-- button. Its press opens the ring at the cursor; its release works out the
-- slot from where the mouse went (the secure code can read that) and casts it
-- on the release ("typerelease", the same thing the world marker squares use).
-- The icons and the highlight are a plain frame inside the ring, so they can
-- be drawn during a fight. The slots themselves only change out of combat.

local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("Radial") -- timed under /varuz perf deep

local P = ns.P or "|cffb059ffVaruz|r: "
local MAX = 12
local ICON = 38
local DEAD = 22 -- let go closer than this to the middle: nothing happens
local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"

local function on() return ns.F("radial") end
-- Each character has its own ring: VaruzForeverDB.radialByChar["Name-Realm"].
-- The ring from before this was one ring for every character
-- (VaruzForeverDB.radial). It goes to the first character that knows all of its
-- spells, and is then removed, so a warrior never gets the hunter's ring.
local function charKey()
	local name = UnitName("player")
	local realm = GetRealmName and GetRealmName()
	if ns.isSecret(name) or type(name) ~= "string" or name == "" then return nil end
	if ns.isSecret(realm) or type(realm) ~= "string" then realm = "" end
	return name .. "-" .. realm
end

local function knowsSpell(id)
	if type(id) ~= "number" then return false end
	for _, f in ipairs({ IsPlayerSpell, IsSpellKnown, C_SpellBook and C_SpellBook.IsSpellKnown }) do
		if f then
			local v = ns.safe(f, id)
			if v and not ns.isSecret(v) then return true end
		end
	end
	return false
end

local fallback = { slots = {} } -- (before the character's name is known)
local function db()
	VaruzForeverDB = VaruzForeverDB or {}
	local key = charKey()
	if not key then return fallback end
	VaruzForeverDB.radialByChar = VaruzForeverDB.radialByChar or {}
	local mine = VaruzForeverDB.radialByChar[key]
	if not mine then
		mine = { slots = {} }
		VaruzForeverDB.radialByChar[key] = mine
	end
	mine.slots = mine.slots or {}
	-- Every ring starts with a random hearthstone, once: removing it sticks.
	if not mine.hearthAdded then
		mine.hearthAdded = true
		local has = false
		for _, s in ipairs(mine.slots) do if s.kind == "hearth" then has = true end end
		if not has and #mine.slots < MAX then mine.slots[#mine.slots + 1] = { kind = "hearth" } end
	end
	-- Still empty: take the old shared ring if its spells are this character's.
	-- (Asked again later too, in case the spellbook wasn't loaded the first time.)
	local old = VaruzForeverDB.radial
	local onlyHearth = #mine.slots == 0 or (#mine.slots == 1 and mine.slots[1].kind == "hearth")
	if onlyHearth and type(old) == "table" and type(old.slots) == "table" and #old.slots > 0 then
		local fits = true
		for _, s in ipairs(old.slots) do
			if s.kind == "spell" and not knowsSpell(s.id) then fits = false break end
		end
		if fits then
			local had = mine.slots[1]
			mine.slots = old.slots
			if had and #mine.slots < MAX then mine.slots[#mine.slots + 1] = had end
			VaruzForeverDB.radial = nil
		end
	end
	return mine
end
local function slots() return db().slots end

local function radiusFor(n) return math.max(76, math.floor(n * (ICON + 8) / (2 * math.pi) + 0.5)) end

-- Slot i of n: clockwise from the top. Returns a unit vector (x right, y up).
local function dir(i, n)
	local a = (i - 1) / n * 2 * math.pi
	return math.sin(a), math.cos(a)
end

---------------------------------------------------------------------------
-- What a slot holds: { kind = "spell", id, name } | { kind = "macro", name } | { kind = "item", id }
---------------------------------------------------------------------------
local function spellName(id)
	if C_Spell and C_Spell.GetSpellName then
		local n = ns.safe(C_Spell.GetSpellName, id)
		if type(n) == "string" then return n end
	end
	if GetSpellInfo then
		local n = ns.safe(GetSpellInfo, id)
		if type(n) == "string" then return n end
	end
end

-- A "hearth" slot: a random hearthstone toy you own, picked again after each
-- use. The plain Hearthstone stands in when you own none of the toys.
-- (Secure attributes only change out of combat, so the pick changes then.)
local HEARTH_ITEM = 6948
local HEARTH_TOYS = {
	54452, 64488, 93672, 142542, 162973, 163045, 165669, 165670, 165802, 166746,
	166747, 168907, 172179, 180290, 182773, 183716, 184353, 188952, 190196, 190237,
	193588, 200630, 206195, 208704, 209035, 210455, 212337, 228940, 235016, 236687,
	245970, 246565,
}
local hearthPick -- the toy's item id, or nil: use the plain Hearthstone
local function ownedHearths()
	local list = {}
	if not (PlayerHasToy and C_ToyBox) then return list end
	for _, id in ipairs(HEARTH_TOYS) do
		local has = ns.safe(PlayerHasToy, id)
		local usable = C_ToyBox.IsToyUsable and ns.safe(C_ToyBox.IsToyUsable, id)
		if has and not ns.isSecret(has) and usable ~= false and not ns.isSecret(usable) then list[#list + 1] = id end
	end
	return list
end
local function rollHearth()
	local list = ownedHearths()
	if #list == 0 then hearthPick = nil return end
	if #list > 1 and hearthPick then -- never the same one twice in a row
		for i, id in ipairs(list) do if id == hearthPick then table.remove(list, i) break end end
	end
	hearthPick = list[math.random(#list)]
end
local function hearthValid()
	if not hearthPick then return #ownedHearths() == 0 end
	local has = PlayerHasToy and ns.safe(PlayerHasToy, hearthPick)
	return has and not ns.isSecret(has)
end
local function hearthItem() return hearthPick or HEARTH_ITEM end

local function iconOf(s)
	if not s then return nil end
	if s.kind == "hearth" then s = { kind = "item", id = hearthItem() } end
	local tex
	if s.kind == "spell" then
		tex = (C_Spell and C_Spell.GetSpellTexture and ns.safe(C_Spell.GetSpellTexture, s.id or s.name))
			or (GetSpellTexture and ns.safe(GetSpellTexture, s.id or s.name))
	elseif s.kind == "macro" then
		local _, t = ns.safe(GetMacroInfo, s.name)
		tex = t
	elseif s.kind == "item" then
		tex = (C_Item and C_Item.GetItemIconByID and ns.safe(C_Item.GetItemIconByID, s.id))
			or (GetItemIcon and ns.safe(GetItemIcon, s.id))
	end
	if ns.isSecret(tex) then return QMARK end
	return tex or QMARK
end

local function labelOf(s)
	if not s then return "" end
	if s.kind == "spell" then return s.name or spellName(s.id) or ("Spell " .. tostring(s.id)) end
	if s.kind == "macro" then return s.name or "Macro" end
	if s.kind == "hearth" then
		local n = hearthPick and C_ToyBox and C_ToyBox.GetToyInfo and select(2, ns.safe(C_ToyBox.GetToyInfo, hearthPick))
		return "Random hearthstone" .. ((type(n) == "string" and not ns.isSecret(n)) and (" (" .. n .. ")") or "")
	end
	if s.kind == "item" then
		local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
		local n = getInfo and ns.safe(getInfo, s.id)
		return type(n) == "string" and n or ("Item " .. tostring(s.id))
	end
	return ""
end

-- Where an item sits, and the game's own bag button for that slot.
-- A right click on that button uses it. For a bandage, that heals whoever you
-- have selected. A left click only picks the item up.
local function containerButtonForItem(itemID)
	if type(itemID) ~= "number" or not C_Container or not C_Container.GetContainerNumSlots then return nil end
	local last = NUM_BAG_SLOTS or 4
	for bag = 0, last do
		local n = C_Container.GetContainerNumSlots(bag) or 0
		for slot = 1, n do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = type(info) == "table" and info.itemID or nil
			if not ns.isSecret(id) and id == itemID then
				local btn = _G["ContainerFrame" .. (bag + 1) .. "Item" .. slot]
				if btn and btn.Click then return btn, bag, slot end
				return nil, bag, slot
			end
		end
	end
end

local function isBandage(id)
	if type(id) ~= "number" then return false end
	local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	local classID, subID, subType
	if getInstant then
		local _, _, st, _, _, cid, sid = ns.safe(getInstant, id)
		if not ns.isSecret(cid) then classID = cid end
		if not ns.isSecret(sid) then subID = sid end
		if type(st) == "string" and not ns.isSecret(st) then subType = st:lower() end
	end
	if classID == 0 and subID == 7 then return true end
	if subType and subType:find("bandage", 1, true) then return true end
	local getName = (C_Item and C_Item.GetItemName) or GetItemInfo
	local name = getName and ns.safe(getName, id)
	if type(name) == "string" and not ns.isSecret(name) and name:lower():find("bandage", 1, true) then return true end
	local _, bag, slot = containerButtonForItem(id)
	if type(bag) ~= "number" or type(slot) ~= "number" or not C_Container or not C_Container.GetContainerItemInfo then return false end
	local info = C_Container.GetContainerItemInfo(bag, slot)
	local link = type(info) == "table" and info.hyperlink
	if type(link) ~= "string" or ns.isSecret(link) then return false end
	local fromLink = link:match("%[(.-)%]")
	return fromLink and fromLink:lower():find("bandage", 1, true) and true or false
end

-- Backpack, the four bags, and the profession bag. Bandages land in that last
-- one, and it has no ContainerFrame button. A bag right-click still heals your
-- target from there, through a secure "bag slot" use on the right button.
local function plainCount(v)
	if v == nil or ns.isSecret(v) or type(v) ~= "number" then return 0 end
	return v
end
local function itemBags()
	local list, seen = {}, {}
	local function add(bag)
		if type(bag) ~= "number" or seen[bag] then return end
		seen[bag] = true
		list[#list + 1] = bag
	end
	for bag = 0, (NUM_BAG_SLOTS or 4) do add(bag) end
	if Enum and Enum.BagIndex then add(Enum.BagIndex.ReagentBag) end
	add(REAGENTBAG_CONTAINER)
	add(5)
	return list
end
local function findItemSlot(itemID)
	if type(itemID) ~= "number" or not C_Container or not C_Container.GetContainerNumSlots then return end
	for _, bag in ipairs(itemBags()) do
		local n = plainCount(C_Container.GetContainerNumSlots(bag))
		for slot = 1, n do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if type(info) == "table" then
				local id = info.itemID
				if not ns.isSecret(id) and tonumber(id) == itemID then return bag, slot end
			end
		end
	end
end
-- "bag slot", the same text the bag's right-click uses. The ring key has to be
-- the right button too: a left-button press bandages you.
local function bandageWhere(itemID)
	local bag, slot = findItemSlot(itemID)
	if type(bag) ~= "number" or type(slot) ~= "number" then return end
	return bag .. " " .. slot, "bag " .. bag .. " slot " .. slot
end

-- A toy you own that isn't in your bags (a toy dragged from the Toy Box, a
-- wormhole generator): it is used, and read, through the toy box.
local function ownedToy(itemID)
	if type(itemID) ~= "number" or not PlayerHasToy then return false end
	local has = ns.safe(PlayerHasToy, itemID)
	if has ~= true then return false end
	local count = (C_Item and C_Item.GetItemCount) or GetItemCount
	local n = count and ns.safe(count, itemID)
	return not (type(n) == "number" and not ns.isSecret(n) and n > 0)
end

-- The secure action for a slot: button type and the value its attribute takes.
local function actionOf(s)
	if s.kind == "spell" then return "spell", s.name or spellName(s.id) or s.id end
	if s.kind == "macro" then return "macro", s.name end
	if s.kind == "item" then
		if ownedToy(s.id) then return "toy", s.id end
		return "item", "item:" .. tostring(s.id)
	end
	if s.kind == "hearth" then
		if hearthPick then return "toy", hearthPick end
		return "item", "item:" .. HEARTH_ITEM
	end
end

-- Whatever is on the cursor, as a slot. nil and a reason when it can't go in one.
local function slotFromCursor()
	local kind, a, b, c = GetCursorInfo()
	if not kind then return nil end
	if kind == "spell" then
		local id = type(c) == "number" and c or nil
		if not id and GetSpellBookItemInfo then
			local _, sid = ns.safe(GetSpellBookItemInfo, a, b)
			id = type(sid) == "number" and sid or nil
		end
		if not id then return nil, "couldn't read that spell" end
		return { kind = "spell", id = id, name = spellName(id) }
	elseif kind == "macro" then
		local name = ns.safe(GetMacroInfo, a)
		if type(name) ~= "string" then return nil, "couldn't read that macro" end
		return { kind = "macro", name = name }
	elseif kind == "item" then
		if type(a) ~= "number" then return nil, "couldn't read that item" end
		return { kind = "item", id = a }
	elseif kind == "mount" and C_MountJournal then
		-- a mount from the Mount Journal: its summon spell
		local sid
		if C_MountJournal.GetMountInfoByID and type(a) == "number" then sid = select(2, ns.safe(C_MountJournal.GetMountInfoByID, a)) end
		if type(sid) ~= "number" and C_MountJournal.GetDisplayedMountInfo and type(b) == "number" then
			sid = select(2, ns.safe(C_MountJournal.GetDisplayedMountInfo, b))
		end
		if type(sid) ~= "number" or ns.isSecret(sid) then return nil, "couldn't read that mount" end
		return { kind = "spell", id = sid, name = spellName(sid) }
	end
	return nil, "only spells, mounts, macros and items go on the ring"
end

---------------------------------------------------------------------------
-- The ring: a protected frame the key shows at the cursor, with a plain
-- frame inside it for the icons.
---------------------------------------------------------------------------
local ring = CreateFrame("Frame", "VaruzForeverRadialRing", UIParent, "SecureHandlerBaseTemplate")
ring:SetSize(2, 2)
ring:SetFrameStrata("DIALOG")
ring:SetPoint("CENTER")
ring:EnableMouse(false)
ring:Hide()

local look = CreateFrame("Frame", nil, ring)
look:SetPoint("CENTER")
look:SetSize(2 * (radiusFor(MAX) + ICON), 2 * (radiusFor(MAX) + ICON))

-- Everything round is a plain square texture cut by this circle.
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function circle(tex, owner)
	local m = owner:CreateMaskTexture()
	m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m:SetAllPoints(tex)
	tex:AddMaskTexture(m)
	return m
end
local function disc(owner, layer, sub)
	local t = owner:CreateTexture(nil, layer, nil, sub)
	t:SetTexture("Interface\\Buttons\\WHITE8X8")
	circle(t, owner)
	return t
end

local function classColor()
	local _, class = UnitClass("player")
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return 0.69, 0.35, 1
end

-- The backdrop: a faint disc in your class color under the icons, a darker
-- hub in the middle (let go there to cancel).
look.track = disc(look, "BACKGROUND", 0)
look.track:SetPoint("CENTER")
look.trackEdge = disc(look, "BACKGROUND", -1)
look.trackEdge:SetPoint("CENTER")
look.hub = disc(look, "BACKGROUND", 2)
look.hub:SetPoint("CENTER")
look.hub:SetSize(DEAD * 2, DEAD * 2)
look.hubEdge = disc(look, "BACKGROUND", 1)
look.hubEdge:SetPoint("CENTER")
look.hubEdge:SetSize(DEAD * 2 + 4, DEAD * 2 + 4)

-- From the middle toward the slot you're aiming at.
if look.CreateLine then
	look.pointer = look:CreateLine(nil, "BORDER")
	look.pointer:SetThickness(3)
	look.pointer:SetColorTexture(1, 0.82, 0.25, 0.7)
	look.pointer:SetStartPoint("CENTER", look, 0, 0)
	look.pointer:SetEndPoint("CENTER", look, 0, 0)
	look.pointer:Hide()
end

look.name = look:CreateFontString(nil, "OVERLAY")
if not look.name:SetFont("Fonts\\ARIALN.TTF", 13, "OUTLINE") then look.name:SetFontObject("GameFontNormal") end
look.name:SetPoint("CENTER")
look.name:SetTextColor(1, 0.84, 0.35)
-- The name sits on a dark label under the ring, not in the middle: a long
-- name ("Mithril Head Trout") ran over the icons beside it.
look.nameBg = look:CreateTexture(nil, "BORDER")
look.nameBg:SetColorTexture(0, 0, 0, 0.75)
look.nameBg:SetPoint("TOPLEFT", look.name, "TOPLEFT", -6, 3)
look.nameBg:SetPoint("BOTTOMRIGHT", look.name, "BOTTOMRIGHT", 6, -3)
look.nameBg:Hide()

local function paintBackdrop(r)
	local cr, cg, cb = classColor()
	local size = 2 * (r + ICON * 0.8)
	look.track:SetSize(size, size)
	look.track:SetVertexColor(cr, cg, cb, 0.16)
	look.trackEdge:SetSize(size + 4, size + 4)
	look.trackEdge:SetVertexColor(cr, cg, cb, 0.35)
	look.hub:SetVertexColor(0, 0, 0, 0.75)
	look.hubEdge:SetVertexColor(cr, cg, cb, 0.5)
end

local function clickMode()
	return VaruzForeverDB and VaruzForeverDB.radialUse == "click"
end

local icons = {}
local function iconFrame(i)
	if icons[i] then return icons[i] end
	local f = CreateFrame("Frame", nil, look)
	f:SetSize(ICON, ICON)
	-- Soft glow behind the slot you're aiming at.
	f.glow = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	f.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	f.glow:SetBlendMode("ADD")
	f.glow:SetPoint("CENTER")
	f.glow:SetSize(ICON * 2.1, ICON * 2.1)
	f.glow:SetVertexColor(1, 0.8, 0.3)
	f.glow:Hide()
	-- Round icon on a round border.
	f.border = disc(f, "BACKGROUND", 0)
	f.border:SetPoint("TOPLEFT", -3, 3)
	f.border:SetPoint("BOTTOMRIGHT", 3, -3)
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetAllPoints()
	f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	circle(f.tex, f)
	-- Cooldown: the clock sweep with the seconds left, drawn by the game.
	f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cd:SetAllPoints()
	f.cd:EnableMouse(false)
	if f.cd.SetMouseClickEnabled then f.cd:SetMouseClickEnabled(false) end
	if f.cd.SetSwipeTexture then pcall(f.cd.SetSwipeTexture, f.cd, CIRCLE) end
	if f.cd.SetUseCircularEdge then pcall(f.cd.SetUseCircularEdge, f.cd, true) end
	if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(false) end
	if f.cd.SetDrawEdge then f.cd:SetDrawEdge(false) end
	-- How many you have (food, drink, potions...), above the cooldown sweep.
	local over = CreateFrame("Frame", nil, f)
	over:SetAllPoints()
	over:EnableMouse(false)
	over:SetFrameLevel((f.cd:GetFrameLevel() or f:GetFrameLevel() or 1) + 2)
	f.count = over:CreateFontString(nil, "OVERLAY")
	if not f.count:SetFont("Fonts\\ARIALN.TTF", 13, "OUTLINE") then f.count:SetFontObject("NumberFontNormal") end
	f.count:SetPoint("BOTTOMRIGHT", 2, -1)
	f.count:SetJustifyH("RIGHT")
	icons[i] = f
	return f
end

local current = {} -- the slots the ring was last built from (compact list)

local function paintHover(pick)
	for i, f in ipairs(icons) do
		if f:IsShown() then
			local hot = i == pick
			if hot then f.border:SetVertexColor(1, 0.82, 0.2, 1) else f.border:SetVertexColor(0.12, 0.12, 0.14, 1) end
			f.glow:SetShown(hot)
			-- Bigger in place (SetScale would also push it further from the middle).
			f:SetSize(hot and ICON * 1.2 or ICON, hot and ICON * 1.2 or ICON)
			f.hot = hot
		end
	end
	local f = pick and icons[pick]
	if look.pointer then
		if f and f.vx then
			look.pointer:SetEndPoint("CENTER", look, f.vx * (f.r - ICON * 0.7), f.vy * (f.r - ICON * 0.7))
			look.pointer:Show()
		else
			look.pointer:Hide()
		end
	end
	look.hubEdge:SetVertexColor(pick and 1 or 0.6, pick and 0.82 or 0.6, pick and 0.25 or 0.6, pick and 0.9 or 0.5)
	look.name:SetText(pick and labelOf(current[pick]) or "")
	look.nameBg:SetShown(pick ~= nil)
end

---------------------------------------------------------------------------
-- Ready or not: cooldown sweep, and a tint when a spell can't be used now
-- (gray), lacks mana (blue) or the target is out of range (red). Anything
-- the game hides in a fight is left plain.
---------------------------------------------------------------------------
local function plain(v) if ns.isSecret(v) then return nil end return v end

local function spellOf(s)
	if s.kind == "spell" then return s.name or s.id end
	if s.kind == "macro" and GetMacroSpell then
		local id = plain(ns.safe(GetMacroSpell, s.name))
		if id then return id end
	end
end
local function itemOf(s)
	if s.kind == "item" then return s.id end
	if s.kind == "hearth" then return hearthItem() end
	if s.kind == "macro" and GetMacroItem then
		local _, link = ns.safe(GetMacroItem, s.name)
		link = plain(link)
		local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
		if id then return id end
	end
end

local function cooldownOf(s)
	local spell, item = spellOf(s), itemOf(s)
	if spell then
		if C_Spell and C_Spell.GetSpellCooldown then
			local info = ns.safe(C_Spell.GetSpellCooldown, spell)
			if type(info) == "table" then return info.startTime, info.duration end
		end
		if GetSpellCooldown then return ns.safe(GetSpellCooldown, spell) end
	elseif item then
		local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
		if f then return ns.safe(f, item) end
	end
end

local function stateOf(s)
	local spell, item = spellOf(s), itemOf(s)
	if spell then
		local isUsable = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
		local usable, noMana = nil, nil
		if isUsable then usable, noMana = ns.safe(isUsable, spell) end
		usable, noMana = plain(usable), plain(noMana)
		if noMana then return "mana" end
		if usable == false then return "no" end
		if UnitExists("target") then
			local inRange = (C_Spell and C_Spell.IsSpellInRange) or IsSpellInRange
			local r = inRange and plain(ns.safe(inRange, spell, "target"))
			if r == false or r == 0 then return "range" end
		end
	elseif item and ((s.kind == "hearth" and hearthPick) or ownedToy(item)) then
		-- a toy isn't in your bags, so the item check always says no: ask the toy box
		local usable = C_ToyBox and C_ToyBox.IsToyUsable and plain(ns.safe(C_ToyBox.IsToyUsable, s.kind == "hearth" and hearthPick or item))
		if usable == false then return "no" end
	elseif item then
		local isUsable = (C_Item and C_Item.IsUsableItem) or IsUsableItem
		local usable = isUsable and plain(ns.safe(isUsable, item))
		if usable == false then return "no" end
		local count = (C_Item and C_Item.GetItemCount) or GetItemCount
		local n = not (s.kind == "hearth" and hearthPick) and count and plain(ns.safe(count, item))
		if n == 0 then return "no" end
	end
	return "ok"
end

local function paintReady()
	for i, s in ipairs(current) do
		local f = icons[i]
		if f and f:IsShown() then
			local start, dur = cooldownOf(s)
			if start and dur then
				local d = plain(dur)
				-- (the global cooldown alone isn't worth a sweep)
				if d and d <= 1.6 then f.cd:Clear() else pcall(f.cd.SetCooldown, f.cd, start, dur) end
			else
				f.cd:Clear()
			end
			-- The count, like an action button: items that stack or get used up,
			-- and a macro that uses one. 0 in red when you're out.
			local item = itemOf(s)
			local n
			if item and not (s.kind == "hearth" and hearthPick) and not ownedToy(item) then
				local count = (C_Item and C_Item.GetItemCount) or GetItemCount
				n = count and plain(ns.safe(count, item))
				if type(n) == "number" and n == 1 then
					local used = C_Item and C_Item.IsConsumableItem or IsConsumableItem
					local stack = C_Item and C_Item.GetItemMaxStackSizeByID
					local consumable = used and plain(ns.safe(used, item))
					local stacks = stack and plain(ns.safe(stack, item))
					if not consumable and not (type(stacks) == "number" and stacks > 1) then n = nil end
				end
			end
			if type(n) == "number" then
				f.count:SetText(n > 9999 and "*" or n)
				if n == 0 then f.count:SetTextColor(1, 0.3, 0.25) else f.count:SetTextColor(1, 1, 1) end
				f.count:Show()
			else
				f.count:Hide()
			end
			local st = stateOf(s)
			f.tex:SetDesaturated(st == "no")
			if st == "range" then f.tex:SetVertexColor(1, 0.35, 0.35)
			elseif st == "mana" then f.tex:SetVertexColor(0.45, 0.55, 1)
			elseif st == "no" then f.tex:SetVertexColor(0.6, 0.6, 0.6)
			else f.tex:SetVertexColor(1, 1, 1) end
		end
	end
end

-- Same pick as the secure code: the slot whose direction is closest to the mouse's.
local function pickAt(dx, dy, n)
	if dx * dx + dy * dy < DEAD * DEAD then return nil end
	local best, pick = -2, nil
	for i = 1, n do
		local vx, vy = dir(i, n)
		local d = dx * vx + dy * vy
		if d > best then best, pick = d, i end
	end
	return pick
end

---------------------------------------------------------------------------
-- Cast flash: the slot you let go on pulses out and fades where it was.
-- (The ring itself is gone by then: the secure release hides it.)
---------------------------------------------------------------------------
local flash = CreateFrame("Frame", nil, UIParent)
flash:SetFrameStrata("DIALOG")
flash:SetSize(ICON, ICON)
flash:Hide()
flash.tex = flash:CreateTexture(nil, "ARTWORK")
flash.tex:SetAllPoints()
flash.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
circle(flash.tex, flash)
flash.glow = flash:CreateTexture(nil, "OVERLAY")
flash.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
flash.glow:SetBlendMode("ADD")
flash.glow:SetPoint("CENTER")
flash.glow:SetVertexColor(1, 0.85, 0.35)
local FLASH_TIME = 0.3
flash:SetScript("OnUpdate", function(self)
	local t = (GetTime() - self.start) / FLASH_TIME
	if t >= 1 then self:Hide() return end
	local size = ICON * 1.2 * (1 + 0.6 * t)
	self:SetSize(size, size)
	self.glow:SetSize(size * 2, size * 2)
	self:SetAlpha(1 - t)
end)
local function flashAt(x, y, tex)
	flash:ClearAllPoints()
	flash:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
	flash.tex:SetTexture(tex)
	flash.start = GetTime()
	flash:SetAlpha(1)
	flash:Show()
end

---------------------------------------------------------------------------
-- While the ring is open: the icons fly out from the middle (0.12 s), the
-- slot you aim at lights up, and the ready state refreshes a few times a second.
---------------------------------------------------------------------------
local OPEN_TIME = 0.12
local readyWait = 0
look:SetScript("OnShow", function(self)
	self.lastPick = false
	self.openAt = GetTime()
	self.opening = true
	readyWait = 0
	paintReady()
	-- Click mode: the hit buttons are already at the finished spots. Snap the
	-- icons there too, so a click lands on the picture.
	if clickMode() then
		self.opening = false
		for i = 1, #current do
			local f = icons[i]
			if f and f.vx then
				f:ClearAllPoints()
				f:SetPoint("CENTER", look, "CENTER", f.vx * f.r, f.vy * f.r)
				f:SetAlpha(1)
			end
		end
	end
end)
look:SetScript("OnHide", function(self)
	-- Let go on a slot: flash it where it was.
	local f = self.lastPick and icons[self.lastPick]
	if f and self.flashX then flashAt(self.flashX, self.flashY, f.tex:GetTexture()) end
end)
look:SetScript("OnUpdate", function(self, elapsed)
	local n = #current
	if n == 0 then return end
	if self.opening then
		local t = math.min(1, (GetTime() - (self.openAt or 0)) / OPEN_TIME)
		local ease = 1 - (1 - t) ^ 3
		for i = 1, n do
			local f = icons[i]
			if f and f.vx then
				f:ClearAllPoints()
				f:SetPoint("CENTER", look, "CENTER", f.vx * f.r * ease, f.vy * f.r * ease)
				f:SetAlpha(t)
			end
		end
		if t >= 1 then self.opening = false end
	end
	readyWait = readyWait + (elapsed or 0)
	if readyWait > 0.15 then
		readyWait = 0
		paintReady()
	end
	local cx, cy = self:GetCenter()
	local x, y = GetCursorPosition()
	if ns.isSecret(cx) or ns.isSecret(cy) or ns.isSecret(x) or ns.isSecret(y) then return end
	if type(cx) ~= "number" or type(x) ~= "number" then return end
	local scale = self:GetEffectiveScale()
	if ns.isSecret(scale) or not scale or scale == 0 then return end
	local pick = pickAt(x / scale - cx, y / scale - cy, n)
	if pick ~= self.lastPick then
		self.lastPick = pick
		paintHover(pick)
	end
	-- Where the picked slot sits, for the flash after the ring closes.
	local f = pick and icons[pick]
	if f and f.vx then
		self.flashX, self.flashY = cx + f.vx * f.r, cy + f.vy * f.r
	else
		self.flashX, self.flashY = nil, nil
	end
end)

---------------------------------------------------------------------------
-- The key. Bound as CLICK VaruzForeverRadialKey:RightButton.
-- A left-button press bandages you. The right button is what a bag click is.
---------------------------------------------------------------------------
_G["BINDING_NAME_CLICK VaruzForeverRadialKey:RightButton"] = "Radial ring (hold)"
local key = CreateFrame("Button", "VaruzForeverRadialKey", UIParent, "SecureActionButtonTemplate, SecureHandlerBaseTemplate")
key:SetSize(1, 1)
key:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
key:SetAlpha(0)
key:RegisterForClicks("AnyDown", "AnyUp")
-- Nothing on the press; the action runs on the release from "typerelease".
key:SetAttribute("pressAndHoldAction", true)
key:SetFrameRef("ring", ring)
key:SetFrameRef("ui", UIParent)
key:SetAttribute("on", true)
key:SetAttribute("n", 0)
key:SetAttribute("dead2", DEAD * DEAD)
key:SetAttribute("mode", "hold")
ring:SetFrameRef("key", key)
-- No HookScript on this key (that taints it); the look follows the ring by itself.
-- mode "click": the key only opens and closes the ring. A slot button uses the thing.
SecureHandlerWrapScript(key, "OnClick", key, [[
	self:SetAttribute("type", nil)
	local ring = self:GetFrameRef("ring")
	local ui = self:GetFrameRef("ui")
	local n = self:GetAttribute("n") or 0
	local click = self:GetAttribute("mode") == "click"
	if down then
		self:SetAttribute("typerelease", nil)
		self:SetAttribute("typerelease2", nil)
		self:SetAttribute("picked", nil)
		self:SetAttribute("open", 0)
		if not self:GetAttribute("on") or n == 0 or not ring or not ui then return end
		local x, y = ui:GetMousePosition()
		if not x or not y then return end
		local px, py = x * ui:GetWidth(), y * ui:GetHeight()
		self:SetAttribute("px", px)
		self:SetAttribute("py", py)
		ring:ClearAllPoints()
		ring:SetPoint("CENTER", ui, "BOTTOMLEFT", px, py)
		ring:Show()
		self:SetAttribute("open", 1)
		return
	end
	local pick
	if click then
		self:SetAttribute("open", 0)
		if ring then ring:Hide() end
		-- A bandage click only remembers the slot. This release uses it, and
		-- this release is the right button, so the bandage heals your target.
		pick = self:GetAttribute("picked")
		self:SetAttribute("picked", nil)
		if not pick then
			self:SetAttribute("typerelease", nil)
			self:SetAttribute("typerelease2", nil)
			return
		end
	else
		if ring then ring:Hide() end
	end
	if not pick and self:GetAttribute("open") == 1 and ui then
		local x, y = ui:GetMousePosition()
		if x and y then
			local dx = x * ui:GetWidth() - (self:GetAttribute("px") or 0)
			local dy = y * ui:GetHeight() - (self:GetAttribute("py") or 0)
			if dx * dx + dy * dy >= (self:GetAttribute("dead2") or 0) then
				local best = -2
				for i = 1, n do
					local d = dx * (self:GetAttribute("vx" .. i) or 0) + dy * (self:GetAttribute("vy" .. i) or 0)
					if d > best then best, pick = d, i end
				end
			end
		end
	end
	self:SetAttribute("open", 0)
	self:SetAttribute("spell", nil)
	self:SetAttribute("spell2", nil)
	self:SetAttribute("macro", nil)
	self:SetAttribute("macro2", nil)
	self:SetAttribute("macrotext", nil)
	self:SetAttribute("macrotext2", nil)
	self:SetAttribute("item", nil)
	self:SetAttribute("item2", nil)
	self:SetAttribute("toy", nil)
	self:SetAttribute("toy2", nil)
	self:SetAttribute("unit", nil)
	self:SetAttribute("unit2", nil)
	if not pick then
		self:SetAttribute("typerelease", nil)
		self:SetAttribute("typerelease2", nil)
		return
	end
	-- Same as a bag right-click: use the item. A bandage then heals whoever you
	-- have selected. A left click would only pick the item up.
	if self:GetAttribute("hasbag" .. pick) then
		local bagBtn = self:GetFrameRef("bag" .. pick)
		if bagBtn then
			bagBtn:Click("RightButton", false)
			self:SetAttribute("typerelease", nil)
			return
		end
	end
	local t = self:GetAttribute("t" .. pick)
	local u = self:GetAttribute("u" .. pick)
	if u then self:SetAttribute("unit", u) end
	if t ~= "spell" and t ~= "macro" and t ~= "item" and t ~= "toy" then
		self:SetAttribute("typerelease", nil)
		return
	end
	self:SetAttribute("typerelease", t)
	self:SetAttribute("typerelease2", t)
	local v = self:GetAttribute("v" .. pick)
	if t == "macro" and self:GetAttribute("raw" .. pick) then
		self:SetAttribute("macrotext", v)
		self:SetAttribute("macrotext2", v)
		return
	end
	self:SetAttribute(t, v)
	self:SetAttribute(t .. "2", v)
]])

-- Click mode: one secure button on each icon. They are children of the ring, so
-- they show and hide with it. The key handler does not touch them.
local slotBtns = {}
for i = 1, MAX do
	local b = CreateFrame("Button", nil, ring, "SecureActionButtonTemplate, SecureHandlerBaseTemplate")
	b:SetSize(ICON + 14, ICON + 14)
	b:SetFrameLevel((ring:GetFrameLevel() or 1) + 40)
	b:RegisterForClicks("LeftButtonDown")
	b:EnableMouse(false)
	if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end
	b:Hide()
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- Same as a bag right-click. A bandage heals whoever you have selected.
	SecureHandlerWrapScript(b, "PreClick", b, [[
		if not self:GetAttribute("hasbag") then return end
		local bag = self:GetFrameRef("bag")
		if not bag then return end
		self:SetAttribute("type", nil)
		self:SetAttribute("type1", nil)
		bag:Click("RightButton", false)
	]])
	slotBtns[i] = b
end

---------------------------------------------------------------------------
-- Build the ring from the saved slots (out of combat only).
---------------------------------------------------------------------------
local pending = false
local bandageSlotTold, bandageMissingTold
-- The saved key still says LeftButton. A left press bandages you. Move it to
-- the right button once, which is the click a bag uses.
local function migrateRadialBinding()
	if InCombatLockdown() or not GetBindingKey or not SetBinding then return end
	local old = "CLICK VaruzForeverRadialKey:LeftButton"
	local newCmd = "CLICK VaruzForeverRadialKey:RightButton"
	local a, b = GetBindingKey(old)
	if not a then return end
	SetBinding(a, newCmd)
	if b then SetBinding(b, newCmd) end
	if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
	print(P .. "the ring key now uses the right button, so a bandage can heal your target. Same key.")
end
local function apply()
	if InCombatLockdown() then pending = true return end
	migrateRadialBinding()
	pending = false
	if not hearthValid() then rollHearth() end
	wipe(current)
	for _, s in ipairs(slots()) do
		if actionOf(s) then current[#current + 1] = s end
	end
	local n = #current
	local r = radiusFor(n)
	local clicking = clickMode()
	-- Slot count first. The ring refuses to open when this is still 0, so a
	-- later mistake in the click button must not skip it.
	key:SetAttribute("n", n)
	key:SetAttribute("on", on() and true or false)
	key:SetAttribute("mode", clicking and "click" or "hold")
	key:SetAttribute("radius", r)
	look.name:ClearAllPoints()
	look.name:SetPoint("TOP", look, "CENTER", 0, -(r + ICON * 0.8 + 8))
	paintBackdrop(r)
	for i = 1, MAX do
		local f = icons[i]
		if i <= n then
			f = iconFrame(i)
			local vx, vy = dir(i, n)
			-- (kept for the fly-out, the pointer and the cast flash)
			f.vx, f.vy, f.r = vx, vy, r
			f:ClearAllPoints()
			f:SetPoint("CENTER", look, "CENTER", vx * r, vy * r)
			f:SetAlpha(1)
			f.tex:SetTexture(iconOf(current[i]))
			f:Show()
			local t, v = actionOf(current[i])
			local bagBtn
			local where, whereName
			if current[i].kind == "item" and isBandage(current[i].id) then
				where, whereName = bandageWhere(current[i].id)
				if where then t, v = "item", where end
			end
			-- (Other items keep the secure item use. They went through
			-- ContainerFrame<bag+1>Item<slot>, but those frames aren't tied to bags
			-- that way - ContainerFrame1 is whichever bag opened first, and their
			-- buttons count slots backwards - and with the Varuz bag window they're
			-- never opened: a potion on the ring could use another item, or nothing.)
			if whereName and not bandageSlotTold then -- (once: it moved on every bag change)
				bandageSlotTold = whereName
				print(P .. "bandage on the ring uses " .. whereName)
			elseif current[i].kind == "item" and isBandage(current[i].id) and not where and not bandageMissingTold then
				bandageMissingTold = true
				print(P .. "that bandage is not in your bags, so the ring still uses it on you")
			end
			key:SetAttribute("hasbag" .. i, bagBtn and true or false)
			key:SetAttribute("u" .. i, nil)
			if bagBtn then key:SetFrameRef("bag" .. i, bagBtn) end
			key:SetAttribute("vx" .. i, vx)
			key:SetAttribute("vy" .. i, vy)
			key:SetAttribute("t" .. i, t)
			key:SetAttribute("v" .. i, v)
			key:SetAttribute("raw" .. i, false)
			local b = slotBtns[i]
			b:SetAttribute("hasbag", bagBtn and true or false)
			if bagBtn then b:SetFrameRef("bag", bagBtn) end
			b:SetAttribute("type", nil)
			b:SetAttribute("type1", nil)
			b:SetAttribute("spell", nil)
			b:SetAttribute("spell1", nil)
			b:SetAttribute("item", nil)
			b:SetAttribute("item1", nil)
			b:SetAttribute("toy", nil)
			b:SetAttribute("toy1", nil)
			b:SetAttribute("macro", nil)
			b:SetAttribute("macro1", nil)
			b:SetAttribute("macrotext", nil)
			b:SetAttribute("macrotext1", nil)
			b:SetAttribute("unit", nil)
			b:SetAttribute("unit1", nil)
			b:SetAttribute("attribute-name", nil)
			b:SetAttribute("attribute-name1", nil)
			b:SetAttribute("attribute-value", nil)
			b:SetAttribute("attribute-value1", nil)
			if where and clicking then
				-- Remember which slot. The key release uses it, and that release
				-- is the right button, the same click a bag uses.
				b:SetAttribute("type", "attribute")
				b:SetAttribute("type1", "attribute")
				b:SetAttribute("attribute-frame", key)
				b:SetAttribute("attribute-frame1", key)
				b:SetAttribute("attribute-name", "picked")
				b:SetAttribute("attribute-name1", "picked")
				b:SetAttribute("attribute-value", i)
				b:SetAttribute("attribute-value1", i)
			elseif t and not bagBtn then
				b:SetAttribute("type", t)
				b:SetAttribute("type1", t)
				b:SetAttribute(t, v)
				b:SetAttribute(t .. "1", v)
			end
			b.icon:SetTexture(iconOf(current[i]))
			b:ClearAllPoints()
			b:SetPoint("CENTER", ring, "CENTER", vx * r, vy * r)
			if b.SetMouseClickEnabled then b:SetMouseClickEnabled(clicking) end
			b:EnableMouse(clicking)
			if clicking then b:Show() else b:Hide() end
		else
			if f then f:Hide() end
			key:SetAttribute("t" .. i, nil)
			key:SetAttribute("v" .. i, nil)
			key:SetAttribute("raw" .. i, false)
			key:SetAttribute("hasbag" .. i, false)
			key:SetAttribute("u" .. i, nil)
			local b = slotBtns[i]
			b:Hide()
			b:SetAttribute("hasbag", false)
			b:SetAttribute("unit", nil)
			b:SetAttribute("unit1", nil)
			b:SetAttribute("type", nil)
			b:SetAttribute("type1", nil)
			b:SetAttribute("attribute-name", nil)
			b:SetAttribute("attribute-name1", nil)
		end
	end
	-- Big enough that the icon buttons sit inside the ring. A 2x2 ring never
	-- receives a click out on the icon. Hold mode stays small, so it does not
	-- cover the screen.
	if clicking then ring:SetSize((r + ICON + 24) * 2, (r + ICON + 24) * 2) else ring:SetSize(2, 2) end
	if not on() then ring:Hide() end
	paintHover(nil)
end

---------------------------------------------------------------------------
-- Setup window: the same ring, bigger, with an empty slot to drop onto.
---------------------------------------------------------------------------
local editor
local EDIT_R, EDIT_ICON = 118, 40

local function refreshEditor()
	if not (editor and editor:IsShown()) then return end
	local list = slots()
	local shown = math.min(MAX, #list + 1)
	for i = 1, MAX do
		local b = editor.slots[i]
		if i <= shown then
			local vx, vy = dir(i, shown)
			b:ClearAllPoints()
			b:SetPoint("CENTER", editor.center, "CENTER", vx * EDIT_R, vy * EDIT_R)
			local s = list[i]
			b.slot = s
			if s then
				b.tex:SetTexture(iconOf(s))
				b.tex:SetDesaturated(false)
				b.plus:Hide()
			else
				b.tex:SetTexture(nil)
				b.plus:Show()
			end
			b:Show()
		else
			b:Hide()
		end
	end
	editor.count:SetText(string.format("%d of %d slots used", #list, MAX))
	editor.combat:SetShown(InCombatLockdown())
end

local function dropOn(i)
	if InCombatLockdown() then print(P .. "the ring can't change during a fight") return end
	local s, why = slotFromCursor()
	if not s then
		if why then print(P .. why) end
		return
	end
	ClearCursor()
	local list = slots()
	if i > #list then list[#list + 1] = s else list[i] = s end
	apply()
	refreshEditor()
end

local function clearSlot(i)
	if InCombatLockdown() then print(P .. "the ring can't change during a fight") return end
	local list = slots()
	if list[i] then table.remove(list, i) end
	apply()
	refreshEditor()
end

local function buildEditor()
	local f = CreateFrame("Frame", "VaruzForeverRadialEditor", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	f:SetSize(360, 458)
	f:SetPoint("CENTER")
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if f.SetBackdrop then
		f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		f:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
		f:SetBackdropBorderColor(0.69, 0.35, 1, 0.6)
	end
	tinsert(UISpecialFrames, "VaruzForeverRadialEditor")

	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", 12, -10)
	f.title:SetText("Radial ring  |cffaaaaaa" .. (UnitName("player") or "") .. " only|r")
	f.title:SetTextColor(0.69, 0.35, 1)
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)

	f.help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.help:SetPoint("TOPLEFT", 12, -32)
	f.help:SetPoint("RIGHT", -12, 0)
	f.help:SetJustifyH("LEFT")
	f.help:SetText("Drag a spell, macro or item onto a slot. The + slot adds one. Right-click a slot to remove it.")

	f.center = CreateFrame("Frame", nil, f)
	f.center:SetSize(2, 2)
	f.center:SetPoint("CENTER", f, "CENTER", 0, -6)
	local hub = f:CreateTexture(nil, "ARTWORK")
	hub:SetPoint("CENTER", f.center)
	hub:SetSize(DEAD * 2, DEAD * 2)
	hub:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	hub:SetVertexColor(0, 0, 0, 0.8)

	f.slots = {}
	for i = 1, MAX do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(EDIT_ICON, EDIT_ICON)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.bg = b:CreateTexture(nil, "BACKGROUND")
		b.bg:SetAllPoints()
		b.bg:SetColorTexture(0.12, 0.12, 0.14, 1)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetAllPoints()
		b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.plus = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		b.plus:SetPoint("CENTER")
		b.plus:SetText("+")
		b.plus:SetTextColor(0.6, 0.6, 0.6)
		b.edges = ns.newEdges(b, "OVERLAY", 2)
		ns.placeEdges(b.edges, b, 0, 1)
		for _, t in ipairs(b.edges) do t:SetColorTexture(0.69, 0.35, 1, 0.7) end
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.15)
		b:SetScript("OnReceiveDrag", function() dropOn(i) end)
		b:SetScript("OnClick", function(self, btn)
			if btn == "RightButton" then clearSlot(i) return end
			if GetCursorInfo() then dropOn(i) end
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local s = self.slot
			if not s then
				GameTooltip:AddLine("Empty slot")
				GameTooltip:AddLine("Drop a spell, macro or item here.", 1, 1, 1, true)
			elseif s.kind == "spell" and s.id then
				pcall(GameTooltip.SetSpellByID, GameTooltip, s.id)
			elseif s.kind == "item" then
				pcall(GameTooltip.SetItemByID, GameTooltip, s.id)
			elseif s.kind == "hearth" then
				local n = #ownedHearths()
				GameTooltip:AddLine("Random hearthstone")
				GameTooltip:AddLine(n > 0 and ("Uses one of your " .. n .. " hearthstone toys, a different one each time.")
					or "You own no hearthstone toys, so this uses your Hearthstone.", 1, 1, 1, true)
			else
				GameTooltip:AddLine("Macro: " .. labelOf(s))
			end
			if s then GameTooltip:AddLine("Right-click: remove. Drop something here to replace it.", 0.6, 0.8, 1, true) end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.slots[i] = b
	end

	local function smallButton(text, w)
		local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		b:SetSize(w, 22)
		b:SetText(text)
		return b
	end
	local book = smallButton("Spellbook", 96)
	book:SetPoint("BOTTOMLEFT", 12, 34)
	book:SetScript("OnClick", function()
		if InCombatLockdown() then return end
		if ToggleSpellBook then pcall(ToggleSpellBook, BOOKTYPE_SPELL or "spell")
		elseif PlayerSpellsUtil and PlayerSpellsUtil.ToggleSpellBookFrame then pcall(PlayerSpellsUtil.ToggleSpellBookFrame) end
	end)
	local macros = smallButton("Macros", 80)
	macros:SetPoint("LEFT", book, "RIGHT", 6, 0)
	macros:SetScript("OnClick", function()
		if InCombatLockdown() then return end
		if ShowMacroFrame then pcall(ShowMacroFrame) end
	end)
	local bags = smallButton("Bags", 64)
	bags:SetPoint("LEFT", macros, "RIGHT", 6, 0)
	bags:SetScript("OnClick", function() if ToggleAllBags then pcall(ToggleAllBags) end end)
	local hearth = smallButton("Add random hearthstone", 180)
	hearth:SetPoint("BOTTOMLEFT", 12, 60)
	hearth:SetScript("OnClick", function()
		if InCombatLockdown() then print(P .. "the ring can't change during a fight") return end
		local list = slots()
		for _, s in ipairs(list) do if s.kind == "hearth" then print(P .. "the ring already has it") return end end
		if #list >= MAX then print(P .. "the ring is full") return end
		list[#list + 1] = { kind = "hearth" }
		apply()
		refreshEditor()
	end)
	local clear = smallButton("Clear all", 80)
	clear:SetPoint("BOTTOMRIGHT", -12, 34)
	clear:SetScript("OnClick", function()
		if InCombatLockdown() then return end
		wipe(slots())
		apply()
		refreshEditor()
	end)

	f.count = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	f.count:SetPoint("BOTTOMLEFT", 14, 14)
	f.bind = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	f.bind:SetPoint("BOTTOMRIGHT", -14, 14)
	f.combat = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	f.combat:SetPoint("TOP", f.help, "BOTTOM", 0, -6)
	f.combat:SetText("|cffff6666In a fight: changes wait until it ends|r")
	f.combat:Hide()

	f:SetScript("OnShow", function(self)
		local k = GetBindingKey and (GetBindingKey("CLICK VaruzForeverRadialKey:RightButton") or GetBindingKey("CLICK VaruzForeverRadialKey:LeftButton"))
		self.bind:SetText(k and ("Key: |cffffffff" .. k .. "|r") or "|cffff6666No key yet: Keybindings > Varuz Forever|r")
		self.help:SetText("Drag a spell, macro or item onto a slot. The + slot adds one. Right-click a slot to remove it.\n"
			.. (clickMode()
				and "In game: hold the key to show the ring and click a slot. A bandage heals when you let go of the key."
				or "In game: hold the key, move toward a slot, let go to use it."))
		refreshEditor()
	end)
	f:RegisterEvent("PLAYER_REGEN_DISABLED")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:RegisterEvent("UPDATE_BINDINGS")
	f:SetScript("OnEvent", function(self) if self:IsShown() then self:GetScript("OnShow")(self) end end)
	f:Hide()
	return f
end

local function toggleEditor()
	editor = editor or buildEditor()
	editor:SetShown(not editor:IsShown())
end

---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("SPELLS_CHANGED")
ev:RegisterEvent("UPDATE_MACROS")
ev:RegisterEvent("BAG_UPDATE")
ev:RegisterEvent("TOYS_UPDATED")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:SetScript("OnEvent", function(_, event, _, _, spellID)
	if event == "PLAYER_REGEN_ENABLED" and not pending then return end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		-- the ring's hearthstone was just used: pick another for next time
		if not hearthPick or ns.isSecret(spellID) or type(spellID) ~= "number" then return end
		local _, sid = ns.safe(C_Item and C_Item.GetItemSpell or GetItemSpell, hearthPick)
		if ns.isSecret(sid) or sid ~= spellID then return end
		rollHearth()
		if InCombatLockdown() then pending = true return end
	elseif event == "TOYS_UPDATED" and hearthValid() then
		-- (a new toy joins the draw at the next use)
		return
	end
	apply()
	refreshEditor()
end)
ns.OnFeatureChanged(function(k) if k == "radial" then apply() end end)

ns.Radial = { ToggleEditor = toggleEditor, Apply = apply }
