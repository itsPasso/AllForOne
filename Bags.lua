--------------------------------------------------------------------------------
-- All For One: borse unificate
--   Tutte le borse in una sola finestra, divisa per categorie:
--   Equipaggiamento, Consumabili, Materiali, Missioni, Altro, Spazzatura e
--   Posti liberi. In alto la ricerca (nome dell'oggetto o della categoria),
--   in basso oro, posti liberi e il pulsante per riordinare.
--
--   I pulsanti degli oggetti sono quelli veri di Blizzard (stesso modello),
--   quindi click, tasto destro per usare, trascinare, vendere al mercante,
--   collegare in chat con Shift funzionano come sempre.
--   Si apre con il solito tasto (B) e con tutto quello che apre le borse.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Bags = {}
ns.Bags = Bags

local COLUMNS_DEFAULT = 10
local SLOT, GAP, PAD, HEADER_H = 34, 3, 10, 18

local frame, content, search, moneyText, freeText
local bagHolders = {}   -- [bag] = frame con ID della borsa (serve al modello di Blizzard)
local slots = {}        -- ["bag:slot"] = pulsante
local headers = {}
local query = ""

local CATEGORIES = {
	{ key = "equip", label = "Equipaggiamento" },
	{ key = "consumable", label = "Consumabili" },
	{ key = "trade", label = "Materiali" },
	{ key = "quest", label = "Missioni" },
	{ key = "other", label = "Altro" },
	{ key = "junk", label = "Spazzatura" },
	{ key = "empty", label = "Posti liberi" },
}

local function bagList()
	local list = {}
	local last = NUM_BAG_SLOTS or 4
	for bag = 0, last do list[#list + 1] = bag end
	-- Borsa dei reagenti, se il client ce l'ha.
	local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
	if reagent and (Safe.Call(C_Container.GetContainerNumSlots, reagent) or 0) > 0 then
		list[#list + 1] = reagent
	end
	return list
end

--------------------------------------------------------------------------------
-- Categoria di un oggetto
--------------------------------------------------------------------------------

local function categoryOf(info)
	if not info then return "empty" end
	if info.quality == 0 then return "junk" end
	local classID, equipLoc
	if C_Item and C_Item.GetItemInfoInstant and info.itemID then
		local _, _, _, loc, _, cls = Safe.Call(C_Item.GetItemInfoInstant, info.itemID)
		classID, equipLoc = cls, loc
	end
	if info.isQuestItem then return "quest" end
	if classID == 12 then return "quest" end
	if (equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_BAG")
		or classID == 2 or classID == 4 then
		return "equip"
	end
	if classID == 0 then return "consumable" end
	if classID == 7 or classID == 5 or classID == 9 then return "trade" end
	return "other"
end

local function itemName(info)
	if not info then return nil end
	local name = info.itemName
	if not name and info.hyperlink then name = info.hyperlink:match("%[(.-)%]") end
	return name
end

--------------------------------------------------------------------------------
-- Pulsanti degli oggetti
--------------------------------------------------------------------------------

local function holder(bag)
	local h = bagHolders[bag]
	if h then return h end
	h = CreateFrame("Frame", nil, content)
	h:SetAllPoints(content)
	h:SetID(bag)
	bagHolders[bag] = h
	return h
end

local function styleButton(b)
	if b.afoStyled then return end
	b.afoStyled = true
	b:SetSize(SLOT, SLOT)
	local normal = b.GetNormalTexture and b:GetNormalTexture()
	if normal then normal:SetAlpha(0) end
	if b.NormalTexture then b.NormalTexture:SetAlpha(0) end
	local icon = b.icon or b.Icon
	-- Riquadro arrotondato; l'anello prende il colore della qualità.
	local ring = Theme.IconFrame(b, icon)
	b.afoEdges = { ring }
	if b.IconBorder then b.IconBorder:SetAlpha(0) end
	if b.IconOverlay then b.IconOverlay:SetAlpha(0) end
	Theme.IconStates(b)
	local count = b.Count or _G[(b:GetName() or "") .. "Count"]
	if count then
		count:SetFont(Theme.fontBold, 12, "OUTLINE")
		count:ClearAllPoints()
		count:SetPoint("BOTTOMRIGHT", -2, 2)
	end
	b.afoCount = count
	-- Niente "nuovo oggetto" lampeggiante e niente vecchi bagliori.
	for _, k in ipairs({ "NewItemTexture", "BattlepayItemTexture", "flash", "JunkIcon", "UpgradeIcon" }) do
		if b[k] and b[k].SetAlpha then b[k]:SetAlpha(0) end
	end
	-- Pawn mostra la freccia verde degli upgrade: la lasciamo visibile.
end

local function getButton(bag, slot)
	local key = bag .. ":" .. slot
	local b = slots[key]
	if b then return b end
	local parent = holder(bag)
	local name = "AFOBagItem" .. (bag < 0 and ("m" .. -bag) or bag) .. "_" .. slot
	local ok, created = pcall(CreateFrame, "ItemButton", name, parent, "ContainerFrameItemButtonTemplate")
	if not ok then
		created = CreateFrame("Button", name, parent, "ContainerFrameItemButtonTemplate")
	end
	b = created
	b:SetID(slot)
	b.bagID = bag
	if b.SetBagID then pcall(b.SetBagID, b, bag) end
	styleButton(b)
	slots[key] = b
	return b
end

local QUALITY = {}
local function qualityColor(q)
	if not q or q < 2 then return nil end
	if QUALITY[q] then return QUALITY[q] end
	local r, g, bl
	if C_Item and C_Item.GetItemQualityColor then
		r, g, bl = Safe.Call(C_Item.GetItemQualityColor, q)
	elseif GetItemQualityColor then
		r, g, bl = Safe.Call(GetItemQualityColor, q)
	end
	if r then QUALITY[q] = { r, g, bl } end
	return QUALITY[q]
end

local function updateButton(b, bag, slot, info)
	local icon = b.icon or b.Icon
	if info then
		if icon then icon:SetTexture(info.iconFileID) icon:Show() end
		if b.afoCount then
			b.afoCount:SetText((info.stackCount or 1) > 1 and info.stackCount or "")
			b.afoCount:Show()
		end
		if icon then icon:SetDesaturated(info.isLocked and true or false) end
		local c = qualityColor(info.quality)
		for _, e in ipairs(b.afoEdges) do
			if c then e:SetVertexColor(c[1], c[2], c[3], 1) else e:SetVertexColor(Theme.iconNeutral[1], Theme.iconNeutral[2], Theme.iconNeutral[3], 1) end
		end
	else
		if icon then icon:SetTexture(nil) icon:Hide() end
		if b.afoCount then b.afoCount:SetText("") end
		for _, e in ipairs(b.afoEdges) do e:SetVertexColor(Theme.iconNeutral[1], Theme.iconNeutral[2], Theme.iconNeutral[3], 1) end
	end
	-- Cooldown (pietra del ritorno, pozioni...).
	local cd = b.Cooldown or _G[(b:GetName() or "") .. "Cooldown"]
	if cd then
		if info then
			pcall(function()
				local start, duration, enable = C_Container.GetContainerItemCooldown(bag, slot)
				CooldownFrame_Set(cd, start, duration, enable)
			end)
		else
			cd:Clear()
		end
	end
	-- Ricerca: chi non corrisponde si spegne.
	local match = true
	if query ~= "" then
		local name = itemName(info)
		local cat = b.afoCategoryLabel or ""
		match = (name and name:lower():find(query, 1, true)) or cat:lower():find(query, 1, true)
		match = match and true or false
	end
	b:SetAlpha(match and 1 or 0.2)
end

--------------------------------------------------------------------------------
-- Disposizione per categorie
--------------------------------------------------------------------------------

local function header(i)
	local h = headers[i]
	if h then return h end
	h = content:CreateFontString(nil, "OVERLAY")
	h:SetFont(Theme.fontBold, 12, "")
	h:SetShadowOffset(1, -1)
	h:SetJustifyH("LEFT")
	local m = Theme.colors.muted
	h:SetTextColor(m[1], m[2], m[3])
	headers[i] = h
	return h
end

local pending = false

function Bags.Update()
	if not (frame and frame:IsShown()) then return end
	local cols = ns.db.bags.columns or COLUMNS_DEFAULT
	local groups = {}
	for _, c in ipairs(CATEGORIES) do groups[c.key] = {} end
	local free, total = 0, 0

	for _, bag in ipairs(bagList()) do
		local n = Safe.Call(C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, n do
			total = total + 1
			local info = Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
			local cat = categoryOf(info)
			if cat == "empty" then free = free + 1 end
			local list = groups[cat]
			list[#list + 1] = { bag = bag, slot = slot, info = info }
		end
	end

	-- Dentro ogni categoria: per qualità, poi per nome.
	for key, list in pairs(groups) do
		if key ~= "empty" then
			table.sort(list, function(a, b)
				local qa, qb = a.info.quality or 0, b.info.quality or 0
				if qa ~= qb then return qa > qb end
				local na, nb = itemName(a.info) or "", itemName(b.info) or ""
				if na ~= nb then return na < nb end
				if a.bag ~= b.bag then return a.bag < b.bag end
				return a.slot < b.slot
			end)
		end
	end

	for _, b in pairs(slots) do b:Hide() end
	for _, h in ipairs(headers) do h:Hide() end

	local y, used = 0, 0
	local width = cols * SLOT + (cols - 1) * GAP
	for _, c in ipairs(CATEGORIES) do
		local list = groups[c.key]
		if #list > 0 and not (c.key == "empty" and ns.db.bags.hideEmpty) then
			used = used + 1
			local h = header(used)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
			h:SetText(c.label .. "  " .. Theme.Hex(Theme.colors.muted) .. #list .. "|r")
			h:Show()
			y = y + HEADER_H
			for i, entry in ipairs(list) do
				local b = getButton(entry.bag, entry.slot)
				b.afoCategoryLabel = c.label
				local col = (i - 1) % cols
				local row = math.floor((i - 1) / cols)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", content, "TOPLEFT", col * (SLOT + GAP), -(y + row * (SLOT + GAP)))
				updateButton(b, entry.bag, entry.slot, entry.info)
				b:Show()
			end
			y = y + math.ceil(#list / cols) * (SLOT + GAP) + 6
		end
	end

	content:SetSize(width, math.max(y, 1))
	frame:SetSize(width + PAD * 2, y + 26 + 34 + 30)
	local copper = GetMoney() or 0
	moneyText:SetText(string.format("|cffffd24d%d|rg  |cffd0d0d0%d|rs  |cffe8a060%d|rc",
		math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100))
	local pct = total > 0 and free / total * 100 or 0
	local col = pct > 30 and "|cff7be08f" or pct > 10 and "|cffffcc44" or "|cffff5555"
	freeText:SetText(string.format("%s%d|r%s liberi su %d|r", col, free, Theme.Hex(Theme.colors.muted), total))
end

local function requestUpdate()
	if pending then return end
	pending = true
	C_Timer.After(0.05, function()
		pending = false
		local ok, err = pcall(Bags.Update)
		if not ok then geterrorhandler()(err) end
	end)
end

--------------------------------------------------------------------------------
-- Finestra
--------------------------------------------------------------------------------

local function iconButton(parent, label, onClick, tip)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(70, 20)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture(Theme.white)
	local c = Theme.colors.button
	bg:SetVertexColor(c[1], c[2], c[3], c[4])
	bg:SetAllPoints()
	Theme.Border(b, 1, 1, 1, 0.08, "BORDER")
	local t = b:CreateFontString(nil, "OVERLAY")
	t:SetFont(Theme.fontBold, 11, "")
	t:SetPoint("CENTER")
	t:SetText(label)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(self)
		bg:SetVertexColor(0.18, 0.2, 0.24, 0.98)
		if tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(tip, 1, 1, 1)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function()
		bg:SetVertexColor(c[1], c[2], c[3], c[4])
		GameTooltip:Hide()
	end)
	return b
end

local function build()
	frame = CreateFrame("Frame", "AFOBagFrame", UIParent)
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.bags.point = ns.SavePoint(self)
	end)
	ns.RestorePoint(frame, ns.db.bags.point, { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -8, 72 })
	Theme.Window(frame, 26)
	tinsert(UISpecialFrames, "AFOBagFrame")

	local title = frame:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", PAD, -7)
	title:SetText("Borse")

	local close = CreateFrame("Button", nil, frame)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -3, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	x:SetFont(Theme.fontBold, 16, "")
	x:SetPoint("CENTER")
	x:SetText("×")
	local m = Theme.colors.muted
	x:SetTextColor(m[1], m[2], m[3])
	close:SetScript("OnEnter", function() x:SetTextColor(1, 0.4, 0.4) end)
	close:SetScript("OnLeave", function() x:SetTextColor(m[1], m[2], m[3]) end)
	close:SetScript("OnClick", function() frame:Hide() end)

	-- Ricerca
	search = CreateFrame("EditBox", "AFOBagSearch", frame)
	search:SetAutoFocus(false)
	search:SetHeight(22)
	search:SetPoint("TOPLEFT", PAD, -32)
	search:SetPoint("TOPRIGHT", -PAD, -32)
	search:SetFont(Theme.font, 12, "")
	search:SetTextInsets(8, 8, 0, 0)
	local sbg = search:CreateTexture(nil, "BACKGROUND")
	sbg:SetTexture(Theme.white)
	sbg:SetVertexColor(0, 0, 0, 0.45)
	sbg:SetAllPoints()
	Theme.Border(search, 1, 1, 1, 0.08, "BORDER")
	local hint = search:CreateFontString(nil, "OVERLAY")
	hint:SetFont(Theme.font, 12, "")
	hint:SetPoint("LEFT", 8, 0)
	hint:SetTextColor(m[1], m[2], m[3])
	hint:SetText("Cerca oggetto o categoria...")
	search:SetScript("OnTextChanged", function(self)
		query = (self:GetText() or ""):lower()
		hint:SetShown(query == "")
		requestUpdate()
	end)
	search:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

	content = CreateFrame("Frame", nil, frame)
	content:SetPoint("TOPLEFT", PAD, -62)
	content:SetSize(10, 10)

	-- Barra in basso
	moneyText = frame:CreateFontString(nil, "OVERLAY")
	moneyText:SetFont(Theme.fontBold, 12, "")
	moneyText:SetPoint("BOTTOMLEFT", PAD, 10)

	freeText = frame:CreateFontString(nil, "OVERLAY")
	freeText:SetFont(Theme.font, 12, "")
	freeText:SetPoint("LEFT", moneyText, "RIGHT", 14, 0)

	local sort = iconButton(frame, "Riordina", function()
		if C_Container and C_Container.SortBags then pcall(C_Container.SortBags) end
	end, "Riordina gli oggetti nelle borse")
	sort:SetPoint("BOTTOMRIGHT", -PAD, 8)

	local cols = iconButton(frame, "Colonne", function(_, button)
		local c = ns.db.bags.columns or COLUMNS_DEFAULT
		c = c + 2
		if c > 16 then c = 6 end
		ns.db.bags.columns = c
		requestUpdate()
	end, "Cambia il numero di colonne (6-16)")
	cols:SetPoint("RIGHT", sort, "LEFT", -4, 0)

	frame:SetScript("OnShow", function()
		requestUpdate()
		if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.IG_BACKPACK_OPEN) end
	end)
	frame:SetScript("OnHide", function()
		search:ClearFocus()
		if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.IG_BACKPACK_CLOSE) end
	end)
	frame:Hide()

	-- Creiamo subito tutti i pulsanti (fuori dal combattimento).
	for _, bag in ipairs(bagList()) do
		for slot = 1, (Safe.Call(C_Container.GetContainerNumSlots, bag) or 0) do getButton(bag, slot) end
	end
	for _, b in pairs(slots) do b:Hide() end
end

--------------------------------------------------------------------------------
-- Aprire e chiudere al posto delle borse di Blizzard
--------------------------------------------------------------------------------

-- Le funzioni di Blizzard si chiamano a catena (ToggleAllBags chiama
-- OpenAllBags...): raccogliamo le richieste dello stesso istante e
-- decidiamo una volta sola. "Apri/chiudi" vince su "apri" e "chiudi".
local intents = {}
local resolving = false

local function resolve()
	resolving = false
	if not frame then wipe(intents) return end
	if intents.toggle then
		frame:SetShown(not frame:IsShown())
	elseif intents.open then
		frame:Show()
	elseif intents.close then
		frame:Hide()
	end
	wipe(intents)
end

local function want(kind)
	intents[kind] = true
	if not resolving then
		resolving = true
		C_Timer.After(0, resolve)
	end
end

function Bags.Toggle() want("toggle") end
function Bags.Open() want("open") end
function Bags.Close() want("close") end

local function hideBlizzardBags()
	local list = { ContainerFrameCombinedBags }
	for i = 1, 13 do list[#list + 1] = _G["ContainerFrame" .. i] end
	for _, f in ipairs(list) do
		if f and not f.afoBagHook then
			f.afoBagHook = true
			f:HookScript("OnShow", function(self)
				if ns.db.bags.enabled then self:Hide() end
			end)
		end
	end
end

local function hookToggles()
	local function after(name, fn)
		if type(_G[name]) == "function" then hooksecurefunc(name, fn) end
	end
	after("ToggleAllBags", Bags.Toggle)
	after("ToggleBackpack", Bags.Toggle)
	after("ToggleBag", function(id)
		-- Le borse del giocatore (non la banca).
		if type(id) == "number" and id >= 0 and id <= 5 then Bags.Toggle() end
	end)
	after("OpenAllBags", Bags.Open)
	after("OpenBackpack", Bags.Open)
	after("CloseAllBags", Bags.Close)
	after("CloseBackpack", Bags.Close)
end

ns.OnLogin(function()
	if not ns.db.bags.enabled then return end
	if InCombatLockdown() then
		ns.AfterCombat(function() build() hideBlizzardBags() hookToggles() end)
		return
	end
	build()
	hideBlizzardBags()
	hookToggles()
end)

for _, e in ipairs({ "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY",
	"QUEST_ACCEPTED", "QUEST_REMOVED", "INVENTORY_SEARCH_UPDATE", "BAG_CONTAINER_UPDATE" }) do
	ns.On(e, function() requestUpdate() end)
end
-- Una borsa nuova: servono pulsanti nuovi (solo fuori dal combattimento).
ns.On("BAG_CONTAINER_UPDATE", function()
	if not frame then return end
	ns.AfterCombat(function()
		for _, bag in ipairs(bagList()) do
			for slot = 1, (Safe.Call(C_Container.GetContainerNumSlots, bag) or 0) do getButton(bag, slot) end
		end
		requestUpdate()
	end)
end)
ns.On("MERCHANT_SHOW", function() Bags.Open() end)
ns.On("MAIL_SHOW", function() Bags.Open() end)
ns.On("BANKFRAME_OPENED", function() Bags.Open() end)
ns.On("AUCTION_HOUSE_SHOW", function() Bags.Open() end)
ns.On("TRADE_SHOW", function() Bags.Open() end)

ns.Toggle("Borse", "Borse unificate di All For One (al posto di quelle di Blizzard)", "bags", "enabled",
	function() ns.Print("Serve /reload per applicare.") end, "Serve /reload.")
ns.Toggle("Borse", "Nascondi la sezione Posti liberi", "bags", "hideEmpty", function() requestUpdate() end,
	"Per mettere un oggetto in un posto preciso lascia la sezione visibile.")
