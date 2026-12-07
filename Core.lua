--------------------------------------------------------------------------------
-- All For One: core
--   eventi, impostazioni salvate, helper per i valori segreti, coda post
--   combattimento e comandi /afo. Tutto il resto si appoggia a questo file.
--------------------------------------------------------------------------------

local addonName, ns = ...
_G.AllForOne = ns -- utile per il debug: /dump AllForOne.Nav.target

ns.name = addonName
ns.mediaPath = "Interface\\AddOns\\" .. addonName .. "\\Media\\"

--------------------------------------------------------------------------------
-- Valori segreti (Forever usa il motore di Midnight: in combattimento alcuni
-- valori arrivano "segreti" e non si possono confrontare né usare nei calcoli).
--------------------------------------------------------------------------------

local Safe = {}
ns.Safe = Safe

local issecretvalue = issecretvalue

function Safe.IsSecret(v)
	return issecretvalue ~= nil and issecretvalue(v) or false
end

-- Restituisce v solo se è un valore normale e leggibile.
function Safe.Value(v)
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end

local function passResult(ok, ...)
	if not ok then return nil end
	return ...
end

-- Chiama una funzione del gioco senza far esplodere l'add-on se fallisce.
function Safe.Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	return passResult(pcall(fn, ...))
end

-- Vero se tutti i valori sono numeri leggibili.
function Safe.Numbers(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if Safe.IsSecret(v) or type(v) ~= "number" then return false end
	end
	return true
end

--------------------------------------------------------------------------------
-- Messaggi in chat
--------------------------------------------------------------------------------

function ns.Print(...)
	local msg = strjoin(" ", tostringall(...))
	print("|cffb8f05aAll For One|r " .. msg)
end

--------------------------------------------------------------------------------
-- Eventi: un solo frame, più gestori per evento.
--------------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers = {}

local function isValidEvent(event)
	if C_EventUtils and C_EventUtils.IsEventValid then
		return C_EventUtils.IsEventValid(event)
	end
	return true
end

function ns.On(event, fn)
	local list = handlers[event]
	if not list then
		if not isValidEvent(event) then return false end
		local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
		if not ok then return false end
		list = {}
		handlers[event] = list
	end
	list[#list + 1] = fn
	return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], event, ...)
		if not ok then geterrorhandler()(err) end
	end
end)

--------------------------------------------------------------------------------
-- Messaggi interni tra moduli (es. "NAV_CHANGED").
--------------------------------------------------------------------------------

local listeners = {}

function ns.Listen(message, fn)
	listeners[message] = listeners[message] or {}
	table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
	local list = listeners[message]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then geterrorhandler()(err) end
	end
end

--------------------------------------------------------------------------------
-- Coda post combattimento: per le cose che il gioco non permette di fare
-- mentre combatti (frame protetti). I nostri frame di All For One non sono protetti,
-- ma la coda serve per nascondere il tracker di Blizzard in sicurezza.
--------------------------------------------------------------------------------

local combatQueue = {}

