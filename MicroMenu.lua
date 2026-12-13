--------------------------------------------------------------------------------
-- All For One: barra dei menu
--   Personaggio, spellbook, talenti, professioni, missioni, gilda, amici,
--   gruppi, collezioni, menu di gioco e borse in una barra sottile con icone
--   semplici. Ogni pulsante "clicca" quello di Blizzard in modo sicuro, quindi
--   funziona anche in combattimento esattamente come l'originale.
--   Il menu di Blizzard e le borse in basso a destra vengono nascosti.
--   /afo unlock per spostarla; tasto destro sulla maniglia per girarla
--   in verticale o orizzontale.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Micro = {}
ns.MicroMenu = Micro

local ICONS = ns.mediaPath .. "Icons\\"

-- Pulsante di Blizzard -> icona e nome. L'ordine è quello della barra.
local ENTRIES = {
	{ "CharacterMicroButton", "character", "Personaggio" },
	{ "SpellbookMicroButton", "spellbook", "Spellbook" },
	{ "PlayerSpellsMicroButton", "spellbook", "Spell e talenti" },
	{ "TalentMicroButton", "talents", "Talenti" },
	{ "ProfessionMicroButton", "professions", "Professioni" },
	{ "QuestLogMicroButton", "quests", "Missioni" },
	{ "WorldMapMicroButton", "map", "Mappa" },
	{ "AchievementMicroButton", "achievements", "Imprese" },
	{ "GuildMicroButton", "guild", "Gilda" },
	{ "SocialsMicroButton", "social", "Amici" },
	{ "LFDMicroButton", "lfg", "Cerca gruppo" },
	{ "PVPMicroButton", "pvp", "PvP" },
	{ "CollectionsMicroButton", "collections", "Collezioni" },
	{ "StoreMicroButton", "store", "Negozio" },
	{ "HelpMicroButton", "help", "Aiuto" },
	{ "MainMenuMicroButton", "menu", "Menu di gioco" },
}

-- Su Forever il nome del pulsante non sempre dice cosa fa: icona e nome
-- li scegliamo dal comando che il pulsante esegue davvero (commandName).
local BY_COMMAND = {
	TOGGLECHARACTER0 = { "character", "Personaggio" },
	TOGGLESPELLBOOK = { "spellbook", "Spellbook" },
	TOGGLEPLAYERSPELLS = { "spellbook", "Spell e talenti" },
	TOGGLETALENTS = { "talents", "Talenti" },
	TOGGLEPROFESSIONBOOK = { "professions", "Professioni" },
	TOGGLEQUESTLOG = { "quests", "Missioni" },
	TOGGLEWORLDMAP = { "map", "Mappa" },
	TOGGLEACHIEVEMENT = { "achievements", "Imprese" },
	TOGGLEGUILDTAB = { "guild", "Gilda" },
	TOGGLESOCIAL = { "social", "Amici" },
	TOGGLEGROUPFINDER = { "lfg", "Cerca gruppo" },
	TOGGLELFGPARENT = { "lfg", "Cerca gruppo" },
	TOGGLECHARACTER4 = { "pvp", "PvP" },
	TOGGLEPVP = { "pvp", "PvP" },
	TOGGLECOLLECTIONS = { "collections", "Collezioni" },
	TOGGLEGAMEMENU = { "menu", "Menu di gioco" },
}
-- Pulsanti che su Forever vanno in errore da soli.
local BROKEN = { TOGGLEENCOUNTERJOURNAL = true, TOGGLEHOUSINGDASHBOARD = true,
	EJMicroButton = true, HousingMicroButton = true }

local function cleanLabel(text)
	if type(text) ~= "string" then return nil end
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s*%b()", "")
	return text ~= "" and text or nil
end

local BLIZZARD = { "MicroMenuContainer", "MicroMenu", "BagsBar", "MicroButtonAndBagsBar" }

local bar, more
local items = {}
-- Icone sempre in vista; le altre stanno nella tendina "Altro".
local PRIMARY = { character = true, spellbook = true, talents = true, collections = true, bags = true, more = true,
	journal = true }

