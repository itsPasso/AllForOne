--------------------------------------------------------------------------------
-- All For One: guida "cosa fare adesso"
--   Al posto di una rotta scritta a mano (che su Forever potrebbe non essere
--   più giusta), la guida guarda la tua situazione reale:
--     1. Da consegnare: le quest completate, dalla più vicina.
--     2. Da prendere qui vicino: le quest disponibili adatte al tuo livello
--        (dal database di Questie), dalla più vicina.
--     3. Zone consigliate per il tuo livello.
--   Click su una riga: la freccia GPS ti ci porta.
--   Si apre dal pulsante con la mappa nel tracker o con /afo guida.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme, Nav = ns.Safe, ns.Theme, ns.Nav

local Guide = {}
ns.Guide = Guide

local frame, content
local rows = {}
local MAX_TURNIN, MAX_PICKUP = 6, 10

local function module(name)
	if not QuestieLoader then return nil end
	local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
	return ok and m or nil
end

local function levelColor(level)
	local c = Theme.QuestLevelColor(level)
	return c[1], c[2], c[3]
end

--------------------------------------------------------------------------------
-- Dati
--------------------------------------------------------------------------------

local function turnIns()
	local out = {}
	local n = Safe.Call(C_QuestLog.GetNumQuestLogEntries) or 0
	for i = 1, n do
		local info = Safe.Call(C_QuestLog.GetInfo, i)
		if info and not info.isHeader and info.questID and info.questID > 0 and not info.isHidden then
			if Safe.Call(C_QuestLog.IsComplete, info.questID) then
				out[#out + 1] = {
					kind = "turnin", questID = info.questID, title = info.title, level = info.level,
					distance = ns.QuestSource and ns.QuestSource.Distance(info.questID),
				}
			end
		end
	end
	table.sort(out, function(a, b) return (a.distance or 1e9) < (b.distance or 1e9) end)
	return out
end

local function pickups()
	local out = {}
	local AQ, QuestieDB = module("AvailableQuests"), module("QuestieDB")
	local DistanceUtils, ZoneDB = module("DistanceUtils"), module("ZoneDB")
	if not (AQ and AQ.__availableQuests and QuestieDB and QuestieDB.GetQuest and DistanceUtils and ZoneDB) then
		return out, false
	end
	local me = UnitLevel("player") or 1
	for questID in pairs(AQ.__availableQuests) do
		local q = Safe.Call(QuestieDB.GetQuest, questID)
		if q and q.Starts then
			local level = q.level or me
			-- Niente quest grigie e niente quest troppo difficili.
			if level >= me - 4 and level <= me + 3 then
				local spawn, areaID, name, distance = Safe.Call(DistanceUtils.GetNearestFinisherOrStarter, {
					NPC = q.Starts.NPC, GameObject = q.Starts.GameObject,
				})
				if spawn and areaID and distance and distance < 500000 and spawn[1] and spawn[1] >= 0 then
					out[#out + 1] = {
						kind = "pickup", questID = questID, title = q.name, level = level,
						distance = distance, spawn = spawn, areaID = areaID, giver = name,
					}
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.distance < b.distance end)
	return out, true
end

