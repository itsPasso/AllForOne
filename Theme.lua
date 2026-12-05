--------------------------------------------------------------------------------
-- All For One: tema grafico
--   Colori e font in un unico posto: quando decideremo lo stile definitivo
--   dell'interfaccia basterà cambiare questi valori.
--------------------------------------------------------------------------------

local _, ns = ...

local Theme = {}
ns.Theme = Theme

-- Palette "viola arcano": ardesia scura con una punta di viola, accento
-- viola luminoso, testo avorio freddo. Stile MMO moderno, squadrato.
Theme.colors = {
	-- Pannelli sul gioco (tracker, info, minaccia): trasparenti.
	bg        = { 0.06, 0.055, 0.085, 0.8 },
	-- Finestre con tanto testo: quasi piene.
	window    = { 0.085, 0.078, 0.115, 0.96 },
	title     = { 0.15, 0.13, 0.2, 0.95 },
	bgHover   = { 1, 1, 1, 0.06 },
	border    = { 1, 1, 1, 0.12 },
	button    = { 0.2, 0.18, 0.27, 1 },
	tabActive = { 0.3, 0.25, 0.42, 1 },
	accent    = { 0.68, 0.48, 1, 1 },
	text      = { 0.94, 0.92, 0.96, 1 },
	muted     = { 0.67, 0.64, 0.74, 1 },
	done      = { 0.5, 0.85, 0.45, 1 },
	failed    = { 0.92, 0.32, 0.32, 1 },
	header    = { 0.95, 0.8, 0.45, 1 },
	health    = { 0.74, 0.16, 0.2, 1 },
	mana      = { 0.22, 0.46, 0.9, 1 },
}

-- Tema "oro" (prova, reversibile con /afo tema viola): più vicino al WoW
-- originale. Bruni caldi quasi neri, bordi e accenti oro scuro, testo
-- avorio caldo, fondi con la trama di pietra/marmo delle finestre del gioco.
Theme.palettes = {
	oro = {
		bg        = { 0.075, 0.062, 0.045, 0.84 },
		window    = { 0.095, 0.078, 0.056, 0.97 },
		title     = { 0.22, 0.16, 0.07, 0.95 },
		border    = { 1, 0.82, 0.42, 0.22 },
		button    = { 0.3, 0.21, 0.09, 1 },
		tabActive = { 0.48, 0.34, 0.12, 1 },
		accent    = { 0.9, 0.7, 0.24, 1 },
		text      = { 0.97, 0.93, 0.84, 1 },
		muted     = { 0.74, 0.67, 0.54, 1 },
		header    = { 1, 0.82, 0, 1 },
	},
}
Theme.style = "viola"
-- Bordo chiaro interno dei pannelli (bianco nel tema viola, oro nell'altro).
Theme.bevelLight = { 1, 1, 1 }

-- Le impostazioni arrivano prima che si costruiscano i pannelli: cambiamo i
-- valori dentro le stesse tabelle, così anche chi le ha già in mano li vede.
ns.OnInit(function()
	local name = ns.db and ns.db.theme
	local p = name and Theme.palettes[name]
	if not p then return end
	for key, c in pairs(p) do
		local t = Theme.colors[key]
		if t then for i = 1, 4 do t[i] = c[i] end else Theme.colors[key] = c end
	end
	Theme.style = name
	if name == "oro" then
		Theme.bevelLight = { 1, 0.8, 0.42 }
		-- Contorno degli esagoni (spell, aure): bronzo invece di grigio-viola.
		local n = Theme.iconNeutral
		if n then n[1], n[2], n[3] = 0.6, 0.48, 0.28 end
		-- Il carattere del gioco (Friz Quadrata) ovunque, come nell'originale.
		Theme.font, Theme.fontBold, Theme.fontHeavy, Theme.fontTitle =
			Theme.gameFont, Theme.gameFont, Theme.gameFont, Theme.gameFont
	end
end)

ns.Command("tema", "viola oppure oro: colori dell'interfaccia (poi /reload)", function(arg)
	arg = (arg or ""):lower()
	if arg == "oro" or arg == "viola" then
		ns.db.theme = (arg ~= "viola") and arg or nil
		ns.Print("tema " .. arg .. " scelto: scrivi /reload per vederlo.")
	else
		ns.Print("tema attuale: " .. Theme.style .. ". Usa /afo tema oro oppure /afo tema viola.")
	end
end)

Theme.gameFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
Theme.white = "Interface\\Buttons\\WHITE8X8"

-- Font di All For One: Barlow (licenza OFL, file in Media\Fonts). Se per qualche
-- motivo il gioco non riesce a caricarlo, torniamo al font standard così
-- nessun testo resta invisibile.
local FONT_DIR = "Interface\\AddOns\\" .. (...) .. "\\Media\\Fonts\\"
local function usable(path)
	local probe = UIParent:CreateFontString(nil, "OVERLAY")
	local ok, result = pcall(probe.SetFont, probe, path, 12, "")
	local loaded = ok and result ~= false and probe:GetFont() ~= nil
	probe:Hide()
	return loaded
end
Theme.font = usable(FONT_DIR .. "Barlow-Medium.ttf") and (FONT_DIR .. "Barlow-Medium.ttf") or Theme.gameFont
Theme.fontBold = usable(FONT_DIR .. "Barlow-SemiBold.ttf") and (FONT_DIR .. "Barlow-SemiBold.ttf") or Theme.font
Theme.fontHeavy = usable(FONT_DIR .. "Barlow-Bold.ttf") and (FONT_DIR .. "Barlow-Bold.ttf") or Theme.fontBold
-- Titoli, schede e pulsanti: serif maiuscoletto (Marcellus SC, licenza OFL).
Theme.fontTitle = usable(FONT_DIR .. "MarcellusSC-Regular.ttf") and (FONT_DIR .. "MarcellusSC-Regular.ttf") or Theme.fontBold

function Theme.TitleFont(fs, size)
	if not (fs and fs.SetFont) then return end
	if fs:SetFont(Theme.fontTitle, size or 13, "") == false then fs:SetFont(Theme.fontBold, size or 13, "") end
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.9)
	-- Tema oro: titoli gialli come GameFontNormal.
	if Theme.style == "oro" then
		local h = Theme.colors.header
		fs:SetTextColor(h[1], h[2], h[3])
	end
