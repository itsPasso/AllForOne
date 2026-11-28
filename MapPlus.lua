--------------------------------------------------------------------------------
-- All For One: mappa più completa
--   * Mappa di un continente: sopra ogni zona il suo nome e i livelli
--     consigliati, colorati rispetto al tuo livello (rosso troppo alta,
--     giallo/verde giusta, grigio già superata).
--   * Mappa di una zona: in alto i livelli della zona.
--   I livelli vengono dal gioco quando li conosce, altrimenti da una tabella
--   con i livelli classici delle zone (1-60).
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

-- Livelli classici delle zone (nomi inglesi del client).
local LEVELS = {
	["Elwynn Forest"] = { 1, 10 }, ["Dun Morogh"] = { 1, 10 }, ["Tirisfal Glades"] = { 1, 10 },
	["Durotar"] = { 1, 10 }, ["Mulgore"] = { 1, 10 }, ["Teldrassil"] = { 1, 10 },
	["Westfall"] = { 10, 20 }, ["Loch Modan"] = { 10, 20 }, ["Silverpine Forest"] = { 10, 20 },
	["The Barrens"] = { 10, 25 }, ["Darkshore"] = { 10, 20 }, ["Redridge Mountains"] = { 15, 25 },
	["Stonetalon Mountains"] = { 15, 27 }, ["Ashenvale"] = { 18, 30 }, ["Duskwood"] = { 18, 30 },
	["Wetlands"] = { 20, 30 }, ["Hillsbrad Foothills"] = { 20, 30 }, ["Thousand Needles"] = { 25, 35 },
	["Alterac Mountains"] = { 30, 40 }, ["Arathi Highlands"] = { 30, 40 }, ["Desolace"] = { 30, 40 },
	["Stranglethorn Vale"] = { 30, 45 }, ["Dustwallow Marsh"] = { 35, 45 }, ["Badlands"] = { 35, 45 },
	["Swamp of Sorrows"] = { 35, 45 }, ["Feralas"] = { 40, 50 }, ["The Hinterlands"] = { 40, 50 },
	["Tanaris"] = { 40, 50 }, ["Searing Gorge"] = { 43, 50 }, ["Azshara"] = { 45, 55 },
	["Blasted Lands"] = { 45, 55 }, ["Un'Goro Crater"] = { 48, 55 }, ["Felwood"] = { 48, 55 },
	["Burning Steppes"] = { 50, 58 }, ["Western Plaguelands"] = { 51, 58 },
	["Eastern Plaguelands"] = { 53, 60 }, ["Winterspring"] = { 53, 60 }, ["Deadwind Pass"] = { 55, 60 },
	["Silithus"] = { 55, 60 }, ["Moonglade"] = { 55, 60 },
}

ns.ZoneLevels = LEVELS

local function levelsOf(mapID, name)
	if C_Map and C_Map.GetMapLevels then
		local minL, maxL = Safe.Call(C_Map.GetMapLevels, mapID)
		minL, maxL = Safe.Value(minL), Safe.Value(maxL)
		if type(minL) == "number" and type(maxL) == "number" and minL > 0 and maxL >= minL then
			return minL, maxL
		end
	end
	local l = name and LEVELS[name]
	if l then return l[1], l[2] end
end

local function levelColor(minL, maxL)
	local me = UnitLevel("player") or 1
	if me < minL - 2 then return 1, 0.35, 0.3 end
	if me < minL then return 1, 0.65, 0.25 end
	if me <= maxL then return 1, 0.85, 0.3 end
	if me <= maxL + 4 then return 0.45, 0.85, 0.45 end
	return 0.6, 0.6, 0.6
end

local function rangeText(minL, maxL)
	if minL == maxL then return tostring(minL) end
	return minL .. "-" .. maxL
end

--------------------------------------------------------------------------------
-- Etichette sulla mappa del continente
--------------------------------------------------------------------------------

local labels = {}
local zoneBanner

