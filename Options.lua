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
	Theme.Panel(window, { 0.05, 0.06, 0.08, 0.96 }, "dialog")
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

--------------------------------------------------------------------------------
-- Pianificatore dei talenti
--   Un pannello accanto alla finestra dei talenti (N):
--   * modifiche in prova: quante sono e "Annulla" (la conferma resta il
--     pulsante Apply di Blizzard);
--   * configurazioni salvate per personaggio: carica (in prova), usa come
--     piano, esporta, elimina;
--   * piano fino al 60: "prossimo talento" e "Segui il piano" che spende i
--     punti liberi nell'ordine dell'albero;
--   * build consigliata di Blizzard (starter build);
--   * importa/esporta nel formato stringa dei talenti di Blizzard.
--   /afo talenti apre il pannello anche senza la finestra dei talenti.
--------------------------------------------------------------------------------

local Talents = {}
ns.Talents = Talents

local function store()
	ns.char.talents = ns.char.talents or { builds = {} }
	ns.char.talents.builds = ns.char.talents.builds or {}
	return ns.char.talents
end

local function config()
	local id = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
	if not id then return end
	local ok, info = pcall(C_Traits.GetConfigInfo, id)
	local tree = ok and info and info.treeIDs and info.treeIDs[1]
	return id, tree
end

local function nodeName(cfg, entryID)
	if not entryID then return "?" end
	local ok, name = pcall(function()
		local e = C_Traits.GetEntryInfo(cfg, entryID)
		local d = C_Traits.GetDefinitionInfo(e.definitionID)
		return d.overrideName or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(d.spellID)) or (GetSpellInfo and GetSpellInfo(d.spellID))
	end)
	return ok and name or "?"
end