end

-- Cornici originali di WoW (file del gioco, non copiati): un figlio con il
-- solo bordo, allo stesso livello del pannello, così il contenuto resta sopra.
local WOW_EDGES = {
	tooltip = { file = "Interface\\Tooltips\\UI-Tooltip-Border", size = 14, out = 3, color = { 0.86, 0.72, 0.44 } },
	dialog  = { file = "Interface\\DialogFrame\\UI-DialogBox-Border", size = 24, out = 5 },
}
-- Cornice di metallo brunito delle finestre moderne di Blizzard (la stessa
-- del riquadro Party): a 9 parti, si adatta a ogni misura.
local function metalEdge(frame, layout)
	if not (NineSliceUtil and NineSliceUtil.ApplyLayoutByName) then return false end
	local ok, f = pcall(CreateFrame, "Frame", nil, frame, "NineSlicePanelTemplate")
	if not ok or not f then return false end
	f:SetAllPoints()
	f:SetFrameLevel(frame:GetFrameLevel())
	local applied = pcall(NineSliceUtil.ApplyLayoutByName, f, layout)
	if not applied then f:Hide() return false end
	f:EnableMouse(false)
	-- Gli angoli hanno la misura fissa del loro atlas: su un riquadro più basso
	-- del doppio dell'angolo si sovrappongono e sforano fuori dal bordo.
	-- In quel caso rimpiccioliamo la cornice quanto basta; se dovrebbe
	-- diventare troppo piccola (barre basse, caselle di testo) usiamo invece
	-- un filo dorato sottile, che sta bene a qualsiasi altezza.
	local corner = f.TopLeftCorner
	-- Misura dell'angolo: dall'atlas (la texture appena creata può dire 0).
	local function cornerSize()
		local cw, ch = corner:GetSize()
		if cw and ch and cw > 0 and ch > 0 then return cw, ch end
		local at = corner.GetAtlas and corner:GetAtlas()
		local info = at and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(at)
		if info and info.width and info.width > 0 then return info.width, info.height end
	end
	if corner then
		local lines
		local function showLines(on)
			if on and not lines then
				lines = {}
				local function edge(p1, p2, w, h, r, g, b, a)
					local t = frame:CreateTexture(nil, "BORDER", nil, 7)
					t.afoOwn = true
					t:SetColorTexture(r, g, b, a)
					t:SetPoint(p1)
					t:SetPoint(p2)
					if w then t:SetWidth(w) end
					if h then t:SetHeight(h) end
					lines[#lines + 1] = t
				end
				local r, g, b = 0.72, 0.58, 0.32
				edge("TOPLEFT", "TOPRIGHT", nil, 1, r, g, b, 0.9)
				edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1, r, g, b, 0.9)
				edge("TOPLEFT", "BOTTOMLEFT", 1, nil, r, g, b, 0.9)
				edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil, r, g, b, 0.9)
			end
			if lines then for _, t in ipairs(lines) do t:SetShown(on) end end
		end
		local function fit()
			local w, h = frame:GetSize()
			if not (w and h) or w <= 0 or h <= 0 then return end
			local cw, ch = cornerSize()
			local sc = (cw and ch) and math.min(1, (h - 2) / (2 * ch), (w - 2) / (2 * cw)) or 1
			if sc < 0.45 or h < 34 then
				f:Hide()
				showLines(true)
				return
			end
			showLines(false)
			f:Show()
			if math.abs(f:GetScale() - sc) > 0.01 then f:SetScale(sc) end
		end
		fit()
		frame:HookScript("OnSizeChanged", fit)
		frame:HookScript("OnShow", fit)
		-- OnSizeChanged non sempre arriva sui pannelli che cambiano altezza
		-- dopo la creazione (tracker, reagenti): ricalcoliamo anche lì.
		hooksecurefunc(frame, "SetHeight", fit)
		hooksecurefunc(frame, "SetSize", fit)
		hooksecurefunc(frame, "SetWidth", fit)
		if C_Timer then C_Timer.After(0, fit) end
	end
	frame.afoEdge = f
	return true
end

