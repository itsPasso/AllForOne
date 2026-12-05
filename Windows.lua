--------------------------------------------------------------------------------
-- All For One: finestre di gioco
--   Personaggio, spellbook, talenti, professioni, borse, banca, mercante,
--   posta, gilda, amici, quest, dialoghi, menu di gioco, popup e molte altre
--   prendono lo stesso stile: pannello scuro, barra del titolo, schede e
--   pulsanti piatti, testo chiaro.
--
--   Come funziona:
--   * nasconde cornici, sfondi e pergamene di Blizzard (anche quelle annidate
--     dentro la finestra) e mette sotto il pannello di All For One;
--   * il testo scuro pensato per la pergamena viene schiarito, così resta
--     leggibile sul fondo scuro;
--   * il contenuto (oggetti, spell, talenti, ricette) resta quello di
--     Blizzard e funziona come prima.
--
--   Finestre spostabili: trascina la finestra tenendo premuto il tasto
--   sinistro su una parte vuota (di solito il titolo). La posizione viene
--   ricordata. /afo finestre reset le rimette al loro posto.
--   Le Impostazioni di gioco e i tasti NON vengono toccati: modificarle può
--   bloccare alcune azioni del gioco.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Windows = {}
ns.Windows = Windows

local skinned = {}
local count = 0

local PANELS = {
	"CharacterFrame", "SpellBookFrame", "PlayerSpellsFrame", "ClassTalentFrame", "PlayerTalentFrame",
	"TalentFrame", "ProfessionsFrame", "ProfessionsBookFrame", "TradeSkillFrame", "CraftFrame",
	"FriendsFrame", "GuildFrame", "CommunitiesFrame", "PVEFrame", "LFGParentFrame", "LFDParentFrame",
	"PVPFrame", "PVPUIFrame", "MerchantFrame", "GossipFrame", "QuestFrame", "QuestLogFrame",
	"QuestLogDetailFrame", "MailFrame", "OpenMailFrame", "BankFrame", "AccountBankPanel",
	"ContainerFrameCombinedBags", "DressUpFrame", "AuctionHouseFrame", "AuctionFrame", "TaxiFrame",
	"TabardFrame", "GuildRegistrarFrame", "PetitionFrame", "GameMenuFrame", "AddonList",
	"CollectionsJournal", "EncounterJournal", "AchievementFrame", "TradeFrame", "LootFrame",
	"ItemTextFrame", "PetStableFrame", "StableFrame", "InspectFrame", "ClassTrainerFrame",
	"MacroFrame", "ChannelFrame", "HelpFrame", "CalendarFrame", "TimeManagerFrame", "GuildBankFrame",
	"ItemSocketingFrame", "ItemUpgradeFrame", "ReadyCheckFrame", "RaidParentFrame",
	"WeeklyRewardsFrame", "ProfessionsCustomerOrdersFrame", "GroupLootHistoryFrame",
	"LootHistoryFrame", "GuildControlUI", "ChatConfigFrame", "QuestLogPopupDetailFrame",
	"FlightMapFrame", "BugSackFrame", "SkillFrame", "ReputationFrame", "HonorFrame", "KeyRingFrame",
}

-- Finestre che si possono trascinare (la mappa ha il suo sistema).
local NO_MOVE = { WorldMapFrame = true, GameMenuFrame = true, ReadyCheckFrame = true, ChatConfigFrame = true }
-- Finestre dove ci limitiamo allo sfondo (la mappa ha contenuto disegnato a terra).
local LIGHT_ONLY = { WorldMapFrame = true, TaxiFrame = true, FlightMapFrame = true }

local POPUPS = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" }

-- Chiavi che nei template di Blizzard contengono solo grafica.
local ART_KEYS = {
	"NineSlice", "Bg", "Background", "TitleBg", "TopTileStreaks", "PortraitContainer", "PortraitButton", "portrait",
	"Portrait", "PortraitFrame", "BorderFrame", "TopBorder", "BotLeftCorner",
	"BotRightCorner", "LeftBorder", "RightBorder", "BottomBorder", "TopLeftCorner", "TopRightCorner",
	"Border", "Shadows", "ShadowOverlay", "BackgroundTile", "InsetBorderTop", "InsetBorderBottom",
	"InsetBorderLeft", "InsetBorderRight", "InsetBorderTopLeft", "InsetBorderTopRight",
	"InsetBorderBottomLeft", "InsetBorderBottomRight", "Parchment", "ParchmentFrame",
}
local GLOBAL_SUFFIXES = {
	"Portrait", "PortraitFrame", "TitleBg", "Bg", "TopLeft", "TopRight", "BottomLeft", "BottomRight",
	"Top", "Bottom", "Left", "Right", "Background", "BG", "BotLeft", "BotRight",
}

local skinTab -- definita più sotto

local function hide(region)
	if region and region.SetAlpha and not region.afoOwn then region:SetAlpha(0) end
end

local function hideKnownArt(frame)
	for _, key in ipairs(ART_KEYS) do
		local v = frame[key]
		if type(v) == "table" and v.SetAlpha and v ~= frame and not v.afoOwn then
			-- Un frame con dentro pulsanti non è solo grafica: lo lasciamo.
			local isArt = true
			if v.GetObjectType and v:GetObjectType() ~= "Texture" and v.GetNumChildren then
				local ok, n = pcall(v.GetNumChildren, v)
				if ok and n and n > 0 and key ~= "NineSlice" and key ~= "BorderFrame" and key ~= "PortraitContainer" and key ~= "PortraitButton" then isArt = false end
			end
			if isArt then hide(v) end
		end
	end
	local name = frame.GetName and frame:GetName()
	if name then
		for _, suffix in ipairs(GLOBAL_SUFFIXES) do
			local v = _G[name .. suffix]
			if type(v) == "table" and v.SetAlpha and v.GetObjectType then
				-- Il ritratto rotondo in alto a sinistra può essere anche un pulsante.
				if v:GetObjectType() == "Texture" or (suffix == "Portrait" or suffix == "PortraitFrame") then hide(v) end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Pulizia profonda: sfondi e pergamene dentro la finestra, testo schiarito
--------------------------------------------------------------------------------

local LAYERS = { BACKGROUND = true, BORDER = true }

local function isBackdropTexture(t)
	if t.afoOwn then return false end
	local layer = t:GetDrawLayer()
	local ok, w, h = pcall(function() return t:GetWidth(), t:GetHeight() end)
	if not (ok and Safe.Numbers(w, h)) then return false end
	if LAYERS[layer] then
		return w >= 24 and h >= 24 and w * h >= 5000
	end
	if layer == "ARTWORK" then
		return w >= 200 and h >= 200
	end
	return false
end

-- Il testo scuro (marrone o nero, pensato per la pergamena) diventa chiaro.
local function lighten(fs)
	if fs.afoOwn then return end
	local ok, r, g, b, a = pcall(fs.GetTextColor, fs)
	if not (ok and Safe.Numbers(r, g, b)) then return end
	local lum = 0.3 * r + 0.59 * g + 0.11 * b
	if lum < 0.4 then
		fs:SetTextColor(0.74 + 0.26 * r, 0.74 + 0.26 * g, 0.74 + 0.26 * b, a or 1)
	elseif Theme.style ~= "oro" and r > 0.95 and g > 0.75 and g < 0.88 and b < 0.15 then
		-- Oro classico di Blizzard: lavanda chiaro del tema (col tema oro resta oro).
		fs:SetTextColor(0.86, 0.82, 0.96, a or 1)
	end
	-- Le ombre chiare (fatte per la pergamena) sul fondo scuro sembrano sbavate.
	local okS, sr, sg, sb = pcall(fs.GetShadowColor, fs)
	if okS and Safe.Numbers(sr, sg, sb) and (sr + sg + sb) > 1.5 then
		fs:SetShadowColor(0, 0, 0, 0.8)
	end
