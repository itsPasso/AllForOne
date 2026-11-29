--------------------------------------------------------------------------------
-- All For One: raccolta (miniere ed erbe)
--   Due fonti di punti:
--     1. il database di Questie, se contiene le vene e le erbe (lo leggiamo
--        soltanto);
--     2. i nodi che raccogli tu: ogni volta che estrai o raccogli, All For One
--        salva il punto. Più giochi, più la mappa si riempie.
--   I punti della zona in cui sei compaiono su minimappa e mappa del mondo.
--   Comandi:
--     /afo miniera | erba        freccia al nodo più vicino
--     /afo cerca <nome>          es. /afo cerca mithril
--     /afo giro miniera | erba   giro continuo: finito un nodo, va al prossimo
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme, Nav = ns.Safe, ns.Theme, ns.Nav

local Gather = {}
ns.Gather = Gather

local MINING, HERB = "mining", "herb"
local MERGE_YARDS = 15          -- due punti più vicini di così sono lo stesso nodo
local VISITED_SECONDS = 300     -- un nodo appena raccolto non viene riproposto per 5 minuti

local ICONS = {
	[MINING] = "Interface\\Icons\\Trade_Mining",
	[HERB] = "Interface\\Icons\\Trade_Herbalism",
}

-- Oggetti di gioco (ID di Classic) con il nome inglese. Il client di Forever
-- dell'utente è in inglese; per altre lingue il riconoscimento passa anche
-- dal nome della spell (vedi sotto).
local NODES = {
	-- miniere
	[1731] = { MINING, "Copper Vein" },       [1732] = { MINING, "Tin Vein" },
	[1733] = { MINING, "Silver Vein" },       [1734] = { MINING, "Gold Vein" },
	[1735] = { MINING, "Iron Deposit" },      [2040] = { MINING, "Mithril Deposit" },
	[2047] = { MINING, "Truesilver Deposit" },[1610] = { MINING, "Incendicite Mineral Vein" },
	[2653] = { MINING, "Lesser Bloodstone Deposit" }, [19903] = { MINING, "Indurium Mineral Vein" },
	[324] = { MINING, "Small Thorium Vein" }, [175404] = { MINING, "Rich Thorium Vein" },
	[165658] = { MINING, "Dark Iron Deposit" },
	[73940] = { MINING, "Ooze Covered Silver Vein" }, [73941] = { MINING, "Ooze Covered Gold Vein" },
	[123308] = { MINING, "Ooze Covered Mithril Deposit" }, [123309] = { MINING, "Ooze Covered Truesilver Deposit" },
	[123310] = { MINING, "Ooze Covered Thorium Vein" }, [177388] = { MINING, "Ooze Covered Rich Thorium Vein" },
	[181108] = { MINING, "Hakkari Thorium Vein" },
	-- erbe
	[1618] = { HERB, "Peacebloom" },   [1617] = { HERB, "Silverleaf" },   [1619] = { HERB, "Earthroot" },
	[1620] = { HERB, "Mageroyal" },    [1621] = { HERB, "Briarthorn" },   [1622] = { HERB, "Bruiseweed" },
	[1623] = { HERB, "Wild Steelbloom" }, [1624] = { HERB, "Kingsblood" }, [1628] = { HERB, "Grave Moss" },
	[1625] = { HERB, "Liferoot" },     [2041] = { HERB, "Fadeleaf" },     [2046] = { HERB, "Goldthorn" },
	[2042] = { HERB, "Khadgar's Whisker" }, [2043] = { HERB, "Khadgar's Whisker" },
	[2044] = { HERB, "Wintersbite" },  [2045] = { HERB, "Stranglekelp" }, [2866] = { HERB, "Firebloom" },
	[142140] = { HERB, "Purple Lotus" }, [142141] = { HERB, "Arthas' Tears" }, [142142] = { HERB, "Sungrass" },
	[142143] = { HERB, "Blindweed" },  [142144] = { HERB, "Ghost Mushroom" }, [142145] = { HERB, "Gromsblood" },
	[176583] = { HERB, "Golden Sansam" }, [176584] = { HERB, "Dreamfoil" }, [176586] = { HERB, "Mountain Silversage" },
	[176587] = { HERB, "Plaguebloom" }, [176588] = { HERB, "Icecap" },   [176589] = { HERB, "Black Lotus" },
}

