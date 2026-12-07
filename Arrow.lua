--------------------------------------------------------------------------------
-- All For One: freccia GPS
--   Una freccia a schermo che ruota verso l'obiettivo. Verde quando sei
--   nella direzione giusta, gialla di lato, rossa quando ce l'hai alle spalle.
--   Sotto: nome dell'obiettivo, distanza e tempo stimato di arrivo.
--   Trascinala per spostarla (se sbloccata), tasto destro per spegnerla.
--------------------------------------------------------------------------------

local _, ns = ...
local Nav, Theme = ns.Nav, ns.Theme

local Arrow = {}
ns.Arrow = Arrow

local abs, pi, floor = math.abs, math.pi, math.floor
local UPDATE_INTERVAL = 0.05

local frame

--------------------------------------------------------------------------------
-- Colore in base a quanto sei girato rispetto all'obiettivo
--------------------------------------------------------------------------------

local function headingColor(angle)
	local off = abs(angle) / pi -- 0 davanti, 1 dietro
	if off < 0.5 then
		local t = off / 0.5
		return 0.35 + 0.65 * t, 0.95, 0.45 - 0.25 * t
	end
	local t = (off - 0.5) / 0.5
	return 1, 0.95 - 0.65 * t, 0.2
end

--------------------------------------------------------------------------------
-- Costruzione del frame
--------------------------------------------------------------------------------

local function savePosition()
	ns.db.arrow.point = ns.SavePoint(frame)
end