end

-- Barre di progresso (reputazione, abilità delle professioni, XP...):
-- texture piatta, cornici tolte, fondo scuro. Il colore resta quello di
-- Blizzard (verde amichevole, rosso ostile...).
local function flattenBar(bar)
	if bar.afoFlat then return end
	bar.afoFlat = true
	local fill = bar:GetStatusBarTexture()
	local ok, r, g, b, a = pcall(bar.GetStatusBarColor, bar)
	pcall(bar.SetStatusBarTexture, bar, Theme.white)
	if ok and Safe.Numbers(r, g, b) then pcall(bar.SetStatusBarColor, bar, r, g, b, a or 1) end
	local newFill = bar:GetStatusBarTexture()
	for _, region in ipairs({ bar:GetRegions() }) do
		if region:GetObjectType() == "Texture" and region ~= fill and region ~= newFill and not region.afoOwn then
			region:SetAlpha(0)
		end
	end
	-- Cornici e decori della barra nei suoi sotto-frame.
	for _, c in ipairs({ bar:GetChildren() }) do
		if not c.afoOwn and c.GetRegions and c:GetObjectType() ~= "Button" then
			for _, region in ipairs({ c:GetRegions() }) do
				if region:GetObjectType() == "Texture" and not region.afoOwn then region:SetAlpha(0) end
			end
		end
	end
	local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg.afoOwn = true
	bg:SetTexture(Theme.white)
	bg:SetVertexColor(0, 0, 0, 0.45)
	bg:SetAllPoints()
	Theme.Border(bar, 1, 1, 1, 0.1, "OVERLAY")
end

-- Barre di scorrimento moderne: binario invisibile, cursore sottile chiaro.
local function flattenScrollBar(sb)
	if sb.afoFlat then return end
	local track, thumb = sb.Track, sb.Track and sb.Track.Thumb
	if not (track and thumb) then return end
	sb.afoFlat = true
	for _, region in ipairs({ track:GetRegions() }) do
		if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
	end
	for _, region in ipairs({ thumb:GetRegions() }) do
		if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
	end
	local t = thumb:CreateTexture(nil, "OVERLAY")
	t.afoOwn = true
	t:SetTexture(Theme.white)
	t:SetVertexColor(1, 1, 1, 0.25)
	t:SetPoint("TOPLEFT", 3, 0)
	t:SetPoint("BOTTOMRIGHT", -3, 0)
	for _, key in ipairs({ "Back", "Forward", "Background" }) do
		local v = sb[key]
		if v and v.SetAlpha then v:SetAlpha(key == "Background" and 0 or 0.5) end
	end
end

local function deepClean(frame, depth, light)
	if depth > 12 or not frame or frame.afoOwn then return end
	if not light then
		local kind = frame.GetObjectType and frame:GetObjectType()
		if kind == "StatusBar" then pcall(flattenBar, frame) end
		if frame.Track and frame.Track.Thumb then pcall(flattenScrollBar, frame) end
	end
	if frame.GetObjectType then
		local t = frame:GetObjectType()
		if t == "Model" or t == "PlayerModel" or t == "DressUpModel" or t == "ModelScene"
			or t == "CinematicModel" or t == "TabardModel" or t == "SimpleHTML" then
			-- I modelli 3D restano; i testi HTML (libri, lettere) vanno schiariti.
			if t == "SimpleHTML" and frame.GetTextColor then pcall(lighten, frame) end
			return
		end
	end
	local regions = { frame:GetRegions() }
	for i = 1, #regions do
		local r = regions[i]
		local kind = r:GetObjectType()
		if kind == "Texture" then
			if not light and isBackdropTexture(r) then r:SetAlpha(0) end
		elseif kind == "FontString" then
			lighten(r)
		end
	end
	if frame.NineSlice and not frame.NineSlice.afoOwn then hide(frame.NineSlice) end
	local children = { frame:GetChildren() }
	for i = 1, #children do
		local c = children[i]
		if not c.afoOwn then
			if c.GetObjectType and c:GetObjectType() == "SimpleHTML" then
				pcall(Windows.LightenHTML, c)
			end
			deepClean(c, depth + 1, light)
		end
	end
end

-- Libri e lettere usano SimpleHTML: colore per paragrafo.
function Windows.LightenHTML(html)
	for _, tag in ipairs({ "P", "H1", "H2", "H3" }) do
		local ok, r, g, b = pcall(html.GetTextColor, html, tag)
		if ok and Safe.Numbers(r, g, b) and (0.3 * r + 0.59 * g + 0.11 * b) < 0.4 then
			pcall(html.SetTextColor, html, tag, 0.9, 0.88, 0.84)
		end
	end
end

--------------------------------------------------------------------------------
-- Pannello di All For One dietro la finestra
--------------------------------------------------------------------------------

local TITLE_HEIGHT = 26

local function panel(frame)
	if frame.afoPanel then return frame.afoPanel end
	local p = CreateFrame("Frame", nil, frame)
	p.afoOwn = true
	p:SetAllPoints()
	p:SetFrameLevel(math.max(frame:GetFrameLevel() - 1, 0))
	Theme.Window(p, TITLE_HEIGHT)
	frame.afoPanel = p
	return p
end

--------------------------------------------------------------------------------
-- Pulsanti piatti
--------------------------------------------------------------------------------

-- Pulsanti con scritta: quelli classici (Left/Middle/Right) e quelli
-- moderni con la texture rossa intera (menu di gioco, popup...).
local function isPanelButton(b)
	if b.afoSkinned or b.afoOwn or not (b.GetObjectType and b:GetObjectType() == "Button") then return false end
	if b.Left and b.Middle and b.Right then return true end
	local text = b.Text or (b.GetFontString and b:GetFontString())
	if not text then return false end
	local okT, t = pcall(text.GetText, text)
	if not okT or type(t) ~= "string" or t == "" then return false end
	local ok, w, h = pcall(function() return b:GetWidth(), b:GetHeight() end)
	if not (ok and Safe.Numbers(w, h)) then return false end
	if h < 16 or h > 44 or w < h * 1.8 then return false end
	local normal = b.GetNormalTexture and b:GetNormalTexture()
	if not normal then return false end
	-- Righe di elenco con un'iconcina (es. + e - del registro missioni): no.
	local okN, nw = pcall(normal.GetWidth, normal)
	if okN and Safe.Numbers(nw) and nw > 1 and nw < w * 0.6 then return false end
	return true
end

