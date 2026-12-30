--------------------------------------------------------------------------------
-- All For One: Retail: mappa
--   Sopra la mappa di Blizzard:
--   * le zone non ancora esplorate si vedono, un po' più scure;
--   * sui continenti ogni zona ha nome e livelli, e ci sono le entrate di
--     dungeon, incursioni e scorribande (click: apre la zona, tasto destro:
--     segnalino e freccia);
--   * in basso una riga con la ricerca e le coordinate.
--   Tutto sta in frame nostri appoggiati sulla mappa: i segnaposto di Blizzard
--   non si toccano. Se c'è Leatrix Maps, grandezza e nebbia le gestisce lui.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme
local TILE = 256

local fog, over, bar, pulse, results
local pieces, tags, icons = {}, {}, {}
local drawn, drawnScale, scaled

local function cfg() return ns.db.map end
local function leatrix() return C_AddOns.IsAddOnLoaded("Leatrix_Maps") end
local function canvas() return WorldMapFrame.ScrollContainer.Child end
local function pair(x, y) return string.format("%d, %d", x * 100 + 0.5, y * 100 + 0.5) end

--------------------------------------------------------------------------------
-- Zone non esplorate: i pezzi stanno in MapData.lua, divisi per disegno della
-- mappa. Vanno sotto a quelli già esplorati, che disegna il gioco.
--------------------------------------------------------------------------------

local function pieceAt(i)
	local t = pieces[i]
	if not t then
		t = fog:CreateTexture(nil, "ARTWORK")
		pieces[i] = t
	end
	return t
end

-- Il file è sempre una potenza di due, il disegno può essere più piccolo.
local function fileSize(pixels)
	local size = 16
	while size < pixels do size = size * 2 end
	return size
end

