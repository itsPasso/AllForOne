--------------------------------------------------------------------------------
-- All For One: Retail: core
--   Eventi, impostazioni salvate, valori segreti, coda post combattimento e
--   comandi. Tutti gli altri file si appoggiano a questo.
--
--   Il nome può ancora cambiare: quello mostrato in gioco e il comando stanno
--   qui sotto (ns.title, ns.short, ns.slash), nel .toc e nell'installer. La
--   cartella e le impostazioni salvate si chiamano ancora RetailBeta.
--------------------------------------------------------------------------------

local addonName, ns = ...
_G[addonName] = ns -- per il debug: /dump RetailBeta.Nav.target

ns.name = addonName
ns.title = "All For One: Retail"
ns.short = "All For One" -- davanti ai messaggi in chat
ns.slash = "/afo"
ns.mediaPath = "Interface\\AddOns\\" .. addonName .. "\\Media\\"

--------------------------------------------------------------------------------
-- Valori segreti: in Midnight, in combattimento e nei contenuti competitivi,
-- alcuni valori non si possono confrontare né usare nei calcoli.
--------------------------------------------------------------------------------

local Safe = {}
ns.Safe = Safe

local issecretvalue = issecretvalue

function Safe.IsSecret(v)
	return issecretvalue ~= nil and issecretvalue(v) or false
end

-- Restituisce v solo se è leggibile.
function Safe.Value(v)
	if Safe.IsSecret(v) then return nil end
	return v
end

local function passResult(ok, ...)
	if ok then return ... end
end

-- Chiama una funzione del gioco senza rompere l'add-on se fallisce o manca.
function Safe.Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	return passResult(pcall(fn, ...))
end

