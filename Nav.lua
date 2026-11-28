--------------------------------------------------------------------------------
-- All For One: navigazione
--   Tiene l'obiettivo attuale (mappa + coordinate) e calcola distanza e
--   direzione dal giocatore. Usa solo API pubbliche di Blizzard:
--     UnitPosition("player")            posizione nel mondo (nord, ovest)
--     C_Map.GetWorldPosFromMapPos       coordinate mappa -> mondo
--     GetPlayerFacing()                 dove guarda il personaggio
--   Dentro dungeon e raid il gioco nasconde la posizione: lì la freccia si ferma.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe = ns.Safe

local Nav = {}
ns.Nav = Nav

local atan2, sqrt, pi = math.atan2, math.sqrt, math.pi
local TWO_PI = 2 * pi

Nav.target = nil

--------------------------------------------------------------------------------
-- Conversioni
--------------------------------------------------------------------------------

-- Coordinate mappa (0-1) -> mondo. Restituisce nord, ovest, continente.
function Nav.WorldFromMap(mapID, x, y)
	if not (mapID and x and y and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
	local continent, pos = Safe.Call(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
	if not pos or not pos.GetXY then return end
	local north, west = pos:GetXY()
	if not Safe.Numbers(north, west) then return end
	return north, west, continent
end

-- Posizione del giocatore nel mondo. Nil se il gioco non la fornisce.
function Nav.PlayerWorld()
	local north, west, _, continent = Safe.Call(UnitPosition, "player")
	if not Safe.Numbers(north, west) then return end
	return north, west, Safe.Value(continent)
end

function Nav.PlayerMap()
	local mapID = Safe.Value(Safe.Call(C_Map.GetBestMapForUnit, "player"))
	if not mapID then return end
	local pos = Safe.Call(C_Map.GetPlayerMapPosition, mapID, "player")
	if not pos then return mapID end
	local x, y = pos:GetXY()
	if not Safe.Numbers(x, y) then return mapID end
	return mapID, x, y
end

local function wrapAngle(a)
	a = a % TWO_PI
	if a > pi then a = a - TWO_PI end
	return a
end
Nav.WrapAngle = wrapAngle

--------------------------------------------------------------------------------
-- Obiettivo
--------------------------------------------------------------------------------

-- target = {
--   mapID, x, y   (x e y tra 0 e 1)
--   title         testo sotto la freccia
--   subtitle      riga opzionale (es. nome dell'obiettivo)
--   source        "quest" | "manual"
--   questID, objectiveIndex
-- }
function Nav.Set(target)
	if not (target and target.mapID and target.x and target.y) then return false end
	local north, west, continent = Nav.WorldFromMap(target.mapID, target.x, target.y)
	if not north then
		ns.Print("non riesco a calcolare la posizione di questo punto sulla mappa.")
		return false
	end
	target.north, target.west, target.continent = north, west, continent
	target.arrived = false
	Nav.target = target
	Nav.UpdateMapPin()
	if ns.char then
		ns.char.nav = {
			mapID = target.mapID, x = target.x, y = target.y, title = target.title,
			subtitle = target.subtitle, source = target.source,
			questID = target.questID, objectiveIndex = target.objectiveIndex,
		}
	end
	ns.Fire("NAV_CHANGED", target)
	return true
end

function Nav.Clear()
	if not Nav.target then return end
	Nav.target = nil
	if ns.char then ns.char.nav = nil end
	Nav.ClearMapPin()
	ns.Fire("NAV_CHANGED", nil)
end

function Nav.IsQuest(questID)
	local t = Nav.target
	return t and t.source == "quest" and t.questID == questID
end

-- Calcola stato, distanza (iarde) e angolo relativo alla direzione del
-- personaggio (0 = dritto davanti, positivo = a sinistra).
--   status: "ok" | "noposition" | "continent" | "none"
function Nav.Solve()
	local t = Nav.target
	if not t then return "none" end
	local pn, pw, pc = Nav.PlayerWorld()
	if not pn then return "noposition" end
	if pc and t.continent and pc ~= t.continent then return "continent" end
	local dn, dw = t.north - pn, t.west - pw
	local distance = sqrt(dn * dn + dw * dw)
	local facing = Safe.Value(Safe.Call(GetPlayerFacing))
	if not facing then return "noposition", distance end
	-- L'angolo nel mondo cresce in senso antiorario partendo da nord, come
	-- GetPlayerFacing e come SetRotation delle texture.
	local bearing = atan2(dw, dn)
	return "ok", distance, wrapAngle(bearing - facing)
end

--------------------------------------------------------------------------------
-- Segnalino sulla mappa di Blizzard (mappa del mondo e minimappa).
-- È la funzione ufficiale dei "punti mappa" che il giocatore mette a mano.
--------------------------------------------------------------------------------

local pinIsOurs = false

function Nav.UpdateMapPin()
	local t = Nav.target
	if not (t and ns.db and ns.db.arrow.mapPin) then return end
	if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return end
	if C_Map.CanSetUserWaypointOnMap and not Safe.Call(C_Map.CanSetUserWaypointOnMap, t.mapID) then return end
	local point = Safe.Call(UiMapPoint.CreateFromCoordinates, t.mapID, t.x, t.y)
	if point then
		-- Ci ricordiamo il punto per riconoscere l'evento che il gioco manda
		-- quando lo piazziamo noi (vedi MapExtras: Ctrl+click sulla mappa).
		Nav.lastPin = { mapID = t.mapID, x = t.x, y = t.y }
		Safe.Call(C_Map.SetUserWaypoint, point)
		pinIsOurs = true
	end
end

function Nav.ClearMapPin()
	if pinIsOurs and C_Map and C_Map.ClearUserWaypoint then
		Safe.Call(C_Map.ClearUserWaypoint)
	end
	pinIsOurs = false
	Nav.lastPin = nil
end

-- Il segnalino attuale è quello messo da All For One?
function Nav.IsOurPin(mapID, x, y)
	local p = Nav.lastPin
	return p and p.mapID == mapID and math.abs(p.x - x) < 0.0005 and math.abs(p.y - y) < 0.0005
end

--------------------------------------------------------------------------------
-- Ripresa dopo /reload e comandi manuali
--------------------------------------------------------------------------------

ns.OnLogin(function()
	local saved = ns.char and ns.char.nav
	if type(saved) == "table" and saved.mapID then
		local copy = {}
		for k, v in pairs(saved) do copy[k] = v end
		-- Le quest vengono riprese dal tracker quando Questie è pronto,
		-- così punta all'obiettivo aggiornato e non a quello vecchio.
		if copy.source == "quest" then
			Nav.pendingQuest = copy
		else
			C_Timer.After(1, function() Nav.Set(copy) end)
		end
	end
end)

ns.Command("way", "<x> <y> [nome]  freccia verso un punto della zona attuale", function(rest)
	local x, y, title = rest:match("^([%d%.,]+)[%s,]+([%d%.,]+)%s*(.-)$")
	x = x and tonumber((x:gsub(",", ".")))
	y = y and tonumber((y:gsub(",", ".")))
	if not (x and y) then
		ns.Print("uso: /afo way 45.2 61.8 Miniera")
		return
	end
	local mapID = Nav.PlayerMap()
	if not mapID then
		ns.Print("qui il gioco non fornisce la posizione.")
		return
	end
	local info = Safe.Call(C_Map.GetMapInfo, mapID)
	Nav.Set({
		mapID = mapID, x = x / 100, y = y / 100, source = "manual",
		title = (title ~= "" and title) or string.format("%.1f, %.1f", x, y),
		subtitle = info and info.name,
	})
end)

-- Un punto messo a mano si spegne da solo poco dopo che ci sei arrivato.
ns.Listen("NAV_ARRIVED", function(target)
	if target.source ~= "manual" and target.source ~= "mappin" and target.source ~= "finder" then return end
	C_Timer.After(3, function()
		if Nav.target == target then
			Nav.Clear()
			ns.Print("arrivato a " .. (target.title or "destinazione") .. ".")
		end
	end)
end)

ns.Command("stop", "spegne la freccia", function()
	Nav.Clear()
end)
