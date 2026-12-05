--------------------------------------------------------------------------------
-- All For One: barre delle spell (rifatte da zero)
--   Otto barre nostre, con pulsanti nostri, che usano gli stessi slot e gli
--   stessi tasti di quelle di Blizzard: le spell che avevi restano dove
--   erano e i tasti funzionano uguale.
--
--   Ogni barra si configura così: /afo unlock, poi sopra la barra
--     * trascina                -> sposta
--     * rotella                 -> grandezza dei pulsanti
--     * Shift + rotella         -> pulsanti per riga
--     * Ctrl + rotella          -> spazio tra i pulsanti
--     * Alt + rotella           -> quanti pulsanti
--     * tasto destro            -> visibile sempre / solo col mouse sopra
--   Accendi e spegni le barre da /afo opzioni, sezione Barre delle spell.
--
--   Le barre di Blizzard vengono nascoste (non cancellate): spegnendo
--   l'opzione e facendo /reload tornano come prima.
--   Niente si sposta o si ridimensiona in combattimento (il gioco non lo
--   permette): le modifiche fatte in combattimento si applicano dopo.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Bars = {}
ns.Bars = Bars

local lastPress = 0 -- ultimo tasto premuto sulle barre (per la versione B)

-- page: pagina di slot che la barra usa (slot = (page - 1) * 12 + n).
local DEFS = {
	{ id = 1, label = "Barra 1 (principale)", blizz = { "MainActionBar", "MainMenuBar" }, binding = "ACTIONBUTTON", page = 1, paged = true },
	{ id = 2, label = "Barra 2", blizz = { "MultiBarBottomLeft" }, binding = "MULTIACTIONBAR1BUTTON", page = 6 },
	{ id = 3, label = "Barra 3", blizz = { "MultiBarBottomRight" }, binding = "MULTIACTIONBAR2BUTTON", page = 5 },
	{ id = 4, label = "Barra 4 (destra)", blizz = { "MultiBarRight" }, binding = "MULTIACTIONBAR3BUTTON", page = 3 },
	{ id = 5, label = "Barra 5 (destra 2)", blizz = { "MultiBarLeft" }, binding = "MULTIACTIONBAR4BUTTON", page = 4 },
	{ id = 6, label = "Barra 6", blizz = { "MultiBar5" }, binding = "MULTIACTIONBAR5BUTTON", page = 13 },
	{ id = 7, label = "Barra 7", blizz = { "MultiBar6" }, binding = "MULTIACTIONBAR6BUTTON", page = 14 },
	{ id = 8, label = "Barra 8", blizz = { "MultiBar7" }, binding = "MULTIACTIONBAR7BUTTON", page = 15 },
}

