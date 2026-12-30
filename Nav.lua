--------------------------------------------------------------------------------
-- All For One: Retail: navigazione
--   Su Forever la meta la teneva l'add-on. Su Retail la tiene già il gioco
--   ("missione in evidenza" e segnalino della mappa), quindi la freccia segue
--   quella: click su una missione, sulla mappa o nel tracker di un altro
--   add-on e la freccia si aggiorna da sola.
--   In dungeon e raid il gioco nasconde la posizione: lì la freccia si ferma.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe = ns.Safe

local Nav = {}
ns.Nav = Nav

local TWO_PI = 2 * math.pi

-- Coordinate mappa (0-1) -> mondo: nord, ovest, continente.
function Nav.WorldFromMap(mapID, x, y)
	local continent, pos = Safe.Call(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
	if not pos then return end
	local north, west = pos:GetXY()
	if Safe.Numbers(north, west) then return north, west, continent end
end

function Nav.PlayerWorld()
	local north, west, _, continent = Safe.Call(UnitPosition, "player")
	if Safe.Numbers(north, west) then return north, west, Safe.Value(continent) end
end

function Nav.PlayerMap()
	local mapID = Safe.Value(Safe.Call(C_Map.GetBestMapForUnit, "player"))
	if not mapID then return end
	local pos = Safe.Call(C_Map.GetPlayerMapPosition, mapID, "player")
	if not pos then return mapID end
	local x, y = pos:GetXY()
	if Safe.Numbers(x, y) then return mapID, x, y end
	return mapID
end

function Nav.DistanceTo(p)
	local pn, pw, pc = Nav.PlayerWorld()
	local tn, tw, tc = Nav.WorldFromMap(p.mapID, p.x, p.y)
	if not (pn and tn) or (pc and tc and pc ~= tc) then return end
	return math.sqrt((tn - pn) ^ 2 + (tw - pw) ^ 2)
end

--------------------------------------------------------------------------------
-- La meta attuale, letta dal gioco
--------------------------------------------------------------------------------

local function currentTarget()
	if Safe.Call(C_SuperTrack.IsSuperTrackingUserWaypoint) then
		local wp = Safe.Call(C_Map.GetUserWaypoint)
		if not (wp and wp.position) then return end
		local info = Safe.Call(C_Map.GetMapInfo, wp.uiMapID)
		return {
			key = "pin", source = "pin", mapID = wp.uiMapID, x = wp.position.x, y = wp.position.y,
			title = Nav.pin and Nav.pin.title or "Segnalino", subtitle = info and info.name,
		}
	end
	local questID = Safe.Value(Safe.Call(C_SuperTrack.GetSuperTrackedQuestID))
	if not questID or questID == 0 then return end
	local p = ns.Quests.Location(questID)
	if not p then return end
	p.key, p.source, p.questID = "quest" .. questID, "quest", questID
	p.title = ns.Quests.Title(questID)
	p.subtitle = ns.Quests.IsReady(questID) and "Da consegnare" or nil
	return p
end

function Nav.Refresh()
	ns.Quests.Refresh()
	local t = currentTarget()
	if t then
		t.north, t.west, t.continent = Nav.WorldFromMap(t.mapID, t.x, t.y)
		if not t.north then t = nil end
	end
	local old = Nav.target
	if old and t and old.key == t.key and old.x == t.x and old.y == t.y then t.arrived = old.arrived end
	Nav.target = t
	ns.Fire("NAV_CHANGED", t)
end

-- Stato, distanza in iarde e angolo rispetto a dove guardi (0 = davanti,
-- positivo = a sinistra). Stato: "ok" | "noposition" | "continent" | "none".
function Nav.Solve()
	local t = Nav.target
	if not t then return "none" end
	local pn, pw, pc = Nav.PlayerWorld()
	if not pn then return "noposition" end
	if pc and t.continent and pc ~= t.continent then return "continent" end
	local dn, dw = t.north - pn, t.west - pw
	local distance = math.sqrt(dn * dn + dw * dw)
	local facing = Safe.Value(Safe.Call(GetPlayerFacing))
	if not facing then return "noposition", distance end
	local angle = (math.atan2(dw, dn) - facing) % TWO_PI
	if angle > math.pi then angle = angle - TWO_PI end
	return "ok", distance, angle
end

--------------------------------------------------------------------------------
-- Cambiare meta
--------------------------------------------------------------------------------

function Nav.ToQuest(questID)
	Safe.Call(C_SuperTrack.SetSuperTrackedQuestID, questID)
end

function Nav.ToPoint(mapID, x, y, title)
	if not Safe.Call(C_Map.CanSetUserWaypointOnMap, mapID) then
		ns.Print("su questa mappa il gioco non permette segnalini.")
		return false
	end
	-- Ricordiamo il punto per riconoscerlo quando il gioco avvisa che è cambiato.
	Nav.pin = { mapID = mapID, x = x, y = y, title = title }
	Safe.Call(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
	Safe.Call(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	return true
end

function Nav.Clear()
	local t = Nav.target
	if t and t.source == "pin" then Safe.Call(C_Map.ClearUserWaypoint) end
	Safe.Call(C_SuperTrack.ClearAllSuperTracked)
	Nav.Refresh()
end

-- Un segnalino si spegne da solo poco dopo l'arrivo.
ns.Listen("NAV_ARRIVED", function(t)
	if t.source ~= "pin" then return end
	C_Timer.After(3, function()
		local now = Nav.target
		if now and now.key == "pin" and now.x == t.x and now.y == t.y then Nav.Clear() end
	end)
end)

local refresh = ns.Throttle(0.2, Nav.Refresh)
for _, e in ipairs({ "SUPER_TRACKING_CHANGED", "QUEST_LOG_UPDATE", "QUEST_POI_UPDATE",
	"WAYPOINT_UPDATE", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
	ns.On(e, refresh)
end
ns.On("USER_WAYPOINT_UPDATED", function()
	local wp = Safe.Call(C_Map.GetUserWaypoint)
	local p = Nav.pin
	if not (wp and wp.position) then
		Nav.pin = nil
	elseif not (p and p.mapID == wp.uiMapID and math.abs(p.x - wp.position.x) < 0.0005
		and math.abs(p.y - wp.position.y) < 0.0005) then
		-- Messo da te o da un altro add-on: la freccia lo segue subito.
		Nav.pin = { mapID = wp.uiMapID, x = wp.position.x, y = wp.position.y }
		Safe.Call(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	end
	refresh()
end)

ns.Command("way", "<x> <y> [nome]  freccia verso un punto della zona", function(rest)
	local x, y, title = (rest or ""):match("^([%d%.,]+)[%s;]+([%d%.,]+)%s*(.-)$")
	x = x and tonumber((x:gsub(",", ".")))
	y = y and tonumber((y:gsub(",", ".")))
	if not (x and y) or x > 100 or y > 100 then
		ns.Print("uso: " .. ns.slash .. " way 45.2 61.8 Miniera")
		return
	end
	local mapID = Nav.PlayerMap()
	if not mapID then ns.Print("qui il gioco non fornisce la posizione.") return end
	Nav.ToPoint(mapID, x / 100, y / 100, title ~= "" and title or string.format("%.1f, %.1f", x, y))
end)
ns.Command("stop", "spegne la freccia", Nav.Clear)
