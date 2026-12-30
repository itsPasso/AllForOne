--------------------------------------------------------------------------------
-- All For One: Retail: borse per categoria
--   Tutte le borse (anche quella dei reagenti) in una finestra, divise per
--   categoria. La ricerca è quella del gioco. Si aprono col solito tasto (B).
--   La banca, compresa quella della Brigata, resta quella di Blizzard.
--
--   I pulsanti sono quelli veri di Blizzard: usare, vendere, trascinare e
--   collegare in chat funzionano come sempre. IMPORTANTE: la borsa la leggono
--   dal contenitore (holder:SetID). Mai scrivere b.bagID o chiamare SetBagID
--   da qui, o il gioco blocca l'uso degli oggetti (imparato su Forever).
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Bags = {}
ns.Bags = Bags

local SLOT, GAP, PAD, HEADER = 37, 4, 14, 18
local CATEGORIES = {
	{ key = "equip", label = "Equipaggiamento" },
	{ key = "consumable", label = "Consumabili" },
	{ key = "trade", label = "Reagenti e materiali" },
	{ key = "quest", label = "Missioni" },
	{ key = "other", label = "Altro" },
	{ key = "junk", label = "Spazzatura" },
	{ key = "empty", label = "Posti liberi" },
}

local win
local holders, buttons, headers = {}, {}, {}

