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
local ONE_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OFF_HAND = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local SHOOTS = { [Enum.ItemWeaponSubclass.Bows] = true, [Enum.ItemWeaponSubclass.Guns] = true, [Enum.ItemWeaponSubclass.Crossbow] = true }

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

local function typeOf(link)
	if not link then return end
	local _, _, _, equipLoc, _, class, subclass = Safe.Call(C_Item.GetItemInfoInstant, link)
	return equipLoc, class == Enum.ItemClass.Weapon and subclass or nil
end

local function shoots(link)
	local _, weapon = typeOf(link)
	return weapon ~= nil and SHOOTS[weapon] or false
end

-- Occupa tutte e due le mani? Le bacchette no, anche se il gioco le chiama
-- "a distanza" come i fucili.
local function twoHanded(link) return typeOf(link) == "INVTYPE_2HWEAPON" or shoots(link) end

-- Arco, fucile e balestra: solo Affinità Animale e Precisione di Tiro, che a
-- loro volta non usano altro. Sopravvivenza combatte in mischia.
local function weaponFits(link, index)
	local _, weapon = typeOf(link)
	if not weapon then return true end
	local _, class = UnitClass("player")
	index = index or Safe.Call(C_SpecializationInfo.GetSpecialization)
	return shoots(link) == (class == "HUNTER" and (index == 1 or index == 2))
end

-- Adatto alla tua classe e alla tua specializzazione?
local function suits(link, itemID, equipLoc)
	local _, _, _, _, _, class, subclass = Safe.Call(C_Item.GetItemInfoInstant, itemID)
	local _, playerClass = UnitClass("player")
	if class == Enum.ItemClass.Armor and not ANY_ARMOR[equipLoc] and subclass and subclass >= 1 and subclass <= 4
		and ARMOR[playerClass] and subclass ~= ARMOR[playerClass] then return false end
	local spec = Safe.Call(C_SpecializationInfo.GetSpecialization)
	local _, _, _, _, _, primary = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, spec)
	if spec and not weaponFits(link, spec) then return false end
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

-- I pesi che Pawn dà alle statistiche per una specializzazione della tua
-- classe (di norma quella attiva), qualunque cosa sia accesa dentro Pawn.
local function scaleOf(index)
	index = index or Safe.Call(C_SpecializationInfo.GetSpecialization)
	local _, class = UnitClass("player")
	local name = '"MrRobot":' .. tostring(class) .. tostring(index)
	local scale = PawnCommon and PawnCommon.Scales and PawnCommon.Scales[name]
	if scale and scale.Values then return name, scale end
end

function Upgrades.UsesPawn()
	return ns.db.upgrades.judge == "pawn" and type(PawnGetItemValue) == "function" and type(PawnGetItemData) == "function"
		and scaleOf() ~= nil
end

-- Quello che porti; mentre si prepara un cambio completo, quello che porteresti.
local trying
local function worn(slot)
	if trying then return trying[slot] and trying[slot].link end
	return GetInventoryItemLink("player", slot)
end
local function idOf(link) return tonumber(link:match("item:(%d+)")) end

-- Gli oggetti che si possono portare una volta sola ("Unico-Equipaggiato") e
-- quelli a numero limitato per famiglia (es. due pezzi impreziositi).
local limits = {}
local function limitOf(link)
	local l = limits[link]
	if not l then
		local unique, _, count, family = Safe.Call(C_Item.GetItemUniquenessByID, link)
		local byLink, max = Safe.Call(C_Item.GetItemUniqueness, link)
		if (byLink or 0) > 0 and (max or 0) > 0 then family, count = byLink, max end
		l = { unique = unique == true and not family, family = family, count = count or 1 }
		if C_Item.GetItemInfo(link) then limits[link] = l end
	end
	return l
end

-- Si può mettere in quello slot senza averne già un altro uguale altrove?
-- Due anelli o due monili con lo stesso nome non si propongono mai, nemmeno se
-- hanno un livello diverso: il migliore può solo prendere il posto dell'altro.
local PAIRS = { INVTYPE_FINGER = true, INVTYPE_TRINKET = true }
local function fitsWith(link, slot, equipLoc)
	local id, limit, same = idOf(link), limitOf(link), 0
	for other = 1, 17 do
		local l = other ~= slot and worn(other)
		if l then
			if idOf(l) == id and (limit.unique or PAIRS[equipLoc]) then return false end
			if limit.family and limitOf(l).family == limit.family then same = same + 1 end
		end
	end
	return not limit.family or same < limit.count
