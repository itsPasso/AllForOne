--------------------------------------------------------------------------------
-- All For One: barre delle spell (restyle)
--   Cambia SOLO l'aspetto dei pulsanti di Blizzard: icone quadrate con bordo
--   sottile, numeri dei tasti più leggibili, niente decorazioni.
--   Non crea pulsanti nuovi e non tocca cosa fanno i pulsanti: posizione e
--   dimensione delle barre si decidono dalla Modalità modifica del gioco
--   (Esc > Modalità modifica), che su Forever è già completa.
--   Tutto viene applicato fuori dal combattimento.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local BARS = {
	{ "ActionButton", 12 },
	{ "MultiBarBottomLeftButton", 12 },
	{ "MultiBarBottomRightButton", 12 },
	{ "MultiBarRightButton", 12 },
	{ "MultiBarLeftButton", 12 },
	{ "MultiBar5Button", 12 },
	{ "MultiBar6Button", 12 },
	{ "MultiBar7Button", 12 },
	{ "PetActionButton", 10 },
	{ "StanceButton", 10 },
	{ "MultiCastActionButton", 12 }, -- totem dello sciamano
}

local BAR_FRAMES = {
	"MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
	"MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
	"StanceBar", "PetActionBar", "PossessActionBar",
}

local skinned = {}
local shortenHotkey, updateEmpty -- definite più sotto

local function hideRegion(region)
	if region and region.SetAlpha then region:SetAlpha(0) end
end

-- Il gioco a volte rimette la cornice originale: la rinascondiamo.
local function keepHidden(button, method)
	if type(button[method]) ~= "function" then return end
	hooksecurefunc(button, method, function(self)
		local normal = self.GetNormalTexture and self:GetNormalTexture()
		hideRegion(normal)
	end)
end

local function addBorder(button)
	local b = Theme.colors.border
	local frame = CreateFrame("Frame", nil, button)
	frame:SetAllPoints()
	frame:SetFrameLevel(button:GetFrameLevel() + 1)
	local function edge(p1, p2, w, h)
		local t = frame:CreateTexture(nil, "OVERLAY")
		t:SetTexture(Theme.white)
		t:SetVertexColor(1, 1, 1, 0.22)
		t:SetPoint(p1)
		t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
	end
	edge("TOPLEFT", "TOPRIGHT", nil, 1)
	edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
	edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
	edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)

	local bg = button:CreateTexture(nil, "BACKGROUND", nil, -7)
	bg:SetTexture(Theme.white)
	bg:SetVertexColor(0.04, 0.045, 0.06, 0.75)
	bg:SetAllPoints()
	button.afoBg = bg
	button.afoBorder = frame
	return frame
end

local function styleFont(fs, size, outline)
	if fs and fs.SetFont then
		fs:SetFont(Theme.font, size, outline or "OUTLINE")
		fs:SetShadowOffset(0, 0)
	end
end

local REPLACE = {
	{ "Mouse Button ", "M" }, { "Middle Mouse", "M3" }, { "Mouse Wheel Up", "WU" }, { "Mouse Wheel Down", "WD" },
	{ "Num Pad ", "N" }, { "NUMPAD", "N" }, { "BUTTON", "M" }, { "MOUSEWHEELUP", "WU" }, { "MOUSEWHEELDOWN", "WD" },
	{ "SHIFT%-", "S" }, { "CTRL%-", "C" }, { "ALT%-", "A" }, { "s%-", "S" }, { "c%-", "C" }, { "a%-", "A" },
	{ "Spacebar", "Spc" }, { "Page Up", "PU" }, { "Page Down", "PD" }, { "Insert", "Ins" }, { "Delete", "Del" },
	{ "Home", "Hm" }, { "End", "End" }, { "Backspace", "Bk" }, { "Capslock", "Cap" },
}

local rewriting = false
shortenHotkey = function(fs, text)
	if rewriting or type(text) ~= "string" then return end
	if Safe.IsSecret(text) then return end
	local short = text
	if RANGE_INDICATOR and text == RANGE_INDICATOR then short = "" end
	for _, r in ipairs(REPLACE) do short = short:gsub(r[1], r[2]) end
	if short ~= text then
		rewriting = true
		fs:SetText(short)
		rewriting = false
	end
end

-- Caselle vuote invisibili, tranne quando trascini una spell sulla barra.
local dragging = false
updateEmpty = function(button)
	if not (button and button.afoBorder) then return end
	local action = button.action
	if type(action) ~= "number" or Safe.IsSecret(action) or not HasAction then return end
	local has = Safe.Call(HasAction, action)
	local show = (has and true or false) or dragging or not ns.db.bars.hideEmpty
	button.afoBorder:SetAlpha(show and 1 or 0)
	if button.afoBg then button.afoBg:SetAlpha(show and 1 or 0) end
