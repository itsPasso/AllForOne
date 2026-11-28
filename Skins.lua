--------------------------------------------------------------------------------
-- All For One: stile del resto dell'interfaccia
--   minimappa quadrata, chat, tooltip, buff, cornice della mappa, menu e borse.
--   Cambia solo l'aspetto delle parti di Blizzard (colori, cornici, font):
--   non sposta niente di protetto e non tocca cosa fanno i pulsanti.
--   Ogni parte si spegne da /afo opzioni. /afo stile dice cosa ha trovato.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Skins = {}
ns.Skins = Skins

local report = {}   -- [nome parte] = "ok" | motivo
local done = {}

local function hide(region)
	if region and region.SetAlpha then region:SetAlpha(0) end
end

-- Un frame che resta nascosto anche se il gioco prova a rimostrarlo.
local function keepHidden(frame)
	if not frame or not frame.Hide then return end
	frame:Hide()
	if not frame.rottaHidden then
		frame.rottaHidden = true
		frame:HookScript("OnShow", function(self) self:Hide() end)
	end
end

-- Pannello del tema dietro un frame di Blizzard.
local function backdrop(target, inset)
	if not target or target.rottaBackdrop then return end
	inset = inset or 0
	local bd = CreateFrame("Frame", nil, target)
	bd:SetPoint("TOPLEFT", -inset, inset)
	bd:SetPoint("BOTTOMRIGHT", inset, -inset)
	bd:SetFrameLevel(math.max(target:GetFrameLevel() - 1, 0))
	Theme.Panel(bd)
	target.rottaBackdrop = bd
	return bd
end

-- Bordo nero sottile sopra un'icona.
local function iconBorder(parent, icon)
	local f = CreateFrame("Frame", nil, parent)
	f:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
	f:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
	f:SetFrameLevel(parent:GetFrameLevel() + 2)
	local function edge(p1, p2, w, h)
		local t = f:CreateTexture(nil, "OVERLAY")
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
	return f
end

local function font(fs, size, outline)
	if fs and fs.SetFont then
		local _, current = fs:GetFont()
		fs:SetFont(Theme.font, size or current or 12, outline or "")
		if outline then fs:SetShadowOffset(0, 0) else fs:SetShadowOffset(1, -1) end
	end
end

--------------------------------------------------------------------------------
-- Minimappa quadrata
--------------------------------------------------------------------------------

-- Convenzione usata da molti add-on (e dalla libreria dei segnalini) per
-- sapere che forma ha la minimappa.
function GetMinimapShape()
	if ns.db and ns.db.skins.minimap then return "SQUARE" end
	return "ROUND"
end