-- Nodi dell'albero in ordine di riga (dall'alto) e colonna.
local function orderedNodes(cfg, tree)
	local list = {}
	local ok, nodes = pcall(C_Traits.GetTreeNodes, tree)
	if not ok or not nodes then return list end
	for _, id in ipairs(nodes) do
		local okI, info = pcall(C_Traits.GetNodeInfo, cfg, id)
		if okI and info and info.ID and info.ID ~= 0 then list[#list + 1] = info end
	end
	table.sort(list, function(a, b)
		if (a.posY or 0) ~= (b.posY or 0) then return (a.posY or 0) < (b.posY or 0) end
		return (a.posX or 0) < (b.posX or 0)
	end)
	return list
end

-- Fotografia: { [nodeID] = { e = entryID, r = ranghi } }
local function snapshot()
	local cfg, tree = config()
	if not tree then return end
	local build = {}
	for _, info in ipairs(orderedNodes(cfg, tree)) do
		local r = info.ranksPurchased or 0
		if r > 0 then
			build[info.ID] = { e = info.activeEntry and info.activeEntry.entryID or (info.entryIDs and info.entryIDs[1]), r = r }
		end
	end
	return build
end

-- Spende i punti verso la build (senza azzerare). Ritorna i ranghi presi.
local function spendToward(build, limit)
	local cfg, tree = config()
	if not tree then return 0 end
	local taken = 0
	for _ = 1, 30 do -- più passate: i talenti in basso si sbloccano dopo
		local progress = false
		for _, info in ipairs(orderedNodes(cfg, tree)) do
			local want = build[info.ID]
			if want and (info.ranksPurchased or 0) < want.r then
				local ok
				if info.type == (Enum.TraitNodeType and Enum.TraitNodeType.Selection) and want.e then
					ok = pcall(C_Traits.SetSelection, cfg, info.ID, want.e)
				else
					local okP, res = pcall(C_Traits.PurchaseRank, cfg, info.ID)
					ok = okP and res
				end
				if ok then
					taken = taken + 1
					progress = true
					if limit and taken >= limit then return taken end
				end
			end
		end
		if not progress then break end
	end
	return taken
end

function Talents.Load(name)
	local b = store().builds[name]
	if not b then return false end
	local cfg, tree = config()
	if not tree then return false end
	pcall(C_Traits.ResetTree, cfg, tree)
	spendToward(b.nodes)
	return true
end

local function nextInPlan()
	local plan = store().plan and store().builds[store().plan]
	if not plan then return end
	local cfg, tree = config()
	if not tree then return end
	for _, info in ipairs(orderedNodes(cfg, tree)) do
		local want = plan.nodes[info.ID]
		if want and (info.ranksPurchased or 0) < want.r then
			return nodeName(cfg, want.e), (info.ranksPurchased or 0) + 1, want.r
		end
	end
	return false
end

--------------------------------------------------------------------------------
-- Stringa dei talenti (formato di Blizzard, versione 2)
--------------------------------------------------------------------------------

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64I = {}
for i = 1, #B64 do B64I[B64:sub(i, i)] = i - 1 end

local function reader(s)
	local vals, pos = {}, 0
	for i = 1, #s do
		local v = B64I[s:sub(i, i)]
		if v == nil then return nil end
		vals[#vals + 1] = v
	end
	return function(bits)
		local out = 0
		for i = 0, bits - 1 do
			local ch = vals[math.floor(pos / 6) + 1]
			if ch == nil then error("fine stringa") end
			local bit = math.floor(ch / 2 ^ (pos % 6)) % 2
			out = out + bit * 2 ^ i
			pos = pos + 1
		end
		return out
	end
end

local function writer()
	local bitsList = {}
	local w = {}
	function w.put(value, bits)
		for i = 0, bits - 1 do bitsList[#bitsList + 1] = math.floor(value / 2 ^ i) % 2 end
	end
	function w.done()
		local out = {}
		for i = 1, #bitsList, 6 do
			local v = 0
			for j = 0, 5 do v = v + (bitsList[i + j] or 0) * 2 ^ j end
			out[#out + 1] = B64:sub(v + 1, v + 1)
		end
		return table.concat(out)
	end
	return w
end

local function specID()
	local ok, id = pcall(function()
		if PlayerUtil and PlayerUtil.GetCurrentSpecID then return PlayerUtil.GetCurrentSpecID() end
		return GetSpecializationInfo(GetSpecialization())
	end)
	return ok and id or 0
end

function Talents.Export(build)
	local cfg, tree = config()
	if not tree then return end
	local w = writer()
	w.put(2, 8)
	w.put(specID(), 16)
	local okH, hash = pcall(C_Traits.GetTreeHash, tree)
	for i = 1, 16 do w.put(okH and hash and hash[i] or 0, 8) end
	local ok, nodes = pcall(C_Traits.GetTreeNodes, tree)
	for _, id in ipairs(ok and nodes or {}) do
		local want = build[id]
		local okI, info = pcall(C_Traits.GetNodeInfo, cfg, id)
		if want and want.r > 0 then
			w.put(1, 1) -- scelto
			w.put(1, 1) -- comprato
			local maxR = okI and info and info.maxRanks or want.r
			if want.r < maxR then w.put(1, 1) w.put(want.r, 6) else w.put(0, 1) end
			local entries = okI and info and info.entryIDs or {}
			if #entries > 1 then
				w.put(1, 1)
				local idx = 0
				for i, e in ipairs(entries) do if e == want.e then idx = i - 1 end end
				w.put(idx, 2)
			else
				w.put(0, 1)
			end
		else
			w.put(0, 1)
		end
	end
	return w.done()
end

function Talents.Import(text)
	text = (text or ""):gsub("%s", "")
	local read = reader(text)
	if not read then return nil, "caratteri non validi" end
	local cfg, tree = config()
	if not tree then return nil, "talenti non disponibili" end
	local ok, result = pcall(function()
		local version = read(8)
		read(16) -- spec
		for _ = 1, 16 do read(8) end -- hash dell'albero
		local build = {}
		local nodes = C_Traits.GetTreeNodes(tree)
		for _, id in ipairs(nodes) do
			if read(1) == 1 then
				local purchased = true
				if version >= 2 then purchased = read(1) == 1 end
				if purchased then
					local info = C_Traits.GetNodeInfo(cfg, id)
					local ranks = info.maxRanks or 1
					if read(1) == 1 then ranks = read(6) end
					local entry = info.entryIDs and info.entryIDs[1]
					if read(1) == 1 then entry = info.entryIDs[read(2) + 1] or entry end
					build[id] = { e = entry, r = ranks }
				end
			end
		end
		return build
	end)
	if not ok then return nil, "stringa non valida per questa classe" end
	return result
end

--------------------------------------------------------------------------------
-- Pannello
--------------------------------------------------------------------------------

local panel, rows = nil, {}

local function smallButton(parent, text, w, onClick, tip)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, 20)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	local c = Theme.colors.button
	bg:SetColorTexture(c[1], c[2], c[3], 0.95)
	Theme.Border(b, 0, 0, 0, 0.8, "BORDER")
	local t = b:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(t, 11, "", true)
	t:SetPoint("CENTER")
	t:SetText(text)
	b.text = t
	local a = Theme.colors.accent
	b:SetScript("OnEnter", function(self)
		bg:SetColorTexture(a[1] * 0.55, a[2] * 0.55, a[3] * 0.55, 1)
		if tip then GameTooltip:SetOwner(self, "ANCHOR_TOP") GameTooltip:AddLine(tip, 1, 1, 1, true) GameTooltip:Show() end
	end)
	b:SetScript("OnLeave", function() bg:SetColorTexture(c[1], c[2], c[3], 0.95) GameTooltip:Hide() end)
	b:SetScript("OnClick", onClick)
	Theme.WowButton(b, bg, t)
	return b
end

local textBox
local function showText(title, text, onOk)
	if not textBox then
		textBox = CreateFrame("Frame", "AFOTalentText", UIParent)
		textBox:SetSize(440, 170)
		textBox:SetPoint("CENTER")
		textBox:SetFrameStrata("DIALOG")
		textBox:EnableMouse(true)
		Theme.Window(textBox, 26)
		tinsert(UISpecialFrames, "AFOTalentText")
		textBox.title = textBox:CreateFontString(nil, "OVERLAY")
		Theme.TitleFont(textBox.title, 14)
		textBox.title:SetPoint("TOPLEFT", 10, -7)
		local eb = CreateFrame("EditBox", nil, textBox)
		eb:SetPoint("TOPLEFT", 12, -40)
		eb:SetPoint("BOTTOMRIGHT", -12, 44)
		eb:SetMultiLine(true)
		eb:SetAutoFocus(false)
		eb:SetFontObject(ChatFontNormal)
		eb:SetScript("OnEscapePressed", function() textBox:Hide() end)
		local ebg = eb:CreateTexture(nil, "BACKGROUND")
		ebg:SetPoint("TOPLEFT", -4, 4) ebg:SetPoint("BOTTOMRIGHT", 4, -4)
		ebg:SetColorTexture(0, 0, 0, 0.45)
		textBox.edit = eb
		textBox.ok = smallButton(textBox, "Importa", 100, nil)
		textBox.ok:SetPoint("BOTTOMRIGHT", -12, 12)
		local close = smallButton(textBox, "Chiudi", 80, function() textBox:Hide() end)
		close:SetPoint("RIGHT", textBox.ok, "LEFT", -6, 0)
	end
	textBox.title:SetText(title)
	textBox.edit:SetText(text or "")
	textBox.ok:SetShown(onOk ~= nil)
	textBox.ok:SetScript("OnClick", function() if onOk then onOk(textBox.edit:GetText()) end end)
	textBox:Show()
	textBox.edit:SetFocus()
	if not onOk then textBox.edit:HighlightText() end
end

local function askName(onName)
	showText("Nome della configurazione", "", function(t)
		t = (t or ""):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 30)
		if t ~= "" then textBox:Hide() onName(t) end
	end)
	textBox.ok.text:SetText("Salva")
end

local function row(i)
	if rows[i] then return rows[i] end
	local r = CreateFrame("Frame", nil, panel)
	r:SetHeight(22)
	r.name = r:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(r.name, 12, "", true)
	r.name:SetPoint("LEFT", 2, 0)
	r.name:SetPoint("RIGHT", r, "RIGHT", -168, 0)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r.load = smallButton(r, "Carica", 52, function() Talents.Load(r.key) Talents.Refresh() end,
		"Mette questa configurazione in prova. Per confermarla premi Apply nella finestra dei talenti.")
	r.load:SetPoint("RIGHT", -112, 0)
	r.plan = smallButton(r, "Piano", 46, function()
		store().plan = (store().plan == r.key) and nil or r.key
		Talents.Refresh()
	end, "Usa come piano fino al 60: ti dico sempre il prossimo talento.")
	r.plan:SetPoint("LEFT", r.load, "RIGHT", 4, 0)
	r.exp = smallButton(r, "Testo", 40, function()
		showText("Esporta \"" .. r.key .. "\"", Talents.Export(store().builds[r.key].nodes) or "")
	end, "Testo da condividere (formato dei calcolatori di talenti).")
	r.exp:SetPoint("LEFT", r.plan, "RIGHT", 4, 0)
	r.del = smallButton(r, "x", 18, function()
		store().builds[r.key] = nil
		if store().plan == r.key then store().plan = nil end
		Talents.Refresh()
	end, "Elimina")
	r.del:SetPoint("LEFT", r.exp, "RIGHT", 4, 0)
	rows[i] = r
	return r
end

local function build()
	panel = CreateFrame("Frame", "AFOTalentPlanner", UIParent)
	panel:SetSize(330, 200)
	panel:SetFrameStrata("HIGH")
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	Theme.Window(panel, 26)
	local title = panel:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 10, -7)
	title:SetText("Pianificatore")

	panel.staged = panel:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(panel.staged, 12, "")
	panel.staged:SetPoint("TOPLEFT", 10, -36)
	panel.staged:SetPoint("RIGHT", -110, 0)
	panel.staged:SetJustifyH("LEFT")
	panel.undo = smallButton(panel, "Annulla prova", 96, function()
		local cfg = config()
		if cfg then pcall(C_Traits.RollbackConfig, cfg) end
		C_Timer.After(0.1, Talents.Refresh)
	end, "Toglie le modifiche non ancora confermate con Apply.")
	panel.undo:SetPoint("TOPRIGHT", -10, -32)

	panel.plan = panel:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(panel.plan, 12, "")
	panel.plan:SetPoint("TOPLEFT", 10, -62)
	panel.plan:SetPoint("RIGHT", -110, 0)
	panel.plan:SetJustifyH("LEFT")
	panel.plan:SetWordWrap(true)
	panel.follow = smallButton(panel, "Segui il piano", 96, function()
		local p = store().plan and store().builds[store().plan]
		if p then spendToward(p.nodes) end
		C_Timer.After(0.1, Talents.Refresh)
	end, "Spende i punti liberi seguendo il piano (poi conferma con Apply).")
	panel.follow:SetPoint("TOPRIGHT", -10, -58)

	local a = Theme.colors.accent
	local sep = panel:CreateTexture(nil, "BORDER")
	sep:SetColorTexture(a[1], a[2], a[3], 0.4)
	sep:SetPoint("TOPLEFT", 8, -88) sep:SetPoint("TOPRIGHT", -8, -88) sep:SetHeight(1)

	panel.save = smallButton(panel, "Salva attuale", 96, function()
		askName(function(name)
			local nodes = snapshot()
			if nodes then store().builds[name] = { nodes = nodes } Talents.Refresh() end
		end)
	end, "Salva i talenti di adesso (comprese le modifiche in prova).")
	panel.save:SetPoint("BOTTOMLEFT", 10, 10)
	panel.import = smallButton(panel, "Importa", 70, function()
		showText("Importa una build", "", function(text)
			local nodes, err = Talents.Import(text)
			if not nodes then ns.Print("non riesco a importarla: " .. err .. ".") return end
			textBox:Hide()
			askName(function(name) store().builds[name] = { nodes = nodes } Talents.Refresh() end)
		end)
	end, "Incolla il testo di una build (dal calcolatore di talenti o da un amico).")
	panel.import:SetPoint("LEFT", panel.save, "RIGHT", 6, 0)
	panel.starter = smallButton(panel, "Consigliata", 84, function()
		if C_ClassTalents.SetStarterBuildActive then
			local on = C_ClassTalents.GetStarterBuildActive and C_ClassTalents.GetStarterBuildActive()
			pcall(C_ClassTalents.SetStarterBuildActive, not on)
		end
		C_Timer.After(0.2, Talents.Refresh)
	end, "Build consigliata di Blizzard: i punti si spendono da soli seguendola.")
	panel.starter:SetPoint("LEFT", panel.import, "RIGHT", 6, 0)
	panel:Hide()
end

function Talents.Refresh()
	if not (panel and panel:IsShown()) then return end
	local cfg = config()
	local staged = cfg and C_Traits.ConfigHasStagedChanges and C_Traits.ConfigHasStagedChanges(cfg)
	local m = Theme.colors.muted
	if staged then
		panel.staged:SetText("|cffffd24dModifiche in prova:|r premi Apply per confermarle.")
	else
		panel.staged:SetText(Theme.Hex(Theme.colors.muted) .. "Nessuna modifica in prova.|r")
	end
	panel.undo:SetShown(staged and true or false)

	local planName = store().plan
	if planName and store().builds[planName] then
		local name, rank, maxR = nextInPlan()
		if name then
			panel.plan:SetText("Piano |cffb07cff" .. planName .. "|r: prossimo |cffffffff" .. name .. "|r (" .. rank .. "/" .. maxR .. ")")
		else
			panel.plan:SetText("Piano |cffb07cff" .. planName .. "|r: completato.")
		end
		panel.follow:Show()
	else
		panel.plan:SetText(Theme.Hex(m) .. "Nessun piano: premi \"Piano\" su una configurazione.|r")
		panel.follow:Hide()
	end

	local hasStarter = C_ClassTalents.GetHasStarterBuild and C_ClassTalents.GetHasStarterBuild()
	panel.starter:SetShown(hasStarter and true or false)
	local starterOn = C_ClassTalents.GetStarterBuildActive and C_ClassTalents.GetStarterBuildActive()
	panel.starter.text:SetText(starterOn and "Consigliata: on" or "Consigliata")

	local names = {}
	for n in pairs(store().builds) do names[#names + 1] = n end
	table.sort(names)
	local y = 96
	for i, n in ipairs(names) do
		local r = row(i)
		r.key = n
		r.name:SetText((n == planName and "|cffb07cff> |r" or "") .. n)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 10, -y)
		r:SetPoint("TOPRIGHT", -10, -y)
		r:Show()
		y = y + 24
	end
	for i = #names + 1, #rows do rows[i]:Hide() end
	if #names == 0 then y = y + 4 end
	panel:SetHeight(y + 40)
end

-- Accanto alla finestra dei talenti: la cerchiamo per nome (cambia tra
-- versioni del gioco), poi la seguiamo.
local CANDIDATES = { "PlayerSpellsFrame", "ClassTalentFrame", "TalentFrame", "PlayerTalentFrame" }
local host

local function findHost()
	for _, n in ipairs(CANDIDATES) do
		local f = _G[n]
		if f and f.IsShown and f:IsShown() then return f end
	end
end

local manual = false
C_Timer.NewTicker(0.4, function()
	if manual then return end
	local f = (host and host:IsShown() and host) or findHost()
	if f then
		host = f
		if not panel then build() end
		if not panel:IsShown() then
			panel:ClearAllPoints()
			panel:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, 0)
			panel:Show()
			Talents.Refresh()
		end
	elseif panel and panel:IsShown() then
		panel:Hide()
	end
end)

