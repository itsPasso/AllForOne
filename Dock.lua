--------------------------------------------------------------------------------
-- All For One: impaginazione dello schermo
--   * In basso una fascia scura sfumata dietro barre delle spell, XP e menu:
--     li tiene insieme visivamente e li stacca dal gioco senza coprirlo.
--   * In alto una sfumatura leggera dietro la barra info.
--   Sono solo sfondi: non prendono il mouse e non coprono niente.
--   Dalla 0.13 le posizioni di partenza di barre, XP, menu e borse sono
--   pensate insieme (una volta sola vengono rimesse a posto).
--------------------------------------------------------------------------------

local _, ns = ...
local Theme = ns.Theme

local Dock = {}
ns.Dock = Dock

local LAYOUT_VERSION = 4

local function gradient(tex, bottomAlpha, topAlpha)
	local ok = false
	if CreateColor and tex.SetGradient then
		ok = pcall(tex.SetGradient, tex, "VERTICAL", CreateColor(0, 0, 0, bottomAlpha), CreateColor(0, 0, 0, topAlpha))
	end
	if not ok then
		tex:SetColorTexture(0, 0, 0, (bottomAlpha + topAlpha) / 2)
	end
end

local bottom, top

local function build()
	bottom = CreateFrame("Frame", "AFODockBottom", UIParent)
	bottom:SetFrameStrata("BACKGROUND")
	bottom:SetFrameLevel(0)
	bottom:EnableMouse(false)
	bottom:SetPoint("BOTTOMLEFT")
	bottom:SetPoint("BOTTOMRIGHT")
	bottom:SetHeight(ns.db.dock.bottomHeight or 150)
	local t = bottom:CreateTexture(nil, "BACKGROUND")
	t:SetTexture(Theme.white)
	t:SetAllPoints()
	gradient(t, 0.7, 0)

	top = CreateFrame("Frame", "AFODockTop", UIParent)
	top:SetFrameStrata("BACKGROUND")
	top:SetFrameLevel(0)
	top:EnableMouse(false)
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(40)
	local tt = top:CreateTexture(nil, "BACKGROUND")
	tt:SetTexture(Theme.white)
	tt:SetAllPoints()
	gradient(tt, 0, 0.45)

	bottom:SetShown(ns.db.dock.enabled)
	top:SetShown(ns.db.dock.enabled)
end

-- Una sola volta: posizioni di partenza coordinate (le tue modifiche
-- successive restano).
ns.OnInit(function()
	if (ns.db.layoutVersion or 0) >= LAYOUT_VERSION then return end
	ns.db.layoutVersion = LAYOUT_VERSION
	ns.db.xp.point = nil
	ns.db.xp.alwaysText = true
	ns.db.info.point = nil
	ns.db.micro.point = nil
	ns.db.micro.vertical = false
	ns.db.bags.point = nil
	for _, c in pairs(ns.db.actionbars or {}) do
		if type(c) == "table" then c.point = nil end
	end
end)

ns.OnLogin(function() build() end)

ns.Toggle("Generale", "Fasce scure sfumate in alto e in basso dietro barre e menu", "dock", "enabled", function(v)
	if bottom then bottom:SetShown(v) top:SetShown(v) end
end)

--------------------------------------------------------------------------------
-- All For One: console in basso
--   Tutta l'interfaccia in una fascia bassa, il resto dello schermo libero:
--     [chat] [3 file di spell] [minimappa] [3 file di spell] [info + menu]
--   ritratti di te e del bersaglio appoggiati sopra le spell, barra XP sul
--   fondo. Le spell a esagono si incastrano a nido d'ape.
--   Le misure si calcolano dalla larghezza dello schermo.
--   /afo console        rimette tutto al suo posto
--   /afo console off    torna alla disposizione libera
--------------------------------------------------------------------------------

do

local Console = {}
ns.Console = Console

local PAD, GAP_SIDE, MARGIN = 8, 12, 10
local SIDE_MIN = 300

local dock, bay, mapHolder
local applying = false

--------------------------------------------------------------------------------
-- Misure
--------------------------------------------------------------------------------

local function metrics()
	local W = UIParent:GetWidth()
	local xpH = (AFOExperienceBar and AFOExperienceBar:IsShown() and AFOExperienceBar:GetHeight()) or 0
	local hex = Theme.UseHex()
	local m = { W = W, xpH = xpH, hex = hex }
	m.map = 172
	-- Spazio per ogni gruppo di spell, lasciando chat e menu ai lati.
	local groupW = (W - m.map - 2 * GAP_SIDE - 2 * (SIDE_MIN + GAP_SIDE + MARGIN)) / 2
	local S
	if hex then
		-- Esagono largo 0,84 della casella: passo orizzontale 0,84 S + 2.
		S = math.floor(((groupW / 12.5) - 2) / 0.84)
	else
		S = math.floor((groupW - 11 * 2) / 12)
	end
	m.S = math.max(32, math.min(46, S))
	if hex then
		m.spacing = math.floor(0.84 * m.S + 2 - m.S + 0.5)    -- negativo: si incastrano
		m.rowPitch = math.floor(0.97 * m.S * 0.75 + 2 + 0.5) -- file a nido d'ape
		m.shift = math.floor((m.S + m.spacing) / 2 + 0.5)
	else
		m.spacing = 2
		m.rowPitch = m.S + 2
		m.shift = 0
	end
	m.groupW = 12 * m.S + 11 * m.spacing + m.shift
	m.groupH = m.S + 2 * m.rowPitch
	m.dockH = m.groupH + 2 * PAD
	m.top = xpH + m.dockH
	m.inner = m.map / 2 + GAP_SIDE -- distanza dal centro dei gruppi di spell
	m.sideW = (W - m.map) / 2 - GAP_SIDE - m.groupW - GAP_SIDE - MARGIN
	return m
