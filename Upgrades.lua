--------------------------------------------------------------------------------
-- All For One: oggetti migliori
--   Quando ti arriva un oggetto che per Pawn è migliore di quello che porti,
--   compare un riquadro con "Equipaggia" e "No". Non si equipaggia niente
--   senza il tuo click. Il giudizio (e la specializzazione) è di Pawn.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local seen = {}     -- link già valutati (o rifiutati) in questa sessione
local queue = {}    -- proposte in attesa
local ready = false -- il primo giro segna quello che avevi già, senza proporlo
local frame

local function enabled()
	return ns.db.qol.upgrades and type(PawnIsItemAnUpgrade) == "function" and type(PawnGetItemData) == "function"
end

local function eachBagItem(fn)
	if not (C_Container and C_Container.GetContainerItemInfo) then return end
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, Safe.Call(C_Container.GetContainerNumSlots, bag) or 0 do
			local info = Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
			if info and info.hyperlink then fn(info) end
		end
	end
end

local function equippable(link)
	local _, _, _, loc = C_Item.GetItemInfoInstant(link)
	return loc and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" and loc ~= "INVTYPE_BAG"
		and loc ~= "INVTYPE_AMMO" and loc ~= "INVTYPE_QUIVER" and loc ~= "INVTYPE_TABARD" and loc ~= "INVTYPE_BODY"
end

-- Ritorna la proposta, false se non è meglio, nil se non si può ancora dire
-- (dati non arrivati, o livello troppo basso: si riprova più avanti).
local function evaluate(info)
	local link = info.hyperlink
	local name, _, quality, _, minLevel, _, _, _, _, icon, _, _, _, bindType = C_Item.GetItemInfo(link)
	if not name then return nil end
	if minLevel and minLevel > (UnitLevel("player") or 0) then return nil end
	if C_PlayerInfo and C_PlayerInfo.CanUseItem and info.itemID
		and Safe.Call(C_PlayerInfo.CanUseItem, info.itemID) == false then
		return false
	end
	local ok, item = pcall(PawnGetItemData, link)
	if not (ok and item and item.Link) then return nil end
	local okU, upgrades = pcall(PawnIsItemAnUpgrade, item)
	if not okU then return nil end
	local best
	for _, u in ipairs(upgrades or {}) do
		if u.PercentUpgrade and (not best or u.PercentUpgrade > best.PercentUpgrade) then best = u end
	end
	if not best then return false end
	return {
		link = link, name = name, quality = quality, icon = icon,
		percent = best.PercentUpgrade, scale = best.LocalizedScaleName,
		replaces = best.ExistingItemLink,
		bindsOnEquip = bindType == 2 and not info.isBound,
	}
end

--------------------------------------------------------------------------------
-- Il riquadro
--------------------------------------------------------------------------------

local showNext

local function inBags(link)
	local found = false
	eachBagItem(function(info) if info.hyperlink == link then found = true end end)
	return found
end

-- Per anelli, ninnoli e armi a una mano: lo slot di quello che va sostituito.
local function slotOf(link)
	local id = link and C_Item.GetItemInfoInstant(link)
	if not id then return end
	for slot = 11, 17 do
		if slot ~= 15 and Safe.Call(GetInventoryItemID, "player", slot) == id then return slot end
	end
end

local function dismiss()
	table.remove(queue, 1)
	frame:Hide()
	showNext()
end

local function equip()
	local p = queue[1]
	if not p then return end
	if InCombatLockdown() then
		ns.Print("non si può cambiare equipaggiamento in combattimento.")
		return
	end
	local fn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
	if fn then
		-- Se l'oggetto si vincola, la conferma di Blizzard compare comunque.
		local slot = slotOf(p.replaces)
		if slot then fn(p.link, slot) else fn(p.link) end
	end
	dismiss()
end

local function button(parent, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(118, 22)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.09)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.10)
	local fs = b:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(fs, 12, "")
	fs:SetPoint("CENTER")
	fs:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