for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED" }) do
	ns.On(e, function() C_Timer.After(0.1, function() pcall(Talents.Refresh) end) end)
end

-- Avviso quando sali di livello e il piano ha un talento pronto.
ns.On("PLAYER_LEVEL_UP", function()
	C_Timer.After(1, function()
		local name = nextInPlan()
		if name then ns.Print("nuovo punto talento: secondo il tuo piano prendi |cffffffff" .. name .. "|r (/afo talenti).") end
	end)
end)

ns.Command("talenti", "pianificatore dei talenti (configurazioni, piano, build consigliata)", function()
	if not panel then build() end
	if panel:IsShown() then panel:Hide() manual = false return end
	manual = true
	panel:ClearAllPoints()
	panel:SetPoint("CENTER")
	panel:Show()
	Talents.Refresh()
end)

--------------------------------------------------------------------------------
-- ! e ? nell'elenco delle missioni della mappa (M)
--   Solo il testo del titolo: l'elenco resta di Blizzard.
--------------------------------------------------------------------------------

do
	local MARK_TODO, MARK_DONE, MARK_FAIL = "|cffffd100!|r ", "|cffffd100?|r ", "|cffff5050x|r "

	local function mark(button)
		local id = button.questID
		local fs = button.Text or (button.GetFontString and button:GetFontString())
		if not (id and fs and fs.GetText) then return end
		local ok, text = pcall(fs.GetText, fs)
		if not ok or type(text) ~= "string" or text == "" then return end
		text = text:gsub("^|cffffd100[!?]|r ", ""):gsub("^|cffff5050x|r ", "")
		local failed = C_QuestLog.IsFailed and C_QuestLog.IsFailed(id)
		local done = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
		fs:SetText((failed and MARK_FAIL or done and MARK_DONE or MARK_TODO) .. text)
	end

	local function markAll()
		local sf = QuestScrollFrame
		if not (sf and sf:IsVisible()) then return end
		local pool = sf.titleFramePool or sf.TitleFramePool
		if pool and pool.EnumerateActive then
			for b in pool:EnumerateActive() do pcall(mark, b) end
			return
		end
		-- Riserva: cerca i titoli tra i figli dell'elenco.
		local function walk(f, depth)
			if depth > 4 then return end
			for _, c in ipairs({ f:GetChildren() }) do
				if c.questID and c:IsShown() then pcall(mark, c) end
				walk(c, depth + 1)
			end
		end
		walk(sf.Contents or sf, 1)
	end

	local function later() C_Timer.After(0, function() pcall(markAll) end) end
	ns.OnLogin(function()
		if type(QuestLogQuests_Update) == "function" then hooksecurefunc("QuestLogQuests_Update", later) end
		if QuestScrollFrame then QuestScrollFrame:HookScript("OnShow", later) end
		if WorldMapFrame then WorldMapFrame:HookScript("OnShow", function() C_Timer.After(0.2, function() pcall(markAll) end) end) end
	end)
	ns.On("QUEST_LOG_UPDATE", later)
