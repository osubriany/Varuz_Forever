-- Varuz Forever: healer frames, part 2 - the setup window (/varuz heal) and
-- test mode (/varuz heal test 5 | 20 | 40).
-- Test mode draws plain (not secure) stand-in frames with made-up people at
-- the real frames' spot and size, out of combat only. Combat ends it.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("HealerFramesSetup")

local HF = ns.HealerFrames
if not HF then return end
local safe, isSecret = ns.safe, ns.isSecret
local function plain(v) if isSecret(v) then return nil end return v end
local P = "|cff66ccffVaruz_Forever|r: "
local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

---------------------------------------------------------------------------
-- Test mode
---------------------------------------------------------------------------
-- Made-up people. Classes and roles go round so every look is shown.
local NAMES = { "Brannoc", "Selwyn", "Tavira", "Oskel", "Miradel", "Quenth", "Ilsabet", "Doranwick",
	"Fenna", "Garrowmoor", "Hesk", "Ysolde", "Corvan", "Lilliwen", "Thrombek", "Aveline",
	"Kesh", "Morwenna", "Pellinore", "Rusk", "Saffi", "Torvald", "Undine", "Vashti",
	"Wexford", "Zanna", "Bertrand", "Cirelle", "Dunstan", "Elowen", "Faramund", "Gisla",
	"Hollis", "Isolde", "Jorund", "Katrin", "Leofric", "Maelis", "Nimue", "Orrin" }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
	"WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }
local DEBUFF_ICONS = { 136118, 136139, 136127, 136182 } -- magic, curse, disease, poison looks
local DISPEL_RGB = { { 0.2, 0.6, 1 }, { 0.64, 0.19, 0.79 }, { 0.6, 0.4, 0 }, { 0, 0.6, 0 } }

local function roleFor(i, n)
	local tanks = 2
	local healers = n >= 30 and 8 or (n >= 20 and 4 or 1)
	if n == 5 then return ({ "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" })[i] end
	if i <= tanks then return "TANK" end
	if i <= tanks + healers then return "HEALER" end
	return "DAMAGER"
end

local test = { kind = nil, n = 0 }
local stands = { party = {}, raid = {} }
local holders = {}