local function skinButton(b)
	if b.afoSkinned then return end
	b.afoSkinned = true
	hide(b.Left) hide(b.Middle) hide(b.Right)
	hide(b.LeftSeparator) hide(b.RightSeparator)
	local normal = b.GetNormalTexture and b:GetNormalTexture()
	if normal then normal:SetAlpha(0) end
	-- Qualsiasi altro pezzo di grafica del pulsante (alcuni pulsanti rossi
	-- moderni hanno le loro texture con nomi diversi).
	local keepHl = b.GetHighlightTexture and b:GetHighlightTexture()
	for _, region in ipairs({ b:GetRegions() }) do
		if region:GetObjectType() == "Texture" and region ~= keepHl and not region.afoOwn then
			region:SetAlpha(0)
		end
	end
	local hl = b.GetHighlightTexture and b:GetHighlightTexture()
	if hl then hl:SetAlpha(0) end
	local pushed = b.GetPushedTexture and b:GetPushedTexture()
	if pushed then pushed:SetAlpha(0) end
	local disabled = b.GetDisabledTexture and b:GetDisabledTexture()
	if disabled then disabled:SetAlpha(0) end
	-- Lastra squadrata con angoli tagliati e sfumatura (3D).
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg.afoOwn = true
	local c = Theme.colors.button
	local sliced = Theme.Sliced(bg, Theme.tex.button, 8)
	local m = sliced and 2.2 or 1
	local normalColor = { c[1] * m, c[2] * m, c[3] * m, c[4] }
	local a = Theme.colors.accent
	local hoverColor = sliced and { a[1] * 0.9, a[2] * 0.9, a[3] * 0.9, 1 } or { 0.24, 0.21, 0.32, 1 }
	if not sliced then bg:SetTexture(Theme.white) Theme.Bevel(b, 0.1) end
	bg:SetVertexColor(unpack(normalColor))
	-- La lastra è un po' più bassa del pulsante: tra pulsanti attaccati
	-- (menu di gioco, liste) resta uno spazio e sembrano più leggeri.
	local h = b:GetHeight() or 0
	local inset = h >= 30 and 4 or (h >= 22 and 2 or 0)
	bg:SetPoint("TOPLEFT", 0, -inset)
	bg:SetPoint("BOTTOMRIGHT", 0, inset)
	local text = b.Text or (b.GetFontString and b:GetFontString())
	local t, tw = Theme.colors.text, { 1, 1, 1 }
	if text then
		Theme.SetFont(text, h >= 30 and 13 or 12, "", true)
		text:SetShadowOffset(1, -1)
		text:SetShadowColor(0, 0, 0, 0.8)
		if text:GetJustifyH() == "CENTER" then
			text:ClearAllPoints()
			text:SetPoint("CENTER", b, "CENTER", 0, 0)
		end
		-- Il font nuovo è più largo: se il testo non ci sta, il pulsante si allarga.
		if not b:IsProtected() then
			local ok, sw, bw = pcall(function() return text:GetStringWidth(), b:GetWidth() end)
			if ok and Safe.Numbers(sw, bw) and sw + 16 > bw then b:SetWidth(sw + 20) end
		end
	end
	-- Col mouse sopra: lastra viola e testo bianco.
	b:HookScript("OnEnter", function(self)
		bg:SetVertexColor(unpack(hoverColor))
		if text and self:IsEnabled() then text:SetTextColor(tw[1], tw[2], tw[3]) end
	end)
	b:HookScript("OnLeave", function(self)
		bg:SetVertexColor(unpack(normalColor))
		if text and self:IsEnabled() then text:SetTextColor(t[1], t[2], t[3]) end
	end)
end

-- Intestazione a cartiglio (Menu di gioco, finestre di dialogo).
local function skinHeader(frame)
	local h = frame.Header
	if type(h) ~= "table" or not h.GetRegions or h.afoSkinned then return end
	h.afoSkinned = true
	for _, r in ipairs({ h:GetRegions() }) do
		if r:GetObjectType() == "Texture" then r:SetAlpha(0)
		elseif r:GetObjectType() == "FontString" then
			Theme.SetFont(r, 13, "", true)
			local t = Theme.colors.text
			r:SetTextColor(t[1], t[2], t[3])
			r.afoOwn = true
		end
	end
	local text = h.Text or h.HeaderText
	if text and text.SetTextColor then
		local t = Theme.colors.text
		text:SetTextColor(t[1], t[2], t[3])
	end
	-- Il cartiglio sporge sopra la finestra: lo riportiamo nella barra del titolo.
	pcall(function()
		h:ClearAllPoints()
		h:SetPoint("TOP", frame, "TOP", 0, 6)
	end)
end

-- Pulsante di chiusura: una X sottile al posto del quadrato rosso.
local function skinClose(b)
	if not b or b.afoSkinned then return end
	b.afoSkinned = true
	for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
		local t = b[get] and b[get](b)
		if t then t:SetAlpha(0) end
	end
	for _, r in ipairs({ b:GetRegions() }) do
		if r:GetObjectType() == "Texture" then r:SetAlpha(0) end
	end
	local x = b:CreateFontString(nil, "OVERLAY")
	x.afoOwn = true
	x:SetFont(Theme.fontBold, 16, "")
	x:SetPoint("CENTER", 0, 0)
	x:SetText("×")
	local m = Theme.colors.muted
	x:SetTextColor(m[1], m[2], m[3])
	b:HookScript("OnEnter", function() x:SetTextColor(1, 0.4, 0.4) end)
	b:HookScript("OnLeave", function() x:SetTextColor(m[1], m[2], m[3]) end)
end

-- Menu a tendina moderni (Background + Arrow + Text): fondo piatto.
local function skinDropdown(d)
	if d.afoSkinned then return end
	d.afoSkinned = true
	if d.Background then d.Background:SetAlpha(0) end
	for _, k in ipairs({ "Left", "Middle", "Right", "Bg" }) do if d[k] and d[k].SetAlpha then d[k]:SetAlpha(0) end end
	local bg = d:CreateTexture(nil, "BACKGROUND")
	bg.afoOwn = true
	bg:SetTexture(Theme.white)
	local c = Theme.colors.button
	bg:SetVertexColor(c[1], c[2], c[3], c[4])
	bg:SetAllPoints()
	Theme.Border(d, 1, 1, 1, 0.1, "BORDER")
	if d.Arrow and d.Arrow.SetDesaturated then
		d.Arrow:SetDesaturated(true)
		d.Arrow:SetVertexColor(0.85, 0.87, 0.9)
	end
	if d.Text and d.Text.SetFont then Theme.SetFont(d.Text, 12, "") end
end

-- Caselle di spunta: quadratino scuro con bordo chiaro, spunta colore accento.
local function skinCheck(cb)
	if cb.afoSkinned then return end
	local ok, w, h = pcall(function() return cb:GetWidth(), cb:GetHeight() end)
	if not (ok and Safe.Numbers(w, h)) or w > 40 or h > 40 or w < 10 then return end
	cb.afoSkinned = true
	for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
		local t = cb[get] and cb[get](cb)
		if t then t:SetAlpha(0) end
	end
	local box = cb:CreateTexture(nil, "BACKGROUND")
	box.afoOwn = true
	box:SetTexture(Theme.white)
	box:SetVertexColor(0, 0, 0, 0.5)
	box:SetPoint("CENTER")
	local s = math.min(w, h) * 0.7
	box:SetSize(s, s)
	local edges = CreateFrame("Frame", nil, cb)
	edges.afoOwn = true
	edges:SetAllPoints(box)
	Theme.Border(edges, 1, 1, 1, 0.25, "OVERLAY")
	local checked = cb.GetCheckedTexture and cb:GetCheckedTexture()
	if checked then
		checked:SetTexture(Theme.white)
		local a = Theme.colors.accent
		checked:SetVertexColor(a[1], a[2], a[3], 1)
		checked:ClearAllPoints()
		checked:SetPoint("CENTER", box, "CENTER")
		checked:SetSize(s - 6, s - 6)
	end
	local dis = cb.GetDisabledCheckedTexture and cb:GetDisabledCheckedTexture()
	if dis then
		dis:SetTexture(Theme.white)
		dis:SetVertexColor(0.5, 0.5, 0.5, 1)
		dis:ClearAllPoints()
		dis:SetPoint("CENTER", box, "CENTER")
		dis:SetSize(s - 6, s - 6)
	end