end

--------------------------------------------------------------------------------
-- Menu rapido: tracciamento della minimappa e interruttori principali
--   Si apre da: menu Altro, tasto destro sulla minimappa, /afo rapido.
--------------------------------------------------------------------------------

local Quick = {}
ns.Quick = Quick

local qmenu, qrows = nil, {}

local function trackingItems()
	local list = {}
	local get = C_Minimap and C_Minimap.GetNumTrackingTypes
	local n = get and get() or 0
	for i = 1, n do
		local ok, info = pcall(C_Minimap.GetTrackingInfo, i)
		if ok and type(info) == "table" and info.name then
			list[#list + 1] = {
				label = info.name, icon = info.texture,
				get = function()
					local ok2, now = pcall(C_Minimap.GetTrackingInfo, i)
					return ok2 and now and now.active
				end,
				set = function(v) pcall(C_Minimap.SetTracking, i, v) end,
			}
		end
	end
	return list
end

local function aflag(path, key, default)
	return function()
		local t = ns.db[path]
		local v = (type(t) == "table") and t[key] or nil
		if v == nil then return default end
		return v
	end
end

local function interfaceItems()
	return {
		{ label = "Chat e missioni più scure quando non le usi", get = function() return ns.db.dimIdle ~= false end, set = function(v) ns.db.dimIdle = v end },
		{ label = "Spell più scure fuori dal combattimento (B)", get = function() return ns.db.bars.oocFade ~= false end, set = function(v) ns.db.bars.oocFade = v end },
		{ label = "Griglia e calamita quando sposti", get = function() return ns.db.grid ~= false end, set = function(v) ns.db.grid = v end },
		{ label = "Contatore danni in combattimento", get = aflag("meter", "enabled", true), set = function(v) ns.db.meter.enabled = v end },
		{ label = "Avvisi al centro (proc, ricariche)", get = aflag("alerts", "proc", true),
		  set = function(v) ns.db.alerts.proc = v ns.db.alerts.ready = v end },
		{ label = "Bordo rosso con la vita bassa", get = aflag("alerts", "lowHealth", true), set = function(v) ns.db.alerts.lowHealth = v end },
		{ label = "Cure al click sui compagni (/afo cure)", get = function() return ns.ClickCast and ns.ClickCast.IsEnabled() end,
		  set = function(v) if ns.ClickCast then ns.ClickCast.SetEnabled(v) end end },
		{ label = "Barra della minaccia", get = aflag("threat", "enabled", true), set = function(v) ns.db.threat.enabled = v end },
		{ label = "Numeri di combattimento", get = aflag("combatText", "enabled", true), set = function(v) ns.db.combatText.enabled = v end },
		{ label = "Segui la guida (freccia automatica)", get = aflag("guide", "follow", false),
		  set = function(v) if (ns.db.guide.follow and true or false) ~= v and ns.commands.segui then ns.commands.segui() end end },
	}