end

--------------------------------------------------------------------------------
-- Disegno della fascia
--------------------------------------------------------------------------------

-- Fondo della console: trasparente, più scuro in basso, con un filo di
-- grana. Niente tagli: è una fascia, non una finestra.
local function plate(parent, bottomA, topA)
	local t = parent:CreateTexture(nil, "BACKGROUND")
	t:SetColorTexture(1, 1, 1, 1)
	local ok = CreateColor and t.SetGradient and pcall(t.SetGradient, t, "VERTICAL",
		CreateColor(0.025, 0.022, 0.04, bottomA), CreateColor(0.05, 0.045, 0.075, topA))
	if not ok then t:SetColorTexture(0.035, 0.032, 0.05, (bottomA + topA) / 2) end
	Theme.Grain(parent, "BACKGROUND", 1, 0.5)
	return t
end

local function buildDock()
	dock = CreateFrame("Frame", "AFOConsole", UIParent)
	dock:SetFrameStrata("BACKGROUND")
	dock:SetFrameLevel(1)
	dock:EnableMouse(false)
	dock.bg = plate(dock, 0.62, 0.22)
	dock.bg:SetAllPoints()
	-- Filo viola sul bordo alto.
	local a = Theme.colors.accent
	dock.line = dock:CreateTexture(nil, "BORDER")
	dock.line:SetColorTexture(a[1], a[2], a[3], 0.22)
	dock.line:SetPoint("TOPLEFT")
	dock.line:SetPoint("TOPRIGHT")
	dock.line:SetHeight(1)

	-- Rialzo al centro per la minimappa.
	bay = CreateFrame("Frame", "AFOConsoleBay", UIParent)
	bay:SetFrameStrata("BACKGROUND")
	bay:SetFrameLevel(2)
	bay:EnableMouse(false)
	bay.bg = plate(bay, 0.75, 0.55)
	bay.bg:SetAllPoints()
	bay.line = bay:CreateTexture(nil, "BORDER")
	bay.line:SetColorTexture(a[1], a[2], a[3], 0.45)
	bay.line:SetPoint("TOPLEFT", 0, 0)
	bay.line:SetPoint("TOPRIGHT", 0, 0)
	bay.line:SetHeight(1)

	mapHolder = CreateFrame("Frame", "AFOConsoleMap", UIParent)
	mapHolder:SetFrameStrata("LOW")
end

--------------------------------------------------------------------------------
-- Minimappa al centro
--------------------------------------------------------------------------------

local function placeMinimap(m)
	if not Minimap then return end
	applying = true
	mapHolder:ClearAllPoints()
	mapHolder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, m.xpH + 6)
	mapHolder:SetSize(m.map, m.map)
	if Minimap:GetParent() ~= mapHolder then pcall(Minimap.SetParent, Minimap, mapHolder) end
	Minimap:ClearAllPoints()
	Minimap:SetPoint("CENTER", mapHolder, "CENTER")
	Minimap:SetSize(m.map, m.map)
	Minimap:SetFrameStrata("LOW")
	pcall(Minimap.SetScale, Minimap, 1)
	-- Il resto del gruppo della minimappa (nome zona, pulsanti) sparisce:
	-- zona, ora e posta sono nel pannello info.
	if MinimapCluster then
		MinimapCluster:SetAlpha(0)
		for _, c in ipairs({ MinimapCluster:GetChildren() }) do
			if c ~= Minimap and c.EnableMouse then pcall(c.EnableMouse, c, false) end
		end
	end
	applying = false
end

local hooked = false
local function hookMinimap()
	if hooked or not Minimap then return end
	hooked = true
	-- Se il gioco rimette la minimappa al suo posto (modalità modifica,
	-- cambio zona) la riportiamo al centro.
	local function back()
		if applying or not ns.db.console.enabled then return end
		C_Timer.After(0, function() if not InCombatLockdown() then placeMinimap(metrics()) end end)
	end
	hooksecurefunc(Minimap, "SetPoint", back)
	hooksecurefunc(Minimap, "SetParent", back)
end

--------------------------------------------------------------------------------
-- Barre del famiglio e delle posture: appoggiate sopra la console, ai lati
--------------------------------------------------------------------------------

-- Ogni pezzo di Blizzard (barra del famiglio, posture, buff, debuff) sta
-- dentro un "supporto" nostro che puoi spostare con /afo unlock.
local holders, blizzIn = {}, {}

