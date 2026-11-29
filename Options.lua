--------------------------------------------------------------------------------
-- All For One: finestra opzioni
--   /afo opzioni  (oppure click sull'icona di All For One nel menu add-on della
--   minimappa). Mostra tutti gli interruttori dichiarati dai moduli.
--------------------------------------------------------------------------------

local addonName, ns = ...
local Theme = ns.Theme

-- Interruttori dei moduli scritti prima di questo file.
ns.Toggle("Quest tracker", "Nascondi il tracker di Blizzard", "tracker", "hideBlizzard", function(v)
	if not v then
		ns.AfterCombat(function() if ObjectiveTrackerFrame then ObjectiveTrackerFrame:Show() end end)
	end
end)
ns.Toggle("Quest tracker", "Quest più vicine in cima", "tracker", "sortByDistance", function()
	if ns.Tracker then ns.Tracker.Refresh() end
end)
ns.Toggle("Freccia GPS", "Metti anche il segnalino su mappa e minimappa", "arrow", "mapPin", function(v)
	if v then ns.Nav.UpdateMapPin() else ns.Nav.ClearMapPin() end
end)
ns.Option({
	section = "Generale", label = "Blocca freccia e tracker al loro posto",
	get = function() return ns.db.locked end,
	set = function(v) ns.db.locked = v ns.Fire("LOCK_CHANGED", v) end,
})

local window