end

-- Nodi di raccolta di GatherLite (se c'è): mappe e tipi.
local function gatherItems()
	local GL = _G.GatherLite
	if not (GL and GL.db and GL.db.profile and GL.GetNodeTracking and GL.SetNodeTracking) then return {} end
	local function mapToggle(which, label)
		return {
			label = label,
			get = function() local t = GL.db.profile[which] return t and t.enabled ~= false end,
			set = function(v)
				GL.db.profile[which] = GL.db.profile[which] or {}
				GL.db.profile[which].enabled = v
				if GL.Trigger then pcall(GL.Trigger, GL, "settings:update") end
			end,
		}
	end
	local function kind(k, label, icon)
		return {
			label = label, icon = icon,
			get = function() return GL:GetNodeTracking("minimap", k) or GL:GetNodeTracking("worldmap", k) end,
			set = function(v)
				pcall(GL.SetNodeTracking, GL, "minimap", k, v)
				pcall(GL.SetNodeTracking, GL, "worldmap", k, v)
				if GL.Trigger then pcall(GL.Trigger, GL, "settings:update") end
			end,
		}
	end
	return {
		mapToggle("minimap", "Nodi sulla minimappa"),
		mapToggle("worldmap", "Nodi sulla mappa grande (M)"),
		kind("mining", "Minerali", 136025),
		kind("herbalism", "Erbe", 133939),
		kind("containers", "Forzieri", 132594),
		kind("fishing", "Pesca", 136245),
	}
end

local function qrow(i)
	if qrows[i] then return qrows[i] end
	local r = CreateFrame("Button", nil, qmenu)
	r:SetHeight(22)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 1, 1, 0.07)
	r.hl:Hide()
	r.box = r:CreateTexture(nil, "ARTWORK")
	r.box:SetSize(12, 12)
	r.box:SetPoint("LEFT", 6, 0)
	r.boxBorder = CreateFrame("Frame", nil, r)
	r.boxBorder:SetAllPoints(r.box)
	Theme.Border(r.boxBorder, Theme.colors.muted[1], Theme.colors.muted[2], Theme.colors.muted[3], 1, "OVERLAY")
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", r.box, "RIGHT", 8, 0)
	r.text = r:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(r.text, 12, "")
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r:SetScript("OnEnter", function(self) self.hl:Show() end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() end)
	r:SetScript("OnClick", function(self)
		if not self.item then return end
		self.item.set(not self.item.get())
		C_Timer.After(0.1, Quick.Refresh)
	end)
	qrows[i] = r
	return r