local function holder(key, label, w, h)
	local f = holders[key]
	if f then return f end
	f = CreateFrame("Frame", "AFOHolder" .. key, UIParent)
	f:SetSize(w, h)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:EnableMouse(not ns.db.locked)
	f:SetScript("OnDragStart", function(self) if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.console.points = ns.db.console.points or {}
		ns.db.console.points[key] = ns.SavePoint(self)
	end)
	ns.RegisterMover(f, label)
	holders[key] = f
	return f
end
ns.Listen("LOCK_CHANGED", function(locked)
	for _, f in pairs(holders) do f:EnableMouse(not locked) end
end)

local function placeHolder(key, fallback)
	local saved = ns.db.console.points and ns.db.console.points[key]
	ns.RestorePoint(holders[key], saved, fallback)
end

-- In combattimento i pezzi protetti non si possono spostare: ci riproviamo
-- appena finisce (prima restavano dove li aveva messi il gioco).
local function canMove(frame)
	if not InCombatLockdown() then return true end
	local ok, prot = pcall(frame.IsProtected, frame)
	return ok and not prot
end

local function putIn(frame, f, point)
	if not frame then return end
	if not canMove(frame) then
		blizzIn[frame] = { f, point }
		if not frame.afoPending then
			frame.afoPending = true
			ns.AfterCombat(function() frame.afoPending = nil putIn(frame, f, point) end)
		end
		return
	end
	blizzIn[frame] = { f, point }
	applying = true
	pcall(function()
		-- I totem hanno SetPoint "bloccato" (vedi placeTotems): usiamo l'originale.
		local clear = frame.afoClearAllPoints or frame.ClearAllPoints
		local setPoint = frame.afoSetPoint or frame.SetPoint
		clear(frame)
		setPoint(frame, point, f, point, 0, 0)
	end)
	applying = false
	if not frame.afoConsoleHook then
		frame.afoConsoleHook = true
		hooksecurefunc(frame, "SetPoint", function(self)
			if applying or not ns.db.console.enabled then return end
			C_Timer.After(0, function()
				local s = blizzIn[self]
				if s then putIn(self, s[1], s[2]) end
			end)
		end)
	end
end

-- Barra dei totem dello sciamano (il nome cambia tra le versioni del client):
-- in un supporto suo, sopra le spell a sinistra, spostabile come gli altri.
local TOTEM_FRAMES = { "MultiCastActionBarFrame", "TotemFrame", "TotemBar" }
local function totemFrame()
	for _, name in ipairs(TOTEM_FRAMES) do
		local f = _G[name]
		if f and type(f) == "table" and f.SetPoint then return f, name end
	end
end
-- Barre di totem, famiglio (warlock, cacciatore, mago, DK...) e posture:
-- in combattimento il gioco le sposta e le ingrandisce (nuovo genitore o
-- nuova scala), e lì non possiamo rimetterle a posto. Come fa Bartender:
-- messe al loro posto, posizione, genitore e scala non si cambiano più
-- (noi usiamo le funzioni originali, salvate qui).
local function lockInPlace(f, into, point)
	if not f then return end
	pcall(function()
		f.ignoreFramePositionManager = true
		if f.SetMovable then f:SetMovable(true) end
		if f.SetUserPlaced then f:SetUserPlaced(true) end
	end)
	putIn(f, into, point)
	if f.afoTotemLocked or InCombatLockdown() then return end
	pcall(function()
		f.afoSetPoint, f.afoClearAllPoints = f.SetPoint, f.ClearAllPoints
		local noop = function() end
		f.SetPoint, f.ClearAllPoints, f.SetParent, f.SetScale, f.SetAllPoints = noop, noop, noop, noop, noop
		-- La Modalità modifica la chiama su questa barra anche in combattimento:
		-- dopo il blocco qui sopra il gioco la segnala come azione vietata.
		f.SetClampRectInsets = noop
		f.afoTotemLocked = true
	end)
	putIn(f, into, point)
end

local function placeTotems(fallback)
	local f = totemFrame()
	if not f then return end
	local w = math.max(120, (f.GetWidth and f:GetWidth()) or 200)
	holder("Totem", "Totem", w, 40)
	placeHolder("Totem", fallback)
	lockInPlace(f, holders.Totem, "BOTTOMLEFT")
end
ns.Command("totemdiag", "dove sono le barre dei totem (sciamano)", function()
	for _, name in ipairs(TOTEM_FRAMES) do
		local f = _G[name]
		if f and type(f) == "table" and f.GetPoint then
			local ok, p, rel, rp, x, y = pcall(f.GetPoint, f, 1)
			ns.Print(name .. ": " .. (f:IsShown() and "visibile" or "nascosta") .. ", " .. tostring(p) .. " su " .. tostring(rel and rel.GetName and rel:GetName() or rel) .. " " .. tostring(x) .. "," .. tostring(y)
				.. ", scala " .. string.format("%.2f", f:GetEffectiveScale()) .. ", genitore " .. tostring(f:GetParent() and f:GetParent():GetName())
				.. (f.afoTotemLocked and ", bloccata" or ""))
		else
			ns.Print(name .. ": non esiste")
		end
	end
end)

