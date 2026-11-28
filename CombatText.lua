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
