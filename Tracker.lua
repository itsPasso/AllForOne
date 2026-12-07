--------------------------------------------------------------------------------
-- All For One: quest tracker
--   Elenco delle quest con obiettivi e distanza. Le quest più vicine stanno
--   in cima. Click sul titolo: la freccia ti porta alla quest (all'obiettivo
--   più vicino, o da chi la consegna se è completa). Click su un obiettivo:
--   ti porta proprio a quello. Tasto destro: chiude/apre gli obiettivi.
--   Shift + click: apre la quest nel registro missioni.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme, Nav, QS = ns.Safe, ns.Theme, ns.Nav, ns.QuestSource

local Tracker = {}
ns.Tracker = Tracker

local HEADER_HEIGHT = 26
local QUEST_HEIGHT = 18
local PAD = 8
-- Spazio sotto l'ultima riga: nel tema oro la cornice di metallo è spessa e
-- coprirebbe il testo, quindi più margine (impostati in build()).
local BOTTOM_PAD = 4
local INDENT = 14

local frame, scroll, content, headerTitle, headerCount, collapseButton
local rows = {}        -- righe riusabili
local usedRows = 0
local quests = {}      -- dati dell'ultimo aggiornamento
local distances = {}   -- [questID] = iarde

--------------------------------------------------------------------------------
-- Lettura del quest log (API moderna C_QuestLog, presente su Forever)
--------------------------------------------------------------------------------