--------------------------------------------------------------------------------
-- Chat a sinistra
--------------------------------------------------------------------------------

local function placeChat(m)
	local cf = ChatFrame1
	if not cf then return end
	-- Dentro lo spazio a sinistra, senza arrivare alle spell.
	local w = math.max(200, m.sideW - 16)
	local bottom = m.xpH + 26 -- spazio per la riga in cui scrivi
	local h = math.max(80, m.top - PAD - bottom)
	pcall(function()
		cf:ClearAllPoints()
		cf:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", MARGIN + 6, bottom)
		cf:SetSize(w - 12, h)
		if cf.SetUserPlaced then cf:SetUserPlaced(true) end
		if FCF_SavePositionAndDimensions then FCF_SavePositionAndDimensions(cf) end
	end)
end

--------------------------------------------------------------------------------
-- Applica la disposizione
--------------------------------------------------------------------------------

local function setPoint(tbl, key, point)
	tbl[key] = point
end

local CONSOLE_VERSION = 4

-- full = rimette anche le posizioni di barre, ritratti, chat, menu, info.
-- Senza full (a ogni accesso) ridisegna solo la console e lascia le cose
-- dove le hai spostate tu.
function Console.Apply(full)
	if InCombatLockdown() then ns.AfterCombat(function() Console.Apply(full) end) return end
	if not ns.db.console.enabled then return end
	if Console.IsB() then return Console.ApplyB(full) end
	if (ns.db.console.version or 0) < CONSOLE_VERSION then full = true end
	if not dock then buildDock() end
	local m = metrics()

	-- Fascia e rialzo.
	dock:ClearAllPoints()
	dock:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, m.xpH)
	dock:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, m.xpH)
	dock:SetHeight(m.dockH)
	dock:Show()
	bay:ClearAllPoints()
	bay:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, m.xpH)
	bay:SetSize(m.map + 16, m.map + 12)
	bay:Show()

	-- Supporti spostabili per i pezzi di Blizzard.
	local petW = (PetActionBar and PetActionBar:GetWidth()) or 300
	holder("Pet", "Barra del famiglio", math.max(120, petW), 32)
	holder("Stance", "Posture", 200, 32)
	holder("Buffs", "Buff", 320, 40)
	holder("Debuffs", "Debuff", 320, 40)
	if full then ns.db.console.points = {} end
	placeHolder("Pet", { "BOTTOMLEFT", UIParent, "BOTTOM", -(m.inner + m.groupW), m.top + 4 })
	placeHolder("Stance", { "BOTTOMRIGHT", UIParent, "BOTTOM", m.inner + m.groupW, m.top + 4 })
	-- Buff e debuff in basso a sinistra, accanto alla barra del famiglio.
	placeHolder("Buffs", { "BOTTOMRIGHT", UIParent, "BOTTOM", -(m.inner + m.groupW) - 10, m.top + 4 })
	placeHolder("Debuffs", { "BOTTOMRIGHT", UIParent, "BOTTOM", -(m.inner + m.groupW) - 10, m.top + 4 + 46 })
	-- Famiglio e posture sono gestiti dalla Modalità modifica di Blizzard:
	-- niente blocco dei metodi (contaminerebbe la Modalità modifica, che in
	-- combattimento verrebbe bloccata, con errore e suono di BugSack).
	-- Li rimettiamo al loro posto appena possibile.
	putIn(PetActionBar, holders.Pet, "BOTTOMLEFT")
	putIn(StanceBar, holders.Stance, "BOTTOMRIGHT")
	putIn(BuffFrame, holders.Buffs, "TOPRIGHT")
	placeTotems({ "BOTTOMLEFT", UIParent, "BOTTOM", -(m.inner + m.groupW), m.top + 4 })
	putIn(DebuffFrame, holders.Debuffs, "TOPRIGHT")
	placeMinimap(m)
	hookMinimap()
	if AFODockBottom then AFODockBottom:Hide() end
	if AFODockTop then AFODockTop:Hide() end
	if not full then return end
	ns.db.console.version = CONSOLE_VERSION

	-- Spell: 1-2-3 a sinistra (dal basso), 4-5-6 a destra, nido d'ape.
	ns.db.actionbars = ns.db.actionbars or {}
	for id = 1, 6 do
		ns.db.actionbars[id] = ns.db.actionbars[id] or {}
		local c = ns.db.actionbars[id]
		-- 1, 2, 3 dall alto in basso a sinistra; 4, 5, 6 a destra.
		local row = 2 - (id - 1) % 3
		local left = id <= 3
		local shift = (row == 1) and m.shift or 0
		local y = m.xpH + PAD + row * m.rowPitch
		c.enabled, c.size, c.spacing, c.perRow, c.count = true, m.S, m.spacing, 12, 12
		if left then
			c.point = { "BOTTOMRIGHT", "BOTTOM", -(m.inner + (m.shift - shift)), y }
		else
			c.point = { "BOTTOMLEFT", "BOTTOM", m.inner + (m.shift - shift), y }
		end
	end
	for id = 7, 8 do
		local c = ns.db.actionbars[id]
		if c and c.enabled then
			c.size, c.spacing, c.perRow = m.S, m.spacing, 12
			c.point = { "BOTTOM", "BOTTOM", (id == 7 and -1 or 1) * (m.inner + m.groupW / 2), m.top + 70 }
		end
	end
	ns.db.bars.hideEmpty = false
	if ns.Bars and ns.Bars.Relayout then ns.Bars.Relayout() end

	-- Ritratti sopra le spell, vicini alla mappa.
	local ufY = m.top + 26
	ns.db.uf.points = ns.db.uf.points or {}
	local P = ns.db.uf.points
	P.Player = { "BOTTOMRIGHT", "BOTTOM", -(m.inner + 6), ufY }
	P.Target = { "BOTTOMLEFT", "BOTTOM", m.inner + 6, ufY }
	P.Pet = { "BOTTOMRIGHT", "BOTTOM", -(m.inner + 6 + 250 + 24), ufY + 10 }
	P.TargetTarget = { "BOTTOMLEFT", "BOTTOM", m.inner + 6 + 250 + 24, ufY + 10 }
	P.Focus = { "BOTTOMRIGHT", "BOTTOM", -(m.inner + 6), ufY + 96 }
	if ns.UnitFrames and ns.UnitFrames.Reposition then ns.UnitFrames.Reposition() end

	-- Destra: menu (icone grandi) in basso, info sopra, tutto centrato nello
	-- spazio tra le spell e il bordo.
	local sideW = math.max(200, m.sideW)
	local sideCenter = MARGIN + sideW / 2 -- distanza dal bordo destro
	ns.db.micro.vertical = false
	ns.db.micro.size = 36
	ns.db.micro.perRow = 8
	if AFOMicroMenu and ns.MicroMenu and ns.MicroMenu.Layout then ns.MicroMenu.Layout() end
	local mw = AFOMicroMenu and AFOMicroMenu:GetWidth() or 260
	local mh = AFOMicroMenu and AFOMicroMenu:GetHeight() or 44
	ns.db.micro.point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -(sideCenter - mw / 2), m.xpH + PAD - 2 }
	if AFOMicroMenu then ns.RestorePoint(AFOMicroMenu, ns.db.micro.point, {}) end
	ns.db.info.vertical = false
	ns.db.info.fullWidth = nil
	ns.db.info.wrapWidth = sideW
	if AFOInfoPanel and ns.InfoPanel and ns.InfoPanel.Update then ns.InfoPanel.Update() end
	local iw = AFOInfoPanel and AFOInfoPanel:GetWidth() or sideW
	ns.db.info.point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -(sideCenter - iw / 2), m.xpH + PAD - 2 + mh + 6 }
	if AFOInfoPanel then ns.RestorePoint(AFOInfoPanel, ns.db.info.point, {}) end

	-- Borse sopra il menu.
	ns.db.bags.point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -MARGIN, m.top + 10 }
	if AFOBagFrame then ns.RestorePoint(AFOBagFrame, ns.db.bags.point, {}) end

	placeChat(m)
	-- Tracker delle missioni in alto a destra (la minimappa ora è in basso).
	ns.db.tracker.point = { "TOPRIGHT", "TOPRIGHT", -12, -60 }
	if AFOTrackerFrame then ns.RestorePoint(AFOTrackerFrame, ns.db.tracker.point, {}) end
