--------------------------------------------------------------------------------
-- All For One: trova (GPS verso i servizi)
--   La freccia ti porta all'NPC più vicino del tipo che cerchi: locanda,
--   banca, riparazioni, maestro di volo, posta, istruttori di classe e di
--   professione, cibo, acqua, frecce e proiettili, reagenti...
--   I dati vengono dal database di Questie (solo lettura): servono Questie e
--   QuestieDB attivi. Considera solo gli NPC amici della tua fazione.
--   Uso: /afo trova banca   oppure il pulsante "Trova" sul tracker.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme, Nav = ns.Safe, ns.Theme, ns.Nav

local Finder = {}
ns.Finder = Finder

local function module(name)
	if not QuestieLoader then return end
	local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
	return ok and m or nil
end

-- Categorie mostrate nel menu: { chiave Questie, nome italiano, parole per /afo trova, icona }
local CATEGORIES = {
	{ "Innkeeper", "Locanda", { "locanda", "oste", "inn" }, "Interface\\Minimap\\tracking\\innkeeper" },
	{ "Flight Master", "Maestro di volo", { "volo", "grifone", "viverna", "flight", "taxi" }, "Interface\\Minimap\\tracking\\flightmaster" },
	{ "Repair", "Riparazioni", { "ripara", "fabbro", "repair" }, "Interface\\Minimap\\tracking\\repair" },
	{ "Banker", "Banca", { "banca", "bank" }, "Interface\\Minimap\\tracking\\banker" },
	{ "Mailbox", "Cassetta postale", { "posta", "mail", "cassetta" }, "Interface\\Minimap\\tracking\\mailbox", object = true },
	{ "Class Trainer", "Istruttore di classe", { "classe", "istruttore", "trainer" }, "Interface\\Minimap\\tracking\\class" },
	{ "Auctioneer", "Casa d'aste", { "asta", "aste", "auction" }, "Interface\\Minimap\\tracking\\auctioneer" },
	{ "Stable Master", "Stalla", { "stalla", "stable" }, "Interface\\Minimap\\tracking\\stablemaster" },
	{ "Weapon Master", "Maestro d'armi", { "armi", "weapon" }, "Interface\\Minimap\\tracking\\class" },
	{ "Food", "Cibo", { "cibo", "food" }, 133964 },
	{ "Drink", "Acqua e bevande", { "acqua", "bere", "bevande", "drink" }, 134712 },
	{ "Ammo", "Frecce e proiettili", { "frecce", "proiettili", "munizioni", "ammo" }, "Interface\\Minimap\\tracking\\ammunition" },
	{ "Reagents", "Reagenti", { "reagenti", "reagents" }, "Interface\\Minimap\\tracking\\reagents" },
	{ "Trade Goods", "Materiali", { "materiali", "filo", "trade" }, 132912 },
	{ "Bags", "Borse", { "borse", "borsa", "bags" }, 133634 },
	{ "Poisons", "Veleni", { "veleni", "poisons" }, "Interface\\Minimap\\tracking\\poisons" },
	{ "Spirit Healer", "Guaritore spirituale", { "spirito", "guaritore", "spirit" }, "Interface\\raidframe\\raid-icon-rez" },
	{ "Battlemaster", "Maestro di battaglia", { "battaglia", "pvp", "battlemaster" }, "Interface\\Minimap\\tracking\\battlemaster" },
}

-- Istruttori di professione (chiavi numeriche di Questie = ID della professione).
local PROFESSIONS = {
	{ 186, "Istruttore di Estrazione", { "estrazione", "mining", "minatore" } },
	{ 182, "Istruttore di Erboristeria", { "erboristeria", "herbalism", "erbe" } },
	{ 393, "Istruttore di Scuoiatura", { "scuoiatura", "skinning" } },
	{ 171, "Istruttore di Alchimia", { "alchimia", "alchemy" } },
	{ 164, "Istruttore di Forgiatura", { "forgiatura", "blacksmithing", "fabbro d'armi" } },
	{ 165, "Istruttore di Conciatura", { "conciatura", "leatherworking", "pelli" } },
	{ 197, "Istruttore di Sartoria", { "sartoria", "tailoring" } },
	{ 202, "Istruttore di Ingegneria", { "ingegneria", "engineering" } },
	{ 333, "Istruttore di Incantamento", { "incantamento", "enchanting" } },
	{ 185, "Istruttore di Cucina", { "cucina", "cooking" } },
	{ 129, "Istruttore di Primo soccorso", { "primo soccorso", "first aid", "bende" } },
	{ 356, "Istruttore di Pesca", { "pesca", "fishing" } },
	{ 762, "Istruttore di Cavalcare", { "cavalcare", "riding", "cavalcatura" } },
}

local function idsFor(key)
	local Townsfolk = module("Townsfolk")
	local list
	if Townsfolk then
		list = (Townsfolk.townsfolk and Townsfolk.townsfolk[key])
			or (Townsfolk.professionTrainers and Townsfolk.professionTrainers[key])
	end
	if not list and Questie and Questie.db and Questie.db.char then
		list = (Questie.db.char.townsfolk and Questie.db.char.townsfolk[key])
			or (Questie.db.char.vendorList and Questie.db.char.vendorList[key])
	end
	return list
end

