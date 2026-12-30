--------------------------------------------------------------------------------
-- All For One: Retail: comparatore di oggetti
--   Confronta quello che trovi con quello che porti. Il giudice è Pawn, che
--   conosce le statistiche migliori per ogni classe e specializzazione; senza
--   Pawn (o se lo scegli) conta il livello oggetto.
--   Se è meglio chiede "Vuoi equipaggiarlo?". Con No resta nelle borse, dove è
--   evidenziato finché rimane migliore. Senza il tuo Sì non cambia niente.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Upgrades = {}
ns.Upgrades = Upgrades

--------------------------------------------------------------------------------
-- Regole comuni
--------------------------------------------------------------------------------

-- Dove va ogni tipo di oggetto.
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
	INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_RANGED = { 16 },
	INVTYPE_RANGEDRIGHT = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
}
local TWO_HANDS = { INVTYPE_2HWEAPON = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }

-- Il tipo di armatura di ogni classe (stoffa 1, cuoio 2, maglia 3, piastre 4).
local ARMOR = {
	MAGE = 1, PRIEST = 1, WARLOCK = 1, ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2,
	HUNTER = 3, SHAMAN = 3, EVOKER = 3, WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
}
local ANY_ARMOR = { INVTYPE_CLOAK = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local PRIMARY = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", false, "ITEM_MOD_INTELLECT_SHORT" }

local function itemLevel(link) return link and Safe.Call(C_Item.GetDetailedItemLevelInfo, link) end

function Upgrades.IsGear(itemID)
	local _, _, _, equipLoc, _, class = Safe.Call(C_Item.GetItemInfoInstant, itemID)
	return (class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor) and SLOTS[equipLoc] ~= nil, equipLoc
end

-- Il pezzo più debole che porti in quel posto: slot, link, livello.
local function weakest(equipLoc)
	local slot, link, level
	for _, s in ipairs(SLOTS[equipLoc]) do
		local l = GetInventoryItemLink("player", s)
		local v = l and itemLevel(l) or 0
		if not level or v < level then slot, link, level = s, l, v end
	end
	return slot, link, level
end

-- Adatto alla tua classe e alla tua specializzazione?
local function suits(link, itemID, equipLoc)
	local _, _, _, _, _, class, subclass = Safe.Call(C_Item.GetItemInfoInstant, itemID)
	local _, playerClass = UnitClass("player")
	if class == Enum.ItemClass.Armor and not ANY_ARMOR[equipLoc] and subclass and subclass >= 1 and subclass <= 4
		and ARMOR[playerClass] and subclass ~= ARMOR[playerClass] then return false end
	local spec = Safe.Call(C_SpecializationInfo.GetSpecialization)
	local _, _, _, _, _, primary = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, spec)
	local mine, stats = PRIMARY[primary or 0], Safe.Call(C_Item.GetItemStats, link)
	if not (mine and stats) then return true end
	local has = false
	for _, key in pairs(PRIMARY) do
		if key and stats[key] then
			if key == mine then return true end
			has = true
		end
	end
	return not has
end

--------------------------------------------------------------------------------
-- Il giudizio
--------------------------------------------------------------------------------

function Upgrades.UsesPawn()
	return ns.db.upgrades.judge == "pawn" and type(PawnIsItemAnUpgrade) == "function" and type(PawnGetItemData) == "function"
end

-- Mani: non si propone un'arma a una mano al posto di una a due, e viceversa.
local function sameHands(equipLoc)
	if SLOTS[equipLoc][1] < 16 then return true end
	local link = GetInventoryItemLink("player", 16)
	if not link then return true end
	local _, _, _, current = Safe.Call(C_Item.GetItemInfoInstant, link)
	return (TWO_HANDS[current] or false) == (TWO_HANDS[equipLoc] or false)
end

-- Per livello: usato senza Pawn e per i monili, che Pawn non valuta.
local function byLevel(link, itemID, equipLoc)
	if not sameHands(equipLoc) or not suits(link, itemID, equipLoc) then return false end
	local slot, old, level = weakest(equipLoc)
	local new = itemLevel(link)
	if not new then return nil end
	if new <= level then return false end
	return { percent = level > 0 and (new - level) / level or 10, levels = new - level, slot = slot, replaces = old, byLevel = true }
end

local function byPawn(link)
	local item = Safe.Call(PawnGetItemData, link)
	if not (item and item.Link) then return nil end
	local best
	for _, u in ipairs(Safe.Call(PawnIsItemAnUpgrade, item) or {}) do
		if u.PercentUpgrade and (not best or u.PercentUpgrade > best.PercentUpgrade) then best = u end
	end
	if not best then return false end
	return { percent = best.PercentUpgrade, replaces = best.ExistingItemLink, scale = best.LocalizedScaleName }
end

local cache = {}
function Upgrades.Forget() wipe(cache) end

