--------------------------------------------------------------------------------
-- All For One: Retail: freccia GPS
--   Ruota verso la meta: verde davanti, gialla di lato, rossa alle spalle.
--   Sotto: nome, distanza e tempo di arrivo. Tasto destro per spegnerla.
--------------------------------------------------------------------------------

local _, ns = ...
local Nav, Theme = ns.Nav, ns.Theme

local frame
local lastDistance, lastTime, speed

local function headingColor(angle)
	local off = math.abs(angle) / math.pi
	if off < 0.5 then return 0.3 + 1.4 * off, 0.95, 0.35 end
	return 1, 0.95 - 1.3 * (off - 0.5), 0.2
end

-- Secondi all'arrivo, da quanto si accorcia la distanza.
local function eta(distance)
	local now = GetTime()
	if not lastTime then
		lastDistance, lastTime = distance, now
	elseif now - lastTime >= 0.5 then
		local s = (lastDistance - distance) / (now - lastTime)
		speed = speed and speed * 0.7 + s * 0.3 or s
		lastDistance, lastTime = distance, now
	end
	if speed and speed > 1 then return distance / speed end
end

local function paint(r, g, b, angle)
	frame.arrow:SetRotation(angle or 0)
	frame.arrow:SetVertexColor(r, g, b)
	frame.glow:SetVertexColor(r, g, b)
end

local since = 0
local function onUpdate(_, elapsed)
	since = since + elapsed
	if since < 0.04 then return end
	since = 0
	local t = Nav.target
	if not t then return end
	local status, distance, angle = Nav.Solve()
	if status == "ok" then
		local arrive = ns.db.arrow.arriveYards
		if distance <= arrive then
			paint(0.3, 0.95, 0.35)
			frame.info:SetText("Sei arrivato")
			if not t.arrived then
				t.arrived = true
				ns.Fire("NAV_ARRIVED", t)
			end
		else
			if distance > arrive * 2 then t.arrived = false end
			paint(headingColor(angle))
			frame.arrow:SetRotation(angle)
			local time = Theme.Duration(eta(distance))
			frame.info:SetText(Theme.Distance(distance) .. (time and ("  -  " .. time) or ""))
		end
	else
		paint(0.5, 0.5, 0.5)
		frame.info:SetText(status == "continent" and "In un altro continente" or "Posizione non disponibile qui")
	end
end

local function update()
	if not frame then return end
	local t = Nav.target
	if t then
		if frame.key ~= t.key then
			frame.key, lastDistance, lastTime, speed = t.key, nil, nil, nil
		end
		frame.title:SetText(t.title or "")
		frame.subtitle:SetText(t.subtitle or "")
	elseif not ns.db.locked then
		paint(0.6, 0.6, 0.6)
		frame.title:SetText("")
		frame.subtitle:SetText("")
		frame.info:SetText("")
	end
	frame:SetShown(ns.Enabled("arrow") and (t ~= nil or not ns.db.locked))
end

ns.OnInit(function()
	frame = CreateFrame("Frame", "RetailBetaArrow", UIParent)
	frame:SetSize(200, 122)
	frame:SetScale(ns.db.arrow.scale)

	frame.glow = frame:CreateTexture(nil, "BACKGROUND")
	frame.glow:SetTexture(ns.mediaPath .. "Ring.tga")
	frame.glow:SetBlendMode("ADD")
	frame.glow:SetAlpha(0.35)
	frame.glow:SetSize(76, 76)
	frame.glow:SetPoint("TOP", 0, 2)
	frame.arrow = frame:CreateTexture(nil, "ARTWORK")
	frame.arrow:SetTexture(ns.mediaPath .. "Arrow.tga")
	frame.arrow:SetSize(60, 60)
	frame.arrow:SetPoint("CENTER", frame.glow)

	local function line(font, anchor, gap)
		local fs = Theme.Text(frame, font)
		fs:SetPoint("TOP", anchor, "BOTTOM", 0, gap)
		fs:SetWidth(200)
		fs:SetJustifyH("CENTER")
		return fs
	end
	frame.title = line("GameFontNormalOutline", frame.glow, 2)
	frame.info = line("GameFontHighlightOutline", frame.title, -2)
	frame.subtitle = line("GameFontHighlightSmallOutline", frame.info, -2)

	ns.Movable(frame, "arrow", "Freccia GPS", { "TOP", UIParent, "TOP", 0, -150 })
	frame:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then Nav.Clear() end end)
	frame:SetScript("OnEnter", function(self)
		Theme.Tooltip(self, "ANCHOR_BOTTOM", "Freccia GPS", "Tasto destro: spegni", "Shift + trascina: sposta")
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
	frame:SetScript("OnUpdate", onUpdate)
	frame:Hide()
end)

ns.Listen("NAV_CHANGED", update)
ns.Listen("LOCK_CHANGED", update)

ns.Module({
	key = "arrow", where = true, group = "Mondo", name = "Freccia GPS", icon = "Interface\\Icons\\INV_Misc_Map02",
	desc = "Una freccia che ti porta alla missione in evidenza o al segnalino che metti sulla mappa.",
	onChange = function() if frame then frame:SetScale(ns.db.arrow.scale) end update() end,
	options = {
		{ type = "choice", key = "scale", label = "Grandezza", values = { { 0.8, "Piccola" }, { 1, "Normale" }, { 1.25, "Grande" }, { 1.5, "Molto grande" } } },
	},
})

ns.Command("scala", "<0.5-2>  grandezza della freccia", function(rest)
	local s = tonumber(((rest or ""):gsub(",", ".")))
	if not s or s < 0.5 or s > 2 then ns.Print("uso: " .. ns.slash .. " scala 1.2") return end
	ns.db.arrow.scale = s
	frame:SetScale(s)
end)