function ns.AfterCombat(fn)
	if not InCombatLockdown() then
		fn()
		return
	end
	combatQueue[#combatQueue + 1] = fn
end

ns.On("PLAYER_REGEN_ENABLED", function()
	local queue = combatQueue
	combatQueue = {}
	for i = 1, #queue do
		local ok, err = pcall(queue[i])
		if not ok then geterrorhandler()(err) end
	end
end)

--------------------------------------------------------------------------------
-- Impostazioni salvate
--------------------------------------------------------------------------------

ns.defaults = {
	global = {
		locked = true,
		arrow = { scale = 1, point = nil, mapPin = true, arriveYards = 10 },
		tracker = {
			point = nil,
			width = 280,
			maxHeight = 520,
			hideBlizzard = true,
			sortByDistance = true,
			onlyCurrentZone = false,
		},
		-- Le coordinate le mostra già Forever (minimappa e mappa): le nostre
		-- sono spente di default per non vederle doppie. Stanno nel pannello info.
		map = { minimapCoords = false, cursorCoords = false, followMapPin = true, zoneLevels = true },
		xp = { enabled = true, alwaysText = true, width = 560, point = nil },
		info = {
			enabled = true, vertical = false, point = nil, scale = 1,
			items = {
				clock = true, fps = true, latency = true, gold = true, bags = true,
				durability = true, xp = true, xphour = true, zone = true, coords = true,
				speed = false, friends = true, guild = true, ammo = true, mail = true,
				session = false,
			},
		},
		windowsMovable = true,
		dock = { enabled = true, bottomHeight = 150 },
		integration = { hideQuestieTracker = true, collectButtons = true, disableDuplicates = true },
		threat = { enabled = true, onlyCombat = true, warn = true, point = nil },
		alerts = { proc = true, ready = true, lowHealth = true },
		meter = { enabled = true, mode = 1 },
		combatText = { enabled = true, target = true, incoming = true, size = 16 },
		prof = { assistant = true },
		guide = { point = nil },
		bags = { enabled = true, hideEmpty = false, columns = 10, point = nil },
		micro = { enabled = true, vertical = false, size = 26, point = nil },
		chat = { fontSize = 13 },
		gather = {
			record = true,
			questieSeed = true,
			showMining = true,
			showHerbs = true,
			onlyKnownProfessions = true,
			minimap = true,
			worldmap = true,
		},
		nodes = {},  -- [mapID] = { {x, y, name, kind, seen}, ... } nodi registrati
		style = { hexIcons = true },
		console = { enabled = true },
		variant = "B",  -- chi installa da zero parte dalla B (/afo versione a per la viola)
		bars = { enabled = true, hideMacroNames = false, hideArt = true, hotkeySize = 11, hideEmpty = true, custom = true, effects = true },
		frames = { classColors = true, flatBars = true, classHealth = false },
		uf = { enabled = true, party = true, points = {} },
		qol = { cleanNames = true,
			autoRepair = true, sellJunk = true, autoQuest = false,
			infoBar = true, uiFont = true, upgrades = true,
		},
		skins = { minimap = true, chat = true, tooltip = false, buffs = true, worldmap = false, menus = true, windows = false },
	},
	char = {
		collapsed = {}, -- [questID] = true
		trackerCollapsed = false,
		nav = nil,      -- ultimo obiettivo, per riprenderlo dopo /reload
	},
}

local function mergeDefaults(target, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(target[k]) ~= "table" then target[k] = {} end
			mergeDefaults(target[k], v)
		elseif target[k] == nil then
			target[k] = v
		end
	end
	return target
end

local initCallbacks, loginCallbacks = {}, {}

-- Chiamata quando le impostazioni sono caricate.
function ns.OnInit(fn) initCallbacks[#initCallbacks + 1] = fn end
-- Chiamata quando il personaggio è nel mondo (posizione e quest log pronti).
function ns.OnLogin(fn) loginCallbacks[#loginCallbacks + 1] = fn end

ns.On("ADDON_LOADED", function(_, name)
	if name ~= addonName then return end
	AllForOneDB = mergeDefaults(type(AllForOneDB) == "table" and AllForOneDB or {}, ns.defaults.global)
	AllForOneCharDB = mergeDefaults(type(AllForOneCharDB) == "table" and AllForOneCharDB or {}, ns.defaults.char)
	ns.db = AllForOneDB
	ns.char = AllForOneCharDB
	for i = 1, #initCallbacks do
		local ok, err = pcall(initCallbacks[i])
		if not ok then geterrorhandler()(err) end
	end
end)

ns.On("PLAYER_LOGIN", function()
	for i = 1, #loginCallbacks do
		local ok, err = pcall(loginCallbacks[i])
		if not ok then geterrorhandler()(err) end
	end
end)

--------------------------------------------------------------------------------
-- Comandi: /afo
--------------------------------------------------------------------------------

ns.commands = {}
local helpLines = {}

function ns.Command(name, help, fn)
	ns.commands[name] = fn
	if help then helpLines[#helpLines + 1] = "  |cffffd200/afo " .. name .. "|r  " .. help end
end

local function showHelp()
	ns.Print("comandi:")
	for i = 1, #helpLines do print(helpLines[i]) end
end

SLASH_ALLFORONE1 = "/afo"
SLASH_ALLFORONE2 = "/allforone"
SLASH_ALLFORONE3 = "/rotta"
SlashCmdList.ALLFORONE = function(msg)
	msg = strtrim(msg or "")
	local cmd, rest = msg:match("^(%S+)%s*(.-)$")
	cmd = cmd and cmd:lower()
	local fn = cmd and ns.commands[cmd]
	if fn then
		fn(rest)
	else
		showHelp()
	end
end

ns.Command("lock", "blocca freccia e tracker al loro posto", function()
	ns.db.locked = true
	ns.Fire("LOCK_CHANGED", true)
	ns.Print("bloccato.")
end)

ns.Command("unlock", "sblocca per spostarli col mouse", function()
	ns.db.locked = false
	ns.Fire("LOCK_CHANGED", false)
	ns.Print("sbloccato: trascina freccia e tracker dove vuoi.")
end)

ns.Command("reset", "riporta freccia e tracker al centro", function()
	ns.db.arrow.point = nil
	ns.db.tracker.point = nil
	ns.Fire("POSITIONS_RESET")
	ns.Print("posizioni ripristinate.")
end)

--------------------------------------------------------------------------------
-- Registro delle opzioni: ogni modulo dichiara i suoi interruttori e la
-- finestra /afo opzioni li mostra tutti.
--   def = { section, label, get = fn, set = fn(value), note = "..." }
--------------------------------------------------------------------------------

ns.options = {}

function ns.Option(def)
	ns.options[#ns.options + 1] = def
end

-- Scorciatoia per un interruttore su ns.db[group][key].
function ns.Toggle(section, label, group, key, onChange, note)
	ns.Option({
		section = section, label = label, note = note,
		get = function() return ns.db[group][key] and true or false end,
		set = function(v)
			ns.db[group][key] = v
			if onChange then onChange(v) end
		end,
	})
end

--------------------------------------------------------------------------------
-- Modalità sposta: con /afo unlock ogni elemento di All For One mostra un riquadro
-- azzurro col suo nome, così sai cosa puoi trascinare.
--------------------------------------------------------------------------------

local movers = {}
local startDragPreview, stopDragPreview -- definite più sotto

function ns.RegisterMover(frame, label)
	local o = CreateFrame("Frame", nil, frame)
	o:SetAllPoints()
	o:SetFrameLevel(frame:GetFrameLevel() + 20)
	local t = o:CreateTexture(nil, "OVERLAY")
	t:SetTexture("Interface\\Buttons\\WHITE8X8")
	t:SetVertexColor(0.35, 0.82, 1, 0.18)
	t:SetAllPoints()
	local fs = o:CreateFontString(nil, "OVERLAY")
	fs:SetFont(ns.Theme and ns.Theme.fontBold or STANDARD_TEXT_FONT, 12, "OUTLINE")
	fs:SetPoint("CENTER")
	fs:SetText(label)
	o:Hide()
	movers[#movers + 1] = { frame = frame, overlay = o }
	if ns.db and not ns.db.locked then o:Show() end
	if frame.StartMoving and not frame.afoDragHook then
		frame.afoDragHook = true
		hooksecurefunc(frame, "StartMoving", function(self) pcall(startDragPreview, self) end)
		hooksecurefunc(frame, "StopMovingOrSizing", function() pcall(stopDragPreview) end)
	end
	return o
end

ns.Listen("LOCK_CHANGED", function(locked)
	for _, m in ipairs(movers) do m.overlay:SetShown(not locked) end
end)

ns.OnInit(function()
	-- Dalla 0.4 si parte bloccati: si sposta con /afo unlock o Shift + trascina.
	if not ns.db.lockMigrated then
		ns.db.lockMigrated = true
		ns.db.locked = true
	end
end)

-- Salva il punto di ancoraggio di un frame come tabella semplice.
-- Quando lo hai appena trascinato si aggancia: alla griglia (8 px), ai bordi
-- degli altri elementi di All For One, al centro e ai bordi dello schermo.
local GRID, SNAP = 8, 16

local function rectOf(f)
	local l, b, w, h = f:GetRect()
	if not l then return end
	local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, w * s, h * s
end

local function snapAxis(pos, size, lines, limit)
	-- Prova a far combaciare il bordo basso/sinistro, alto/destro o il centro.
	local best, bestD = nil, SNAP + 1
	for _, line in ipairs(lines) do
		for _, off in ipairs({ 0, size, size / 2 }) do
			local d = math.abs(pos + off - line)
			if d < bestD then best, bestD = line - off, d end
		end
	end
	if best then return best end
	return math.floor(pos / GRID + 0.5) * GRID
end

-- Dove andrebbe il frame se lo lasciassi adesso (griglia + calamita).
local function snapTarget(frame)
	local l, b, w, h = rectOf(frame)
	if not l then return end
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local xs, ys = { 0, W, W / 2 }, { 0, H, H / 2 }
	for _, m in ipairs(movers) do
		local f = m.frame
		if f ~= frame and f:IsShown() then
			local ol, ob, ow, oh = rectOf(f)
			if ol then
				xs[#xs + 1], xs[#xs + 2] = ol, ol + ow
				ys[#ys + 1], ys[#ys + 2] = ob, ob + oh
			end
		end
	end
	local nl = math.max(0, math.min(W - w, snapAxis(l, w, xs)))
	local nb = math.max(0, math.min(H - h, snapAxis(b, h, ys)))
	return nl, nb, w, h
end

local function snapFrame(frame)
	local nl, nb = snapTarget(frame)
	if not nl then return end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", nl / s, nb / s)
end

-- Mentre trascini: griglia leggera e riquadro viola dove si aggancerà.
local ghost, dragging
local showGrid -- definita più sotto
function startDragPreview(frame)
	if ns.db.grid == false then return end
	dragging = frame
	if not ghost then
		ghost = CreateFrame("Frame", "AFOSnapGhost", UIParent)
		ghost:SetFrameStrata("TOOLTIP")
		ghost:EnableMouse(false)
		local fill = ghost:CreateTexture(nil, "BACKGROUND")
		fill:SetAllPoints()
		fill:SetColorTexture(ns.Theme.colors.accent[1], ns.Theme.colors.accent[2], ns.Theme.colors.accent[3], 0.12)
		for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
			{ "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
			local tex = ghost:CreateTexture(nil, "BORDER")
			tex:SetColorTexture(ns.Theme.colors.accent[1], ns.Theme.colors.accent[2], ns.Theme.colors.accent[3], 0.9)
			tex:SetPoint(e[1]) tex:SetPoint(e[2])
			if e[3] then tex:SetWidth(e[3]) end
			if e[4] then tex:SetHeight(e[4]) end
		end
		ghost:SetScript("OnUpdate", function(self)
			if not dragging then self:Hide() return end
			local nl, nb, w, h = snapTarget(dragging)
			if not nl then return end
			self:ClearAllPoints()
			self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", nl, nb)
			self:SetSize(w, h)
		end)
	end
	ghost:Show()
	if showGrid then showGrid(true, true) end
end
function stopDragPreview()
	dragging = nil
	if ghost then ghost:Hide() end
	if showGrid then showGrid(not ns.db.locked) end
end

function ns.SavePoint(frame)
	if ns.db and ns.db.grid ~= false and not (frame.IsProtected and frame:IsProtected() and InCombatLockdown()) then
		pcall(snapFrame, frame)
	end
	local point, _, relPoint, x, y = frame:GetPoint(1)
	return { point, relPoint, x, y }
end

-- Griglia leggera a tutto schermo mentre sei in modalità sposta.
local grid
function showGrid(show, soft)
	if show and not grid then
		grid = CreateFrame("Frame", "AFOGrid", UIParent)
		grid:SetAllPoints()
		grid:SetFrameStrata("BACKGROUND")
		grid:EnableMouse(false)
		local W, H = UIParent:GetWidth(), UIParent:GetHeight()
		local step = GRID * 4
		local function line(vertical, pos, strong)
			local t = grid:CreateTexture(nil, "BACKGROUND")
			if strong then t:SetColorTexture(ns.Theme.colors.accent[1], ns.Theme.colors.accent[2], ns.Theme.colors.accent[3], 0.75) else t:SetColorTexture(1, 1, 1, 0.22) end
			if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end
			local thick = (strong and 2 or 1.2) / math.max(0.3, UIParent:GetEffectiveScale())
			if vertical then
				t:SetPoint("TOPLEFT", UIParent, "TOPLEFT", pos, 0)
				t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos, 0)
				t:SetWidth(thick)
			else
				t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, pos)
				t:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, pos)
				t:SetHeight(thick)
			end
		end
		for x = 0, W, step do line(true, x) end
		for y = 0, H, step do line(false, y) end
		line(true, math.floor(W / 2), true)
		line(false, math.floor(H / 2), true)
	end
	if grid then
		grid:SetShown(show and ns.db.grid ~= false)
		-- Con Shift + trascina (tutto bloccato) la griglia è più tenue.
		grid:SetAlpha(soft and ns.db.locked and 0.85 or 1)
	end
end
ns.Listen("LOCK_CHANGED", function(locked) showGrid(not locked) end)
ns.Command("griglia", "mostra o nasconde la griglia", function()
	local ok, err = pcall(showGrid, not (grid and grid:IsShown()))
	ns.Print(ok and ("griglia " .. tostring(grid and grid:IsShown())) or ("errore griglia: " .. tostring(err)))
end)
ns.OnLogin(function() if not ns.db.locked then showGrid(true) end end)


function ns.RestorePoint(frame, saved, fallback)
	frame:ClearAllPoints()
	if type(saved) == "table" and saved[1] then
		frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		frame:SetPoint(unpack(fallback))
	end
end

-- La vecchia versione si chiamava Rotta: se è ancora accesa le due si pestano i piedi.
ns.OnLogin(function()
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Rotta")
	if loaded then
		C_Timer.After(4, function()
			ns.Print("|cffff5555la vecchia versione 'Rotta' è ancora attiva.|r Disattivala nella lista AddOns (o cancella la cartella Interface\AddOns\Rotta) e fai /reload.")
		end)
	end
end)

-- All'accesso: versione caricata (il gioco tiene i file in memoria finché
-- non lo chiudi, così si vede subito se è quella nuova).
ns.OnLogin(function()
	local v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
	C_Timer.After(3, function()
		ns.Print("versione " .. tostring(v or "?") .. " caricata. /afo opzioni per le impostazioni.")
	end)
end)

-- Rilevare il trascinamento in ogni caso: alcune finestre partono a muoversi
-- senza passare dal metodo che agganciamo. Mentre il tasto sinistro è
-- premuto guardiamo quale pezzo di All For One cambia posto sotto il mouse.
do
	local watch = CreateFrame("Frame")
	local start, moving, acc = nil, nil, 0
	watch:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.03 then return end
		acc = 0
		if not IsMouseButtonDown("LeftButton") then
			if moving then moving = nil pcall(stopDragPreview) end
			start = nil
			return
		end
		-- Si può spostare solo da sbloccato o con Shift.
		if ns.db.locked and not IsShiftKeyDown() then return end
		if not start then
			start = {}
			for _, m in ipairs(movers) do
				local f = m.frame
				if f:IsShown() then start[f] = { f:GetLeft(), f:GetBottom() } end
			end
			return
		end
		if moving then return end
		for f, p in pairs(start) do
			local l, b = f:GetLeft(), f:GetBottom()
			if l and p[1] and (math.abs(l - p[1]) > 1 or math.abs(b - p[2]) > 1) then
				moving = f
				pcall(startDragPreview, f)
				return
			end
		end
	end)
end