local function build()
	local f = CreateFrame("Frame", "AFOUpgrade", UIParent)
	f:SetSize(270, 128)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.upgradePoint = ns.SavePoint(self)
	end)
	Theme.Window(f, 26)
	ns.RestorePoint(f, ns.db.upgradePoint, { "CENTER", UIParent, "CENTER", 0, -120 })

	local title = f:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 12, -7)
	title:SetText("Oggetto migliore")

	local item = CreateFrame("Button", nil, f)
	item:SetPoint("TOPLEFT", 12, -34)
	item:SetPoint("TOPRIGHT", -12, -34)
	item:SetHeight(34)
	item:SetScript("OnEnter", function(self)
		local p = queue[1]
		if not p then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetHyperlink(p.link)
		GameTooltip:Show()
	end)
	item:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.icon = item:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(32, 32)
	f.icon:SetPoint("LEFT")
	f.name = item:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.name, 12, "")
	f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -2)
	f.name:SetPoint("RIGHT")
	f.name:SetJustifyH("LEFT")
	f.name:SetWordWrap(false)
	f.gain = item:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.gain, 11, "")
	f.gain:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 2)
	f.gain:SetPoint("RIGHT")
	f.gain:SetJustifyH("LEFT")
	f.gain:SetWordWrap(false)

	f.warn = f:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.warn, 11, "")
	f.warn:SetPoint("TOPLEFT", 12, -74)
	f.warn:SetTextColor(1, 0.45, 0.35)
	f.warn:SetText("Si vincola a te: poi non si può più vendere.")

	local yes = button(f, "Equipaggia", equip)
	yes:SetPoint("BOTTOMLEFT", 12, 10)
	local no = button(f, "No", dismiss)
	no:SetPoint("BOTTOMRIGHT", -12, 10)
	f:Hide()
	frame = f
end

function showNext()
	if InCombatLockdown() then return end
	while queue[1] and not inBags(queue[1].link) do table.remove(queue, 1) end
	local p = queue[1]
	if not p then
		if frame then frame:Hide() end
		return
	end
	if not frame then build() end
	local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[p.quality or 1]
	frame.icon:SetTexture(p.icon)
	frame.name:SetText((color and color.hex or "") .. p.name .. "|r")
	-- Pawn dà numeri enormi quando lo slot è vuoto.
	local gain = p.percent >= 10 and "Slot libero o molto meglio"
		or string.format("+%d%%", math.max(1, math.floor(p.percent * 100 + 0.5)))
	frame.gain:SetText(Theme.Hex(Theme.colors.done) .. gain .. "|r  " .. Theme.Hex(Theme.colors.muted) .. (p.scale or "") .. "|r")
	frame.warn:SetShown(p.bindsOnEquip)
	frame:Show()
end

--------------------------------------------------------------------------------
-- Quando guardare le borse
--------------------------------------------------------------------------------

local function scan()
	if not (ready and enabled()) then return end
	eachBagItem(function(info)
		local link = info.hyperlink
		if seen[link] or not equippable(link) then return end
		local p = evaluate(info)
		if p == nil then return end
		seen[link] = true
		if p then queue[#queue + 1] = p end
	end)
	showNext()
end

local pending = false
local function soon()
	if pending then return end
	pending = true
	C_Timer.After(1, function()
		pending = false
		scan()
	end)
end

ns.OnLogin(function()
	C_Timer.After(6, function()
		eachBagItem(function(info) seen[info.hyperlink] = true end)
		ready = true
	end)
end)

ns.On("BAG_UPDATE_DELAYED", soon)
ns.On("GET_ITEM_INFO_RECEIVED", function() if queue[1] == nil then soon() end end)
ns.On("PLAYER_LEVEL_UP", soon)
ns.On("PLAYER_EQUIPMENT_CHANGED", function()
	-- Con l'equipaggiamento nuovo le proposte in attesa vanno ricontrollate.
	for i = #queue, 1, -1 do
		local link = queue[i].link
		table.remove(queue, i)
		seen[link] = nil
	end
	if frame then frame:Hide() end
	soon()
end)
ns.On("PLAYER_REGEN_DISABLED", function() if frame then frame:Hide() end end)
ns.On("PLAYER_REGEN_ENABLED", soon)

ns.Command("upgrade", "cerca nelle borse oggetti migliori di quelli che porti", function()
	if not enabled() then
		ns.Print("serve Pawn attivo e l'opzione accesa nelle impostazioni.")
		return
	end
	ready = true
	wipe(seen)
	wipe(queue)
	scan()
	if not queue[1] then ns.Print("nelle borse non c'è niente di meglio (per Pawn).") end
end)

ns.Toggle("Comodità", "Proponi di equipaggiare gli oggetti migliori", "qol", "upgrades", function(v)
	if v then soon() elseif frame then wipe(queue) frame:Hide() end
end, "Serve Pawn. Compare un riquadro: decidi tu con un click.")