end

local function skinButton(button)
	if not button or skinned[button] then return end
	skinned[button] = true
	local name = button:GetName() or ""

	local icon = button.icon or button.Icon or _G[name .. "Icon"]
	if icon then
		if button.IconMask and icon.RemoveMaskTexture then pcall(icon.RemoveMaskTexture, icon, button.IconMask) end
	end

	hideRegion(button.GetNormalTexture and button:GetNormalTexture())
	hideRegion(_G[name .. "NormalTexture"])
	hideRegion(button.SlotArt)
	hideRegion(button.SlotBackground)
	hideRegion(button.RightDivider)
	hideRegion(button.BottomDivider)
	hideRegion(_G[name .. "FloatingBG"])
	keepHidden(button, "SetNormalTexture")
	keepHidden(button, "SetNormalAtlas")

	local hl = button.GetHighlightTexture and button:GetHighlightTexture()
	if hl then
		hl:SetTexture(Theme.white)
		hl:SetVertexColor(1, 1, 1, 0.15)
		hl:SetAllPoints(icon or button)
	end
	local pushed = button.GetPushedTexture and button:GetPushedTexture()
	if pushed then
		pushed:SetTexture(Theme.white)
		pushed:SetVertexColor(0, 0, 0, 0.35)
		pushed:SetAllPoints(icon or button)
	end
	local checked = button.GetCheckedTexture and button:GetCheckedTexture()
	if checked then
		checked:SetTexture(Theme.white)
		local a = Theme.colors.accent
		checked:SetVertexColor(a[1], a[2], a[3], 0.3)
		checked:SetAllPoints(icon or button)
	end

	local cooldown = button.cooldown or button.Cooldown or _G[name .. "Cooldown"]
	if cooldown then
		cooldown:ClearAllPoints()
		cooldown:SetPoint("TOPLEFT", 1, -1)
		cooldown:SetPoint("BOTTOMRIGHT", -1, 1)
	end

	styleFont(button.HotKey or _G[name .. "HotKey"], ns.db.bars.hotkeySize or 11)
	styleFont(button.Count or _G[name .. "Count"], 12)
	styleFont(button.Name or _G[name .. "Name"], 10)
	local macro = button.Name or _G[name .. "Name"]
	if macro and ns.db.bars.hideMacroNames then macro:SetAlpha(0) end

	-- Stessa forma delle barre nuove: angoli arrotondati e anello chiaro.
	local hex = Theme.UseHex()
	;(hex and Theme.HexFrame or Theme.IconFrame)(button, icon)
	;(hex and Theme.HexStates or Theme.IconStates)(button, Theme.colors.accent)
	if hex and cooldown then
		cooldown:ClearAllPoints()
		cooldown:SetAllPoints(button)
		Theme.HexCooldown(cooldown)
	end
	if button.afoIconLayer then button.afoBorder = button.afoIconLayer end
	if button.afoIconBg then button.afoBg = button.afoIconBg end

	-- Tasti abbreviati (S1 al posto di s-1, M4 al posto di Mouse Button 4...).
	local hotkey = button.HotKey or _G[name .. "HotKey"]
	if hotkey then
		hotkey:ClearAllPoints()
		hotkey:SetPoint("TOPRIGHT", -2, -3)
		hotkey:SetJustifyH("RIGHT")
		hooksecurefunc(hotkey, "SetText", shortenHotkey)
		shortenHotkey(hotkey, hotkey:GetText())
	end
	if type(button.UpdateHotkeys) == "function" then
		hooksecurefunc(button, "UpdateHotkeys", function(self) if hotkey then shortenHotkey(hotkey, hotkey:GetText()) end end)
	end
	if type(button.Update) == "function" then
		hooksecurefunc(button, "Update", updateEmpty)
	end
	updateEmpty(button)
end

local ART = {
	function() return MainMenuBar and MainMenuBar.EndCaps end,
	function() return MainMenuBar and MainMenuBar.BorderArt end,
	function() return MainMenuBar and MainMenuBar.Background end,
	function() return MainMenuBarArtFrame end,
	function() return MainMenuBarArtFrameBackground end,
	function() return MainMenuBarLeftEndCap end,
	function() return MainMenuBarRightEndCap end,
	function() return MainActionBar and MainActionBar.EndCaps end,
	function() return MainActionBar and MainActionBar.BorderArt end,
}