end

local qtitles = {}
local function qtitle(i)
	if qtitles[i] then return qtitles[i] end
	local fs = qmenu:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(fs, 11, "", true)
	local a = Theme.colors.accent
	fs:SetTextColor(a[1], a[2], a[3])
	qtitles[i] = fs
	return fs
end

function Quick.Refresh()
	if not (qmenu and qmenu:IsShown()) then return end
	local a = Theme.colors.accent
	local COL = 290
	local colY = { 32, 32 }
	local y, x, n, tn = 32, 0, 0, 0
	local function column(c) colY[(x == 0) and 1 or 2] = y x = (c - 1) * COL y = colY[c] end
	local function section(label, items)
		if #items == 0 then return end
		tn = tn + 1
		local t = qtitle(tn)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", x + 10, -y)
		t:SetText(label)
		t:Show()
		y = y + 18
		for _, item in ipairs(items) do
			n = n + 1
			local r = qrow(n)
			r.item = item
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", x + 4, -y)
			r:SetWidth(COL - 8)
			local on = item.get() and true or false
			if on then r.box:SetColorTexture(a[1], a[2], a[3], 1) else r.box:SetColorTexture(0, 0, 0, 0.5) end
			r.icon:SetShown(item.icon ~= nil)
			if item.icon then r.icon:SetTexture(item.icon) end
			r.text:ClearAllPoints()
			r.text:SetPoint("LEFT", item.icon and r.icon or r.box, "RIGHT", 8, 0)
			r.text:SetPoint("RIGHT", -6, 0)
			r.text:SetText(item.label)
			local c = on and Theme.colors.text or Theme.colors.muted
			r.text:SetTextColor(c[1], c[2], c[3])
			r:Show()
			y = y + 22
		end
		y = y + 6
	end
	local tracking = trackingItems()
	section("TRACCIAMENTO", tracking)
	-- Seconda colonna se il tracciamento è lungo.
	if #tracking > 8 then column(2) end
	section("NODI DI RACCOLTA", gatherItems())
	section("ALL FOR ONE", interfaceItems())
	local two = x > 0
	if two then colY[2] = y end
	y = math.max(colY[1], colY[2], y)
	qmenu:SetWidth(two and (COL * 2) or COL)
	for i = n + 1, #qrows do qrows[i]:Hide() end
	for i = tn + 1, #qtitles do qtitles[i]:Hide() end
	qmenu:SetHeight(y + 4)