local KIND_BY_NAME = {}
for _, v in pairs(NODES) do KIND_BY_NAME[v[2]:lower()] = v[1] end

-- Riconoscimento dal nome della spell lanciata sul nodo (più lingue).
local SPELL_PATTERNS = {
	{ MINING, { "mining", "estrazione", "bergbau", "minería", "minage", "mineração" } },
	{ HERB, { "herb", "erbe", "kräuter", "herbor", "hierbas", "herbalismo" } },
}

local function kindFromSpell(spellID)
	if not spellID then return end
	local name = C_Spell and C_Spell.GetSpellName and Safe.Value(Safe.Call(C_Spell.GetSpellName, spellID))
	if not name then return end
	name = name:lower()
	for _, entry in ipairs(SPELL_PATTERNS) do
		for _, p in ipairs(entry[2]) do
			if name:find(p, 1, true) then return entry[1] end
		end
	end
end

--------------------------------------------------------------------------------
-- Professioni conosciute (per mostrare solo i punti utili)
--------------------------------------------------------------------------------

local known = { [MINING] = nil, [HERB] = nil }
local SKILL_MINING, SKILL_HERB = 186, 182

local function scanProfessions()
	local found, any = {}, false
	if C_SkillInfo and C_SkillInfo.GetNumSkillLines then
		local n = Safe.Call(C_SkillInfo.GetNumSkillLines) or 0
		for i = 1, n do
			local line = Safe.Call(C_SkillInfo.GetSkillLineInfo, i)
			if line then
				any = true
				local id, name = line.skillID, (line.name or ""):lower()
				if id == SKILL_MINING or name == "mining" or name == "estrazione" then found[MINING] = true end
				if id == SKILL_HERB or name == "herbalism" or name == "erboristeria" then found[HERB] = true end
			end
		end
	elseif GetNumSkillLines and GetSkillLineInfo then
		for i = 1, GetNumSkillLines() do
			local name = Safe.Call(GetSkillLineInfo, i)
			if name then
				any = true
				name = name:lower()
				if name == "mining" or name == "estrazione" then found[MINING] = true end
				if name == "herbalism" or name == "erboristeria" then found[HERB] = true end
			end
		end
	end
	if any then
		known[MINING], known[HERB] = found[MINING] or false, found[HERB] or false
	end
end

local function kindVisible(kind)
	local g = ns.db.gather
	if kind == MINING and not g.showMining then return false end
	if kind == HERB and not g.showHerbs then return false end
	if g.onlyKnownProfessions and known[MINING] ~= nil then
		-- Se non hai nessuna delle due professioni mostriamo comunque tutto.
		if known[MINING] or known[HERB] then return known[kind] == true end
	end
	return true
end

--------------------------------------------------------------------------------
-- Dati: nodi per mappa (database Questie + nodi registrati)
--------------------------------------------------------------------------------

local questieNodes   -- [mapID] = { node, ... }, costruito una volta

local function questieModule(name)
	if not QuestieLoader then return end
	local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
	return ok and m or nil
end