local function hideArt()
	if not ns.db.bars.hideArt then return end
	for _, get in ipairs(ART) do
		local ok, region = pcall(get)
		if ok and region and region.SetAlpha then region:SetAlpha(0) end
	end
end

local function skinAll()
	if not ns.db.bars.enabled then return end
	if InCombatLockdown() then
		ns.AfterCombat(skinAll)
		return
	end
	local function try(button)
		if not button or skinned[button] then return end
		local ok, err = pcall(skinButton, button)
		if not ok then geterrorhandler()(err) end
	end
	-- Con le barre nuove di All For One qui restano solo famiglio e stance.
	local custom = ns.db.bars.custom
	for _, bar in ipairs(BARS) do
		if not custom or bar[1] == "PetActionButton" or bar[1] == "StanceButton" or bar[1] == "MultiCastActionButton" then
			for i = 1, bar[2] do try(_G[bar[1] .. i]) end
		end
	end
	-- Chiama e richiama totem: stessi esagoni.
	try(_G.MultiCastSummonSpellButton)
	try(_G.MultiCastRecallSpellButton)
	-- Le caselle quadrate degli elementi dietro ai totem: via, restano gli esagoni.
	for i = 1, 4 do
		local slot = _G["MultiCastSlotButton" .. i]
		if slot and slot.GetRegions then
			for _, r in ipairs({ slot:GetRegions() }) do hideRegion(r) end
		end
	end
	if _G.MultiCastActionBarFrame and MultiCastActionBarFrame.GetRegions then
		for _, r in ipairs({ MultiCastActionBarFrame:GetRegions() }) do hideRegion(r) end
	end
	if custom then hideArt() return end
	-- Le barre moderne tengono i loro pulsanti in .actionButtons: così prendiamo
	-- anche quelli con nomi diversi (barre laterali, barre extra).
	for _, barName in ipairs(BAR_FRAMES) do
		local bar = _G[barName]
		if bar and type(bar.actionButtons) == "table" then
			for _, button in pairs(bar.actionButtons) do try(button) end
		end
	end
	-- Borse: stesso stile dei pulsanti.
	try(MainMenuBarBackpackButton)
	for i = 0, 3 do try(_G["CharacterBag" .. i .. "Slot"]) end
	try(CharacterReagentBag0Slot)
	hideArt()
end

ns.OnLogin(function() C_Timer.After(1, skinAll) end)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, skinAll) end)
-- Barre aggiunte o mostrate dopo (es. la barra del famiglio).
ns.On("UPDATE_MULTI_CAST_ACTIONBAR", function() C_Timer.After(0.5, skinAll) end)
ns.On("PET_BAR_UPDATE", function() C_Timer.After(0.5, skinAll) end)

local needsReload = "Per spegnerlo del tutto serve /reload."
ns.Toggle("Barre delle spell", "Nuovo stile dei pulsanti", "bars", "enabled", function(v)
	if v then skinAll() else ns.Print(needsReload) end
end, needsReload)
ns.Toggle("Barre delle spell", "Nascondi i nomi delle macro", "bars", "hideMacroNames", function(v)
	for button in pairs(skinned) do
		local macro = button.Name or _G[(button:GetName() or "") .. "Name"]
		if macro then macro:SetAlpha(v and 0 or 1) end
	end
end)
ns.Toggle("Barre delle spell", "Nascondi grifoni e decorazioni", "bars", "hideArt", function(v)
	if v then hideArt() else ns.Print(needsReload) end
end)

local function refreshEmpty()
	for button in pairs(skinned) do pcall(updateEmpty, button) end
end
ns.On("ACTIONBAR_SLOT_CHANGED", function() refreshEmpty() end)
ns.On("ACTIONBAR_PAGE_CHANGED", function() C_Timer.After(0, refreshEmpty) end)
ns.On("UPDATE_BONUS_ACTIONBAR", function() C_Timer.After(0, refreshEmpty) end)
ns.On("ACTIONBAR_SHOWGRID", function() dragging = true refreshEmpty() end)
ns.On("ACTIONBAR_HIDEGRID", function() dragging = false refreshEmpty() end)
ns.On("CURSOR_CHANGED", function()
	local kind = GetCursorInfo and GetCursorInfo()
	local now = kind == "spell" or kind == "item" or kind == "macro" or kind == "mount" or kind == "petaction"
	if now ~= dragging then dragging = now refreshEmpty() end
end)
ns.Toggle("Barre delle spell", "Nascondi le caselle vuote (ricompaiono quando trascini una spell)", "bars", "hideEmpty", function()
	refreshEmpty()
end)