end

--------------------------------------------------------------------------------
-- Pulsanti con icona (caselle dell'equipaggiamento, linguette laterali,
-- spell nel libro, ricompense...): via la cornice dorata, dentro la nostra
-- cornice ad angoli tagliati. Il colore della qualità resta sul bordo.
--------------------------------------------------------------------------------

local function iconOf(b)
	local icon = b.icon or b.Icon or b.IconTexture or b.iconTexture
	if not icon then
		local name = b:GetName()
		icon = name and (_G[name .. "IconTexture"] or _G[name .. "Icon"])
	end
	if type(icon) == "table" and icon.GetObjectType and icon:GetObjectType() == "Texture" then return icon end
end

local function isIconButton(b)
	if b.afoSkinned or b.afoOwn or b.afoIconFrame then return false end
	local kind = b.GetObjectType and b:GetObjectType()
	if kind ~= "Button" and kind ~= "CheckButton" and kind ~= "ItemButton" then return false end
	if not iconOf(b) then return false end
	local ok, w, h = pcall(function() return b:GetWidth(), b:GetHeight() end)
	if not (ok and Safe.Numbers(w, h)) then return false end
	if w < 18 or w > 72 or math.abs(w - h) > 4 then return false end
	return true
end

local function skinIconButton(b)
	if InCombatLockdown() and b:IsProtected() then return end
	b.afoSkinned = true
	local icon = iconOf(b)
	local border = b.IconBorder
	local keep = { [icon] = true }
	for _, region in ipairs({ b:GetRegions() }) do
		if region:GetObjectType() == "Texture" and not keep[region] and not region.afoOwn then
			local layer = region:GetDrawLayer()
			-- Le texture "di stato" (evidenziato, premuto) le ridisegna IconStates.
			if layer ~= "HIGHLIGHT" then region:SetAlpha(0) end
		end
	end
	-- Ritaglio i bordi solo se l icona è intera (non un pezzo di un atlante).
	local okC, l, top, _, _, _, _, r, bot = pcall(icon.GetTexCoord, icon)
	local atlas = icon.GetAtlas and icon:GetAtlas()
	if okC and (not atlas or atlas == "") and Safe.Numbers(l, r) and l < 0.01 and r > 0.99 then
		pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
	end
	-- Icone-linguetta disegnate con fondo marrone e simbolo oro: in lavanda.
	if type(atlas) == "string" and atlas:find("tab", 1, true) then
		pcall(icon.SetDesaturated, icon, true)
		icon:SetVertexColor(0.78, 0.72, 0.95, 1)
	end
	-- Cornici dorate in sotto-frame senza nome (caselle del personaggio).
	for _, c in ipairs({ b:GetChildren() }) do
		local kind = c.GetObjectType and c:GetObjectType()
		if not c.afoOwn and not c:GetName() and kind == "Frame" then
			for _, r in ipairs({ c:GetRegions() }) do
				if r:GetObjectType() == "Texture" and r:GetDrawLayer() ~= "HIGHLIGHT" then r:SetAlpha(0) end
			end
		end
	end
	-- Cornici dorate che stanno fuori dal pulsante.
	local name = b:GetName()
	local outer = name and _G[name .. "Frame"]
	if type(outer) == "table" and outer.GetObjectType and outer:GetObjectType() == "Texture" then outer:SetAlpha(0) end
	local ring = Theme.IconFrame(b, nil)
	-- Il bordo della qualità di Blizzard colora la nostra cornice.
	if border then
		border.afoTinted = true
		border:SetAlpha(0)
		local function neutral()
			local n = Theme.iconNeutral
			ring:SetVertexColor(n[1], n[2], n[3], 1)
		end
		hooksecurefunc(border, "SetVertexColor", function(_, r, g, bb)
			if border:IsShown() then ring:SetVertexColor(r, g, bb, 1) end
		end)
		hooksecurefunc(border, "Hide", neutral)
		if border:IsShown() then
			local ok, r, g, bb = pcall(border.GetVertexColor, border)
			if ok and r then ring:SetVertexColor(r, g, bb, 1) end
		end
	end
	pcall(Theme.IconStates, b, Theme.colors.accent)
end

-- Righe dorate/marroni (statistiche del personaggio ecc.): stesso disegno,
-- ma in grigio-viola scuro.
local TONE = { "CharacterStatsPane", "CharacterStatsPaneScrollBox", "PaperDollFrame.TitleManagerPane", "PaperDollFrame.EquipmentManagerPane" }

local function toneDown(frame, depth)
	if not frame or depth > 5 then return end
	-- Col tema oro le righe dorate di Blizzard stanno già bene.
	if Theme.style == "oro" then return end
	local m = Theme.colors.muted
	for _, region in ipairs({ frame:GetRegions() }) do
		local kind = region:GetObjectType()
		if kind == "Texture" and not region.afoOwn and not region.afoToned then
			region.afoToned = true
			pcall(region.SetDesaturated, region, true)
			region:SetVertexColor(0.42, 0.38, 0.55, 0.45)
		elseif kind == "FontString" then
			-- Etichette color oro di Blizzard: nel grigio-lavanda del tema.
			local ok, r, g, b = pcall(region.GetTextColor, region)
			if ok and Safe.Numbers(r, g, b) and r > 0.95 and g > 0.75 and g < 0.88 and b < 0.15 then
				region:SetTextColor(m[1], m[2], m[3])
			end
		end
	end
	for _, child in ipairs({ frame:GetChildren() }) do
		if not child.afoOwn and not child.afoIconFrame then toneDown(child, depth + 1) end
	end
end

-- Linguette laterali grandi (Personaggio, Reputazione, Abilità...): via la
-- cornice dorata "common-sidetab", dentro la nostra cornice ad angoli tagliati.
local function skinSideTab(tab)
	if tab.afoSideTab then return end
	tab.afoSideTab = true
	local accent, n = Theme.colors.accent, Theme.iconNeutral
	for _, r in ipairs({ tab:GetRegions() }) do
		local atlas = r.GetAtlas and r:GetAtlas()
		if r:GetObjectType() == "Texture" and type(atlas) == "string" and atlas:find("^common%-sidetab") then
			if atlas == "common-sidetab" then
				r:SetTexture(Theme.white)
				r:SetVertexColor(0.05, 0.045, 0.07, 0.9)
			elseif atlas:find("selected") then
				-- Linguetta attiva: velo viola sopra l icona.
				r:SetColorTexture(accent[1], accent[2], accent[3], 0.28)
			elseif atlas:find("hover") then
				r:SetColorTexture(1, 1, 1, 0.1)
			end
		end
	end
	Theme.IconFrame(tab, nil)