local BLIZZ_BUTTONS = {
	"ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
	"MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}

-- Cambio pagina della barra principale: forme, stance, furtività, possessione
-- e Shift + rotella / Shift + numero.
local PAGE_DRIVER = "[possessbar] 12; [bonusbar:5] 11; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
	.. "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; 1"

local bars, buttons = {}, {}
local hider = CreateFrame("Frame")
hider:Hide()

local function cfg(id)
	ns.db.actionbars = ns.db.actionbars or {}
	ns.db.actionbars[id] = ns.db.actionbars[id] or {}
	local c = ns.db.actionbars[id]
	if c.size == nil then c.size = 36 end
	if c.spacing == nil then c.spacing = 4 end
	if c.perRow == nil then c.perRow = 12 end
	if c.count == nil then c.count = 12 end
	if c.fade == nil then c.fade = false end
	return c
end

--------------------------------------------------------------------------------
-- Testo dei tasti abbreviato
--------------------------------------------------------------------------------

local SHORT = {
	{ "SHIFT%-", "S" }, { "CTRL%-", "C" }, { "ALT%-", "A" }, { "META%-", "M" },
	{ "BUTTON", "M" }, { "MOUSEWHEELUP", "WU" }, { "MOUSEWHEELDOWN", "WD" }, { "NUMPAD", "N" },
	{ "SPACE", "Spc" }, { "PAGEUP", "PU" }, { "PAGEDOWN", "PD" }, { "INSERT", "Ins" }, { "DELETE", "Del" },
	{ "HOME", "Hm" }, { "BACKSPACE", "Bk" }, { "CAPSLOCK", "Cap" }, { "MULTIPLY", "*" }, { "DIVIDE", "/" },
	{ "PLUS", "+" }, { "MINUS", "-" }, { "DECIMAL", "." }, { "ESCAPE", "Esc" }, { "ENTER", "Ent" }, { "TAB", "Tab" },
}

local function shortKey(key)
	if not key then return "" end
	for _, r in ipairs(SHORT) do key = key:gsub(r[1], r[2]) end
	return key
end

--------------------------------------------------------------------------------
-- Aggiornamento di un pulsante
--------------------------------------------------------------------------------

local dragging = false

local function actionOf(b)
	local a = b:GetAttribute("action")
	if type(a) ~= "number" then a = b.slot end
	return a
end

local function updateCooldown(b, a)
	local cd = b.cooldown
	-- Il lampo di "pronta" solo per i cooldown veri (non il tempo globale).
	cd.afoLong = false
	if GetActionCooldown then
		pcall(function()
			local _, duration = GetActionCooldown(a)
			if duration and duration > 2 then cd.afoLong = true end
			cd.afoDur = duration
		end)
	end
	if C_ActionBar and C_ActionBar.GetActionCooldownDuration and cd.SetCooldownFromDurationObject then
		local ok = pcall(function() cd:SetCooldownFromDurationObject(C_ActionBar.GetActionCooldownDuration(a)) end)
		if ok then return end
	end
	if GetActionCooldown then
		local ok = pcall(function()
			local start, duration, enable, modRate = GetActionCooldown(a)
			cd:SetCooldown(start, duration, modRate)
		end)
		if ok then return end
	end
	if C_ActionBar and C_ActionBar.GetActionCooldown then
		pcall(function()
			local info = C_ActionBar.GetActionCooldown(a)
			cd:SetCooldown(info.startTime, info.duration, info.modRate)
		end)
	end
end

local function updateUsable(b)
	local a = b.action
	if not a or not b.hasAction then return end
	local r, g, bl = 1, 1, 1
	local usable, noMana = Safe.Call(IsUsableAction, a)
	usable, noMana = Safe.Value(usable), Safe.Value(noMana)
	local inRange = IsActionInRange and Safe.Value(Safe.Call(IsActionInRange, a))
	if inRange == false then
		r, g, bl = 0.95, 0.3, 0.3
	elseif noMana then
		r, g, bl = 0.4, 0.5, 1
	elseif usable == false then
		r, g, bl = 0.4, 0.4, 0.4
	end
	b.icon:SetVertexColor(r, g, bl)
end

local function updateState(b)
	local a = b.action
	if not a then return end
	local checked = Safe.Value(Safe.Call(IsCurrentAction, a)) or Safe.Value(Safe.Call(IsAutoRepeatAction, a))
	b:SetChecked(checked and true or false)
end

local function updateCount(b)
	local a = b.action
	b.count:SetText("")
	if not (a and b.hasAction) then return end
	local consumable = Safe.Value(Safe.Call(IsConsumableAction, a)) or Safe.Value(Safe.Call(IsStackableAction, a))
	if consumable then
		local n = Safe.Call(GetActionCount, a)
		pcall(b.count.SetText, b.count, n)
	end
end

local function updateVisibility(b)
	-- Caselle vuote: appena accennate (o invisibili se scegli di nasconderle).
	-- Casella vuota: fondo scuro trasparente e bordo appena accennato, così
	-- si capisce che lì ci va una spell (o niente, se scegli di nasconderle).
	if b.hasAction or dragging then
		b.art:SetAlpha(1) b.bgTex:SetAlpha(1) b.hotkey:SetAlpha(1)
	elseif ns.db.bars.hideEmpty then
		b.art:SetAlpha(0) b.bgTex:SetAlpha(0) b.hotkey:SetAlpha(0)
	else
		b.art:SetAlpha(0.3) b.bgTex:SetAlpha(0.5) b.hotkey:SetAlpha(0.45)
	end
end

local function updateButton(b)
	local a = actionOf(b)
	b.action = a
	local has = Safe.Value(Safe.Call(HasAction, a)) and true or false
	b.hasAction = has
	local tex = has and Safe.Call(GetActionTexture, a)
	if tex then
		b.icon:SetTexture(tex)
		b.icon:Show()
	else
		b.icon:Hide()
	end
	local text = has and Safe.Value(Safe.Call(GetActionText, a))
	b.macro:SetText((not ns.db.bars.hideMacroNames and text) or "")
	updateCount(b)
	updateState(b)
	updateUsable(b)
	if has then updateCooldown(b, a) else b.cooldown:Clear() end
	updateVisibility(b)
end

local function updateHotkey(b)
	local key = GetBindingKey and GetBindingKey(b.bindingName)
	b.hotkey:SetText(shortKey(key))
end

local function forEach(fn)
	for _, b in ipairs(buttons) do
		local ok, err = pcall(fn, b)
		if not ok then geterrorhandler()(err) end
	end
end

--------------------------------------------------------------------------------
-- Creazione di un pulsante
--------------------------------------------------------------------------------

local function onEnter(self)
	if not self.action or not self.hasAction then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	pcall(GameTooltip.SetAction, GameTooltip, self.action)
	GameTooltip:Show()
	local bar = self.bar
	if bar.cfg.fade then bar:SetAlpha(1) end
end

local function onLeave(self)
	GameTooltip:Hide()
end

local function canPickup()
	if InCombatLockdown() then return false end
	local locked = C_CVar and C_CVar.GetCVarBool and Safe.Call(C_CVar.GetCVarBool, "lockActionBars")
	if locked == nil and LOCK_ACTIONBAR then locked = LOCK_ACTIONBAR == "1" end
	return not locked or IsModifiedClick("PICKUPACTION")
end

local function createButton(bar, def, i)
	local name = "AFOActionBar" .. def.id .. "Button" .. i
	local b = CreateFrame("CheckButton", name, bar, "SecureActionButtonTemplate")
	b.bar = bar
	b.index = i
	b.slot = (def.page - 1) * 12 + i
	b.bindingName = def.binding .. i
	b:SetAttribute("type", "action")
	b:SetAttribute("action", b.slot)
	b:SetAttribute("index", i)
	-- Il pulsante sicuro di Blizzard sceglie da solo tra pressione e rilascio
	-- del tasto in base all'impostazione "lancia alla pressione del tasto".
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:RegisterForDrag("LeftButton", "RightButton")
	-- Shift + click col mouse non lancia: con Shift si trascina la spell per
	-- spostarla. Vale solo per i tasti del mouse (1 e 2): le scorciatoie da
	-- tastiera arrivano come "Keybind" e lanciano sempre, anche con Shift.
	b:SetAttribute("shift-type1", "macro")
	b:SetAttribute("shift-macrotext1", "")
	b:SetAttribute("shift-type2", "macro")
	b:SetAttribute("shift-macrotext2", "")

	-- Grafica: fondo, icona, bordo, testi.
	-- Riquadro: angoli arrotondati, fondo scuro, anello chiaro (stile unico).
	local icon = b:CreateTexture(nil, "ARTWORK")
	b.icon = icon
	local hex = Theme.UseHex()
	local ring, bg, layer = (hex and Theme.HexFrame or Theme.IconFrame)(b, icon)
	b.bgTex = bg
	b.ring = ring
	b.art = layer

	local cd = CreateFrame("Cooldown", name .. "Cooldown", b, "CooldownFrameTemplate")
	cd:SetPoint("TOPLEFT", 1, -1)
	cd:SetPoint("BOTTOMRIGHT", -1, 1)
	cd:SetDrawEdge(false)
	pcall(cd.SetSwipeColor, cd, 0, 0, 0, 0.7)
	if hex then
		cd:ClearAllPoints()
		cd:SetAllPoints(b)
		Theme.HexCooldown(cd)
	end
	b.cooldown = cd

	local textLayer = CreateFrame("Frame", nil, b)
	textLayer:SetAllPoints()
	textLayer:SetFrameLevel(cd:GetFrameLevel() + 2)

	b.hotkey = textLayer:CreateFontString(nil, "OVERLAY")
	b.hotkey:SetFont(Theme.fontBold, 11, "OUTLINE")
	b.hotkey:SetPoint("TOPRIGHT", -2, -3)
	b.hotkey:SetJustifyH("RIGHT")
	b.hotkey:SetTextColor(0.85, 0.87, 0.9)

	b.count = textLayer:CreateFontString(nil, "OVERLAY")
	b.count:SetFont(Theme.fontBold, 12, "OUTLINE")
	b.count:SetPoint("BOTTOMRIGHT", -2, 3)

	b.macro = textLayer:CreateFontString(nil, "OVERLAY")
	b.macro:SetFont(Theme.font, 10, "OUTLINE")
	b.macro:SetPoint("BOTTOMLEFT", 2, 3)
	b.macro:SetPoint("BOTTOMRIGHT", -2, 3)
	b.macro:SetWordWrap(false)
	b.macro:SetTextColor(0.8, 0.8, 0.8)

	-- Stati: passaggio del mouse, pressione, attivo (stessa forma del riquadro).
	b:SetHighlightTexture(b:CreateTexture(nil, "HIGHLIGHT"))
	b:SetPushedTexture(b:CreateTexture(nil, "OVERLAY"))
	b:SetCheckedTexture(b:CreateTexture(nil, "OVERLAY"))
	local a = Theme.colors.accent
	;(hex and Theme.HexStates or Theme.IconStates)(b, a)

	-- Bagliore quando una spell si accende (procs): anello colorato pulsante.
	local glow = CreateFrame("Frame", nil, b)
	glow:SetPoint("TOPLEFT", hex and -5 or -9, hex and 5 or 9)
	glow:SetPoint("BOTTOMRIGHT", hex and 5 or 9, hex and -5 or -9)
	glow:SetFrameLevel(b:GetFrameLevel() + 4)
	local gt = glow:CreateTexture(nil, "OVERLAY")
	gt:SetTexture(Theme.media .. (hex and "HexRing.tga" or "Glow.tga"))
	gt:SetAllPoints()
	gt:SetBlendMode("ADD")
	gt:SetVertexColor(a[1], a[2], a[3], 1)
	local gi = glow:CreateTexture(nil, "OVERLAY", nil, 1)
	gi:SetTexture(Theme.media .. (hex and "HexRing.tga" or "IconOverlay.tga"))
	gi:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	gi:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	gi:SetBlendMode("ADD")
	gi:SetVertexColor(a[1], a[2], a[3], 1)
	local pulse = glow:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local anim = pulse:CreateAnimation("Alpha")
	anim:SetFromAlpha(0.9)
	anim:SetToAlpha(0.4)
	anim:SetDuration(0.8)
	anim:SetSmoothing("IN_OUT")
	glow.pulse = pulse
	glow:Hide()
	b.glow = glow

	-- Lampo quando il cooldown finisce: la spell è di nuovo pronta.
	local ready = b:CreateTexture(nil, "OVERLAY", nil, 6)
	ready:SetTexture(Theme.media .. (hex and "HexFill.tga" or "Glow.tga"))
	if hex then ready:SetAllPoints(b) else
		ready:SetPoint("TOPLEFT", -6, 6)
		ready:SetPoint("BOTTOMRIGHT", 6, -6)
	end
	ready:SetBlendMode("ADD")
	ready:SetVertexColor(0.85, 0.75, 1, 1)
	ready:SetAlpha(0)
	local rg = ready:CreateAnimationGroup()
	local ra = rg:CreateAnimation("Alpha")
	ra:SetFromAlpha(0.6)
	ra:SetToAlpha(0)
	ra:SetDuration(0.4)
	cd:HookScript("OnCooldownDone", function()
		-- Ricarica lunga finita: avviso al centro (CombatText.lua).
		local ok, long = pcall(function() return cd.afoDur and cd.afoDur >= 20 end)
		if ok and long and b.hasAction then ns.Fire("AFO_SPELL_READY", b.icon:GetTexture()) end
		if ns.db.bars.effects ~= false and cd.afoLong then
			cd.afoLong = false
			rg:Stop() rg:Play()
		end
	end)

	-- "Colpo" quando premi: l'icona si schiaccia un attimo.
	local press = icon:CreateAnimationGroup()
	local p1 = press:CreateAnimation("Scale")
	p1:SetScaleFrom(1, 1)
	p1:SetScaleTo(0.86, 0.86)
	p1:SetDuration(0.06)
	p1:SetOrder(1)
	local p2 = press:CreateAnimation("Scale")
	p2:SetScaleFrom(0.86, 0.86)
	p2:SetScaleTo(1, 1)
	p2:SetDuration(0.12)
	p2:SetOrder(2)
	b.pressAnim = press

	b:SetScript("OnEnter", onEnter)
	b:SetScript("OnLeave", onLeave)
	b:SetScript("OnDragStart", function(self)
		if canPickup() and self.action then
			Safe.Call(PickupAction, self.action)
			updateButton(self)
		end
	end)
	b:SetScript("OnReceiveDrag", function(self)
		if not InCombatLockdown() and self.action then
			Safe.Call(PlaceAction, self.action)
			updateButton(self)
		end
	end)
	b:HookScript("OnAttributeChanged", function(self, attr)
		if attr == "action" then updateButton(self) end
	end)
	b:HookScript("PostClick", function(self)
		lastPress = GetTime()
		updateState(self)
		if ns.db.bars.effects ~= false and self.hasAction then self.pressAnim:Stop() self.pressAnim:Play() end
	end)

	-- La barra principale cambia pagina in base a forme e stance.
	if def.paged then
		b:SetAttribute("_childupdate-actionpage", [[
			self:SetAttribute("action", (message - 1) * 12 + self:GetAttribute("index"))
		]])
	end

	buttons[#buttons + 1] = b
	return b
end

--------------------------------------------------------------------------------
-- Barra: disposizione, sfumatura, configurazione con la rotella
--------------------------------------------------------------------------------

local function layout(bar)
	if InCombatLockdown() then
		ns.AfterCombat(function() layout(bar) end)
		return
	end
	local c = bar.cfg
	local size, spacing = c.size, c.spacing
	local count = math.max(1, math.min(12, c.count))
	local perRow = math.max(1, math.min(count, c.perRow))
	local rows = math.ceil(count / perRow)
	for i, b in ipairs(bar.buttons) do
		b:ClearAllPoints()
		b:SetSize(size, size)
		if i <= count then
			local col = (i - 1) % perRow
			local row = math.floor((i - 1) / perRow)
			b:SetPoint("TOPLEFT", bar, "TOPLEFT", col * (size + spacing), -row * (size + spacing))
			b:Show()
		else
			b:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
			b:Hide()
		end
		local hk = math.max(9, math.floor(size * 0.3))
		b.hotkey:SetFont(Theme.fontBold, hk, "OUTLINE")
		b.count:SetFont(Theme.fontBold, hk + 1, "OUTLINE")
	end
	bar:SetSize(perRow * size + (perRow - 1) * spacing, rows * size + (rows - 1) * spacing)
	if c.enabled then bar:Show() else bar:Hide() end
end

-- Le barre devono essere piene? (in combattimento o subito dopo un tasto)
function Bars.Active()
	return InCombatLockdown() or (GetTime() - lastPress < 4)
end

local function updateFade(bar)
	-- Versione B: fuori dal combattimento le spell vanno a metà, piene in
	-- combattimento, col mouse sopra o per qualche secondo dopo un tasto.
	if ns.db.variant == "B" and ns.db.bars.oocFade ~= false and ns.db.locked and not bar.cfg.fade then
		local over = bar:IsMouseOver(4, -4, -4, 4) or (SpellFlyout and SpellFlyout:IsShown())
		local active = InCombatLockdown() or over or dragging or (GetTime() - lastPress < 4)
		bar:SetAlpha(active and 1 or 0.5)
		return
	end
	if not bar.cfg.fade or not ns.db.locked then
		bar:SetAlpha(1)
		return
	end
	local over = bar:IsMouseOver(4, -4, -4, 4) or (SpellFlyout and SpellFlyout:IsShown())
	bar:SetAlpha((over or dragging) and 1 or 0)
end

local function barTooltip(self)
	local bar = self:GetParent()
	local c = bar.cfg
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:AddLine(bar.def.label, 1, 1, 1)
	GameTooltip:AddLine(string.format("%d pulsanti, %d per riga, grandezza %d, spazio %d",
		c.count, c.perRow, c.size, c.spacing), 0.7, 0.7, 0.7)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Trascina: sposta", 0.8, 0.8, 0.8)
	GameTooltip:AddLine("Rotella: grandezza", 0.8, 0.8, 0.8)
	GameTooltip:AddLine("Shift + rotella: pulsanti per riga", 0.8, 0.8, 0.8)
	GameTooltip:AddLine("Ctrl + rotella: spazio", 0.8, 0.8, 0.8)
	GameTooltip:AddLine("Alt + rotella: quanti pulsanti", 0.8, 0.8, 0.8)
	GameTooltip:AddLine("Tasto destro: " .. (c.fade and "sempre visibile" or "solo col mouse sopra"), 0.8, 0.8, 0.8)
	GameTooltip:Show()
end

local function createHandle(bar)
	local h = CreateFrame("Frame", nil, bar)
	h:SetPoint("TOPLEFT", -3, 3)
	h:SetPoint("BOTTOMRIGHT", 3, -3)
	h:SetFrameLevel(bar:GetFrameLevel() + 30)
	h:EnableMouse(true)
	h:EnableMouseWheel(true)
	local t = h:CreateTexture(nil, "OVERLAY")
	t:SetTexture(Theme.white)
	local a = Theme.colors.accent
	t:SetVertexColor(a[1], a[2], a[3], 0.18)
	t:SetAllPoints()
	Theme.Border(h, a[1], a[2], a[3], 0.8, "OVERLAY")
	local label = h:CreateFontString(nil, "OVERLAY")
	label:SetFont(Theme.fontBold, 12, "OUTLINE")
	label:SetPoint("CENTER")
	label:SetText(bar.def.label)
	h:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" and not InCombatLockdown() then
			bar:StartMoving()
			bar.moving = true
		end
	end)
	h:SetScript("OnMouseUp", function(_, button)
		if bar.moving then
			bar:StopMovingOrSizing()
			bar.moving = false
			bar.cfg.point = ns.SavePoint(bar)
		elseif button == "RightButton" then
			bar.cfg.fade = not bar.cfg.fade
			barTooltip(h)
		end
	end)
	h:SetScript("OnMouseWheel", function(self, delta)
		local c = bar.cfg
		if IsShiftKeyDown() then
			c.perRow = math.max(1, math.min(12, c.perRow + delta))
		elseif IsControlKeyDown() then
			c.spacing = math.max(0, math.min(16, c.spacing + delta))
		elseif IsAltKeyDown() then
			c.count = math.max(1, math.min(12, c.count + delta))
		else
			c.size = math.max(20, math.min(64, c.size + delta * 2))
		end
		layout(bar)
		barTooltip(self)
	end)
	h:SetScript("OnEnter", barTooltip)
	h:SetScript("OnLeave", function() GameTooltip:Hide() end)
	h:Hide()
	bar.handle = h
end

-- Dove stava la barra di Blizzard (per partire con la stessa disposizione).
local function blizzardBar(def)
	for _, n in ipairs(def.blizz) do
		local f = _G[n]
		if f and f.GetObjectType then return f end
	end
end

-- Posizioni di partenza ordinate: tre barre in basso al centro sopra la
-- barra XP, due verticali a destra, le altre sopra le prime tre.
local DEFAULT_POINTS = {
	[1] = { "BOTTOM", "BOTTOM", 0, 26 },
	[2] = { "BOTTOM", "BOTTOM", 0, 66 },
	[3] = { "BOTTOM", "BOTTOM", 0, 106 },
	[4] = { "RIGHT", "RIGHT", -8, 0 },
	[5] = { "RIGHT", "RIGHT", -48, 0 },
	[6] = { "BOTTOM", "BOTTOM", 0, 146 },
	[7] = { "BOTTOM", "BOTTOM", 0, 186 },
	[8] = { "BOTTOM", "BOTTOM", 0, 226 },
}

local function barHasActions(def)
	for i = 1, 12 do
		if Safe.Value(Safe.Call(HasAction, (def.page - 1) * 12 + i)) then return true end
	end
	return false
end

-- Prima configurazione (rifatta dalla 0.9: prima accendeva solo la barra 1).
-- Una barra si accende se era attiva nelle impostazioni del gioco oppure se
-- contiene almeno una spell.
local function firstSetup(def, c)
	if c.setupVersion == 2 then return end
	c.setupVersion = 2
	local toggles = {}
	if GetActionBarToggles then toggles = { Safe.Call(GetActionBarToggles) } end
	local enabled = def.id == 1 or toggles[def.id - 1] or barHasActions(def)
	c.enabled = enabled and true or false
	c.point = nil
	c.perRow = (def.id == 4 or def.id == 5) and 1 or 12
end

local function createBar(def)
	local c = cfg(def.id)
	firstSetup(def, c)
	local bar = CreateFrame("Frame", "AFOActionBar" .. def.id, UIParent, "SecureHandlerStateTemplate")
	bar.def, bar.cfg = def, c
	bar:SetFrameStrata("LOW")
	bar:SetMovable(true)
	bar:SetClampedToScreen(true)
	bar:SetSize(10, 10)
	local d = DEFAULT_POINTS[def.id]
	ns.RestorePoint(bar, c.point, { d[1], UIParent, d[2], d[3], d[4] })
	bar.buttons = {}
	for i = 1, 12 do bar.buttons[i] = createButton(bar, def, i) end
	createHandle(bar)

	if def.paged then
		bar:SetAttribute("_onstate-page", [[
			self:SetAttribute("actionpage", newstate)
			control:ChildUpdate("actionpage", newstate)
		]])
		RegisterStateDriver(bar, "page", PAGE_DRIVER)
	end

	local elapsed = 0
	bar:SetScript("OnUpdate", function(self, e)
		elapsed = elapsed + e
		if elapsed < 0.35 then return end
		elapsed = 0
		updateFade(self)
		for _, b in ipairs(self.buttons) do
			if b:IsShown() and b.hasAction then updateUsable(b) end
		end
	end)

	bars[def.id] = bar
	layout(bar)
	return bar
end

--------------------------------------------------------------------------------
-- Tasti: quelli di Blizzard (Barra 1 = ACTIONBUTTON1..12 ecc.) passano ai
-- nostri pulsanti con un'associazione temporanea che vale solo finché
-- All For One è acceso. Non modifica le tue associazioni salvate.
--------------------------------------------------------------------------------

local bindingOwner = CreateFrame("Frame")

local function applyBindings()
	if InCombatLockdown() then ns.AfterCombat(applyBindings) return end
	ClearOverrideBindings(bindingOwner)
	for _, bar in pairs(bars) do
		if bar.cfg.enabled then
			for _, b in ipairs(bar.buttons) do
				if b:IsShown() then
					local keys = { GetBindingKey(b.bindingName) }
					for _, key in ipairs(keys) do
						SetOverrideBindingClick(bindingOwner, false, key, b:GetName(), "Keybind")
					end
				end
			end
		end
	end
	forEach(updateHotkey)
end

--------------------------------------------------------------------------------
-- Barre di Blizzard: nascoste dentro un frame invisibile
--------------------------------------------------------------------------------

local function hideBlizzardBars()
	if InCombatLockdown() then ns.AfterCombat(hideBlizzardBars) return end
	for _, def in ipairs(DEFS) do
		for _, n in ipairs(def.blizz) do
			local f = _G[n]
			if f and f.SetAlpha then
				f:SetAlpha(0)
				pcall(f.EnableMouse, f, false)
				if f.UnregisterAllEvents and n ~= "MainMenuBar" then pcall(f.UnregisterAllEvents, f) end
			end
		end
	end
	for _, prefix in ipairs(BLIZZ_BUTTONS) do
		for i = 1, 12 do
			local b = _G[prefix .. i]
			if b then
				pcall(b.UnregisterAllEvents, b)
				pcall(b.SetParent, b, hider)
				pcall(b.SetAttribute, b, "statehidden", true)
			end
		end
	end
	-- Pezzi decorativi della barra principale.
	for _, get in ipairs({
		function() return MainMenuBar and MainMenuBar.EndCaps end,
		function() return MainMenuBar and MainMenuBar.BorderArt end,
		function() return MainActionBar and MainActionBar.EndCaps end,
		function() return MainActionBar and MainActionBar.BorderArt end,
		function() return MainMenuBar and MainMenuBar.ActionBarPageNumber end,
		function() return MainActionBar and MainActionBar.ActionBarPageNumber end,
	}) do
		local ok, r = pcall(get)
		if ok and r and r.SetAlpha then r:SetAlpha(0) end
	end
end

--------------------------------------------------------------------------------
-- Avvio ed eventi
--------------------------------------------------------------------------------

local built = false

function Bars.Build()
	if built or not ns.db.bars.custom then return end
	if InCombatLockdown() then ns.AfterCombat(Bars.Build) return end
	built = true
	local ok, err = pcall(function()
		for _, def in ipairs(DEFS) do createBar(def) end
	end)
	if not ok then
		geterrorhandler()(err)
		ns.Print("le barre nuove non sono partite: restano quelle di Blizzard.")
		return
	end
	hideBlizzardBars()
	applyBindings()
	forEach(updateButton)
	ns.Fire("BARS_BUILT")
end

ns.OnLogin(function() Bars.Build() end)

local ev = CreateFrame("Frame")
local EVENTS = {
	"ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_STATE", "ACTIONBAR_UPDATE_USABLE", "ACTIONBAR_UPDATE_COOLDOWN",
	"SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_PAGE_CHANGED",
	"PLAYER_TARGET_CHANGED", "UPDATE_SHAPESHIFT_FORM", "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL",
	"PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "UPDATE_BINDINGS",
	"BAG_UPDATE_DELAYED", "UNIT_INVENTORY_CHANGED", "PLAYER_ENTERING_WORLD", "UPDATE_MACROS", "CURSOR_CHANGED",
	"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "LEARNED_SPELL_IN_TAB",
	"SPELLS_CHANGED",
}
for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end

local function spellOf(b)
	if not b.action then return end
	local kind, id = Safe.Call(GetActionInfo, b.action)
	kind, id = Safe.Value(kind), Safe.Value(id)
	if kind == "spell" then return id end
	if kind == "macro" and GetMacroSpell then return Safe.Value(Safe.Call(GetMacroSpell, id)) end
end

ev:SetScript("OnEvent", function(_, event, arg1)
	if not built then return end
	if event == "ACTIONBAR_SLOT_CHANGED" then
		forEach(function(b) if b.action == arg1 or arg1 == 0 then updateButton(b) end end)
	elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
		forEach(function(b) if b.hasAction then updateCooldown(b, b.action) end end)
	elseif event == "ACTIONBAR_UPDATE_USABLE" or event == "SPELL_UPDATE_USABLE" or event == "PLAYER_TARGET_CHANGED" then
		forEach(function(b) if b.hasAction then updateUsable(b) end end)
	elseif event == "ACTIONBAR_UPDATE_STATE" or event == "START_AUTOREPEAT_SPELL" or event == "STOP_AUTOREPEAT_SPELL"
		or event == "PLAYER_ENTER_COMBAT" or event == "PLAYER_LEAVE_COMBAT" then
		forEach(updateState)
	elseif event == "BAG_UPDATE_DELAYED" or event == "UNIT_INVENTORY_CHANGED" then
		forEach(updateCount)
	elseif event == "UPDATE_BINDINGS" then
		applyBindings()
	elseif event == "ACTIONBAR_SHOWGRID" then
		dragging = true
		forEach(updateVisibility)
	elseif event == "ACTIONBAR_HIDEGRID" then
		dragging = false
		forEach(updateVisibility)
	elseif event == "CURSOR_CHANGED" then
		local kind = GetCursorInfo and GetCursorInfo()
		local now = kind == "spell" or kind == "item" or kind == "macro" or kind == "mount"
			or kind == "petaction" or kind == "companion" or kind == "equipmentset"
		if now ~= dragging then
			dragging = now and true or false
			forEach(updateVisibility)
		end
	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
		local show = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
		local id = Safe.Value(arg1)
		forEach(function(b)
			if id and spellOf(b) == id then
				b.glow:SetShown(show)
				if show then b.glow.pulse:Play() else b.glow.pulse:Stop() end
				if show and not b.afoProcAlerted then ns.Fire("AFO_PROC", b.icon:GetTexture()) end
				b.afoProcAlerted = show
			end
		end)
	else
		forEach(updateButton)
	end
end)

ns.Listen("LOCK_CHANGED", function(locked)
	for _, bar in pairs(bars) do
		bar.handle:SetShown(not locked)
		updateFade(bar)
	end
end)

-- Rimette posizione e misure di tutte le barre da ns.db (usato dal
-- pannello in basso).
function Bars.Relayout()
	if InCombatLockdown() then ns.AfterCombat(Bars.Relayout) return end
	for _, bar in pairs(bars) do
		local d = DEFAULT_POINTS[bar.def.id]
		ns.RestorePoint(bar, bar.cfg.point, { d[1], UIParent, d[2], d[3], d[4] })
		layout(bar)
	end
	applyBindings()
	forEach(updateButton)
end

ns.Listen("POSITIONS_RESET", function()
	if InCombatLockdown() then return end
	for _, bar in pairs(bars) do
		bar.cfg.point = nil
		local d = DEFAULT_POINTS[bar.def.id]
		ns.RestorePoint(bar, nil, { d[1], UIParent, d[2], d[3], d[4] })
	end
end)

--------------------------------------------------------------------------------
-- Opzioni
--------------------------------------------------------------------------------

ns.Option({
	section = "Barre delle spell", label = "Barre nuove di All For One (al posto di quelle di Blizzard)",
	get = function() return ns.db.bars.custom end,
	set = function(v) ns.db.bars.custom = v ns.Print("Serve /reload per applicare.") end,
	note = "Serve /reload. /afo unlock per spostarle e configurarle con la rotella.",
})
for _, def in ipairs(DEFS) do
	ns.Option({
		section = "Barre delle spell", label = "Mostra " .. def.label,
		get = function() return cfg(def.id).enabled end,
		set = function(v)
			cfg(def.id).enabled = v
			local bar = bars[def.id]
			if bar then
				layout(bar)
				applyBindings()
			end
		end,
	})
end

ns.Command("barre", "mostra quali barre sono accese", function()
	for _, def in ipairs(DEFS) do
		local c = cfg(def.id)
		print(string.format("  %s: %s, %d pulsanti, grandezza %d", def.label, c.enabled and "accesa" or "spenta", c.count, c.size))
	end
	ns.Print("/afo unlock e poi rotella sopra una barra per cambiarla.")
end)
ns.Toggle("Barre delle spell", "Effetti sulle spell (pressione, lampo a cooldown finito)", "bars", "effects")
ns.Toggle("Barre delle spell", "Icone a esagono (spell, aure e buff)", "style", "hexIcons", function() ns.Print("Serve /reload per applicare.") end, "Serve /reload.")
