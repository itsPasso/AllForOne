--------------------------------------------------------------------------------
-- All For One: pannello info
--   Un riquadro spostabile con le informazioni che scegli tu:
--   ora, fps, latenza, oro, borse, durabilità, XP, XP all'ora, zona,
--   coordinate, velocità, amici e gilda online, munizioni, posta, durata
--   della sessione.
--   * Tasto destro sul pannello: menu per accendere e spegnere le voci e per
--     passare da orizzontale a verticale.
--   * Click su una voce: apre la finestra collegata (borse, personaggio,
--     amici, gilda, mappa, calendario...).
--   * Shift + trascina (o /afo unlock) per spostarlo.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Info = {}
ns.InfoPanel = Info

local panel
local cells = {}
local NUM_BAGS = NUM_BAG_SLOTS or 4
local sessionStart = GetTime()
local xpStart, xpStartTime

local muted = function(s) return Theme.Hex(Theme.colors.muted) .. s .. "|r" end

local function color(p)
	if p >= 50 then return "|cff7be08f" end
	if p >= 20 then return "|cffffcc44" end
	return "|cffff5555"
end

local function money(copper)
	local g = math.floor(copper / 10000)
	local s = math.floor((copper % 10000) / 100)
	local c = copper % 100
	if g > 0 then
		return string.format("|cffffd24d%d|r%s |cffd0d0d0%d|r%s", g, muted("g"), s, muted("s"))
	end
	return string.format("|cffd0d0d0%d|r%s |cffe8a060%d|r%s", s, muted("s"), c, muted("c"))
end

local function clock(seconds)
	seconds = math.floor(seconds)
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	if h > 0 then return string.format("%dh %02dm", h, m) end
	return string.format("%dm", m)
end

local function open(fn, ...)
	if type(fn) == "function" and not InCombatLockdown() then pcall(fn, ...) end
end

--------------------------------------------------------------------------------
-- Le voci: key, etichetta nel menu, funzione che restituisce il testo,
-- click e tooltip facoltativi.
--------------------------------------------------------------------------------

-- Munizioni nelle borse (classe oggetto 6 = proiettili).
local function bagAmmo()
	local total = 0
	if not (C_Container and C_Item and C_Item.GetItemInfoInstant) then return total end
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, Safe.Call(C_Container.GetContainerNumSlots, bag) or 0 do
			local info = Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
			if info and info.itemID then
				local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(info.itemID)
				if classID == 6 then total = total + (info.stackCount or 0) end
			end
		end
	end
	return total
end

