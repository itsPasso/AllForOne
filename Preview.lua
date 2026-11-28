--------------------------------------------------------------------------------
-- All For One: /afo prova
--   Una finestra di prova per il nuovo stile:
--   * quattro modi di ritagliare un'icona a esagono (su Forever le maschere
--     personalizzate possono non funzionare: qui vediamo quale va);
--   * barre oblique (vita, mana, lancio con scintilla), pulsanti, pannello.
--   Dimmi quali numeri vedi come esagono e accendo quel metodo su spell e aure.
--------------------------------------------------------------------------------

local _, ns = ...
local Theme = ns.Theme

local frame

local ICON = 136243 -- icona di una spell qualunque (Ira)

local function label(parent, text, x, y)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(Theme.fontBold, 12, "")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(text)
	return fs
end

local function hexIcon(parent, x, y, method)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(48, 48)
	holder:SetPoint("TOPLEFT", x, y)
	local icon = holder:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if method > 0 and holder.CreateMaskTexture then
		local m = holder:CreateMaskTexture()
		if method == 1 then
			m:SetTexture(Theme.media .. "HexMask.tga")
		elseif method == 2 then
			m:SetTexture(Theme.media .. "HexMask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		elseif method == 3 then
			m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		end
		m:SetAllPoints(icon)
		pcall(icon.AddMaskTexture, icon, m)
	end
	local ring = holder:CreateTexture(nil, "OVERLAY")
	ring:SetTexture(method == 3 and (Theme.media .. "CircleRing.tga") or (Theme.media .. "HexRing.tga"))
	ring:SetAllPoints()
	local a = Theme.colors.accent
	ring:SetVertexColor(a[1], a[2], a[3], 1)
	local n = holder:CreateFontString(nil, "OVERLAY")
	n:SetFont(Theme.fontBold, 14, "OUTLINE")
	n:SetPoint("TOP", holder, "BOTTOM", 0, -4)
	n:SetText(method == 0 and "0" or tostring(method))
end

local function build()
	frame = CreateFrame("Frame", "AFOStylePreview", UIParent)
	frame:SetSize(460, 360)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	Theme.Window(frame, 28)
	tinsert(UISpecialFrames, "AFOStylePreview")

	local title = frame:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 15)
	title:SetPoint("TOP", 0, -7)
	title:SetText("Prova stile")

	label(frame, "Icone a esagono: quali numeri vedi come esagono con l'icona dentro?", 14, -40)
	for i = 0, 3 do hexIcon(frame, 30 + i * 100, -64, i) end
	label(frame, "0 = senza ritaglio (controllo)   3 = ritaglio tondo di Blizzard", 14, -138)

	-- Barre oblique
	local hp = Theme.Bar(frame)
	hp:SetSize(260, 18)
	hp:SetPoint("TOPLEFT", 30, -172)
	local h = Theme.colors.health
	hp:SetStatusBarColor(h[1], h[2], h[3])
	hp:SetValue(0.72)
	local mp = Theme.Bar(frame)
	mp:SetSize(240, 8)
	mp:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 6, -3)
	local m = Theme.colors.mana
	mp:SetStatusBarColor(m[1], m[2], m[3])
	mp:SetValue(0.55)

	-- Lancio con scintilla, in loop
	local cb = Theme.Bar(frame)
	cb:SetSize(260, 14)
	cb:SetPoint("TOPLEFT", 30, -222)
	local a = Theme.colors.accent
	cb:SetStatusBarColor(a[1], a[2], a[3])
	local spark = cb:CreateTexture(nil, "OVERLAY")
	spark:SetTexture(Theme.media .. "Spark.tga")
	spark:SetBlendMode("ADD")
	spark:SetSize(6, 20)
	spark:SetVertexColor(1, 1, 1, 0.55)
	spark:SetPoint("CENTER", cb:GetFillEnd(), "RIGHT", -3, 0)
	local t = 0
	cb:SetScript("OnUpdate", function(self, e)
		t = (t + e / 2) % 1
		self:SetValue(t)
	end)

	-- Pulsante e ritratto esagonale
	local btn = CreateFrame("Button", nil, frame)
	btn:SetSize(140, 28)
	btn:SetPoint("TOPLEFT", 30, -258)
	local bt = btn:CreateTexture(nil, "BACKGROUND")
	local sliced = Theme.Sliced(bt, Theme.tex.button, 8)
	bt:SetAllPoints()
	local c = Theme.colors.button
	bt:SetVertexColor(c[1] * 2.2, c[2] * 2.2, c[3] * 2.2, 1)
	local btx = btn:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(btx, 13)
	btx:SetPoint("CENTER")
	btx:SetText(sliced and "Pulsante" or "Pulsante (piatto)")

	local p = CreateFrame("Frame", nil, frame)
	p:SetSize(64, 64)
	p:SetPoint("TOPLEFT", 330, -166)
	local back = p:CreateTexture(nil, "BACKGROUND")
	back:SetTexture(Theme.media .. "HexFill.tga")
	back:SetVertexColor(0.11, 0.1, 0.15, 1)
	back:SetAllPoints()
	local face = p:CreateTexture(nil, "ARTWORK")
	face:SetPoint("TOPLEFT", 8, -8)
	face:SetPoint("BOTTOMRIGHT", -8, 8)
	if SetPortraitTexture then pcall(SetPortraitTexture, face, "player") end
	local ring = p:CreateTexture(nil, "OVERLAY")
	ring:SetTexture(Theme.media .. "HexRing.tga")
	ring:SetAllPoints()
	ring:SetVertexColor(a[1], a[2], a[3], 1)

	local close = CreateFrame("Button", nil, frame)
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", -4, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	x:SetFont(Theme.fontBold, 16, "")
	x:SetPoint("CENTER")
	x:SetText("×")
	close:SetScript("OnClick", function() frame:Hide() end)

	label(frame, "Mandami uno screenshot di questa finestra.", 14, -326)
	frame:Hide()
end

ns.Command("prova", "finestra di prova del nuovo stile (icone a esagono, barre, lancio)", function()
	if not frame then build() end
	frame:SetShown(not frame:IsShown())
end)