local function drawPiece(n, text, shade)
	local v = {}
	for number in text:gmatch("%-?%d+") do v[#v + 1] = tonumber(number) end
	local width, height, x, y = v[1], v[2], v[3], v[4]
	local cols, rows = math.ceil(width / TILE), math.ceil(height / TILE)
	local file = 0
	for r = 1, rows do
		local h = r < rows and TILE or height - TILE * (rows - 1)
		for c = 1, cols do
			local w = c < cols and TILE or width - TILE * (cols - 1)
			file = file + v[4 + (r - 1) * cols + c]
			n = n + 1
			local t = pieceAt(n)
			t:SetSize(w, h)
			t:SetTexCoord(0, w / fileSize(w), 0, h / fileSize(h))
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", x + TILE * (c - 1), -(y + TILE * (r - 1)))
			t:SetTexture(file, nil, nil, "TRILINEAR")
			t:SetVertexColor(shade, shade, math.min(1, shade * 1.15))
			t:Show()
		end
	end
	return n
end

local function drawFog(mapID, layer)
	local n = 0
	local mode = cfg().fog
	local data = mode ~= "off" and not leatrix() and ns.MapPieces[Safe.Call(C_Map.GetMapArtID, mapID) or 0]
	local info = data and (Safe.Call(C_Map.GetMapArtLayers, mapID) or {})[layer]
	if info and info.tileWidth == TILE then
		for text in data:gmatch("[^;]+") do n = drawPiece(n, text, mode == "full" and 1 or 0.74) end
	end
	for i = n + 1, #pieces do pieces[i]:Hide() end
end

--------------------------------------------------------------------------------
-- Aprire una mappa. In combattimento il gioco non lo permette agli add-on.
--------------------------------------------------------------------------------

local function open(mapID, x, y, guide)
	if InCombatLockdown() then ns.Print("la mappa si cambia fuori dal combattimento.") return end
	if guide then ns.Nav.ToPoint(mapID, x or 0.5, y or 0.5, guide) end
	-- La strada del gioco, che non lascia tracce nostre sulla mappa.
	if WorldMapFrame:GetMapID() ~= mapID then Safe.Call(C_Map.OpenWorldMap, mapID) end
	if WorldMapFrame:GetMapID() ~= mapID then WorldMapFrame:SetMapID(mapID) end
	if not x then return end
	pulse.x, pulse.y, pulse.left = x, y, 3
	drawnScale = nil
end

--------------------------------------------------------------------------------
-- Continenti: nomi, livelli ed entrate
--------------------------------------------------------------------------------

local function levelText(mapID)
	local me = UnitLevel("player")
	if me >= GetMaxLevelForPlayerExpansion() then return "" end
	local low, high = Safe.Call(C_Map.GetMapLevels, mapID)
	if not Safe.Numbers(low, high) or low <= 0 or high <= 0 then return "" end
	local color = me < low - 2 and "|cffff5555" or me < low and "|cffffa040" or me <= high and "|cffffd100" or "|cff9d9d9d"
	return "\n" .. color .. (low == high and low or low .. "-" .. high) .. "|r"
end

local function tagAt(i)
	local t = tags[i]
	if not t then
		t = Theme.Text(over, "GameFontHighlightSmallOutline")
		t:SetWordWrap(true)
		t:SetWidth(96)
		t:SetJustifyH("CENTER")
		tags[i] = t
	end
	return t
end

local function iconAt(i)
	local b = icons[i]
	if b then return b end
	b = CreateFrame("Button", nil, over)
	b:SetSize(22, 22)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.art = b:CreateTexture(nil, "ARTWORK")
	b.art:SetAllPoints()
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetTexture(ns.mediaPath .. "Ring.tga")
	glow:SetBlendMode("ADD")
	b:SetScript("OnEnter", function(self)
		Theme.Tooltip(self, "ANCHOR_RIGHT", self.place.name, self.place.kind .. " in " .. self.place.zone,
			"Click: apri la zona", "Tasto destro: portami lì")
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:SetScript("OnClick", function(self, button)
		local p = self.place
		GameTooltip:Hide()
		open(p.mapID, p.x, p.y, button == "RightButton" and p.name or nil)
	end)
	icons[i] = b
	return b
end

-- Entrate di una zona, con la posizione su quella zona.
local function entrances(mapID, zone, add)
	for _, e in ipairs(Safe.Call(C_EncounterJournal.GetDungeonEntrancesForMap, mapID) or {}) do
		local x, y = e.position:GetXY()
		add({ key = "d" .. e.journalInstanceID, name = e.name, zone = zone, mapID = mapID, x = x, y = y, atlas = e.atlasName,
			kind = select(12, Safe.Call(EJ_GetInstanceInfo, e.journalInstanceID)) and "Incursione" or "Dungeon" })
	end
	for _, id in ipairs(Safe.Call(C_AreaPoiInfo.GetDelvesForMap, mapID) or {}) do
		local p = Safe.Call(C_AreaPoiInfo.GetAreaPOIInfo, mapID, id)
		if p and p.position and p.atlasName then
			local x, y = p.position:GetXY()
			add({ key = "s" .. id, name = p.name, zone = zone, mapID = mapID, x = x, y = y, atlas = p.atlasName, kind = "Scorribanda" })
		end
	end
end

-- Alcune zone esistono in più versioni con lo stesso nome (prima e dopo un
-- evento): vale quella che si apre cliccando in quel punto.
local function zonesOf(continent)
	local byName, list = {}, {}
	for _, z in ipairs(Safe.Call(C_Map.GetMapChildrenInfo, continent, Enum.UIMapType.Zone) or {}) do
		local left, right, top, bottom = Safe.Call(C_Map.GetMapRectOnMap, z.mapID, continent)
		if Safe.Numbers(left, right, top, bottom) and right > left and bottom > top then
			local here = Safe.Call(C_Map.GetMapInfoAtPosition, continent, (left + right) / 2, (top + bottom) / 2)
			local item = { mapID = z.mapID, name = z.name, left = left, top = top, width = right - left, height = bottom - top,
				sure = here ~= nil and here.mapID == z.mapID }
			local old = byName[z.name]
			if not old then
				byName[z.name] = item
				list[#list + 1] = item
			elseif item.sure and not old.sure then
				for k, v in pairs(item) do old[k] = v end
			end
		end
	end
	return list
end

local continents = {}
local function continentData(mapID)
	if not continents[mapID] then
		local data = { zones = zonesOf(mapID), places = {} }
		-- Quelle che il gioco mostra già sul continente non si ripetono.
		local seen = {}
		entrances(mapID, "", function(p) seen[p.key] = true end)
		for _, z in ipairs(data.zones) do
			entrances(z.mapID, z.name, function(p)
				if seen[p.key] then return end
				seen[p.key] = true
				p.cx, p.cy = z.left + p.x * z.width, z.top + p.y * z.height
				data.places[#data.places + 1] = p
			end)
		end
		continents[mapID] = data
	end
	return continents[mapID]
end

local function drawContinent(mapID)
	local info = Safe.Call(C_Map.GetMapInfo, mapID)
	local data = cfg().zones and info and info.mapType == Enum.UIMapType.Continent and continentData(mapID) or { zones = {}, places = {} }
	for i, z in ipairs(data.zones) do
		local t = tagAt(i)
		t.x, t.y = z.left + z.width / 2, z.top + z.height / 2
		t:SetText(z.name .. levelText(z.mapID))
		t:Show()
	end
	for i = #data.zones + 1, #tags do tags[i]:Hide() end
	for i, p in ipairs(data.places) do
		local b = iconAt(i)
		b.place, b.x, b.y = p, p.cx, p.cy
		b.art:SetAtlas(p.atlas)
		b:Show()
	end
	for i = #data.places + 1, #icons do icons[i]:Hide() end
end

-- Le scritte restano della stessa grandezza a ogni ingrandimento.
local function place(region, x, y, scale)
	local c = canvas()
	region:SetScale(scale)
	region:ClearAllPoints()
	region:SetPoint("CENTER", c, "TOPLEFT", x * c:GetWidth() / scale, -y * c:GetHeight() / scale)
end

local function placeAll(scale)
	for _, t in ipairs(tags) do if t:IsShown() then place(t, t.x, t.y, scale) end end
	for _, b in ipairs(icons) do if b:IsShown() then place(b, b.x, b.y, scale) end end
	if pulse.x then place(pulse, pulse.x, pulse.y, scale) end
end

--------------------------------------------------------------------------------
-- Ricerca: zone, città, dungeon, incursioni e scorribande
--------------------------------------------------------------------------------

local index
local function buildIndex()
	index = {}
	local names, seen = {}, {}
	local maps = Safe.Call(C_Map.GetMapChildrenInfo, 946, nil, true) or {}
	for _, m in ipairs(maps) do names[m.mapID] = m.name end
	local function add(e)
		local key = e.key or e.name .. "|" .. e.zone
		if seen[key] or e.name == "" then return end
		seen[key] = true
		e.find = strlower(e.name)
		index[#index + 1] = e
	end
	local T = Enum.UIMapType
	-- Prima le zone come si vedono dal continente: è la versione giusta di quelle doppie.
	for _, m in ipairs(maps) do
		if m.mapType == T.Continent then
			for _, z in ipairs(zonesOf(m.mapID)) do
				add({ name = z.name, zone = m.name, mapID = z.mapID, kind = "Zona" })
				entrances(z.mapID, z.name, add)
			end
		end
	end
	for _, m in ipairs(maps) do
		if m.mapType == T.Continent or m.mapType == T.Zone then
			local parent = names[m.parentMapID] or ""
			add({ name = m.name, zone = parent, mapID = m.mapID, kind = m.mapType == T.Zone and "Zona" or "Continente" })
			if m.mapType == T.Zone then entrances(m.mapID, m.name, add) end
		end
	end
end

local function search(text)
	text = strlower(strtrim(text))
	if #text < 2 then return {} end
	if not index then buildIndex() end
	local first, after = {}, {}
	for _, e in ipairs(index) do
		local at = e.find:find(text, 1, true)
		if at == 1 then first[#first + 1] = e elseif at then after[#after + 1] = e end
	end
	table.sort(first, function(a, b) return #a.find < #b.find end)
	for _, e in ipairs(after) do first[#first + 1] = e end
	return first
end

local ROWS, ROW = 8, 20

local function choose(e, button)
	bar.search:SetText("")
	bar.search:ClearFocus()
	open(e.mapID, e.x, e.y, button == "RightButton" and e.name or nil)
end

local function drawResults()
	local found = search(bar.search:GetText() or "")
	results.found = found
	local n = math.min(#found, ROWS)
	for i = 1, ROWS do
		local r = results[i]
		r.entry = found[i]
		r:SetShown(i <= n)
		if i <= n then
			local e = found[i]
			r.text:SetText(e.name .. "  " .. Theme.Muted(e.kind .. (e.zone ~= "" and ", " .. e.zone or "")))
		end
	end
	results:SetHeight(n * ROW + 30)
	results:SetShown(n > 0)
end

local function buildBar()
	local box = WorldMapFrame.ScrollContainer
	bar = Theme.Panel("RetailBetaMapBar", box, 0.88)
	bar:SetSize(420, 32)
	bar:SetPoint("BOTTOM", 0, 6)
	bar:SetFrameLevel(9000) -- sopra ai segnaposto
	bar:EnableMouse(true)
	bar.search = CreateFrame("EditBox", "RetailBetaMapSearch", bar, "SearchBoxTemplate")
	bar.search:SetSize(170, 20)
	bar.search:SetPoint("LEFT", 14, 0)
	bar.search:SetAutoFocus(false)
	bar.search.Instructions:SetText("Cerca zona o dungeon")
	bar.search:HookScript("OnTextChanged", drawResults)
	bar.search:SetScript("OnEnterPressed", function() if results.found and results.found[1] then choose(results.found[1]) end end)
	bar.search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
	bar.text = Theme.Text(bar, "GameFontHighlight")
	bar.text:SetPoint("LEFT", bar.search, "RIGHT", 14, 0)
	bar.text:SetPoint("RIGHT", -10, 0)

	results = Theme.Panel(nil, bar, 0.95)
	results:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2)
	results:SetWidth(420)
	results:EnableMouse(true)
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, results)
		r:SetSize(408, ROW)
		r:SetPoint("TOPLEFT", 6, -5 - (i - 1) * ROW)
		r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.82, 0, 0.15)
		r.text = Theme.Text(r, "GameFontHighlight")
		r.text:SetPoint("LEFT", 6, 0)
		r.text:SetPoint("RIGHT", -6, 0)
		r:SetScript("OnClick", function(self, button) if self.entry then choose(self.entry, button) end end)
		results[i] = r
	end
	local help = Theme.Text(results, "GameFontHighlightSmall", Theme.colors.muted)
	help:SetPoint("BOTTOMLEFT", 12, 7)
	help:SetText("Click: apri la mappa.  Tasto destro: portami lì.")
	results:Hide()
end

local function drawCoords(mapID)
	local gold, text = Theme.Hex(Theme.colors.accent), ""
	local pos = mapID and C_Map.GetBestMapForUnit("player") and Safe.Call(C_Map.GetPlayerMapPosition, mapID, "player")
	if pos then
		local x, y = pos:GetXY()
		if Safe.Numbers(x, y) and (x > 0 or y > 0) then text = "Tu " .. gold .. pair(x, y) .. "|r" end
	end
	if WorldMapFrame.ScrollContainer:IsMouseOver() then
		local x, y = Safe.Call(WorldMapFrame.GetNormalizedCursorPosition, WorldMapFrame)
		if Safe.Numbers(x, y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
			text = text .. (text ~= "" and "    " or "") .. "Cursore " .. gold .. pair(x, y) .. "|r"
		end
	end
	bar.text:SetText(text)
end

--------------------------------------------------------------------------------
-- Aggiornamento: gira solo a mappa aperta e ridisegna quando cambia qualcosa
--------------------------------------------------------------------------------

local wait = 0
local function tick(_, dt)
	local on = ns.Enabled("map")
	fog:SetShown(on)
	over:SetShown(on)
	bar:SetShown(on and cfg().coords)
	if not on then return end
	local mapID = WorldMapFrame:GetMapID()
	if not mapID then return end
	local layer = WorldMapFrame.ScrollContainer:GetCurrentLayerIndex()
	local now = mapID .. ":" .. layer .. ":" .. cfg().fog .. ":" .. tostring(cfg().zones)
	if now ~= drawn then
		if drawn and not drawn:find("^" .. mapID .. ":") and pulse.left ~= 3 then pulse.x = nil end
		drawn, drawnScale = now, nil
		Safe.Run(drawFog, mapID, layer)
		Safe.Run(drawContinent, mapID)
	end
	local scale = 1 / WorldMapFrame.ScrollContainer:GetCanvasScale()
	if scale ~= drawnScale then
		drawnScale = scale
		placeAll(scale)
	end
	-- L'anello che indica il posto cercato: pulsa per tre secondi.
	if pulse.x then
		pulse.left = pulse.left - dt
		if pulse.left <= 0 then pulse.x = nil else pulse:SetAlpha(math.abs(math.sin(pulse.left * 4))) end
	end
	pulse:SetShown(pulse.x ~= nil)
	wait = wait + dt
	if wait >= 0.1 and bar:IsShown() then
		wait = 0
		drawCoords(mapID)
	end
end

local function resize()
	if leatrix() then return end
	local on = ns.Enabled("map") and cfg().scale ~= 1 and not WorldMapFrame:IsMaximized()
	if not on and not scaled then return end
	ns.AfterCombat(function()
		scaled = on
		WorldMapFrame:SetScale(on and cfg().scale or 1)
	end)
end

local function build()
	local levels = WorldMapFrame:GetPinFrameLevelsManager()
	fog = CreateFrame("Frame", nil, canvas())
	fog:SetAllPoints()
	fog:SetFrameLevel(levels:GetValidFrameLevel("PIN_FRAME_LEVEL_MAP_EXPLORATION") - 1)
	over = CreateFrame("Frame", nil, canvas())
	over:SetAllPoints()
	over:SetFrameLevel(levels:GetValidFrameLevel("PIN_FRAME_LEVEL_DUNGEON_ENTRANCE"))
	pulse = CreateFrame("Frame", nil, over)
	pulse:SetSize(70, 70)
	local ring = pulse:CreateTexture(nil, "OVERLAY")
	ring:SetAllPoints()
	ring:SetTexture(ns.mediaPath .. "Ring.tga")
	ring:SetVertexColor(1, 0.82, 0)
	ring:SetBlendMode("ADD")
	pulse:Hide()
	buildBar()
	CreateFrame("Frame", nil, WorldMapFrame):SetScript("OnUpdate", tick)
	WorldMapFrame:HookScript("OnHide", function() bar.search:SetText("") bar.search:ClearFocus() end)
	for _, event in ipairs({ "WorldMapMaximized", "WorldMapMinimized" }) do
		EventRegistry:RegisterCallback(event, resize, ns)
	end
end

local function apply()
	if not WorldMapFrame then return end
	if not bar then build() end
	resize()
end
ns.OnLogin(apply)

ns.Module({
	key = "map", group = "Mondo", name = "Mappa migliorata", icon = "Interface\\Icons\\INV_Misc_Map_01",
	desc = "Zone inesplorate visibili, livelli e dungeon sui continenti, ricerca e coordinate. Portali e viaggi arrivano da HandyNotes con TravelGuide.",
	status = function() return leatrix() and "con Leatrix Maps" or nil end,
	onChange = apply,
	options = {
		{ type = "choice", key = "fog", label = "Zone non esplorate", values = { { "dark", "Più scure" }, { "full", "Come le altre" }, { "off", "Nascoste" } } },
		{ type = "check", key = "zones", label = "Nomi, livelli e dungeon sui continenti" },
		{ type = "check", key = "coords", label = "Ricerca e coordinate in basso" },
		{ type = "choice", key = "scale", label = "Grandezza", values = { { 1, "Normale" }, { 1.15, "Grande" }, { 1.3, "Molto grande" } },
			note = "Solo quando la mappa non è a tutto schermo." },
	},
})
