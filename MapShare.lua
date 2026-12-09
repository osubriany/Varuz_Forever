-- Guild map markers. Every 15 minutes your own map markers go out on the
-- addon guild channel, the same one check-in uses (prefix VaruzF, GUILD).
-- Other copies add them to the map. The Guild markers checkbox, on until
-- unticked, is the switch both ways: off sends none of your markers, ignores
-- incoming snapshots, and hides the pins already drawn from other people.
--
-- Messages start with "m1", so check-in's "v1" reader leaves them alone.
-- The channel takes 255 characters, so a big set is split into parts.
-- Nothing is sent when a marker is dropped or moved. The 15 minute timer is
-- the send. The same set is not sent again before that timer is due.

local _, ns = ...
local CreateFrame, C_Timer = ns.PerfScope("MapShare") -- timed under /varuz perf deep

local PREFIX = "VaruzF"
local EVERY = 15 * 60
local MAX_PART = 200
local PIN_SIZE = 18

local pins = {}
local inbox = {}
local lastBody = nil
local lastSend = 0

local function plain(v)
	if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
	if ns.isSecret and ns.isSecret(v) then return nil end
	if v == nil or type(v) ~= "string" or v == "" then return nil end
	return v
end

local function characterName(value)
	local name = plain(value)
	if not name then return nil end
	name = name:match("^%s*(.-)%s*$")
	if not name or name == "" then return nil end
	return (name:match("^([^%-]+)"))
end

-- Same naming check-in uses. Forever's UnitName is (first, surname), and the
-- guild message names you with both.
local function myName()
	local first, second = UnitName("player")
	first = characterName(first)
	if not first then return nil end
	second = plain(second)
	if not second or second == "" or second:find("-", 1, true) then return first end
	local realm = ""
	if GetRealmName then
		local ok, got = pcall(GetRealmName)
		if ok then realm = plain(got) or "" end
	end
	if realm ~= "" and second:lower() == realm:lower() then return first end
	return first .. " " .. second
end

local function isMe(sender)
	local raw = plain(sender)
	local mine = myName()
	if not raw or not mine then return false end
	if raw:lower() == mine:lower() then return true end
	local realm = ""
	if GetRealmName then
		local ok, got = pcall(GetRealmName)
		if ok then realm = plain(got) or "" end
	end
	if realm ~= "" and raw:lower() == (mine .. "-" .. realm):lower() then return true end
	local who = characterName(raw)
	return who ~= nil and who:lower() == mine:lower()
end

local function shareOn()
	return ns.F and ns.F("mapShare")
end

local function canvas()
	return WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
end

local function store()
	VaruzForeverDB = VaruzForeverDB or {}
	VaruzForeverDB.mapShared = VaruzForeverDB.mapShared or {}
	return VaruzForeverDB.mapShared
end

local function send(msg)
	if C_ChatInfo and C_ChatInfo.SendAddonMessage then
		pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "GUILD")
	elseif SendAddonMessage then
		pcall(SendAddonMessage, PREFIX, msg, "GUILD")
	end
end

