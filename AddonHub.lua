--------------------------------------------------------------------------------
-- All For One: Retail: gli altri add-on
--   Un posto solo per tutti: i pulsanti attorno alla minimappa spariscono e gli
--   add-on si aprono dal nostro menu (tasto destro sull'icona nel menu add-on
--   della minimappa, oppure /afo addon). /afo stato dice che cosa manca.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Hub = {}
ns.Hub = Hub

-- folder = cartella, slash = comando che apre la sua finestra.
Hub.addons = {
	{ group = "Mondo e raccolta", list = {
		{ folder = "WorldQuestTracker", name = "World Quest Tracker", slash = "/wqt" },
		{ folder = "RareScanner", name = "RareScanner", slash = "/rarescanner" },
		{ folder = "Leatrix_Maps", name = "Leatrix Maps", slash = "/ltm" },
		{ folder = "HandyNotes", name = "HandyNotes", slash = "/handynotes" },
		{ folder = "HandyNotes_TravelGuide", name = "HandyNotes: TravelGuide" },
		{ folder = "GatherMate2", name = "GatherMate2", slash = "/gathermate" },
	} },
	{ group = "Dungeon e raid", list = {
		{ folder = "DBM-Core", name = "Deadly Boss Mods", slash = "/dbm" },
		{ folder = "RaiderIO", name = "Raider.IO", slash = "/raiderio" },
		{ folder = "MythicDungeonTools", name = "Mythic Dungeon Tools", slash = "/mdt" },
	} },
	{ group = "Talenti e targhette", list = {
		{ folder = "ZugZug", name = "ZugZug Specs", slash = "/zugzug" },
		{ folder = "Platynator", name = "Platynator", slash = "/platynator" },
	} },
	{ group = "Oggetti e oro", list = {
		{ folder = "Pawn", name = "Pawn", slash = "/pawn" },
		{ folder = "Auctionator", name = "Auctionator", slash = "/auctionator" },
		{ folder = "Simulationcraft", name = "Simulationcraft", slash = "/simc" },
	} },
	{ group = "Errori", list = {
		{ folder = "BugSack", name = "BugSack", slash = "/bugsack" },
		{ folder = "!BugGrabber", name = "BugGrabber" },
	} },
}

-- La funzione registrata per un comando come "/dbm".
local function slashHandler(slash)
	if not slash then return end
	for key, fn in pairs(SlashCmdList) do
		local i = 1
		while type(_G["SLASH_" .. key .. i]) == "string" do
			if _G["SLASH_" .. key .. i]:lower() == slash then return fn end
			i = i + 1
		end
	end
end

local function state(folder)
	if not C_AddOns.DoesAddOnExist(folder) then return "missing" end
	if C_AddOns.IsAddOnLoaded(folder) then return "loaded" end
	return "off"
end

local function openAddon(a)
	if InCombatLockdown() then ns.Print("le finestre degli add-on si aprono fuori dal combattimento.") return end
	local fn = slashHandler(a.slash)
	if fn then Safe.Run(fn, a.args or "", ChatFrame1 and ChatFrame1.editBox) end
end

function Hub.OpenMenu()
	MenuUtil.CreateContextMenu(UIParent, function(_, root)
		root:CreateButton("Impostazioni di " .. ns.title, function() ns.Menu.Open() end)
		if ns.Enabled("fill") then root:CreateButton("Riordina le barre", function() ns.Fill.Toggle(false) end) end
		local free = ns.Enabled("talents") and ns.Talents.Points() or 0
		if free > 0 then root:CreateButton("Metti i talenti (" .. free .. ")", function() ns.Talents.Fill() end) end
		for _, g in ipairs(Hub.addons) do
			local titled = false
			for _, a in ipairs(g.list) do
				if state(a.folder) == "loaded" and slashHandler(a.slash) then
					if not titled then
						titled = true
						root:CreateDivider()
						root:CreateTitle(g.group)
					end
					root:CreateButton(a.name, function() openAddon(a) end)
				end
			end
		end
	end)
end

ns.Command("addon", "menu con tutti gli add-on", Hub.OpenMenu)

ns.Command("stato", "quali add-on ci sono e quali mancano", function()
	local LABEL = {
		loaded = Theme.Hex(Theme.colors.done) .. "attivo|r",
		off = "|cffffd100installato ma spento|r",
		missing = "|cffff5555non installato|r",
	}
	ns.Print("add-on collegati:")
	for _, g in ipairs(Hub.addons) do
		for _, a in ipairs(g.list) do
			local s = state(a.folder)
			local v = s ~= "missing" and C_AddOns.GetAddOnMetadata(a.folder, "Version")
			print("  " .. a.name .. ": " .. LABEL[s] .. (v and Theme.Muted(" " .. v) or ""))
		end
	end
end)

--------------------------------------------------------------------------------
-- Pulsanti attorno alla minimappa (creati con LibDBIcon)
--------------------------------------------------------------------------------

local hooked = {}