end

-- Grafica dorata/rossa dei pulsanti di Blizzard (filtri, menu a tendina,
-- linguette, intestazioni, pulsantini): stessa forma, ma desaturata e
-- tinta nel lavanda del tema. Le icone vere (file, non atlas) restano.
local KEEP_ATLAS = { "icon", "Icon", "class", "Class", "portrait", "Portrait", "faction", "Faction",
	"emblem", "race", "Race", "spec", "Spec", "glow", "Glow", "flash", "Flash", "Map", "map", "dot", "Dot",
	"Square-Box", "Ring-Box", "arrow" }

local function keepAtlas(atlas)
	-- "common-..." è sempre grafica dell interfaccia (frecce, menu, linguette).
	if atlas:find("^common%-") and not atlas:find("glow", 1, true) then return false end
	for _, k in ipairs(KEEP_ATLAS) do if atlas:find(k, 1, true) then return true end end
	return false
end

local function tintChrome(frame, depth)
	if not frame or depth > 16 or frame.afoOwn then return end
	local kind = frame.GetObjectType and frame:GetObjectType()
	local control = kind == "Button" or kind == "CheckButton" or kind == "DropdownButton" or kind == "Slider"
	-- Pulsantini senza testo (frecce, +/-, invita...): tutto tinto.
	local small = false
	if control and not frame.icon and not frame.Icon then
		local okS, w, h = pcall(function() return frame:GetWidth(), frame:GetHeight() end)
		local txt = frame.GetText and frame:GetText()
		small = okS and Safe.Numbers(w, h) and w <= 36 and h <= 36 and (txt == nil or txt == "")
	end
	if not frame.afoSkinned then
		local a = Theme.colors.accent
		for _, r in ipairs({ frame:GetRegions() }) do
			if r:GetObjectType() == "Texture" and not r.afoOwn and not r.afoTinted then
				local atlas = r.GetAtlas and r:GetAtlas()
				local hasAtlas = type(atlas) == "string" and atlas ~= ""
				-- Cornici metalliche, bagliori e telai delle barre: via.
				if hasAtlas and (atlas:find("Metal", 1, true) or atlas:find("Flare", 1, true)
					or atlas:find("ProgressBar-frame", 1, true)) then
					r.afoTinted = true
					r:SetAlpha(0)
				elseif hasAtlas and atlas:find("Skillbar_Fill", 1, true) then
					-- Riempimento delle barre abilità: nel viola del tema.
					r.afoTinted = true
					pcall(r.SetDesaturated, r, true)
					r:SetVertexColor(a[1], a[2], a[3], 1)
				elseif hasAtlas and atlas:find("ProgressBar-BG", 1, true) then
					r.afoTinted = true
					pcall(r.SetDesaturated, r, true)
					r:SetVertexColor(0.12, 0.11, 0.16, 1)
				end
				-- Fregi d angolo e filigrane dorate: via.
				if hasAtlas and (atlas:find("orner", 1, true) or atlas:find("iligree", 1, true)) and not control then
					r.afoTinted = true
					r:SetAlpha(0)
				end
				if (small and not (hasAtlas and keepAtlas(atlas))) or hasAtlas and not keepAtlas(atlas)
					and (control or atlas:find("ptions", 1, true) or atlas:find("eader", 1, true)
						or atlas:find("^[Tt]alents%-") or atlas:find("^frame%-") or atlas:find("ivider", 1, true)
						or atlas:find("order", 1, true) or atlas:find("^common%-")) then
					r.afoTinted = true
					pcall(r.SetDesaturated, r, true)
					if r:GetDrawLayer() == "HIGHLIGHT" then
						r:SetVertexColor(a[1], a[2], a[3], 0.6)
					else
						r:SetVertexColor(0.62, 0.56, 0.78, 1)
					end
				end
			end
		end
	end
	for _, c in ipairs({ frame:GetChildren() }) do
		if not c.afoOwn then tintChrome(c, depth + 1) end
	end
end

local function tonePanes()
	-- Cornici dorate delle caselle: texture del contenitore, non dei pulsanti.
	local items = _G.PaperDollItemsFrame
	if items and items.GetRegions then
		for _, r in ipairs({ items:GetRegions() }) do
			if r:GetObjectType() == "Texture" and not r.afoOwn then r:SetAlpha(0) end
		end
		for _, c in ipairs({ items:GetChildren() }) do
			local nm = c.GetName and c:GetName()
			local fr = nm and _G[nm .. "Frame"]
			if fr and fr.SetAlpha then fr:SetAlpha(0) end
		end
	end
	local modeTabs = _G.CharacterFrameModeTabs
	if modeTabs and modeTabs.GetChildren then
		for _, c in ipairs({ modeTabs:GetChildren() }) do pcall(skinSideTab, c) end
	end
	for _, path in ipairs(TONE) do
		local f = _G
		for part in path:gmatch("[^%.]+") do f = type(f) == "table" and f[part] or nil end
		if type(f) == "table" and f.GetRegions then pcall(toneDown, f, 1) end
	end
	local lvl = _G.CharacterLevelText
	if lvl and lvl.SetTextColor then
		local m = Theme.colors.muted
		lvl:SetTextColor(m[1], m[2], m[3])
	end
end

local function skinButtonsIn(frame, depth)
	if depth > 6 or frame.afoOwn then return end
	for _, child in ipairs({ frame:GetChildren() }) do
		if not child.afoOwn then
			local kind = child.GetObjectType and child:GetObjectType()
			local sideTab = false
			for _, r in ipairs({ child:GetRegions() }) do
				local at = r.GetAtlas and r:GetAtlas()
				if type(at) == "string" and at == "common-sidetab" then sideTab = true break end
			end
			if sideTab then
				pcall(skinSideTab, child)
			elseif kind == "CheckButton" and not child.icon and not child.Icon and (child.Text or child.text) and not child.SpellName and not child.IconTexture then
				pcall(skinCheck, child)
			elseif kind == "Button" and child.Arrow and child.Text and (child.Background or child.Middle) then
				pcall(skinDropdown, child)
			elseif kind == "Button" and (child.LeftActive or child.MiddleActive) and not child.afoSkinned then
				-- Schede (anche quelle con icona del libro delle spell).
				pcall(skinTab, child)
			elseif isPanelButton(child) then
				pcall(skinButton, child)
			elseif isIconButton(child) then
				pcall(skinIconButton, child)
			end
			pcall(skinButtonsIn, child, depth + 1)
		end
	end
end

--------------------------------------------------------------------------------
-- Schede
--------------------------------------------------------------------------------

local tabs = {}

local function colorTab(tab)
	local text = tab.Text or (tab.GetFontString and tab:GetFontString())
	local selected = tab.IsEnabled and not tab:IsEnabled()
	if tab.isSelected ~= nil then selected = tab.isSelected end
	if text then
		local c = selected and Theme.colors.text or Theme.colors.muted
		text:SetTextColor(c[1], c[2], c[3])
	end
	if tab.afoLine then tab.afoLine:SetShown(selected and true or false) end
	if tab.afoBg then
		local c = selected and Theme.colors.tabActive or Theme.colors.button
		tab.afoBg:SetVertexColor(c[1], c[2], c[3], c[4])
	end
