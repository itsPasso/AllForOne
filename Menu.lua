--------------------------------------------------------------------------------
-- All For One: Retail: menu
--   Una finestra sola, senza scorrere: a sinistra i pezzi dell'add-on con la
--   spunta per accenderli o spegnerli, a destra le poche opzioni di quello
--   scelto. Si apre dal pulsante sulla minimappa, da /afo o da Esc > Opzioni >
--   AddOn. I pezzi si dichiarano da soli con ns.Module (vedi Core.lua).
--------------------------------------------------------------------------------

local addonName, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Menu = {}
ns.Menu = Menu

local GROUPS = { "Mondo", "Combattimento", "Oggetti", "Interfaccia" }
local LEFT, WIDTH, ROW, HEAD = 206, 600, 24, 21

local win, selected
local rows, pages = {}, {}

--------------------------------------------------------------------------------
-- Pezzi della finestra
--------------------------------------------------------------------------------

local function checkbox(parent, size, get, set)
	local c = CreateFrame("CheckButton", nil, parent, "MinimalCheckboxTemplate")
	c:SetSize(size, size)
	c.Refresh = function(self) self:SetChecked(get()) end
	c:SetScript("OnClick", function(self)
		local on = self:GetChecked() and true or false
		PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		set(on)
	end)
	return c
end