local function readObjectives(questID)
	local list = {}
	local objectives = Safe.Call(C_QuestLog.GetQuestObjectives, questID)
	if type(objectives) ~= "table" then return list end
	for i, o in ipairs(objectives) do
		if type(o) == "table" and o.text and o.text ~= "" then
			list[#list + 1] = { index = i, text = o.text, finished = o.finished == true }
		end
	end
	return list
end

local function collectQuests()
	local list = {}
	local numEntries = Safe.Call(C_QuestLog.GetNumQuestLogEntries) or 0
	local zone
	for i = 1, numEntries do
		local info = Safe.Call(C_QuestLog.GetInfo, i)
		if info then
			if info.isHeader then
				zone = info.title
			elseif info.questID and info.questID > 0 and not info.isHidden then
				local questID = info.questID
				list[#list + 1] = {
					questID = questID,
					title = info.title or ("Quest " .. questID),
					level = info.level,
					zone = zone,
					complete = Safe.Call(C_QuestLog.IsComplete, questID) == true,
					failed = C_QuestLog.IsFailed and Safe.Call(C_QuestLog.IsFailed, questID) == true or false,
					objectives = readObjectives(questID),
				}
			end
		end
	end
	return list
end

local function refreshDistances()
	wipe(distances)
	for _, q in ipairs(quests) do
		distances[q.questID] = QS.Distance(q.questID)
	end
end

-- Ordine per distanza: prima le più vicine. Per non far saltare le righe
-- mentre cammini, ogni quest tiene la sua "distanza di ordinamento" finché
-- quella vera non cambia di più di STICKY iarde (o del 15%).
local previousRank = {}
local sortKey = {}
local STICKY = 40

local function stickyDistance(id)
	local d = distances[id]
	if not d then sortKey[id] = nil return nil end
	local k = sortKey[id]
	if not k or math.abs(d - k) > math.max(STICKY, k * 0.15) then k = d end
	sortKey[id] = k
	return k
end

local function sortQuests()
	for _, q in ipairs(quests) do stickyDistance(q.questID) end
	local navQuest = Nav.target and Nav.target.source == "quest" and Nav.target.questID
	table.sort(quests, function(a, b)
		if a.questID == b.questID then return false end
		-- La quest che stai seguendo sta sempre in cima.
		if a.questID == navQuest then return true end
		if b.questID == navQuest then return false end
		if ns.db.tracker.sortByDistance then
			local da, db = sortKey[a.questID], sortKey[b.questID]
			if da and db and da ~= db then return da < db end
			if da and not db then return true end
			if db and not da then return false end
		else
			if (a.zone or "") ~= (b.zone or "") then return (a.zone or "") < (b.zone or "") end
			if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
		end
		local ra, rb = previousRank[a.questID], previousRank[b.questID]
		if ra and rb and ra ~= rb then return ra < rb end
		if ra and not rb then return true end
		if rb and not ra then return false end
		return a.questID < b.questID
	end)
	wipe(previousRank)
	for i, q in ipairs(quests) do previousRank[q.questID] = i end
end

--------------------------------------------------------------------------------
-- Navigazione dalle righe
--------------------------------------------------------------------------------

-- Italiano preso da QuestIT (addon a parte, se installato): i testi restano
-- suoi, li leggiamo soltanto. nil = non tradotto, si mostra l'inglese.
local function italian(questID, field, english)
	local core = QuestIT and QuestIT.Core
	if not (core and core.QuestItalian and english and english ~= "") then return end
	local ok, text, status = pcall(core.QuestItalian, questID, field, english)
	if ok and type(text) == "string" and text ~= "" then return text, status == "changed" end
end

local function italianObjective(questID, english)
	local viewer = QuestIT and QuestIT.Viewer
	if not (viewer and viewer.QuestLineIT) then return english end
	local ok, text = pcall(viewer.QuestLineIT, english, questID, {})
	return ok and type(text) == "string" and text or english
end

-- Nomi e obiettivi nella lingua scelta col tasto della finestra dei dettagli.
-- I dati restano in inglese: si traduce solo quando si scrive a schermo.
function Tracker.Title(questID, english)
	if not questID or ns.db.questEnglish then return english end
	return italian(questID, "title", english) or english
end

function Tracker.Objective(questID, english)
	if ns.db.questEnglish then return english end
	return italianObjective(questID, english)
end

function Tracker.NavigateQuest(questID, silent)
	local q
	for _, item in ipairs(quests) do
		if item.questID == questID then q = item break end
	end
	local target = QS.NearestForQuest(questID)
	if not target then
		if not silent then
			local enabled = C_AddOns and C_AddOns.GetAddOnEnableState
				and Safe.Call(C_AddOns.GetAddOnEnableState, "Questie", UnitName("player"))
			if QS.HasQuestie() then
				ns.Print("per questa quest non ci sono posizioni nel database.")
			elseif C_AddOns and C_AddOns.DoesAddOnExist and Safe.Call(C_AddOns.DoesAddOnExist, "Questie") and enabled == 0 then
				ns.Print("Questie è installato ma disattivato per questo personaggio: attiva Questie e QuestieDB nella lista AddOns.")
			else
				ns.Print("installa Questie (con QuestieDB) per avere le posizioni degli obiettivi.")
			end
		end
		return false
	end
	local subtitle
	if target.turnIn then
		subtitle = target.name and ("Consegna a " .. target.name) or "Pronta da consegnare"
	else
		subtitle = target.name
	end
	return Nav.Set({
		mapID = target.mapID, x = target.x, y = target.y,
		title = q and q.title or (C_QuestLog.GetTitleForQuestID and Safe.Call(C_QuestLog.GetTitleForQuestID, questID)) or "Quest",
		subtitle = subtitle,
		source = "quest", questID = questID, turnIn = target.turnIn,
	})
end

function Tracker.NavigateObjective(questID, objectiveIndex)
	local target = QS.NearestForObjective(questID, objectiveIndex)
	if not target then return Tracker.NavigateQuest(questID) end
	local q
	for _, item in ipairs(quests) do
		if item.questID == questID then q = item break end
	end
	return Nav.Set({
		mapID = target.mapID, x = target.x, y = target.y,
		title = q and q.title or "Quest",
		subtitle = target.name,
		source = "quest", questID = questID, objectiveIndex = objectiveIndex,
	})
end

-- Su Forever aprire finestre di Blizzard dal codice di un add-on "sporca"
-- l'esecuzione e la finestra va in errore sui valori protetti: qui ci
-- limitiamo a selezionare la quest, il registro lo apri tu (tasto L).
local function openInQuestLog(questID)
	if C_QuestLog.SetSelectedQuest then Safe.Call(C_QuestLog.SetSelectedQuest, questID) end
	ns.Print("quest selezionata: apri il registro missioni (L) per vederla.")
end

--------------------------------------------------------------------------------
-- Tasto destro su una quest: menu (naviga, dettagli, obiettivi, condividi,
-- abbandona). I dettagli stanno in una finestra nostra: aprire il registro
-- di Blizzard dal codice di un add-on su Forever lo manda in errore.
--------------------------------------------------------------------------------

local function logIndex(questID)
	return C_QuestLog.GetLogIndexForQuestID and Safe.Call(C_QuestLog.GetLogIndexForQuestID, questID)
end

local function selectQuest(questID)
	if C_QuestLog.SetSelectedQuest then Safe.Call(C_QuestLog.SetSelectedQuest, questID) end
	local idx = logIndex(questID)
	if idx and SelectQuestLogEntry then pcall(SelectQuestLogEntry, idx) end
	return idx
end

local function findQuest(questID)
	for _, q in ipairs(quests) do
		if q.questID == questID then return q end
	end
end

-- Testo della quest: descrizione e "cosa fare" (il riassunto degli obiettivi).
local function questText(questID)
	local idx = selectQuest(questID)
	if not GetQuestLogQuestText then return end
	local ok, desc, objectives = pcall(GetQuestLogQuestText, idx)
	if ok then return desc, objectives end
end

local function shareQuest(questID)
	if not (IsInGroup and IsInGroup()) then
		ns.Print("per condividere una quest devi essere in gruppo.")
		return
	end
	if C_QuestLog.IsPushableQuest and not Safe.Call(C_QuestLog.IsPushableQuest, questID) then
		ns.Print("questa quest non si può condividere.")
		return
	end
	selectQuest(questID)
	if QuestLogPushQuest then pcall(QuestLogPushQuest) end
end

StaticPopupDialogs["AFO_ABANDON_QUEST"] = {
	text = "Abbandonare la quest \"%s\"?\nGli oggetti della quest andranno persi.",
	button1 = "Abbandona",
	button2 = "Annulla",
	OnAccept = function(_, questID)
		selectQuest(questID)
		if C_QuestLog.SetAbandonQuest then
			Safe.Call(C_QuestLog.SetAbandonQuest)
			Safe.Call(C_QuestLog.AbandonQuest)
		elseif SetAbandonQuest then
			pcall(SetAbandonQuest)
			pcall(AbandonQuest)
		end
		if Nav.IsQuest(questID) then Nav.Clear() end
		Tracker.Refresh()
	end,
	timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
}

-- Finestra dei dettagli.
local details

local function buildDetails()
	local f = CreateFrame("Frame", "AFOQuestDetails", UIParent)
	f:SetSize(400, 440)
	f:SetPoint("CENTER", -200, 40)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	Theme.Window(f, 26)
	tinsert(UISpecialFrames, "AFOQuestDetails")

	f.title = f:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(f.title, 14)
	f.title:SetPoint("TOPLEFT", 12, -7)
	f.title:SetPoint("RIGHT", -92, 0)
	f.title:SetJustifyH("LEFT")
	f.title:SetWordWrap(false)

	local close = CreateFrame("Button", nil, f)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -4, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(x, 14, "")
	x:SetPoint("CENTER")
	x:SetText("x")
	close:SetScript("OnClick", function() f:Hide() end)

	-- Italiano / inglese: compare solo se la quest ha una traduzione.
	local lang = CreateFrame("Button", nil, f)
	lang:SetSize(58, 18)
	lang:SetPoint("RIGHT", close, "LEFT", -4, 0)
	local lbg = lang:CreateTexture(nil, "BACKGROUND")
	lbg:SetAllPoints()
	lbg:SetColorTexture(1, 1, 1, 0.08)
	local lhl = lang:CreateTexture(nil, "HIGHLIGHT")
	lhl:SetAllPoints()
	lhl:SetColorTexture(1, 1, 1, 0.10)
	lang.label = lang:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(lang.label, 11, "")
	lang.label:SetPoint("CENTER")
	lang:SetScript("OnClick", function()
		ns.db.questEnglish = not ns.db.questEnglish or nil
		Tracker.ShowDetails(f.questID)
		Tracker.Render()
		if ns.Arrow then ns.Arrow.Refresh() end
	end)
	lang:Hide()
	f.lang = lang

	local sc = CreateFrame("ScrollFrame", nil, f)
	sc:SetPoint("TOPLEFT", 12, -34)
	sc:SetPoint("BOTTOMRIGHT", -12, 44)
	sc:EnableMouseWheel(true)
	sc:SetScript("OnMouseWheel", function(self, delta)
		local max = self:GetVerticalScrollRange()
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
	end)
	local body = CreateFrame("Frame", nil, sc)
	body:SetSize(376, 1)
	sc:SetScrollChild(body)
	f.scroll, f.body = sc, body

	f.text = body:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.text, 12, "")
	f.text:SetPoint("TOPLEFT", 0, 0)
	f.text:SetWidth(370)
	f.text:SetJustifyH("LEFT")
	f.text:SetJustifyV("TOP")
	f.text:SetSpacing(2)

	-- Link a Wowhead da copiare (Ctrl+C).
	local label = f:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(label, 11, "")
	local m = Theme.colors.muted
	label:SetTextColor(m[1], m[2], m[3])
	label:SetPoint("BOTTOMLEFT", 12, 16)
	label:SetText("Wowhead:")
	local link = CreateFrame("EditBox", nil, f)
	link:SetAutoFocus(false)
	link:SetHeight(20)
	link:SetPoint("LEFT", label, "RIGHT", 6, 0)
	link:SetPoint("RIGHT", f, "RIGHT", -12, 0)
	Theme.SetFont(link, 11, "")
	local bg = link:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.35)
	link:SetTextInsets(6, 6, 0, 0)
	link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	link:SetScript("OnTextChanged", function(self, user)
		if user and self.url then self:SetText(self.url) self:HighlightText() end
	end)
	f.link = link
	f:Hide()
	details = f
