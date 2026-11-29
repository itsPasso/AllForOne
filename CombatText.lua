--------------------------------------------------------------------------------
-- All For One: numeri di combattimento
--   * Sul bersaglio: i danni che riceve salgono sopra la sua targhetta
--     (o sopra il centro dello schermo se la targhetta non c'è).
--     Bianco normale, giallo grande per i critici.
--   * Su di te: danni ricevuti in rosso e cure in verde, vicino al tuo frame.
--   * Schivate, parate, mancati, assorbimenti scritti per esteso.
--   Usa l'evento UNIT_COMBAT del gioco (il registro di combattimento su
--   Forever è chiuso): vede tutto quello che il gioco mostra, non chi l'ha
--   causato. Sul bersaglio quindi conta anche il danno dei compagni.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local layer
local pool, active = {}, {}

local MISS = {
	DODGE = "Schivato", PARRY = "Parato", MISS = "Mancato", BLOCK = "Bloccato", RESIST = "Resistito",
	ABSORB = "Assorbito", IMMUNE = "Immune", EVADE = "Evitato", DEFLECT = "Deviato", REFLECT = "Riflesso",
}

local function getText()
	local t = table.remove(pool)
	if t then return t end
	local f = CreateFrame("Frame", nil, layer)
	f:SetSize(200, 30)
	f.text = f:CreateFontString(nil, "OVERLAY")
	f.text:SetPoint("CENTER")
	local group = f:CreateAnimationGroup()
	local move = group:CreateAnimation("Translation")
	move:SetDuration(1.1)
	move:SetSmoothing("OUT")
	local fade = group:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0)
	fade:SetDuration(0.5)
	fade:SetStartDelay(0.6)
	group:SetScript("OnFinished", function()
		f:Hide()
		active[f] = nil
		pool[#pool + 1] = f
	end)
	f.group, f.move = group, move
	return f
end

local function anchorFor(unit)
	if unit == "target" and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
		local plate = Safe.Call(C_NamePlate.GetNamePlateForUnit, "target")
		if plate and plate.IsShown and plate:IsShown() then return plate, "TOP", 0, 10 end
	end
	if unit == "player" then
		local pf = _G.AFOPlayerFrame
		if pf and pf:IsShown() then return pf, "TOP", 0, 26 end
		return UIParent, "CENTER", -160, -60
	end
	return UIParent, "CENTER", 0, 140
end

local function show(unit, value, prefix, r, g, b, big)
	local f = getText()
	local size = (ns.db.combatText.size or 16) + (big and 8 or 0)
	f.text:SetFont(Theme.fontHeavy, size, "OUTLINE")
	f.text:SetTextColor(r, g, b)
	if type(value) == "string" and not Safe.IsSecret(value) then
		f.text:SetText(value)
	elseif not pcall(f.text.SetFormattedText, f.text, (prefix or "") .. "%s", value) then
		pcall(f.text.SetText, f.text, value)
	end
	local anchor, point, x, y = anchorFor(unit)
	-- Un po' di sparpagliamento così i numeri non si coprono.
	local spread = math.random(-40, 40)
	f:ClearAllPoints()
	f:SetPoint("CENTER", anchor, point, x + spread, y)
	f.move:SetOffset(0, big and 80 or 60)
	f:SetAlpha(1)
	f:Show()
	active[f] = true
	f.group:Stop()
	f.group:Play()
end

local function onCombat(_, unit, action, flag, amount)
	if not ns.db.combatText.enabled then return end
	if Safe.IsSecret(unit) or Safe.IsSecret(action) then return end
	if Safe.IsSecret(flag) then flag = nil end
	if unit ~= "target" and unit ~= "player" then return end
	if unit == "target" and not ns.db.combatText.target then return end
	if unit == "player" and not ns.db.combatText.incoming then return end
	local crit = flag == "CRITICAL" or flag == "CRUSHING"
	if action == "WOUND" then
		if unit == "player" then
			show(unit, amount, "-", 1, 0.3, 0.3, crit)
		else
			if crit then show(unit, amount, "", 1, 0.85, 0.25, true)
			else show(unit, amount, "", 1, 1, 1, false) end
		end
	elseif action == "HEAL" then
		show(unit, amount, "+", 0.35, 0.95, 0.45, crit)
	elseif MISS[action] then
		show(unit, MISS[action], nil, 0.75, 0.78, 0.85, false)
	end
end

ns.OnLogin(function()
	layer = CreateFrame("Frame", "AFOCombatText", UIParent)
	layer:SetAllPoints()
	layer:SetFrameStrata("HIGH")
	layer:EnableMouse(false)
	if not ns.On("UNIT_COMBAT", onCombat) then
		ns.Print("numeri di combattimento non disponibili su questo client (manca UNIT_COMBAT).")
	end
end)

ns.Toggle("Combattimento", "Numeri di combattimento", "combatText", "enabled")
ns.Toggle("Combattimento", "Danni sul bersaglio", "combatText", "target")
ns.Toggle("Combattimento", "Danni e cure ricevuti", "combatText", "incoming")

--------------------------------------------------------------------------------
-- Avvisi al centro, sopra il personaggio
--   * spell potenziata (proc): icona grande che pulsa un attimo
--   * spell con ricarica lunga (20 s o più) di nuovo pronta: icona e "Pronta"
--   * vita bassa (sotto il 30%): bordo rosso che pulsa ai lati dello schermo
--   Opzioni in /afo opzioni, sezione Avvisi.
--------------------------------------------------------------------------------

local Alerts = {}
ns.Alerts = Alerts

local alertFrame, slots = nil, {}

local function buildAlerts()
	alertFrame = CreateFrame("Frame", "AFOAlerts", UIParent)
	alertFrame:SetSize(200, 60)
	alertFrame:SetPoint("BOTTOM", UIParent, "CENTER", 0, 150)
	alertFrame:SetFrameStrata("HIGH")
	alertFrame:EnableMouse(false)
	for i = 1, 3 do
		local s = CreateFrame("Frame", nil, alertFrame)
		s:SetSize(52, 52)
		s:SetAlpha(0)
		s.icon = s:CreateTexture(nil, "ARTWORK")
		;(Theme.UseHex() and Theme.HexFrame or Theme.IconFrame)(s, s.icon)
		s.label = s:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(s.label, 12, "", true)
		s.label:SetPoint("TOP", s, "BOTTOM", 0, -3)
		s.label:SetShadowOffset(1, -1)
		local g = s:CreateAnimationGroup()
		local inA = g:CreateAnimation("Alpha") inA:SetFromAlpha(0) inA:SetToAlpha(1) inA:SetDuration(0.15) inA:SetOrder(1)
		local sc = g:CreateAnimation("Scale") sc:SetScaleFrom(1.35, 1.35) sc:SetScaleTo(1, 1) sc:SetDuration(0.25) sc:SetOrder(1)
		local hold = g:CreateAnimation("Alpha") hold:SetFromAlpha(1) hold:SetToAlpha(1) hold:SetDuration(1.2) hold:SetOrder(2)
		local outA = g:CreateAnimation("Alpha") outA:SetFromAlpha(1) outA:SetToAlpha(0) outA:SetDuration(0.5) outA:SetOrder(3)
		g:SetToFinalAlpha(true)
		s.anim = g
		slots[i] = s
	end
end

local nextSlot = 1
local function showIcon(texture, text, r, g, b)
	if not texture then return end
	if not alertFrame then buildAlerts() end
	local s = slots[nextSlot]
	nextSlot = nextSlot % #slots + 1
	-- Le icone attive si dispongono in fila, centrate.
	s.icon:SetTexture(texture)
	s.label:SetText(text or "")
	s.label:SetTextColor(r or 1, g or 1, b or 1)
	local a = Theme.colors.accent
	if s.afoIconRing then s.afoIconRing:SetVertexColor(r or a[1], g or a[2], b or a[3], 1) end
	s.anim:Stop()
	s.anim:Play()
	local shown = {}
	for _, x in ipairs(slots) do if x.anim:IsPlaying() then shown[#shown + 1] = x end end
	for i, x in ipairs(shown) do
		x:ClearAllPoints()
		x:SetPoint("CENTER", alertFrame, "CENTER", (i - (#shown + 1) / 2) * 66, 0)
	end
end

ns.Listen("AFO_PROC", function(texture)
	if ns.db.alerts.proc then showIcon(texture, "Potenziata", 1, 0.82, 0.3) end
end)
ns.Listen("AFO_SPELL_READY", function(texture)
	if ns.db.alerts.ready then showIcon(texture, "Pronta", 0.55, 0.95, 0.6) end
end)

-- Vita bassa: bordo rosso ai lati dello schermo, pulsante.
local vignette
local function buildVignette()
	vignette = CreateFrame("Frame", "AFOLowHealth", UIParent)
	vignette:SetAllPoints()
	vignette:SetFrameStrata("BACKGROUND")
	vignette:EnableMouse(false)
	vignette:SetAlpha(0)
	local function side(p1, p2, w, h, horiz, invert)
		local t = vignette:CreateTexture(nil, "BACKGROUND")
		t:SetColorTexture(1, 1, 1, 1)
		t:SetPoint(p1) t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		local strong, clear = CreateColor(0.8, 0.05, 0.05, 0.55), CreateColor(0.8, 0.05, 0.05, 0)
		if invert then strong, clear = clear, strong end
		pcall(t.SetGradient, t, horiz and "HORIZONTAL" or "VERTICAL", strong, clear)
	end
	side("TOPLEFT", "BOTTOMLEFT", 140, nil, true, false)
	side("TOPRIGHT", "BOTTOMRIGHT", 140, nil, true, true)
	side("TOPLEFT", "TOPRIGHT", nil, 110, false, true)
	side("BOTTOMLEFT", "BOTTOMRIGHT", nil, 110, false, false)
	local g = vignette:CreateAnimationGroup()
	g:SetLooping("BOUNCE")
	local a = g:CreateAnimation("Alpha") a:SetFromAlpha(0.35) a:SetToAlpha(1) a:SetDuration(0.7)
	vignette.pulse = g
end

local lowNow = false
local function checkHealth()
	if not ns.db.alerts.lowHealth then
		if vignette then vignette.pulse:Stop() vignette:SetAlpha(0) end
		lowNow = false
		return
	end
	local hp, maxhp = Safe.Call(UnitHealth, "player"), Safe.Call(UnitHealthMax, "player")
	-- In combattimento su Forever la vita può essere un valore segreto: allora
	-- non possiamo confrontarla e lasciamo fare all'avviso di Blizzard.
	if not Safe.Numbers(hp, maxhp) or maxhp <= 0 then return end
	local low = hp / maxhp < 0.3 and not UnitIsDeadOrGhost("player")
	if low == lowNow then return end
	lowNow = low
	if not vignette then buildVignette() end
	if low then vignette.pulse:Play() else vignette.pulse:Stop() vignette:SetAlpha(0) end
end
ns.On("UNIT_HEALTH", function(_, unit) if unit == "player" then checkHealth() end end)
ns.On("PLAYER_ENTERING_WORLD", function() checkHealth() end)
ns.OnLogin(function()
	-- Avviso di Blizzard per la vita bassa acceso (fa da riserva quando la
	-- vita è segreta).
	if C_CVar and C_CVar.SetCVar then Safe.Call(C_CVar.SetCVar, "doNotFlashLowHealthWarning", "0") end
end)

ns.Toggle("Avvisi", "Icona al centro quando una spell si potenzia (proc)", "alerts", "proc")
ns.Toggle("Avvisi", "Icona al centro quando una spell con ricarica lunga torna pronta", "alerts", "ready")
ns.Toggle("Avvisi", "Bordo rosso quando la vita scende sotto il 30%", "alerts", "lowHealth", function() checkHealth() end)
ns.Command("avvisi", "prova gli avvisi al centro", function()
	showIcon(136243, "Potenziata", 1, 0.82, 0.3)
	C_Timer.After(0.4, function() showIcon(132090, "Pronta", 0.55, 0.95, 0.6) end)
end)

-- Diagnostica temporanea: le funzioni del contatore danni del gioco.
ns.Command("dannidiag", "elenca le funzioni del contatore danni del gioco", function()
	local api = C_DamageMeter
	if type(api) ~= "table" then ns.Print("C_DamageMeter non esiste.") return end
	local keys = {}
	for k in pairs(api) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	ns.Print("C_DamageMeter: " .. table.concat(keys, ", "))
end)

--------------------------------------------------------------------------------
-- Contatore danni
--   Usa il contatore integrato del gioco (C_DamageMeter, lo stesso di
--   Blizzard): All For One lo mostra piccolo in basso a destra, nel suo stile.
--   Compare in combattimento e resta 15 secondi dopo. Click sul titolo:
--   Danni -> Cure -> Danni subiti. Tasto destro: azzera.
--   In combattimento i numeri possono essere "segreti": il gioco li lascia
--   mostrare ma non confrontare, quindi l'ordine è quello che dà il gioco.
--------------------------------------------------------------------------------

local Meter = {}
ns.Meter = Meter

local ROWS, ROW_H, W = 5, 17, 230
local MODES = {
	{ key = "DamageDone", label = "Danni", ps = true },
	{ key = "HealingDone", label = "Cure", ps = true },
	{ key = "DamageTaken", label = "Danni subiti" },
}
local meter, rows = nil, {}
local hideAt = 0

local function num(v)
	if v == nil then return "" end
	-- Valori normali: niente decimali, migliaia abbreviate.
	local okN, plain = pcall(function()
		if v >= 10000 then return string.format("%.1fk", v / 1000) end
		return string.format("%d", math.floor(v + 0.5))
	end)
	if okN then return plain end
	-- Valori segreti (in combattimento): li formatta il gioco.
	local ok, s = pcall(AbbreviateNumbers or AbbreviateLargeNumbers, v)
	if ok and s then return s end
	return v
end

local function setText(fs, v)
	if not pcall(fs.SetText, fs, v) then pcall(fs.SetText, fs, "") end
end

local function classColor(file)
	local ok, c = pcall(function() return file and C_ClassColor and C_ClassColor.GetClassColor(file) end)
	if ok and c then return c.r, c.g, c.b end
	local a = Theme.colors.accent
	return a[1], a[2], a[3]
end

local function build()
	meter = CreateFrame("Frame", "AFODamageMeter", UIParent)
	meter:SetSize(W, 22 + ROWS * (ROW_H + 2))
	meter:SetFrameStrata("LOW")
	meter:SetClampedToScreen(true)
	meter:SetMovable(true)
	meter:EnableMouse(true)
	meter:RegisterForDrag("LeftButton")
	meter:SetScript("OnDragStart", function(self) if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end end)
	meter:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.meter.point = ns.SavePoint(self)
	end)
	ns.RestorePoint(meter, ns.db.meter.point, { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -14, 120 })
	Theme.Panel(meter)

	local head = CreateFrame("Button", nil, meter)
	head:SetPoint("TOPLEFT") head:SetPoint("TOPRIGHT") head:SetHeight(20)
	head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	meter.title = head:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(meter.title, 12, "", true)
	meter.title:SetPoint("LEFT", 8, 0)
	meter.time = head:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(meter.time, 11, "")
	meter.time:SetPoint("RIGHT", -8, 0)
	local m = Theme.colors.muted
	meter.time:SetTextColor(m[1], m[2], m[3])
	head:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			if C_DamageMeter.ResetAllCombatSessions then pcall(C_DamageMeter.ResetAllCombatSessions) end
		else
			ns.db.meter.mode = (ns.db.meter.mode or 1) % #MODES + 1
		end
		Meter.Update()
	end)
	head:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Contatore", 1, 1, 1)
		GameTooltip:AddLine("Click: danni / cure / danni subiti", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Tasto destro: azzera", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	head:SetScript("OnLeave", function() GameTooltip:Hide() end)
	meter:SetScript("OnDragStart", function(self) if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end end)
	local a = Theme.colors.accent
	local line = meter:CreateTexture(nil, "BORDER")
	line:SetColorTexture(a[1], a[2], a[3], 0.6)
	line:SetPoint("TOPLEFT", 1, -20) line:SetPoint("TOPRIGHT", -1, -20) line:SetHeight(1)

	for i = 1, ROWS do
		local r = Theme.Bar(meter)
		r:SetHeight(ROW_H)
		r:SetPoint("TOPLEFT", 4, -24 - (i - 1) * (ROW_H + 2))
		r:SetPoint("TOPRIGHT", -4, -24 - (i - 1) * (ROW_H + 2))
		r.name = r:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(r.name, 11, "", true)
		r.name:SetShadowOffset(1, -1)
		r.name:SetPoint("LEFT", 6, 0)
		r.name:SetPoint("RIGHT", r, "RIGHT", -92, 0)
		r.name:SetJustifyH("LEFT")
		r.name:SetWordWrap(false)
		r.value = r:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(r.value, 11, "")
		r.value:SetShadowOffset(1, -1)
		r.value:SetPoint("RIGHT", -6, 0)
		r:Hide()
		rows[i] = r
	end
	ns.RegisterMover(meter, "Contatore danni")
	meter:Hide()
end

function Meter.Update()
	if not meter then return end
	local mode = MODES[ns.db.meter.mode or 1] or MODES[1]
	meter.title:SetText(mode.label)
	local typeEnum = Enum.DamageMeterType and Enum.DamageMeterType[mode.key]
	local cur = Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current
	local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, cur, typeEnum)
	local sources = ok and type(session) == "table" and (session.combatSources or session.sources) or {}
	-- Durata: se è un valore segreto non si può fare il conto, la lasciamo vuota.
	if not pcall(function()
		local dur = C_DamageMeter.GetSessionDurationSeconds(cur)
		meter.time:SetFormattedText("%d:%02d", math.floor(dur / 60), math.floor(dur % 60))
	end) then meter.time:SetText("") end
	local maxAmount = ok and type(session) == "table" and session.maxAmount
	for i = 1, ROWS do
		local r, s = rows[i], sources[i]
		if type(s) == "table" then
			-- Barra e numeri accettano valori segreti; i controlli no: tutto protetto.
			r:SetMinMaxValues(0, 1)
			pcall(r.SetMinMaxValues, r, 0, maxAmount)
			pcall(r.SetValue, r, s.totalAmount)
			local cr, cg, cb = classColor(s.classFilename)
			r:SetStatusBarColor(cr * 0.8, cg * 0.8, cb * 0.8, 0.9)
			setText(r.name, s.name)
			local okV = mode.ps and pcall(r.value.SetFormattedText, r.value, "%s  (%s)", num(s.totalAmount), num(s.amountPerSecond))
			if not okV then setText(r.value, num(s.totalAmount)) end
			r:Show()
		else
			r:Hide()
		end
	end
end

local ticker
local function startTicker()
	if ticker then return end
	ticker = C_Timer.NewTicker(0.5, function()
		if not meter then return end
		if not InCombatLockdown() and GetTime() > hideAt and ns.db.locked then
			meter:Hide()
			ticker:Cancel()
			ticker = nil
			return
		end
		pcall(Meter.Update)
	end)
end

local function available()
	return ns.db.meter.enabled and C_DamageMeter and C_DamageMeter.GetCombatSessionFromType
		and (not C_DamageMeter.IsDamageMeterAvailable or C_DamageMeter.IsDamageMeterAvailable())
end

ns.On("PLAYER_REGEN_DISABLED", function()
	if not available() then return end
	if not meter then build() end
	meter:Show()
	startTicker()
end)
ns.On("PLAYER_REGEN_ENABLED", function()
	if not meter then return end
	hideAt = GetTime() + 15
	pcall(Meter.Update)
end)
ns.Listen("LOCK_CHANGED", function(locked)
	if not available() then return end
	if not meter then build() end
	if not locked then meter:Show() pcall(Meter.Update) else hideAt = GetTime() + 3 startTicker() end
end)

ns.Command("danni", "mostra il contatore danni (resta 15 secondi)", function()
	if not available() then ns.Print("contatore danni non disponibile o spento.") return end
	if not meter then build() end
	meter:Show()
	hideAt = GetTime() + 15
	startTicker()
	pcall(Meter.Update)
end)
ns.Toggle("Avvisi", "Contatore danni in combattimento", "meter", "enabled")