function Theme.WowEdge(frame, kind)
	if frame.afoEdge then return true end
	-- metal: cornice spessa delle finestre; thin: quella sottile dei pannelli
	-- semplici, senza barra del titolo (adatta ai riquadri piccoli).
	if kind == "metal" then
		if metalEdge(frame, "ButtonFrameTemplateNoPortrait") then return true end
		kind = "dialog"
	elseif kind == "thin" then
		if metalEdge(frame, "SimplePanelTemplate") then return true end
		kind = "tooltip"
	end
	if not BackdropTemplateMixin then return false end
	local e = WOW_EDGES[kind or "tooltip"]
	local ok, f = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
	if not ok or not f then return false end
	f:SetPoint("TOPLEFT", -e.out, e.out)
	f:SetPoint("BOTTOMRIGHT", e.out, -e.out)
	f:SetFrameLevel(frame:GetFrameLevel())
	f:SetBackdrop({ edgeFile = e.file, edgeSize = e.size })
	local c = e.color or { 1, 1, 1 }
	f:SetBackdropBorderColor(c[1], c[2], c[3], 1)
	f:EnableMouse(false)
	frame.afoEdge = f
	return true
end

-- Intestazione delle sezioni (Missioni, Reagenti): sotto il titolo la riga
-- dorata che sfuma ai lati, quella che separa le parti dei tooltip del gioco.
function Theme.WowHeader(header)
	if Theme.style ~= "oro" then return false end
	if header.afoWowHeader ~= nil then return header.afoWowHeader end
	local t = header:CreateTexture(nil, "ARTWORK")
	t.afoOwn = true
	local ok, res = pcall(t.SetTexture, t, "Interface\\Common\\UI-TooltipDivider-Transparent")
	if not ok or res == false then t:Hide() header.afoWowHeader = false return false end
	t:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 6, -3)
	t:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -6, -3)
	t:SetHeight(8)
	header.afoWowHeader = true
	return true
end

-- Pulsante rosso con bordo d'oro, quello delle finestre del gioco.
function Theme.WowButton(b, bg, text)
	if Theme.style ~= "oro" or not b.SetNormalTexture then return end
	local function set(method, file, blend)
		local ok = pcall(b[method], b, file)
		local t = ok and b["Get" .. method:sub(4)] and b["Get" .. method:sub(4)](b)
		if t then
			t:SetTexCoord(0, 0.625, 0, 0.6875)
			t:ClearAllPoints()
			t:SetAllPoints()
			if blend then t:SetBlendMode(blend) end
		end
		return t
	end
	if not set("SetNormalTexture", "Interface\\Buttons\\UI-Panel-Button-Up") then return end
	set("SetPushedTexture", "Interface\\Buttons\\UI-Panel-Button-Down")
	set("SetHighlightTexture", "Interface\\Buttons\\UI-Panel-Button-Highlight", "ADD")
	if bg then bg:Hide() end
	-- Via il nostro bordo sottile: il pulsante ha già il suo.
	for _, r in ipairs({ b:GetRegions() }) do
		if r.afoOwn and r ~= bg and r:GetObjectType() == "Texture" then r:Hide() end
	end
	if text then
		local h = Theme.colors.header
		text:SetTextColor(h[1], h[2], h[3])
	end
	if b.GetHeight and b:GetHeight() < 22 then b:SetHeight(22) end
end