local ITEMS = {
	{
		key = "clock", label = "Ora",
		value = function() return date("%H:%M") end,
	},
	{
		key = "fps", label = "FPS",
		value = function()
			local fps = math.floor((GetFramerate and GetFramerate() or 0) + 0.5)
			local c = fps >= 50 and "|cff7be08f" or fps >= 25 and "|cffffcc44" or "|cffff5555"
			return c .. fps .. "|r" .. muted(" fps")
		end,
	},
	{
		key = "latency", label = "Latenza",
		value = function()
			if not GetNetStats then return end
			local _, _, home, world = GetNetStats()
			local ms = math.max(home or 0, world or 0)
			local c = ms < 100 and "|cff7be08f" or ms < 250 and "|cffffcc44" or "|cffff5555"
			return c .. ms .. "|r" .. muted(" ms")
		end,
	},
	{
		key = "gold", label = "Oro",
		value = function() return money(GetMoney() or 0) end,
		click = function() if ns.Bags then ns.Bags.Toggle() end end,
		tip = "Click: borse",
	},
	{
		key = "bags", label = "Borse",
		value = function()
			if not C_Container then return end
			local free, total = 0, 0
			for bag = 0, NUM_BAGS do
				free = free + (Safe.Call(C_Container.GetContainerNumFreeSlots, bag) or 0)
				total = total + (Safe.Call(C_Container.GetContainerNumSlots, bag) or 0)
			end
			if total == 0 then return end
			return muted("Borse ") .. color(free / total * 100) .. free .. "|r" .. muted("/" .. total)
		end,
		click = function() if ns.Bags then ns.Bags.Toggle() end end,
		tip = "Click: borse (posti liberi / totali)",
	},
	{
		key = "durability", label = "Durabilità",
		value = function()
			local lowest
			for slot = 1, 18 do
				local cur, max = Safe.Call(GetInventoryItemDurability, slot)
				if Safe.Numbers(cur, max) and max > 0 then
					local pct = cur / max * 100
					if not lowest or pct < lowest then lowest = pct end
				end
			end
			if not lowest then return end
			return muted("Durab. ") .. color(lowest) .. math.floor(lowest + 0.5) .. "%|r"
		end,
		tip = "Il pezzo più rovinato",
	},
	{
		key = "xp", label = "Esperienza",
		value = function()
			local maxLevel = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()) or 60
			if (UnitLevel("player") or 1) >= maxLevel then return end
			local xp, xpMax = Safe.Value(UnitXP("player")), Safe.Value(UnitXPMax("player"))
			if not (xp and xpMax and xpMax > 0) then return end
			local s = muted("XP ") .. string.format("%.1f%%", xp / xpMax * 100)
			local rested = GetXPExhaustion and GetXPExhaustion()
			if rested and rested > 0 then s = s .. string.format(" |cff7fb2ff+%.0f%%|r", rested / xpMax * 100) end
			return s
		end,
	},
	{
		key = "xphour", label = "XP all'ora e tempo al livello",
		value = function()
			local xp, xpMax = Safe.Value(UnitXP("player")), Safe.Value(UnitXPMax("player"))
			if not (xp and xpMax and xpStart and xpStartTime) then return end
			local gained = Info.xpGained or 0
			local elapsed = GetTime() - xpStartTime
			if elapsed < 60 or gained <= 0 then return muted("XP/h ") .. "-" end
			local perHour = gained / elapsed * 3600
			local left = (xpMax - xp) / perHour * 3600
			return muted("XP/h ") .. string.format("%.1fk", perHour / 1000) .. muted("  liv. tra ") .. clock(left)
		end,
		tip = "Calcolato dall'inizio della sessione",
	},
	{
		key = "zone", label = "Zona",
		value = function()
			local sub = GetSubZoneText and GetSubZoneText() or ""
			local zone = GetZoneText and GetZoneText() or ""
			local name = (sub ~= "" and sub) or zone
			if name == "" then return end
			local pvp = GetZonePVPInfo and GetZonePVPInfo()
			local c = pvp == "friendly" and "|cff7be08f" or pvp == "hostile" and "|cffff6060"
				or pvp == "sanctuary" and "|cff8fd0ff" or (pvp == "contested" and "|cffffcc44") or "|cffffffff"
			return c .. name .. "|r"
		end,
	},
	{
		key = "coords", label = "Coordinate",
		value = function()
			local _, x, y = ns.Nav.PlayerMap()
			if not x then return end
			return string.format("%.1f, %.1f", x * 100, y * 100)
		end,
	},
	{
		key = "speed", label = "Velocità",
		value = function()
			local speed = Safe.Value(GetUnitSpeed and GetUnitSpeed("player"))
			if not speed then return end
			return muted("Vel. ") .. string.format("%d%%", speed / 7 * 100 + 0.5)
		end,
	},
	{
		key = "friends", label = "Amici online",
		value = function()
			local n = 0
			if C_FriendList and C_FriendList.GetNumOnlineFriends then n = n + (Safe.Call(C_FriendList.GetNumOnlineFriends) or 0) end
			if BNGetNumFriends then
				local _, online = Safe.Call(BNGetNumFriends)
				n = n + (online or 0)
			end
			return muted("Amici ") .. n
		end,
	},
	{
		key = "guild", label = "Gilda online",
		value = function()
			if not (IsInGuild and IsInGuild()) then return end
			local _, _, online = Safe.Call(GetNumGuildMembers)
			return muted("Gilda ") .. (online or 0)
		end,
	},
	{
		key = "ammo", label = "Munizioni (cacciatore)",
		value = function()
			local _, class = UnitClass("player")
			-- Nello slot delle munizioni c'è qualcosa? A slot vuoto il conteggio
			-- non è affidabile, quindi si guarda prima l'oggetto.
			local count = 0
			if Safe.Call(GetInventoryItemID, "player", 0) then
				count = Safe.Call(GetInventoryItemCount, "player", 0) or 0
			end
			if count > 0 then
				local c = count > 400 and "|cff7be08f" or count > 150 and "|cffffcc44" or "|cffff5555"
				return muted("Frecce ") .. c .. count .. "|r"
			end
			if class ~= "HUNTER" then return end
			-- Slot vuoto: quelle comprate possono essere ancora solo nelle borse.
			local spare = bagAmmo()
			if spare > 0 then
				return muted("Frecce ") .. "|cffff5555" .. spare .. " da equipaggiare|r"
			end
			return muted("Frecce ") .. "|cffff55550|r"
		end,
	},
	{
		key = "mail", label = "Posta nuova",
		value = function()
			if HasNewMail and HasNewMail() then return "|cffffd24dPosta!|r" end
		end,
	},
	{
		key = "session", label = "Durata sessione",
		value = function() return muted("Sessione ") .. clock(GetTime() - sessionStart) end,
	},
}

