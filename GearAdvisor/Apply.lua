-- GearAdvisor: putting on the gems and enchants it suggests, when you have them in your bags.
--
--   Enchant   one click: a secure button uses the enchant and picks the worn piece for you
--             (the game asks about replacing an enchant itself).
--   Gem       one click: the socket window is opened, filled and applied for you. A gem
--             that destroys another asks for a second click.
--
-- Never while a vendor, bank, mail, trade or auction window is open: using an item
-- there sells, deposits or attaches it.
local ADDON, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("GearAdvisor apply") -- timed under /varuz perf deep
local GA = ns.GearAdvisor
local safe, isSecret = ns.safe, ns.isSecret
local A = {}
GA.Apply = A

local P = "|cff33ff99GearAdvisor|r: "
local GREEN, GREY = "|cff66ff66", "|cff9aa1ad"
local SHORT = { [1] = "Head", [2] = "Neck", [3] = "Shldr", [15] = "Back", [5] = "Chest", [9] = "Wrist", [10] = "Hands", [6] = "Waist",
	[7] = "Legs", [8] = "Feet", [11] = "Ring", [12] = "Ring", [13] = "Trink", [14] = "Trink", [16] = "Weap", [17] = "Off" }
local function plain(v) if v ~= nil and not isSecret(v) then return v end end

---------------------------------------------------------------------------
-- What you have for it
---------------------------------------------------------------------------
-- { id, name, bag, slot, count } for everything that isn't gear or a recipe
local function bagItems()
	local out = {}
	for bag = 0, 5 do
		for slot = 1, plain(safe(C_Container.GetContainerNumSlots, bag)) or 0 do
			local info = safe(C_Container.GetContainerItemInfo, bag, slot)
			local id = type(info) == "table" and plain(info.itemID)
			local link = id and plain(info.hyperlink)
			if link then
				local class = select(6, safe(C_Item.GetItemInfoInstant, id))
				if class ~= 2 and class ~= 4 and class ~= 9 then
					-- ("Enchant Ring - Eyes of the Eagle", with a quality icon after it)
					local name = (link:match("%[(.-)%]") or ""):gsub("|A.-|a", ""):gsub("%s+$", "")
					out[#out + 1] = { id = id, name = name:match("^Enchant .- %- (.+)$") or name, bag = bag, slot = slot,
						left = plain(info.stackCount) or 1,
						quality = C_TradeSkillUI and plain(safe(C_TradeSkillUI.GetItemReagentQualityByItemInfo, id)) or nil }
				end
			end
		end
	end
	-- (the best quality of the same enchant first)
	table.sort(out, function(a, b)
		if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end)
	return out
end
-- its number is smaller than the one wanted ("Strength by 32", not 41)
local function weaker(item, opt)
	if not opt.agi then return false end
	local data = C_TooltipInfo and C_TooltipInfo.GetBagItem and safe(C_TooltipInfo.GetBagItem, item.bag, item.slot)
	for _, line in ipairs(type(data) == "table" and data.lines or {}) do
		local n = type(line.leftText) == "string" and not isSecret(line.leftText) and tonumber(line.leftText:match("by (%d+)"))
		if n then return n < opt.agi - 1 end
	end
	return false
end
local function find(items, t)
	local spare
	for _, item in ipairs(items) do
		if item.left > 0 then
			if t.kind == "gem" then
				if item.id == t.opt.id then return item end
			elseif item.name == t.opt.name then
				if not weaker(item, t.opt) then return item, item.quality == 1 end
				-- a weaker one is still better than nothing
				if not (t.it and t.it.ench) then spare = spare or item end
			end
		end
	end
	return spare, true
end