-- Coordinate doppie sotto la minimappa: Forever ne mostra già una e altri
-- add-on (o una vecchia versione) possono aggiungerne un'altra uguale.
-- Teniamo solo la prima scritta che sembra "12.3, 45.6" e togliamo l'ombra
-- che con il font nuovo la faceva sembrare sdoppiata.
local function scanCoords(frame, found, depth)
	if depth > 5 or not frame or not frame.GetRegions then return end
	for _, r in ipairs({ frame:GetRegions() }) do
		if r:GetObjectType() == "FontString" and r:IsShown() then
			local ok, t = pcall(r.GetText, r)
			if ok and type(t) == "string" and not Safe.IsSecret(t) and t:match("^%s*%d+[%.,]%d+%s*,%s*%d+[%.,]%d+%s*$") then
				found[#found + 1] = r
			end
		end
	end
	for _, c in ipairs({ frame:GetChildren() }) do scanCoords(c, found, depth + 1) end
end

local function dedupeCoords()
	local found = {}
	scanCoords(MinimapCluster, found, 1)
	if MinimapCluster ~= nil and Minimap and Minimap:GetParent() ~= MinimapCluster then scanCoords(Minimap, found, 1) end
	for i, fs in ipairs(found) do
		if i == 1 then
			fs:SetShadowOffset(0, 0)
			pcall(fs.SetFont, fs, Theme.fontBold, 12, "OUTLINE")
		else
			fs:SetAlpha(0)
		end
	end
end

local function skinMinimap()
	if not Minimap then return "minimappa non trovata" end
	Minimap:SetMaskTexture(Theme.white)
	for _, get in ipairs({
		function() return MinimapCompassTexture end,
		function() return MinimapBorder end,
		function() return MinimapBorderTop end,
		function() return MinimapBackdrop end,
		function() return MinimapNorthTag end,
		function() return MinimapCluster.BorderTop end,
	}) do
		local ok, region = pcall(get)
		if ok then hide(region) end
	end
	for _, get in ipairs({
		function() return Minimap.ZoomIn end, function() return Minimap.ZoomOut end,
		function() return MinimapZoomIn end, function() return MinimapZoomOut end,
	}) do
		local ok, button = pcall(get)
		if ok then keepHidden(button) end
	end

	backdrop(Minimap, 2)

	-- Rotella del mouse per lo zoom, al posto dei pulsanti + e -.
	Minimap:EnableMouseWheel(true)
	Minimap:SetScript("OnMouseWheel", function(self, delta)
		local zoom = self:GetZoom() + (delta > 0 and 1 or -1)
		zoom = math.max(0, math.min(self:GetZoomLevels() - 1, zoom))
		self:SetZoom(zoom)
	end)

	-- Nome della zona e orologio più leggibili.
	local zoneText = MinimapZoneText or (MinimapCluster.ZoneTextButton and MinimapCluster.ZoneTextButton.Text)
	font(zoneText, 12)
	if TimeManagerClockTicker then font(TimeManagerClockTicker, 12) end
	local n = 0
	C_Timer.NewTicker(2, function()
		n = n + 1
		pcall(dedupeCoords)
	end, 15)
	return "ok"
end

--------------------------------------------------------------------------------
-- Chat
--------------------------------------------------------------------------------

local function skinChatFrame(i)
	local cf = _G["ChatFrame" .. i]
	if not cf or cf.rottaSkinned then return end
	cf.rottaSkinned = true
	local name = cf:GetName()

	-- Dimensione fissa e leggibile (la sceglie /afo opzioni), non quella
	-- ereditata: con il font nuovo il testo risultava enorme.
	cf:SetFont(Theme.font, ns.db.chat.fontSize or 13, "")
	cf:SetShadowOffset(1, -1)
	cf:SetShadowColor(0, 0, 0, 0.9)

	keepHidden(_G[name .. "ButtonFrame"])

	local tab = _G[name .. "Tab"]
	if tab then
		for _, region in ipairs({ tab:GetRegions() }) do
			if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
		end
		font(tab.Text or _G[name .. "TabText"], 11)
	end

	local eb = _G[name .. "EditBox"]
	if eb then
		for _, key in ipairs({ "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }) do
			hide(eb[key] or _G[eb:GetName() .. key])
		end
		backdrop(eb, -3)
	end
end

-- Sfondo leggero dietro la chat principale, così si legge sul terreno.
local function chatBackground()
	local cf = ChatFrame1
	if cf.afoBg then return end
	local bg = CreateFrame("Frame", nil, cf)
	bg:SetPoint("TOPLEFT", -6, 6)
	bg:SetPoint("BOTTOMRIGHT", 6, -6)
	bg:SetFrameLevel(math.max(cf:GetFrameLevel() - 1, 0))
	local t = bg:CreateTexture(nil, "BACKGROUND")
	t:SetTexture(Theme.white)
	t:SetVertexColor(0.03, 0.035, 0.045, 0.45)
	t:SetAllPoints()
	cf.afoBg = bg
end

-- Se la chat è minuscola le diamo una dimensione comoda, una volta sola.
local function chatSize()
	local cf = ChatFrame1
	if ns.db.chat.sized then return end
	local w, h = cf:GetWidth(), cf:GetHeight()
	if not Safe.Numbers(w, h) then return end
	ns.db.chat.sized = true
	if w < 380 or h < 150 then
		cf:SetSize(math.max(w, 440), math.max(h, 190))
		if FCF_SavePositionAndDimensions then pcall(FCF_SavePositionAndDimensions, cf) end
	end
end

function Skins.SetChatFontSize(size)
	ns.db.chat.fontSize = size
	for i = 1, 20 do
		local cf = _G["ChatFrame" .. i]
		if cf and cf.SetFont then cf:SetFont(Theme.font, size, "") end
	end
end

local function skinChat()
	if not ChatFrame1 then return "chat non trovata" end
	for i = 1, (NUM_CHAT_WINDOWS or 10) do pcall(skinChatFrame, i) end
	pcall(chatBackground)
	pcall(chatSize)
	-- Finestre di chat aperte dopo (sussurri in finestra separata).
	if FCF_OpenTemporaryWindow then
		hooksecurefunc("FCF_OpenTemporaryWindow", function()
			for i = 1, 20 do pcall(skinChatFrame, i) end
		end)
	end
	return "ok"
end

--------------------------------------------------------------------------------
-- Tooltip
--------------------------------------------------------------------------------

local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
	"EmbeddedItemTooltip", "WorldMapTooltip" }

local function styleTooltip(tip)
	if not (tip and ns.db.skins.tooltip) then return end
	local nine = tip.NineSlice
	if nine and nine.SetCenterColor then
		local c = Theme.colors.bg
		nine:SetCenterColor(c[1], c[2], c[3], 0.95)
		nine:SetBorderColor(0, 0, 0, 1)
	end
end

-- Solo la cornice, nel modo sicuro. Niente agganci dentro la creazione del
-- tooltip (colore del nome, barra della vita): su Forever "sporcavano" il
-- tooltip e la sua barra della vita andava in errore sui valori protetti.
local function skinTooltips()
	if not GameTooltip then return "tooltip non trovati" end
	for _, name in ipairs(TOOLTIPS) do
		local tip = _G[name]
		if tip then pcall(styleTooltip, tip) end
	end
	if SharedTooltip_SetBackdropStyle then
		hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tip) pcall(styleTooltip, tip) end)
	end
	return "ok"