end

-- Per livello: usato senza Pawn e per i monili, che Pawn non valuta. Un pezzo
-- della specializzazione sbagliata (es. forza su chi usa intelletto) vale zero.
local function byLevel(link, itemID, equipLoc)
	if not suits(link, itemID, equipLoc) then return false end
	local main = worn(16)
	if SLOTS[equipLoc][1] >= 16 and main and suits(main, idOf(main), typeOf(main)) and twoHanded(main) ~= twoHanded(link) then return false end
	local new = itemLevel(link)
	if not new then return nil end
	local slot, old, level, unfit
	for _, s in ipairs(SLOTS[equipLoc]) do
		if fitsWith(link, s, equipLoc) then
			local l = worn(s)
			local wrong = l and not suits(l, idOf(l), typeOf(l)) or false
			local v = l and not wrong and itemLevel(l) or 0
			if not level or v < level then slot, old, level, unfit = s, l, v, wrong end
		end
	end
	if not level or new <= level then return false end
	return { percent = level > 0 and (new - level) / level or 10, levels = new - level, slot = slot, replaces = old, byLevel = true, unfit = unfit, value = new }
end

local values = {}

-- Quanto vale un oggetto con quei pesi; nil se il gioco non ha ancora i dati.
local function measure(link, scaleName, index)
	if not weaponFits(link, index) then return 0 end
	local item = Safe.Call(PawnGetItemData, link)
	if not (item and item.Link) then
		-- Pawn tace anche per gli oggetti senza statistiche: quelli valgono zero.
		if not C_Item.GetItemInfo(link) then return nil end
		local stats = Safe.Call(C_Item.GetItemStats, link)
		return not (stats and next(stats)) and 0 or nil
	end
	return (Safe.Call(PawnGetItemValue, item.UnenchantedStats or item.Stats, item.Level,
		item.UnenchantedSocketBonusStats or item.SocketBonusStats, scaleName, false, true, false)) or 0
end

local function valueOf(link, scaleName, index)
	local key = scaleName .. link
	if values[key] == nil then values[key] = measure(link, scaleName, index) end
	return values[key]
end

local eachBagItem

-- Il secondo pezzo migliore che hai in borsa, per chi lancia incantesimi e può
-- scegliere tra bastone e arma più oggetto nella mano secondaria.
local function bestOffHand(scaleName)
	local best = 0
	eachBagItem(function(info)
		local equipLoc = typeOf(info.hyperlink)
		if OFF_HAND[equipLoc] and equipLoc ~= "INVTYPE_WEAPONOFFHAND" and Safe.Call(C_PlayerInfo.CanUseItem, info.itemID) ~= false
			and (select(5, C_Item.GetItemInfo(info.hyperlink)) or 0) <= UnitLevel("player") and suits(info.hyperlink, info.itemID, equipLoc) then
			best = math.max(best, valueOf(info.hyperlink, scaleName) or 0)
		end
	end)
	return best
end