-- Una tabella se l'oggetto è migliore, false se non lo è, nil se il gioco non
-- ha ancora i dati per dirlo.
function Upgrades.Judge(info)
	local link = info.hyperlink
	if cache[link] ~= nil then return cache[link] end
	local gear, equipLoc = Upgrades.IsGear(info.itemID)
	if not gear then return false end
	local name, _, _, _, minLevel = C_Item.GetItemInfo(link)
	if not name then return nil end
	local r
	if (minLevel or 0) > UnitLevel("player") or Safe.Call(C_PlayerInfo.CanUseItem, info.itemID) == false then
		r = false
	elseif Upgrades.UsesPawn() and equipLoc ~= "INVTYPE_TRINKET" then
		r = byPawn(link)
	else
		r = byLevel(link, info.itemID, equipLoc)
	end
	if r and r.percent * 100 < ns.db.upgrades.minimum then r = false end
	if r ~= nil then cache[link] = r end
	return r
end

-- Per il mercante: chiaramente più debole di quello che porti? In dubbio, no.
-- I monili non si toccano mai: contano per l'effetto, non per il livello.
function Upgrades.IsWeaker(info, gap)
	local gear, equipLoc = Upgrades.IsGear(info.itemID)
	if not gear or equipLoc == "INVTYPE_TRINKET" then return false end
	local new, _, _, level = itemLevel(info.hyperlink), weakest(equipLoc)
	if not new or not level or level == 0 then return false end
	return new + gap <= level and Upgrades.Judge(info) == false
end

--------------------------------------------------------------------------------
-- La finestra "Vuoi equipaggiarlo?"
--------------------------------------------------------------------------------

local seen, queue = {}, {}
local ready, frame = false, nil
local showNext

local function eachBagItem(fn)
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, Safe.Call(C_Container.GetContainerNumSlots, bag) or 0 do
			local info = Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
			if info and info.hyperlink then fn(info, bag, slot) end
		end
	end
end

local function inBags(link)
	local found = false
	eachBagItem(function(info) if info.hyperlink == link then found = true end end)
	return found
end

-- Lo slot da sostituire: conta per anelli, monili e armi a una mano.
local function slotOf(r)
	if r.slot then return r.slot end
	if not r.replaces then return end
	for _, slot in ipairs({ 11, 12, 13, 14, 16, 17 }) do
		if GetInventoryItemLink("player", slot) == r.replaces then return slot end
	end
end

local function dismiss()
	table.remove(queue, 1)
	showNext()
end

local function equip()
	local p = queue[1]
	if not p then return end
	if InCombatLockdown() then ns.Print("non si cambia equipaggiamento in combattimento.") return end
	C_Item.EquipItemByName(p.info.hyperlink, slotOf(p.result)) -- se si vincola, la conferma di Blizzard compare
	dismiss()
end