local function build()
	frame = CreateFrame("Frame", "AFOArrowFrame", UIParent)
	frame:SetSize(96, 96)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScale(ns.db.arrow.scale or 1)
	ns.RestorePoint(frame, ns.db.arrow.point, { "CENTER", UIParent, "CENTER", 0, 180 })

	frame:SetScript("OnDragStart", function(self)
		if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition()
	end)
	frame:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" then Nav.Clear() end
	end)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine("All For One", 1, 1, 1)
		GameTooltip:AddLine("Tasto destro: spegni la freccia", 0.8, 0.8, 0.8)
		GameTooltip:AddLine(ns.db.locked and "Shift + trascina: sposta" or "Trascina: sposta", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

	local arrow = frame:CreateTexture(nil, "ARTWORK", nil, 2)
	-- Base esagonale come i ritratti: piastra scura sfumata, bordo viola,
	-- alone del colore della direzione sotto la freccia.
	local acc = Theme.colors.accent
	-- Solo la freccia con un alone morbido sotto (niente esagono).
	local glow = frame:CreateTexture(nil, "ARTWORK", nil, 0)
	glow:SetTexture(ns.mediaPath .. "Ring.tga")
	glow:SetBlendMode("ADD")
	glow:SetSize(78, 78)
	glow:SetPoint("CENTER")
	glow:SetAlpha(0.35)
	frame.glow = glow

	-- TGA: il formato che il client carica sempre. Se per qualsiasi motivo
	-- non si carica, usiamo la freccia della minimappa di Blizzard.
	if arrow:SetTexture(ns.mediaPath .. "Arrow.tga") == false then
		arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
	end
	arrow:SetSize(62, 62)
	arrow:SetPoint("CENTER", 0, 2)
	frame.arrow = arrow

	-- Arrivato: esagono verde che pulsa.
	local ring = frame:CreateTexture(nil, "ARTWORK", nil, 3)
	ring:SetTexture(ns.mediaPath .. "HexRing.tga")
	ring:SetSize(70, 70)
	ring:SetPoint("CENTER")
	ring:SetVertexColor(0.4, 0.95, 0.5)
	ring:Hide()
	frame.ring = ring

	local pulse = ring:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local a = pulse:CreateAnimation("Alpha")
	a:SetFromAlpha(1)
	a:SetToAlpha(0.35)
	a:SetDuration(0.6)
	frame.pulse = pulse

	-- Pannello squadrato sotto la freccia con obiettivo, dettagli, distanza.
	local card = CreateFrame("Frame", nil, frame)
	-- Tema oro: la cornice di metallo è spessa, serve più aria dentro.
	local oro = Theme.style == "oro"
	local padTop, textW = oro and 14 or 7, oro and 214 or 236
	card:SetPoint("TOP", frame, "BOTTOM", 0, oro and -2 or 2)
	card:SetSize(250, oro and 74 or 54)
	card:SetFrameLevel(frame:GetFrameLevel())
	Theme.Panel(card)
	local line = card:CreateTexture(nil, "BORDER", nil, 2)
	line:SetColorTexture(acc[1], acc[2], acc[3], 0.7)
	line:SetPoint("TOPLEFT", 1, -1)
	line:SetPoint("TOPRIGHT", -1, -1)
	line:SetHeight(2)
	if Theme.style == "oro" then line:Hide() end
	frame.card = card

	local title = Theme.Text(card, 13, Theme.colors.text)
	Theme.SetFont(title, 14, "", true)
	title:SetPoint("TOP", card, "TOP", 0, -padTop)
	title:SetJustifyH("CENTER")
	title:SetWidth(textW)
	title:SetWordWrap(false)
	frame.title = title

	local subtitle = Theme.Text(card, 11, Theme.colors.muted)
	subtitle:SetPoint("TOP", title, "BOTTOM", 0, -2)
	subtitle:SetJustifyH("CENTER")
	subtitle:SetWidth(textW)
	subtitle:SetWordWrap(false)
	frame.subtitle = subtitle

	local info = Theme.Text(card, 12, Theme.colors.header)
	Theme.SetFont(info, 13, "", true)
	info:SetTextColor(acc[1] * 1.2, acc[2] * 1.2, math.min(1, acc[3] * 1.1))
	info:SetPoint("TOP", subtitle, "BOTTOM", 0, -3)
	info:SetJustifyH("CENTER")
	frame.info = info

	frame:Hide()
end

--------------------------------------------------------------------------------
-- Aggiornamento
--------------------------------------------------------------------------------

-- Stima del tempo di arrivo: misura quanto si accorcia la distanza al secondo.
local lastDistance, lastTime, approachSpeed

local function resetEta()
	lastDistance, lastTime, approachSpeed = nil, nil, nil
end

local function updateEta(distance)
	local now = GetTime()
	if lastDistance and lastTime then
		local dt = now - lastTime
		if dt >= 0.5 then
			local speed = (lastDistance - distance) / dt
			approachSpeed = approachSpeed and (approachSpeed * 0.7 + speed * 0.3) or speed
			lastDistance, lastTime = distance, now
		end
	else
		lastDistance, lastTime = distance, now
	end
	if approachSpeed and approachSpeed > 1 then
		return distance / approachSpeed
	end
end

local function showArrived(arrived)
	if arrived then
		frame.arrow:Hide()
		if not frame.ring:IsShown() then
			frame.ring:Show()
			frame.pulse:Play()
		end
	else
		frame.ring:Hide()
		frame.pulse:Stop()
		frame.arrow:Show()
	end
end

local elapsedSince = 0

local function onUpdate(_, elapsed)
	elapsedSince = elapsedSince + elapsed
	if elapsedSince < UPDATE_INTERVAL then return end
	elapsedSince = 0

	local t = Nav.target
	if not t then
		if ns.db.locked then frame:Hide() end
		return
	end

	local status, distance, angle = Nav.Solve()

	if status == "ok" then
		local arriveYards = ns.db.arrow.arriveYards or 10
		if distance <= arriveYards then
			showArrived(true)
			frame.info:SetText("Sei arrivato")
			if not t.arrived then
				t.arrived = true
				ns.Fire("NAV_ARRIVED", t)
			end
		else
			if t.arrived and distance > arriveYards * 2 then t.arrived = false end
			showArrived(false)
			frame.arrow:SetRotation(angle)
			local r, g, b = headingColor(angle)
			frame.arrow:SetVertexColor(r, g, b)
			frame.glow:SetVertexColor(r, g, b)
			local eta = Theme.Duration(updateEta(distance))
			frame.info:SetText(eta and (Theme.Distance(distance) .. "  ·  " .. eta) or Theme.Distance(distance))
		end
	else
		showArrived(false)
		frame.arrow:SetRotation(0)
		frame.arrow:SetVertexColor(0.5, 0.5, 0.5)
		if status == "continent" then
			frame.info:SetText("Si trova in un altro continente")
		else
			frame.info:SetText(distance and Theme.Distance(distance) or "Posizione non disponibile qui")
		end
	end
end

local function refreshText()
	local t = Nav.target
	if not (frame and t) then return end
	local title = t.title or ""
	if t.questID and ns.Tracker then title = ns.Tracker.Title(t.questID, title) end
	frame.title:SetText(title)
	frame.subtitle:SetText(t.subtitle or "")
end

ns.OnInit(function()
	build()
	frame:SetScript("OnUpdate", onUpdate)
	ns.RegisterMover(frame, "Freccia GPS")
end)

-- Sbloccato: la freccia resta visibile anche senza obiettivo, per spostarla.
ns.Listen("LOCK_CHANGED", function(locked)
	if not frame then return end
	if not locked and not Nav.target then
		showArrived(false)
		frame.arrow:SetRotation(0)
		frame.arrow:SetVertexColor(0.5, 0.5, 0.5)
		frame.title:SetText("Freccia GPS")
		frame.subtitle:SetText("")
		frame.info:SetText("trascinala dove vuoi")
		frame:Show()
	elseif locked and not Nav.target then
		frame:Hide()
	end
end)

ns.Listen("NAV_CHANGED", function(target)
	if not frame then return end
	resetEta()
	if target then
		refreshText()
		frame:Show()
	else
		frame:Hide()
	end
end)

ns.Listen("POSITIONS_RESET", function()
	if frame then ns.RestorePoint(frame, nil, { "CENTER", UIParent, "CENTER", 0, 180 }) end
end)

-- Il testo può cambiare senza cambiare punto (es. obiettivo aggiornato).
function Arrow.Refresh() refreshText() end

ns.Command("scale", "<0.5-2>  grandezza della freccia", function(rest)
	local s = tonumber(((rest or ""):gsub(",", ".")))
	if not s or s < 0.5 or s > 2 then
		ns.Print("uso: /afo scale 1.2")
		return
	end
	ns.db.arrow.scale = s
	if frame then frame:SetScale(s) end
end)