end

--------------------------------------------------------------------------------
-- Versione B: grafica originale di Blizzard per finestre e menu, nostre
-- solo spell, icone del menu e barre. Disposizione:
--   in alto al centro la minimappa quadrata; a sinistra fino al bordo la
--   tua vita (sotto mana, lancio, buff, debuff), a destra quella del
--   bersaglio; in basso le spell a nido d'ape vicine al centro, chat in
--   basso a sinistra, menu e info in basso a destra, XP da parte a parte.
--------------------------------------------------------------------------------

local B_VERSION = 3
local TOPBAR_B = 26 -- barra info in alto
local MAP_B = 170

function Console.IsB() return ns.db.variant == "B" end

-- Larghezza dei riquadri vita in B (la usano i riquadri alla nascita).
function Console.UnitWidthB()
	return math.floor(UIParent:GetWidth() / 2 - MAP_B / 2 - 8 - 12)
end

local function metricsB()
	local W = UIParent:GetWidth()
	local xpH = (AFOExperienceBar and AFOExperienceBar:IsShown() and AFOExperienceBar:GetHeight()) or 0
	local m = { W = W, xpH = xpH }
	local chatW, rightW = 430, 300
	local groupW = (W - chatW - rightW - 4 * 16 - 8) / 2
	local hex = Theme.UseHex()
	local S = hex and math.floor(((groupW / 12.5) - 2) / 0.84) or math.floor((groupW - 22) / 12)
	m.S = math.max(32, math.min(46, S))
	if hex then
		m.spacing = math.floor(0.84 * m.S + 1 - m.S + 0.5)
		m.rowPitch = math.floor(0.97 * m.S * 0.75 + 1 + 0.5)
		m.shift = math.floor((m.S + m.spacing) / 2 + 0.5)
	else
		m.spacing, m.rowPitch, m.shift = 2, m.S + 2, 0
	end
	m.groupW = 12 * m.S + 11 * m.spacing + m.shift
	m.groupH = m.S + 2 * m.rowPitch
	m.gap = 4 -- tra il gruppo di sinistra e quello di destra
	m.chatW, m.rightW = chatW, rightW
	m.top = xpH + 6 + m.groupH
	return m
