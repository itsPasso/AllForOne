--------------------------------------------------------------------------------
-- All For One: Retail: vendita dal mercante
--   La cianfrusaglia grigia si vende da sola. Il resto lo scegli nel menu, e
--   prima di vendere compare l'elenco:
--     click          questa volta tienilo
--     tasto destro   non venderlo mai più
--   Mai in vendita: oggetti dei set, di missione, non vincolati (all'asta
--   valgono), monili, epici o meglio oltre la qualità scelta, senza prezzo.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local open, win, ticker = false, nil, nil
local icons, list = {}, {}

local function money(copper) return C_CurrencyInfo.GetCoinTextureString(copper) end

local function protected(bag, slot, info)
	if info.isLocked or info.hasNoValue or ns.char.keep[info.itemID] then return true end
	if Safe.Call(C_Container.GetContainerItemEquipmentSetInfo, bag, slot) then return true end
	local quest = Safe.Call(C_Container.GetContainerItemQuestInfo, bag, slot)
	if quest and (quest.isQuestItem or quest.questID) then return true end
	local refund = Safe.Call(C_Container.GetContainerItemPurchaseInfo, bag, slot, false)
	return refund and (refund.refundSeconds or 0) > 0 or false
end

local IC = Enum.ItemClass
local MATERIALS = { [IC.Tradegoods] = true, [IC.Reagent] = true, [IC.Gem] = true, [IC.ItemEnhancement] = true }

-- Perché venderlo, oppure nil. I grigi li vende già il gioco.
local function reason(info)
	local cfg = ns.db.vendor
	local _, _, quality, _, minLevel, _, _, _, _, _, price, class, _, _, expansion, _, reagent = C_Item.GetItemInfo(info.hyperlink)
	if not quality or quality == Enum.ItemQuality.Poor or (price or 0) == 0 then return end
	local old = expansion and expansion < (LE_EXPANSION_LEVEL_CURRENT or GetExpansionLevel())
	if class == IC.Weapon or class == IC.Armor then
		if not cfg.weaker or not info.isBound or quality > cfg.weakerQuality or not ns.Upgrades.IsGear(info.itemID) then return end
		if (minLevel or 0) <= UnitLevel("player") and Safe.Call(C_PlayerInfo.CanUseItem, info.itemID) == false then
			return "La tua classe non può usarlo", price
		end
		if ns.Upgrades.IsWeaker(info, cfg.weakerGap) then return "Più debole di quello che porti", price end
	elseif MATERIALS[class] or reagent then
		if cfg.reagents == "all" then return "Reagente", price end
		if cfg.reagents == "old" and old then return "Reagente di vecchie espansioni", price end
	elseif class == IC.Consumable then
		if cfg.consumables and old then return "Consumabile di vecchie espansioni", price end
	end
end