-- Con che cosa si confronta un'arma: gli slot dove può andare, e quanto sommare
-- al valore di quella nuova e di quella vecchia. Il terzo valore avverte che la
-- risposta dipende dalle borse. Niente slot: non si propone.
local function weaponPlan(link, equipLoc, scale, scaleName)
	local two, main, off = twoHanded(link), worn(16), worn(17)
	if scale.DoNotShow2HUpgrades and equipLoc == "INVTYPE_2HWEAPON" or scale.DoNotShow1HUpgrades and not two then return end
	-- Pawn dice che i Monaci non usano due armi, ma Mastro Birraio e Impeto sì.
	local spec = ns.SpecID()
	local dual = ((scale.Values.IsOffHand or 0) > (PawnIgnoreStatValue or -1000000) or spec == 268 or spec == 269) and Safe.Call(CanDualWield) == true
	if not main then return SLOTS[equipLoc], 0, 0 end
	local mainTwo = twoHanded(main)
	if two == mainTwo then
		if two then
			-- Furia impugna un'arma a due mani per mano.
			if dual and spec == 72 and equipLoc == "INVTYPE_2HWEAPON" then return { 16, 17 }, 0, 0 end
		elseif equipLoc == "INVTYPE_WEAPON" and dual then
			return { 16, 17 }, 0, 0
		end
		return SLOTS[equipLoc], 0, 0
	end
	local mainValue = valueOf(main, scaleName)
	if not mainValue then return nil, nil, nil, true end
	-- L'arma che porti non va bene per questa specializzazione: si cambia.
	local wrong = mainValue <= 0 or not suits(main, idOf(main), typeOf(main))
		or scale.DoNotShow2HUpgrades and mainTwo or scale.DoNotShow1HUpgrades and not mainTwo
	if OFF_HAND[equipLoc] then return end -- prima l'arma, per non restare disarmato
	if wrong then return { 16 }, 0, -mainValue end
	local _, _, _, _, _, primary = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, Safe.Call(C_SpecializationInfo.GetSpecialization))
	local caster = PRIMARY[primary or 0] == "ITEM_MOD_INTELLECT_SHORT"
	if two then
		local offType = typeOf(off)
		if not caster and (ONE_HAND[offType] or offType == "INVTYPE_WEAPONOFFHAND") then return end -- ha già due armi
		local offValue = 0
		if off and caster then offValue = valueOf(off, scaleName) end
		return offValue and { 16 }, 0, offValue, offValue == nil
	elseif caster then
		return { 16 }, bestOffHand(scaleName), 0, false, true
	end
end

local function armorFits(link, itemID, equipLoc)
	if suits(link, itemID, equipLoc) then return true end
	-- Ai livelli bassi va bene anche un'armatura più leggera: lo sa Pawn.
	if SLOTS[equipLoc][1] >= 16 or ANY_ARMOR[equipLoc] or type(PawnIsArmorBestTypeForPlayer) ~= "function" then return false end
	local item = Safe.Call(PawnGetItemData, link)
	return item and Safe.Call(PawnIsArmorBestTypeForPlayer, item) == true or false
end

-- Secondo valore: la risposta dipende dalle borse e non va ricordata.
local function byPawn(link, itemID, equipLoc)
	local scaleName, scale = scaleOf()
	if not armorFits(link, itemID, equipLoc) then return false end
	local slots, plusNew, plusOld, unknown, volatile = SLOTS[equipLoc], 0, 0, nil, nil
	if slots[1] >= 16 then
		slots, plusNew, plusOld, unknown, volatile = weaponPlan(link, equipLoc, scale, scaleName)
		if unknown then return nil end
		if not slots then return false end
	end
	local new = valueOf(link, scaleName)
	if not new then return nil end
	if new <= 0 then return false end
	new = new + plusNew
	local slot, old, value
	for _, s in ipairs(slots) do
		if fitsWith(link, s, equipLoc) then
			local l = worn(s)
			local v = 0
			if l then
				v = valueOf(l, scaleName)
				if not v then return nil end
				v = math.max(0, v + plusOld)
				local id = idOf(l)
				if id and PawnNeverShowUpgradesFor and PawnNeverShowUpgradesFor[id] then v = math.huge end
			end
			if not value or v < value then slot, old, value = s, l, v end
		end
	end
	if not value or new <= value then return false, volatile end
	return { percent = value > 0 and (new - value) / value or 10, slot = slot, replaces = old, scale = scale.LocalizedName, unfit = old and value <= 0, value = new }, volatile
end

