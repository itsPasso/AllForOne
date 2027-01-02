--------------------------------------------------------------------------------
-- All For One: Retail: spostare i pezzi
--   /afo unlock mostra un riquadro col nome su ogni pezzo nostro. Si trascina
--   da sbloccato, oppure sempre con Shift. Quando lo lasci si aggancia alla
--   griglia, agli altri pezzi, ai bordi e al centro dello schermo.
--   Ogni specializzazione ricorda le sue posizioni; finché lì non sposti un
--   pezzo, vale quella comune. Le finestre (menu, talenti...) sono comuni.
--   Le parti di Blizzard si spostano dalla Modalità modifica del gioco.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe = ns.Safe

local GRID, SNAP = 8, 14
local movers = {}
local grid, ghost, dragging

local function rectOf(f)
	local l, b, w, h = f:GetRect()
	if not l then return end
	local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, w * s, h * s
end

local function snapAxis(pos, size, lines)
	local best, bestD = nil, SNAP + 1
	for _, line in ipairs(lines) do
		for _, off in ipairs({ 0, size, size / 2 }) do
			local d = math.abs(pos + off - line)
			if d < bestD then best, bestD = line - off, d end
		end
	end
	return best or math.floor(pos / GRID + 0.5) * GRID
end

local function snapTarget(frame)
	local l, b, w, h = rectOf(frame)
	if not l then return end
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	if ns.db.grid then
		local xs, ys = { 0, W, W / 2 }, { 0, H, H / 2 }
		for _, m in ipairs(movers) do
			if m.frame ~= frame and m.frame:IsShown() then
				local ol, ob, ow, oh = rectOf(m.frame)
				if ol then
					xs[#xs + 1], xs[#xs + 2] = ol, ol + ow
					ys[#ys + 1], ys[#ys + 2] = ob, ob + oh
				end
			end
		end
		l, b = snapAxis(l, w, xs), snapAxis(b, h, ys)
	end
	return math.max(0, math.min(W - w, l)), math.max(0, math.min(H - h, b)), w, h
end

local function showGrid(show)
	if show and not grid then
		grid = CreateFrame("Frame", nil, UIParent)
		grid:SetAllPoints()
		grid:SetFrameStrata("BACKGROUND")
		local W, H = UIParent:GetWidth(), UIParent:GetHeight()
		local function line(vertical, pos, strong)
			local t = grid:CreateTexture(nil, "BACKGROUND")
			if strong then t:SetColorTexture(1, 0.82, 0, 0.6) else t:SetColorTexture(1, 1, 1, 0.12) end
			if vertical then
				t:SetPoint("TOPLEFT", pos, 0)
				t:SetPoint("BOTTOMLEFT", pos, 0)
				t:SetWidth(strong and 2 or 1)
			else
				t:SetPoint("BOTTOMLEFT", 0, pos)
				t:SetPoint("BOTTOMRIGHT", 0, pos)
				t:SetHeight(strong and 2 or 1)
			end
		end
		for x = 0, W, GRID * 4 do line(true, x) end
		for y = 0, H, GRID * 4 do line(false, y) end
		line(true, W / 2, true)
		line(false, H / 2, true)
	end
	if grid then grid:SetShown(show and ns.db.grid) end
end

local function startGhost(frame)
	dragging = frame
	if not ghost then
		ghost = CreateFrame("Frame", nil, UIParent)
		ghost:SetFrameStrata("TOOLTIP")
		local fill = ghost:CreateTexture(nil, "BACKGROUND")
		fill:SetAllPoints()
		fill:SetColorTexture(1, 0.82, 0, 0.18)
		ghost:SetScript("OnUpdate", function(self)
			local l, b, w, h = snapTarget(dragging)
			if not l then return end
			self:ClearAllPoints()
			self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
			self:SetSize(w, h)
		end)
	end
	ghost:Show()
	showGrid(true)
end

local function stopGhost()
	if ghost then ghost:Hide() end
	dragging = nil
	showGrid(not ns.db.locked)
end

-- Le posizioni della specializzazione attiva, oppure nil se sono comuni.
local function ownPoints(m)
	local spec = ns.db.pointsBySpec and not m.free and ns.SpecID()
	if not spec then return end
	ns.db.specPoints[spec] = ns.db.specPoints[spec] or {}
	return ns.db.specPoints[spec]
end

local function restore(m)
	local own = ownPoints(m)
	local p = own and own[m.key] or ns.db.points[m.key]
	m.frame:ClearAllPoints()
	if type(p) == "table" and p[1] then
		m.frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		m.frame:SetPoint(unpack(m.fallback))
	end
end

-- Rende spostabile un nostro frame e gli ridà la posizione salvata.
--   handles: altri frame da cui si può trascinare (es. righe cliccabili).
--   grow: angolo da tenere fermo quando il frame cambia misura.
--   free: finestra che si trascina sempre dal suo sfondo, senza riquadro.
function ns.Movable(frame, key, label, fallback, grow, free)
	local m = { frame = frame, key = key, fallback = fallback, free = free }
	movers[#movers + 1] = m
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)

	local o = CreateFrame("Frame", nil, frame)
	o:SetAllPoints()
	o:SetFrameLevel(frame:GetFrameLevel() + 30)
	local t = o:CreateTexture(nil, "OVERLAY")
	t:SetAllPoints()
	t:SetColorTexture(1, 0.82, 0, 0.16)
	local fs = o:CreateFontString(nil, "OVERLAY", "GameFontNormalOutline")
	fs:SetPoint("CENTER")
	fs:SetText(label)
	o:SetShown(not ns.db.locked and not free)
	m.overlay = o

	local function canMove()
		return (free or not ns.db.locked or IsShiftKeyDown()) and not (frame:IsProtected() and InCombatLockdown())
	end
	local function start()
		if not canMove() then return end
		frame:StartMoving()
		startGhost(frame)
	end
	local function stop()
		if dragging ~= frame then return end
		frame:StopMovingOrSizing()
		frame:SetUserPlaced(false) -- la posizione la salviamo noi
		local l, b, w, h = snapTarget(frame)
		stopGhost()
		if not l then return end
		local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local corner = grow or "BOTTOMLEFT"
		local x = corner:find("RIGHT") and l + w or l
		local y = corner:find("TOP") and b + h or b
		local points = ownPoints(m) or ns.db.points
		points[key] = { corner, "BOTTOMLEFT", x / s, y / s }
		restore(m)
	end
	function m.handle(f)
		f:RegisterForDrag("LeftButton")
		f:SetScript("OnDragStart", start)
		f:SetScript("OnDragStop", stop)
	end
	m.handle(frame)
	restore(m)
	return m
end

ns.OnInit(function()
	ns.db.points = type(ns.db.points) == "table" and ns.db.points or {}
	ns.db.specPoints = type(ns.db.specPoints) == "table" and ns.db.specPoints or {}
end)

local function restoreAll()
	ns.AfterCombat(function()
		for _, m in ipairs(movers) do
			if m.frame ~= dragging and not m.free then Safe.Run(restore, m) end
		end
	end)
end

-- Cambiando specializzazione ogni pezzo torna dove lo tenevi lì.
local lastSpec
local function specChanged()
	local spec = ns.SpecID()
	if spec == lastSpec then return end
	lastSpec = spec
	if ns.db.pointsBySpec then restoreAll() end
end
ns.OnLogin(specChanged)
for _, e in ipairs({ "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_ENTERING_WORLD" }) do ns.On(e, specChanged) end

function ns.SetPointsBySpec(on)
	ns.db.pointsBySpec = on and true or false
	restoreAll()
end

-- Quello che vedi adesso: comuni più quelle della specializzazione.
function ns.CurrentPoints()
	local all = {}
	for key, p in pairs(ns.db.points) do all[key] = p end
	local spec = ns.db.pointsBySpec and ns.SpecID()
	for key, p in pairs(spec and ns.db.specPoints[spec] or {}) do all[key] = p[1] and p or nil end
	return all
end

-- " per Protezione", oppure niente se le posizioni sono comuni.
local function forSpec()
	local _, name = ns.SpecID()
	return ns.db.pointsBySpec and name and " per " .. name or ""
end

local function setLocked(locked)
	ns.db.locked = locked
	for _, m in ipairs(movers) do m.overlay:SetShown(not locked and not m.free) end
	showGrid(not locked)
	ns.Fire("LOCK_CHANGED", locked)
end

ns.OnLogin(function() if not ns.db.locked then setLocked(false) end end)

ns.Command("unlock", "sblocca i pezzi per spostarli col mouse", function()
	setLocked(false)
	ns.Print("sbloccato" .. forSpec() .. ": trascina i riquadri, poi " .. ns.slash .. " lock.")
end)
ns.Command("lock", "blocca i pezzi al loro posto", function()
	setLocked(true)
	ns.Print("bloccato.")
end)
ns.Command("reset", "riporta tutti i pezzi al posto di partenza", function()
	ns.AfterCombat(function()
		-- Le altre specializzazioni restano come sono: qui un posto vuoto vuol
		-- dire "quello di partenza", invece di quello comune.
		for _, m in ipairs(movers) do
			local own = ownPoints(m)
			if own then own[m.key] = {} else ns.db.points[m.key] = nil end
			Safe.Run(restore, m)
		end
		ns.Print("posizioni ripristinate" .. forSpec() .. ".")
	end)
end)