-- Le differenze più grosse tra i due oggetti, in verde e in rosso.
local function differences(new, old)
	if not old then return "" end
	local list = {}
	for key, v in pairs(Safe.Call(C_Item.GetItemStatDelta, new, old) or {}) do
		local label = _G[key]
		if type(v) == "number" and type(label) == "string" and math.abs(v) >= 1 then list[#list + 1] = { label, v } end
	end
	table.sort(list, function(a, b) return math.abs(a[2]) > math.abs(b[2]) end)
	local out = {}
	for i = 1, math.min(4, #list) do
		local label, v = list[i][1], math.floor(list[i][2] + 0.5)
		out[i] = (v > 0 and "|cff40d959+" or "|cffff5555") .. v .. "|r " .. label
	end
	return table.concat(out, "\n")
end

local function itemIcon(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.level = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.level:SetPoint("BOTTOMRIGHT", -2, 2)
	b:SetScript("OnEnter", function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetHyperlink(self.link)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b.Set = function(self, link)
		self.link = link
		self.icon:SetTexture(link and Safe.Call(C_Item.GetItemIconByID, link) or 136516)
		self.icon:SetDesaturated(link == nil)
		self.level:SetText(itemLevel(link) or "")
	end
	return b
end

local function build()
	frame = Theme.Window("RetailBetaUpgrade", "Oggetto migliore trovato")
	frame:SetSize(330, 216)
	frame:SetFrameStrata("DIALOG")
	frame.close:SetScript("OnClick", dismiss)
	ns.Movable(frame, "upgrade", "", { "CENTER", UIParent, "CENTER", 0, -140 }, nil, true)
	frame.old = itemIcon(frame, 40)
	frame.old:SetPoint("TOPLEFT", 18, -36)
	local arrow = frame:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
	arrow:SetSize(18, 18)
	arrow:SetPoint("LEFT", frame.old, "RIGHT", 6, 0)
	frame.new = itemIcon(frame, 40)
	frame.new:SetPoint("LEFT", arrow, "RIGHT", 6, 0)
	frame.name = Theme.Text(frame, "GameFontNormal")
	frame.name:SetPoint("TOPLEFT", frame.new, "TOPRIGHT", 10, -3)
	frame.name:SetPoint("RIGHT", -14, 0)
	frame.gain = Theme.Text(frame)
	frame.gain:SetPoint("BOTTOMLEFT", frame.new, "BOTTOMRIGHT", 10, 4)
	frame.gain:SetPoint("RIGHT", -14, 0)
	frame.stats = Theme.Text(frame, "GameFontHighlight")
	frame.stats:SetWordWrap(true)
	frame.stats:SetPoint("TOPLEFT", 18, -86)
	frame.ask = Theme.Text(frame, "GameFontHighlightSmall", Theme.colors.muted)
	frame.ask:SetPoint("BOTTOMLEFT", 18, 42)
	Theme.Button(frame, "Sì, equipaggia", 142, equip):SetPoint("BOTTOMLEFT", 16, 14)
	Theme.Button(frame, "No, tienilo in borsa", 146, dismiss):SetPoint("BOTTOMRIGHT", -14, 14)
	frame:Hide()
end

function showNext()
	while queue[1] and not inBags(queue[1].info.hyperlink) do table.remove(queue, 1) end
	local p = queue[1]
	if not p or InCombatLockdown() then
		if frame then frame:Hide() end
		return
	end
	if not frame then build() end
	local link, r = p.info.hyperlink, p.result
	local name, _, quality, _, _, _, _, _, _, _, _, _, _, bind = C_Item.GetItemInfo(link)
	frame.old:Set(r.replaces)
	frame.new:Set(link)
	frame.name:SetText(name)
	local red, green, blue = C_Item.GetItemQualityColor(quality or 1)
	frame.name:SetTextColor(red, green, blue)
	local gain
	if not r.replaces or r.percent >= 10 then gain = "Il posto è libero" -- Pawn dà numeri enormi se lo slot è vuoto
	elseif r.levels then gain = "+" .. r.levels .. " livelli"
	else gain = string.format("+%d%% migliore", math.max(1, r.percent * 100 + 0.5)) end
	frame.gain:SetText(Theme.Hex(Theme.colors.done) .. gain .. "|r  " .. Theme.Muted(r.scale or ""))
	frame.stats:SetText(differences(link, r.replaces))
	local binds = bind == Enum.ItemBind.OnEquip and not p.info.isBound
	frame.ask:SetText(binds and "|cffff7359Se lo indossi si vincola a te.|r" or "Vuoi equipaggiarlo?")
	frame:Show()
end

local scan = ns.Throttle(1, function()
	if not (ready and ns.Enabled("upgrades") and ns.db.upgrades.popup) then return end
	eachBagItem(function(info)
		if seen[info.hyperlink] then return end
		local r = Upgrades.Judge(info)
		if r == nil then return end
		seen[info.hyperlink] = true
		if r then queue[#queue + 1] = { info = info, result = r } end
	end)
	showNext()
end)

-- Quello che avevi già nelle borse all'accesso non viene proposto.
ns.OnLogin(function()
	C_Timer.After(6, function()
		eachBagItem(function(info) seen[info.hyperlink] = true end)
		ready = true
	end)
end)

for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED" }) do ns.On(e, scan) end
ns.On("PLAYER_REGEN_DISABLED", function() if frame then frame:Hide() end end)
-- Con altro equipaggiamento, livello o specializzazione il giudizio cambia.
local function rethink()
	Upgrades.Forget()
	for _, p in ipairs(queue) do seen[p.info.hyperlink] = nil end
	wipe(queue)
	if frame then frame:Hide() end
	ns.Fire("UPGRADES_CHANGED")
	scan()
end
local later = ns.Throttle(0.5, rethink)
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED" }) do ns.On(e, later) end

local function recheck()
	if not ns.Enabled("upgrades") then ns.Print("il comparatore è spento.") return end
	wipe(seen)
	ready = true
	rethink()
end
ns.Command("upgrade", "ricontrolla le borse in cerca di oggetti migliori", recheck)

ns.Module({
	key = "upgrades", group = "Oggetti", name = "Comparatore", icon = "Interface\\Icons\\Garrison_GreenArmorUpgrade",
	desc = "Quando trovi un oggetto migliore per la tua specializzazione ti chiede se equipaggiarlo. Se dici No, resta evidenziato in borsa.",
	status = function() return Upgrades.UsesPawn() and "giudica Pawn" or "giudica il livello oggetto" end,
	onChange = rethink,
	options = {
		{ type = "check", key = "popup", label = "Chiedi se equipaggiarlo", note = "Spento, li evidenzia soltanto." },
		{ type = "choice", key = "judge", label = "Come giudica", values = { { "pawn", "Statistiche" }, { "level", "Livello" } },
			note = "Statistiche: usa Pawn e le priorità della tua specializzazione. I monili si giudicano sempre dal livello." },
		{ type = "choice", key = "minimum", label = "Miglioramento minimo", values = { { 1, "1%" }, { 3, "3%" }, { 5, "5%" }, { 10, "10%" } } },
		{ type = "button", label = "Ricontrolla le borse", click = recheck },
	},
})