--------------------------------------------------------------------------------
-- Disegno
--------------------------------------------------------------------------------

local PAD_X, GAP, ROW_H = 10, 14, 18

local function cellFor(i)
	local c = cells[i]
	if c then return c end
	c = CreateFrame("Button", nil, panel)
	c:SetHeight(ROW_H)
	c.text = Theme.Text(c, 12)
	c.text:SetWordWrap(false)
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	c:SetScript("OnClick", function(self, button)
		if button == "RightButton" then Info.ToggleMenu() return end
		if self.item and self.item.click then self.item.click() end
	end)
	c:SetScript("OnEnter", function(self)
		if not (self.item and self.item.tip) then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(self.item.label, 1, 1, 1)
		GameTooltip:AddLine(self.item.tip, 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Il trascinamento passa al pannello.
	c:RegisterForDrag("LeftButton")
	c:SetScript("OnDragStart", function() panel:GetScript("OnDragStart")(panel) end)
	c:SetScript("OnDragStop", function() panel:GetScript("OnDragStop")(panel) end)
	cells[i] = c
	return c
end

function Info.Update()
	if not (panel and panel:IsShown()) then return end
	local cfg = ns.db.info
	local vertical = cfg.vertical
	local used = 0
	local x, y, maxW = PAD_X, -4, 0
	local wrap = (not vertical) and not cfg.fullWidth and cfg.wrapWidth
	local rows = 1
	for _, item in ipairs(ITEMS) do
		if cfg.items[item.key] then
			local ok, text = pcall(item.value)
			if ok and text and text ~= "" then
				used = used + 1
				local c = cellFor(used)
				c.item = item
				c.text:SetText(text)
				c.text:ClearAllPoints()
				c.text:SetPoint("LEFT", 0, 0)
				local w = math.ceil(c.text:GetStringWidth()) + 2
				c:SetWidth(w)
				if wrap and x > PAD_X and x + w > wrap - PAD_X then
					x, y, rows = PAD_X, y - ROW_H, rows + 1
				end
				c:ClearAllPoints()
				c:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
				c.afoX, c.afoY = x, y
				c:Show()
				if vertical then
					y = y - ROW_H
					maxW = math.max(maxW, w)
				else
					x = x + w + GAP
				end
			end
		end
	end
	for i = used + 1, #cells do cells[i]:Hide() end
	if vertical then
		panel:SetSize(math.max(maxW + PAD_X * 2, 80), math.max(-y + 5, 28))
	elseif cfg.fullWidth then
		-- Da parte a parte dello schermo, voci centrate (come la barra XP).
		local W = UIParent:GetWidth() / (panel:GetScale() or 1)
		local contentW = x - GAP + PAD_X
		local off = math.max(0, (W - contentW) / 2 - PAD_X)
		for i = 1, used do
			local c = cells[i]
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", panel, "TOPLEFT", c.afoX + off, c.afoY)
		end
		panel:SetSize(W, ROW_H + 8)
	elseif wrap then
		panel:SetSize(wrap, rows * ROW_H + 8)
	else
		panel:SetSize(math.max(x - GAP + PAD_X, 80), ROW_H + 8)
	end
end

--------------------------------------------------------------------------------
-- Menu con le voci da accendere e spegnere
--------------------------------------------------------------------------------

local menu

local function buildMenu()
	menu = CreateFrame("Frame", "AFOInfoMenu", UIParent)
	menu:SetFrameStrata("DIALOG")
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	Theme.Window(menu, 24)
	tinsert(UISpecialFrames, "AFOInfoMenu")
	local title = Theme.Text(menu, 13)
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 12, -7)
	title:SetText("Pannello info")

	local entries = {}
	local function addEntry(label, get, set)
		local b = CreateFrame("Button", nil, menu)
		b:SetSize(230, 20)
		b:SetPoint("TOPLEFT", 8, -30 - #entries * 20)
		local box = b:CreateTexture(nil, "ARTWORK")
		box:SetTexture(Theme.white)
		box:SetSize(12, 12)
		box:SetPoint("LEFT", 2, 0)
		local text = Theme.Text(b, 12)
		text:SetPoint("LEFT", box, "RIGHT", 8, 0)
		text:SetText(label)
		local hl = b:CreateTexture(nil, "BACKGROUND")
		hl:SetTexture(Theme.white)
		hl:SetVertexColor(1, 1, 1, 0.05)
		hl:SetAllPoints()
		hl:Hide()
		b:SetScript("OnEnter", function() hl:Show() end)
		b:SetScript("OnLeave", function() hl:Hide() end)
		local function sync()
			local a = Theme.colors.accent
			if get() then box:SetVertexColor(a[1], a[2], a[3], 1) else box:SetVertexColor(0.2, 0.21, 0.25, 1) end
		end
		b:SetScript("OnClick", function() set(not get()) sync() Info.Update() end)
		b.sync = sync
		entries[#entries + 1] = b
	end

	for _, item in ipairs(ITEMS) do
		addEntry(item.label,
			function() return ns.db.info.items[item.key] end,
			function(v) ns.db.info.items[item.key] = v end)
	end
	addEntry("Pannello verticale",
		function() return ns.db.info.vertical end,
		function(v) ns.db.info.vertical = v end)

	menu:SetSize(246, 38 + #entries * 20)
	menu:SetScript("OnShow", function() for _, e in ipairs(entries) do e.sync() end end)
	menu:Hide()
end

function Info.ToggleMenu()
	if not menu then buildMenu() end
	if menu:IsShown() then menu:Hide() return end
	menu:ClearAllPoints()
	local _, py = panel:GetCenter()
	if py and py > UIParent:GetHeight() / 2 then
		menu:SetPoint("TOP", panel, "BOTTOM", 0, -6)
	else
		menu:SetPoint("BOTTOM", panel, "TOP", 0, 6)
	end
	menu:Show()
end

--------------------------------------------------------------------------------
-- Pannello
--------------------------------------------------------------------------------

local function build()
	if ns.Theme.style == "oro" then PAD_X = 14 end
	panel = CreateFrame("Frame", "AFOInfoPanel", UIParent)
	panel:SetFrameStrata("LOW")
	panel:SetClampedToScreen(true)
	panel:SetMovable(true)
	panel:EnableMouse(true)
	panel:RegisterForDrag("LeftButton")
	panel:SetScale(ns.db.info.scale or 1)
	ns.RestorePoint(panel, ns.db.info.point, { "TOP", UIParent, "TOP", 0, 0 })
	panel:SetScript("OnDragStart", function(self)
		if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end
	end)
	panel:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.info.point = ns.SavePoint(self)
	end)
	panel:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" then Info.ToggleMenu() end
	end)
	Theme.Panel(panel)
	Theme.Shadow(panel)

	ns.RegisterMover(panel, "Pannello info")
	ns.Listen("POSITIONS_RESET", function()
		ns.db.info.point = nil
		ns.RestorePoint(panel, nil, { "TOP", UIParent, "TOP", 0, 0 })
	end)
	panel:SetShown(ns.db.info.enabled)
	Info.Update()
	C_Timer.NewTicker(2, Info.Update)
end

ns.OnLogin(function()
	xpStart = Safe.Value(UnitXP("player"))
	xpStartTime = GetTime()
	Info.xpGained = 0
	build()
end)

-- XP guadagnata nella sessione (anche attraverso i passaggi di livello).
local lastXP, lastMax
ns.On("PLAYER_XP_UPDATE", function()
	local xp, xpMax = Safe.Value(UnitXP("player")), Safe.Value(UnitXPMax("player"))
	if not (xp and xpMax) then return end
	if lastXP then
		local diff = xp - lastXP
		if diff < 0 and lastMax then diff = (lastMax - lastXP) + xp end
		Info.xpGained = (Info.xpGained or 0) + math.max(diff, 0)
	end
	lastXP, lastMax = xp, xpMax
	Info.Update()
end)
ns.OnLogin(function()
	lastXP, lastMax = Safe.Value(UnitXP("player")), Safe.Value(UnitXPMax("player"))
end)
for _, e in ipairs({ "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "UPDATE_INVENTORY_DURABILITY", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "UPDATE_PENDING_MAIL", "PLAYER_EQUIPMENT_CHANGED" }) do
	ns.On(e, function() Info.Update() end)
end

ns.Command("info", "apre il menu del pannello info", function()
	if panel then Info.ToggleMenu() end
end)

ns.Option({
	section = "Pannello info", label = "Mostra il pannello info (tasto destro sopra per scegliere le voci)",
	get = function() return ns.db.info.enabled end,
	set = function(v)
		ns.db.info.enabled = v
		if panel then panel:SetShown(v) Info.Update() end
	end,
})
ns.Option({
	section = "Pannello info", label = "Pannello verticale",
	get = function() return ns.db.info.vertical end,
	set = function(v) ns.db.info.vertical = v Info.Update() end,
})
for _, item in ipairs(ITEMS) do
	ns.Option({
		section = "Pannello info", label = item.label,
		get = function() return ns.db.info.items[item.key] end,
		set = function(v) ns.db.info.items[item.key] = v Info.Update() end,
	})
end