end

local function buildQuick()
	qmenu = CreateFrame("Frame", "AFOQuickMenu", UIParent)
	qmenu:SetWidth(580)
	qmenu:SetFrameStrata("DIALOG")
	qmenu:SetClampedToScreen(true)
	qmenu:EnableMouse(true)
	Theme.Window(qmenu, 26)
	tinsert(UISpecialFrames, "AFOQuickMenu")
	local title = qmenu:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 10, -7)
	title:SetText("Menu rapido")
	qmenu:Hide()
end

function Quick.Toggle(anchor)
	if not qmenu then buildQuick() end
	if qmenu:IsShown() then qmenu:Hide() return end
	qmenu:ClearAllPoints()
	if anchor then
		local x, y = anchor:GetCenter()
		local W, H = UIParent:GetWidth(), UIParent:GetHeight()
		local p = (y and y < H / 2 and "BOTTOM" or "TOP") .. (x and x > W / 2 and "RIGHT" or "LEFT")
		local rp = (y and y < H / 2 and "TOP" or "BOTTOM") .. (x and x > W / 2 and "RIGHT" or "LEFT")
		qmenu:SetPoint(p, anchor, rp, 0, (y and y < H / 2) and 6 or -6)
	else
		qmenu:SetPoint("CENTER")
	end
	qmenu:Show()
	Quick.Refresh()
end

ns.On("MINIMAP_UPDATE_TRACKING", function() pcall(Quick.Refresh) end)
-- Tasto destro sulla minimappa: i segnalini sopra (raccolta, missioni) si
-- prendono il click, quindi guardiamo noi quando il tasto destro viene
-- rilasciato con il mouse sopra la mappa.
do
	local watch = CreateFrame("Frame")
	local wasDown, startedOver = false, false
	watch:SetScript("OnUpdate", function()
		local down = IsMouseButtonDown("RightButton")
		if down and not wasDown then
			startedOver = Minimap and Minimap:IsVisible() and Minimap:IsMouseOver() or false
		elseif not down and wasDown then
			if startedOver and Minimap:IsMouseOver() then Quick.Toggle(Minimap) end
			startedOver = false
		end
		wasDown = down
	end)
end
ns.Command("rapido", "menu rapido: tracciamento e interruttori principali", function() Quick.Toggle() end)