local function bagList()
	local list = {}
	for bag = 0, NUM_BAG_SLOTS do list[#list + 1] = bag end
	list[#list + 1] = Enum.BagIndex.ReagentBag
	return list
end

local function numSlots(bag) return Safe.Call(C_Container.GetContainerNumSlots, bag) or 0 end

local IC = Enum.ItemClass
local function categoryOf(info, bag, slot)
	if not info then return "empty" end
	if info.quality == Enum.ItemQuality.Poor then return "junk" end
	local quest = Safe.Call(C_Container.GetContainerItemQuestInfo, bag, slot)
	if quest and (quest.isQuestItem or quest.questID) then return "quest" end
	local _, _, _, _, _, classID = Safe.Call(C_Item.GetItemInfoInstant, info.itemID)
	if classID == IC.Weapon or classID == IC.Armor or classID == IC.Profession then return "equip" end
	if classID == IC.Consumable then return "consumable" end
	if classID == IC.Tradegoods or classID == IC.Reagent or classID == IC.Gem or classID == IC.Recipe
		or classID == IC.ItemEnhancement then return "trade" end
	if classID == IC.Questitem then return "quest" end
	return "other"
end

local function buttonFor(bag, slot)
	local key = bag .. ":" .. slot
	local b = buttons[key]
	if b then return b end
	local holder = holders[bag]
	if not holder then
		holder = CreateFrame("Frame", nil, win.content)
		holder:SetAllPoints()
		holder:SetID(bag)
		holders[bag] = holder
	end
	b = CreateFrame("ItemButton", "RetailBetaBag" .. bag .. "Slot" .. slot, holder, "ContainerFrameItemButtonTemplate")
	b:SetID(slot)
	b.rbLevel = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.rbLevel:SetPoint("TOPLEFT", 2, -2)
	-- Bordo e freccia verde: oggetto migliore di quello che porti.
	b.rbGlow = b:CreateTexture(nil, "OVERLAY", nil, 1)
	b.rbGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.rbGlow:SetBlendMode("ADD")
	b.rbGlow:SetPoint("CENTER")
	b.rbGlow:SetSize(SLOT * 1.75, SLOT * 1.75)
	b.rbGlow:SetVertexColor(0.2, 1, 0.3)
	b.rbArrow = b:CreateTexture(nil, "OVERLAY", nil, 2)
	b.rbArrow:SetAtlas("bags-greenarrow")
	b.rbArrow:SetSize(16, 18)
	b.rbArrow:SetPoint("BOTTOMLEFT", 1, 1)
	for _, k in ipairs({ "NewItemTexture", "BattlepayItemTexture" }) do
		if b[k] then b[k]:Hide() end
	end
	buttons[key] = b
	return b
end

local function drawButton(b, e, category)
	local info = e.info
	SetItemButtonTexture(b, info and info.iconFileID or nil)
	SetItemButtonCount(b, info and info.stackCount or 0)
	SetItemButtonDesaturated(b, info and info.isLocked or false)
	SetItemButtonQuality(b, info and info.quality or nil, info and info.hyperlink or nil, false, info and info.isBound)
	local level
	if info and category == "equip" and ns.db.bags.itemLevel then
		level = Safe.Call(C_Item.GetDetailedItemLevelInfo, info.hyperlink)
	end
	b.rbLevel:SetText(level and level > 1 and level or "")
	local better = info and category == "equip" and ns.db.bags.markUpgrades and ns.Enabled("upgrades") and ns.Upgrades.Judge(info)
	b.rbGlow:SetShown(better and true or false)
	b.rbArrow:SetShown(better and true or false)
	local cd = b.Cooldown
	if cd then
		if info then
			local start, duration, enable = Safe.Call(C_Container.GetContainerItemCooldown, e.bag, e.slot)
			if Safe.Numbers(start, duration) then CooldownFrame_Set(cd, start, duration, enable) end
		else
			cd:Clear()
		end
	end
	b:SetAlpha((info and info.isFiltered or not info and win.searching) and 0.2 or 1)
end

--------------------------------------------------------------------------------
-- Le borse stesse, in basso: trascini una borsa nuova su un posto per metterla
-- o per sostituire quella che c'è. Sono gli stessi comandi della barra borse
-- di Blizzard, quindi gli oggetti dentro li sposta il gioco.
--------------------------------------------------------------------------------

local bagSlots = {}

local function drawBagSlots()
	for _, s in ipairs(bagSlots) do
		local texture = GetInventoryItemTexture("player", s.inventory)
		s.icon:SetTexture(texture or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
		s.icon:SetDesaturated(IsInventoryItemLocked(s.inventory) or false)
		s.count:SetText(texture and numSlots(s.bag) or "")
	end
end

local function buildBagSlots()
	win.bagRow = CreateFrame("Frame", nil, win)
	win.bagRow:SetSize(260, 30)
	win.bagRow:SetPoint("BOTTOMLEFT", PAD, 36)
	local label = Theme.Text(win.bagRow, "GameFontNormalSmall")
	label:SetPoint("LEFT")
	label:SetText("Le tue borse")
	for i, bag in ipairs(bagList()) do
		if bag > 0 then
			local s = CreateFrame("Button", "RetailBetaBagSlot" .. bag, win.bagRow)
			s.bag, s.inventory = bag, C_Container.ContainerIDToInventoryID(bag)
			s:SetSize(28, 28)
			s:SetPoint("LEFT", label, "RIGHT", 10 + (i - 2) * 33 + (bag == Enum.BagIndex.ReagentBag and 8 or 0), 0)
			Theme.Edge(s)
			s.icon = s:CreateTexture(nil, "ARTWORK")
			s.icon:SetAllPoints()
			s.count = s:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
			s.count:SetPoint("BOTTOMRIGHT", -1, 1)
			local hl = s:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.82, 0, 0.25)
			s:RegisterForDrag("LeftButton")
			s:SetScript("OnDragStart", function(self) PickupBagFromSlot(self.inventory) end)
			s:SetScript("OnReceiveDrag", function(self) PutItemInBag(self.inventory) end)
			s:SetScript("OnClick", function(self) if CursorHasItem() then PutItemInBag(self.inventory) end end)
			s:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				if not GameTooltip:SetInventoryItem("player", self.inventory) then
					GameTooltip:SetText(bag == Enum.BagIndex.ReagentBag and "Posto per la borsa dei reagenti" or "Posto per una borsa")
				end
				GameTooltip:AddLine("Trascina qui una borsa per metterla o sostituirla", 0.7, 0.7, 0.7)
				GameTooltip:Show()
			end)
			s:SetScript("OnLeave", GameTooltip_Hide)
			bagSlots[#bagSlots + 1] = s
		end
	end
end

-- I pulsanti si creano solo fuori dal combattimento.
local function ensureButtons()
	for _, bag in ipairs(bagList()) do
		for slot = 1, numSlots(bag) do buttonFor(bag, slot) end
	end
end

local function update()
	if not (win and win:IsShown()) then return end
	local cfg = ns.db.bags
	local groups = {}
	for _, c in ipairs(CATEGORIES) do groups[c.key] = {} end
	local free, total = 0, 0
	for _, bag in ipairs(bagList()) do
		for slot = 1, numSlots(bag) do
			local info = Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
			total = total + 1
			if not info then free = free + 1 end
			local list = groups[categoryOf(info, bag, slot)]
			list[#list + 1] = { bag = bag, slot = slot, info = info }
		end
	end
	for key, list in pairs(groups) do
		if key ~= "empty" then
			table.sort(list, function(a, b)
				local qa, qb = a.info.quality or 0, b.info.quality or 0
				if qa ~= qb then return qa > qb end
				local na, nb = a.info.itemName or "", b.info.itemName or ""
				if na ~= nb then return na < nb end
				if a.bag ~= b.bag then return a.bag < b.bag end
				return a.slot < b.slot
			end)
		end
	end

	for _, b in pairs(buttons) do b:Hide() end
	for _, h in ipairs(headers) do h:Hide() end
	local cols, y, used = cfg.columns, 0, 0
	for _, c in ipairs(CATEGORIES) do
		local list = groups[c.key]
		if #list > 0 and not (c.key == "empty" and cfg.hideEmpty) then
			used = used + 1
			local h = headers[used]
			if not h then
				h = Theme.Text(win.content, "GameFontNormalSmall")
				headers[used] = h
			end
			h:SetText(c.label .. "  " .. Theme.Muted(tostring(#list)))
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", 0, -y - 2)
			h:Show()
			y = y + HEADER
			for i, e in ipairs(list) do
				local b = buttons[e.bag .. ":" .. e.slot]
				if b then
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", win.content, "TOPLEFT",
						(i - 1) % cols * (SLOT + GAP), -y - math.floor((i - 1) / cols) * (SLOT + GAP))
					drawButton(b, e, c.key)
					b:Show()
				end
			end
			y = y + math.ceil(#list / cols) * (SLOT + GAP) + 6
		end
	end
	local width = cols * (SLOT + GAP) - GAP
	win.content:SetSize(width, math.max(y, 1))
	win:SetSize(width + PAD * 2 + 4, y + 130)
	drawBagSlots()
	-- Con molte borse la finestra può superare lo schermo: la rimpiccioliamo.
	win:SetScale(math.min(1, (UIParent:GetHeight() - 40) / win:GetHeight()))
	win.money:SetText(C_CurrencyInfo.GetCoinTextureString(GetMoney()))
	win.free:SetText(Theme.Grade(total > 0 and free / total or 0, 0.3, 0.1) .. free .. "|r"
		.. Theme.Muted(" liberi su " .. total))
end

local request = ns.Throttle(0.05, update)

--------------------------------------------------------------------------------
-- Apertura: le funzioni di Blizzard si chiamano a catena (ToggleAllBags chiama
-- OpenBackpack...). Raccogliamo le richieste dello stesso istante e decidiamo
-- una volta sola: "apri/chiudi" vince su "apri", che vince su "chiudi".
--------------------------------------------------------------------------------

local intents = {}
local resolve = ns.Throttle(0, function()
	if win then
		if intents.toggle then win:SetShown(not win:IsShown())
		elseif intents.open then win:Show()
		elseif intents.close then win:Hide() end
	end
	wipe(intents)
end)
local function want(kind) return function() intents[kind] = true resolve() end end

function Bags.Toggle()
	if win then want("toggle")() elseif not InCombatLockdown() then Safe.Call(ToggleAllBags) end
end

local function hookBlizzard()
	for name, kind in pairs({
		ToggleAllBags = "toggle", ToggleBackpack = "toggle", OpenAllBags = "open",
		OpenBackpack = "open", CloseAllBags = "close", CloseBackpack = "close",
	}) do
		if type(_G[name]) == "function" then hooksecurefunc(name, want(kind)) end
	end
	hooksecurefunc("ToggleBag", function(id)
		if type(id) == "number" and id >= 0 and id <= Enum.BagIndex.ReagentBag then want("toggle")() end
	end)
	-- Le finestre delle borse di Blizzard si chiudono appena si aprono.
	local frames = { ContainerFrameCombinedBags }
	for _, f in ipairs(ContainerFrameContainer and ContainerFrameContainer.ContainerFrames or {}) do
		frames[#frames + 1] = f
	end
	for _, f in ipairs(frames) do f:HookScript("OnShow", f.Hide) end
end

local function build()
	win = Theme.Window("RetailBetaBags", "Borse")
	win:SetSize(500, 400)
	win:SetFrameStrata("MEDIUM")
	tinsert(UISpecialFrames, "RetailBetaBags") -- si chiude con Esc

	local search = CreateFrame("EditBox", "RetailBetaBagsSearch", win, "SearchBoxTemplate")
	search:SetHeight(20)
	search:SetPoint("TOPLEFT", PAD + 6, -30)
	search:SetPoint("TOPRIGHT", -PAD, -30)
	search:HookScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		win.searching = text ~= ""
		C_Container.SetItemSearch(text)
		request()
	end)

	win.content = CreateFrame("Frame", nil, win)
	win.content:SetPoint("TOPLEFT", PAD + 2, -56)
	win.content:SetSize(10, 10)
	win.money = Theme.Text(win, "GameFontHighlightSmall")
	win.money:SetPoint("BOTTOMLEFT", PAD, 14)
	win.free = Theme.Text(win, "GameFontHighlightSmall")
	win.free:SetPoint("LEFT", win.money, "RIGHT", 14, 0)
	local sort = Theme.Button(win, "Riordina", 84, function() C_Container.SortBags() end)
	sort:SetPoint("BOTTOMRIGHT", -PAD, 8)
	local cols = Theme.Button(win, "Colonne", 84, function()
		ns.db.bags.columns = ns.db.bags.columns >= 18 and 8 or ns.db.bags.columns + 2
		update()
	end)
	cols:SetPoint("RIGHT", sort, "LEFT", -4, 0)

	buildBagSlots()
	win:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_BACKPACK_OPEN) update() end)
	win:SetScript("OnHide", function()
		PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE)
		search:SetText("")
		search:ClearFocus()
	end)
	win:Hide()
	ns.Movable(win, "bags", "Borse", { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 90 }, "BOTTOMRIGHT")
	ensureButtons()
	hookBlizzard()

	for _, e in ipairs({ "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY",
		"INVENTORY_SEARCH_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED" }) do
		ns.On(e, request)
	end
	ns.Listen("UPGRADES_CHANGED", request)
	-- Borsa nuova: servono altri pulsanti.
	ns.On("BAG_CONTAINER_UPDATE", function()
		ns.AfterCombat(function() ensureButtons() request() end)
	end)
end

ns.OnLogin(function()
	if ns.db.bags.enabled then ns.AfterCombat(build) end
end)

ns.Module({
	key = "bags", group = "Oggetti", name = "Borse per categoria", icon = "Interface\\Icons\\INV_Misc_Bag_08",
	desc = "Tutte le borse in una finestra sola, divise per categoria. In basso ci sono le borse stesse: trascinaci sopra quella nuova per cambiarle. La banca resta quella di Blizzard.",
	reload = true,
	onChange = request,
	options = {
		{ type = "check", key = "markUpgrades", label = "Evidenzia gli oggetti migliori dei tuoi", note = "Bordo e freccia verde. Usa le regole del Comparatore." },
		{ type = "check", key = "itemLevel", label = "Livello oggetto sull'equipaggiamento" },
		{ type = "check", key = "hideEmpty", label = "Nascondi i posti liberi" },
		{ type = "choice", key = "columns", label = "Colonne", values = { { 8, "8" }, { 10, "10" }, { 12, "12" }, { 14, "14" }, { 16, "16" }, { 18, "18" } } },
	},
})