local function hideBlizzard()
	if InCombatLockdown() then ns.AfterCombat(hideBlizzard) return end
	for _, n in ipairs(BLIZZARD) do
		local f = _G[n]
		if f and f.SetAlpha then
			f:SetAlpha(0)
			pcall(f.EnableMouse, f, false)
			if not f.afoHidden then
				f.afoHidden = true
				hooksecurefunc(f, "SetAlpha", function(self, a)
					if ns.db.micro.enabled and a and a > 0 then self:SetAlpha(0) end
				end)
			end
		end
	end
	-- I singoli pulsanti restano cliccabili dal codice ma non dal mouse.
	for _, e in ipairs(ENTRIES) do
		local b = _G[e[1]]
		if b then pcall(b.EnableMouse, b, false) end
	end
	for _, n in ipairs({ "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
		"CharacterBag2Slot", "CharacterBag3Slot", "CharacterReagentBag0Slot", "BagBarExpandToggle" }) do
		local b = _G[n]
		if b then pcall(b.EnableMouse, b, false) end
	end
end

local function layout()
	if InCombatLockdown() then ns.AfterCombat(layout) return end
	local size, gap = ns.db.micro.size or 32, 4
	local vertical = ns.db.micro.vertical
	local perRow = ns.db.micro.perRow
	local list, extra = {}, {}
	for _, item in ipairs(items) do
		if item.secondary then extra[#extra + 1] = item else list[#list + 1] = item end
	end
	-- Tendina: righe con icona e nome.
	if more then
		for i, item in ipairs(extra) do
			item:ClearAllPoints()
			item:SetSize(200, 30)
			item:SetPoint("TOPLEFT", more, "TOPLEFT", 6, -32 - (i - 1) * 32)
			item.icon:ClearAllPoints()
			item.icon:SetSize(20, 20)
			item.icon:SetPoint("LEFT", 6, 0)
			item.label:ClearAllPoints()
			item.label:SetPoint("LEFT", item.icon, "RIGHT", 10, 0)
		end
		more:SetSize(212, 38 + #extra * 32)
	end
	local items = list
	if perRow and perRow > 0 and not vertical then
		local cols = math.min(perRow, #items)
		for i, item in ipairs(items) do
			item:ClearAllPoints()
			item:SetSize(size, size)
			local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
			item:SetPoint("TOPLEFT", bar, "TOPLEFT", 4 + col * (size + gap), -4 - row * (size + gap))
		end
		local rows = math.ceil(#items / cols)
		bar:SetSize(8 + cols * size + (cols - 1) * gap, 8 + rows * size + (rows - 1) * gap)
		return
	end
	local n = 0
	for _, item in ipairs(items) do
		item:ClearAllPoints()
		item:SetSize(size, size)
		if vertical then
			item:SetPoint("TOP", bar, "TOP", 0, -4 - n * (size + gap))
		else
			item:SetPoint("LEFT", bar, "LEFT", 4 + n * (size + gap), 0)
		end
		n = n + 1
	end
	local long = 8 + n * size + (n - 1) * gap
	if vertical then bar:SetSize(size + 8, long) else bar:SetSize(long, size + 8) end
end

function Micro.Layout() layout() end

-- Puntino quando un menu ha qualcosa di nuovo (es. punti talento).
local function updateAlerts()
	for _, item in ipairs(items) do
		local blizz = item.blizz
		local alert = false
		if blizz then
			pcall(function()
				alert = (blizz.Flash and blizz.Flash:IsShown())
					or (blizz.FlashBorder and blizz.FlashBorder:IsShown())
					or (blizz.NotificationOverlay and blizz.NotificationOverlay:IsShown())
			end)
			local enabled = true
			pcall(function() enabled = blizz:IsEnabled() end)
			item.icon:SetAlpha(enabled and 1 or 0.35)
		end
		item.dot:SetShown(alert and true or false)
	end
end

local function createItem(name, icon, label, blizz, onClick, key)
	key = key or icon
	local secondary = not PRIMARY[key]
	local b = CreateFrame("Button", "AFOMicro" .. name, secondary and more or bar, "SecureActionButtonTemplate")
	b.blizz = blizz
	b.secondary = secondary
	-- Il modello sicuro sceglie pressione o rilascio in base all'impostazione
	-- del gioco: registrando solo il rilascio, con "lancia alla pressione"
	-- attiva il click veniva ignorato (per questo non si apriva nulla).
	b:RegisterForClicks("AnyUp", "AnyDown")
	-- Solo click sicuri: aprire le finestre di Blizzard direttamente dal
	-- codice dell'add-on su Forever manda in errore le finestre stesse.
	if blizz then
		b:SetAttribute("type", "click")
		b:SetAttribute("clickbutton", blizz)
	end
	if onClick then
		b:HookScript("OnClick", function(self, button, down)
			if down == false or down == nil then onClick(self, button) end
		end)
	end

	-- Quadrotto scuro incassato, come le icone del tema.
	local sq = b:CreateTexture(nil, "BACKGROUND")
	sq:SetTexture(Theme.white)
	local bc = Theme.colors.button
	sq:SetVertexColor(bc[1], bc[2], bc[3], 0.95)
	sq:SetAllPoints()
	Theme.Bevel(b, 0.1)
	local hl = b:CreateTexture(nil, "BORDER")
	hl:SetTexture(Theme.white)
	hl:SetVertexColor(1, 1, 1, 0.08)
	hl:SetPoint("TOPLEFT", 1, -1)
	hl:SetPoint("BOTTOMRIGHT", -1, 1)
	hl:Hide()

	local tex = b:CreateTexture(nil, "ARTWORK")
	tex:SetTexture(ICONS .. icon .. ".tga")
	tex:SetPoint("TOPLEFT", 6, -6)
	tex:SetPoint("BOTTOMRIGHT", -6, 6)
	local m = Theme.colors.text
	tex:SetVertexColor(m[1], m[2], m[3], 1)
	b.icon = tex
	b.label = b:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(b.label, 13, "", true)
	b.label:SetText(label)
	b.label:SetTextColor(m[1], m[2], m[3])
	b.label:SetShown(secondary)

	local dot = b:CreateTexture(nil, "OVERLAY")
	dot:SetTexture(Theme.white)
	local a = Theme.colors.accent
	dot:SetVertexColor(a[1], a[2], a[3], 1)
	dot:SetSize(5, 5)
	dot:SetPoint("TOPRIGHT", -2, -2)
	dot:Hide()
	b.dot = dot

	b:SetScript("OnEnter", function(self)
		hl:Show()
		tex:SetVertexColor(a[1], a[2], a[3], 1)
		GameTooltip:SetOwner(self, ns.db.micro.vertical and "ANCHOR_LEFT" or "ANCHOR_TOP")
		local key = blizz and blizz.tooltipText
		GameTooltip:AddLine(type(key) == "string" and key ~= "" and key or label, 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		hl:Hide()
		tex:SetVertexColor(m[1], m[2], m[3], 1)
		GameTooltip:Hide()
	end)
	items[#items + 1] = b
	return b
end

local function build()
	bar = CreateFrame("Frame", "AFOMicroMenu", UIParent)
	-- Tendina "Altro" con i menu meno usati.
	more = CreateFrame("Frame", "AFOMicroMore", UIParent)
	more:SetFrameStrata("DIALOG")
	more:SetClampedToScreen(true)
	more:EnableMouse(true)
	Theme.Window(more, 24)
	local mt = more:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(mt, 14)
	mt:SetPoint("TOPLEFT", 12, -7)
	mt:SetText("Altro")
	more:Hide()
	tinsert(UISpecialFrames, "AFOMicroMore")
	bar:SetFrameStrata("MEDIUM")
	bar:SetClampedToScreen(true)
	bar:SetMovable(true)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	ns.RestorePoint(bar, ns.db.micro.point, { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -8, 24 })
	bar:SetScript("OnDragStart", function(self)
		if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.micro.point = ns.SavePoint(self)
	end)
	bar:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" and not ns.db.locked then
			ns.db.micro.vertical = not ns.db.micro.vertical
			layout()
		end
	end)

	-- Solo i pulsanti che il gioco mostra davvero: quelli nascosti su
	-- Forever (funzioni non disponibili) andrebbero in errore. Se al login
	-- il menu non è ancora pronto (quasi tutti nascosti) li teniamo tutti.
	local shown = 0
	for _, e in ipairs(ENTRIES) do
		local blizz = _G[e[1]]
		if blizz and blizz.IsShown and blizz:IsShown() then shown = shown + 1 end
	end
	-- Elenco dei pulsanti: quello ufficiale del gioco se c'è, altrimenti il nostro.
	local names = {}
	if type(MICRO_BUTTONS) == "table" then
		for _, n in ipairs(MICRO_BUTTONS) do names[#names + 1] = n end
	end
	for _, e in ipairs(ENTRIES) do
		if not tContains(names, e[1]) then names[#names + 1] = e[1] end
	end
	local byName = {}
	for _, e in ipairs(ENTRIES) do byName[e[1]] = e end
	local seen = {}
	for _, n in ipairs(names) do
		local blizz = _G[n]
		local cmd = blizz and blizz.commandName
		local key = cmd or n
		if blizz and blizz.GetObjectType and not BROKEN[n] and not (cmd and BROKEN[cmd]) and not seen[key]
			and (shown < 4 or blizz:IsShown()) then
			seen[key] = true
			local known = (cmd and BY_COMMAND[cmd]) or (n == "HelpMicroButton" and { "help", "Aiuto" })
				or (n == "StoreMicroButton" and { "store", "Negozio" })
			local fallback = byName[n]
			local icon = known and known[1] or (fallback and fallback[2]) or "menu"
			local label = known and known[2] or cleanLabel(blizz.tooltipText) or (fallback and fallback[3]) or n
			createItem(n, icon, label, blizz)
		end
	end
	-- Borse: non sono protette, basta aprirle.
	-- Pulsanti degli altri add-on (tolti dalla minimappa).
	createItem("Quick", "map", "Menu rapido (tracciamento, opzioni)", nil, function()
		if ns.Quick then ns.Quick.Toggle(AFOMicroMenu) end
	end, "quick")
	createItem("ClickCast", "spellbook", "Cure al click", nil, function()
		if ns.ClickCast then ns.ClickCast.Toggle() end
	end, "clickcast")
	-- Dungeon Journal (add-on a parte): pulsante solo se è caricato.
	if C_AddOns and C_AddOns.IsAddOnLoaded("ForeverDungeonJournal") then
		createItem("Journal", "journal", "Dungeon Journal (boss, bottino, missioni)", nil, function(self, button)
			local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
			local obj = ldb and ldb:GetDataObjectByName("ForeverDungeonJournal")
			if obj and obj.OnClick then pcall(obj.OnClick, self, button) end
		end)
	end
	createItem("Addons", "addons", "Add-on", nil, function(self)
		if ns.Integrations then ns.Integrations.ToggleFlyout(self) end
	end)
	if ns.db.bags.enabled then
		createItem("Bags", "bags", "Borse", nil, function() if ns.Bags then ns.Bags.Toggle() end end)
	elseif MainMenuBarBackpackButton then
		createItem("Bags", "bags", "Borse", MainMenuBarBackpackButton)
	end

	createItem("More", "menu", "Altro", nil, function(self)
		if InCombatLockdown() then ns.Print("la tendina Altro non si apre in combattimento.") return end
		more:ClearAllPoints()
		more:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", 0, 8)
		more:SetShown(not more:IsShown())
	end, "more")
	-- Dopo un click nella tendina, la tendina si chiude.
	for _, item in ipairs(items) do
		if item.secondary then
			item:HookScript("OnClick", function() if not InCombatLockdown() then C_Timer.After(0, function() more:Hide() end) end end)
		end
	end
	ns.RegisterMover(bar, "Menu")
	ns.Listen("POSITIONS_RESET", function()
		ns.db.micro.point = nil
		ns.RestorePoint(bar, nil, { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -8, 24 })
	end)
	layout()
	updateAlerts()
	C_Timer.NewTicker(1, updateAlerts)
end

ns.OnLogin(function()
	if (ns.db.micro.size or 26) < 32 then ns.db.micro.size = 32 end
	if not ns.db.micro.enabled then return end
	if InCombatLockdown() then ns.AfterCombat(function() build() hideBlizzard() end) return end
	build()
	hideBlizzard()
	C_Timer.After(2, hideBlizzard)
end)

ns.Toggle("Barre delle spell", "Barra dei menu nuova (al posto di quella di Blizzard e delle borse)", "micro", "enabled",
	function() ns.Print("Serve /reload per applicare.") end, "Serve /reload. Da sbloccato, tasto destro la gira in verticale.")
ns.Toggle("Barre delle spell", "Barra dei menu verticale", "micro", "vertical", function() if bar then layout() end end)