-- One stable line per marker, sorted, so "nothing changed" is a real compare.
local function encode()
	local all = VaruzForeverDB and VaruzForeverDB.mapNotes or {}
	local parts = {}
	for id, list in pairs(all) do
		id = tonumber(id)
		if id and type(list) == "table" then
			for _, n in ipairs(list) do
				if type(n) == "table" and type(n.x) == "number" and type(n.y) == "number" then
					local label = tostring(n.label or "Marker"):gsub("[|;,]", " "):sub(1, 60)
					parts[#parts + 1] = string.format("%d,%.4f,%.4f,%s", id, n.x, n.y, label)
				end
			end
		end
	end
	table.sort(parts)
	return table.concat(parts, ";")
end

local function chunks(body)
	if body == "" then return { "" } end
	local out, i = {}, 1
	while i <= #body do
		local j = math.min(#body, i + MAX_PART - 1)
		if j < #body then
			local rel = body:sub(i, j):match("^.*();")
			if rel and rel > 1 then j = i + rel - 2 end
		end
		if j < i then j = i end
		out[#out + 1] = body:sub(i, j)
		i = j + 1
	end
	return out
end

-- The login send and the 15 minute timer land here. A second call with the
-- same markers before the timer is due does not go out.
local function publish()
	if not shareOn() then return end
	if not (IsInGuild and IsInGuild()) then return end
	local now = GetTime() or 0
	local body = encode()
	if body == lastBody and (now - lastSend) < (EVERY - 30) then return end
	lastBody, lastSend = body, now
	local parts = chunks(body)
	for i, part in ipairs(parts) do
		local msg = string.format("m1 %d/%d %s", i, #parts, part)
		if i == 1 or not (C_Timer and C_Timer.After) then
			send(msg)
		else
			local wait = (i - 1) * 0.25
			C_Timer.After(wait, function() send(msg) end)
		end
	end
end

local function pinFrame(i, parent)
	local p = pins[i]
	if p then
		if parent and p:GetParent() ~= parent then p:SetParent(parent) end
		return p
	end
	p = CreateFrame("Button", nil, parent)
	p:SetSize(PIN_SIZE, PIN_SIZE)
	p.icon = p:CreateTexture(nil, "OVERLAY")
	p.icon:SetAllPoints()
	if not (p.icon.SetAtlas and p.icon:SetAtlas("Waypoint-MapPin-Untracked")) then
		p.icon:SetTexture("Interface\\Minimap\\Tracking\\None")
	end
	p.icon:SetVertexColor(0.45, 0.75, 1)
	p.label = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	p.label:SetPoint("TOP", p, "BOTTOM", 0, -1)
	p.label:SetTextColor(0.45, 0.75, 1)
	p.label:SetShadowColor(0, 0, 0, 1)
	p.label:SetShadowOffset(1, -1)
	p:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(self.markLabel or "Marker", 0.45, 0.75, 1)
		if self.who then GameTooltip:AddLine("From " .. self.who, 0.8, 0.8, 0.8) end
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() GameTooltip:Hide() end)
	pins[i] = p
	return p
end

local function refresh()
	local c = canvas()
	if not c then return end
	local show = shareOn()
	local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
	local sc = WorldMapFrame.ScrollContainer
	local scale = sc and sc.GetCanvasScale and sc:GetCanvasScale() or 1
	if type(scale) ~= "number" or scale <= 0 then scale = 1 end
	local w, h = c:GetWidth(), c:GetHeight()
	local list = {}
	if show and type(mapID) == "number" then
		for name, byMap in pairs(store()) do
			local marks = type(byMap) == "table" and byMap[mapID]
			if type(marks) == "table" then
				for _, n in ipairs(marks) do
					if type(n) == "table" and type(n.x) == "number" and type(n.y) == "number" then
						list[#list + 1] = { x = n.x, y = n.y, label = n.label, who = name }
					end
				end
			end
		end
	end
	for i, n in ipairs(list) do
		local p = pinFrame(i, c)
		p:SetScale(1 / scale)
		p:SetFrameLevel(c:GetFrameLevel() + 2000)
		p:ClearAllPoints()
		p:SetPoint("CENTER", c, "TOPLEFT", n.x * w * scale, -n.y * h * scale)
		p.markLabel, p.who = n.label or "Marker", n.who
		p.label:SetText(n.label or "")
		p:Show()
	end
	for i = #list + 1, #pins do
		pins[i].markLabel, pins[i].who = nil, nil
		pins[i]:Hide()
	end
end

ns.MapShareRefresh = refresh

local function apply(name, blob)
	local byMap = {}
	if type(blob) == "string" and blob ~= "" then
		for piece in blob:gmatch("[^;]+") do
			local id, x, y, label = piece:match("^(%d+),([%d%.]+),([%d%.]+),(.*)$")
			id, x, y = tonumber(id), tonumber(x), tonumber(y)
			if id and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
				local list = byMap[id]
				if not list then
					list = {}
					byMap[id] = list
				end
				list[#list + 1] = { x = x, y = y, label = (label ~= "" and label) or "Marker" }
			end
		end
	end
	store()[name] = byMap
	refresh()
end

-- Off: do not add. The snapshot is dropped, including a clear from that person.
local function take(sender, message)
	if not shareOn() then return end
	if type(message) ~= "string" or message == "" then return end
	if not plain(message) then return end
	if isMe(sender) then return end
	local name = characterName(sender)
	if not name then return end
	local i, n, part = message:match("^m1 (%d+)/(%d+) ?(.*)$")
	i, n = tonumber(i), tonumber(n)
	if not i or not n or i < 1 or n < 1 or i > n or n > 40 then return end
	local box = inbox[name]
	if not box or box.n ~= n or i == 1 then
		box = { n = n, parts = {} }
		inbox[name] = box
	end
	box.parts[i] = part or ""
	local blob = ""
	for k = 1, n do
		if box.parts[k] == nil then return end
		blob = blob .. box.parts[k]
	end
	inbox[name] = nil
	apply(name, blob)
end

local function registerPrefix()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
	elseif RegisterAddonMessagePrefix then
		pcall(RegisterAddonMessagePrefix, PREFIX)
	end
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("CHAT_MSG_ADDON")
driver:SetScript("OnEvent", function(_, event, prefix, message, _, sender)
	if event == "CHAT_MSG_ADDON" then
		if prefix == PREFIX then take(sender, message) end
		return
	end
	if driver.started then return end
	driver.started = true
	registerPrefix()
	if C_Timer and C_Timer.After then C_Timer.After(2, publish) end
end)

if C_Timer and C_Timer.NewTicker then
	C_Timer.NewTicker(EVERY, publish)
end

if ns.OnFeatureChanged then
	ns.OnFeatureChanged(function(key)
		if key == "mapShare" then
			refresh()
			if shareOn() then
				lastBody = nil
				publish()
			end
		end
	end)
end