local function buildQuestieNodes()
	questieNodes = {}
	if not ns.db.gather.questieSeed then return 0 end
	if not (Questie and Questie.API and Questie.API.isReady) then return 0 end
	local QuestieDB, ZoneDB = questieModule("QuestieDB"), questieModule("ZoneDB")
	if not (QuestieDB and QuestieDB.GetObject and ZoneDB and ZoneDB.GetUiMapIdByAreaId) then return 0 end
	local count = 0
	for objectID, def in pairs(NODES) do
		local obj = Safe.Call(QuestieDB.GetObject, QuestieDB, objectID)
		if obj and type(obj.spawns) == "table" then
			for areaID, spawns in pairs(obj.spawns) do
				local mapID = Safe.Call(ZoneDB.GetUiMapIdByAreaId, ZoneDB, areaID)
				if mapID and type(spawns) == "table" then
					local list = questieNodes[mapID] or {}
					questieNodes[mapID] = list
					for _, s in ipairs(spawns) do
						if type(s) == "table" and s[1] and s[1] >= 0 and s[2] >= 0 then
							list[#list + 1] = { s[1] / 100, s[2] / 100, obj.name or def[2], def[1], 0, questie = true }
							count = count + 1
						end
					end
				end
			end
		end
	end
	return count
end

-- Tutti i nodi conosciuti di una mappa.
local function nodesForMap(mapID)
	local out = {}
	local recorded = ns.db.nodes[mapID]
	if recorded then for _, n in ipairs(recorded) do out[#out + 1] = n end end
	local fromQuestie = questieNodes and questieNodes[mapID]
	if fromQuestie then for _, n in ipairs(fromQuestie) do out[#out + 1] = n end end
	return out
end

local function worldDistance(mapID, x, y, pn, pw, pc)
	local n, w, c = Nav.WorldFromMap(mapID, x, y)
	if not n then return end
	if c and pc and c ~= pc then return end
	return math.sqrt((n - pn) ^ 2 + (w - pw) ^ 2)
end

--------------------------------------------------------------------------------
-- Registrazione dei nodi che raccogli
--------------------------------------------------------------------------------

local pendingCast   -- { guid, name, kind }

local function recordNode(name, kind)
	if not ns.db.gather.record then return end
	local mapID, x, y = Nav.PlayerMap()
	if not (mapID and x) then return end
	local list = ns.db.nodes[mapID] or {}
	ns.db.nodes[mapID] = list
	local pn, pw, pc = Nav.PlayerWorld()
	for _, n in ipairs(list) do
		if n[4] == kind and n[3] == name and pn then
			local d = worldDistance(mapID, n[1], n[2], pn, pw, pc)
			if d and d < MERGE_YARDS then
				n[5] = (n[5] or 0) + 1
				return n
			end
		end
	end
	local node = { x, y, name, kind, 1 }
	list[#list + 1] = node
	Gather.RefreshPins()
	return node
end

ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, castGUID, spellID)
	if unit ~= "player" then return end
	target, castGUID, spellID = Safe.Value(target), Safe.Value(castGUID), Safe.Value(spellID)
	if not target or target == "" then pendingCast = nil return end
	local kind = KIND_BY_NAME[target:lower()] or kindFromSpell(spellID)
	if kind then
		pendingCast = { guid = castGUID, name = target, kind = kind }
	else
		pendingCast = nil
	end
end)

local visited = {}  -- [chiave nodo] = tempo

local function nodeKey(mapID, x, y)
	return string.format("%d:%.3f:%.3f", mapID, x, y)
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, castGUID)
	if unit ~= "player" or not pendingCast then return end
	castGUID = Safe.Value(castGUID)
	if pendingCast.guid and castGUID and pendingCast.guid ~= castGUID then return end
	local cast = pendingCast
	pendingCast = nil
	recordNode(cast.name, cast.kind)
	-- Se stavi facendo un giro e questo era il nodo puntato, passa al prossimo.
	local t = Nav.target
	if t and t.source == "gather" then
		visited[nodeKey(t.mapID, t.x, t.y)] = GetTime()
		local status, distance = Nav.Solve()
		if Gather.loopKind and (status ~= "ok" or (distance and distance < 40)) then
			C_Timer.After(1.5, function() Gather.NavigateNearest(Gather.loopKind, nil, true) end)
		end
	end
end)

--------------------------------------------------------------------------------
-- Ricerca e navigazione
--------------------------------------------------------------------------------

