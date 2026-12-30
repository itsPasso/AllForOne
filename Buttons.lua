--------------------------------------------------------------------------------
-- All For One: Retail: barre delle magie
--   Cambia solo l'aspetto dei pulsanti di Blizzard: icona piena, bordo sottile,
--   tasti abbreviati, niente decorazioni. Non crea pulsanti e non tocca quello
--   che fanno: posto, grandezza e numero si scelgono dalla Modalità modifica.
--   Nessun dato viene scritto dentro i pulsanti di Blizzard: ciò che ci serve
--   sta nella tabella "skins", così il gioco li considera ancora suoi.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
	"MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "PossessActionBar" }
local SIDE = { "MultiBarRight", "MultiBarLeft" }
local EXTRA = { "MultiBarRight", "MultiBarLeft", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBar5", "MultiBar6", "MultiBar7" }
local OTHERS = { "Bartender4", "Dominos", "ElvUI", "Masque" }

local skins = {}
local dragging = false

local function cfg() return ns.db.buttons end

-- Un altro add-on che rifà le barre ha la precedenza.
local function other()
	for _, name in ipairs(OTHERS) do if C_AddOns.IsAddOnLoaded(name) then return name end end
end


--------------------------------------------------------------------------------
-- Tasti abbreviati: SHIFT-BUTTON4 diventa SM4, uguale in ogni lingua
--------------------------------------------------------------------------------

local KEYS = { { "ALT%-", "A" }, { "CTRL%-", "C" }, { "SHIFT%-", "S" }, { "META%-", "" }, { "MOUSEWHEELUP", "R+" }, { "MOUSEWHEELDOWN", "R-" },
	{ "BUTTON", "M" }, { "NUMPAD", "N" }, { "SPACE", "Sp" }, { "PAGEUP", "P+" }, { "PAGEDOWN", "P-" }, { "INSERT", "Ins" }, { "DELETE", "Can" },
	{ "BACKSPACE", "Bk" }, { "CAPSLOCK", "BM" }, { "HOME", "In" }, { "END", "Fi" } }

function ns.ShortKey(action)
	local key = action and Safe.Value(Safe.Call(GetBindingKey, action))
	if not key or key:find("^PAD") or key:find("%-PAD") then return end
	for _, k in ipairs(KEYS) do key = key:gsub(k[1], k[2]) end
	return #key <= 5 and key or nil
end

local function keyText(button) return ns.ShortKey(button.bindingAction or button.commandName) end

local function drawKey(button)
	local hotkey = button.HotKey
	if not hotkey then return end
	hotkey:SetAlpha(cfg().keys and 1 or 0)
	local text = keyText(button)
	if text then hotkey:SetText(text) end
end

--------------------------------------------------------------------------------
-- Un pulsante
--------------------------------------------------------------------------------

local function media(part) return ns.mediaPath .. (cfg().shape == "square" and "Square" or "Round") .. part .. ".tga" end

local function flat(texture, icon, file, r, g, b, a, blend)
	if not texture then return end
	texture:SetTexture(file)
	texture:SetTexCoord(0, 1, 0, 1)
	texture:SetVertexColor(r, g, b, a)
	texture:SetBlendMode(blend or "BLEND")
	texture:ClearAllPoints()
	texture:SetAllPoints(icon)
end

local function ringColor()
	local border = cfg().border
	if border == "gold" then return 1, 0.82, 0, 0.85 end
	if border == "class" then
		local r, g, b = Theme.Class(select(2, UnitClass("player")))
		return r, g, b, 0.9
	end
	return 0.32, 0.32, 0.36, 0.9
end

-- Vuoto, equipaggiato: cambia col contenuto.
local function drawState(button)
	local s = skins[button]
	if not s then return end
	local full = button.icon:IsShown()
	local show = full or dragging or not cfg().clean
	s.back:SetAlpha(show and 0.55 or 0)
	s.frame:SetAlpha(show and (full and 1 or 0.5) or 0)
	if not full then s.far:Hide() end
	if button.Border and button.Border:IsShown() then s.ring:SetVertexColor(0.2, 0.9, 0.3, 0.95)
	else s.ring:SetVertexColor(ringColor()) end
end

-- La cornice: il gioco la rimette a ogni cambio di barra, noi la ritogliamo.
local function dress(button)
	local s, icon = skins[button], button.icon
	for _, key in ipairs({ "NormalTexture", "SlotArt", "SlotBackground", "Border" }) do
		if button[key] then button[key]:SetAlpha(0) end
	end
	local mask, ring = media("Mask"), media("Ring")
	flat(button.PushedTexture, icon, mask, 0, 0, 0, 0.4)
	flat(button.HighlightTexture, icon, ring, 1, 1, 1, 0.8, "ADD")
	flat(button.CheckedTexture, icon, ring, 1, 0.82, 0, 1, "ADD")
	s.back:SetTexture(mask)
	s.far:SetTexture(mask)
	s.edge:SetTexture(media("Edge"))
	s.ring:SetTexture(ring)
	if button.IconMask then
		button.IconMask:SetTexture(mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		button.IconMask:ClearAllPoints()
		button.IconMask:SetAllPoints(icon)
	end
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	for _, key in ipairs({ "cooldown", "lossOfControlCooldown" }) do
		local c = button[key]
		if c then
			c:ClearAllPoints()
			c:SetAllPoints(icon)
			if key == "cooldown" then c:SetSwipeTexture(mask, 0, 0, 0, 0.65) else c:SetSwipeTexture(mask, 0.17, 0, 0, 0.65) end
		end
	end
	if button.Name then button.Name:SetAlpha(cfg().names and 1 or 0) end
	drawKey(button)
	drawState(button)
end

local function skin(button)
	if skins[button] or not button.icon then return end
	local s = {}
	s.back = button:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.back:SetAllPoints(button.icon)
	s.back:SetVertexColor(0.05, 0.05, 0.06)
	s.frame = CreateFrame("Frame", nil, button)
	s.frame:SetAllPoints(button.icon)
	s.frame:SetFrameLevel(button:GetFrameLevel() + 1)
	s.far = s.frame:CreateTexture(nil, "BACKGROUND")
	s.far:SetAllPoints()
	s.far:SetVertexColor(0.85, 0.08, 0.08, 0.42)
	s.far:Hide()
	s.edge = s.frame:CreateTexture(nil, "BORDER")
	s.edge:SetAllPoints()
	s.ring = s.frame:CreateTexture(nil, "ARTWORK")
	s.ring:SetAllPoints()
	skins[button] = s
	dress(button)
	local function on(method, fn)
		if type(button[method]) == "function" then
			hooksecurefunc(button, method, function(self) if ns.Enabled("buttons") then fn(self) end end)
		end
	end
	on("UpdateButtonArt", dress)
	on("Update", drawState)
	on("UpdateHotkeys", drawKey)
end

-- Bersaglio lontano: icona rossa, oltre al tasto che il gioco colora già.
local function far(button, checks, near)
	local s = skins[button]
	if not s or Safe.IsSecret(checks) or Safe.IsSecret(near) then return end
	s.far:SetShown(checks and not near and cfg().range or false)
end
if ActionButton_UpdateRangeIndicator then hooksecurefunc("ActionButton_UpdateRangeIndicator", far) end

--------------------------------------------------------------------------------
-- Decorazioni e barre che compaiono col mouse
--------------------------------------------------------------------------------

local function drawArt()
	local bar = MainActionBar
	if not bar then return end
	local alpha = ns.Enabled("buttons") and cfg().clean and 0 or 1
	if bar.BorderArt then bar.BorderArt:SetAlpha(alpha) end
	if bar.EndCaps then bar.EndCaps:SetAlpha(alpha) end
	for _, pool in ipairs({ bar.HorizontalDividersPool or false, bar.VerticalDividersPool or false }) do
		if pool then for divider in pool:EnumerateActive() do divider:SetAlpha(alpha) end end
	end
end

local faded = {}
local function fade()
	if cfg().fade == "off" and not next(faded) then return end
	local mode = ns.Enabled("buttons") and not other() and cfg().fade or "off"
	local list = mode == "side" and SIDE or mode == "extra" and EXTRA or {}
	local open = dragging or (EditModeManagerFrame and EditModeManagerFrame:IsShown())
		or (QuickKeybindFrame and QuickKeybindFrame:IsShown()) or (SpellFlyout and SpellFlyout:IsShown())
	-- Il mouse su una barra le mostra tutte, così non si inseguono.
	if not open then
		for _, name in ipairs(list) do
			if _G[name] and _G[name]:IsVisible() and _G[name]:IsMouseOver(6, -6, -6, 6) then open = true break end
		end
	end
	local want = {}
	for _, name in ipairs(list) do want[name] = open and 1 or 0 end
	for name in pairs(faded) do want[name] = want[name] or 1 end
	for name, target in pairs(want) do
		local bar = _G[name]
		if bar then
			local now = faded[name] or 1
			local step = target > now and math.min(target, now + 0.34) or math.max(target, now - 0.12)
			if step ~= now then bar:SetAlpha(step) end
			faded[name] = step < 1 and step or nil
		end
	end
end

--------------------------------------------------------------------------------
-- Avvio
--------------------------------------------------------------------------------

local function states() for button in pairs(skins) do drawState(button) end end

local watching
local function apply()
	if other() then return end
	ns.AfterCombat(function()
		drawArt()
		if not ns.Enabled("buttons") then return end
		for _, name in ipairs(BARS) do
			for _, button in pairs(_G[name] and _G[name].actionButtons or {}) do
				if skins[button] then dress(button) else Safe.Run(skin, button) end
			end
		end
		if watching then return end
		watching = true
		if MainActionBar and MainActionBar.UpdateDividers then hooksecurefunc(MainActionBar, "UpdateDividers", drawArt) end
		C_Timer.NewTicker(0.05, fade)
	end)
end
ns.OnLogin(apply)

local later = ns.Throttle(0.1, states)
for _, e in ipairs({ "PET_BAR_UPDATE", "UPDATE_SHAPESHIFT_FORMS", "UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_SLOT_CHANGED", "PLAYER_ENTERING_WORLD" }) do ns.On(e, later) end
ns.On("ACTIONBAR_SHOWGRID", function() dragging = true states() end)
ns.On("ACTIONBAR_HIDEGRID", function() dragging = false later() end)

ns.Module({
	key = "buttons", group = "Interfaccia", name = "Barre delle magie", icon = "Interface\\Icons\\Spell_Nature_Lightning", reload = true,
	desc = "Pulsanti puliti e moderni sulle barre di Blizzard. Per spostarle o ingrandirle: Esc > Modalità modifica.",
	status = function() local name = other() return name and "le gestisce " .. name or nil end,
	onChange = apply,
	options = {
		{ type = "choice", key = "shape", label = "Forma", values = { { "round", "Arrotondata" }, { "square", "Quadrata" } } },
		{ type = "choice", key = "border", label = "Bordo", values = { { "dark", "Scuro" }, { "gold", "Oro" }, { "class", "Colore classe" } } },
		{ type = "choice", key = "fade", label = "Si vedono", values = { { "off", "Sempre tutte" }, { "side", "Laterali col mouse" }, { "extra", "Altre col mouse" } } },
		{ type = "check", key = "clean", label = "Senza grifoni e caselle vuote" },
		{ type = "check", key = "range", label = "Icona rossa se il bersaglio è lontano" },
		{ type = "check", key = "keys", label = "Mostra i tasti" },
		{ type = "check", key = "names", label = "Mostra i nomi delle macro" },
	},
})
