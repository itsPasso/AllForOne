--------------------------------------------------------------------------------
-- All For One: borse e banca unificate
--   Tutte le borse in una sola finestra, divisa per categorie:
--   Equipaggiamento, Consumabili, Materiali, Missioni, Altro, Spazzatura e
--   Posti liberi. In alto la ricerca (nome dell'oggetto o della categoria),
--   in basso oro, posti liberi e il pulsante per riordinare.
--   La banca usa la stessa finestra: si apre dal banchiere accanto alle
--   borse, e tasto destro su un oggetto lo sposta tra banca e borse.
--
--   I pulsanti degli oggetti sono quelli veri di Blizzard (stesso modello),
--   quindi click, tasto destro per usare, trascinare, vendere al mercante,
--   collegare in chat con Shift funzionano come sempre.
--   Le borse si aprono con il solito tasto (B) e con tutto quello che le apre.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Bags = {}
ns.Bags = Bags

local COLUMNS_DEFAULT = 10
local SLOT, GAP, PAD, HEADER_H = 34, 3, 10, 18

local CATEGORIES = {
	{ key = "equip", label = "Equipaggiamento" },
	{ key = "consumable", label = "Consumabili" },
	{ key = "trade", label = "Materiali" },
	{ key = "quest", label = "Missioni" },
	{ key = "other", label = "Altro" },
	{ key = "junk", label = "Spazzatura" },
	{ key = "empty", label = "Posti liberi" },
}

local function numSlots(bag)
	return Safe.Call(C_Container.GetContainerNumSlots, bag) or 0
end

local function playerBags()
	local list = {}
	for bag = 0, (NUM_BAG_SLOTS or 4) do list[#list + 1] = bag end
	-- Borsa dei reagenti, se il client ce l'ha.
	local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
	if reagent and numSlots(reagent) > 0 then list[#list + 1] = reagent end
	return list
end

-- Contenitori della banca. Mai le borse che porti con te e mai il portachiavi:
-- su Forever il contenitore -1 è il portachiavi (32 posti sempre vuoti, che
-- facevano risultare liberi posti che non lo sono), e il 5 è la borsa dei
-- reagenti. La banca sono le schede del personaggio (CharacterBankTab_N) o,
-- su altri client, la banca classica con le sue borse.
local function bankBags()
	local list, seen = {}, {}
	local BI = Enum and Enum.BagIndex
	for _, bag in ipairs(playerBags()) do seen[bag] = true end
	if BI and BI.Keyring then seen[BI.Keyring] = true end
	local function add(bag)
		if bag and not seen[bag] and numSlots(bag) > 0 then
			seen[bag] = true
			list[#list + 1] = bag
		end
	end
	if BI then
		add(BI.Bank)
		for i = 1, 8 do add(BI["CharacterBankTab_" .. i]) end
		for i = 1, 7 do add(BI["BankBag_" .. i]) end
	end
	if #list == 0 then
		-- Client senza i nomi nuovi: banca classica.
		add(-1)
		local first = (NUM_BAG_SLOTS or 4) + 1
		for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do add(bag) end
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

--------------------------------------------------------------------------------
-- Finestra (stampo usato da borse e banca)
--------------------------------------------------------------------------------

local Window = {}
Window.__index = Window

function Window:holder(bag)
	local h = self.holders[bag]
	if h then return h end
	h = CreateFrame("Frame", nil, self.content)
	h:SetAllPoints(self.content)
	h:SetID(bag)
	self.holders[bag] = h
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
	-- Riquadro squadrato; il bordo prende il colore della qualità.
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

function Window:button(bag, slot)
	local key = bag .. ":" .. slot
	local b = self.slots[key]
	if b then return b end
	local parent = self:holder(bag)
	local name = self.prefix .. (bag < 0 and ("m" .. -bag) or bag) .. "_" .. slot
	local ok, created = pcall(CreateFrame, "ItemButton", name, parent, "ContainerFrameItemButtonTemplate")
	if not ok then
		created = CreateFrame("Button", name, parent, "ContainerFrameItemButtonTemplate")
	end
	b = created
	b:SetID(slot)
	-- La borsa la legge il gioco dal contenitore (holder:SetID). NON scrivere
	-- b.bagID né chiamare SetBagID da qui: un valore scritto da un add-on
	-- rende "sporco" l'uso dell'oggetto e il gioco blocca pozioni e oggetti
	-- (ADDON_ACTION_BLOCKED su UseContainerItem). Solo se il gioco non sa
	-- ricavarla da solo la impostiamo, e lo segnaliamo.
	local okG, got = pcall(b.GetBagID, b)
	if not (okG and got == bag) then
		if b.SetBagID then pcall(b.SetBagID, b, bag) end
		if not self.warned then
			self.warned = true
			ns.Print("borse: il gioco non ricava la borsa dal contenitore (" .. tostring(got) .. "), uso il metodo di riserva.")
		end
	end
	styleButton(b)
	self.slots[key] = b
	return b
end

function Window:updateButton(b, bag, slot, info)
	local icon = b.icon or b.Icon
	local n = Theme.iconNeutral
	if info then
		if icon then icon:SetTexture(info.iconFileID) icon:Show() end
		if b.afoCount then
			b.afoCount:SetText((info.stackCount or 1) > 1 and info.stackCount or "")
			b.afoCount:Show()
		end
		if icon then icon:SetDesaturated(info.isLocked and true or false) end
		local c = qualityColor(info.quality)
		for _, e in ipairs(b.afoEdges) do
			if c then e:SetVertexColor(c[1], c[2], c[3], 1) else e:SetVertexColor(n[1], n[2], n[3], 1) end
		end
	else
		if icon then icon:SetTexture(nil) icon:Hide() end
		if b.afoCount then b.afoCount:SetText("") end
		for _, e in ipairs(b.afoEdges) do e:SetVertexColor(n[1], n[2], n[3], 1) end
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
	local query = self.query
	local match = true
	if query ~= "" then
		local name = itemName(info)
		local cat = b.afoCategoryLabel or ""
		match = (name and name:lower():find(query, 1, true)) or cat:lower():find(query, 1, true)
		match = match and true or false
	end
	b:SetAlpha(match and 1 or 0.2)
end

function Window:header(i)
	local h = self.headers[i]
	if h then return h end
	h = self.content:CreateFontString(nil, "OVERLAY")
	h:SetFont(Theme.fontBold, 12, "")
	h:SetShadowOffset(1, -1)
	h:SetJustifyH("LEFT")
	local m = Theme.colors.muted
	h:SetTextColor(m[1], m[2], m[3])
	self.headers[i] = h
	return h
end

function Window:Update()
	local frame = self.frame
	if not (frame and frame:IsShown()) then return end
	local cols = self.cfg.columns or COLUMNS_DEFAULT
	local groups = {}
	for _, c in ipairs(CATEGORIES) do groups[c.key] = {} end
	local free, total = 0, 0

	for _, bag in ipairs(self.bagList()) do
		for slot = 1, numSlots(bag) do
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

	for _, b in pairs(self.slots) do b:Hide() end
	for _, h in ipairs(self.headers) do h:Hide() end

	local content = self.content
	local y, used = 0, 0
	local width = cols * SLOT + (cols - 1) * GAP
	for _, c in ipairs(CATEGORIES) do
		local list = groups[c.key]
		if #list > 0 and not (c.key == "empty" and ns.db.bags.hideEmpty) then
			used = used + 1
			local h = self:header(used)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
			h:SetText(c.label .. "  " .. Theme.Hex(Theme.colors.muted) .. #list .. "|r")
			h:Show()
			y = y + HEADER_H
			for i, entry in ipairs(list) do
				local b = self:button(entry.bag, entry.slot)
				b.afoCategoryLabel = c.label
				local col = (i - 1) % cols
				local row = math.floor((i - 1) / cols)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", content, "TOPLEFT", col * (SLOT + GAP), -(y + row * (SLOT + GAP)))
				self:updateButton(b, entry.bag, entry.slot, entry.info)
				b:Show()
			end
			y = y + math.ceil(#list / cols) * (SLOT + GAP) + 6
		end
	end

	content:SetSize(width, math.max(y, 1))
	frame:SetSize(math.max(width, self.barButtons and #self.barButtons * 30 or 0) + PAD * 2, y + 26 + 34 + 30 + self.barH)
	if self.UpdateBar then self:UpdateBar() end
	if self.showMoney then
		local copper = GetMoney() or 0
		self.moneyText:SetText(string.format("|cffffd24d%d|rg  |cffd0d0d0%d|rs  |cffe8a060%d|rc",
			math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100))
	else
		self.moneyText:SetText("")
	end
	local pct = total > 0 and free / total * 100 or 0
	local col = pct > 30 and "|cff7be08f" or pct > 10 and "|cffffcc44" or "|cffff5555"
	self.freeText:SetText(string.format("%s%d|r%s liberi su %d|r", col, free, Theme.Hex(Theme.colors.muted), total))
end

function Window:RequestUpdate()
	if self.pending then return end
	self.pending = true
	C_Timer.After(0.05, function()
		self.pending = false
		local ok, err = pcall(self.Update, self)
		if not ok then geterrorhandler()(err) end
	end)
end

-- Crea i pulsanti che mancano (solo fuori dal combattimento).
function Window:EnsureButtons()
	if InCombatLockdown() then
		ns.AfterCombat(function() self:EnsureButtons() self:RequestUpdate() end)
		return
	end
	for _, bag in ipairs(self.bagList()) do
		for slot = 1, numSlots(bag) do self:button(bag, slot) end
	end
end

local function textButton(parent, label, onClick, tip)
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
	Theme.WowButton(b, bg, t)
	return b
end

-- Le borse montate: una fila di caselle per cambiarle o toglierle, come nella
-- barra di Blizzard. Trascina una borsa sulla casella per montarla; clic su una
-- borsa montata per prenderla in mano.
local function bagInvID(bag)
	local fn = C_Container and C_Container.ContainerIDToInventoryID
	if not fn then return end
	local ok, id = pcall(fn, bag)
	return ok and id or nil
end

local function barButton(parent, bag)
	local inv = bagInvID(bag)
	if not inv then return end
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(26, 26)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.45)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.15)
	local function take()
		if InCombatLockdown() then return end
		if CursorHasItem and CursorHasItem() then
			pcall(PutItemInBag, inv)
		else
			pcall(PickupBagFromSlot, inv)
		end
	end
	b:SetScript("OnClick", take)
	b:SetScript("OnReceiveDrag", take)
	b:SetScript("OnDragStart", function() if not InCombatLockdown() then pcall(PickupBagFromSlot, inv) end end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if GetInventoryItemTexture("player", inv) then
			GameTooltip:SetInventoryItem("player", inv)
		else
			GameTooltip:AddLine("Casella borsa vuota", 1, 1, 1)
			GameTooltip:AddLine("Trascinaci una borsa per montarla.", 0.7, 0.7, 0.7)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b.inv = inv
	return b
end

function Window:UpdateBar()
	for i, b in ipairs(self.barButtons or {}) do
		local tex = GetInventoryItemTexture("player", b.inv)
		b.icon:SetTexture(tex or "Interface\PaperDoll\UI-PaperDoll-Slot-Bag")
		b.icon:SetDesaturated(not tex)
		b.icon:SetAlpha(tex and 1 or 0.5)
	end
end

-- opts: name, title, prefix, bagList, cfg (tabella con point e columns),
--       fallback (punto di partenza), showMoney, sort (funzione), onShow,
--       onHide, sounds, barBags (borse montate da mostrare come caselle)
local function NewWindow(opts)
	local self = setmetatable({
		holders = {}, slots = {}, headers = {}, query = "",
		bagList = opts.bagList, cfg = opts.cfg, prefix = opts.prefix, showMoney = opts.showMoney,
		barH = 0,
	}, Window)

	local frame = CreateFrame("Frame", opts.name, UIParent)
	self.frame = frame
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		self.cfg.point = ns.SavePoint(f)
	end)
	ns.RestorePoint(frame, self.cfg.point, opts.fallback)
	Theme.Window(frame, 26)
	tinsert(UISpecialFrames, opts.name)

	local title = frame:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", PAD, -7)
	title:SetText(opts.title)

	local m = Theme.colors.muted
	local close = CreateFrame("Button", nil, frame)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -3, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	x:SetFont(Theme.fontBold, 16, "")
	x:SetPoint("CENTER")
	x:SetText("×")
	x:SetTextColor(m[1], m[2], m[3])
	close:SetScript("OnEnter", function() x:SetTextColor(1, 0.4, 0.4) end)
	close:SetScript("OnLeave", function() x:SetTextColor(m[1], m[2], m[3]) end)
	close:SetScript("OnClick", function() frame:Hide() end)

	-- Ricerca
	local search = CreateFrame("EditBox", opts.name .. "Search", frame)
	self.search = search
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
	search:SetScript("OnTextChanged", function(s)
		self.query = (s:GetText() or ""):lower()
		hint:SetShown(self.query == "")
		self:RequestUpdate()
	end)
	search:SetScript("OnEscapePressed", function(s)
		s:SetText("")
		s:ClearFocus()
	end)
	search:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)

	if opts.barBags then
		self.barButtons = {}
		for _, bag in ipairs(opts.barBags()) do
			local b = barButton(frame, bag)
			if b then
				local n = #self.barButtons
				b:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + n * 30, -60)
				self.barButtons[n + 1] = b
			end
		end
		if #self.barButtons > 0 then self.barH = 32 end
	end

	self.content = CreateFrame("Frame", nil, frame)
	self.content:SetPoint("TOPLEFT", PAD, -62 - self.barH)
	self.content:SetSize(10, 10)

	-- Barra in basso
	self.moneyText = frame:CreateFontString(nil, "OVERLAY")
	self.moneyText:SetFont(Theme.fontBold, 12, "")
	self.moneyText:SetPoint("BOTTOMLEFT", PAD, 10)
	self.freeText = frame:CreateFontString(nil, "OVERLAY")
	self.freeText:SetFont(Theme.font, 12, "")
	self.freeText:SetPoint("LEFT", self.moneyText, "RIGHT", self.showMoney and 14 or 0, 0)

	local sort = textButton(frame, "Riordina", function() if opts.sort then pcall(opts.sort) end end, opts.sortTip)
	sort:SetPoint("BOTTOMRIGHT", -PAD, 8)
	local cols = textButton(frame, "Colonne", function()
		local c = self.cfg.columns or COLUMNS_DEFAULT
		c = c + 2
		if c > 16 then c = 6 end
		self.cfg.columns = c
		self:RequestUpdate()
	end, "Cambia il numero di colonne (6-16)")
	cols:SetPoint("RIGHT", sort, "LEFT", -4, 0)

	frame:SetScript("OnShow", function()
		self:RequestUpdate()
		if opts.openSound and PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT[opts.openSound]) end
		if opts.onShow then opts.onShow() end
	end)
	frame:SetScript("OnHide", function()
		search:ClearFocus()
		if opts.closeSound and PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT[opts.closeSound]) end
		if opts.onHide then opts.onHide() end
	end)
	frame:Hide()
	return self
end

--------------------------------------------------------------------------------
-- Borse
--------------------------------------------------------------------------------

local bagWin

local function build()
	bagWin = NewWindow({
		name = "AFOBagFrame", title = "Borse", prefix = "AFOBagItem", bagList = playerBags,
			barBags = function()
				local list = {}
				for bag = 1, (NUM_BAG_SLOTS or 4) do list[#list + 1] = bag end
				local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
				if reagent then list[#list + 1] = reagent end
				return list
			end,
		cfg = ns.db.bags, fallback = { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -8, 72 },
		showMoney = true, sort = function() C_Container.SortBags() end, sortTip = "Riordina gli oggetti nelle borse",
		openSound = "IG_BACKPACK_OPEN", closeSound = "IG_BACKPACK_CLOSE",
	})
	bagWin:EnsureButtons()
	for _, b in pairs(bagWin.slots) do b:Hide() end
end

function Bags.Update() if bagWin then bagWin:Update() end end
local function requestUpdate() if bagWin then bagWin:RequestUpdate() end end

-- Le funzioni di Blizzard si chiamano a catena (ToggleAllBags chiama
-- OpenAllBags...): raccogliamo le richieste dello stesso istante e
-- decidiamo una volta sola. "Apri/chiudi" vince su "apri" e "chiudi".
local intents = {}
local resolving = false

local function resolve()
	resolving = false
	local frame = bagWin and bagWin.frame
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

--------------------------------------------------------------------------------
-- Banca
--   La finestra di Blizzard resta "aperta" (se si chiudesse, il gioco
--   chiuderebbe la banca) ma diventa invisibile e fuori dallo schermo.
--------------------------------------------------------------------------------

local bankWin
local bankOpen = false

local function blizzardBank(show)
	local f = BankFrame
	if not f then return end
	if not f.afoPoint then
		local p, rel, rp, x, y = f:GetPoint(1)
		f.afoPoint = { p, rel, rp, x, y }
	end
	if show then
		f:SetAlpha(1)
		f:ClearAllPoints()
		f:SetPoint(f.afoPoint[1] or "TOPLEFT", f.afoPoint[2] or UIParent, f.afoPoint[3] or "TOPLEFT", f.afoPoint[4] or 16, f.afoPoint[5] or -116)
	else
		f:SetAlpha(0)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -3000, 0)
	end
end

local function buildBank()
	ns.db.bags.bank = ns.db.bags.bank or {}
	bankWin = NewWindow({
		name = "AFOBankFrame", title = "Banca", prefix = "AFOBankItem", bagList = bankBags,
		cfg = ns.db.bags.bank, fallback = { "TOPLEFT", UIParent, "TOPLEFT", 40, -120 },
		showMoney = false, sortTip = "Riordina gli oggetti in banca",
		sort = function()
			if C_Container.SortBankBags then C_Container.SortBankBags() end
			if C_Container.SortAccountBankBags and ns.db.bags.sortAccount then C_Container.SortAccountBankBags() end
		end,
		-- Chiudendo la nostra finestra si chiude la banca, come in Blizzard.
		onHide = function() if bankOpen and CloseBankFrame then pcall(CloseBankFrame) end end,
	})
	-- Nuove schede della banca: compare solo se il gioco ne permette l'acquisto.
	local buy = textButton(bankWin.frame, "+ Scheda", function()
		local bankType = Enum and Enum.BankType and Enum.BankType.Character
		if not bankType then return end
		if StaticPopupDialogs and StaticPopupDialogs["CONFIRM_BUY_BANK_TAB"] then
			StaticPopup_Show("CONFIRM_BUY_BANK_TAB", nil, nil, { bankType = bankType })
		elseif C_Bank and C_Bank.PurchaseBankTab then
			pcall(C_Bank.PurchaseBankTab, bankType)
		end
	end, "Compra una nuova scheda della banca")
	buy:SetSize(62, 20)
	buy:SetPoint("BOTTOMLEFT", bankWin.frame, "BOTTOMLEFT", PAD + 74, 8)
	buy:SetFrameLevel(bankWin.frame:GetFrameLevel() + 20)
	buy:Hide()
	bankWin.buyButton = buy
end

local function updateBankBuy()
	local buy = bankWin and bankWin.buyButton
	if not buy then return end
	local bankType = Enum and Enum.BankType and Enum.BankType.Character
	local can = bankType and C_Bank and C_Bank.CanPurchaseBankTab and Safe.Call(C_Bank.CanPurchaseBankTab, bankType)
	buy:SetShown(can and true or false)
end

ns.On("BANKFRAME_OPENED", function()
	Bags.Open()
	if not (ns.db.bags.enabled and ns.db.bags.bankEnabled ~= false) then return end
	if InCombatLockdown() then return end
	if not bankWin then buildBank() end
	bankOpen = true
	blizzardBank(false)
	bankWin:EnsureButtons()
	bankWin.frame:Show()
	bankWin:RequestUpdate()
	updateBankBuy()
	-- I dati dell'acquisto arrivano un attimo dopo l'apertura.
	C_Timer.After(0.5, updateBankBuy)
end)
ns.On("BANKFRAME_CLOSED", function()
	bankOpen = false
	if bankWin then bankWin.frame:Hide() end
	blizzardBank(true)
end)
for _, e in ipairs({ "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "BANK_TABS_CHANGED", "BANK_BAG_SLOT_FLAGS_UPDATED" }) do
	ns.On(e, function()
		if bankWin and bankOpen then bankWin:EnsureButtons() bankWin:RequestUpdate() updateBankBuy() end
	end)
end

-- Diagnostica: quali contenitori della banca vede il gioco.
ns.Command("bancadiag", "elenca i contenitori della banca (con la banca aperta)", function()
	local parts = {}
	for _, bag in ipairs(bankBags()) do parts[#parts + 1] = bag .. "=" .. numSlots(bag) end
	ns.Print("banca (come la vediamo): " .. (#parts > 0 and table.concat(parts, ", ") or "nessun contenitore (apri la banca)"))
	-- Tutti i contenitori noti al gioco: nome, numero, posti e liberi.
	local rows = {}
	for name, id in pairs((Enum and Enum.BagIndex) or {}) do
		if type(id) == "number" then
			local n = numSlots(id)
			local free = Safe.Call(C_Container.GetContainerNumFreeSlots, id)
			if n > 0 then rows[#rows + 1] = { id = id, text = name .. "=" .. id .. " posti " .. n .. " liberi " .. tostring(free) } end
		end
	end
	table.sort(rows, function(x, y) return x.id < y.id end)
	for _, r in ipairs(rows) do ns.Print(r.text) end
	ns.Print("NUM_BAG_SLOTS=" .. tostring(NUM_BAG_SLOTS) .. " NUM_BANKBAGSLOTS=" .. tostring(NUM_BANKBAGSLOTS))
	local bt = Enum and Enum.BankType and Enum.BankType.Character
	ns.Print("C_Bank=" .. tostring(C_Bank ~= nil) .. " tipo=" .. tostring(bt) .. " compra="
		.. tostring(bt and C_Bank and C_Bank.CanPurchaseBankTab and Safe.Call(C_Bank.CanPurchaseBankTab, bt))
		.. " popup=" .. tostring(StaticPopupDialogs and StaticPopupDialogs["CONFIRM_BUY_BANK_TAB"] ~= nil))
end)

--------------------------------------------------------------------------------
-- Aggiornamenti
--------------------------------------------------------------------------------

for _, e in ipairs({ "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY",
	"QUEST_ACCEPTED", "QUEST_REMOVED", "INVENTORY_SEARCH_UPDATE", "BAG_CONTAINER_UPDATE" }) do
	ns.On(e, function()
		requestUpdate()
		if bankWin and bankOpen then bankWin:RequestUpdate() updateBankBuy() end
	end)
end
-- Una borsa nuova: servono pulsanti nuovi (solo fuori dal combattimento).
ns.On("BAG_CONTAINER_UPDATE", function()
	if bagWin then bagWin:EnsureButtons() requestUpdate() end
	if bankWin and bankOpen then bankWin:EnsureButtons() end
end)
ns.On("MERCHANT_SHOW", function() Bags.Open() end)
ns.On("MAIL_SHOW", function() Bags.Open() end)
ns.On("AUCTION_HOUSE_SHOW", function() Bags.Open() end)
ns.On("TRADE_SHOW", function() Bags.Open() end)

ns.Toggle("Borse", "Borse unificate di All For One (al posto di quelle di Blizzard)", "bags", "enabled",
	function() ns.Print("Serve /reload per applicare.") end, "Serve /reload.")
ns.Option({
	section = "Borse", label = "Banca unificata (stessa finestra delle borse)",
	get = function() return ns.db.bags.bankEnabled ~= false end,
	set = function(v) ns.db.bags.bankEnabled = v end,
	note = "Vale alla prossima apertura della banca.",
})
ns.Toggle("Borse", "Nascondi la sezione Posti liberi", "bags", "hideEmpty", function() requestUpdate() end,
	"Per mettere un oggetto in un posto preciso lascia la sezione visibile.")
