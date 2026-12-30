--------------------------------------------------------------------------------
-- All For One: Retail: missioni
--   Le missioni seguite, dalla più vicina, con distanza e obiettivi.
--     click            la freccia ti ci porta (e diventa quella in evidenza)
--     tasto destro     menu: dettagli, condividi, smetti di seguire
--     Shift + click    smetti di seguirla
--
--   Il tracker di Blizzard fa cose che il nostro non fa: scenari, Mitica+,
--   imprese, ricette, mobili... Per questo non lo eliminiamo: è nascosto solo
--   nel mondo aperto e finché segui soltanto missioni. Negli altri casi torna
--   lui e il nostro si fa da parte.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme, Quests, Nav = ns.Safe, ns.Theme, ns.Quests, ns.Nav

local frame, itemButton
local rows = {}
local LINE, PAD = 14, 10

--------------------------------------------------------------------------------
-- Chi si vede: il nostro o quello di Blizzard
--------------------------------------------------------------------------------

local function count(t) return type(t) == "table" and #t or 0 end

-- Vero se stai seguendo qualcosa che solo il tracker di Blizzard sa mostrare.
local function needsBlizzard()
	local inInstance = Safe.Call(IsInInstance)
	if inInstance then return true end
	if C_Scenario and Safe.Call(C_Scenario.IsInScenario) then return true end
	for _, kind in pairs(Enum.ContentTrackingType) do
		if count(Safe.Call(C_ContentTracking.GetTrackedIDs, kind)) > 0 then return true end
	end
	if count(Safe.Call(C_TradeSkillUI.GetRecipesTracked, false)) > 0
		or count(Safe.Call(C_TradeSkillUI.GetRecipesTracked, true)) > 0 then return true end
	local perks = Safe.Call(C_PerksActivities.GetTrackedPerksActivities)
	if perks and count(perks.trackedIDs) > 0 then return true end
	local home = C_NeighborhoodInitiative and Safe.Call(C_NeighborhoodInitiative.GetTrackedInitiativeTasks)
	return home and count(home.trackedIDs) > 0 or false
end

-- In combattimento non si tocca: ci pensa l'aggiornamento di fine scontro.
local function hideBlizzard(hide)
	if not InCombatLockdown() then ns.HideBlizzard(ObjectiveTrackerFrame, hide) end
end

--------------------------------------------------------------------------------
-- Oggetto della missione: un pulsante sicuro, separato dalla lista perché un
-- frame agganciato a un pulsante protetto diventerebbe protetto anche lui.
--------------------------------------------------------------------------------

local function updateItemButton(list)
	if not itemButton or InCombatLockdown() then return end
	local link, icon, charges
	if ns.Enabled("tracker") and ns.db.tracker.itemButton and frame:IsShown() then
		-- Prima la missione in evidenza, poi la più vicina che ne ha uno.
		local tracked = Nav.target and Nav.target.questID
		for pass = 1, 2 do
			for _, q in ipairs(list) do
				if not link and (pass == 2 or q.id == tracked) then
					local index = Safe.Call(C_QuestLog.GetLogIndexForQuestID, q.id)
					if index then
						local l, i, c, whenComplete = Safe.Call(GetQuestLogSpecialItemInfo, index)
						if l and (whenComplete or not q.ready) then link, icon, charges = l, i, c end
					end
				end
			end
		end
	end
	itemButton.link = link
	itemButton:SetAttribute("item", link)
	itemButton.icon:SetTexture(icon or 134400)
	itemButton.count:SetText(charges and charges > 1 and charges or "")
	itemButton:SetShown(link ~= nil or not ns.db.locked)
end

local function buildItemButton()
	local b = CreateFrame("Button", "RetailBetaQuestItem", UIParent, "SecureActionButtonTemplate")
	b:SetSize(44, 44)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "item")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnEnter", function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetHyperlink(self.link)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:Hide()
	itemButton = b
	ns.Movable(b, "questItem", "Oggetto", { "TOPRIGHT", UIParent, "TOPRIGHT", -300, -260 })
end

--------------------------------------------------------------------------------
-- Click sulle righe
--------------------------------------------------------------------------------

local function unwatch(q)
	if q.kind == "world" then
		Safe.Call(C_QuestLog.RemoveWorldQuestWatch, q.id)
	else
		Safe.Call(C_QuestLog.RemoveQuestWatch, q.id)
	end