local function collect()
	local found = {}
	local bags = { Enum.BagIndex.ReagentBag }
	for bag = 0, NUM_BAG_SLOTS do bags[#bags + 1] = bag end
	for _, bag in ipairs(bags) do
		for slot = 1, Safe.Call(C_Container.GetContainerNumSlots, bag) or 0 do
			local info = Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
			if info and info.hyperlink and not protected(bag, slot, info) then
				local why, price = reason(info)
				if why then
					found[#found + 1] = { bag = bag, slot = slot, info = info, why = why, value = price * (info.stackCount or 1) }
				end
			end
		end
	end
	return found
end

--------------------------------------------------------------------------------
-- Vendita: un oggetto alla volta. Prima di ognuno si ricontrolla che il
-- mercante sia aperto e che in quel posto ci sia ancora lo stesso oggetto:
-- lontano dal mercante lo stesso comando lo userebbe invece di venderlo.
--------------------------------------------------------------------------------

local function stop()
	if ticker then ticker:Cancel() ticker = nil end
end

local function sell(items)
	stop()
	local i, count, total = 0, 0, 0
	ticker = C_Timer.NewTicker(0.15, function()
		i = i + 1
		local e = items[i]
		if not (e and open and MerchantFrame:IsShown()) then
			stop()
			if count > 0 then ns.Print("venduti " .. count .. " oggetti per " .. money(total) .. ".") end
			return
		end
		local now = Safe.Call(C_Container.GetContainerItemInfo, e.bag, e.slot)
		if not now or now.hyperlink ~= e.info.hyperlink or now.isLocked or e.skip then return end
		if CursorHasItem() or SpellIsTargeting() then return end
		C_Container.UseContainerItem(e.bag, e.slot)
		count, total = count + 1, total + e.value
	end)
end

--------------------------------------------------------------------------------
-- L'elenco da confermare
--------------------------------------------------------------------------------

local COLS, SIZE, GAP = 9, 34, 4
local draw

local function iconFor(i)
	local b = icons[i]
	if b then return b end
	b = CreateFrame("Button", nil, win)
	b:SetSize(SIZE, SIZE)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(self, button)
		local e = self.entry
		if button == "RightButton" then
			ns.char.keep[e.info.itemID] = true
			for j = #list, 1, -1 do if list[j].info.itemID == e.info.itemID then table.remove(list, j) end end
			ns.Print("non venderò più " .. e.info.hyperlink .. ".")
			GameTooltip:Hide()
		else
			e.skip = not e.skip
		end
		draw()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink(self.entry.info.hyperlink)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(self.entry.why, 1, 0.82, 0)
		GameTooltip:AddLine("Click: questa volta tienilo", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("Tasto destro: non venderlo mai", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	icons[i] = b
	return b
end

function draw()
	if #list == 0 then win:Hide() return end
	local total, selling = 0, 0
	for i, e in ipairs(list) do
		local b = iconFor(i)
		b.entry = e
		b.icon:SetTexture(e.info.iconFileID)
		b.icon:SetDesaturated(e.skip or false)
		b:SetAlpha(e.skip and 0.35 or 1)
		b.count:SetText((e.info.stackCount or 1) > 1 and e.info.stackCount or "")
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 18 + (i - 1) % COLS * (SIZE + GAP), -58 - math.floor((i - 1) / COLS) * (SIZE + GAP))
		b:Show()
		if not e.skip then total, selling = total + e.value, selling + 1 end
	end
	for i = #list + 1, #icons do icons[i]:Hide() end
	win.total:SetText(selling .. " oggetti, " .. money(total))
	win.note:SetText(selling > 12 and "Puoi ricomprare solo gli ultimi 12." or "")
	win:SetHeight(58 + math.ceil(#list / COLS) * (SIZE + GAP) + 66)
end

local function build()
	win = Theme.Window("RetailBetaVendor", "Vendo anche questi?")
	win:SetWidth(36 + COLS * (SIZE + GAP) - GAP)
	win:SetFrameStrata("DIALOG")
	ns.Movable(win, "vendor", "", { "LEFT", UIParent, "LEFT", 420, 60 }, nil, true)
	win.total = Theme.Text(win, "GameFontNormal")
	win.total:SetPoint("TOPLEFT", 18, -34)
	win.note = Theme.Text(win, "GameFontHighlightSmall", Theme.colors.muted)
	win.note:SetPoint("BOTTOMLEFT", 18, 42)
	Theme.Button(win, "Vendi", 130, function() win:Hide() sell(list) end):SetPoint("BOTTOMLEFT", 16, 14)
	Theme.Button(win, "Non ora", 130, function() win:Hide() end):SetPoint("BOTTOMRIGHT", -14, 14)
	win:Hide()
end

ns.On("MERCHANT_SHOW", function()
	open = true
	if IsShiftKeyDown() or not ns.Enabled("vendor") then return end
	-- Su Retail la vendita dei grigi è una funzione del gioco.
	if ns.db.vendor.junk and Safe.Call(C_MerchantFrame.IsSellAllJunkEnabled) then
		Safe.Call(C_MerchantFrame.SellAllJunkItems)
	end
	C_Timer.After(0.6, function()
		if not open then return end
		list = collect()
		if #list == 0 then return end
		if not ns.db.vendor.confirm then sell(list) return end
		if not win then build() end
		draw()
		win:Show()
	end)
end)

ns.On("MERCHANT_CLOSED", function()
	open = false
	stop()
	if win then win:Hide() end
end)

ns.Module({
	key = "vendor", group = "Oggetti", name = "Vendita automatica", icon = "Interface\\Icons\\INV_Misc_Coin_02",
	desc = "Vende da sola quello che non ti serve quando apri un mercante. Shift mentre lo apri: questa volta non vende.",
	options = {
		{ type = "check", key = "junk", label = "Cianfrusaglia grigia" },
		{ type = "check", key = "weaker", label = "Equipaggiamento più debole del mio", note = "Solo oggetti già vincolati a te. Mai monili o pezzi dei tuoi set." },
		{ type = "choice", key = "weakerQuality", label = "Fino alla qualità", values = { { 2, "Non comune" }, { 3, "Raro" }, { 4, "Epico" } } },
		{ type = "choice", key = "weakerGap", label = "Almeno più debole di", values = { { 1, "1 livello" }, { 10, "10 livelli" }, { 25, "25 livelli" }, { 50, "50 livelli" } } },
		{ type = "choice", key = "reagents", label = "Reagenti", values = { { "none", "Mai" }, { "old", "Vecchi" }, { "all", "Tutti" } }, note = "All'asta possono valere molto di più." },
		{ type = "check", key = "consumables", label = "Consumabili di vecchie espansioni" },
		{ type = "check", key = "confirm", label = "Chiedimi conferma con l'elenco", note = "I grigi si vendono sempre senza chiedere." },
		{ type = "button", label = "Azzera i \"mai vendere\"", click = function()
			wipe(ns.char.keep)
			ns.Print("elenco \"mai vendere\" azzerato.")
		end },
	},
})