end

local function placeMinimapB()
	if not Minimap then return end
	applying = true
	if not mapHolder then mapHolder = CreateFrame("Frame", "AFOConsoleMap", UIParent) end
	mapHolder:SetFrameStrata("LOW")
	mapHolder:ClearAllPoints()
	mapHolder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -(TOPBAR_B + 8))
	mapHolder:SetSize(MAP_B, MAP_B)
	if Minimap:GetParent() ~= mapHolder then pcall(Minimap.SetParent, Minimap, mapHolder) end
	Minimap:ClearAllPoints()
	Minimap:SetPoint("CENTER", mapHolder, "CENTER")
	Minimap:SetSize(MAP_B, MAP_B)
	if MinimapCluster then
		MinimapCluster:SetAlpha(0)
		for _, c in ipairs({ MinimapCluster:GetChildren() }) do
			if c ~= Minimap and c.EnableMouse then pcall(c.EnableMouse, c, false) end
		end
	end
	applying = false
end

function Console.ApplyB(full)
	if InCombatLockdown() then ns.AfterCombat(function() Console.ApplyB(full) end) return end
	if (ns.db.console.versionB or 0) < B_VERSION then full = true end
	if dock then dock:Hide() bay:Hide() end
	if AFODockBottom then AFODockBottom:Hide() end
	if AFODockTop then AFODockTop:Hide() end
	local m = metricsB()
	local top = -10 - 44 - 26 -- sotto riquadro vita + lancio

	holder("Pet", "Barra del famiglio", math.max(120, (PetActionBar and PetActionBar:GetWidth()) or 300), 32)
	holder("Stance", "Posture", 200, 32)
	holder("Buffs", "Buff", 320, 40)
	holder("Debuffs", "Debuff", 320, 40)
	if full then ns.db.console.points = {} end
	-- Buff e debuff in alto a destra, accanto alla minimappa.
	placeHolder("Buffs", { "TOPRIGHT", UIParent, "TOPRIGHT", -(MAP_B + 24), -(TOPBAR_B + 8) })
	placeHolder("Debuffs", { "TOPRIGHT", UIParent, "TOPRIGHT", -(MAP_B + 24), -(TOPBAR_B + 52) })
	placeHolder("Pet", { "BOTTOMLEFT", UIParent, "BOTTOM", -(m.groupW + m.gap), m.top + 4 })
	placeHolder("Stance", { "BOTTOMRIGHT", UIParent, "BOTTOM", m.groupW + m.gap, m.top + 4 })
	-- Famiglio e posture sono gestiti dalla Modalità modifica di Blizzard:
	-- niente blocco dei metodi (contaminerebbe la Modalità modifica, che in
	-- combattimento verrebbe bloccata, con errore e suono di BugSack).
	-- Li rimettiamo al loro posto appena possibile.
	putIn(PetActionBar, holders.Pet, "BOTTOMLEFT")
	putIn(StanceBar, holders.Stance, "BOTTOMRIGHT")
	putIn(BuffFrame, holders.Buffs, "TOPRIGHT")
	placeTotems({ "BOTTOMLEFT", UIParent, "BOTTOM", -(m.groupW + m.gap), m.top + 4 })
	putIn(DebuffFrame, holders.Debuffs, "TOPRIGHT")
	-- Barre del famiglio e delle posture: a metà fuori dal combattimento,
	-- come le spell.
	if not Console.petFader then
		Console.petFader = C_Timer.NewTicker(0.35, function()
			if not Console.IsB() or ns.db.bars.oocFade == false then return end
			local active = not ns.db.locked or (ns.Bars and ns.Bars.Active and ns.Bars.Active())
			for _, bar in ipairs({ PetActionBar, StanceBar, (totemFrame()) }) do
				if bar and bar.SetAlpha then
					local over = bar:IsMouseOver(4, -4, -4, 4)
					bar:SetAlpha((active or over) and 1 or 0.5)
				end
			end
		end)
	end
	placeMinimapB()
	hookMinimap()
	-- Minaccia al centro, sotto archi e barra di lancio (una volta sola: poi
	-- resta dove la metti).
	if (ns.db.console.threatB or 0) < 2 then
		ns.db.console.threatB = 2
		ns.db.threat.point = { "TOP", "CENTER", 0, -214 }
		if AFOThreat then ns.RestorePoint(AFOThreat, ns.db.threat.point, {}) end
	end
	-- Chat con il font del gioco (Arial Narrow): nitido e non allargato.
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local cf = _G["ChatFrame" .. i]
		if cf and cf.SetFont then pcall(cf.SetFont, cf, "Fonts\\ARIALN.TTF", ns.db.chat.fontSize or 13, "") end
	end
	if not full then return end
	ns.db.console.versionB = B_VERSION

	-- Spell: 1-2-3 a sinistra dall'alto, 4-5-6 a destra, vicine al centro.
	ns.db.actionbars = ns.db.actionbars or {}
	for id = 1, 6 do
		ns.db.actionbars[id] = ns.db.actionbars[id] or {}
		local c = ns.db.actionbars[id]
		local row = 2 - (id - 1) % 3
		local shift = (row == 1) and m.shift or 0
		local y = m.xpH + 6 + row * m.rowPitch
		c.enabled, c.size, c.spacing, c.perRow, c.count = true, m.S, m.spacing, 12, 12
		if id <= 3 then
			c.point = { "BOTTOMRIGHT", "BOTTOM", -(m.gap + (m.shift - shift)), y }
		else
			c.point = { "BOTTOMLEFT", "BOTTOM", m.gap + (m.shift - shift), y }
		end
	end
	ns.db.bars.hideEmpty = false
	if ns.Bars and ns.Bars.Relayout then ns.Bars.Relayout() end

	-- Vita: tu a sinistra fino al bordo, il bersaglio a destra.
	ns.db.uf.points = ns.db.uf.points or {}
	local P = ns.db.uf.points
	P.Player = { "TOPRIGHT", "TOP", -(MAP_B / 2 + 8), -10 }
	P.Target = { "TOPLEFT", "TOP", MAP_B / 2 + 8, -10 }
	-- Famiglio sotto l arco della tua vita, vicino al personaggio.
	P.Pet = { "TOPRIGHT", "CENTER", -150, -190 }
	P.Focus = { "TOPLEFT", "TOPLEFT", 14, top - 130 }
	P.TargetTarget = { "TOPRIGHT", "TOPRIGHT", -14, top - 92 }
	if ns.UnitFrames and ns.UnitFrames.Reposition then ns.UnitFrames.Reposition() end

	-- Menu e info in basso a destra.
	ns.db.micro.vertical = false
	ns.db.micro.size = 36
	ns.db.micro.perRow = 8
	if AFOMicroMenu and ns.MicroMenu and ns.MicroMenu.Layout then ns.MicroMenu.Layout() end
	local mh = AFOMicroMenu and AFOMicroMenu:GetHeight() or 44
	ns.db.micro.point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -14, m.xpH + 6 }
	if AFOMicroMenu then ns.RestorePoint(AFOMicroMenu, ns.db.micro.point, {}) end
	-- Info in alto da parte a parte, come la barra XP in basso.
	ns.db.info.vertical = false
	ns.db.info.wrapWidth = nil
	ns.db.info.fullWidth = true
	if AFOInfoPanel and ns.InfoPanel and ns.InfoPanel.Update then ns.InfoPanel.Update() end
	ns.db.info.point = { "TOP", "TOP", 0, 0 }
	if AFOInfoPanel then ns.RestorePoint(AFOInfoPanel, ns.db.info.point, {}) end
	ns.db.bags.point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -14, m.xpH + 6 + mh + 90 }
	if AFOBagFrame then ns.RestorePoint(AFOBagFrame, ns.db.bags.point, {}) end
	ns.db.tracker.point = { "TOPRIGHT", "TOPRIGHT", -12, -(TOPBAR_B + MAP_B + 20) }
	if AFOTrackerFrame then ns.RestorePoint(AFOTrackerFrame, ns.db.tracker.point, {}) end

	-- Chat più grande, caratteri più piccoli, in basso a sinistra.
	ns.db.chat.fontSize = 13
	local cf = ChatFrame1
	if cf then
		pcall(function()
			cf:ClearAllPoints()
			cf:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 16, m.xpH + 30)
			cf:SetSize(m.chatW - 20, 210)
			if cf.SetUserPlaced then cf:SetUserPlaced(true) end
			if FCF_SavePositionAndDimensions then FCF_SavePositionAndDimensions(cf) end
		end)
	end