local function holderFor(kind)
	if holders[kind] then return holders[kind] end
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetFrameStrata("MEDIUM")
	f.kind = kind
	f.label = f:CreateFontString(nil, "OVERLAY")
	f.label:SetFont(FONT, 12, "OUTLINE")
	f.label:SetPoint("BOTTOM", f, "TOP", 0, 4)
	f.bg = f:CreateTexture(nil, "BACKGROUND")
	f.bg:SetTexture(WHITE)
	f.bg:SetVertexColor(0.3, 0.6, 1, 0.12)
	f.bg:SetPoint("TOPLEFT", -3, 3)
	f.bg:SetPoint("BOTTOMRIGHT", 3, -3)
	f:SetScript("OnDragStart", function(self)
		if HF.db().locked or InCombatLockdown() then return end
		self:StartMoving()
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if InCombatLockdown() then return end
		-- save the top centre in screen units, from the middle of the screen
		local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local l, r, t = self:GetLeft(), self:GetRight(), self:GetTop()
		local ux, uy = UIParent:GetCenter()
		if not (l and r and t and ux) then return end
		local c = HF.db()[self.kind]
		c.x = math.floor(((l + r) / 2) * s - ux + 0.5)
		c.y = math.floor(t * s - uy + 0.5)
		HF.placeAt(self, self.kind)
		HF.applyLayout()
	end)
	f:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(self.kind == "party" and "Healer frames: party" or "Healer frames: raid", 1, 1, 1)
		GameTooltip:AddLine(HF.db().locked and "Locked: /varuz heal unlock to move them." or "Drag to move. /varuz heal lock when done.", 0.7, 0.75, 0.8)
		GameTooltip:AddLine(" ")
		local spec = HF.currentSpec()
		for _, s in ipairs(HF.SLOTS) do
			local id = HF.resolve(spec, s.key)
			GameTooltip:AddDoubleLine(s.label, id and (HF.spellName(id) or id) or "|cff777777-|r", 0.6, 0.8, 1, 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f:Hide()
	holders[kind] = f
	return f
end

local function standIn(kind, i)
	local b = stands[kind][i]
	if b then return b end
	b = CreateFrame("Frame", nil, holderFor(kind))
	HF.decorate(b, kind)
	stands[kind][i] = b
	return b
end

local function fillStandIn(b, i, n, myIcons)
	local cls = CLASSES[(i - 1) % #CLASSES + 1]
	local role = roleFor(i, n)
	local name = NAMES[i]
	if b.kind == "raid" and #name > 8 then name = name:sub(1, 8) end
	b.name:SetText(name)
	b.name:SetTextColor(HF.classColor(cls))
	local shown = HF.setRole(b.role, role)
	b.name:SetPoint("TOPLEFT", shown and (HF.ICONS[b.kind].role + 5) or 3, -3)
	-- health: a spread of full, chipped and low
	local pct = ({ 100, 82, 64, 100, 35, 91, 100, 18, 73, 100, 55, 100 })[(i - 1) % 12 + 1]
	local dead, off = (i == 13), (i == 27)
	if dead or off then pct = 0 end
	b.hp:SetMinMaxValues(0, 100)
	b.hp:SetValue(pct)
	b.inc:SetMinMaxValues(0, 100)
	b.inc:SetValue((i % 4 == 2 and pct < 100) and math.min(100 - pct, 22) or 0)
	b.status:SetText(dead and "Dead" or (off and "Offline" or ""))
	if dead or off then b.miss:SetVertexColor(0.3, 0.3, 0.32) else b.miss:SetVertexColor(HF.MISSING[1], HF.MISSING[2], HF.MISSING[3]) end
	b.body:SetAlpha((i % 9 == 5) and HF.RANGE_ALPHA or 1)
	-- a dispellable debuff on some
	local dk = (i % 6 == 3) and ((i % 4) + 1) or nil
	for k, ic in ipairs(b.dispels) do
		if dk and k == 1 then
			ic.tex:SetTexture(DEBUFF_ICONS[dk])
			ic.border:SetVertexColor(unpack(DISPEL_RGB[dk]))
			ic.cd:Clear()
			ic:Show()
		else
			ic:Hide()
		end
	end
	for _, t in ipairs(b.dispelGlow) do
		t:SetShown(dk ~= nil)
		if dk then t:SetVertexColor(unpack(DISPEL_RGB[dk])) end
	end
	-- your heals over time on some
	local nh = (i % 3 == 1) and 2 or ((i % 5 == 0) and 1 or 0)
	for k, ic in ipairs(b.hots) do
		if k <= nh and myIcons[k] then
			ic.tex:SetTexture(myIcons[k])
			ic.cd:Clear()
			ic:Show()
		else
			ic:Hide()
		end
	end
	b:Show()
end

local function myHotIcons()
	local spec = HF.currentSpec()
	local out = {}
	for _, key in ipairs({ "middle", "left", "shiftLeft" }) do
		local id = HF.resolve(spec, key)
		if id then out[#out + 1] = ns.spellTexture(id, 136081) end
		if #out == 2 then break end
	end
	if #out == 0 then out = { 136081, 135953 } end -- Renew / Rejuvenation looks
	return out
end

local function drawTest()
	local kind, n = test.kind, test.n
	if not kind then return end
	local d = HF.db()
	local c = d[kind]
	local h = holderFor(kind)
	local W, H = HF.fullSize(kind)
	h:SetSize(W, H)
	HF.placeAt(h, kind)
	h.label:SetText(d.locked and "" or (kind == "party" and "Party frames - drag to move" or "Raid frames - drag to move"))
	h.bg:SetShown(not d.locked)
	local icons = myHotIcons()
	-- order: party tank, healer, damage; raid by group or by role
	local order = {}
	for i = 1, n do order[i] = i end
	if kind == "raid" and d.raidByRole then
		local rank = { TANK = 1, HEALER = 2, DAMAGER = 3 }
		table.sort(order, function(a, b)
			local ra, rb = rank[roleFor(a, n)], rank[roleFor(b, n)]
			if ra ~= rb then return ra < rb end
			return a < b
		end)
	end
	for slot, i in ipairs(order) do
		local b = standIn(kind, i)
		b:SetSize(c.w, c.h)
		HF.resizeVisuals(b, c.w)
		b:ClearAllPoints()
		if kind == "party" then
			local x = (slot - 1) * (c.w + c.gap) - (n * c.w + (n - 1) * c.gap) / 2 + W / 2
			b:SetPoint("TOPLEFT", h, "TOPLEFT", x, 0)
		else
			local col, row = math.floor((slot - 1) / 5), (slot - 1) % 5
			b:SetPoint("TOPLEFT", h, "TOPLEFT", col * (c.w + c.gap), -row * (c.h + c.gap))
		end
		fillStandIn(b, i, n, icons)
	end
	for k, b in pairs(stands[kind]) do if k > n then b:Hide() end end
	h:Show()
end

function HF.StartTest(n)
	if InCombatLockdown() then print(P .. "test mode is out of combat only") return end
	n = tonumber(n) or 5
	if n ~= 5 and n ~= 20 and n ~= 40 then n = n <= 5 and 5 or (n <= 20 and 20 or 40) end
	HF.StopTest(true)
	test.kind = n == 5 and "party" or "raid"
	test.n = n
	-- the real frames go see-through meanwhile (alpha is allowed in combat too)
	HF.partyHolder:SetAlpha(0)
	HF.raidHolder:SetAlpha(0)
	drawTest()
	if HF.RefreshWindow then HF.RefreshWindow() end
end

function HF.StopTest(quiet)
	if not test.kind then return end
	test.kind, test.n = nil, 0
	for _, h in pairs(holders) do h:Hide() end
	HF.partyHolder:SetAlpha(1)
	HF.raidHolder:SetAlpha(1)
	if not quiet then print(P .. "healer frames test mode off") end
	if HF.RefreshWindow then HF.RefreshWindow() end
end

function HF.RedrawTest() if test.kind then drawTest() end end

---------------------------------------------------------------------------
-- Setup window
---------------------------------------------------------------------------
local win
local W, H = 470, 556

local function makeButton(parent, text, w, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, 22)
	if b.SetBackdrop then
		b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		b:SetBackdropColor(0.14, 0.16, 0.2, 1)
		b:SetBackdropBorderColor(0.28, 0.31, 0.38, 1)
	end
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetScript("OnEnter", function(self) if self.SetBackdropColor then self:SetBackdropColor(0.2, 0.23, 0.29, 1) end end)
	b:SetScript("OnLeave", function(self) if self.SetBackdropColor then self:SetBackdropColor(0.14, 0.16, 0.2, 1) end end)
	b:SetScript("OnClick", onClick)
	return b
end

local function text(parent, size, r, g, b)
	local t = parent:CreateFontString(nil, "OVERLAY")
	t:SetFont(FONT, size or 12, "")
	t:SetTextColor(r or 1, g or 1, b or 1)
	t:SetJustifyH("LEFT")
	return t
end

-- spell id from a name or a number the person typed (known spells only)
local function parseSpell(str)
	str = strtrim(str or "")
	if str == "" then return nil end
	local id = tonumber(str)
	if not id and C_Spell and C_Spell.GetSpellInfo then
		local info = safe(C_Spell.GetSpellInfo, str)
		id = info and plain(info.spellID)
	end
	return id
end

local function setBinding(key, id)
	local spec = HF.currentSpec()
	if not spec then print(P .. "no specialization yet") return end
	local d = HF.db()
	d.binds[spec] = d.binds[spec] or {}
	d.binds[spec][key] = id
	HF.applyBindings()
	if InCombatLockdown() then print(P .. "saved; the frames pick it up when combat ends") end
	HF.RefreshWindow()
end

local function trySet(key, id)
	if not id then print(P .. "no spell by that name or number") return end
	local name = HF.spellName(id)
	if not name then print(P .. "no spell " .. tostring(id)) return end
	local known = (C_SpellBook and C_SpellBook.IsSpellKnown and plain(safe(C_SpellBook.IsSpellKnown, id)))
		or (IsPlayerSpell and plain(safe(IsPlayerSpell, id)))
	if not known then print(P .. name .. " isn't a spell you know right now") return end
	setBinding(key, id)
end

local function cursorSpell()
	local kind, a, b, c = GetCursorInfo()
	if kind ~= "spell" then return nil end
	return plain(c) or plain(a)
end

local REASONS = {
	empty = "|cff777777empty (you cleared it)|r",
	notlearned = "|cff777777empty: you don't know the default|r",
	none = "|cff777777empty: nothing suitable for this spec|r",
	unknown = "|cffff8866your pick isn't known now|r",
}

local function makeRow(parent, slot, y)
	local r = CreateFrame("Frame", nil, parent)
	r:SetPoint("TOPLEFT", 14, y)
	r:SetPoint("RIGHT", -14, 0)
	r:SetHeight(34)
	r:EnableMouse(true)
	r.slot = slot
	r.label = text(r, 12, 0.6, 0.8, 1)
	r.label:SetPoint("TOPLEFT", 0, -3)
	r.label:SetText(slot.label)
	r.what = text(r, 10, 0.55, 0.58, 0.64)
	r.what:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -2)
	r.what:SetText(slot.what)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(24, 24)
	r.icon:SetPoint("LEFT", 132, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.spell = text(r, 12)
	r.spell:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.spell:SetWidth(150)
	r.spell:SetWordWrap(false)
	local edit = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
	edit:SetSize(0, 20)
	edit:SetAutoFocus(false)
	edit:Hide()
	r.edit = edit
	local function receive()
		local id = cursorSpell()
		if id then ClearCursor() trySet(slot.key, id) end
	end
	r:SetScript("OnReceiveDrag", receive)
	r:SetScript("OnMouseUp", receive)
	r.change = makeButton(r, "Type", 46, function()
		-- a small box to type a spell name or id
		edit:ClearAllPoints()
		edit:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
		edit:SetWidth(140)
		edit:SetText("")
		edit:Show()
		edit:SetFocus()
	end)
	edit:SetScript("OnEnterPressed", function(self)
		local id = parseSpell(self:GetText())
		self:ClearFocus()
		self:Hide()
		trySet(slot.key, id)
	end)
	edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() self:Hide() end)
	edit:SetScript("OnEditFocusLost", function(self) self:Hide() end)
	r.reset = makeButton(r, "Default", 52, function() setBinding(slot.key, nil) end)
	r.clear = makeButton(r, "Clear", 44, function() setBinding(slot.key, 0) end)
	r.clear:SetPoint("RIGHT", 0, 0)
	r.reset:SetPoint("RIGHT", r.clear, "LEFT", -4, 0)
	r.change:SetPoint("RIGHT", r.reset, "LEFT", -4, 0)
	r:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(slot.label .. ": " .. slot.what, 1, 1, 1)
		GameTooltip:AddLine("Drag a spell here from your spellbook, or press Type and enter its name or number.", 0.75, 0.78, 0.84, true)
		GameTooltip:AddLine("Default puts back Varuz's pick; Clear leaves this click empty.", 0.75, 0.78, 0.84, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function stepper(parent, label, x, y, get, set, step, fmt)
	local t = text(parent, 11, 0.8, 0.82, 0.86)
	t:SetPoint("TOPLEFT", x, y)
	t:SetText(label)
	local v = text(parent, 11)
	v:SetPoint("TOPLEFT", x + 92, y)
	v:SetWidth(40)
	v:SetJustifyH("CENTER")
	local minus = makeButton(parent, "-", 20, function() set(get() - step) end)
	minus:SetPoint("TOPLEFT", x + 70, y + 4)
	local plus = makeButton(parent, "+", 20, function() set(get() + step) end)
	plus:SetPoint("TOPLEFT", x + 134, y + 4)
	return function() v:SetText(fmt and fmt:format(get()) or tostring(get())) end
end

local function toggle(parent, label, x, y, get, set)
	local b = CreateFrame("Button", nil, parent)
	b:SetPoint("TOPLEFT", x, y)
	b:SetSize(220, 18)
	local box = b:CreateTexture(nil, "ARTWORK")
	box:SetSize(12, 12)
	box:SetPoint("LEFT")
	box:SetTexture(WHITE)
	local t = text(b, 11, 0.85, 0.87, 0.9)
	t:SetPoint("LEFT", box, "RIGHT", 6, 0)
	t:SetText(label)
	b:SetScript("OnClick", function() set(not get()) end)
	return function()
		if get() then box:SetVertexColor(0.3, 0.75, 1) else box:SetVertexColor(0.25, 0.27, 0.32) end
	end
end

local refreshers = {}

local function changeLayout(kind, field, value)
	local lim = HF.LIMITS[kind][field]
	value = math.max(lim[1], math.min(lim[2], value))
	if field == "scale" then value = math.floor(value * 100 + 0.5) / 100 else value = math.floor(value + 0.5) end
	HF.db()[kind][field] = value
	HF.applyLayout()
	if InCombatLockdown() then print(P .. "saved; the frames change when combat ends") end
	HF.RedrawTest()
	HF.RefreshWindow()
end

local function createWindow()
	if win then return end
	win = CreateFrame("Frame", "VaruzForeverHealerSetup", UIParent, "BackdropTemplate")
	win:SetSize(W, H)
	win:SetPoint("CENTER", 0, 60)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	if win.SetBackdrop then
		win:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		win:SetBackdropColor(0.06, 0.07, 0.09, 0.97)
		win:SetBackdropBorderColor(0.2, 0.22, 0.27, 1)
	end
	tinsert(UISpecialFrames, "VaruzForeverHealerSetup")

	local title = text(win, 16)
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetText("Healer frames")
	win.status = text(win, 11, 0.7, 0.74, 0.8)
	win.status:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	win.status:SetWidth(W - 60)
	local close = makeButton(win, "x", 22, function() win:Hide() end)
	close:SetPoint("TOPRIGHT", -8, -8)

	local head = text(win, 12, 1, 0.82, 0.3)
	head:SetPoint("TOPLEFT", 14, -58)
	head:SetText("Clicks")
	win.specLine = text(win, 10, 0.55, 0.58, 0.64)
	win.specLine:SetPoint("LEFT", head, "RIGHT", 8, 0)

	win.rows = {}
	for i, slot in ipairs(HF.SLOTS) do
		win.rows[i] = makeRow(win, slot, -74 - (i - 1) * 36)
	end

	local y = -74 - #HF.SLOTS * 36 - 10
	local lay = text(win, 12, 1, 0.82, 0.3)
	lay:SetPoint("TOPLEFT", 14, y)
	lay:SetText("Layout")
	y = y - 22
	for col, kind in ipairs({ "party", "raid" }) do
		local x = 14 + (col - 1) * 226
		local k = text(win, 11, 0.6, 0.8, 1)
		k:SetPoint("TOPLEFT", x, y)
		k:SetText(kind == "party" and "Party (up to 5)" or "Raid (up to 40)")
		local c = function() return HF.db()[kind] end
		refreshers[#refreshers + 1] = stepper(win, "Width", x, y - 22, function() return c().w end, function(v) changeLayout(kind, "w", v) end, 4)
		refreshers[#refreshers + 1] = stepper(win, "Height", x, y - 46, function() return c().h end, function(v) changeLayout(kind, "h", v) end, 2)
		refreshers[#refreshers + 1] = stepper(win, "Scale", x, y - 70, function() return c().scale end, function(v) changeLayout(kind, "scale", v) end, 0.05, "%.2f")
	end
	y = y - 98
	refreshers[#refreshers + 1] = toggle(win, "Raid: arrange by role instead of group", 14, y,
		function() return HF.db().raidByRole end,
		function(v) HF.db().raidByRole = v HF.applyLayout() HF.updateEverything() HF.RedrawTest() HF.RefreshWindow() end)
	refreshers[#refreshers + 1] = toggle(win, "Locked", 300, y,
		function() return HF.db().locked end,
		function(v) HF.SetLocked(v) end)
	y = y - 30
	local tx = 14
	for _, n in ipairs({ 5, 20, 40 }) do
		local b = makeButton(win, "Test " .. n, 64, function() HF.StartTest(n) end)
		b:SetPoint("TOPLEFT", tx, y)
		tx = tx + 70
	end
	win.stop = makeButton(win, "Stop test", 74, function() HF.StopTest() end)
	win.stop:SetPoint("TOPLEFT", tx, y)
	local reset = makeButton(win, "Reset spots", 86, function() HF.ResetLayout() end)
	reset:SetPoint("TOPRIGHT", -14, y)

	win.foot = text(win, 10, 0.5, 0.53, 0.58)
	win.foot:SetPoint("BOTTOMLEFT", 14, 12)
	win.foot:SetWidth(W - 28)
	win.foot:SetText("Clicks cast on that person without changing your target. Changes made in combat wait until it ends. Blizzard's own Click Casting bindings (if you set any) win over these.")
	win:Hide()
end

function HF.RefreshWindow()
	if not win or not win:IsShown() then return end
	local spec, role, specName, specIcon = HF.currentSpec()
	if not ns.F("healerFrames") then
		win.status:SetText("|cffff8866Turned off|r in /varuz (Groups > Healer frames).")
	elseif role == "HEALER" then
		win.status:SetText("|cff66dd88Showing|r for " .. (specName or "your spec") .. ". Hover a frame to see its clicks.")
	else
		win.status:SetText("|cffaaaaaaHidden:|r " .. (specName or "your spec") .. " isn't a healer spec. Test mode still works.")
	end
	win.specLine:SetText(specName and ("saved for " .. specName .. "; switch spec to set another") or "")
	for _, r in ipairs(win.rows) do
		local id, why, wanted = HF.resolve(spec, r.slot.key)
		if id then
			r.icon:SetTexture(ns.spellTexture(id, 134400))
			r.icon:SetDesaturated(false)
			r.spell:SetText((HF.spellName(id) or ("spell " .. id)) .. (why == "yours" and " |cff66ccff(yours)|r" or ""))
		else
			r.icon:SetTexture(wanted and ns.spellTexture(wanted, 134400) or 134400)
			r.icon:SetDesaturated(true)
			r.spell:SetText(REASONS[why] or "-")
		end
	end
	for _, fn in ipairs(refreshers) do fn() end
end

function HF.Toggle()
	createWindow()
	win:SetShown(not win:IsShown())
	if win:IsShown() then HF.RefreshWindow() end
end

function HF.SetLocked(v)
	HF.db().locked = v and true or false
	if not v and not test.kind then
		-- show something to drag: the layout you're in now
		HF.StartTest(IsInRaid() and 20 or 5)
	elseif v and test.kind then
		HF.StopTest(true)
	end
	HF.RedrawTest()
	HF.RefreshWindow()
end

function HF.ResetLayout()
	if InCombatLockdown() then print(P .. "out of combat only") return end
	local d = HF.db()
	d.party, d.raid = nil, nil
	HF.db()
	HF.applyLayout()
	HF.RedrawTest()
	HF.RefreshWindow()
	print(P .. "healer frames back to their default spot and size")
end

-- /varuz heal [test 5|20|40 | test off | unlock | lock | reset]
function HF.Command(arg)
	arg = strtrim((arg or ""):lower())
	if arg == "" then HF.Toggle()
	elseif arg == "test" or arg:match("^test%s+%d+$") then HF.StartTest(arg:match("%d+") or 5)
	elseif arg == "test off" or arg == "stop" then HF.StopTest()
	elseif arg == "unlock" then HF.SetLocked(false)
	elseif arg == "lock" then HF.SetLocked(true)
	elseif arg == "reset" then HF.ResetLayout()
	else
		print(P .. "/varuz heal - setup window; /varuz heal test 5 | 20 | 40; /varuz heal test off; /varuz heal unlock | lock | reset")
	end
end