end

--------------------------------------------------------------------------------
-- Buff e debuff in alto a destra
--------------------------------------------------------------------------------

local function skinAura(button)
	if not button or button.rottaSkinned then return end
	local icon = button.Icon or button.icon
	if not icon then return end
	button.rottaSkinned = true
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- Stessa forma di spell e oggetti: angoli arrotondati e anello chiaro.
	local layer = CreateFrame("Frame", nil, button)
	layer:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
	layer:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
	layer:SetFrameLevel(button:GetFrameLevel() + 2)
	local ov = layer:CreateTexture(nil, "OVERLAY")
	local hex = Theme.UseHex()
	ov:SetTexture(Theme.media .. (hex and "HexRing.tga" or "IconOverlay.tga"))
	if hex and button.CreateMaskTexture then
		local m = button:CreateMaskTexture()
		m:SetTexture(Theme.media .. "HexMask.tga")
		m:SetAllPoints(layer)
		pcall(icon.AddMaskTexture, icon, m)
	end
	ov:SetAllPoints()
	local n = Theme.iconNeutral
	ov:SetVertexColor(n[1], n[2], n[3], 1)
	if button.DebuffBorder then button.DebuffBorder:SetAlpha(0) end
	if button.Border and button.Border.SetAlpha then button.Border:SetAlpha(0) end
	font(button.Duration or button.duration, 10, "OUTLINE")
	font(button.Count or button.count, 11, "OUTLINE")
end

local function skinAuraContainer(frame)
	if not frame then return end
	for _, list in ipairs({ frame.auraFrames, frame.AuraContainer and { frame.AuraContainer:GetChildren() } }) do
		if type(list) == "table" then
			for _, button in pairs(list) do pcall(skinAura, button) end
		end
	end