end

function skinTab(tab)
	if not tab or tab.afoSkinned then return end
	tab.afoSkinned = true
	for _, region in ipairs({ tab:GetRegions() }) do
		if region:GetObjectType() == "Texture" then
			-- Le schede con un icona (libro delle spell) la tengono.
			local atlas = region.GetAtlas and region:GetAtlas()
			local tex = region.GetTexture and region:GetTexture()
			if region:GetDrawLayer() == "ARTWORK" and (not atlas or atlas == "") then
				tab.afoIcon = region
				region:SetAlpha(1)
				-- Qualcuno (stile generico o Blizzard) può spegnerla: resta accesa.
				local guard = false
				hooksecurefunc(region, "SetAlpha", function(self, a)
					if guard or a ~= 0 then return end
					guard = true
					self:SetAlpha(1)
					guard = false
				end)
				pcall(region.SetTexCoord, region, 0.08, 0.92, 0.08, 0.92)
			else
				region:SetAlpha(0)
			end
		end
	end
	for _, key in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive",
		"LeftHighlight", "MiddleHighlight", "RightHighlight" }) do hide(tab[key]) end
	local bg = tab:CreateTexture(nil, "BACKGROUND", nil, 1)
	bg.afoOwn = true
	bg:SetTexture(Theme.white)
	bg:SetPoint("TOPLEFT", 2, -4)
	bg:SetPoint("BOTTOMRIGHT", -2, 4)
	tab.afoBg = bg
	-- Scheda attiva: puntino verde sotto il nome.
	local line = tab:CreateTexture(nil, "ARTWORK")
	line.afoOwn = true
	line:SetTexture(Theme.white)
	local a = Theme.colors.accent
	line:SetVertexColor(a[1], a[2], a[3], 1)
	line:SetSize(5, 5)
	line:SetPoint("CENTER", bg, "BOTTOM", 0, 0)
	tab.afoLine = line
	local bev = CreateFrame("Frame", nil, tab)
	bev.afoOwn = true
	bev:SetAllPoints(bg)
	Theme.Bevel(bev, 0.08)
	local text = tab.Text or (tab.GetFontString and tab:GetFontString())
	if text then Theme.TitleFont(text, 12) end
	tabs[#tabs + 1] = tab
	colorTab(tab)
end

local function skinTabsOf(frame)
	if type(frame.Tabs) == "table" then
		for _, tab in pairs(frame.Tabs) do pcall(skinTab, tab) end
	end
	if type(frame.TabSystem) == "table" and type(frame.TabSystem.tabs) == "table" then
		for _, tab in pairs(frame.TabSystem.tabs) do pcall(skinTab, tab) end
	end
	local name = frame:GetName()
	if name then
		for i = 1, 10 do
			local tab = _G[name .. "Tab" .. i]
			if tab then pcall(skinTab, tab) end
		end
	end
end

local function recolorTabs()
	for _, tab in ipairs(tabs) do pcall(colorTab, tab) end
end

--------------------------------------------------------------------------------
-- Finestre spostabili
--   Trascini con il tasto sinistro su una parte vuota della finestra.
--   Il gioco riposiziona le sue finestre ogni volta che le apre: per questo
--   rimettiamo la posizione salvata subito dopo.
--------------------------------------------------------------------------------

local function savedPoints()
	ns.db.windowPoints = ns.db.windowPoints or {}
	return ns.db.windowPoints
end

local function canTouch(frame)
	return not (InCombatLockdown() and frame:IsProtected())
end

local function restorePosition(frame)
	local name = frame:GetName()
	local p = name and savedPoints()[name]
	if not (p and ns.db.windowsMovable) then return end
	if not canTouch(frame) then return end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
end

local function makeMovable(frame)
	local name = frame:GetName()
	if not name or NO_MOVE[name] or frame.afoMovable then return end
	frame.afoMovable = true
	pcall(frame.SetMovable, frame, true)
	pcall(frame.SetClampedToScreen, frame, true)
	if not frame:IsMouseEnabled() then pcall(frame.EnableMouse, frame, true) end

	frame:HookScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" or not ns.db.windowsMovable or not canTouch(self) then return end
		local ok = pcall(self.StartMoving, self)
		self.afoMoving = ok
	end)
	frame:HookScript("OnMouseUp", function(self)
		if not self.afoMoving then return end
		self.afoMoving = false
		pcall(self.StopMovingOrSizing, self)
		local left, top = self:GetLeft(), self:GetTop()
		-- Coordinate nello spazio del frame stesso, come vuole SetPoint.
		if Safe.Numbers(left, top) then savedPoints()[name] = { left, top } end
	end)
	frame:HookScript("OnShow", function(self)
		C_Timer.After(0, function() restorePosition(self) end)
	end)
end

if UpdateUIPanelPositions then
	hooksecurefunc("UpdateUIPanelPositions", function()
		if InCombatLockdown() then return end
		for frame in pairs(skinned) do
			if frame.afoMovable and frame:IsShown() then restorePosition(frame) end
		end
	end)
end

--------------------------------------------------------------------------------
-- Una finestra
--------------------------------------------------------------------------------

local function closeButtonOf(frame)
	local name = frame:GetName()
	return frame.CloseButton or (frame.BorderFrame and frame.BorderFrame.CloseButton)
		or (name and _G[name .. "CloseButton"])
end

local function styleTitle(frame)
	local name = frame:GetName()
	local title = (frame.TitleContainer and frame.TitleContainer.TitleText) or frame.TitleText
		or (frame.BorderFrame and frame.BorderFrame.TitleContainer and frame.BorderFrame.TitleContainer.TitleText)
		or (name and _G[name .. "TitleText"])
	if title and title.SetFont then
		Theme.TitleFont(title, 14)
		local t = Theme.colors.text
		title:SetTextColor(t[1], t[2], t[3])
		title.afoOwn = true
	end
end

-- Il ritratto tondo in alto a sinistra, comunque si chiami.
local function hidePortraits(frame)
	for k, v in pairs(frame) do
		if type(k) == "string" and k:find("[Pp]ortrait") and type(v) == "table" and v.SetAlpha and not v.afoOwn then
			v:SetAlpha(0)
		end
	end
	if frame.GetPortrait then
		local ok, p = pcall(frame.GetPortrait, frame)
		if ok and type(p) == "table" and p.SetAlpha then p:SetAlpha(0) end
	end
end

local function cleanPass(frame)
	if not LIGHT_ONLY[frame:GetName() or ""] then pcall(hidePortraits, frame) end
	local light = LIGHT_ONLY[frame:GetName() or ""]
	pcall(deepClean, frame, 1, light)
	pcall(skinTabsOf, frame)
	pcall(skinButtonsIn, frame, 1)
	pcall(skinClose, closeButtonOf(frame))
	pcall(skinHeader, frame)
	pcall(tonePanes)
	if not LIGHT_ONLY[frame:GetName() or ""] then
		pcall(tintChrome, frame, 1)
	elseif frame.NavBar then
		-- Mappa: solo le "briciole" in alto, non i segnalini.
		pcall(tintChrome, frame.NavBar, 1)
	end
	recolorTabs()
end