local function zonesForLevel()
	local me = UnitLevel("player") or 1
	local list = {}
	for name, l in pairs(ns.ZoneLevels or {}) do
		if me >= l[1] - 1 and me <= l[2] - 2 then list[#list + 1] = { name = name, min = l[1], max = l[2] } end
	end
	table.sort(list, function(a, b) return a.min > b.min end)
	return list
end

--------------------------------------------------------------------------------
-- Disegno
--------------------------------------------------------------------------------

local function getRow(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, content)
	r:SetHeight(20)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetTexture(Theme.white)
	r.hl:SetVertexColor(1, 1, 1, 0.06)
	r.hl:SetAllPoints()
	r.hl:Hide()
	r.text = r:CreateFontString(nil, "OVERLAY")
	r.text:SetFont(Theme.font, 12, "")
	r.text:SetPoint("LEFT", 4, 0)
	r.text:SetPoint("RIGHT", -60, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.right = r:CreateFontString(nil, "OVERLAY")
	r.right:SetFont(Theme.font, 11, "")
	r.right:SetPoint("RIGHT", -4, 0)
	local m = Theme.colors.muted
	r.right:SetTextColor(m[1], m[2], m[3])
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:AddLine(self.tip, 1, 1, 1, true)
			GameTooltip:AddLine("Click: freccia GPS", 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	rows[i] = r
	return r
end

local function section(i, y, text)
	local r = getRow(i)
	r:ClearAllPoints()
	r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
	r.text:SetFont(Theme.fontBold, 12, "")
	local a = Theme.colors.accent
	r.text:SetTextColor(a[1], a[2], a[3])
	r.text:SetText(text)
	r.right:SetText("")
	r.tip = nil
	r:SetScript("OnClick", nil)
	r:EnableMouse(false)
	r:Show()
	return y + 22
end

local function entry(i, y, text, right, color, tip, onClick)
	local r = getRow(i)
	r:ClearAllPoints()
	r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
	r.text:SetFont(Theme.font, 12, "")
	r.text:SetTextColor(color[1], color[2], color[3])
	r.text:SetText(text)
	r.right:SetText(right or "")
	r.tip = tip
	r:EnableMouse(true)
	r:SetScript("OnClick", onClick)
	r:Show()
	return y + 20
end

function Guide.Update()
	if not (frame and frame:IsShown()) then return end
	local i, y = 0, 0
	local function nextIndex() i = i + 1 return i end

	local function name(q)
		if ns.Tracker then return ns.Tracker.Title(q.questID, q.title) or "" end
		return q.title or ""
	end

	local done = turnIns()
	y = section(nextIndex(), y, "Da consegnare")
	if #done == 0 then
		y = entry(nextIndex(), y, "Nessuna quest pronta", nil, Theme.colors.muted)
	end
	for k = 1, math.min(#done, MAX_TURNIN) do
		local q = done[k]
		local r, g, b = levelColor(q.level)
		y = entry(nextIndex(), y, string.format("[%d] %s", q.level or 0, name(q)),
			q.distance and Theme.Distance(q.distance), { r, g, b }, name(q),
			function() if ns.Tracker then ns.Tracker.NavigateQuest(q.questID) end end)
	end

	y = y + 6
	local avail, ok = pickups()
	y = section(nextIndex(), y, "Da prendere qui vicino")
	if not ok then
		y = entry(nextIndex(), y, "Serve Questie attivo", nil, Theme.colors.muted)
	elseif #avail == 0 then
		y = entry(nextIndex(), y, "Niente adatto al tuo livello qui", nil, Theme.colors.muted)
	end
	local ZoneDB = module("ZoneDB")
	for k = 1, math.min(#avail, MAX_PICKUP) do
		local q = avail[k]
		local r, g, b = levelColor(q.level)
		y = entry(nextIndex(), y, string.format("[%d] %s", q.level or 0, name(q)),
			Theme.Distance(q.distance), { r, g, b }, name(q) .. (q.giver and ("\nDa: " .. q.giver) or ""),
			function()
				local mapID = ZoneDB and Safe.Call(ZoneDB.GetUiMapIdByAreaId, ZoneDB, q.areaID)
				if mapID then
					Nav.Set({
						mapID = mapID, x = q.spawn[1] / 100, y = q.spawn[2] / 100, source = "finder",
						questID = q.questID, title = q.title, subtitle = q.giver and ("Prendi da " .. q.giver) or "Quest da prendere",
					})
				end
			end)
	end

	y = y + 6
	y = section(nextIndex(), y, "Zone per il tuo livello")
	local zones = zonesForLevel()
	for k = 1, math.min(#zones, 5) do
		local z = zones[k]
		y = entry(nextIndex(), y, z.name, z.min .. "-" .. z.max, Theme.colors.text, nil, nil)
	end

	for k = i + 1, #rows do rows[k]:Hide() end
	content:SetHeight(math.max(y, 1))
	frame:SetHeight(math.min(y + 40, 620))
end

local function build()
	frame = CreateFrame("Frame", "AFOGuide", UIParent)
	frame:SetSize(320, 400)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.guide.point = ns.SavePoint(self)
	end)
	ns.RestorePoint(frame, ns.db.guide.point, { "TOPRIGHT", UIParent, "TOPRIGHT", -370, -230 })
	Theme.Window(frame, 26)
	tinsert(UISpecialFrames, "AFOGuide")
	local title = frame:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 12, -7)
	title:SetText("Cosa fare adesso")
	local close = CreateFrame("Button", nil, frame)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -3, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	x:SetFont(Theme.fontBold, 16, "")
	x:SetPoint("CENTER")
	x:SetText("×")
	close:SetScript("OnClick", function() frame:Hide() end)

	local scroll = CreateFrame("ScrollFrame", nil, frame)
	scroll:SetPoint("TOPLEFT", 8, -32)
	scroll:SetPoint("BOTTOMRIGHT", -8, 8)
	content = CreateFrame("Frame", nil, scroll)
	content:SetSize(304, 10)
	scroll:SetScrollChild(content)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, content:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
	end)

	frame:SetScript("OnShow", function() pcall(Guide.Update) end)
	frame:Hide()
	C_Timer.NewTicker(10, function() if frame:IsShown() then pcall(Guide.Update) end end)
end

function Guide.Toggle()
	if not frame then build() end
	frame:SetShown(not frame:IsShown())
end

ns.Command("guida", "cosa fare adesso: quest da consegnare e da prendere vicino", function() Guide.Toggle() end)
ns.On("QUEST_LOG_UPDATE", function() if frame and frame:IsShown() then C_Timer.After(0.5, function() pcall(Guide.Update) end) end end)

--------------------------------------------------------------------------------
-- Segui la guida: la freccia sceglie da sola il prossimo passo e passa al
-- successivo quando prendi, completi o consegni una missione.
--   Priorità: consegne vicine, poi obiettivi delle missioni attive, poi
--   missioni nuove adatte al tuo livello. A parità, la più vicina.
--   /afo guida segui   accende o spegne
--------------------------------------------------------------------------------

local function activeObjectives()
	local out = {}
	local n = Safe.Call(C_QuestLog.GetNumQuestLogEntries) or 0
	for i = 1, n do
		local info = Safe.Call(C_QuestLog.GetInfo, i)
		if info and not info.isHeader and info.questID and info.questID > 0 and not info.isHidden then
			if not Safe.Call(C_QuestLog.IsComplete, info.questID) then
				local d = ns.QuestSource and ns.QuestSource.Distance(info.questID)
				if d then out[#out + 1] = { kind = "quest", questID = info.questID, title = info.title, distance = d } end
			end
		end
	end
	return out
end

local lastStep
local function bestStep()
	local best, bestScore
	local function consider(list, weight)
		for _, s in ipairs(list) do
			if s.distance then
				local score = s.distance * weight
				-- Il passo che stai già seguendo ha un vantaggio: la freccia non
				-- deve cambiare idea a ogni passo che fai.
				if lastStep == s.kind .. ":" .. tostring(s.questID) then score = score * 0.75 end
				if not bestScore or score < bestScore then best, bestScore = s, score end
			end
		end
	end
	consider(turnIns(), 0.7)          -- consegnare conviene: XP subito
	consider(activeObjectives(), 1.0)
	local avail = pickups()
	consider(avail, 1.3)              -- missioni nuove solo se più comode
	return best
end

function Guide.FollowNext(reason)
	if not ns.db.guide.follow then return end
	local s = bestStep()
	if not s then return end
	local key = s.kind .. ":" .. tostring(s.questID)
	if key == lastStep and reason ~= "force" then return end
	lastStep = key
	if s.kind == "pickup" then
		local ZoneDB = module("ZoneDB")
		local mapID = ZoneDB and Safe.Call(ZoneDB.GetUiMapIdByAreaId, ZoneDB, s.areaID)
		if mapID then
			Nav.Set({ mapID = mapID, x = s.spawn[1] / 100, y = s.spawn[2] / 100, source = "guide",
				title = s.title, subtitle = s.giver and ("Prendi da " .. s.giver) or "Missione da prendere" })
		end
	elseif ns.Tracker then
		ns.Tracker.NavigateQuest(s.questID, true)
	end
end

local followQueued = false
local function queueFollow()
	if not ns.db.guide.follow or followQueued then return end
	followQueued = true
	C_Timer.After(1, function() followQueued = false pcall(Guide.FollowNext) end)
end
ns.On("QUEST_ACCEPTED", queueFollow)
ns.On("QUEST_TURNED_IN", function() lastStep = nil queueFollow() end)
-- Il registro si aggiorna spesso: al massimo un controllo ogni 5 secondi.
local lastLogCheck = 0
ns.On("QUEST_LOG_UPDATE", function()
	if GetTime() - lastLogCheck < 5 then return end
	lastLogCheck = GetTime()
	queueFollow()
end)
ns.Listen("NAV_ARRIVED", function() C_Timer.After(3, queueFollow) end)
ns.OnLogin(function() C_Timer.After(5, function() if ns.db.guide.follow then pcall(Guide.FollowNext, "force") end end) end)

ns.Command("segui", "la freccia segue da sola la guida (missioni vicine, consegne, nuove)", function()
	ns.db.guide.follow = not ns.db.guide.follow
	if ns.db.guide.follow then
		ns.Print("segui la guida: acceso. La freccia passa da sola al prossimo passo.")
		lastStep = nil
		pcall(Guide.FollowNext, "force")
	else
		ns.Print("segui la guida: spento.")
	end
end)
ns.Toggle("Guida", "Segui la guida: la freccia sceglie da sola il prossimo passo", "guide", "follow",
	function(v) if v then lastStep = nil pcall(Guide.FollowNext, "force") end end)
