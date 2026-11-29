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

-- Diagnostica temporanea: cosa offre il gioco per il contatore danni.
ns.Command("dannidiag", "elenca le funzioni del contatore danni del gioco", function()
	local found = false
	for _, name in ipairs({ "C_DamageMeter", "DamageMeter", "C_CombatLog" }) do
		local api = _G[name]
		if type(api) == "table" then
			found = true
			local keys = {}
			for k in pairs(api) do keys[#keys + 1] = tostring(k) end
			table.sort(keys)
			ns.Print(name .. ": " .. table.concat(keys, ", "))
		end
	end
	if Enum then
		for k, v in pairs(Enum) do
			if type(k) == "string" and k:find("DamageMeter") then
				local vals = {}
				for vk, vv in pairs(v) do vals[#vals + 1] = vk .. "=" .. tostring(vv) end
				ns.Print("Enum." .. k .. ": " .. table.concat(vals, ", "))
			end
		end
	end
	ns.Print("COMBAT_LOG_EVENT_UNFILTERED: " .. tostring(C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid("COMBAT_LOG_EVENT_UNFILTERED")))
	if not found then ns.Print("nessuna API del contatore danni trovata.") end
end)