local function skinWindow(frame)
	if not frame or skinned[frame] then return end
	if type(frame) ~= "table" or not frame.GetObjectType then return end
	skinned[frame] = true
	count = count + 1

	if LIGHT_ONLY[frame:GetName() or ""] then
		-- Mappe: solo cornice e ritratto, la mappa disegnata resta.
		for _, key in ipairs({ "NineSlice", "PortraitContainer", "portrait", "Portrait", "TitleBg", "TopTileStreaks" }) do
			if type(frame[key]) == "table" then hide(frame[key]) end
		end
		if type(frame.BorderFrame) == "table" then
			for _, key in ipairs({ "NineSlice", "PortraitContainer", "portrait", "TitleBg", "TopTileStreaks" }) do
				if type(frame.BorderFrame[key]) == "table" then hide(frame.BorderFrame[key]) end
			end
		end
	else
		hideKnownArt(frame)
		for _, key in ipairs({ "Inset", "BorderFrame", "LeftInset", "RightInset", "InsetFrame" }) do
			if type(frame[key]) == "table" and frame[key].GetRegions then hideKnownArt(frame[key]) end
		end
	end
	panel(frame)
	styleTitle(frame)
	cleanPass(frame)
	makeMovable(frame)

	-- Molte parti nascono o cambiano colore quando la finestra si apre o
	-- quando cambi pagina: ripassiamo all'apertura e, finché è aperta,
	-- ogni mezzo secondo solo sul testo e sugli sfondi nuovi.
	-- Leggero: un passaggio all'apertura, uno subito dopo (le parti create al
	-- volo) e uno dopo un secondo. Poi, finché resta aperta, un ripasso ogni
	-- 2,5 secondi (subito se clicchi sulla finestra o cambi scheda).
	frame:HookScript("OnShow", function(self)
		cleanPass(self)
		C_Timer.After(0.1, function() if self:IsShown() then cleanPass(self) end end)
		C_Timer.After(1, function() if self:IsShown() then cleanPass(self) end end)
	end)
	local dirty, elapsed = false, 0
	frame:HookScript("OnMouseUp", function() dirty = true end)
	hooksecurefunc(frame, "Show", function() dirty = true end)
	frame:HookScript("OnUpdate", function(self, e)
		elapsed = elapsed + e
		-- Ripasso leggero: subito dopo un click, altrimenti ogni 6 secondi.
		if elapsed < (dirty and 0.3 or 6) then return end
		elapsed = 0
		dirty = false
		pcall(cleanPass, self)
	end)
	-- Click su schede e pulsanti della finestra: ripasso poco dopo.
	if PanelTemplates_SetTab then
		hooksecurefunc("PanelTemplates_SetTab", function(owner)
			if owner == frame then C_Timer.After(0.05, function() if frame:IsShown() then pcall(cleanPass, frame) end end) end
		end)
	end
end

local function skinPopup(frame)
	if not frame or skinned[frame] then return end
	skinned[frame] = true
	local nine = frame.NineSlice or (frame.Border and frame.Border.NineSlice)
	if nine and nine.SetCenterColor then
		local c = Theme.colors.bg
		nine:SetCenterColor(c[1], c[2], c[3], 0.97)
		nine:SetBorderColor(0, 0, 0, 1)
	else
		hideKnownArt(frame)
		panel(frame)
	end
	skinButtonsIn(frame, 1)
	pcall(skinHeader, frame)
	frame:HookScript("OnShow", function(self) pcall(skinButtonsIn, self, 1) end)
end

-- Borse singole (quando non sono unite in una sola).
local function skinBags()
	for i = 1, 13 do
		local f = _G["ContainerFrame" .. i]
		if f then pcall(skinWindow, f) end
	end
end

function Windows.ApplyAll()
	if not ns.db.skins.windows then return end
	if InCombatLockdown() then ns.AfterCombat(Windows.ApplyAll) return end
	for _, name in ipairs(PANELS) do
		local f = _G[name]
		if f then
			local ok, err = pcall(skinWindow, f)
			if not ok then geterrorhandler()(err) end
		end
	end
	for _, name in ipairs(POPUPS) do
		local f = _G[name]
		if f then pcall(skinPopup, f) end
	end
	skinBags()
end

ns.OnLogin(function() C_Timer.After(2, Windows.ApplyAll) end)

-- Menu di gioco: i pulsanti nascono da un "pool" ogni volta che lo apri.
-- Li sistemiamo direttamente, senza passare dai controlli generici.
local function skinGameMenu()
	local gm = GameMenuFrame
	if not (gm and ns.db.skins.windows) then return end
	if gm.buttonPool and gm.buttonPool.EnumerateActive then
		for b in gm.buttonPool:EnumerateActive() do pcall(skinButton, b) end
	end
	pcall(skinButtonsIn, gm, 1)
end

ns.OnLogin(function()
	local gm = GameMenuFrame
	if not gm then return end
	if gm.InitButtons then
		hooksecurefunc(gm, "InitButtons", function() C_Timer.After(0, skinGameMenu) end)
	end
	gm:HookScript("OnShow", function() C_Timer.After(0, skinGameMenu) end)
end)
ns.On("ADDON_LOADED", function() C_Timer.After(0.3, Windows.ApplyAll) end)

-- Qualsiasi finestra di Blizzard che si apre come pannello (anche quelle che
-- non sono nella lista) prende lo stile.
if ShowUIPanel then
	hooksecurefunc("ShowUIPanel", function(f)
		if not (ns.db and ns.db.skins.windows) or type(f) ~= "table" or skinned[f] then return end
		local name = f.GetName and f:GetName()
		if name and (name:match("^AFO") or name == "WorldMapFrame" or name == "CinematicFrame" or name == "MovieFrame") then return end
		C_Timer.After(0, function()
			if InCombatLockdown() then return end
			local ok, err = pcall(skinWindow, f)
			if not ok then geterrorhandler()(err) end
		end)
	end)
end

if PanelTemplates_UpdateTabs then hooksecurefunc("PanelTemplates_UpdateTabs", recolorTabs) end
if PanelTemplates_SetTab then hooksecurefunc("PanelTemplates_SetTab", recolorTabs) end

ns.Command("finestre", "stato delle finestre; 'reset' le rimette al loro posto", function(rest)
	if rest and rest:lower() == "reset" then
		ns.db.windowPoints = {}
		ns.Print("posizioni delle finestre ripristinate (vale dalla prossima apertura).")
		return
	end
	ns.Print(string.format("finestre ristilizzate: %d (altre si sistemano quando le apri).", count))
end)

ns.Toggle("Stile interfaccia", "Finestre di gioco (personaggio, talenti, borse, quest...)", "skins", "windows",
	function(v) if v then Windows.ApplyAll() else ns.Print("Per tornare all'aspetto di Blizzard serve /reload.") end end,
	"Per tornare all'aspetto di Blizzard serve /reload.")
ns.Option({
	section = "Stile interfaccia", label = "Finestre spostabili col mouse (posizione ricordata)",
	get = function() return ns.db.windowsMovable end,
	set = function(v) ns.db.windowsMovable = v end,
	note = "/afo finestre reset le rimette al posto di Blizzard.",
})