local function drawOption(page, m, o, y)
	local db = ns.db[m.key]
	if o.type == "check" then
		local c = checkbox(page, 22, function() return db[o.key] and true or false end,
			function(on) ns.SetOption(m, o, on) end)
		c:SetPoint("TOPLEFT", 0, -y)
		local label = Theme.Text(page, "GameFontHighlight")
		label:SetPoint("LEFT", c, "RIGHT", 6, 0)
		label:SetText(o.label)
		c:SetHitRectInsets(0, -label:GetStringWidth() - 8, 0, 0)
		page.widgets[#page.widgets + 1] = c
		y = y + 24
	elseif o.type == "choice" then
		local label = Theme.Text(page, "GameFontHighlight")
		label:SetPoint("TOPLEFT", 2, -y - 6)
		label:SetText(o.label)
		local d = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
		d:SetWidth(150)
		d:SetPoint("TOPRIGHT", 0, -y)
		d:SetupMenu(function(_, root)
			for _, v in ipairs(o.values) do
				root:CreateRadio(v[2], function() return db[o.key] == v[1] end, function() ns.SetOption(m, o, v[1]) end)
			end
		end)
		d.Refresh = function(self) self:GenerateMenu() end
		page.widgets[#page.widgets + 1] = d
		y = y + 32
	elseif o.type == "button" then
		local b = Theme.Button(page, o.label, 180, function() Safe.Run(o.click) end)
		b:SetPoint("TOPLEFT", 0, -y - 2)
		y = y + 30
	end
	if o.note then
		local n = Theme.Text(page, "GameFontHighlightSmall", Theme.colors.muted)
		n:SetWordWrap(true)
		n:SetWidth(WIDTH - LEFT - 70)
		n:SetPoint("TOPLEFT", o.type == "check" and 28 or 2, -y)
		n:SetText(o.note)
		y = y + math.ceil(n:GetStringHeight()) + 6
	end
	return y + 2
end

-- La pagina a destra: si crea la prima volta che la guardi.
local function pageFor(m)
	local p = pages[m.key]
	if p then return p end
	p = CreateFrame("Frame", nil, win)
	p:SetPoint("TOPLEFT", LEFT + 20, -40)
	p:SetPoint("BOTTOMRIGHT", -22, 78)
	p.widgets = {}
	local icon = p:CreateTexture(nil, "ARTWORK")
	icon:SetSize(34, 34)
	icon:SetPoint("TOPLEFT")
	icon:SetTexture(m.icon)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local title = Theme.Text(p, "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
	title:SetText(m.name)
	p.state = Theme.Text(p)
	p.state:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 1)
	local desc = Theme.Text(p, "GameFontHighlight")
	desc:SetWordWrap(true)
	desc:SetWidth(WIDTH - LEFT - 44)
	desc:SetPoint("TOPLEFT", 0, -46)
	desc:SetText(m.desc)
	local y = 46 + math.ceil(desc:GetStringHeight()) + 14
	for _, o in ipairs(m.options) do y = drawOption(p, m, o, y) end
	if m.reload then
		p.reload = Theme.Button(p, "Ricarica l'interfaccia", 180, function() C_UI.Reload() end)
		p.reload:SetPoint("BOTTOMLEFT")
		p.reload:Hide()
	end
	pages[m.key] = p
	return p
end

local function refresh()
	if not (win and win:IsShown()) then return end
	for _, r in ipairs(rows) do
		local on, chosen = ns.db[r.module.key].enabled, r.module == selected
		r.check:Refresh()
		r.sel:SetShown(chosen)
		r.icon:SetDesaturated(not on)
		if chosen then r.name:SetTextColor(1, 1, 1)
		elseif on then r.name:SetTextColor(1, 0.82, 0)
		else r.name:SetTextColor(0.5, 0.5, 0.5) end
	end
	win.bars:SetEnabled(ns.Enabled("fill"))
	win.bySpec:Refresh()
	local free = ns.Talents.Points()
	win.points:SetText(free > 0 and "Metti i talenti (" .. free .. ")" or "Talenti a posto")
	win.points:SetEnabled(free > 0 and ns.Enabled("talents"))
	for _, p in pairs(pages) do p:Hide() end
	local p = pageFor(selected)
	local on = ns.Enabled(selected.key)
	local note = on and selected.status and Safe.Call(selected.status)
	local off = ns.db[selected.key].enabled and "Acceso, ma non in questo posto" or "Spento"
	p.state:SetText((on and Theme.Hex(Theme.colors.done) .. "Attivo|r" or Theme.Muted(off)) .. (note and Theme.Muted("  " .. note) or ""))
	for _, w in ipairs(p.widgets) do w:Refresh() end
	if p.reload then p.reload:SetShown(selected.pending == true) end
	p:Show()
end

local function rowFor(m, y)
	local r = CreateFrame("Button", nil, win)
	r.module = m
	r:SetSize(LEFT - 12, ROW)
	r:SetPoint("TOPLEFT", 12, -y)
	r.sel = r:CreateTexture(nil, "BACKGROUND")
	r.sel:SetAllPoints()
	r.sel:SetColorTexture(1, 0.82, 0, 0.16)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.07)
	r.check = checkbox(r, 20, function() return ns.db[m.key].enabled end, function(on)
		selected = m
		if m.reload then m.pending = true end
		ns.SetEnabled(m.key, on)
	end)
	r.check:SetPoint("LEFT", 4, 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 30, 0)
	r.icon:SetTexture(m.icon)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.name = Theme.Text(r, "GameFontNormal")
	r.name:SetPoint("LEFT", 54, 0)
	r.name:SetPoint("RIGHT", -4, 0)
	r.name:SetText(m.name)
	r:SetScript("OnClick", function() selected = m refresh() end)
	rows[#rows + 1] = r
end

local function build()
	win = Theme.Window("RetailBetaMenu", ns.title)
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	tinsert(UISpecialFrames, "RetailBetaMenu") -- si chiude con Esc
	local y = 34
	for _, g in ipairs(GROUPS) do
		local h = Theme.Text(win, "GameFontHighlightSmall", Theme.colors.muted)
		h:SetPoint("TOPLEFT", 18, -y - 6)
		h:SetText(g)
		y = y + HEAD
		for _, m in ipairs(ns.modules) do
			if m.group == g and (not m.available or m.available()) then
				rowFor(m, y)
				y = y + ROW
			end
		end
		y = y + 4
	end
	win:SetSize(WIDTH, y + 74)
	local line = win:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 0.82, 0, 0.18)
	line:SetWidth(1)
	line:SetPoint("TOPLEFT", LEFT + 8, -36)
	line:SetPoint("BOTTOMLEFT", LEFT + 8, 74)

	win.bars = Theme.Button(win, "Riordina le barre", 164, function()
		win:Hide()
		ns.Fill.Toggle(false)
	end)
	win.bars:SetPoint("BOTTOMLEFT", 16, 42)
	win.points = Theme.Button(win, "", 164, function() ns.Talents.Fill() end)
	win.points:SetPoint("LEFT", win.bars, "RIGHT", 6, 0)
	win.bySpec = checkbox(win, 20, function() return ns.db.pointsBySpec end, ns.SetPointsBySpec)
	win.bySpec:SetPoint("LEFT", win.points, "RIGHT", 12, 0)
	local by = Theme.Text(win, "GameFontHighlightSmall")
	by:SetPoint("LEFT", win.bySpec, "RIGHT", 5, 0)
	by:SetText("Posizioni per specializzazione")
	win.bySpec:SetHitRectInsets(0, -by:GetStringWidth() - 6, 0, 0)
	win.move = Theme.Button(win, "", 124, function()
		ns.commands[ns.db.locked and "unlock" or "lock"]()
	end)
	win.move:SetPoint("BOTTOMLEFT", 16, 14)
	local hub = Theme.Button(win, "Gli altri add-on", 124, function() ns.Hub.OpenMenu() end)
	hub:SetPoint("LEFT", win.move, "RIGHT", 6, 0)
	Theme.Button(win, "Copia o incolla", 124, function() ns.Share.Toggle() end):SetPoint("LEFT", hub, "RIGHT", 6, 0)
	local v = Theme.Text(win, "GameFontHighlightSmall", Theme.colors.muted)
	v:SetPoint("BOTTOMRIGHT", -18, 19)
	v:SetText("v" .. tostring(C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"))

	selected = ns.modules[1]
	for _, m in ipairs(ns.modules) do if m.group == GROUPS[1] then selected = m break end end
	win:SetScript("OnShow", function() Menu.Lock() refresh() end)
	win:Hide()
	ns.Movable(win, "menu", "", { "CENTER", UIParent, "CENTER", 0, 40 }, nil, true)
end

function Menu.Lock()
	if win then win.move:SetText(ns.db.locked and "Sposta i pezzi" or "Blocca i pezzi") end
end

function Menu.Toggle()
	if not win then build() end
	win:SetShown(not win:IsShown())
end

function Menu.Open(key)
	if not win then build() end
	selected = ns.modules[key] or selected
	if win:IsShown() then refresh() else win:Show() end
end

ns.Listen("MODULE_CHANGED", refresh)
local later = ns.Throttle(0.5, refresh)
for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_LEVEL_UP" }) do ns.On(e, later) end
ns.Listen("LOCK_CHANGED", Menu.Lock)
ns.Command("menu", "apre il menu", Menu.Toggle)

--------------------------------------------------------------------------------
-- Pulsante sulla minimappa: click = menu, tasto destro = gli altri add-on,
-- trascina = lo sposta attorno alla minimappa.
--------------------------------------------------------------------------------

ns.OnLogin(function()
	local b = CreateFrame("Button", "RetailBetaMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local back = b:CreateTexture(nil, "BACKGROUND")
	back:SetSize(24, 24)
	back:SetPoint("CENTER")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	icon:SetTexture(ns.mediaPath .. "Icon")
	local ring = b:CreateTexture(nil, "OVERLAY")
	ring:SetSize(50, 50)
	ring:SetPoint("TOPLEFT")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	local function place()
		local a, r = math.rad(ns.db.minimap.angle), Minimap:GetWidth() / 2 + 6
		b:ClearAllPoints()
		b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
	end
	local function follow()
		local x, y = GetCursorPosition()
		local s = Minimap:GetEffectiveScale()
		local cx, cy = Minimap:GetCenter()
		if not cx then return end
		ns.db.minimap.angle = math.deg(math.atan2(y / s - cy, x / s - cx)) % 360
		place()
	end
	b:SetScript("OnDragStart", function(self) GameTooltip:Hide() self:SetScript("OnUpdate", follow) end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnClick", function(_, button)
		if button == "RightButton" then ns.Hub.OpenMenu() else Menu.Toggle() end
	end)
	b:SetScript("OnEnter", function(self)
		Theme.Tooltip(self, "ANCHOR_LEFT", ns.title, "Click: impostazioni", "Tasto destro: gli altri add-on", "Trascina: sposta il pulsante")
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	place()
end)

--------------------------------------------------------------------------------
-- Voce in Esc > Opzioni > AddOn e icona nel menu add-on della minimappa
--------------------------------------------------------------------------------

ns.OnInit(function()
	local f = CreateFrame("Frame")
	local text = Theme.Text(f, "GameFontHighlight")
	text:SetPoint("TOPLEFT", 16, -20)
	text:SetText("Le impostazioni si aprono dal pulsante sulla minimappa, con " .. ns.slash .. " oppure da qui.")
	Theme.Button(f, "Apri le impostazioni", 180, function()
		if SettingsPanel and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
		Menu.Open()
	end):SetPoint("TOPLEFT", 16, -48)
	f:Hide()
	Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(f, ns.title))
end)

function RetailBeta_OnCompartmentClick(_, button)
	if button == "RightButton" then ns.Hub.OpenMenu() else Menu.Toggle() end
end