end

local function skinBuffs()
	if not (BuffFrame or DebuffFrame) then return "buff non trovati" end
	local function all()
		skinAuraContainer(BuffFrame)
		skinAuraContainer(DebuffFrame)
	end
	all()
	for _, f in ipairs({ BuffFrame, DebuffFrame }) do
		if f and f.UpdateAuraButtons then hooksecurefunc(f, "UpdateAuraButtons", all) end
		if f and f.Update then hooksecurefunc(f, "Update", all) end
	end
	return "ok"
end

--------------------------------------------------------------------------------
-- Cornice della mappa grande
--------------------------------------------------------------------------------

local function skinWorldMap()
	local wm = WorldMapFrame
	if not wm then return "mappa non trovata" end
	local border = wm.BorderFrame
	if border then
		hide(border.NineSlice)
		hide(border.Bg)
		hide(border.TopTileStreaks)
		hide(border.TitleBg)
		hide(border.PortraitContainer)
		hide(border.portrait)
		if border.TitleContainer and border.TitleContainer.TitleText then
			font(border.TitleContainer.TitleText, 13)
		end
	end
	if wm.NavBar then
		hide(wm.NavBar.overlay)
		hide(wm.NavBar.InsetBorderBottom)
		hide(wm.NavBar.InsetBorderRight)
	end
	backdrop(wm, 0)
	local qm = QuestMapFrame
	if qm then
		hide(qm.Background)
		if qm.DetailsFrame then hide(qm.DetailsFrame.BackFrame) end
	end
	return "ok"
end

--------------------------------------------------------------------------------
-- Avvio
--------------------------------------------------------------------------------

local PARTS = {
	{ key = "minimap", label = "Minimappa quadrata", fn = skinMinimap },
	{ key = "chat", label = "Chat", fn = skinChat },
	{ key = "tooltip", label = "Tooltip", fn = skinTooltips },
	{ key = "buffs", label = "Buff e debuff", fn = skinBuffs },
	{ key = "worldmap", label = "Cornice della mappa grande", fn = skinWorldMap },
}

local function apply(part)
	if done[part.key] or not ns.db.skins[part.key] then return end
	if InCombatLockdown() then
		ns.AfterCombat(function() apply(part) end)
		return
	end
	local ok, result = pcall(part.fn)
	if ok then
		report[part.key] = result
		if result == "ok" then done[part.key] = true end
	else
		report[part.key] = "errore: " .. tostring(result)
		geterrorhandler()(result)
	end
end

function Skins.ApplyAll()
	for _, part in ipairs(PARTS) do apply(part) end
end

ns.OnLogin(function() C_Timer.After(1.5, Skins.ApplyAll) end)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, Skins.ApplyAll) end)
-- La mappa e alcuni pannelli vengono creati solo quando li apri.
ns.On("ADDON_LOADED", function() C_Timer.After(0.5, Skins.ApplyAll) end)

ns.Command("stile", "dice quali parti dell'interfaccia ha ristilizzato", function()
	ns.Print("stato dello stile:")
	for _, part in ipairs(PARTS) do
		local state = ns.db.skins[part.key] and (report[part.key] or "in attesa") or "spento"
		print("  " .. part.label .. ": " .. state)
	end
end)

local note = "Per tornare all'aspetto di Blizzard serve /reload."
for _, part in ipairs(PARTS) do
	ns.Toggle("Stile interfaccia", part.label, "skins", part.key, function(v)
		if v then apply(part) else ns.Print(note) end
	end, note)
end

ns.Command("chat", "<10-18>  grandezza del testo della chat", function(rest)
	local n = tonumber(rest or "")
	if not n or n < 10 or n > 18 then
		ns.Print("uso: /afo chat 13  (attuale: " .. (ns.db.chat.fontSize or 13) .. ")")
		return
	end
	Skins.SetChatFontSize(n)
	ns.Print("testo della chat a " .. n .. ".")
end)
