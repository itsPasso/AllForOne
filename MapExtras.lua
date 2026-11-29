--------------------------------------------------------------------------------
-- All For One: mappa
--   * coordinate del giocatore sotto la minimappa
--   * coordinate del cursore e tue sulla mappa del mondo
--   * Ctrl + click sulla mappa (segnalino di Blizzard): la freccia ti ci porta
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme, Nav = ns.Safe, ns.Theme, ns.Nav

local minimapText, mapText, mapFrame

local function fmt(x, y)
	return string.format("%.1f, %.1f", x * 100, y * 100)
end

--------------------------------------------------------------------------------
-- Coordinate sotto la minimappa
--------------------------------------------------------------------------------

local function buildMinimapCoords()
	if not Minimap then return end
	local holder = CreateFrame("Frame", "AFOMinimapCoords", Minimap)
	holder:SetSize(80, 16)
	holder:SetPoint("TOP", Minimap, "BOTTOM", 0, -4)
	holder:SetFrameStrata("MEDIUM")
	minimapText = Theme.Text(holder, 12, Theme.colors.text)
	minimapText:SetPoint("CENTER")
	minimapText:SetJustifyH("CENTER")

	local elapsed = 0
	holder:SetScript("OnUpdate", function(_, e)
		elapsed = elapsed + e
		if elapsed < 0.2 then return end
		elapsed = 0
		if not ns.db.map.minimapCoords then
			minimapText:SetText("")
			return
		end
		local _, x, y = Nav.PlayerMap()
		minimapText:SetText(x and fmt(x, y) or "")
	end)
end

--------------------------------------------------------------------------------
-- Coordinate sulla mappa del mondo
--------------------------------------------------------------------------------

local function buildMapCoords()
	if not (WorldMapFrame and WorldMapFrame.ScrollContainer) then return end
	-- In basso al centro: in basso a sinistra Forever mostra già le tue coordinate.
	mapFrame = CreateFrame("Frame", nil, WorldMapFrame.ScrollContainer)
	mapFrame:SetPoint("BOTTOM", WorldMapFrame.ScrollContainer, "BOTTOM", 0, 6)
	mapFrame:SetSize(260, 18)
	mapFrame:SetFrameLevel(WorldMapFrame.ScrollContainer:GetFrameLevel() + 20)

	local bg = mapFrame:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture(Theme.white)
	bg:SetVertexColor(0, 0, 0, 0.55)
	bg:SetPoint("TOPLEFT", -4, 2)
	bg:SetPoint("BOTTOMRIGHT", 4, -2)

	mapText = Theme.Text(mapFrame, 12, Theme.colors.text)
	mapText:SetPoint("CENTER")
	mapText:SetJustifyH("CENTER")

	local elapsed = 0
	mapFrame:SetScript("OnUpdate", function(_, e)
		elapsed = elapsed + e
		if elapsed < 0.05 then return end
		elapsed = 0
		if not ns.db.map.cursorCoords then
			mapFrame:SetAlpha(0)
			return
		end
		mapFrame:SetAlpha(1)
		local parts = {}
		if WorldMapFrame.ScrollContainer:IsMouseOver() then
			local cx, cy = WorldMapFrame.ScrollContainer:GetNormalizedCursorPosition()
			if Safe.Numbers(cx, cy) and cx >= 0 and cx <= 1 and cy >= 0 and cy <= 1 then
				parts[#parts + 1] = "Cursore: " .. fmt(cx, cy)
			end
		end
		parts[#parts + 1] = Theme.Hex(Theme.colors.muted) .. "Ctrl+click: freccia|r"
		mapText:SetText(table.concat(parts, "   "))
	end)
end

--------------------------------------------------------------------------------
-- Segnalino di Blizzard -> freccia di All For One
--------------------------------------------------------------------------------

local function onUserWaypoint()
	if not ns.db.map.followMapPin then return end
	local point = C_Map.GetUserWaypoint and Safe.Call(C_Map.GetUserWaypoint)
	if not point then
		local t = Nav.target
		if t and t.source == "mappin" then Nav.Clear() end
		return
	end
	local mapID = point.uiMapID
	local pos = point.position
	if not (mapID and pos) then return end
	local x, y = pos.x, pos.y
	if not Safe.Numbers(x, y) then return end
	if Nav.IsOurPin(mapID, x, y) then return end
	local info = Safe.Call(C_Map.GetMapInfo, mapID)
	Nav.Set({
		mapID = mapID, x = x, y = y, source = "mappin",
		title = "Punto sulla mappa " .. fmt(x, y),
		subtitle = info and info.name,
	})
end

ns.OnLogin(function()
	buildMinimapCoords()
	buildMapCoords()
end)

ns.On("USER_WAYPOINT_UPDATED", function() onUserWaypoint() end)

ns.Toggle("Mappa", "Coordinate sotto la minimappa", "map", "minimapCoords")
ns.Toggle("Mappa", "Coordinate sulla mappa del mondo", "map", "cursorCoords")
ns.Toggle("Mappa", "Ctrl+click sulla mappa accende la freccia", "map", "followMapPin")

--------------------------------------------------------------------------------
-- Click sui segnalini delle missioni di Questie (! e ?) sulla mappa del
-- mondo: parte la navigazione verso quel punto.
--------------------------------------------------------------------------------

local hookedPins = {}

local function pinTitle(pin)
	local d = pin.data
	if type(d) ~= "table" then return "Missione" end
	local q = d.QuestData
	return (type(q) == "table" and q.name) or d.Name or "Missione"
end

local function onPinClick(pin, button)
	if button ~= "LeftButton" or not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
	local sc = WorldMapFrame.ScrollContainer
	local mapID = WorldMapFrame:GetMapID()
	if not (sc and sc.GetNormalizedCursorPosition and mapID) then return end
	local x, y = sc:GetNormalizedCursorPosition()
	if not (x and y) then return end
	Nav.Set({ mapID = mapID, x = x, y = y, source = "map", title = pinTitle(pin), subtitle = "Segnalino sulla mappa" })
end

-- I segnalini di Questie si chiamano QuestieFrame1, 2, 3... e crescono
-- mentre giochi, con dei buchi: si riparte da dove eravamo arrivati e ci si
-- ferma dopo 50 numeri mancanti di fila.
local scanned = 0
local function hookQuestiePins()
	local miss, i = 0, scanned + 1
	while miss < 50 do
		local f = _G["QuestieFrame" .. i]
		if f then miss = 0 scanned = i else miss = miss + 1 end
		i = i + 1
		if f and not hookedPins[f] and f.HookScript then
			hookedPins[f] = true
			pcall(f.EnableMouse, f, true)
			pcall(f.HookScript, f, "OnMouseUp", onPinClick)
		end
	end
end

ns.OnLogin(function()
	if not WorldMapFrame then return end
	WorldMapFrame:HookScript("OnShow", function() C_Timer.After(0.2, function() pcall(hookQuestiePins) end) end)
	C_Timer.NewTicker(3, function() if WorldMapFrame:IsShown() then pcall(hookQuestiePins) end end)
end)