-- Nodo più vicino nella zona attuale (e nelle zone vicine dello stesso
-- continente se nella zona non ce ne sono).
function Gather.Nearest(kind, nameFilter)
	local pn, pw, pc = Nav.PlayerWorld()
	if not pn then return end
	local here = Nav.PlayerMap()
	local maps = {}
	if here then maps[#maps + 1] = here end
	-- Le altre mappe con dati, per quando nella zona non c'è niente.
	local seen = { [here or 0] = true }
	for mapID in pairs(ns.db.nodes) do if not seen[mapID] then seen[mapID] = true maps[#maps + 1] = mapID end end
	if questieNodes then
		for mapID in pairs(questieNodes) do if not seen[mapID] then seen[mapID] = true maps[#maps + 1] = mapID end end
	end
	local filter = nameFilter and nameFilter:lower()
	local now = GetTime()
	local best, bestD, bestMap
	for i, mapID in ipairs(maps) do
		for _, n in ipairs(nodesForMap(mapID)) do
			local ok = (not kind or n[4] == kind) and (not filter or (n[3] or ""):lower():find(filter, 1, true))
			if ok then
				local v = visited[nodeKey(mapID, n[1], n[2])]
				if not (v and now - v < VISITED_SECONDS) then
					local d = worldDistance(mapID, n[1], n[2], pn, pw, pc)
					if d and d > 5 and (not bestD or d < bestD) then best, bestD, bestMap = n, d, mapID end
				end
			end
		end
		-- Trovato qualcosa nella zona attuale: basta così.
		if i == 1 and best then break end
	end
	return best, bestMap, bestD
end

function Gather.NavigateNearest(kind, nameFilter, silent)
	local node, mapID = Gather.Nearest(kind, nameFilter)
	if not node then
		if not silent then
			ns.Print("nessun punto conosciuto qui intorno. Raccogli qualche nodo e All For One li ricorderà.")
		end
		return false
	end
	local info = Safe.Call(C_Map.GetMapInfo, mapID)
	return Nav.Set({
		mapID = mapID, x = node[1], y = node[2], source = "gather", kind = node[4],
		title = node[3] or "Nodo",
		subtitle = (Gather.loopKind and "Giro di raccolta" or (info and info.name)),
	})
end

ns.Listen("NAV_CHANGED", function(t)
	if not t or t.source ~= "gather" then Gather.loopKind = nil end
end)

--------------------------------------------------------------------------------
-- Segnalini su minimappa e mappa del mondo (libreria di Questie)
--------------------------------------------------------------------------------

local Pins = LibStub and LibStub("HereBeDragonsQuestie-Pins-2.0", true)
local pinPool, usedPins = {}, {}
local PIN_REF = "AllForOne"

local function pinOnEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(self.node[3] or "Nodo", 1, 1, 1)
	if self.node.questie then
		GameTooltip:AddLine("Punto dal database di Questie", 0.7, 0.7, 0.7)
	else
		GameTooltip:AddLine("Raccolto qui " .. (self.node[5] or 1) .. " volte", 0.7, 0.7, 0.7)
	end
	GameTooltip:AddLine("Click: freccia fin qui", 0.35, 0.82, 1)
	GameTooltip:Show()
end

local function pinOnClick(self)
	Nav.Set({
		mapID = self.mapID, x = self.node[1], y = self.node[2], source = "gather", kind = self.node[4],
		title = self.node[3] or "Nodo",
	})
end

local function getPin(size)
	local pin = table.remove(pinPool)
	if not pin then
		pin = CreateFrame("Button", nil, UIParent)
		pin.icon = pin:CreateTexture(nil, "ARTWORK")
		pin.icon:SetAllPoints()
		pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		-- I segnalini stanno nella stessa libreria di Questie, che quando passi
		-- il mouse su un suo segnalino legge .data e .texture di tutti quelli
		-- vicini: senza questi campi scriveva "iconData is nil" in chat.
		-- Con Id -1 e Type proprio, Questie li salta senza fare nulla.
		pin.data = { Id = -1, Type = "allforone" }
		pin.texture = pin.icon
		pin.hidden = false
		pin:SetScript("OnEnter", pinOnEnter)
		pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
		pin:SetScript("OnClick", pinOnClick)
	end
	pin:SetSize(size, size)
	usedPins[#usedPins + 1] = pin
	return pin
end

local function clearPins()
	if not Pins then return end
	Safe.Call(Pins.RemoveAllMinimapIcons, Pins, PIN_REF)
	Safe.Call(Pins.RemoveAllWorldMapIcons, Pins, PIN_REF)
	for _, pin in ipairs(usedPins) do
		pin:Hide()
		pinPool[#pinPool + 1] = pin
	end
	wipe(usedPins)
end

local function addPinsForMap(mapID, minimap, worldmap)
	for _, node in ipairs(nodesForMap(mapID)) do
		if kindVisible(node[4]) then
			if minimap then
				local pin = getPin(12)
				pin.node, pin.mapID = node, mapID
				pin.icon:SetTexture(ICONS[node[4]])
				pin:SetAlpha(node.questie and 0.75 or 1)
				Safe.Call(Pins.AddMinimapIconMap, Pins, PIN_REF, pin, mapID, node[1], node[2], false, false)
			end
			if worldmap then
				local pin = getPin(14)
				pin.node, pin.mapID = node, mapID
				pin.icon:SetTexture(ICONS[node[4]])
				pin:SetAlpha(node.questie and 0.75 or 1)
				Safe.Call(Pins.AddWorldMapIconMap, Pins, PIN_REF, pin, mapID, node[1], node[2])
			end
		end
	end
end

local refreshQueued = false
function Gather.RefreshPins()
	if refreshQueued then return end
	refreshQueued = true
	C_Timer.After(0.3, function()
		refreshQueued = false
		if not Pins then return end
		clearPins()
		-- GatherLite disegna già i nodi: niente doppioni (restano freccia e comandi).
		if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GatherLite") then return end
		local g = ns.db.gather
		local here = Nav.PlayerMap()
		local shownOnMap = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
		if here then addPinsForMap(here, g.minimap, g.worldmap and (not shownOnMap or shownOnMap == here)) end
		if g.worldmap and shownOnMap and shownOnMap ~= here then addPinsForMap(shownOnMap, false, true) end
	end)
end

--------------------------------------------------------------------------------
-- Avvio, eventi, comandi, opzioni
--------------------------------------------------------------------------------

ns.OnLogin(function()
	scanProfessions()
	Gather.RefreshPins()
	if Questie and Questie.API and Questie.API.RegisterOnReady then
		pcall(Questie.API.RegisterOnReady, function()
			buildQuestieNodes()
			Gather.RefreshPins()
		end)
	end
	if WorldMapFrame then
		WorldMapFrame:HookScript("OnShow", function() Gather.RefreshPins() end)
		if WorldMapFrame.OnMapChanged then
			hooksecurefunc(WorldMapFrame, "OnMapChanged", function() Gather.RefreshPins() end)
		end
	end
end)

ns.On("ZONE_CHANGED_NEW_AREA", function() Gather.RefreshPins() end)
ns.On("PLAYER_ENTERING_WORLD", function() Gather.RefreshPins() end)
ns.On("SKILL_LINES_CHANGED", function() scanProfessions() Gather.RefreshPins() end)

ns.Command("miniera", "freccia alla vena più vicina", function() Gather.NavigateNearest(MINING) end)
ns.Command("erba", "freccia all'erba più vicina", function() Gather.NavigateNearest(HERB) end)
ns.Command("cerca", "<nome>  es. /afo cerca mithril", function(rest)
	if not rest or rest == "" then ns.Print("uso: /afo cerca mithril") return end
	Gather.NavigateNearest(nil, rest)
end)
ns.Command("giro", "miniera|erba  giro continuo di raccolta", function(rest)
	local kind = (rest or ""):lower():find("erb") and HERB or MINING
	Gather.loopKind = nil
	if Gather.NavigateNearest(kind) then
		Gather.loopKind = kind
		ns.Print("giro avviato: dopo ogni nodo la freccia passa al prossimo. /afo stop per finire.")
	end
end)
ns.Command("nodi", "quanti punti di raccolta conosce All For One", function()
	local mine, questie = 0, 0
	for _, list in pairs(ns.db.nodes) do mine = mine + #list end
	if questieNodes then for _, list in pairs(questieNodes) do questie = questie + #list end end
	ns.Print(string.format("nodi registrati da te: %d, dal database di Questie: %d.", mine, questie))
end)

local function refresh() Gather.RefreshPins() end
ns.Toggle("Raccolta", "Registra i nodi che raccogli", "gather", "record")
ns.Toggle("Raccolta", "Mostra le miniere", "gather", "showMining", refresh)
ns.Toggle("Raccolta", "Mostra le erbe", "gather", "showHerbs", refresh)
ns.Toggle("Raccolta", "Solo le professioni che conosci", "gather", "onlyKnownProfessions", refresh)
ns.Toggle("Raccolta", "Punti sulla minimappa", "gather", "minimap", refresh)
ns.Toggle("Raccolta", "Punti sulla mappa del mondo", "gather", "worldmap", refresh)
ns.Toggle("Raccolta", "Usa anche il database di Questie", "gather", "questieSeed", function()
	buildQuestieNodes()
	refresh()
end)
