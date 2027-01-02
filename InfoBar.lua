--------------------------------------------------------------------------------
-- All For One: Retail: barra info
--   Una riga con le informazioni che scegli tu. Ogni voce è larga quanto il suo
--   testo più lungo visto finora (al massimo width): la barra resta stretta e
--   non si muove quando cambiano i valori.
--   Tasto destro: scegli le voci.
--   Click su una voce: apre la finestra collegata.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme
local muted, grade = Theme.Muted, Theme.Grade

local bar
local cells = {}
local sessionStart = GetTime()

local GAP, PAD, HEIGHT = 12, 10, 27

local function clock(seconds)
	local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
	if h > 0 then return string.format("%dh %02dm", h, m) end
	return m .. "m"
end

-- Le finestre di Blizzard si aprono da qui solo fuori dal combattimento.
local function open(fn, ...)
	if InCombatLockdown() then ns.Print("disponibile fuori dal combattimento.") return end
	Safe.Call(fn, ...)
end
local function character() open(ToggleCharacter, "PaperDollFrame") end
local function bags() ns.Bags.Toggle() end

local ITEMS = {
	{ key = "clock", width = 44, label = "Ora", value = function() return date("%H:%M") end },
	{ key = "fps", width = 60, label = "FPS", value = function()
		local fps = math.floor(GetFramerate() + 0.5)
		return grade(fps, 50, 25) .. fps .. "|r" .. muted(" fps")
	end },
	{ key = "latency", width = 66, label = "Latenza", value = function()
		local _, _, home, world = GetNetStats()
		local ms = math.max(home or 0, world or 0)
		return grade(-ms, -100, -250) .. ms .. "|r" .. muted(" ms")
	end },
	{ key = "gold", width = 104, label = "Oro", click = bags, tip = "Click: borse", value = function()
		local gold = math.floor((GetMoney() or 0) / 10000)
		return "|cffffd100" .. BreakUpLargeNumbers(gold) .. "|r" .. muted(" oro")
	end },
	{ key = "bags", width = 96, label = "Borse", click = bags, tip = "Click: borse (posti liberi / totali)", value = function()
		local free, total = 0, 0
		for bag = 0, NUM_BAG_SLOTS do
			free = free + (Safe.Call(C_Container.GetContainerNumFreeSlots, bag) or 0)
			total = total + (Safe.Call(C_Container.GetContainerNumSlots, bag) or 0)
		end
		if total == 0 then return end
		return muted("Borse ") .. grade(free / total, 0.3, 0.1) .. free .. "|r" .. muted("/" .. total)
	end },
	{ key = "durability", width = 88, label = "Durabilità", click = character, tip = "Il pezzo più rovinato. Click: personaggio", value = function()
		local lowest
		for slot = 1, 18 do
			local cur, max = Safe.Call(GetInventoryItemDurability, slot)
			if Safe.Numbers(cur, max) and max > 0 then lowest = math.min(lowest or 1, cur / max) end
		end
		if not lowest then return end
		return muted("Durab. ") .. grade(lowest, 0.5, 0.2) .. math.floor(lowest * 100 + 0.5) .. "%|r"
	end },
	{ key = "ilvl", width = 76, label = "Livello oggetti", click = character, tip = "Click: personaggio", value = function()
		local overall, equipped = Safe.Call(GetAverageItemLevel)
		if not Safe.Numbers(overall, equipped) then return end
		return muted("Ogg. ") .. math.floor(equipped)
	end },
	{ key = "spec", width = 116, label = "Specializzazione", value = function()
		local index = Safe.Call(C_SpecializationInfo.GetSpecialization)
		local _, name = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, index)
		return name
	end },
	{ key = "keystone", width = 190, label = "Chiave Mitica+", value = function()
		local level = Safe.Call(C_MythicPlus.GetOwnedKeystoneLevel)
		if not level or level == 0 then return end
		local name = Safe.Call(C_ChallengeMode.GetMapUIInfo, Safe.Call(C_MythicPlus.GetOwnedKeystoneChallengeMapID))
		return muted("Chiave ") .. "|cffa335ee+" .. level .. "|r" .. (name and (" " .. name) or "")
	end },
	{ key = "vault", width = 86, label = "Gran Banca (premio da ritirare)", value = function()
		if Safe.Call(C_WeeklyRewards.HasAvailableRewards) then return "|cff40d959Gran Banca!|r" end
	end },
	{ key = "xp", width = 104, label = "Esperienza (fino al livello massimo)", value = function()
		if UnitLevel("player") >= GetMaxLevelForPlayerExpansion() then return end
		local xp, max = UnitXP("player"), UnitXPMax("player")
		if not Safe.Numbers(xp, max) or max == 0 then return end
		local rested = GetXPExhaustion()
		return muted("XP ") .. string.format("%d%%", xp / max * 100)
			.. (rested and rested > 0 and string.format(" |cff7fb2ff+%.0f%%|r", rested / max * 100) or "")
	end },
	{ key = "zone", width = 170, label = "Zona", value = function()
		local sub = GetSubZoneText()
		return sub ~= "" and sub or GetZoneText()
	end },
	{ key = "coords", width = 88, label = "Coordinate", value = function()
		local _, x, y = ns.Nav.PlayerMap()
		if x then return string.format("%d, %d", x * 100 + 0.5, y * 100 + 0.5) end
	end },
	{ key = "speed", width = 76, label = "Velocità", value = function()
		local speed = Safe.Value(GetUnitSpeed("player")) -- in combattimento può essere segreta
		if speed then return muted("Vel. ") .. string.format("%d%%", speed / 7 * 100 + 0.5) end
	end },
	{ key = "friends", width = 64, label = "Amici online", value = function()
		local _, online = Safe.Call(BNGetNumFriends)
		return muted("Amici ") .. ((online or 0) + (Safe.Call(C_FriendList.GetNumOnlineFriends) or 0))
	end },
	{ key = "guild", width = 64, label = "Gilda online", value = function()
		if not IsInGuild() then return end
		local _, _, online = Safe.Call(GetNumGuildMembers)
		return muted("Gilda ") .. (online or 0)
	end },
	{ key = "mail", width = 50, label = "Posta nuova", value = function() if HasNewMail() then return "|cffffd100Posta!|r" end end },
	{ key = "session", width = 110, label = "Durata sessione", value = function()
		return muted("Sessione ") .. clock(GetTime() - sessionStart)
	end },
}

