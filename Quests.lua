--------------------------------------------------------------------------------
-- All For One: Retail: dove si trovano le missioni
--   Su Retail non serve un database esterno: il gioco conosce la posizione
--   delle missioni sulla mappa. Qui la leggiamo e la trasformiamo in un punto
--   { mapID, x, y } e in una distanza.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe = ns.Safe

local Quests = {}
ns.Quests = Quests

local onMap, onMapID = {}, nil -- punti delle missioni nella mappa attuale

-- Rilegge i punti della mappa in cui sei. Va chiamata prima di un giro di
-- Location/Distance, così non si interroga il gioco per ogni missione.
function Quests.Refresh()
	wipe(onMap)
	onMapID = Safe.Value(Safe.Call(C_Map.GetBestMapForUnit, "player"))
	if not onMapID then return end
	for _, q in ipairs(Safe.Call(C_QuestLog.GetQuestsOnMap, onMapID) or {}) do
		if q.questID and not q.isMapIndicatorQuest then onMap[q.questID] = q end
	end
end

local function point(mapID, x, y)
	if Safe.Numbers(mapID, x, y) and mapID > 0 and (x > 0 or y > 0) then
		return { mapID = mapID, x = x, y = y }
	end
end

function Quests.Location(questID)
	-- 1. Il percorso del gioco: portali e passaggi verso un'altra zona.
	local p = point(Safe.Call(C_QuestLog.GetNextWaypoint, questID))
	if p then return p end
	-- 2. Il punto della missione nella mappa in cui sei.
	local q = onMap[questID]
	if q then
		p = point(onMapID, q.x, q.y)
		if p then return p end
	end
	-- 3. Missioni mondiali e obiettivi bonus.
	local zone = Safe.Value(Safe.Call(C_TaskQuest.GetQuestZoneID, questID))
	if zone then
		local x, y = Safe.Call(C_TaskQuest.GetQuestLocation, questID, zone)
		return point(zone, x, y)
	end
end

-- Distanza in iarde, nil se è su un altro continente o non si conosce.
function Quests.Distance(questID)
	local p = Quests.Location(questID)
	local d = p and ns.Nav.DistanceTo(p)
	if d then return d end
	local sq, onContinent = Safe.Call(C_QuestLog.GetDistanceSqToQuest, questID)
	if onContinent and Safe.Numbers(sq) then return math.sqrt(sq) end
end

function Quests.Title(questID)
	return Safe.Call(C_QuestLog.GetTitleForQuestID, questID)
		or Safe.Call(C_TaskQuest.GetQuestInfoByQuestID, questID)
		or ("Missione " .. questID)
end

function Quests.IsReady(questID)
	return Safe.Call(C_QuestLog.ReadyForTurnIn, questID) == true
		or Safe.Call(C_QuestLog.IsComplete, questID) == true
end

-- Tutte le missioni da mostrare: seguite, mondiali seguite e quelle della
-- zona in cui ti trovi (obiettivi bonus).
function Quests.Watched()
	local list, seen = {}, {}
	local function add(questID, kind)
		if questID and questID > 0 and not seen[questID] then
			seen[questID] = true
			list[#list + 1] = { id = questID, kind = kind }
		end
	end
	for i = 1, Safe.Call(C_QuestLog.GetNumQuestWatches) or 0 do
		add(Safe.Call(C_QuestLog.GetQuestIDForQuestWatchIndex, i), "quest")
	end
	for i = 1, Safe.Call(C_QuestLog.GetNumWorldQuestWatches) or 0 do
		add(Safe.Call(C_QuestLog.GetQuestIDForWorldQuestWatchIndex, i), "world")
	end
	for _, questID in ipairs(Safe.Call(GetTasksTable) or {}) do
		local inArea = Safe.Call(GetTaskInfo, questID)
		if inArea then add(questID, "world") end
	end
	return list
end