end

-- /afo versione a | b : passa da una versione all'altra (con /reload).
ns.Command("versione", "a oppure b: interfaccia completa (A) o grafica Blizzard con disposizione B", function(arg)
	arg = (arg or ""):lower()
	if arg ~= "a" and arg ~= "b" then
		ns.Print("versione attuale: " .. (Console.IsB() and "B" or "A") .. ". Scrivi /afo versione a oppure /afo versione b.")
		return
	end
	local toB = arg == "b"
	ns.db.variant = toB and "B" or "A"
	-- Le finestre di Blizzard tornano originali in B.
	ns.db.skins.windows = not toB
	ns.db.skins.tooltip = not toB
	ns.db.skins.worldmap = not toB
	ns.db.console.enabled = true
	if toB then ns.db.console.versionB = 0 else ns.db.console.version = 0 end
	ns.Print("versione " .. (toB and "B" or "A") .. " impostata: scrivi /reload per vederla.")
end)


function Console.Off()
	ns.db.console.enabled = false
	if dock then dock:Hide() bay:Hide() end
	ns.db.info.wrapWidth = nil
	ns.db.micro.perRow = nil
	ns.Print("console spenta: le posizioni restano dove sono, spostale con /afo unlock. Per la minimappa al suo posto serve /reload.")