-- Bordo "incassato": linea scura esterna e linea chiara interna, come un
-- pannello inciso. Restituisce le linee chiare (colorabili).
function Theme.Bevel(frame, lightAlpha, layer)
	local function edges(inset, r, g, b, a)
		local list = {}
		local function e(p1, p2, w, h)
			local t = frame:CreateTexture(nil, layer or "BORDER")
			t.afoOwn = true
			t:SetTexture(Theme.white)
			t:SetVertexColor(r, g, b, a)
			t:SetPoint(p1, frame, p1, (p1:find("LEFT") and inset or -inset), (p1:find("TOP") and -inset or inset))
			t:SetPoint(p2, frame, p2, (p2:find("LEFT") and inset or -inset), (p2:find("TOP") and -inset or inset))
			if w then t:SetWidth(w) end
			if h then t:SetHeight(h) end
			list[#list + 1] = t
		end
		e("TOPLEFT", "TOPRIGHT", nil, 1)
		e("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
		e("TOPLEFT", "BOTTOMLEFT", 1, nil)
		e("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
		return list
	end
	edges(0, 0, 0, 0, 0.85)
	local l = Theme.bevelLight
	-- Col tema oro il filo interno si vede di più, come le cornici del gioco.
	local a = (lightAlpha or 0.1) * (Theme.style == "oro" and 3.5 or 1)
	return edges(1, l[1], l[2], l[3], math.min(a, 0.6))
end

-- Colori delle risorse (mana, rabbia, energia...).
Theme.power = {
	MANA = { 0.25, 0.55, 1 }, RAGE = { 0.9, 0.2, 0.2 }, ENERGY = { 1, 0.85, 0.2 },
	FOCUS = { 1, 0.55, 0.25 }, RUNIC_POWER = { 0, 0.82, 1 }, COMBO_POINTS = { 1, 0.9, 0.3 },
}

function Theme.Hex(c)
	return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

-- Testo con il font e il colore del tema.
function Theme.Text(parent, size, color, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	fs:SetFont(Theme.font, size or 12, "")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.9)
	local c = color or Theme.colors.text
	fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	return fs
end

-- Pannello scuro con bordo sottile di 1 pixel.
local MEDIA_PANEL = "Interface\\AddOns\\" .. (...) .. "\\Media\\Panel.tga"

function Theme.Panel(frame, color, edge)
	local c = color or Theme.colors.bg
	-- Tema oro: i fondi grigio-blu scelti a mano diventano il bruno del tema.
	if color and Theme.style == "oro" then c = Theme.colors.window end
	local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg.afoOwn = true
	-- Pannelli (tracker, info, menu): squadrati, niente tagli. Sfumatura
	-- leggera (più chiaro in alto), grana, bordo scuro e luce sottile in alto.
	bg:SetColorTexture(1, 1, 1, 1)
	local ok = CreateColor and bg.SetGradient and pcall(bg.SetGradient, bg, "VERTICAL",
		CreateColor(c[1] * 0.8, c[2] * 0.8, c[3] * 0.8, c[4]), CreateColor(c[1] * 1.35, c[2] * 1.35, c[3] * 1.35, c[4]))
	if not ok then bg:SetColorTexture(c[1], c[2], c[3], c[4]) end
	bg:SetAllPoints()
	Theme.Grain(frame, "BACKGROUND", -7, 0.6)
	if not (Theme.style == "oro" and Theme.WowEdge(frame, edge or "thin")) then Theme.Bevel(frame, 0.08) end
	frame.bg = bg
	return frame
end

-- Bordo di 1 pixel attorno a un frame (nero di default).
function Theme.Border(frame, r, g, b, a, layer)
	local edges = {}
	local function edge(p1, p2, w, h)
		local t = frame:CreateTexture(nil, layer or "OVERLAY")
		t.afoOwn = true
		t:SetTexture(Theme.white)
		t:SetVertexColor(r or 0, g or 0, b or 0, a or 1)
		t:SetPoint(p1)
		t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		edges[#edges + 1] = t
	end
	edge("TOPLEFT", "TOPRIGHT", nil, 1)
	edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
	edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
	edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
	return edges
end

-- Ombra discreta attorno a un frame: due anelli sottili.
-- Grana leggera che si ripete: dà materia ai fondi senza disegni.
-- (Media/IconMask.tga ospita la grana: i file nuovi il gioco li vede solo
-- dopo un riavvio completo.)
function Theme.Grain(frame, layer, sub, alpha)
	local g = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -5)
	g.afoOwn = true
	-- Tema oro: la trama di marmo scuro delle finestre di Blizzard (file del
	-- gioco), tinta di bruno. Se non c'è, la nostra grana.
	if Theme.style == "oro" then
		local ok, res = pcall(g.SetTexture, g, "Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
		if ok and res ~= false and g:GetTexture() then
			g:SetHorizTile(true)
			g:SetVertTile(true)
			g:SetAllPoints(frame)
			g:SetVertexColor(0.62, 0.5, 0.34)
			g:SetAlpha(math.min(alpha or 1, 0.6) * 0.45)
			return g
		end
	end
	g:SetTexture(Theme.media .. "IconMask.tga", "REPEAT", "REPEAT")
	g:SetHorizTile(true)
	g:SetVertTile(true)
	g:SetAllPoints(frame)
	g:SetAlpha(alpha or 1)
	return g
end

-- Ombra morbida che segue la forma con i tagli (9 parti, IconBorder.tga).
function Theme.Shadow(frame)
	-- Ombre tolte: sugli angoli lasciavano macchie scure. Resta il bordo.
	do return end
	if frame.afoShadow then return end
	local s = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.afoOwn = true
	if Theme.Sliced(s, Theme.media .. "IconBorder.tga", 24) then
		s:SetPoint("TOPLEFT", frame, "TOPLEFT", -18, 15)
		s:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 18, -22)
		frame.afoShadow = s
		return
	end
	s:Hide()
	for i, alpha in ipairs({ 0.4, 0.15 }) do
		local function edge(p1, x1, y1, p2, x2, y2, w, h)
			local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
			t.afoOwn = true
			t:SetTexture(Theme.white)
			t:SetVertexColor(0, 0, 0, alpha)
			t:SetPoint(p1, frame, p1, x1, y1)
			t:SetPoint(p2, frame, p2, x2, y2)
			if w then t:SetWidth(w) end
			if h then t:SetHeight(h) end
		end
		edge("TOPLEFT", -i, i, "TOPRIGHT", i, i, nil, 1)
		edge("BOTTOMLEFT", -i, -i, "BOTTOMRIGHT", i, -i, nil, 1)
		edge("TOPLEFT", -i, i - 1, "BOTTOMLEFT", -i, -i + 1, 1, nil)
		edge("TOPRIGHT", i, i - 1, "BOTTOMRIGHT", i, -i + 1, 1, nil)
	end
end

-- Pannello da finestra: fondo scuro quasi pieno, barra del titolo appena
-- più chiara separata da una riga sottile, bordo e ombra. Niente decorazioni.
function Theme.Window(frame, titleHeight)
	-- Finestre squadrate: niente tagli negli angoli.
	local c = Theme.colors.window
	local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg.afoOwn = true
	bg:SetColorTexture(1, 1, 1, 1)
	local okG = CreateColor and bg.SetGradient and pcall(bg.SetGradient, bg, "VERTICAL",
		CreateColor(c[1] * 0.85, c[2] * 0.85, c[3] * 0.85, c[4]), CreateColor(c[1] * 1.25, c[2] * 1.25, c[3] * 1.25, c[4]))
	if not okG then bg:SetColorTexture(c[1], c[2], c[3], c[4]) end
	bg:SetAllPoints()
	local sliced = false
	frame.bg = bg

	if titleHeight and titleHeight > 0 then
		local t = Theme.colors.title
		local bar = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
		bar.afoOwn = true
		bar:SetTexture(Theme.white)
		bar:SetVertexColor(t[1], t[2], t[3], t[4])
		if CreateColor and bar.SetGradient then
			local a = Theme.colors.accent
			pcall(bar.SetGradient, bar, "HORIZONTAL", CreateColor(a[1] * 0.35, a[2] * 0.35, a[3] * 0.35, 0.9), CreateColor(t[1], t[2], t[3], 0.6))
		end
		bar:SetPoint("TOPLEFT", 3, -2)
		bar:SetPoint("TOPRIGHT", -2, -2)
		bar:SetHeight(titleHeight - 2)
		local sep = frame:CreateTexture(nil, "BORDER")
		sep.afoOwn = true
		sep:SetTexture(Theme.white)
		local ac = Theme.colors.accent
		sep:SetVertexColor(ac[1], ac[2], ac[3], 0.55)
		sep:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
		sep:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
		sep:SetHeight(1)
	end
	if not (Theme.style == "oro" and Theme.WowEdge(frame, "metal")) then Theme.Bevel(frame, 0.08) end
	Theme.Grain(frame, "BACKGROUND", -5, 0.9)
	Theme.Shadow(frame)
	return frame
end

local MEDIA_BAR = "Interface\\AddOns\\" .. (...) .. "\\Media\\"

-- Barra con le estremità tagliate in obliquo, sempre con lo stesso angolo
-- (la punta è larga metà dell'altezza della barra), su qualunque misura.
-- Il riempimento vero è un rettangolo con due punte triangolari: una fissa a
-- sinistra e una che segue la fine del riempimento. La StatusBar che
-- ritorniamo resta quella su cui chiamare SetValue/SetStatusBarColor ecc.
-- 0 = barre dritte (niente tagli diagonali, scelta dell utente).
Theme.SLANT = 0

local function shape(owner, layer, sub)
	local s = {}
	s.l = owner:CreateTexture(nil, layer, nil, sub)
	s.l:SetTexture(MEDIA_BAR .. "BarCapL.tga")
	s.m = owner:CreateTexture(nil, layer, nil, sub)
	s.m:SetTexture(MEDIA_BAR .. "BarFill.tga")
	s.r = owner:CreateTexture(nil, layer, nil, sub)
	s.r:SetTexture(MEDIA_BAR .. "BarCapR.tga")
	return s
end

local function shapeColor(s, r, g, b, a)
	s.l:SetVertexColor(r, g, b, a or 1)
	s.m:SetVertexColor(r, g, b, a or 1)
	s.r:SetVertexColor(r, g, b, a or 1)
end

function Theme.Bar(parent, withTrail)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetStatusBarTexture(Theme.white)
	bar:GetStatusBarTexture():SetAlpha(0)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(1)
	-- Barra interna (invisibile) ristretta tra le due punte: dà la
	-- posizione esatta della fine del riempimento.
	local inner = CreateFrame("StatusBar", nil, bar)
	inner:SetStatusBarTexture(Theme.white)
	local innerTex = inner:GetStatusBarTexture()
	innerTex:SetAlpha(0)
	inner:SetMinMaxValues(0, 1)
	inner:SetValue(1)
	bar.inner = inner

	local back = shape(bar, "BACKGROUND", -6)
	back.l:SetPoint("TOPRIGHT", inner, "TOPLEFT")
	back.l:SetPoint("BOTTOMRIGHT", inner, "BOTTOMLEFT")
	back.m:SetAllPoints(inner)
	back.r:SetPoint("TOPLEFT", inner, "TOPRIGHT")
	back.r:SetPoint("BOTTOMLEFT", inner, "BOTTOMRIGHT")
	shapeColor(back, 0, 0, 0, 0.45) -- traccia scura trasparente, come gli archi
	bar.back = back

	local fill = shape(bar, "ARTWORK", 0)
	fill.l:SetPoint("TOPRIGHT", inner, "TOPLEFT")
	fill.l:SetPoint("BOTTOMRIGHT", inner, "BOTTOMLEFT")
	fill.m:SetPoint("TOPLEFT", inner, "TOPLEFT")
	fill.m:SetPoint("BOTTOMRIGHT", innerTex, "BOTTOMRIGHT")
	fill.r:SetPoint("TOPLEFT", innerTex, "TOPRIGHT")
	fill.r:SetPoint("BOTTOMLEFT", innerTex, "BOTTOMRIGHT")
	bar.fill = fill

	-- Scia del danno nella stessa barra, sotto il riempimento: stesse punte,
	-- quindi niente angolini che spuntano.
	local inner2, trail
	if withTrail then
		inner2 = CreateFrame("StatusBar", nil, bar)
		inner2:SetStatusBarTexture(Theme.white)
		local t2 = inner2:GetStatusBarTexture()
		t2:SetAlpha(0)
		inner2:SetMinMaxValues(0, 1)
		inner2:SetValue(1)
		trail = shape(bar, "BORDER", 0)
		trail.l:SetPoint("TOPRIGHT", inner, "TOPLEFT")
		trail.l:SetPoint("BOTTOMRIGHT", inner, "BOTTOMLEFT")
		trail.m:SetPoint("TOPLEFT", inner, "TOPLEFT")
		trail.m:SetPoint("BOTTOMRIGHT", t2, "BOTTOMRIGHT")
		trail.r:SetPoint("TOPLEFT", t2, "TOPRIGHT")
		trail.r:SetPoint("BOTTOMLEFT", t2, "BOTTOMRIGHT")
		shapeColor(trail, 1, 0.45, 0.36, 0.75)
		function bar:SetTrail(mn, mx, v, interp)
			if not pcall(inner2.SetMinMaxValues, inner2, mn, mx) then return end
			if not (interp and pcall(inner2.SetValue, inner2, v, interp)) then pcall(inner2.SetValue, inner2, v) end
		end
		function bar:SetTrailColor(r, g, b, a) shapeColor(trail, r, g, b, a) end
	end

	local function layout(self)
		local h = self:GetHeight() or 0
		local s = math.floor(h * Theme.SLANT + 0.5)
		bar.noCaps = s < 1
		for _, sh in ipairs({ back, fill, trail }) do
			if sh then sh.l:SetShown(not bar.noCaps) sh.r:SetShown(not bar.noCaps) end
		end
		s = math.max(0, s)
		inner:ClearAllPoints()
		inner:SetPoint("TOPLEFT", s, 0)
		inner:SetPoint("BOTTOMRIGHT", -s, 0)
		if inner2 then
			inner2:ClearAllPoints()
			inner2:SetPoint("TOPLEFT", s, 0)
			inner2:SetPoint("BOTTOMRIGHT", -s, 0)
			trail.l:SetWidth(math.max(1, s)) trail.r:SetWidth(math.max(1, s))
		end
		back.l:SetWidth(math.max(1, s)) back.r:SetWidth(math.max(1, s))
		fill.l:SetWidth(math.max(1, s)) fill.r:SetWidth(math.max(1, s))
	end
	bar:SetScript("OnSizeChanged", layout)
	layout(bar)

	-- Barra vuota: niente punte (se il valore si può leggere).
	local function edges(self)
		local ok, empty = pcall(function()
			local v, mn = self:GetValue(), self:GetMinMaxValues()
			return v <= mn
		end)
		local show = not (ok and empty) and not self.noCaps
		fill.l:SetShown(show)
		fill.r:SetShown(show)
	end
	hooksecurefunc(bar, "SetMinMaxValues", function(self, mn, mx)
		pcall(inner.SetMinMaxValues, inner, mn, mx)
		edges(self)
	end)
	hooksecurefunc(bar, "SetValue", function(self, v, interp)
		if not pcall(inner.SetValue, inner, v, interp) then pcall(inner.SetValue, inner, v) end
		edges(self)
	end)
	-- Barre a tempo (lancio del bersaglio con tempi segreti).
	if bar.SetTimerDuration then
		hooksecurefunc(bar, "SetTimerDuration", function(self, ...)
			pcall(inner.SetTimerDuration, inner, ...)
		end)
	end
		hooksecurefunc(bar, "SetStatusBarColor", function(self, r, g, b, a)
		shapeColor(fill, r, g, b, a)
	end)
	function bar:SetBackColor(r, g, b, a) shapeColor(back, r, g, b, a) end
	function bar:SetShapeAlpha(a) for _, t in pairs(fill) do t:SetAlpha(a) end end
	-- La "texture del riempimento" per agganciare scintille ecc. alla punta.
	function bar:GetFillEnd() return innerTex end
	return bar
end

-- Una sagoma obliqua piena (stesso angolo delle barre) da usare come lampo o
-- sfondo: copre tutta la barra.
function Theme.BarShape(bar, layer, sub, owner)
	local s = shape(owner or bar, layer, sub)
	local inner = bar.inner
	s.l:SetPoint("TOPRIGHT", inner, "TOPLEFT")
	s.l:SetPoint("BOTTOMRIGHT", inner, "BOTTOMLEFT")
	s.m:SetAllPoints(inner)
	s.r:SetPoint("TOPLEFT", inner, "TOPRIGHT")
	s.r:SetPoint("BOTTOMLEFT", inner, "BOTTOMRIGHT")
	bar:HookScript("OnSizeChanged", function(self)
		local w = math.floor((self:GetHeight() or 0) * Theme.SLANT + 0.5)
		s.l:SetShown(w >= 1) s.r:SetShown(w >= 1)
		w = math.max(1, w)
		s.l:SetWidth(w) s.r:SetWidth(w)
	end)
	local w = math.floor((bar:GetHeight() or 0) * Theme.SLANT + 0.5)
	s.l:SetShown(w >= 1) s.r:SetShown(w >= 1)
	w = math.max(1, w)
	s.l:SetWidth(w) s.r:SetWidth(w)
	s.Color = shapeColor
	return s
end

-- Imposta il font con ripiego sul font del gioco.
function Theme.SetFont(fs, size, flags, bold)
	if not fs then return end
	local ok = fs:SetFont(bold and Theme.fontBold or Theme.font, size or 12, flags or "")
	if ok == false then fs:SetFont(Theme.gameFont, size or 12, flags or "") end
end

-- Colore della quest in base al livello, come nel gioco.
function Theme.QuestLevelColor(level)
	if type(level) ~= "number" or level <= 0 then return Theme.colors.text end
	if GetQuestDifficultyColor then
		local ok, color = pcall(GetQuestDifficultyColor, level)
		if ok and type(color) == "table" and color.r then
			return { color.r, color.g, color.b, 1 }
		end
	end
	local diff = level - (UnitLevel("player") or 1)
	if diff >= 5 then return { 1, 0.1, 0.1, 1 }
	elseif diff >= 3 then return { 1, 0.5, 0.25, 1 }
	elseif diff >= -2 then return { 1, 1, 0, 1 }
	elseif diff >= -8 then return { 0.25, 0.75, 0.25, 1 }
	end
	return { 0.5, 0.5, 0.5, 1 }
end

-- Distanza in formato leggibile. Il client italiano usa "m" per le iarde
-- del gioco (le gittate delle spell sono scritte così), quindi facciamo uguale.
function Theme.Distance(yards)
	if not yards then return "" end
	if yards >= 1000 then
		return string.format("%.1f km", yards / 1000)
	end
	return string.format("%d m", math.floor(yards + 0.5))
end

function Theme.Duration(seconds)
	if not seconds or seconds <= 0 or seconds > 3600 then return nil end
	seconds = math.floor(seconds + 0.5)
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

--------------------------------------------------------------------------------
-- Riquadri delle icone (spell, oggetti, aure): angoli arrotondati, fondo
-- scuro, anello sottile chiaro. Un solo stile per tutta l'interfaccia.
--   holder: il pulsante/frame che contiene l'icona
--   icon:   la texture dell'icona (può essere nil per i posti vuoti)
-- Restituisce l'anello (per colorarlo, es. qualità degli oggetti) e il fondo.
--------------------------------------------------------------------------------

-- Niente maschere: su Forever una maschera personalizzata nasconde l'icona
-- invece di ritagliarla (nella 0.13 le icone erano sparite). Riquadro
-- quadrato con bordino chiaro di 1 pixel.
Theme.iconMask = Theme.white
Theme.iconNeutral = { 0.46, 0.42, 0.58, 1 }

function Theme.Mask() end

-- Oggetto "anello": i quattro lati del bordino, colorabili insieme.
local function ringOf(edges)
	return {
		edges = edges,
		SetVertexColor = function(self, r, g, b, a) for _, e in ipairs(self.edges) do e:SetVertexColor(r, g, b, a) end end,
		SetAlpha = function(self, a) for _, e in ipairs(self.edges) do e:SetAlpha(a) end end,
	}
end

function Theme.IconFrame(holder, icon)
	if holder.afoIconFrame then return holder.afoIconRing, holder.afoIconBg, holder.afoIconLayer end
	holder.afoIconFrame = true
	local bg = holder:CreateTexture(nil, "BACKGROUND", nil, -7)
	bg.afoOwn = true
	bg:SetTexture(Theme.white)
	bg:SetVertexColor(0.03, 0.035, 0.045, 0.7)
	bg:SetAllPoints(holder)
	if icon then
		icon:ClearAllPoints()
		icon:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
		icon:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	local layer = CreateFrame("Frame", nil, holder)
	layer.afoOwn = true
	layer:SetAllPoints(holder)
	layer:SetFrameLevel(holder:GetFrameLevel() + 3)
	-- Cornice squadrata: bordo esterno colorabile (qualità degli oggetti),
	-- filo scuro interno che stacca l'icona, luce leggera in alto e ombra in
	-- basso per un minimo di rilievo. Niente tagli negli angoli.
	local edges = {}
	local function edge(p1, p2, w, h, x1, y1, x2, y2, layerName, sub)
		local t = layer:CreateTexture(nil, layerName or "OVERLAY", nil, sub or 0)
		t.afoOwn = true
		t:SetColorTexture(1, 1, 1, 1)
		t:SetPoint(p1, layer, p1, x1 or 0, y1 or 0)
		t:SetPoint(p2, layer, p2, x2 or 0, y2 or 0)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		return t
	end
	edges[1] = edge("TOPLEFT", "TOPRIGHT", nil, 1)
	edges[2] = edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
	edges[3] = edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
	edges[4] = edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
	local inner = {
		edge("TOPLEFT", "TOPRIGHT", nil, 1, 1, -1, -1, -1, "OVERLAY", -1),
		edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1, 1, 1, -1, 1, "OVERLAY", -1),
		edge("TOPLEFT", "BOTTOMLEFT", 1, nil, 1, -1, 1, 1, "OVERLAY", -1),
		edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil, -1, -1, -1, 1, "OVERLAY", -1),
	}
	for _, t in ipairs(inner) do t:SetVertexColor(0, 0, 0, 0.55) end
	local shine = edge("TOPLEFT", "TOPRIGHT", nil, 1, 2, -2, -2, -2, "OVERLAY", -1)
	shine:SetVertexColor(1, 1, 1, 0.12)
	-- "ring" si comporta come una texture: SetVertexColor colora il bordo.
	local ring = { afoOwn = true }
	function ring:SetVertexColor(r, g, b, a)
		for _, t in ipairs(edges) do t:SetVertexColor(r, g, b, a or 1) end
	end
	function ring:SetAlpha(a) for _, t in ipairs(edges) do t:SetAlpha(a) end end
	function ring:SetShown(v) for _, t in ipairs(edges) do t:SetShown(v) end end
	function ring:Show() self:SetShown(true) end
	function ring:Hide() self:SetShown(false) end
	function ring:GetVertexColor() return edges[1]:GetVertexColor() end
	local n = Theme.iconNeutral
	ring:SetVertexColor(n[1], n[2], n[3], 1)
	holder.afoIconRing, holder.afoIconBg, holder.afoIconLayer = ring, bg, layer
	return ring, bg, layer
end

-- Stati del pulsante (mouse sopra, premuto, attivo) sull'area dell'icona.
function Theme.IconStates(button, a)
	local function shaped(tex, r, g, b, alpha)
		if not tex then return end
		tex:SetTexture(Theme.white)
		tex:SetVertexColor(r, g, b, alpha)
		tex:ClearAllPoints()
		tex:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
		tex:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
	end
	shaped(button.GetHighlightTexture and button:GetHighlightTexture(), 1, 1, 1, 0.14)
	shaped(button.GetPushedTexture and button:GetPushedTexture(), 0, 0, 0, 0.35)
	if button.GetCheckedTexture and a then shaped(button:GetCheckedTexture(), a[1], a[2], a[3], 0.3) end
end

--------------------------------------------------------------------------------
-- Stile squadrato 3D (dalla 0.16): pannelli e pulsanti con gli angoli
-- tagliati in obliquo e una sfumatura verticale, disegnati con una texture
-- "a 9 parti" che si allunga senza deformare gli angoli. Se il client non
-- supporta le 9 parti si torna al bordo incassato.
--------------------------------------------------------------------------------

local MEDIA = "Interface\\AddOns\\" .. (...) .. "\\Media\\"
Theme.media = MEDIA
Theme.tex = {
	panel = MEDIA .. "Panel.tga", button = MEDIA .. "Button.tga", bar = MEDIA .. "BarSlant.tga",
	iconOverlay = MEDIA .. "IconOverlay.tga", hexFill = MEDIA .. "HexFill.tga", hexRing = MEDIA .. "HexRing.tga",
	hexMask = MEDIA .. "HexMask.tga", spark = MEDIA .. "Spark.tga", glow = MEDIA .. "Glow.tga",
}

-- Texture a 9 parti: true se il client la supporta.
function Theme.Sliced(tex, path, margin)
	tex:SetTexture(path)
	if not tex.SetTextureSliceMargins then return false end
	local ok = pcall(tex.SetTextureSliceMargins, tex, margin, margin, margin, margin)
	if ok and tex.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
		pcall(tex.SetTextureSliceMode, tex, Enum.UITextureSliceMode.Stretched)
	end
	return ok
end

-- Lastra squadrata con sfumatura, colorata col colore dato.
function Theme.Plate(frame, color, path, margin, layer, sub)
	local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -7)
	t.afoOwn = true
	local ok = Theme.Sliced(t, path or Theme.tex.panel, margin or 12)
	t:SetAllPoints()
	local c = color or Theme.colors.window
	t:SetVertexColor(c[1] * 2.2, c[2] * 2.2, c[3] * 2.2, c[4] or 1)
	return t, ok
end

--------------------------------------------------------------------------------
-- Icone a esagono (spell e aure). La maschera HexMask funziona su Forever
-- (provata con /afo prova). Stessa firma di IconFrame: ring, bg, layer.
--------------------------------------------------------------------------------

function Theme.UseHex()
	return ns.db and ns.db.style and ns.db.style.hexIcons ~= false
end

function Theme.HexFrame(holder, icon)
	if holder.afoIconFrame then return holder.afoIconRing, holder.afoIconBg, holder.afoIconLayer end
	holder.afoIconFrame = true
	holder.afoHex = true
	local bg = holder:CreateTexture(nil, "BACKGROUND", nil, -7)
	bg.afoOwn = true
	bg:SetTexture(Theme.media .. "HexFill.tga")
	bg:SetVertexColor(0.05, 0.045, 0.07, 0.85)
	bg:SetAllPoints(holder)
	if icon then
		icon:ClearAllPoints()
		icon:SetAllPoints(holder)
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		if holder.CreateMaskTexture then
			local m = holder:CreateMaskTexture()
			m:SetTexture(Theme.media .. "HexMask.tga")
			m:SetAllPoints(holder)
			if pcall(icon.AddMaskTexture, icon, m) then holder.afoHexMask = m end
		end
	end
	local layer = CreateFrame("Frame", nil, holder)
	layer.afoOwn = true
	layer:SetAllPoints(holder)
	layer:SetFrameLevel(holder:GetFrameLevel() + 3)
	local ring = layer:CreateTexture(nil, "OVERLAY")
	ring.afoOwn = true
	ring:SetTexture(Theme.media .. "HexRing.tga")
	ring:SetAllPoints(layer)
	local n = Theme.iconNeutral
	ring:SetVertexColor(n[1], n[2], n[3], 1)
	holder.afoIconRing, holder.afoIconBg, holder.afoIconLayer = ring, bg, layer
	return ring, bg, layer
end

-- Mouse sopra / premuto / attivo con la forma dell'esagono.
function Theme.HexStates(button, a)
	local function shaped(tex, r, g, b, alpha)
		if not tex then return end
		tex:SetTexture(Theme.media .. "HexFill.tga")
		tex:SetVertexColor(r, g, b, alpha)
		tex:ClearAllPoints()
		tex:SetAllPoints(button)
	end
	shaped(button.GetHighlightTexture and button:GetHighlightTexture(), 1, 1, 1, 0.16)
	shaped(button.GetPushedTexture and button:GetPushedTexture(), 0, 0, 0, 0.35)
	if button.GetCheckedTexture and a then shaped(button:GetCheckedTexture(), a[1], a[2], a[3], 0.3) end
end

-- Cooldown che scorre dentro l'esagono, non nel quadrato.
function Theme.HexCooldown(cd)
	if cd and cd.SetSwipeTexture then pcall(cd.SetSwipeTexture, cd, Theme.media .. "HexFill.tga") end
end