-- Diagnostica: /afo ispeziona NomeFrame (tipo, misura, icona, genitori).
ns.Command("ispeziona", "informazioni su un frame (per sistemare lo stile)", function(arg)
	local f = arg and _G[arg:match("^%s*(%S+)") or ""]
	if arg == "mouse" or arg == "" then
		local foci = GetMouseFoci and GetMouseFoci()
		f = (foci and foci[1]) or (GetMouseFocus and GetMouseFocus())
		arg = f and f.GetName and (f:GetName() or "(senza nome)") or "mouse"
	end
	if type(f) ~= "table" or not f.GetObjectType then ns.Print("frame non trovato: " .. tostring(arg)) return end
	local p = f:GetParent()
	local chain = {}
	while p and #chain < 6 do chain[#chain + 1] = p:GetName() or "?" p = p:GetParent() end
	local okS, w, h = pcall(function() return f:GetWidth(), f:GetHeight() end)
	ns.Print(string.format("%s %s %sx%s icon=%s skinned=%s iconBtn=%s prot=%s", tostring(arg), f:GetObjectType(),
		tostring(okS and w), tostring(okS and h), tostring(iconOf and iconOf(f) and true), tostring(f.afoSkinned),
		tostring(isIconButton and isIconButton(f)), tostring(f.IsProtected and f:IsProtected())))
	ns.Print("genitori: " .. table.concat(chain, " < ") .. "  tab=" .. tostring(f.afoBg ~= nil) .. " tabIcon=" .. tostring(f.afoIcon ~= nil))
	for _, c in ipairs({ f:GetChildren() }) do
		ns.Print("  figlio " .. tostring(c:GetName()) .. " " .. c:GetObjectType() .. " a=" .. tostring(c:GetAlpha()) .. " shown=" .. tostring(c:IsShown()) .. " own=" .. tostring(c.afoOwn))
	end
	local n = 0
	for _, r in ipairs({ f:GetRegions() }) do
		n = n + 1
		if r:GetObjectType() == "FontString" then
			local okT, txt = pcall(r.GetText, r)
			ns.Print("  FS " .. tostring(okT and txt) .. " shown=" .. tostring(r:IsShown()) .. " a=" .. tostring(r:GetAlpha()) .. " w=" .. tostring(r:GetWidth()))
		elseif n <= 30 and r:GetAlpha() > 0 and r:IsShown() then
			local tex = r.GetTexture and r:GetTexture()
			local atlas = r.GetAtlas and r:GetAtlas()
			ns.Print("  " .. r:GetObjectType() .. " " .. tostring(r:GetName()) .. " " .. tostring(r.GetDrawLayer and r:GetDrawLayer()) .. " " .. tostring(atlas or tex) .. " a=" .. tostring(r:GetAlpha()))
		end
	end
end)

-- Mappa del mondo: non passa dallo stile delle finestre (la mappa disegnata
-- deve restare com'è), ma le "briciole" in alto prendono i colori del tema.
ns.OnLogin(function()
	local wm = WorldMapFrame
	if not (wm and wm.NavBar) then return end
	-- Le briciole sono solo grafica: tutto desaturato e tinto.
	local function all(f, depth)
		if depth > 6 then return end
		for _, r in ipairs({ f:GetRegions() }) do
			if r:GetObjectType() == "Texture" and not r.afoOwn then
				pcall(r.SetDesaturated, r, true)
				if r:GetDrawLayer() == "HIGHLIGHT" then r:SetVertexColor(ns.Theme.colors.accent[1], ns.Theme.colors.accent[2], ns.Theme.colors.accent[3], 0.5)
				else r:SetVertexColor(0.5, 0.46, 0.64, 1) end
			end
		end
		for _, c in ipairs({ f:GetChildren() }) do all(c, depth + 1) end
	end
	local function tint()
		if not ns.db.skins.windows then return end
		C_Timer.After(0.05, function() pcall(all, wm.NavBar, 1) end)
	end
	wm:HookScript("OnShow", tint)
	if wm.OnMapChanged then pcall(hooksecurefunc, wm, "OnMapChanged", tint) end
end)

-- Diagnostica: /afo atlanti NomeFrame  -> elenco degli atlas visibili dentro.
-- Diagnostica: tutte le texture (atlas o file, con coordinate) di un frame,
-- salvate in AllForOneDB.dump per leggerle fuori dal gioco dopo /reload.
ns.Command("texdump", "<frame>  salva le texture di un frame (per lo stile)", function(arg)
	local name = arg and arg:match("^%s*(%S+)")
	local f = name and _G[name]
	if not f then ns.Print("frame non trovato") return end
	local out = {}
	local function walk(fr, path, d)
		if d > 10 then return end
		if fr.layoutType then out[#out + 1] = path .. " layoutType=" .. tostring(fr.layoutType) end
		for _, r in ipairs({ fr:GetRegions() }) do
			if r:GetObjectType() == "Texture" then
				local at = r.GetAtlas and r:GetAtlas()
				local file = r.GetTexture and r:GetTexture()
				local w, h = r:GetSize()
				local l, t2, _, _, _, _, rr, b = r:GetTexCoord()
				local pts = {}
				for i = 1, r:GetNumPoints() do
					local p, rel, rp, x, y = r:GetPoint(i)
					pts[#pts + 1] = string.format("%s>%s:%s(%.1f,%.1f)", tostring(p), tostring(rel == fr and "parent" or (rel and rel.GetDebugName and rel:GetDebugName()) or rel), tostring(rp), x or 0, y or 0)
				end
				out[#out + 1] = string.format("%s [%s] %s atlas=%s file=%s size=%dx%d tc=%.3f,%.3f,%.3f,%.3f shown=%s pts=%s",
					path, tostring(r:GetDrawLayer()), tostring(r.GetDebugName and r:GetDebugName() or ""), tostring(at), tostring(file),
					w or 0, h or 0, l or 0, t2 or 0, rr or 0, b or 0, tostring(r:IsShown()), table.concat(pts, " "))
			end
		end
		for i, c in ipairs({ fr:GetChildren() }) do walk(c, path .. "/" .. (c:GetName() or tostring(i)), d + 1) end
	end
	walk(f, name, 1)
	ns.db.dump = out
	ns.Print(#out .. " righe salvate: /reload per scriverle su disco.")
end)

ns.Command("atlanti", "elenca gli atlas visibili in un frame (per lo stile)", function(arg)
	local f = arg and _G[arg:match("^%s*(%S+)") or ""]
	if arg == "mouse" or arg == "" then
		local foci = GetMouseFoci and GetMouseFoci()
		f = foci and foci[1]
		while f and f:GetParent() and f:GetParent() ~= UIParent do f = f:GetParent() end
	end
	if not f then ns.Print("frame non trovato") return end
	local seen, list = {}, {}
	local function walk(fr, d)
		if d > 14 then return end
		for _, r in ipairs({ fr:GetRegions() }) do
			if r:GetObjectType() == "Texture" and r:IsVisible() and r:GetAlpha() > 0 then
				local at = r.GetAtlas and r:GetAtlas()
				if type(at) == "string" and at ~= "" and not seen[at] then seen[at] = true list[#list + 1] = at end
			end
		end
		for _, c in ipairs({ fr:GetChildren() }) do walk(c, d + 1) end
	end
	walk(f, 1)
	ns.Print((f:GetName() or "?") .. ": " .. table.concat(list, ", "))
end)