end

local function openDetails(q)
	if InCombatLockdown() then ns.Print("i dettagli si aprono fuori dal combattimento.") return end
	Safe.Call(QuestMapFrame_OpenToQuestDetails, q.id)
end

local function openMenu(row)
	local q = row.quest
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(Quests.Title(q.id))
		root:CreateButton("Portami qui", function() Nav.ToQuest(q.id) end)
		if q.kind == "quest" then
			root:CreateButton("Dettagli", function() openDetails(q) end)
			if IsInGroup() and Safe.Call(C_QuestLog.IsPushableQuest, q.id) then
				root:CreateButton("Condividi con il gruppo", function()
					Safe.Call(C_QuestLog.SetSelectedQuest, q.id)
					Safe.Call(QuestLogPushQuest)
				end)
			end
		end
		root:CreateButton("Smetti di seguire", function() unwatch(q) end)
	end)
end

local function onRowClick(row, button)
	local q = row.quest
	if not q then return end
	if button == "RightButton" then
		openMenu(row)
	elseif IsShiftKeyDown() then
		unwatch(q)
	elseif q.autoComplete and q.ready then
		Safe.Call(ShowQuestComplete, q.id) -- si consegna da qui, senza PNG
	else
		Nav.ToQuest(q.id)
	end
end

--------------------------------------------------------------------------------
-- Disegno
--------------------------------------------------------------------------------

local function rowFor(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, frame)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r:SetScript("OnClick", onRowClick)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 1, 1, 0.06)
	r.mark = r:CreateTexture(nil, "ARTWORK")
	r.mark:SetColorTexture(1, 0.82, 0, 0.9)
	r.mark:SetPoint("TOPLEFT", -6, -1)
	r.mark:SetPoint("BOTTOMLEFT", -6, 1)
	r.mark:SetWidth(2)
	r.dist = Theme.Text(r, "GameFontHighlightSmall", Theme.colors.muted)
	r.dist:SetPoint("TOPRIGHT", 0, -2)
	r.title = Theme.Text(r, "GameFontNormal")
	r.title:SetPoint("TOPLEFT", 0, -1)
	r.title:SetPoint("RIGHT", r.dist, "LEFT", -6, 0)
	r.lines = {}
	frame.mover.handle(r)
	rows[i] = r
	return r
end

local function lineFor(r, i)
	local fs = r.lines[i]
	if not fs then
		fs = Theme.Text(r, "GameFontHighlightSmall")
		fs:SetWordWrap(true)
		r.lines[i] = fs
	end
	return fs
end

local function drawRow(r, q, width)
	r.quest = q
	r:SetWidth(width)
	r.mark:SetShown(Nav.target ~= nil and Nav.target.questID == q.id)
	r.dist:SetText(Theme.Distance(q.distance))
	r.title:SetText(Quests.Title(q.id))
	local c = q.ready and Theme.colors.done or q.kind == "world" and Theme.colors.world or Theme.colors.accent
	r.title:SetTextColor(c[1], c[2], c[3])
	local y, used = 17, 0
	local function add(text, color)
		used = used + 1
		local fs = lineFor(r, used)
		fs:SetWidth(width - 10)
		fs:SetText(text)
		fs:SetTextColor(color[1], color[2], color[3])
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", 10, -y)
		fs:Show()
		y = y + math.max(LINE, math.ceil(fs:GetStringHeight()) + 2)
	end
	if q.ready then
		add(q.autoComplete and "Click per completarla" or "Da consegnare", Theme.colors.done)
	else
		for _, o in ipairs(Safe.Call(C_QuestLog.GetQuestObjectives, q.id) or {}) do
			if o.text and o.text ~= "" and not o.finished then add("- " .. o.text, Theme.colors.text) end
		end
	end
	for i = used + 1, #r.lines do r.lines[i]:Hide() end
	r:SetHeight(y + 2)
	r:Show()
	return y + 6
end

local function collect()
	Quests.Refresh()
	local list = Quests.Watched()
	for i, q in ipairs(list) do
		q.order = i
		q.distance = Quests.Distance(q.id)
		q.ready = Quests.IsReady(q.id)
		local index = Safe.Call(C_QuestLog.GetLogIndexForQuestID, q.id)
		local info = index and Safe.Call(C_QuestLog.GetInfo, index)
		q.autoComplete = info and info.isAutoComplete
	end
	table.sort(list, function(a, b)
		local da, db = a.distance or math.huge, b.distance or math.huge
		if da ~= db then return da < db end
		return a.order < b.order
	end)
	return list