-- Trova il più vicino e accende la freccia.
function Finder.Go(key, label, isObject)
	if not (Questie and Questie.API and Questie.API.isReady) then
		ns.Print("per trovare gli NPC servono Questie e QuestieDB attivi (e caricati).")
		return false
	end
	local ids = idsFor(key)
	if not ids or not next(ids) then
		ns.Print("nessun dato per: " .. label .. ".")
		return false
	end
	local DistanceUtils, ZoneDB = module("DistanceUtils"), module("ZoneDB")
	if not (DistanceUtils and DistanceUtils.GetNearestFinisherOrStarter and ZoneDB) then return false end
	local query = isObject and { GameObject = ids } or { NPC = ids }
	local spawn, areaID, name, distance = Safe.Call(DistanceUtils.GetNearestFinisherOrStarter, query)
	if not (spawn and areaID) or (distance and distance >= 500000) then
		ns.Print("nessun " .. label:lower() .. " su questo continente.")
		return false
	end
	local mapID = Safe.Call(ZoneDB.GetUiMapIdByAreaId, ZoneDB, areaID)
	if not mapID or spawn[1] < 0 then
		ns.Print("posizione non disponibile per " .. label:lower() .. ".")
		return false
	end
	return Nav.Set({
		mapID = mapID, x = spawn[1] / 100, y = spawn[2] / 100, source = "finder",
		title = name or label, subtitle = label,
	})
end

local function match(text, words)
	for _, w in ipairs(words) do
		if text:find(w, 1, true) or w:find(text, 1, true) then return true end
	end
end

ns.Command("trova", "<cosa>  es. banca, locanda, volo, ripara, posta, classe, cibo, acqua, estrazione", function(rest)
	local text = (rest or ""):lower()
	if text == "" then
		Finder.ToggleMenu()
		return
	end
	for _, c in ipairs(CATEGORIES) do
		if match(text, c[3]) then return Finder.Go(c[1], c[2], c.object) end
	end
	for _, p in ipairs(PROFESSIONS) do
		if match(text, p[3]) then return Finder.Go(p[1], p[2]) end
	end
	ns.Print("non so cosa cercare per \"" .. rest .. "\". Prova: banca, locanda, volo, ripara, posta, classe, cibo, acqua.")
end)

--------------------------------------------------------------------------------
-- Menu "Trova"
--------------------------------------------------------------------------------

local menu

local function buildMenu()
	menu = CreateFrame("Frame", "AFOFinderMenu", UIParent)
	menu:SetFrameStrata("DIALOG")
	menu:SetClampedToScreen(true)
	Theme.Panel(menu, { 0.05, 0.06, 0.08, 0.97 })
	tinsert(UISpecialFrames, "AFOFinderMenu")

	local title = Theme.Text(menu, 13, Theme.colors.text)
	Theme.SetFont(title, 13, "", true)
	title:SetPoint("TOPLEFT", 10, -8)
	title:SetText("Trova il più vicino")

	local y = 30
	local function addRow(label, icon, onClick)
		local row = CreateFrame("Button", nil, menu)
		row:SetHeight(20)
		row:SetPoint("TOPLEFT", 4, -y)
		row:SetPoint("RIGHT", menu, "RIGHT", -4, 0)
		local hl = row:CreateTexture(nil, "BACKGROUND")
		hl:SetTexture(Theme.white)
		hl:SetVertexColor(1, 1, 1, 0.07)
		hl:SetAllPoints()
		hl:Hide()
		local ic = row:CreateTexture(nil, "ARTWORK")
		ic:SetSize(16, 16)
		ic:SetPoint("LEFT", 6, 0)
		if icon then ic:SetTexture(icon) end
		local text = Theme.Text(row, 12)
		text:SetPoint("LEFT", ic, "RIGHT", 8, 0)
		text:SetText(label)
		row:SetScript("OnEnter", function() hl:Show() end)
		row:SetScript("OnLeave", function() hl:Hide() end)
		row:SetScript("OnClick", function()
			menu:Hide()
			onClick()
		end)
		y = y + 20
	end

	for _, c in ipairs(CATEGORIES) do
		addRow(c[2], c[4], function() Finder.Go(c[1], c[2], c.object) end)
	end
	y = y + 6
	local sub = Theme.Text(menu, 11, Theme.colors.header)
	sub:SetPoint("TOPLEFT", 10, -y)
	sub:SetText("Istruttori di professione")
	y = y + 18
	for _, p in ipairs(PROFESSIONS) do
		addRow(p[2], "Interface\\Minimap\\tracking\\profession", function() Finder.Go(p[1], p[2]) end)
	end
	y = y + 6
	local sub2 = Theme.Text(menu, 11, Theme.colors.header)
	sub2:SetPoint("TOPLEFT", 10, -y)
	sub2:SetText("Raccolta")
	y = y + 18
	addRow("Vena più vicina", "Interface\\Icons\\Trade_Mining", function() if ns.Gather then ns.Gather.NavigateNearest("mining") end end)
	addRow("Erba più vicina", "Interface\\Icons\\Trade_Herbalism", function() if ns.Gather then ns.Gather.NavigateNearest("herb") end end)

	menu:SetSize(230, y + 8)
	menu:Hide()
end

function Finder.ToggleMenu(anchor)
	if not menu then buildMenu() end
	if menu:IsShown() then menu:Hide() return end
	menu:ClearAllPoints()
	if anchor then
		menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
	else
		menu:SetPoint("CENTER")
	end
	menu:Show()
end