local update
local widest = 0
local widths, ruler = {}, nil

-- Le cifre contano tutte come uno zero, così 11 e 88 occupano lo stesso posto.
local function widthOf(item, text)
	ruler:SetText((text:gsub("%d", "0")))
	local w = math.min(item.width, math.ceil(ruler:GetStringWidth()) + 2)
	widths[item.key] = math.max(widths[item.key] or 0, w)
	return widths[item.key]
end

local function openMenu()
	MenuUtil.CreateContextMenu(bar, function(_, root)
		root:CreateTitle("Barra info")
		for _, item in ipairs(ITEMS) do
			root:CreateCheckbox(item.label,
				function() return ns.db.info.items[item.key] end,
				function() ns.db.info.items[item.key] = not ns.db.info.items[item.key] widest = 0 wipe(widths) update() end)
		end
	end)
end

local function cellFor(i)
	local c = cells[i]
	if c then return c end
	c = CreateFrame("Button", nil, bar)
	c:SetHeight(HEIGHT - 6)
	c.text = Theme.Text(c, "GameFontHighlight")
	c.text:SetPoint("LEFT")
	c.text:SetPoint("RIGHT")
	c.text:SetJustifyH("CENTER")
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	c:SetScript("OnClick", function(self, button)
		if button == "RightButton" then openMenu() elseif self.item.click then self.item.click() end
	end)
	c:SetScript("OnEnter", function(self)
		Theme.Tooltip(self, "ANCHOR_BOTTOM", self.item.label, self.text:GetText(), self.item.tip, "Tasto destro: scegli le voci")
	end)
	c:SetScript("OnLeave", GameTooltip_Hide)
	bar.mover.handle(c)
	cells[i] = c
	return c
end

function update()
	if not bar then return end
	local on = ns.Enabled("info")
	bar:SetShown(on)
	if not on then return end
	local x, used = 0, 0
	for _, item in ipairs(ITEMS) do
		local ok, text = false, nil
		if ns.db.info.items[item.key] then ok, text = pcall(item.value) end
		if ok and text and text ~= "" then
			used = used + 1
			local c = cellFor(used)
			c.item = item
			c.text:SetText(text)
			local width = widthOf(item, text)
			c:SetWidth(width)
			c.x = x
			c:Show()
			x = x + width + GAP
		end
	end
	for i = used + 1, #cells do cells[i]:Hide() end
	-- La barra non si restringe se una voce sparisce (posta, chiave...): le
	-- altre restano centrate. Torna su misura quando cambi le voci.
	local content = x - GAP
	widest = math.max(widest, content, 60)
	for i = 1, used do
		cells[i]:ClearAllPoints()
		cells[i]:SetPoint("LEFT", bar, "LEFT", (widest - content) / 2 + PAD + cells[i].x, 0)
	end
	bar:SetSize(widest + 2 * PAD, HEIGHT)
	bar:SetScale(math.min(1, (UIParent:GetWidth() - 20) / (widest + 2 * PAD)))
end

ns.OnLogin(function()
	bar = Theme.Panel("RetailBetaInfoBar", UIParent, 0.7)
	bar:SetSize(400, HEIGHT)
	ruler = Theme.Text(bar, "GameFontHighlight")
	ruler:Hide()
	bar:SetFrameStrata("LOW")
	bar.mover = ns.Movable(bar, "info", "Barra info", { "TOP", UIParent, "TOP", 0, -2 })
	bar:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then openMenu() end end)
	update()
	C_Timer.NewTicker(1, update)
end)

ns.Module({
	key = "info", where = true, group = "Interfaccia", name = "Barra info", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
	desc = "Una riga con oro, durabilità, livello oggetti, chiave Mitica+ e altro. Tasto destro sulla barra: scegli le voci.",
	onChange = function() update() end,
	options = { { type = "button", label = "Scegli le voci", click = function() if bar and bar:IsShown() then openMenu() end end } },
})