function Safe.Numbers(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if Safe.IsSecret(v) or type(v) ~= "number" then return false end
	end
	return select("#", ...) > 0
end

-- Esegue fn e manda l'eventuale errore a BugSack senza fermare il resto.
function Safe.Run(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then geterrorhandler()(err) end
	return ok
end

-- L'identificativo e il nome della specializzazione attiva.
function ns.SpecID()
	local index = Safe.Call(C_SpecializationInfo.GetSpecialization)
	if not index then return end
	local id, name = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, index)
	return type(id) == "number" and id > 0 and id or nil, name
end

function ns.Print(...)
	print("|cffffd100" .. ns.short .. "|r " .. strjoin(" ", tostringall(...)))
end

--------------------------------------------------------------------------------
-- Eventi del gioco e messaggi interni
--------------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers, listeners = {}, {}

function ns.On(event, fn)
	local list = handlers[event]
	if not list then
		if C_EventUtils and not C_EventUtils.IsEventValid(event) then return false end
		if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return false end
		list = {}
		handlers[event] = list
	end
	list[#list + 1] = fn
	return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	for i = 1, #list do Safe.Run(list[i], event, ...) end
end)

function ns.Listen(message, fn)
	listeners[message] = listeners[message] or {}
	table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
	local list = listeners[message]
	if not list then return end
	for i = 1, #list do Safe.Run(list[i], ...) end
end

-- Unisce le chiamate ravvicinate: fn parte una volta sola dopo "delay".
function ns.Throttle(delay, fn)
	local pending = false
	return function()
		if pending then return end
		pending = true
		C_Timer.After(delay, function()
			pending = false
			Safe.Run(fn)
		end)
	end
end

--------------------------------------------------------------------------------
-- Coda post combattimento, per ciò che tocca parti protette
--------------------------------------------------------------------------------

local combatQueue = {}

function ns.AfterCombat(fn)
	if InCombatLockdown() then
		combatQueue[#combatQueue + 1] = fn
	else
		fn()
	end
end

ns.On("PLAYER_REGEN_ENABLED", function()
	local queue = combatQueue
	combatQueue = {}
	for i = 1, #queue do Safe.Run(queue[i]) end
end)

--------------------------------------------------------------------------------
-- Impostazioni
--------------------------------------------------------------------------------

ns.defaults = {
	global = {
		locked = true,
		grid = true,
		pointsBySpec = true,
		minimap = { angle = 200 },
		arrow = { enabled = true, where = "all", scale = 1, arriveYards = 10 },
		tracker = { enabled = true, where = "all", hideBlizzard = true, width = 270, maxQuests = 12, itemButton = true },
		info = {
			enabled = true, where = "all",
			items = {
				clock = true, fps = true, latency = true, gold = true, bags = true,
				durability = true, ilvl = true, spec = true, keystone = true, vault = true,
				xp = true, zone = true, coords = true, speed = false, friends = false,
				guild = false, mail = true, session = false,
			},
		},
		bags = { enabled = true, columns = 12, hideEmpty = false, itemLevel = true, markUpgrades = true },
		vendor = {
			enabled = true, junk = true, weaker = false, weakerQuality = 3, weakerGap = 10,
			reagents = "none", consumables = false, confirm = true,
		},
		repair = { enabled = true, guild = false },
		quests = { enabled = false },
		upgrades = { enabled = true, popup = true, minimum = 1, judge = "pawn" },
		meter = { enabled = true, where = "all", when = "always", rows = 8, perSecond = true, percent = true, hideBlizzard = true },
		threat = { enabled = true, where = "all", rows = 3, solo = false },
		heal = { enabled = true, where = "all", when = "healer", solo = false, size = 2, hideBlizzard = true, power = true },
		frames = { enabled = true, where = "all", player = true, target = true, scale = 1, classColor = true, percent = true, auras = true },
		map = { enabled = true, fog = "dark", zones = true, coords = true, scale = 1 },
		buttons = { enabled = true, shape = "round", border = "dark", fade = "off", clean = true, range = true, keys = true, names = false },
		fill = { enabled = true, when = "ask" },
		pull = { enabled = true, quiet = true, food = true, flask = true, weapon = true, buff = true },
		comfort = { enabled = true, loot = true, delete = false, invites = false },
		talents = { enabled = true, when = "ask" },
		hub = { enabled = true },
		rares = { enabled = false },
	},
	char = { trackerCollapsed = false, keep = {}, binds = {}, fill = {}, talents = { no = {} } },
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

function ns.OnInit(fn) initCallbacks[#initCallbacks + 1] = fn end   -- impostazioni pronte
function ns.OnLogin(fn) loginCallbacks[#loginCallbacks + 1] = fn end -- personaggio nel mondo

local dbName, charName = addonName .. "DB", addonName .. "CharDB"

ns.On("ADDON_LOADED", function(_, name)
	if name ~= addonName then return end
	ns.firstRun = type(_G[dbName]) ~= "table"
	_G[dbName] = mergeDefaults(type(_G[dbName]) == "table" and _G[dbName] or {}, ns.defaults.global)
	_G[charName] = mergeDefaults(type(_G[charName]) == "table" and _G[charName] or {}, ns.defaults.char)
	ns.db, ns.char = _G[dbName], _G[charName]
	for i = 1, #initCallbacks do Safe.Run(initCallbacks[i]) end
end)

ns.On("PLAYER_LOGIN", function()
	ns.place = ns.Place()
	for i = 1, #loginCallbacks do Safe.Run(loginCallbacks[i]) end
	local v = C_AddOns.GetAddOnMetadata(addonName, "Version")
	C_Timer.After(3, function()
		ns.Print("versione " .. tostring(v or "?") .. ". " .. ns.slash .. " apre il menu.")
		-- La prima volta il menu si apre da solo, così si sceglie subito che cosa tenere.
		if ns.firstRun then ns.AfterCombat(function() ns.Menu.Open() end) end
	end)
end)

--------------------------------------------------------------------------------
-- Comandi e registro delle opzioni
--------------------------------------------------------------------------------

ns.commands = {}
local helpLines = {}

function ns.Command(name, help, fn)
	ns.commands[name] = fn
	if help then helpLines[#helpLines + 1] = "  |cffffd100" .. ns.slash .. " " .. name .. "|r  " .. help end
end

_G["SLASH_" .. addonName:upper() .. "1"] = ns.slash
_G["SLASH_" .. addonName:upper() .. "2"] = "/allforone"
_G["SLASH_" .. addonName:upper() .. "3"] = "/rb" -- il comando di prima
SlashCmdList[addonName:upper()] = function(msg)
	local cmd, rest = strtrim(msg or ""):match("^(%S+)%s*(.-)$")
	local fn = cmd and ns.commands[cmd:lower()]
	if fn then
		fn(rest)
	elseif not cmd then
		ns.Menu.Toggle()
	else
		ns.Print("comandi:")
		for i = 1, #helpLines do print(helpLines[i]) end
	end
end

--------------------------------------------------------------------------------
-- Moduli: ogni pezzo dell'add-on si dichiara qui e finisce nel menu, dove si
-- accende e si spegne. key è anche il gruppo in ns.db; acceso = db[key].enabled.
--   options: { type = "check" | "choice" | "button", key, label, note, values }
--   onChange(acceso): applica subito. reload = true se serve /reload.
--   available: se restituisce falso il pezzo non compare nel menu.
--   where = true: si può tenere acceso solo in certi posti (opzione "Dove").
--------------------------------------------------------------------------------

ns.modules = {}

local WHERE = { { "all", "Ovunque" }, { "world", "Nel mondo" }, { "group", "Dungeon e raid" }, { "pvp", "PvP" } }

-- Dove sei: world, group (dungeon, incursioni, scorribande) o pvp.
function ns.Place()
	local inside, kind = IsInInstance()
	if inside and (kind == "party" or kind == "raid" or kind == "scenario") then return "group" end
	if inside and (kind == "pvp" or kind == "arena") then return "pvp" end
	return "world"
end

function ns.Module(m)
	ns.modules[#ns.modules + 1] = m
	ns.modules[m.key] = m
	m.options = m.options or {}
	if m.where then table.insert(m.options, { type = "choice", key = "where", label = "Dove", values = WHERE }) end
	return m
end

-- Acceso e, se ha un posto preferito, nel posto giusto.
function ns.Enabled(key)
	local c = ns.db[key]
	if not c.enabled then return false end
	return c.where == nil or c.where == "all" or c.where == ns.place
end

local function changed(m)
	if m.onChange then Safe.Run(m.onChange, ns.Enabled(m.key)) end
	ns.Fire("MODULE_CHANGED", m.key)
end

-- Cambiando posto si ricontrollano solo i moduli che ne hanno scelto uno.
local function moved()
	local place = ns.Place()
	if place == ns.place then return end
	ns.place = place
	for _, m in ipairs(ns.modules) do
		if m.where and ns.db[m.key].enabled and ns.db[m.key].where ~= "all" then changed(m) end
	end
end
ns.On("PLAYER_ENTERING_WORLD", moved)
ns.On("ZONE_CHANGED_NEW_AREA", moved)

function ns.SetEnabled(key, on)
	ns.db[key].enabled = on and true or false
	changed(ns.modules[key])
end

function ns.SetOption(m, option, value)
	ns.db[m.key][option.key] = value
	local fn = option.onChange or m.onChange
	if fn then Safe.Run(fn, ns.Enabled(m.key)) end
	ns.Fire("MODULE_CHANGED", m.key)
end

--------------------------------------------------------------------------------
-- Pezzi di Blizzard da mettere da parte. Si cambia solo il genitore, fuori dal
-- combattimento: così tornano al loro posto senza /reload.
--------------------------------------------------------------------------------

local hider = CreateFrame("Frame")
hider:Hide()
local parents = {}

function ns.HideBlizzard(frame, hide)
	if not frame then return end
	ns.AfterCombat(function()
		if hide and frame:GetParent() ~= hider then
			parents[frame] = frame:GetParent()
			frame:SetParent(hider)
		elseif not hide and frame:GetParent() == hider then
			frame:SetParent(parents[frame] or UIParent)
		end
	end)
end

--------------------------------------------------------------------------------
-- Numeri tondi: 850, 12K, 1500K, 35M. Mai la virgola. Lo fa il gioco, quindi
-- funziona anche coi valori segreti del combattimento.
--------------------------------------------------------------------------------

local abbreviate
function ns.Short(value)
	if not Safe.IsSecret(value) and value == nil then return "" end
	if not abbreviate then
		local function step(at, letter, divisor)
			return { breakpoint = at, abbreviation = letter, significandDivisor = divisor, fractionDivisor = 1, abbreviationIsGlobal = false }
		end
		abbreviate = { config = CreateAbbreviateConfig({
			step(1e10, "B", 1e9), step(1e7, "M", 1e6), step(1e4, "K", 1e3), step(1, "", 1),
		}) }
	end
	return AbbreviateNumbers(value, abbreviate)
end