end

local function update()
	if not frame then return end
	local cfg = ns.db.tracker
	local on = ns.Enabled("tracker")
	local blizzard = not on or needsBlizzard()
	hideBlizzard(on and cfg.hideBlizzard and not blizzard)
	if blizzard and ns.db.locked then
		frame:Hide()
		updateItemButton({})
		return
	end

	local list = collect()
	local collapsed = ns.char.trackerCollapsed
	local y, shown = 30, 0
	if not collapsed then
		for _, q in ipairs(list) do
			if shown >= cfg.maxQuests then break end
			shown = shown + 1
			local r = rowFor(shown)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", PAD + 4, -y)
			y = y + drawRow(r, q, cfg.width - PAD * 2 - 4)
		end
	end
	for i = shown + 1, #rows do
		rows[i]:Hide()
		rows[i].quest = nil
	end
	frame.header:SetText("Missioni  " .. Theme.Muted(tostring(#list)))
	frame.toggle:SetText(collapsed and "+" or "-")
	frame:SetSize(cfg.width, shown > 0 and y + 2 or 28)
	frame:SetShown(#list > 0 or not ns.db.locked)
	updateItemButton(list)
end

local request = ns.Throttle(0.25, update)
ns.Tracker = { Update = request }

--------------------------------------------------------------------------------
-- Avvio
--------------------------------------------------------------------------------

ns.OnLogin(function()
	frame = Theme.Panel("RetailBetaTracker", UIParent, 0.6)
	frame:SetSize(ns.db.tracker.width, 28)
	frame.mover = ns.Movable(frame, "tracker", "Missioni", { "TOPRIGHT", UIParent, "TOPRIGHT", -20, -260 }, "TOPRIGHT")
	frame.header = Theme.Text(frame, "GameFontNormal")
	frame.header:SetPoint("TOPLEFT", PAD, -8)
	local t = CreateFrame("Button", nil, frame)
	t:SetSize(20, 20)
	t:SetPoint("TOPRIGHT", -5, -4)
	t:SetNormalFontObject("GameFontNormalLarge")
	t:SetHighlightFontObject("GameFontHighlightLarge")
	t:SetText("-")
	t:SetScript("OnClick", function()
		ns.char.trackerCollapsed = not ns.char.trackerCollapsed
		update()
	end)
	frame.toggle = t
	buildItemButton()

	for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_POI_UPDATE", "ZONE_CHANGED_NEW_AREA",
		"PLAYER_ENTERING_WORLD", "SCENARIO_UPDATE", "TASK_PROGRESS_UPDATE", "QUEST_TURNED_IN", "PLAYER_REGEN_ENABLED",
		"CONTENT_TRACKING_LIST_UPDATE", "TRACKED_ACHIEVEMENT_LIST_CHANGED", "TRACKED_RECIPE_UPDATE" }) do
		ns.On(e, request)
	end
	ns.Listen("NAV_CHANGED", request)
	ns.Listen("LOCK_CHANGED", request)
	-- Le distanze cambiano camminando: basta un controllo ogni tanto.
	C_Timer.NewTicker(3, function() if frame:IsShown() and not ns.char.trackerCollapsed then request() end end)
	update()
end)

ns.Module({
	key = "tracker", where = true, group = "Mondo", name = "Missioni vicine", icon = "Interface\\Icons\\INV_Misc_Note_01",
	desc = "Le missioni seguite, dalla più vicina alla più lontana, con distanza e obiettivi. Spento, torna il tracker di Blizzard.",
	onChange = request,
	options = {
		{ type = "check", key = "hideBlizzard", label = "Nascondi il tracker di Blizzard nel mondo", note = "In dungeon e scenari torna sempre quello di Blizzard." },
		{ type = "check", key = "itemButton", label = "Pulsante per l'oggetto della missione" },
		{ type = "choice", key = "maxQuests", label = "Quante mostrarne", values = { { 3, "3" }, { 5, "5" }, { 8, "8" }, { 12, "12" }, { 25, "Tutte" } } },
	},
})