local function getLabel(canvas, i)
	local l = labels[i]
	if l then return l end
	l = CreateFrame("Frame", nil, canvas)
	l:SetSize(10, 10)
	l.name = l:CreateFontString(nil, "OVERLAY")
	l.name:SetFont(Theme.fontBold, 17, "OUTLINE")
	l.name:SetPoint("BOTTOM", l, "CENTER", 0, 1)
	l.levels = l:CreateFontString(nil, "OVERLAY")
	l.levels:SetFont(Theme.fontBold, 15, "OUTLINE")
	l.levels:SetPoint("TOP", l, "CENTER", 0, -1)
	labels[i] = l
	return l
end

local function clearLabels()
	for _, l in ipairs(labels) do l:Hide() end
	if zoneBanner then zoneBanner:Hide() end
end

local function update()
	clearLabels()
	if not ns.db.map.zoneLevels then return end
	local wm = WorldMapFrame
	if not (wm and wm:IsShown()) then return end
	local mapID = wm.GetMapID and wm:GetMapID()
	if not mapID then return end
	local info = Safe.Call(C_Map.GetMapInfo, mapID)
	if not info then return end
	local mapType = info.mapType
	local T = Enum and Enum.UIMapType or {}

	if mapType == (T.Continent or 2) then
		local canvas = wm.ScrollContainer and wm.ScrollContainer.Child
		if not canvas then return end
		local w, h = canvas:GetWidth(), canvas:GetHeight()
		if not Safe.Numbers(w, h) then return end
		local children = Safe.Call(C_Map.GetMapChildrenInfo, mapID, T.Zone or 3) or {}
		local n = 0
		for _, child in ipairs(children) do
			local minL, maxL = levelsOf(child.mapID, child.name)
			local left, right, top, bottom = Safe.Call(C_Map.GetMapRectOnMap, child.mapID, mapID)
			if minL and Safe.Numbers(left, right, top, bottom) then
				n = n + 1
				local l = getLabel(canvas, n)
				l:SetParent(canvas)
				l:SetFrameLevel(canvas:GetFrameLevel() + 50)
				l:ClearAllPoints()
				l:SetPoint("CENTER", canvas, "TOPLEFT", (left + right) / 2 * w, -(top + bottom) / 2 * h)
				l.name:SetText(child.name)
				l.name:SetTextColor(1, 1, 1, 0.9)
				l.levels:SetText(rangeText(minL, maxL))
				l.levels:SetTextColor(levelColor(minL, maxL))
				l:Show()
			end
		end
	elseif mapType == (T.Zone or 3) then
		local minL, maxL = levelsOf(mapID, info.name)
		if not minL then return end
		if not zoneBanner then
			zoneBanner = CreateFrame("Frame", nil, wm.ScrollContainer)
			zoneBanner:SetSize(220, 24)
			zoneBanner:SetPoint("TOP", wm.ScrollContainer, "TOP", 0, -8)
			local bg = zoneBanner:CreateTexture(nil, "BACKGROUND")
			bg:SetTexture(Theme.white)
			bg:SetVertexColor(0, 0, 0, 0.55)
			bg:SetAllPoints()
			zoneBanner.text = zoneBanner:CreateFontString(nil, "OVERLAY")
			zoneBanner.text:SetFont(Theme.fontBold, 13, "")
			zoneBanner.text:SetPoint("CENTER")
		end
		zoneBanner:SetFrameLevel(wm.ScrollContainer:GetFrameLevel() + 30)
		local r, g, b = levelColor(minL, maxL)
		zoneBanner.text:SetText(string.format("%s   |cff%02x%02x%02xLivelli %s|r", info.name,
			r * 255, g * 255, b * 255, rangeText(minL, maxL)))
		zoneBanner:SetWidth(zoneBanner.text:GetStringWidth() + 24)
		zoneBanner:Show()
	end
end

ns.OnLogin(function()
	local wm = WorldMapFrame
	if not wm then return end
	if wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", function() pcall(update) end) end
	wm:HookScript("OnShow", function() C_Timer.After(0, function() pcall(update) end) end)
end)
ns.On("PLAYER_LEVEL_UP", function() pcall(update) end)

ns.Toggle("Mappa", "Livelli delle zone sulla mappa (continente e zona)", "map", "zoneLevels", function()
	pcall(update)
end)