local function collectButtons()
	local lib = LibStub and LibStub("LibDBIcon-1.0", true)
	if not lib then return end
	for _, name in ipairs(lib:GetButtonList()) do
		local b = lib:GetMinimapButton(name)
		if b and not hooked[b] then
			hooked[b] = true
			b:HookScript("OnShow", function(self) if ns.db.hub.enabled then self:Hide() end end)
		end
		if b then
			if ns.db.hub.enabled then b:Hide() elseif not (b.db and b.db.hide) then b:Show() end
		end
	end
end

ns.OnLogin(function()
	-- Alcuni add-on creano il pulsante in ritardo.
	for _, delay in ipairs({ 1, 5, 15 }) do C_Timer.After(delay, collectButtons) end
	-- La vocina di BugSack a ogni errore: spenta una volta sola.
	if not ns.db.bugSackMuted and type(BugSackDB) == "table" then
		ns.db.bugSackMuted = true
		BugSackDB.mute = true
	end
	-- World Quest Tracker ha una sua lista, nello stesso posto della nostra.
	-- Senza, un click su una missione mondiale la affida al gioco: la vedi nel
	-- nostro tracker e la freccia ti ci porta. Una volta sola, poi decidi tu.
	C_Timer.After(2, function()
		local wqt = WorldQuestTrackerAddon
		local profile = wqt and wqt.db and wqt.db.profile
		if ns.db.wqtListOff or not profile or not ns.db.tracker.enabled then return end
		ns.db.wqtListOff = true
		profile.use_tracker = false
		Safe.Call(wqt.RefreshTrackerAnchor)
	end)
end)

ns.Module({
	key = "hub", group = "Interfaccia", name = "Minimappa pulita", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
	desc = "Toglie i pulsanti degli altri add-on attorno alla minimappa: resta solo il nostro. Gli altri li apri col tasto destro.",
	onChange = collectButtons,
	options = { { type = "button", label = "Quali add-on ho", click = function() ns.commands.stato() end } },
})

--------------------------------------------------------------------------------
-- RareScanner: spento di partenza, si accende da qui. Il gioco carica o toglie
-- un add-on solo con /reload o al prossimo accesso.
--------------------------------------------------------------------------------

local RARES = "RareScanner"

local function raresExist() return C_AddOns.DoesAddOnExist(RARES) and true or false end

-- Acceso nell'elenco AddOn del gioco, per questo personaggio?
local function raresOn()
	local state = Safe.Call(C_AddOns.GetAddOnEnableState, RARES, Safe.Value(UnitGUID("player")))
	return (state or 0) > 0
end

-- Senza personaggio il gioco lo cambia per tutti. ns.char.rares ricorda l'ultima
-- scelta applicata qui.
local function applyRares()
	local on = ns.db.rares.enabled
	if not raresExist() then return end
	Safe.Call(on and C_AddOns.EnableAddOn or C_AddOns.DisableAddOn, RARES)
	if raresOn() ~= on then
		Safe.Call(on and C_AddOns.EnableAddOn or C_AddOns.DisableAddOn, RARES, Safe.Value(UnitGUID("player")))
	end
	Safe.Call(C_AddOns.SaveAddOns)
	ns.char.rares = on
	ns.modules.rares.pending = (C_AddOns.IsAddOnLoaded(RARES) and true or false) ~= on
end

local function raresMessage()
	local text = "avvisi di rari e tesori " .. (ns.db.rares.enabled and "accesi" or "spenti")
	ns.Print(text .. (ns.modules.rares.pending and ": vale dal prossimo /reload." or "."))
end

ns.OnLogin(function()
	if not raresExist() then return end
	local now = raresOn()
	-- Se l'hai cambiato dall'elenco AddOn del gioco, vale quella scelta.
	if ns.char.rares ~= nil and now ~= ns.char.rares then
		ns.db.rares.enabled, ns.char.rares = now, now
	elseif now ~= ns.db.rares.enabled then
		applyRares()
		C_Timer.After(4, raresMessage)
	else
		ns.char.rares = now
	end
end)

ns.Command("rari", "accende o spegne gli avvisi di rari e tesori", function()
	if not raresExist() then ns.Print("RareScanner non è installato.") return end
	ns.SetEnabled("rares", not ns.db.rares.enabled)
	raresMessage()
end)

ns.Module({
	key = "rares", group = "Mondo", name = "Rari e tesori", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", reload = true,
	desc = "Avvisa con un riquadro e un suono quando c'è un mostro raro, un tesoro o un evento vicino, e li segna sulla mappa. È l'add-on RareScanner: si accende e si spegne ricaricando l'interfaccia.",
	available = raresExist,
	onChange = applyRares,
	options = { { type = "button", label = "Opzioni di RareScanner", click = function()
		if C_AddOns.IsAddOnLoaded(RARES) then openAddon({ slash = "/rarescanner" }) else ns.Print("accendilo e ricarica l'interfaccia, poi le opzioni si aprono da qui.") end
	end } },
})