-- where the piece is worn now (nil: it's still in your bags)
local function wornAt(r, t)
	for _, c in pairs(r.best) do
		if c.it == t.it then return c.worn end
	end
end

-- One set's gem and enchant list, each with what you have for it:
--   t.have = { bag, slot, id, name }, t.weak, t.at = the slot it's worn in
-- What you can put on right now comes first.
local dirty, cache = true, {}
function A.List(mode)
	local r, all = GA.Result(mode)
	if not (r and r.todo) then return {} end
	if dirty or cache.all ~= all then cache = { all = all } dirty = false end
	if cache[mode] then return cache[mode] end
	local items, out, rest = bagItems(), {}, {}
	for _, t in ipairs(r.todo) do
		t.have, t.weak, t.at = nil, nil, wornAt(r, t)
		if t.opt and not t.done then
			local item, weak = find(items, t)
			if item then
				item.left = item.left - 1
				t.have, t.weak = item, weak or nil
			end
		end
		if not t.done then table.insert(t.have and out or rest, t) end
	end
	-- (worn pieces before ones you still have to put on)
	local ready, later = {}, {}
	for _, t in ipairs(out) do table.insert(t.at and ready or later, t) end
	for _, t in ipairs(later) do ready[#ready + 1] = t end
	for _, t in ipairs(rest) do ready[#ready + 1] = t end
	cache[mode] = ready
	return ready
end
ns.GemGoesOn = function(id) -- (the bag tile's word: "Neck")
	if isSecret(id) or InCombatLockdown() then return nil end
	local ok, where = pcall(A.Target, id)
	return ok and where or nil
end
-- the next one that can be applied, and how many there are
function A.Next(mode)
	local first, n = nil, 0
	for _, t in ipairs(A.List(mode)) do
		if t.have and t.at then n = n + 1 first = first or t end
	end
	return first, n
end

-- An item in your bags: where it goes. "Neck", the to-do, the set it's for.
function A.Target(id)
	if not id or not GA.Profile() then return nil end
	local view = GA.ViewMode()
	for _, mode in ipairs({ view, view == "st" and "aoe" or "st" }) do
		for _, t in ipairs(A.List(mode)) do
			if t.have and t.have.id == id then return SHORT[t.at or t.slot], t, mode end
		end
	end
end

---------------------------------------------------------------------------
-- When not to
---------------------------------------------------------------------------
local WINDOWS = { { "MerchantFrame", "vendor" }, { "BankFrame", "bank" }, { "GuildBankFrame", "guild bank" }, { "MailFrame", "mailbox" },
	{ "AuctionHouseFrame", "auction house" }, { "TradeFrame", "trade window" }, { "ScrappingMachineFrame", "scrapper" } }
function A.Blocked(t)
	if InCombatLockdown() then return "not in a fight" end
	for _, w in ipairs(WINDOWS) do
		local f = _G[w[1]]
		if f and f.IsShown and f:IsShown() then return "close the " .. w[2] .. " first" end
	end
	if not t then return end
	if not t.at then return "put the piece on first" end
	local base = t.it and (t.it.base or t.it)
	if not base or plain(GetInventoryItemLink("player", t.at)) ~= base.link then return "your gear changed: one moment" end
	local info = safe(C_Container.GetContainerItemInfo, t.have.bag, t.have.slot)
	if type(info) ~= "table" or plain(info.itemID) ~= t.have.id then return "your bags changed: one moment" end
end

local function changed(t)
	if t then t.done = true end
	dirty = true
	if GA.OnApplied then GA.OnApplied() end
	-- read the gear again (applying a gem or an enchant doesn't always say gear changed)
	C_Timer.After(0.6, function() GA.Invalidate() GA.Result() end)
end

---------------------------------------------------------------------------
-- Gems
---------------------------------------------------------------------------
local job
local sure
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local S = C_ItemSocketInfo or {}
local sockets = CreateFrame("Frame")

local function gemDone(text)
	job = nil
	sockets:UnregisterAllEvents()
	if text then print(P .. text) end
	dirty = true
	if GA.OnApplied then GA.OnApplied() end
end
local function fill()
	local t = job and job.t
	if not t or job.filled then return end
	job.filled = true
	-- the socket: the one holding the gem to replace, or an empty one
	local at
	for i = 1, plain(safe(S.GetNumSockets)) or 0 do
		local id = idOf(plain(safe(S.GetExistingSocketLink, i)))
		if not at and id == t.fromID then at = i end
	end
	if not at then
		safe(S.CloseSocketInfo)
		return gemDone("that socket isn't as expected any more. Press Re-check and try again")
	end
	ClearCursor()
	C_Container.PickupContainerItem(t.have.bag, t.have.slot)
	local kind, id = GetCursorInfo()
	if kind ~= "item" or id ~= t.have.id then
		ClearCursor()
		safe(S.CloseSocketInfo)
		return gemDone("couldn't pick up " .. t.to)
	end
	S.ClickSocketButton(at)
	ClearCursor()
	local mine = job
	C_Timer.After(0.15, function()
		if job ~= mine then return end
		if idOf(plain(safe(S.GetNewSocketLink, at))) ~= t.have.id then
			safe(S.CloseSocketInfo)
			return gemDone(t.to .. " wouldn't go in (a unique gem can only be worn once)")
		end
		safe(S.AcceptSockets)
	end)
	-- the game may want something from you: a question, or its own Apply button
	C_Timer.After(4, function()
		if job == mine then gemDone(t.to .. " is in the socket window: press Apply there to finish") end
	end)
end
sockets:SetScript("OnEvent", function(_, event)
	if not job then return end
	if event == "SOCKET_INFO_UPDATE" then
		fill()
	elseif event == "SOCKET_INFO_SUCCESS" then
		local t = job.t
		job = nil
		sockets:UnregisterAllEvents()
		C_Timer.After(0.2, function() if not job then safe(S.CloseSocketInfo) end end)
		print(P .. ("%s is in your %s"):format(t.to, GA.SLOT_NAME[t.at]:lower()))
		changed(t)
	elseif event == "SOCKET_INFO_FAILURE" then
		gemDone("the game didn't take the gem")
	end
end)

function A.Sure(t) return sure and sure.t == t and GetTime() < sure.untilTime or false end
function A.Gem(t)
	if job then return end
	local why = A.Blocked(t)
	if why then print(P .. why) return end
	if t.fromID and not A.Sure(t) then
		local mine = { t = t, untilTime = GetTime() + 5 }
		sure = mine
		C_Timer.After(5.05, function() if sure == mine then sure = nil if GA.OnApplied then GA.OnApplied() end end end)
		if GA.OnApplied then GA.OnApplied() end
		return
	end
	sure = nil
	job = { t = t }
	for _, e in ipairs({ "SOCKET_INFO_UPDATE", "SOCKET_INFO_SUCCESS", "SOCKET_INFO_FAILURE" }) do sockets:RegisterEvent(e) end
	SocketInventoryItem(t.at)
	local mine = job
	C_Timer.After(2, function() if job == mine and not mine.filled then gemDone("the socket window didn't open") end end)
	if GA.OnApplied then GA.OnApplied() end
end
function A.Busy(t) return job ~= nil and (t == nil or job.t == t) or (t and t.clicked and GetTime() - t.clicked < 4) or false end

---------------------------------------------------------------------------
-- Enchants. Only a secure button may use an item on a piece, and a secure button inside
-- the window would lock the window in combat. So there's one, on its own, laid over
-- whichever Apply button you point at.
---------------------------------------------------------------------------
local cover = CreateFrame("Button", "VaruzForeverEnchantApply", UIParent, "SecureActionButtonTemplate")
cover:SetFrameStrata("FULLSCREEN_DIALOG")
cover:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
cover:SetAttribute("useOnKeyDown", false)
cover:Hide()
local glow = cover:CreateTexture(nil, "OVERLAY")
glow:SetAllPoints()
glow:SetColorTexture(1, 0.82, 0.2, 0.25)
local last -- the enchant just used, until the game says how it went

function A.Uncover()
	if cover:IsShown() and not InCombatLockdown() then
		cover:Hide()
		cover:SetAttribute("type", nil)
	end
	cover.t, cover.owner = nil, nil
end
function A.Cover(owner, t)
	if InCombatLockdown() or not (t and t.kind == "ench") then return end
	if A.Busy() or A.Busy(t) or A.Blocked(t) then return A.Uncover() end
	local l, b, w, h = owner:GetRect()
	if not l then return end
	local k = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
	cover:ClearAllPoints()
	cover:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, b * k)
	cover:SetSize(w * k, h * k)
	cover:SetAttribute("type", "item")
	cover:SetAttribute("item", t.have.bag .. " " .. t.have.slot)
	cover:SetAttribute("target-slot", t.at)
	cover.t, cover.owner = t, owner
	cover:Show()
end
cover:SetScript("OnEnter", function(self)
	local tipText = self.owner and self.owner.tip
	if not tipText then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	GameTooltip:AddLine(tipText, 1, 1, 1, true)
	GameTooltip:Show()
end)
cover:SetScript("OnLeave", function() GameTooltip:Hide() A.Uncover() end)
cover:HookScript("PostClick", function(self, _, down)
	if down or not self.t then return end
	last = self.t
	last.clicked = GetTime()
	local t = last
	GameTooltip:Hide()
	A.Uncover()
	if GA.OnApplied then GA.OnApplied() end
	C_Timer.After(4.1, function() if not t.done and GA.OnApplied then GA.OnApplied() end end)
end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_DISABLED", "ENCHANT_SPELL_COMPLETED",
	"MERCHANT_SHOW", "BANKFRAME_OPENED", "MAIL_SHOW", "AUCTION_HOUSE_SHOW", "TRADE_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, ok)
	-- (whatever changed, the button over Apply may no longer be right)
	A.Uncover()
	if event == "ENCHANT_SPELL_COMPLETED" then
		if ok and not isSecret(ok) and last and GetTime() - (last.clicked or 0) < 60 then
			print(P .. ("%s is on your %s"):format(last.to, GA.SLOT_NAME[last.at]:lower()))
			changed(last)
		end
		last = nil
	else
		dirty = true
	end
end)

-- hovering one in your bags says where it goes
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
		if InCombatLockdown() or type(data) ~= "table" then return end
		local id = plain(data.id)
		local ok, where, t, mode = pcall(A.Target, id)
		if not (ok and where) or not tooltip.AddLine then return end
		local base = t.it and (t.it.base or t.it)
		tooltip:AddLine(("GearAdvisor: goes on your %s, %s"):format(GA.SLOT_NAME[t.at or t.slot]:lower(), base and (base.link or base.name) or "?"), 0.4, 1, 0.4, true)
		if t.from then tooltip:AddLine("Replaces " .. t.from, 0.6, 0.63, 0.68, true) end
		tooltip:AddLine(("Press Apply in /varuz gear (%s set)"):format(GA.MODE_NAME[mode]), 0.6, 0.63, 0.68, true)
	end)
end