local function createCheck(parent, def)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(22)

	local box = CreateFrame("Frame", nil, row)
	box:SetSize(14, 14)
	box:SetPoint("LEFT", 2, 0)
	Theme.Panel(box, { 0.1, 0.11, 0.14, 1 })
	local tick = box:CreateTexture(nil, "OVERLAY")
	tick:SetTexture(Theme.white)
	local a = Theme.colors.accent
	tick:SetVertexColor(a[1], a[2], a[3], 1)
	tick:SetPoint("TOPLEFT", 3, -3)
	tick:SetPoint("BOTTOMRIGHT", -3, 3)

	local label = Theme.Text(row, 12)
	label:SetPoint("LEFT", box, "RIGHT", 8, 0)
	label:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	label:SetWordWrap(false)
	label:SetText(def.label)

	local hover = row:CreateTexture(nil, "BACKGROUND")
	hover:SetTexture(Theme.white)
	hover:SetVertexColor(1, 1, 1, 0.05)
	hover:SetAllPoints()
	hover:Hide()

	local function sync() tick:SetShown(def.get() and true or false) end
	row:SetScript("OnClick", function()
		def.set(not def.get())
		sync()
	end)
	row:SetScript("OnEnter", function(self)
		hover:Show()
		if def.note then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(def.note, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function() hover:Hide() GameTooltip:Hide() end)
	row.sync = sync
	return row
end

local function build()
	window = CreateFrame("Frame", "AFOOptionsFrame", UIParent)
	window:SetSize(420, 520)
	window:SetPoint("CENTER")
	window:SetFrameStrata("DIALOG")
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	window:SetClampedToScreen(true)
	Theme.Panel(window, { 0.05, 0.06, 0.08, 0.96 })
	tinsert(UISpecialFrames, "AFOOptionsFrame") -- si chiude con Esc

	local title = Theme.Text(window, 16)
	Theme.TitleFont(title, 17)
	title:SetPoint("TOPLEFT", 16, -14)
	title:SetText("All For One " .. Theme.Hex(Theme.colors.muted) .. "opzioni|r")

	local close = CreateFrame("Button", nil, window)
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", -8, -8)
	local x = Theme.Text(close, 16, Theme.colors.muted)
	x:SetPoint("CENTER")
	x:SetText("x")
	close:SetScript("OnClick", function() window:Hide() end)

	local scroll = CreateFrame("ScrollFrame", nil, window)
	scroll:SetPoint("TOPLEFT", 12, -44)
	scroll:SetPoint("BOTTOMRIGHT", -12, 40)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(396, 10)
	scroll:SetScrollChild(content)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = self:GetVerticalScrollRange()
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
	end)

	-- Raggruppa per sezione, nell'ordine in cui le usi di più.
	local preferred = { "Generale", "Quest tracker", "Freccia GPS", "Mappa", "Raccolta", "Pannello info", "Barra XP", "Borse", "Combattimento", "Professioni", "Add-on",
		"Barre delle spell", "Frame di giocatore e bersaglio", "Stile interfaccia", "Comodità" }
	local order, groups = {}, {}
	for _, def in ipairs(ns.options) do
		groups[def.section] = groups[def.section] or {}
		table.insert(groups[def.section], def)
	end
	for _, s in ipairs(preferred) do
		if groups[s] then order[#order + 1] = s end
	end
	for s in pairs(groups) do
		if not tContains(order, s) then order[#order + 1] = s end
	end

	local y = 0
	window.checks = {}
	for _, section in ipairs(order) do
		local header = Theme.Text(content, 12, Theme.colors.header)
		header:SetPoint("TOPLEFT", 4, -y - 6)
		header:SetText(section)
		y = y + 26
		for _, def in ipairs(groups[section]) do
			local row = createCheck(content, def)
			row:SetPoint("TOPLEFT", 4, -y)
			row:SetPoint("RIGHT", content, "RIGHT", -4, 0)
			window.checks[#window.checks + 1] = row
			y = y + 22
		end
		y = y + 6
	end
	content:SetHeight(y)

	local hint = Theme.Text(window, 11, Theme.colors.muted)
	hint:SetPoint("BOTTOMLEFT", 16, 14)
	hint:SetPoint("BOTTOMRIGHT", -16, 14)
	hint:SetText("Posizione e grandezza delle barre: Esc > Modalità modifica.  Comandi: /afo")

	window:SetScript("OnShow", function()
		for _, row in ipairs(window.checks) do row.sync() end
	end)
	window:Hide()
end

function ns.ToggleOptions()
	if not window then build() end
	window:SetShown(not window:IsShown())
	if window:IsShown() then
		for _, row in ipairs(window.checks) do row.sync() end
	end
end

-- Icona nel menu add-on della minimappa.
function AllForOne_OnCompartmentClick()
	ns.ToggleOptions()
end

ns.Command("opzioni", "apre la finestra delle opzioni", function() ns.ToggleOptions() end)

-- /afo diag: cosa offre questo client. Serve per i moduli che dipendono da
-- funzioni che Forever potrebbe avere o no (talenti, professioni, minaccia).
ns.Command("diag", "controlla quali funzioni del gioco sono disponibili", function()
	local function has(v) return v and "|cff7be08fsì|r" or "|cffff6060no|r" end
	local function ev(e) return C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid(e) end
	local _, build, _, toc = GetBuildInfo()
	ns.Print("diagnosi (build " .. tostring(build) .. ", interface " .. tostring(toc) .. "):")
	local lines = {
		{ "Talenti classici (GetTalentInfo)", GetTalentInfo },
		{ "Talenti moderni (C_ClassTalents)", C_ClassTalents },
		{ "Alberi talenti (C_Traits)", C_Traits },
		{ "Finestra talenti PlayerSpellsFrame", PlayerSpellsFrame or (C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("Blizzard_PlayerSpells")) },
		{ "Finestra talenti classica", PlayerTalentFrame or TalentFrame or (C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("Blizzard_TalentUI")) },
		{ "Professioni moderne (C_TradeSkillUI)", C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs },
		{ "Professioni classiche (GetTradeSkillInfo)", GetTradeSkillInfo },
		{ "Minaccia (UnitDetailedThreatSituation)", UnitDetailedThreatSituation },
		{ "Evento UNIT_COMBAT", ev("UNIT_COMBAT") },
		{ "Esplorazione mappa (C_MapExplorationInfo)", C_MapExplorationInfo },
		{ "Livelli zone (C_Map.GetMapLevels)", C_Map and C_Map.GetMapLevels },
		{ "Borsa reagenti", Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag },
	}
	for _, l in ipairs(lines) do print("  " .. l[1] .. ": " .. has(l[2])) end
	if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
		print("  config talenti attiva: " .. tostring(ns.Safe.Call(C_ClassTalents.GetActiveConfigID)))
	end
	if GetNumTalentTabs then print("  schede talenti classiche: " .. tostring(ns.Safe.Call(GetNumTalentTabs))) end
end)

-- /afo prestazioni: quanto pesano All For One e gli altri add-on.
ns.Command("prestazioni", "memoria e CPU degli add-on", function()
	if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
	local list = {}
	local n = (C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns()) or 0
	for i = 1, n do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and C_AddOns.IsAddOnLoaded(i) then
			local mem = GetAddOnMemoryUsage and GetAddOnMemoryUsage(i) or 0
			local cpu
			if C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric then
				local ok, v = pcall(C_AddOnProfiler.GetAddOnMetric, name, Enum.AddOnProfilerMetric.RecentAverageTime)
				if ok then cpu = v end
			end
			list[#list + 1] = { name = name, mem = mem, cpu = cpu }
		end
	end
	table.sort(list, function(a, b) return (a.cpu or a.mem / 1e6) > (b.cpu or b.mem / 1e6) end)
	ns.Print("add-on caricati, dal più pesante:")
	for i = 1, math.min(12, #list) do
		local e = list[i]
		local cpu = e.cpu and string.format("  %.3f ms/frame", e.cpu) or ""
		print(string.format("  %s: %.1f MB%s", e.name, e.mem / 1024, cpu))
	end
end)

-- Diagnostica per il pianificatore dei talenti.
ns.Command("talentidiag", "controlla come il gioco gestisce i talenti", function()
	local function keys(t)
		if type(t) ~= "table" then return "assente" end
		local k = {}
		for name in pairs(t) do k[#k + 1] = tostring(name) end
		table.sort(k)
		return table.concat(k, ", ")
	end
	ns.Print("C_ClassTalents: " .. keys(C_ClassTalents))
	local cfg = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
	ns.Print("configurazione attiva: " .. tostring(cfg))
	if cfg and C_Traits and C_Traits.GetConfigInfo then
		local ok, info = pcall(C_Traits.GetConfigInfo, cfg)
		if ok and info then
			ns.Print("tipo " .. tostring(info.type) .. ", alberi: " .. table.concat(info.treeIDs or {}, ", "))
			local tree = info.treeIDs and info.treeIDs[1]
			if tree then
				local okN, nodes = pcall(C_Traits.GetTreeNodes, tree)
				ns.Print("nodi nell'albero " .. tree .. ": " .. tostring(okN and nodes and #nodes))
			end
		end
	end
	local fn = (C_Traits and C_Traits.GenerateImportString) or (C_ClassTalents and C_ClassTalents.GetLoadoutExportString)
	ns.Print("esportazione stringa: " .. tostring(fn ~= nil))
	ns.Print("GetTalentInfo (vecchio sistema): " .. tostring(GetTalentInfo ~= nil) .. ", GetNumTalentTabs: " .. tostring(GetNumTalentTabs ~= nil))
end)