end

ns.OnLogin(function()
	if ns.db.console.enabled then
		C_Timer.After(0.5, function() Console.Apply() end)
		-- Alcune parti (minimappa, buff) il gioco le sistema dopo: ripasso.
		C_Timer.After(4, function() Console.Apply() end)
	end
end)

ns.On("UI_SCALE_CHANGED", function() if ns.db.console.enabled then C_Timer.After(0.2, function() Console.Apply(true) end) end end)
ns.On("DISPLAY_SIZE_CHANGED", function() if ns.db.console.enabled then C_Timer.After(0.2, function() Console.Apply(true) end) end end)

ns.Command("console", "tutta l'interfaccia in basso (off per spegnerla)", function(arg)
	if arg == "off" then Console.Off() return end
	ns.db.console.enabled = true
	Console.Apply(true)
	ns.Print("console in basso applicata.")
end)

ns.Option({
	section = "Generale", label = "Console in basso (mappa al centro, spell ai lati, chat e menu agli estremi)",
	get = function() return ns.db.console.enabled end,
	set = function(v)
		if v then ns.db.console.enabled = true Console.Apply(true) else Console.Off() end
	end,
})
ns.Option({
	section = "Generale", label = "Griglia e calamita quando sposti le cose (/afo unlock)",
	get = function() return ns.db.grid ~= false end,
	set = function(v) ns.db.grid = v end,
})

end

--------------------------------------------------------------------------------
-- Chat e missioni più scure quando non servono
--   Al 65% finché non ci passi sopra col mouse, non arriva un messaggio o non
--   si aggiorna una missione; poi restano piene per 10 secondi. La chat resta
--   piena anche mentre scrivi.
--------------------------------------------------------------------------------

do
	local IDLE, HOLD = 0.65, 10
	local wake = { chat = 0, quests = 0 }

	local function chatFrames()
		local list = {}
		for i = 1, (NUM_CHAT_WINDOWS or 10) do
			local cf = _G["ChatFrame" .. i]
			if cf and cf:IsShown() then list[#list + 1] = cf end
		end
		return list
	end

	local function over(frames)
		for _, f in ipairs(frames) do
			if f and f:IsShown() and f:IsMouseOver(8, -8, -8, 8) then return true end
		end
		return false
	end

	local function fadeTo(f, want, e)
		local a = f:GetAlpha()
		if math.abs(a - want) < 0.01 then return end
		local step = e * 2
		f:SetAlpha(a < want and math.min(want, a + step) or math.max(want, a - step))
	end

	local function editing()
		local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
		return eb and eb:IsShown()
	end

	local driver = CreateFrame("Frame")
	local acc = 0
	driver:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.05 then return end
		local dt = acc
		acc = 0
		local on = ns.db.dimIdle ~= false and ns.db.locked
		local now = GetTime()
		-- Chat
		local frames = chatFrames()
		local tabs = {}
		for _, cf in ipairs(frames) do tabs[#tabs + 1] = _G[cf:GetName() .. "Tab"] end
		local chatFull = not on or editing() or over(frames) or over(tabs) or now < wake.chat
		for _, cf in ipairs(frames) do fadeTo(cf, chatFull and 1 or IDLE, dt) end
		-- Missioni (e le sezioni degli altri add-on sotto, come un blocco solo)
		local tr = AFOTrackerFrame
		local extra = {}
		for _, x in ipairs(ns.dimExtra or {}) do
			if x.frame:IsShown() then extra[#extra + 1] = x end
		end
		local hits = {}
		if tr then hits[1] = tr end
		for _, x in ipairs(extra) do hits[#hits + 1] = x.hit end
		local full = not on or over(hits) or now < wake.quests
		if tr and tr:IsShown() then fadeTo(tr, full and 1 or IDLE, dt) end
		for _, x in ipairs(extra) do fadeTo(x.frame, full and 1 or IDLE, dt) end
	end)

	-- Un messaggio nuovo in chat la riaccende.
	ns.OnLogin(function()
		for i = 1, (NUM_CHAT_WINDOWS or 10) do
			local cf = _G["ChatFrame" .. i]
			if cf and cf.AddMessage then
				hooksecurefunc(cf, "AddMessage", function() wake.chat = GetTime() + HOLD end)
			end
		end
	end)
	-- Missione presa, consegnata o con un obiettivo che avanza.
	for _, ev in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED" }) do
		ns.On(ev, function(_, unit)
			if ev == "UNIT_QUEST_LOG_CHANGED" and unit ~= "player" then return end
			wake.quests = GetTime() + HOLD
		end)
	end

	ns.Option({
		section = "Generale", label = "Chat e missioni più scure quando non le usi",
		get = function() return ns.db.dimIdle ~= false end,
		set = function(v) ns.db.dimIdle = v end,
	})
end