end

function Tracker.ShowDetails(questID)
	if not details then buildDetails() end
	local q = findQuest(questID)
	if not q then return end
	local desc, todo = questText(questID)
	local itDesc, oldDesc = italian(questID, "text", desc)
	local itTodo, oldTodo = italian(questID, "objectives", todo)
	local translated = (itDesc or itTodo) ~= nil
	local useIt = translated and not ns.db.questEnglish
	local title = q.title
	if useIt then
		desc, todo = itDesc or desc, itTodo or todo
		title = italian(questID, "title", q.title) or title
	end
	local H = Theme.Hex
	local head = H(Theme.colors.accent)
	local lines = {}
	local info = {}
	if q.level and q.level > 0 then info[#info + 1] = "Livello " .. q.level end
	if q.zone then info[#info + 1] = q.zone end
	if distances[questID] then info[#info + 1] = Theme.Distance(distances[questID]) end
	if #info > 0 then lines[#lines + 1] = H(Theme.colors.muted) .. table.concat(info, "  ·  ") .. "|r\n" end
	lines[#lines + 1] = head .. "Obiettivi|r"
	if q.complete then
		lines[#lines + 1] = H(Theme.colors.done) .. "Completa: torna a consegnarla.|r"
	elseif #q.objectives == 0 then
		lines[#lines + 1] = "-"
	else
		for _, o in ipairs(q.objectives) do
			local c = o.finished and Theme.colors.done or Theme.colors.text
			local text = useIt and italianObjective(questID, o.text) or o.text
			lines[#lines + 1] = H(c) .. "- " .. text .. "|r"
		end
	end
	if todo and todo ~= "" then
		lines[#lines + 1] = "\n" .. head .. "Cosa fare|r"
		lines[#lines + 1] = todo
	end
	if desc and desc ~= "" then
		lines[#lines + 1] = "\n" .. head .. "Descrizione|r"
		lines[#lines + 1] = H(Theme.colors.muted) .. desc .. "|r"
	end
	if useIt then
		if oldDesc or oldTodo then
			lines[#lines + 1] = "\n" .. H(Theme.colors.muted) .. "La quest è cambiata dopo la traduzione: controlla l'inglese.|r"
		end
		lines[#lines + 1] = "\n" .. H(Theme.colors.muted) .. "Traduzione italiana di QuestIT, con la comunità Discord di QuestIT. #italyforazeroth|r"
	end
	details.questID = questID
	details.lang.label:SetText(useIt and "English" or "Italiano")
	details.lang:SetShown(translated)
	details.title:SetText(title)
	details.text:SetText(table.concat(lines, "\n"))
	details.body:SetHeight(math.ceil(details.text:GetStringHeight()) + 8)
	details.scroll:SetVerticalScroll(0)
	local url = "https://www.wowhead.com/classic/quest=" .. questID
	details.link.url = url
	details.link:SetText(url)
	details.link:SetCursorPosition(0)
	details:Show()
end

-- Il menu.
local qmenu, qmenuRows = nil, {}

local function buildQuestMenu()
	qmenu = CreateFrame("Frame", "AFOQuestMenu", UIParent)
	qmenu:SetFrameStrata("DIALOG")
	qmenu:SetClampedToScreen(true)
	qmenu:EnableMouse(true)
	Theme.Panel(qmenu, { 0.05, 0.06, 0.08, 0.97 })
	tinsert(UISpecialFrames, "AFOQuestMenu")
	qmenu.title = Theme.Text(qmenu, 12, Theme.colors.text)
	Theme.SetFont(qmenu.title, 12, "", true)
	qmenu.title:SetPoint("TOPLEFT", 10, -8)
	qmenu.title:SetPoint("RIGHT", -10, 0)
	qmenu.title:SetJustifyH("LEFT")
	qmenu.title:SetWordWrap(false)
	-- Chiude quando clicchi altrove.
	qmenu:SetScript("OnUpdate", function(self)
		if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and not self:IsMouseOver()
			and GetTime() > (self.openedAt or 0) + 0.2 then
			self:Hide()
		end
	end)
end

local function menuRow(i)
	local row = qmenuRows[i]
	if row then return row end
	row = CreateFrame("Button", nil, qmenu)
	row:SetHeight(20)
	local hl = row:CreateTexture(nil, "BACKGROUND")
	hl:SetTexture(Theme.white)
	hl:SetVertexColor(1, 1, 1, 0.07)
	hl:SetAllPoints()
	hl:Hide()
	row.text = Theme.Text(row, 12)
	row.text:SetPoint("LEFT", 10, 0)
	row:SetScript("OnEnter", function() hl:Show() end)
	row:SetScript("OnLeave", function() hl:Hide() end)
	row:SetScript("OnClick", function(self)
		qmenu:Hide()
		if self.fn then self.fn() end
	end)
	qmenuRows[i] = row
	return row
end

function Tracker.QuestMenu(questID, anchor)
	local q = findQuest(questID)
	if not q then return end
	if not qmenu then buildQuestMenu() end
	if qmenu:IsShown() and qmenu.questID == questID then qmenu:Hide() return end
	qmenu.questID = questID
	qmenu.title:SetText(Tracker.Title(questID, q.title))
	local navigating = Nav.IsQuest(questID)
	local grouped = IsInGroup and IsInGroup()
	local items = {
		{ navigating and "Spegni la freccia" or "Portami qui (freccia)", function()
			if navigating then Nav.Clear() else Tracker.NavigateQuest(questID) end
		end },
		{ "Dettagli: cosa fare", function() Tracker.ShowDetails(questID) end },
		{ ns.char.collapsed[questID] and "Mostra gli obiettivi" or "Nascondi gli obiettivi", function()
			ns.char.collapsed[questID] = not ns.char.collapsed[questID] or nil
			Tracker.Render()
		end },
		{ "Condividi con il gruppo", function() shareQuest(questID) end, not grouped },
		{ "Abbandona la quest", function()
			StaticPopup_Show("AFO_ABANDON_QUEST", Tracker.Title(questID, q.title), nil, questID)
		end, false, Theme.colors.failed },
	}
	local y = 28
	for i, it in ipairs(items) do
		local row = menuRow(i)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 4, -y)
		row:SetPoint("RIGHT", qmenu, "RIGHT", -4, 0)
		row.text:SetText(it[1])
		local c = it[3] and Theme.colors.muted or it[4] or Theme.colors.text
		row.text:SetTextColor(c[1], c[2], c[3])
		row.fn = (not it[3]) and it[2] or nil
		row:Show()
		y = y + 20
	end
	for i = #items + 1, #qmenuRows do qmenuRows[i]:Hide() end
	qmenu:SetSize(220, y + 6)
	qmenu:ClearAllPoints()
	if anchor then
		qmenu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
	else
		local s = UIParent:GetEffectiveScale()
		local cx, cy = GetCursorPosition()
		qmenu:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", cx / s, cy / s)
	end
	qmenu.openedAt = GetTime()
	qmenu:Show()
end

--------------------------------------------------------------------------------
-- Righe
--------------------------------------------------------------------------------

local function rowOnEnter(self)
	self.hover:Show()
	if self.kind == "quest" then
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(Tracker.Title(self.data.questID, self.data.title), 1, 1, 1)
		if self.data.zone then GameTooltip:AddLine(self.data.zone, 0.7, 0.7, 0.7) end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Click: navigazione GPS", 0.35, 0.82, 1)
		GameTooltip:AddLine("Tasto destro: menu (dettagli, condividi, abbandona...)", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Shift + click: seleziona nel registro missioni", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end
end

local function rowOnLeave(self)
	self.hover:Hide()
	GameTooltip:Hide()
end

local function rowOnClick(self, button)
	-- Appena trascinata per spostare la lista: niente click.
	if self.dragged then self.dragged = nil return end
	-- Se tra pressione e rilascio il mouse si è mosso è uno spostamento, non un click.
	if self.downX then
		local x, y = GetCursorPosition()
		local moved = math.abs(x - self.downX) + math.abs(y - self.downY)
		self.downX, self.downY = nil, nil
		if moved > 8 then return end
	end
	local d = self.data
	if self.kind == "quest" then
		if button == "RightButton" then
			Tracker.QuestMenu(d.questID, self)
		elseif IsShiftKeyDown() then
			openInQuestLog(d.questID)
		elseif Nav.IsQuest(d.questID) and not Nav.target.objectiveIndex then
			Nav.Clear()
		else
			Tracker.NavigateQuest(d.questID)
		end
	elseif self.kind == "objective" then
		if button == "RightButton" then Tracker.QuestMenu(d.questID, self) return end
		if Nav.IsQuest(d.questID) and Nav.target.objectiveIndex == d.index then
			Nav.Clear()
		else
			Tracker.NavigateObjective(d.questID, d.index)
		end
	end
end

local function createRow()
	local row = CreateFrame("Button", nil, content)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", rowOnEnter)
	row:SetScript("OnLeave", rowOnLeave)
	row:SetScript("OnClick", rowOnClick)
	-- Shift + trascina su una missione sposta tutta la lista, come dal titolo.
	row:HookScript("OnMouseDown", function(self)
		self.downX, self.downY = GetCursorPosition()
	end)
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", function(self)
		if not ns.db.locked or IsShiftKeyDown() then
			self.dragged = true
			frame:StartMoving()
		end
	end)
	row:SetScript("OnDragStop", function(self)
		if not self.dragged then return end
		frame:StopMovingOrSizing()
		ns.db.tracker.point = ns.SavePoint(frame)
		-- Il click arriva subito dopo: lo scarta rowOnClick, poi si torna normali.
		C_Timer.After(0.1, function() self.dragged = nil end)
	end)

	local hover = row:CreateTexture(nil, "BACKGROUND")
	hover:SetTexture(Theme.white)
	local h = Theme.colors.bgHover
	hover:SetVertexColor(h[1], h[2], h[3], h[4])
	hover:SetAllPoints()
	hover:Hide()
	row.hover = hover

	local marker = row:CreateTexture(nil, "ARTWORK")
	marker:SetTexture(Theme.white)
	local a = Theme.colors.accent
	marker:SetVertexColor(a[1], a[2], a[3], 1)
	marker:SetWidth(2)
	marker:SetPoint("TOPLEFT", 0, 0)
	marker:SetPoint("BOTTOMLEFT", 0, 0)
	marker:Hide()
	row.marker = marker

	row.text = Theme.Text(row, 12)
	row.right = Theme.Text(row, 11, Theme.colors.muted)
	row.right:SetJustifyH("RIGHT")
	row.right:SetWordWrap(false)
	return row
end

local function getRow()
	usedRows = usedRows + 1
	local row = rows[usedRows]
	if not row then
		row = createRow()
		rows[usedRows] = row
	end
	row:Show()
	return row
end

local function questRow(q, y, width)
	local row = getRow()
	row.kind, row.data = "quest", q
	local navigating = Nav.IsQuest(q.questID)
	row.marker:SetShown(navigating)

	local color = q.failed and Theme.colors.failed or Theme.QuestLevelColor(q.level)
	row.text:SetFont(Theme.fontBold, 12, "")
	row.text:SetTextColor(color[1], color[2], color[3], 1)
	-- ! da fare, ? pronta da consegnare (come sopra la testa dei PNG).
	local mark
	if q.failed then mark = "|cffff5050x|r "
	elseif q.complete then mark = "|cffffd100?|r "
	else mark = "|cffffd100!|r " end
	local prefix = (q.level and q.level > 0) and ("[" .. q.level .. "] ") or ""
	row.text:SetText(mark .. prefix .. Tracker.Title(q.questID, q.title))
	row.text:SetWordWrap(false)

	local right
	if q.failed then
		right = Theme.Hex(Theme.colors.failed) .. "Fallita|r"
	elseif q.complete then
		right = Theme.Hex(Theme.colors.done) .. "Completa|r"
	elseif distances[q.questID] then
		right = Theme.Distance(distances[q.questID])
	else
		right = ""
	end
	row.right:SetText(right)

	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	row:SetSize(width, QUEST_HEIGHT)
	row.right:ClearAllPoints()
	row.right:SetPoint("RIGHT", row, "RIGHT", -PAD, 0)
	row.text:ClearAllPoints()
	row.text:SetPoint("LEFT", row, "LEFT", PAD, 0)
	row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
	return QUEST_HEIGHT
end

local function objectiveRow(q, o, y, width, textOverride)
	local row = getRow()
	row.kind, row.data = "objective", { questID = q.questID, index = o and o.index }
	local active = Nav.IsQuest(q.questID) and o and Nav.target.objectiveIndex == o.index
	row.marker:SetShown(active)

	local c = (o and o.finished) and Theme.colors.done or Theme.colors.muted
	if textOverride then c = Theme.colors.done end
	row.text:SetFont(Theme.font, 11, "")
	row.text:SetTextColor(c[1], c[2], c[3], 1)
	row.text:SetWordWrap(true)
	row.text:SetText(textOverride or ("- " .. Tracker.Objective(q.questID, o.text)))
	row.right:SetText("")

	local textWidth = width - PAD - INDENT - PAD
	row.text:ClearAllPoints()
	row.text:SetPoint("TOPLEFT", row, "TOPLEFT", PAD + INDENT, -2)
	row.text:SetWidth(textWidth)
	local h = math.ceil(row.text:GetStringHeight()) + 4
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	row:SetSize(width, h)
	return h
end

--------------------------------------------------------------------------------
-- Disegno
--------------------------------------------------------------------------------

-- Rettangolo di un frame in pixel dello schermo (i frame hanno scale diverse).
local function screenRect(f)
	if not (f and f.IsVisible and f:IsVisible() and f.GetRect) then return end
	if f.GetEffectiveAlpha and (Safe.Value(f:GetEffectiveAlpha()) or 1) < 0.05 then return end
	local l, b, w, h = f:GetRect()
	if not (Safe.Numbers(l, b, w, h)) then return end
	local s = f:GetEffectiveScale()
	return l * s, b * s, (l + w) * s, (b + h) * s
end

-- Frame di Blizzard che il tracker non deve coprire (barre laterali, menu,
-- borse). Se uno sta sotto il tracker, il tracker si accorcia.
local OBSTACLES = {
	"MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
	"MicroMenuContainer", "MicroMenu", "BagsBar", "MicroButtonAndBagsBar",
	"AFOActionBar1", "AFOActionBar2", "AFOActionBar3", "AFOActionBar4", "AFOActionBar5",
	"AFOActionBar6", "AFOActionBar7", "AFOActionBar8", "AFOMicroMenu", "AFOInfoPanel",
	"AFOHolderBuffs", "AFOHolderDebuffs", "AFOConsole",
}

local function spaceBelow()
	local l, _, r, t = screenRect(frame)
	if not l then return end
	local limit
	for _, name in ipairs(OBSTACLES) do
		local ol, _, or_, ot = screenRect(_G[name])
		if ol and ol < r and or_ > l and ot < t then
			limit = math.max(limit or 0, ot)
		end
	end
	if not limit then return end
	return (t - limit - 8) / frame:GetEffectiveScale()
end

-- Fine di ogni riga del tracker: se la lista non ci sta, il riquadro si
-- ferma alla fine di una riga intera invece di tagliarne una a metà.
local rowEnds = {}

local function applyHeight(contentHeight)
	local maxH = ns.db.tracker.maxHeight or 520
	local room = spaceBelow()
	if room and room > HEADER_HEIGHT + 40 then maxH = math.min(maxH, room) end
	local h = math.min(contentHeight, maxH - HEADER_HEIGHT - (BOTTOM_PAD - 4))
	if h < contentHeight then
		local best
		for _, e in ipairs(rowEnds) do
			if e <= h and (not best or e > best) then best = e end
		end
		if best and best > 40 then h = best end
	end
	scroll:SetHeight(math.max(h, 1))
	frame:SetHeight(HEADER_HEIGHT + h + (h > 0 and BOTTOM_PAD or 0))
	local needsScroll = contentHeight > h + 1
	scroll:EnableMouseWheel(needsScroll)
	if not needsScroll then scroll:SetVerticalScroll(0) end
end

function Tracker.Render()
	if not frame then return end
	usedRows = 0
	local width = ns.db.tracker.width or 280
	frame:SetWidth(width)
	content:SetWidth(width)

	local total = #quests
	local done = 0
	for _, q in ipairs(quests) do if q.complete then done = done + 1 end end
	headerCount:SetText(total > 0 and (done .. "/" .. total) or "")

	local y = 4
	wipe(rowEnds)
	if not ns.char.trackerCollapsed then
		if total == 0 then
			local row = getRow()
			row.kind, row.data = "empty", nil
			row.marker:Hide()
			row.text:SetFont(Theme.font, 11, "")
			local m = Theme.colors.muted
			row.text:SetTextColor(m[1], m[2], m[3], 1)
			row.text:SetText("Nessuna quest nel registro.")
			row.right:SetText("")
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
			row:SetSize(width, QUEST_HEIGHT)
			row.text:ClearAllPoints()
			row.text:SetPoint("LEFT", row, "LEFT", PAD, 0)
			y = y + QUEST_HEIGHT
		end
		for _, q in ipairs(quests) do
			y = y + questRow(q, y, width)
			rowEnds[#rowEnds + 1] = y
			if not ns.char.collapsed[q.questID] then
				if q.complete then
					y = y + objectiveRow(q, nil, y, width, "- Torna a consegnarla")
					rowEnds[#rowEnds + 1] = y
				else
					for _, o in ipairs(q.objectives) do
						y = y + objectiveRow(q, o, y, width)
						rowEnds[#rowEnds + 1] = y
					end
				end
			end
			y = y + 4
		end
	end

	for i = usedRows + 1, #rows do rows[i]:Hide() end
	content:SetHeight(math.max(y, 1))
	applyHeight(ns.char.trackerCollapsed and 0 or y)
	collapseButton.text:SetText(ns.char.trackerCollapsed and "+" or "-")
end

-- Ricostruisce i dati (con un piccolo ritardo per raggruppare gli eventi).
local refreshPending = false
function Tracker.Refresh()
	if refreshPending then return end
	refreshPending = true
	C_Timer.After(0.15, function()
		refreshPending = false
		quests = collectQuests()
		refreshDistances()
		sortQuests()
		Tracker.Render()
		Tracker.FollowNavigatedQuest()
	end)
end

--------------------------------------------------------------------------------
-- La freccia segue la quest: quando avanzi o completi un obiettivo punta al
-- successivo; quando la consegni si spegne.
--------------------------------------------------------------------------------

local function sameSpot(a, b)
	return a and b and a.mapID == b.mapID and math.abs(a.x - b.x) < 0.001 and math.abs(a.y - b.y) < 0.001
end

function Tracker.FollowNavigatedQuest()
	local t = Nav.target
	if not (t and t.source == "quest") then return end
	local q
	for _, item in ipairs(quests) do
		if item.questID == t.questID then q = item break end
	end
	if not q then
		-- Durante i caricamenti il registro può risultare vuoto per un attimo:
		-- spegniamo solo se il gioco conferma che la quest non c'è più.
		local stillOn
		if C_QuestLog.IsOnQuest then
			stillOn = Safe.Call(C_QuestLog.IsOnQuest, t.questID)
		else
			stillOn = Safe.Call(C_QuestLog.GetLogIndexForQuestID, t.questID) ~= nil
		end
		if not stillOn and #quests > 0 then
			Nav.Clear()
			ns.Print("quest consegnata o rimossa: freccia spenta.")
		end
		return
	end
	if t.objectiveIndex then
		for _, o in ipairs(q.objectives) do
			if o.index == t.objectiveIndex and o.finished then
				Tracker.NavigateQuest(q.questID, true)
				return
			end
		end
		return
	end
	local fresh = QS.NearestForQuest(q.questID)
	if not fresh then return end
	-- Cambia punto se la quest è passata alla consegna, o se c'è un punto
	-- nettamente più vicino (evita che la freccia salti di continuo).
	if (fresh.turnIn and not t.turnIn) then
		Tracker.NavigateQuest(q.questID, true)
	elseif not sameSpot(fresh, t) then
		local status, current = Nav.Solve()
		local better = QS.Distance(q.questID)
		if status == "ok" and current and better and better < current - 40 then
			Tracker.NavigateQuest(q.questID, true)
		end
	end
end

--------------------------------------------------------------------------------
-- Tracker di Blizzard: lo nascondiamo per non averne due. Se il frame è
-- protetto durante il combattimento aspettiamo la fine (come fa Questie).
--------------------------------------------------------------------------------

local blizzardHooked = false

local function hideBlizzardTracker()
	if not ns.db.tracker.hideBlizzard then return end
	local f = ObjectiveTrackerFrame
	if not f then return end
	if InCombatLockdown() and f:IsProtected() then
		ns.AfterCombat(hideBlizzardTracker)
		return
	end
	if f:IsShown() then f:Hide() end
	if not blizzardHooked then
		blizzardHooked = true
		f:HookScript("OnShow", function()
			if ns.db.tracker.hideBlizzard then hideBlizzardTracker() end
		end)
	end
end

--------------------------------------------------------------------------------
-- Costruzione
--------------------------------------------------------------------------------

local function build()
	if Theme.style == "oro" then PAD, BOTTOM_PAD, HEADER_HEIGHT = 14, 12, 30 end
	frame = CreateFrame("Frame", "AFOTrackerFrame", UIParent)
	frame:SetWidth(ns.db.tracker.width or 280)
	frame:SetHeight(HEADER_HEIGHT)
	frame:SetFrameStrata("LOW")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	Theme.Panel(frame)
	ns.RestorePoint(frame, ns.db.tracker.point, { "TOPRIGHT", UIParent, "TOPRIGHT", -70, -230 })

	local header = CreateFrame("Button", nil, frame)
	header:SetPoint("TOPLEFT")
	header:SetPoint("TOPRIGHT")
	header:SetHeight(HEADER_HEIGHT)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function()
		if not ns.db.locked or IsShiftKeyDown() then frame:StartMoving() end
	end)
	header:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		ns.db.tracker.point = ns.SavePoint(frame)
	end)

	local accent = header:CreateTexture(nil, "ARTWORK")
	accent:SetTexture(Theme.white)
	local a = Theme.colors.accent
	accent:SetVertexColor(a[1], a[2], a[3], 1)
	accent:SetHeight(2)
	accent:SetPoint("BOTTOMLEFT", PAD, 0)
	accent:SetWidth(28)
	if Theme.WowHeader(header) then accent:Hide() end

	headerTitle = Theme.Text(header, 13, Theme.colors.text)
	Theme.TitleFont(headerTitle, 15)
	headerTitle:SetPoint("LEFT", PAD, 0)
	headerTitle:SetText("Missioni")

	collapseButton = CreateFrame("Button", nil, header)
	collapseButton:SetSize(20, 20)
	collapseButton:SetPoint("RIGHT", -(PAD - 4), 0)
	collapseButton.text = Theme.Text(collapseButton, 16, Theme.colors.muted)
	collapseButton.text:SetPoint("CENTER", 0, 1)
	collapseButton:SetScript("OnClick", function()
		ns.char.trackerCollapsed = not ns.char.trackerCollapsed
		Tracker.Render()
	end)

	-- Pulsanti piccoli nell'intestazione: Trova e Opzioni.
	local function iconButton(anchorTo, texture, tip, onClick)
		local b = CreateFrame("Button", nil, header)
		b:SetSize(18, 18)
		b:SetPoint("RIGHT", anchorTo, "LEFT", -2, 0)
		local t = b:CreateTexture(nil, "ARTWORK")
		t:SetAllPoints()
		t:SetTexture(texture)
		t:SetVertexColor(0.75, 0.78, 0.82)
		b:SetScript("OnEnter", function(self)
			t:SetVertexColor(1, 1, 1)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:AddLine(tip, 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function()
			t:SetVertexColor(0.75, 0.78, 0.82)
			GameTooltip:Hide()
		end)
		b:SetScript("OnClick", onClick)
		return b
	end
	local ICON = ns.mediaPath .. "Icons\\"
	local optionsButton = iconButton(collapseButton, ICON .. "menu.tga", "Opzioni di All For One",
		function() if ns.ToggleOptions then ns.ToggleOptions() end end)
	local findButton = iconButton(optionsButton, ICON .. "lfg.tga",
		"Trova il più vicino: locanda, banca, volo, riparazioni...",
		function(self) if ns.Finder then ns.Finder.ToggleMenu(frame) end end)
	-- Guida: cosa fare adesso.
	findButton = iconButton(findButton, ICON .. "map.tga",
		"Guida: quest da consegnare e da prendere qui vicino",
		function() if ns.Guide then ns.Guide.Toggle() end end)

	headerCount = Theme.Text(header, 11, Theme.colors.muted)
	headerCount:SetPoint("RIGHT", findButton, "LEFT", -6, 0)

	scroll = CreateFrame("ScrollFrame", nil, frame)
	scroll:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
	scroll:SetPoint("TOPRIGHT", 0, -HEADER_HEIGHT)
	scroll:SetHeight(1)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = self:GetVerticalScrollRange()
		local value = math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40))
		self:SetVerticalScroll(value)
	end)

	content = CreateFrame("Frame", nil, scroll)
	content:SetSize(ns.db.tracker.width or 280, 1)
	scroll:SetScrollChild(content)
	ns.RegisterMover(header, "Quest tracker (trascina qui)")
end

--------------------------------------------------------------------------------
-- Avvio ed eventi
--------------------------------------------------------------------------------

local function resumeNavigation()
	local pending = Nav.pendingQuest
	if not pending then return end
	Nav.pendingQuest = nil
	for _, q in ipairs(quests) do
		if q.questID == pending.questID then
			if pending.objectiveIndex then
				Tracker.NavigateObjective(pending.questID, pending.objectiveIndex)
			else
				Tracker.NavigateQuest(pending.questID, true)
			end
			return
		end
	end
end

ns.OnInit(build)

ns.OnLogin(function()
	hideBlizzardTracker()
	Tracker.Refresh()

	if QS.HasQuestie() then
		QS.WhenReady(function()
			Tracker.Refresh()
			C_Timer.After(0.5, resumeNavigation)
			-- Due tracker uguali confondono: suggeriamo di spegnere quello di Questie.
			local profile = Questie.db and Questie.db.profile
			if profile and profile.trackerEnabled and not ns.db.integration.hideQuestieTracker and not ns.char.questieTrackerHintShown then
				ns.char.questieTrackerHintShown = true
				ns.Print("anche il tracker di Questie è attivo. Se vuoi solo quello di All For One, spegnilo da /questie, sezione Tracker.")
			end
		end)
		if Questie.API and Questie.API.RegisterForQuestUpdates then
			pcall(Questie.API.RegisterForQuestUpdates, function() Tracker.Refresh() end)
		end
	else
		C_Timer.After(3, resumeNavigation)
		if C_AddOns and C_AddOns.DoesAddOnExist and Safe.Call(C_AddOns.DoesAddOnExist, "Questie") then
			C_Timer.After(5, function()
				ns.Print("Questie è installato ma spento per questo personaggio. Senza Questie la freccia non sa dove sono gli obiettivi: attiva Questie e QuestieDB nella lista AddOns.")
			end)
		end
	end

	-- Le distanze cambiano mentre cammini: le aggiorniamo ogni 3 secondi.
	local ticks = 0
	C_Timer.NewTicker(3, function()
		if not frame or not frame:IsShown() or ns.char.trackerCollapsed then return end
		if InCombatLockdown() then return end
		refreshDistances()
		ticks = ticks + 1
		if ticks % 2 == 0 then sortQuests() end
		Tracker.Render()
		Tracker.FollowNavigatedQuest()
	end)
end)

ns.On("QUEST_LOG_UPDATE", function() Tracker.Refresh() end)
ns.On("QUEST_ACCEPTED", function() Tracker.Refresh() end)
ns.On("QUEST_REMOVED", function() Tracker.Refresh() end)
ns.On("QUEST_TURNED_IN", function() Tracker.Refresh() end)
ns.On("ZONE_CHANGED_NEW_AREA", function() Tracker.Refresh() end)
ns.On("PLAYER_ENTERING_WORLD", function()
	Tracker.Refresh()
	C_Timer.After(1, hideBlizzardTracker)
end)

ns.Listen("NAV_CHANGED", function()
	sortQuests()
	Tracker.Render()
end)

ns.Listen("POSITIONS_RESET", function()
	if frame then ns.RestorePoint(frame, nil, { "TOPRIGHT", UIParent, "TOPRIGHT", -70, -230 }) end
end)

ns.Command("tracker", "mostra o nasconde il tracker", function()
	if not frame then return end
	frame:SetShown(not frame:IsShown())
end)

ns.Command("sort", "ordina per distanza o per zona", function()
	ns.db.tracker.sortByDistance = not ns.db.tracker.sortByDistance
	ns.Print(ns.db.tracker.sortByDistance and "ordine: dalla più vicina." or "ordine: per zona e livello.")
	sortQuests()
	Tracker.Render()
end)

ns.Command("blizzard", "mostra o nasconde il tracker di Blizzard", function()
	ns.db.tracker.hideBlizzard = not ns.db.tracker.hideBlizzard
	if ns.db.tracker.hideBlizzard then
		hideBlizzardTracker()
		ns.Print("tracker di Blizzard nascosto.")
	else
		ns.AfterCombat(function() if ObjectiveTrackerFrame then ObjectiveTrackerFrame:Show() end end)
		ns.Print("tracker di Blizzard di nuovo visibile.")
	end
end)

--------------------------------------------------------------------------------
-- Reagenti delle professioni (SkillUp Forever e gli altri add-on "Forever"):
--   la loro colonna (ForeverTrackerCompanion) resta al suo posto ma invisibile
--   e muta al mouse; noi ne leggiamo i testi e li ridisegniamo in un pannello
--   identico alla lista Missioni, appeso sotto di essa. Click e tooltip
--   vengono girati alle righe originali, così waypoint e menu funzionano.
--------------------------------------------------------------------------------

do
	local COMPANION = "ForeverTrackerCompanion"
	local panel, title, collapse
	local pRows, pUsed = {}, 0
	local lastSig

	local function enabled()
		return ns.db.tracker and ns.db.tracker.skinOthers ~= false
	end

	-- Le sezioni dentro la loro colonna (figli o nipoti con blocchi).
	local function companionModules(host)
		local list = {}
		local function scan(f, depth)
			for _, c in ipairs({ f:GetChildren() }) do
				if type(c.usedBlocks) == "table" and c.Header then
					list[#list + 1] = c
				elseif depth < 2 then
					scan(c, depth + 1)
				end
			end
		end
		scan(host, 0)
		table.sort(list, function(a, b) return (a.uiOrder or 0) < (b.uiOrder or 0) end)
		return list
	end

	local function top(f)
		local t = f and f.GetTop and f:GetTop()
		return type(t) == "number" and t or 0
	end

	local function isDone(fs)
		local r, g, b = fs:GetTextColor()
		return type(g) == "number" and g > r + 0.2 and g > b + 0.2
	end

	local function collect(host)
		local entries = {}
		for _, m in ipairs(companionModules(host)) do
			if m:IsShown() then
				local blocks = {}
				for _, group in pairs(m.usedBlocks) do
					if type(group) == "table" then
						for _, block in pairs(group) do
							if type(block) == "table" and block.HeaderText and block.IsShown and block:IsShown() then
								blocks[#blocks + 1] = block
							end
						end
					end
				end
				table.sort(blocks, function(a, b) return top(a) > top(b) end)
				for _, block in ipairs(blocks) do
					local e = { title = block.HeaderText:GetText() or "", block = block, module = m, lines = {} }
					local lines = {}
					for _, line in pairs(block.usedLines or {}) do
						if type(line) == "table" and line.Text and line:IsShown() then lines[#lines + 1] = line end
					end
					table.sort(lines, function(a, b) return top(a) > top(b) end)
					for _, line in ipairs(lines) do
						local t = line.Text:GetText()
						if t and t ~= "" then
							e.lines[#e.lines + 1] = { text = t, done = isDone(line.Text), line = line }
						end
					end
					entries[#entries + 1] = e
				end
			end
		end
		return entries
	end

	-- La loro colonna: invisibile e senza mouse (niente zone cliccabili fantasma).
	local function mute(f)
		if f.IsProtected and f:IsProtected() then return end
		if f.EnableMouse then pcall(f.EnableMouse, f, false) end
		if f.EnableMouseWheel then pcall(f.EnableMouseWheel, f, false) end
		for _, c in ipairs({ f:GetChildren() }) do mute(c) end
	end

	-- Inoltra un evento alla riga originale; il tooltip si sposta accanto alla nostra.
	local function forwardEnter(self)
		self.hover:Show()
		local src = self.src
		local fn = src and src:GetScript("OnEnter")
		if fn then
			pcall(fn, src)
			if GameTooltip:IsShown() and GameTooltip:GetOwner() == src then
				GameTooltip:ClearAllPoints()
				GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -6, 0)
			end
		end
	end

	local function forwardLeave(self)
		self.hover:Hide()
		local src = self.src
		local fn = src and src:GetScript("OnLeave")
		if fn then pcall(fn, src) else GameTooltip:Hide() end
	end

	local function forwardClick(self, button)
		if self.dragged then self.dragged = nil return end
		local src = self.src
		if not src then return end
		if self.kind == "line" then
			local fn = src:GetScript("OnMouseUp")
			if fn then pcall(fn, src, button) end
		else
			local api, m = _G.ForeverTrackerHost, self.module
			local handled = api and api.HandleBlockHeaderClick and api.HandleBlockHeaderClick(m, src, button)
			if not handled then
				local fn = src:GetScript("OnMouseUp")
				if fn then pcall(fn, src, button)
				elseif m and m.OnBlockHeaderClick then pcall(m.OnBlockHeaderClick, m, src, button) end
			end
		end
	end

	-- Trascinare il pannello sposta la lista Missioni (sono un blocco solo).
	local function dragStart(self)
		local tr = AFOTrackerFrame
		if tr and (not ns.db.locked or IsShiftKeyDown()) then
			self.dragged = true
			tr:StartMoving()
		end
	end

	local function dragStop(self)
		local tr = AFOTrackerFrame
		if not (tr and self.dragged) then return end
		tr:StopMovingOrSizing()
		ns.db.tracker.point = ns.SavePoint(tr)
		C_Timer.After(0.1, function() self.dragged = nil end)
	end

	local function getRow()
		pUsed = pUsed + 1
		local row = pRows[pUsed]
		if not row then
			row = CreateFrame("Button", nil, panel)
			row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			row:SetScript("OnEnter", forwardEnter)
			row:SetScript("OnLeave", forwardLeave)
			row:SetScript("OnClick", forwardClick)
			row:RegisterForDrag("LeftButton")
			row:SetScript("OnDragStart", dragStart)
			row:SetScript("OnDragStop", dragStop)
			local hover = row:CreateTexture(nil, "BACKGROUND")
			hover:SetTexture(Theme.white)
			local h = Theme.colors.bgHover
			hover:SetVertexColor(h[1], h[2], h[3], h[4])
			hover:SetAllPoints()
			hover:Hide()
			row.hover = hover
			row.text = Theme.Text(row, 12)
			pRows[pUsed] = row
		end
		row:Show()
		return row
	end

	local function render(entries)
		pUsed = 0
		local width = ns.db.tracker.width or 280
		panel:SetWidth(width)
		local y = HEADER_HEIGHT + 4
		if not ns.char.reagentsCollapsed then
			for _, e in ipairs(entries) do
				local row = getRow()
				row.kind, row.src, row.module = "block", e.block, e.module
				row.text:SetFont(Theme.fontBold, 12, "")
				local c = Theme.colors.text
				row.text:SetTextColor(c[1], c[2], c[3], 1)
				row.text:SetWordWrap(false)
				row.text:SetText(e.title)
				row.text:ClearAllPoints()
				row.text:SetPoint("LEFT", row, "LEFT", PAD, 0)
				row.text:SetPoint("RIGHT", row, "RIGHT", -PAD, 0)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -y)
				row:SetSize(width, QUEST_HEIGHT)
				y = y + QUEST_HEIGHT
				for _, l in ipairs(e.lines) do
					local r = getRow()
					r.kind, r.src, r.module = "line", l.line, e.module
					local lc = l.done and Theme.colors.done or Theme.colors.muted
					r.text:SetFont(Theme.font, 11, "")
					r.text:SetTextColor(lc[1], lc[2], lc[3], 1)
					r.text:SetWordWrap(true)
					r.text:SetText("- " .. l.text)
					r.text:ClearAllPoints()
					r.text:SetPoint("TOPLEFT", r, "TOPLEFT", PAD + INDENT, -2)
					r.text:SetWidth(width - PAD - INDENT - PAD)
					local h = math.ceil(r.text:GetStringHeight()) + 4
					r:ClearAllPoints()
					r:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -y)
					r:SetSize(width, h)
					y = y + h
				end
				y = y + 4
			end
		else
			y = HEADER_HEIGHT
		end
		for i = pUsed + 1, #pRows do pRows[i]:Hide() end
		if y > HEADER_HEIGHT then y = y + BOTTOM_PAD - 4 end
		panel:SetHeight(y)
		collapse.text:SetText(ns.char.reagentsCollapsed and "+" or "-")
	end

	local function build()
		if Theme.style == "oro" then PAD, BOTTOM_PAD, HEADER_HEIGHT = 14, 12, 30 end
		panel = CreateFrame("Frame", "AFOReagentsFrame", UIParent)
		panel:SetFrameStrata("LOW")
		panel:SetHeight(HEADER_HEIGHT)
		Theme.Panel(panel)
		panel:Hide()

		local header = CreateFrame("Button", nil, panel)
		header:SetPoint("TOPLEFT")
		header:SetPoint("TOPRIGHT")
		header:SetHeight(HEADER_HEIGHT)
		header:RegisterForDrag("LeftButton")
		header:SetScript("OnDragStart", dragStart)
		header:SetScript("OnDragStop", dragStop)

		local accent = header:CreateTexture(nil, "ARTWORK")
		accent:SetTexture(Theme.white)
		local a = Theme.colors.accent
		accent:SetVertexColor(a[1], a[2], a[3], 1)
		accent:SetHeight(2)
		accent:SetPoint("BOTTOMLEFT", PAD, 0)
		accent:SetWidth(28)
		if Theme.WowHeader(header) then accent:Hide() end

		title = Theme.Text(header, 13, Theme.colors.text)
		Theme.TitleFont(title, 15)
		title:SetPoint("LEFT", PAD, 0)
		title:SetText("Reagenti")

		collapse = CreateFrame("Button", nil, header)
		collapse:SetSize(20, 20)
		collapse:SetPoint("RIGHT", -(PAD - 4), 0)
		collapse.text = Theme.Text(collapse, 16, Theme.colors.muted)
		collapse.text:SetPoint("CENTER", 0, 1)
		collapse:SetScript("OnClick", function()
			ns.char.reagentsCollapsed = not ns.char.reagentsCollapsed or nil
			lastSig = nil
		end)

		ns.dimExtra = ns.dimExtra or {}
		ns.dimExtra[#ns.dimExtra + 1] = { frame = panel, hit = panel }
	end

	local function update()
		local host = _G[COMPANION]
		if not enabled() then
			if host and host:GetAlpha() < 1 then host:SetAlpha(1) end
			if panel then panel:Hide() end
			return
		end
		if not host then return end
		if not InCombatLockdown() then
			host:SetAlpha(0)
			mute(host)
		end
		if not panel then build() end
		local tr = AFOTrackerFrame
		local entries = host:IsShown() and collect(host) or {}
		local show = #entries > 0 and (not tr or tr:IsShown())
		if not show then panel:Hide() lastSig = nil return end
		if tr then
			panel:ClearAllPoints()
			panel:SetPoint("TOPLEFT", tr, "BOTTOMLEFT", 0, -6)
		end
		local parts = { tostring(ns.db.tracker.width), tostring(ns.char.reagentsCollapsed) }
		for _, e in ipairs(entries) do
			parts[#parts + 1] = e.title
			for _, l in ipairs(e.lines) do parts[#parts + 1] = l.text .. (l.done and "+" or "") end
		end
		local sig = table.concat(parts, "\1")
		if sig ~= lastSig then
			lastSig = sig
			render(entries)
		end
		panel:Show()
	end

	ns.OnLogin(function()
		C_Timer.After(2, update)
		C_Timer.NewTicker(1, update)
	end)
end