-- Le statistiche secondarie dalla più utile, secondo la specializzazione.
local SECONDARY = { { "HasteRating", "STAT_HASTE" }, { "CritRating", "STAT_CRITICAL_STRIKE" }, { "MasteryRating", "STAT_MASTERY" }, { "Versatility", "STAT_VERSATILITY" } }
function Upgrades.Order()
	local _, scale = scaleOf()
	if not scale then return "" end
	local list, names = {}, {}
	for _, s in ipairs(SECONDARY) do list[#list + 1] = { _G[s[2]] or s[1], scale.Values[s[1]] or 0 } end
	table.sort(list, function(a, b) return a[2] > b[2] end)
	for i, s in ipairs(list) do names[i] = s[1] end
	return table.concat(names, " > ")
end

local cache = {}
function Upgrades.Forget() wipe(cache) wipe(values) end

-- Una tabella se l'oggetto è migliore, false se non lo è, nil se il gioco non
-- ha ancora i dati per dirlo.
function Upgrades.Judge(info)
	local link = info.hyperlink
	if not trying and cache[link] ~= nil then return cache[link] end
	local gear, equipLoc = Upgrades.IsGear(info.itemID)
	if not gear then return false end
	local name, _, _, _, minLevel = C_Item.GetItemInfo(link)
	if not name then return nil end
	local r, volatile
	if (minLevel or 0) > UnitLevel("player") or Safe.Call(C_PlayerInfo.CanUseItem, info.itemID) == false then
		r = false
	elseif Upgrades.UsesPawn() and equipLoc ~= "INVTYPE_TRINKET" then
		r, volatile = byPawn(link, info.itemID, equipLoc)
	else
		r = byLevel(link, info.itemID, equipLoc)
	end
	if r and r.percent * 100 < ns.db.upgrades.minimum then r = false end
	if r ~= nil and not volatile and not trying then cache[link] = r end
	return r
end

-- Per il mercante: chiaramente più debole di quello che porti? In dubbio, no.
-- I monili non si toccano mai: contano per l'effetto, non per il livello.
function Upgrades.IsWeaker(info, gap)
	local gear, equipLoc = Upgrades.IsGear(info.itemID)
	if not gear or equipLoc == "INVTYPE_TRINKET" then return false end
	local new, _, _, level = itemLevel(info.hyperlink), weakest(equipLoc)
	if not new or not level or level == 0 then return false end
	if new + gap > level or Upgrades.Judge(info) ~= false then return false end
	-- Può servire a un'altra tua specializzazione? Allora non si vende.
	if SLOTS[equipLoc][1] >= 16 and worn(16) and twoHanded(worn(16)) ~= twoHanded(info.hyperlink) then return false end
	if not Upgrades.UsesPawn() then return true end
	for index = 1, 4 do
		local scaleName = scaleOf(index)
		if scaleName then
			local mine = valueOf(info.hyperlink, scaleName, index)
			if not mine then return false end
			for _, s in ipairs(SLOTS[equipLoc]) do
				local l = GetInventoryItemLink("player", s)
				local v = l and valueOf(l, scaleName, index)
				if not v or mine > v then return false end
			end
		end
	end
	return true
end

--------------------------------------------------------------------------------
-- La finestra "Vuoi equipaggiarlo?"
--------------------------------------------------------------------------------

local queue, waiting = {}, {}

-- I "No" si ricordano per personaggio e per specializzazione. Dal link si
-- tolgono livello e specializzazione di chi guarda, che cambiano da soli.
local function keyOf(link)
	local head = link:match("item:([^|]*)")
	if not head then return link end
	local parts = { strsplit(":", head) }
	if parts[9] then parts[9] = "" end
	if parts[10] then parts[10] = "" end
	return table.concat(parts, ":")
end

local function refused()
	local spec = ns.SpecID() or 0
	ns.char.refused[spec] = ns.char.refused[spec] or {}
	return ns.char.refused[spec]
end

local ready, frame = false, nil
local showNext

function eachBagItem(fn)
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
	local p = table.remove(queue, 1)
	if p then refused()[keyOf(p.info.hyperlink)] = true end
	showNext()
end

local function equip()
	local p = queue[1]
	if not p then return end
	if InCombatLockdown() then ns.Print("non si cambia equipaggiamento in combattimento.") return end
	C_Item.EquipItemByName(p.info.hyperlink, slotOf(p.result)) -- se si vincola, la conferma di Blizzard compare
	waiting[keyOf(p.info.hyperlink)] = true -- non richiederlo mentre il gioco lo indossa
	table.remove(queue, 1)
	showNext()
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
	frame:SetSize(330, 232)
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
	frame.order = Theme.Text(frame, "GameFontHighlightSmall", Theme.colors.muted)
	frame.order:SetPoint("BOTTOMLEFT", 18, 57)
	frame.order:SetPoint("RIGHT", -14, 0)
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
	if r.unfit then gain = "Adatta alla specializzazione"
	elseif not r.replaces or r.percent >= 10 then gain = "Il posto è libero" -- Pawn dà numeri enormi se lo slot è vuoto
	elseif r.levels then gain = "+" .. r.levels .. " livelli"
	else gain = string.format("+%d%% migliore", math.max(1, r.percent * 100 + 0.5)) end
	frame.gain:SetText(Theme.Hex(Theme.colors.done) .. gain .. "|r  " .. Theme.Muted(r.scale or ""))
	frame.stats:SetText(differences(link, r.replaces))
	frame.order:SetText(r.byLevel and "" or Upgrades.Order())
	local binds = bind == Enum.ItemBind.OnEquip and not p.info.isBound
	frame.ask:SetText(binds and "|cffff7359Se lo indossi si vincola a te.|r" or "Vuoi equipaggiarlo?")
	frame:Show()
end

--------------------------------------------------------------------------------
-- Cambio completo: una domanda sola quando cambi specializzazione
--------------------------------------------------------------------------------

-- asking: la domanda è da fare o è aperta. applying: lo sta indossando.
-- skipped: pezzi a cui hai detto "lascia così", fino al prossimo cambio.
local asking, applying, lastSpec = false, false, nil
local skipped, set = {}, {}
local setFrame, scan

local function bindsOnEquip(info)
	return not info.isBound and select(14, C_Item.GetItemInfo(info.hyperlink)) == Enum.ItemBind.OnEquip
end

-- Prova addosso, per finta, tutto quello che hai in borsa finché niente
-- migliora più. Restituisce { slot, link } dei pezzi da cambiare, oppure nil se
-- mancano ancora dei dati. Quelli che si vincolerebbero si chiedono da soli.
function Upgrades.BestSet()
	local no, pool, missing = refused(), {}, false
	eachBagItem(function(info)
		if Upgrades.IsGear(info.itemID) and not no[keyOf(info.hyperlink)] and not bindsOnEquip(info) then
			pool[#pool + 1] = { link = info.hyperlink, info = info }
		end
	end)
	trying = {}
	for slot = 1, 17 do
		local link = GetInventoryItemLink("player", slot)
		if link then trying[slot] = { link = link } end
	end
	local ok = Safe.Run(function()
		for _ = 1, 20 do
			local changed = false
			for _, e in ipairs(pool) do
				local r = not e.slot and Upgrades.Judge(e.info)
				if r == nil then missing = true end
				if r and r.slot then
					if trying[r.slot] then trying[r.slot].slot = nil end
					trying[r.slot], e.slot, changed = e, r.slot, true
					if r.slot == 16 and twoHanded(e.link) and trying[17] and not (ns.SpecID() == 72 and twoHanded(trying[17].link)) then
						trying[17].slot, trying[17] = nil, nil
					end
				end
			end
			if not changed then break end
		end
	end)
	local list = {}
	for slot = 1, 17 do
		local e = trying[slot]
		if e and e.info then list[#list + 1] = { slot = slot, link = e.link } end
	end
	trying = nil
	if missing or not ok then return nil, list end
	return list
end

local function setDone(count)
	applying = false
	local _, name = ns.SpecID()
	if count > 0 then
		ns.Print("equipaggiamento" .. (name and " per " .. name or "") .. ": " .. (count == 1 and "cambiato 1 pezzo." or "cambiati " .. count .. " pezzi."))
	end
	Upgrades.Forget()
	ns.Fire("UPGRADES_CHANGED")
	scan()
end

-- Indossa l'elenco. La mano secondaria aspetta l'arma; chi non entra dopo
-- qualche tentativo resta in borsa.
local function applySet(list)
	local spec, count, turn, waitedMain = ns.SpecID(), 0, 0, false
	applying = true
	local function step()
		turn = turn + 1
		local left, main = {}, false
		for _, p in ipairs(list) do
			local now = GetInventoryItemLink("player", p.slot)
			if now and keyOf(now) == keyOf(p.link) then
				count = count + 1
			else
				left[#left + 1] = p
				if p.slot == 16 then main = true end
			end
		end
		list = left
		if #list == 0 or turn > 12 or InCombatLockdown() or ns.SpecID() ~= spec then
			for _, p in ipairs(list) do skipped[keyOf(p.link)] = true end
			if #list > 0 and ns.SpecID() == spec then
				ns.Print((#list == 1 and "1 pezzo non si è potuto" or #list .. " pezzi non si sono potuti") .. " cambiare: " .. ns.slash .. " upgrade per riprovare.")
			end
			return setDone(count)
		end
		for _, p in ipairs(list) do
			-- Si riprova ogni tre giri; lo scudo parte appena l'arma è al suo posto.
			if turn % 3 == 1 and not (p.slot == 17 and main) or p.slot == 17 and waitedMain and not main then
				C_Item.EquipItemByName(p.link, p.slot)
			end
		end
		waitedMain = main
		C_Timer.After(0.5, function() if not Safe.Run(step) then applying = false end end)
	end
	step()
end

local function answerSet(yes)
	asking = false
	setFrame:Hide()
	local list = set
	set = {}
	if yes and InCombatLockdown() then
		ns.Print("non si cambia equipaggiamento in combattimento.")
		asking = true -- lo richiede appena finisce
	elseif yes then
		applySet(list)
	else
		for _, p in ipairs(list) do skipped[keyOf(p.link)] = true end
		scan()
	end
end

local function buildSet()
	setFrame = Theme.Window("RetailBetaGearSet", "Cambio di specializzazione")
	setFrame:SetFrameStrata("DIALOG")
	setFrame:SetWidth(340)
	setFrame.close:SetScript("OnClick", function() answerSet(false) end)
	ns.Movable(setFrame, "gearset", "", { "CENTER", UIParent, "CENTER", 0, 120 }, nil, true)
	setFrame.text = Theme.Text(setFrame, "GameFontHighlight")
	setFrame.text:SetWordWrap(true)
	setFrame.text:SetWidth(304)
	setFrame.text:SetPoint("TOPLEFT", 18, -36)
	setFrame.icons = {}
	Theme.Button(setFrame, "Sì, cambia tutto", 146, function() answerSet(true) end):SetPoint("BOTTOMLEFT", 16, 14)
	Theme.Button(setFrame, "No, lascia così", 146, function() answerSet(false) end):SetPoint("BOTTOMRIGHT", -14, 14)
	setFrame:Hide()
end

local function showSet(list)
	set = list
	if not setFrame then buildSet() end
	local _, name = ns.SpecID()
	setFrame.text:SetText("Vuoi cambiare tutto l'equipaggiamento?\n" .. Theme.Muted((#list == 1 and "Hai 1 pezzo più adatto a " or "Hai " .. #list .. " pezzi più adatti a ") .. (name or "questa specializzazione") .. "."))
	for i = 1, math.max(#list, #setFrame.icons) do
		local b = setFrame.icons[i]
		if not b then
			b = itemIcon(setFrame, 34)
			b:SetPoint("TOPLEFT", 18 + (i - 1) % 8 * 38, -76 - math.floor((i - 1) / 8) * 38)
			setFrame.icons[i] = b
		end
		b:SetShown(list[i] ~= nil)
		if list[i] then b:Set(list[i].link) end
	end
	setFrame:SetHeight(76 + math.ceil(#list / 8) * 38 + 48)
	setFrame:Show()
end

-- Vero finché la domanda sul cambio completo ha la precedenza.
local function setFirst(lastTry)
	if applying then return true end
	if not asking or InCombatLockdown() then
		if setFrame then setFrame:Hide() end
		return asking
	end
	local list, partial = Upgrades.BestSet()
	if not list and not lastTry then return true, true end
	list = list or partial
	if #list == 0 then
		asking = false
		if setFrame then setFrame:Hide() end
		return false
	end
	if frame then frame:Hide() end
	showSet(list)
	return true
end

-- Rifà ogni volta l'elenco: così un oggetto scartato ieri torna in gioco se
-- sali di livello o cambi specializzazione. Il migliore si propone per primo.
local tries = 0
scan = ns.Throttle(1, function()
	if not (ready and ns.Enabled("upgrades") and ns.db.upgrades.popup) then return end
	local first, waitData = setFirst(tries >= 5)
	if first then
		if waitData then
			tries = tries + 1
			C_Timer.After(1, scan)
		end
		return
	end
	local no, current, missing = refused(), frame and frame:IsShown() and queue[1] and keyOf(queue[1].info.hyperlink), false
	wipe(queue)
	eachBagItem(function(info)
		local key = keyOf(info.hyperlink)
		if no[key] or waiting[key] or skipped[key] then return end
		local r = Upgrades.Judge(info)
		if r then queue[#queue + 1] = { info = info, result = r, first = key == current }
		elseif r == nil then missing = true end
	end)
	table.sort(queue, function(a, b)
		if a.first ~= b.first then return a.first end
		if a.result.percent ~= b.result.percent then return a.result.percent > b.result.percent end
		return a.result.value > b.result.value
	end)
	showNext()
	-- Il gioco non aveva ancora i dati di qualche oggetto: si riprova.
	tries = missing and tries + 1 or 0
	if missing and tries <= 5 then C_Timer.After(1, scan) end
end)

ns.OnInit(function()
	ns.char.refused = type(ns.char.refused) == "table" and ns.char.refused or {}
end)

-- Si dimenticano i "No" agli oggetti che non hai più.
local function prune()
	local have = {}
	eachBagItem(function(info) have[keyOf(info.hyperlink)] = true end)
	for _, list in pairs(ns.char.refused) do
		for key in pairs(list) do if not have[key] then list[key] = nil end end
	end
end

ns.OnLogin(function()
	C_Timer.After(6, function()
		prune()
		lastSpec = ns.SpecID()
		ready = true
		scan()
	end)
end)

for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED" }) do ns.On(e, scan) end
ns.On("PLAYER_REGEN_DISABLED", function()
	if frame then frame:Hide() end
	if setFrame then setFrame:Hide() end
end)
-- Con altro equipaggiamento, livello o specializzazione il giudizio cambia.
local function rethink()
	local spec = ns.SpecID()
	if spec and spec ~= lastSpec then
		if lastSpec and ready then asking = true end
		lastSpec = spec
		wipe(skipped)
	end
	if applying then return end
	if setFrame then setFrame:Hide() end
	Upgrades.Forget()
	wipe(waiting)
	wipe(queue)
	tries = 0
	if frame then frame:Hide() end
	ns.Fire("UPGRADES_CHANGED")
	scan()
end
local later = ns.Throttle(0.5, rethink)
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED" }) do ns.On(e, later) end

local function recheck()
	if not ns.Enabled("upgrades") then ns.Print("il comparatore è spento.") return end
	wipe(refused())
	wipe(skipped)
	ready = true
	rethink()
end
ns.Command("upgrade", "ricontrolla le borse in cerca di oggetti migliori", recheck)

ns.Module({
	key = "upgrades", group = "Oggetti", name = "Comparatore", icon = "Interface\\Icons\\Garrison_GreenArmorUpgrade",
	desc = "Quando hai un oggetto migliore per la specializzazione che stai usando ti chiede se equipaggiarlo. Quando cambi specializzazione chiede una volta sola e cambia tutto insieme.",
	status = function() return Upgrades.UsesPawn() and "giudica Pawn" or "giudica il livello oggetto" end,
	onChange = rethink,
	options = {
		{ type = "check", key = "popup", label = "Chiedi se equipaggiarlo", note = "Spento, li evidenzia soltanto." },
		{ type = "choice", key = "judge", label = "Come giudica", values = { { "pawn", "Statistiche" }, { "level", "Livello" } },
			note = "Statistiche: usa i pesi di Pawn per la specializzazione attiva. I monili si giudicano sempre dal livello." },
		{ type = "choice", key = "minimum", label = "Miglioramento minimo", values = { { 1, "1%" }, { 3, "3%" }, { 5, "5%" }, { 10, "10%" } } },
		{ type = "button", label = "Ricontrolla le borse", click = recheck },
	},
})
