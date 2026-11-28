--------------------------------------------------------------------------------
-- All For One: dove si trovano gli obiettivi delle quest
--   Fonte principale: il database di Questie (posizioni di mostri, oggetti e
--   NPC per ogni quest). Lo leggiamo soltanto, senza modificarlo.
--   Se Questie non c'è, proviamo con il punto che fornisce Blizzard.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe = ns.Safe

local QS = {}
ns.QuestSource = QS

local NO_DISTANCE = 999999999

local function module(name)
	if not QuestieLoader or not QuestieLoader.ImportModule then return nil end
	local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
	if ok then return m end
end

function QS.HasQuestie()
	return Questie ~= nil and QuestieLoader ~= nil
end

function QS.IsReady()
	return Questie and Questie.API and Questie.API.isReady == true
end

-- Avvisa quando Questie ha finito di caricare il suo database.
function QS.WhenReady(fn)
	if not QS.HasQuestie() then return end
	if Questie.API and Questie.API.RegisterOnReady then
		pcall(Questie.API.RegisterOnReady, fn)
	end
end

local function questieQuest(questID)
	local ActiveQuests = module("ActiveQuests")
	if not (ActiveQuests and ActiveQuests.Get) then return end
	local acceptance = Safe.Call(ActiveQuests.Get, questID)
	return acceptance and acceptance.quest
end

-- Coordinate di Questie (zona "area" + x/y da 0 a 100) -> mappa di Blizzard.
local function toTarget(spawn, areaID, name)
	if not (spawn and areaID and spawn[1] and spawn[2]) then return end
	if spawn[1] < 0 or spawn[2] < 0 then return end
	local ZoneDB = module("ZoneDB")
	if not (ZoneDB and ZoneDB.GetUiMapIdByAreaId) then return end
	local mapID = Safe.Call(ZoneDB.GetUiMapIdByAreaId, ZoneDB, areaID)
	if not mapID then return end
	return { mapID = mapID, x = spawn[1] / 100, y = spawn[2] / 100, name = name }
end

local function isComplete(questID)
	return Safe.Call(C_QuestLog.IsComplete, questID) == true
end

-- Punto più vicino per l'intera quest: il prossimo obiettivo da fare, oppure
-- chi la consegna quando è completa.
function QS.NearestForQuest(questID)
	local quest = QS.IsReady() and questieQuest(questID)
	if quest then
		local DistanceUtils = module("DistanceUtils")
		if DistanceUtils and DistanceUtils.GetNearestSpawnForQuest then
			local spawn, areaID, name, distance = Safe.Call(DistanceUtils.GetNearestSpawnForQuest, quest)
			local target = toTarget(spawn, areaID, name)
			if target then
				target.distance = distance
				target.turnIn = isComplete(questID)
				return target
			end
		end
	end
	-- Ripiego: il punto che il gioco stesso suggerisce per la quest.
	if C_QuestLog.GetNextWaypoint then
		local mapID, x, y = Safe.Call(C_QuestLog.GetNextWaypoint, questID)
		if Safe.Numbers(mapID, x, y) and mapID > 0 then
			return { mapID = mapID, x = x, y = y, turnIn = isComplete(questID) }
		end
	end
end

-- Punto più vicino per un singolo obiettivo (indice come nel quest log).
function QS.NearestForObjective(questID, objectiveIndex)
	local quest = QS.IsReady() and questieQuest(questID)
	if not (quest and quest.Objectives) then return end
	local DistanceUtils = module("DistanceUtils")
	if not (DistanceUtils and DistanceUtils.GetNearestObjective) then return end
	for key, objective in pairs(quest.Objectives) do
		local index = objective.Index or key
		if index == objectiveIndex and objective.spawnList and next(objective.spawnList) then
			local spawn, areaID, name, distance = Safe.Call(DistanceUtils.GetNearestObjective, objective.spawnList)
			local target = toTarget(spawn, areaID, name)
			if target then target.distance = distance end
			return target
		end
	end
end

-- Distanza in iarde dalla quest, per ordinare il tracker. Nil se sconosciuta
-- o in un altro continente.
function QS.Distance(questID)
	local target = QS.NearestForQuest(questID)
	if not target then return end
	if target.distance and target.distance < 100000 then return target.distance end
	if target.distance and target.distance >= NO_DISTANCE then return end
	-- Senza la distanza di Questie la calcoliamo noi.
	local tn, tw, tc = ns.Nav.WorldFromMap(target.mapID, target.x, target.y)
	local pn, pw, pc = ns.Nav.PlayerWorld()
	if not (tn and pn) or (tc and pc and tc ~= pc) then return end
	return math.sqrt((tn - pn) ^ 2 + (tw - pw) ^ 2)
end
