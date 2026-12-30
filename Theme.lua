--------------------------------------------------------------------------------
-- All For One: Retail: aspetto
--   Solo grafica e font di Blizzard, così i nostri pannelli sembrano parte di
--   Retail. Tutto passa da qui: per cambiare stile si cambia questo file.
--------------------------------------------------------------------------------

local _, ns = ...

local Theme = {}
ns.Theme = Theme

Theme.colors = {
	accent = { 1, 0.82, 0 },         -- oro di Blizzard
	text = { 1, 1, 1 },
	muted = { 0.62, 0.62, 0.62 },
	done = { 0.25, 0.85, 0.35 },
	world = { 0.45, 0.78, 1 },       -- missioni mondiali
}

function Theme.Hex(c)
	return string.format("|cff%02x%02x%02x", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end

function Theme.Muted(s) return Theme.Hex(Theme.colors.muted) .. s .. "|r" end

-- Verde, giallo o rosso in base a due soglie.
function Theme.Grade(value, good, fair)
	if value >= good then return "|cff40d959" end
	if value >= fair then return "|cffffd100" end
	return "|cffff5555"
end

-- Riquadro leggero (lo stesso dei tooltip di gioco).
function Theme.Panel(name, parent, alpha)
	local f = CreateFrame("Frame", name, parent or UIParent, "TooltipBackdropTemplate")
	if f.SetBackdropColor then
		f:SetBackdropColor(0.04, 0.04, 0.05, alpha or 0.75)
		f:SetBackdropBorderColor(0.55, 0.5, 0.4, 1)
	end
	return f
end

-- Finestra con titolo e X (la cornice di Retail).
function Theme.Window(name, title)
	local f = CreateFrame("Frame", name, UIParent, "DefaultPanelFlatTemplate")
	f.TitleContainer.TitleText:SetText(title)
	f.close = CreateFrame("Button", nil, f, "UIPanelCloseButtonDefaultAnchors")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	return f
end

function Theme.Text(parent, font, color)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	if color then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

function Theme.Button(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

-- Tooltip semplice: prima riga titolo, le altre in grigio chiaro.
function Theme.Tooltip(owner, anchor, title, ...)
	GameTooltip:SetOwner(owner, anchor)
	GameTooltip:AddLine(title, 1, 0.82, 0)
	for i = 1, select("#", ...) do
		local line = select(i, ...)
		if line then GameTooltip:AddLine(line, 0.85, 0.85, 0.85, true) end
	end
	GameTooltip:Show()
end

function Theme.Distance(yards)
	if not yards then return "" end
	if yards >= 1000 then return string.format("%d m", math.floor(yards * 0.09144 + 0.5) * 10) end
	return string.format("%d m", yards * 0.9144 + 0.5)
end

function Theme.Duration(seconds)
	if not seconds or seconds > 5940 then return nil end
	if seconds < 60 then return string.format("%d s", seconds) end
	return string.format("%d min", seconds / 60 + 0.5)
end

-- Barra piatta con fondo scuro e due scritte, a sinistra e a destra.
Theme.barTexture = "UI-HUD-CoolDownManager-Bar"

function Theme.Bar(parent, font)
	local b = CreateFrame("StatusBar", nil, parent)
	b:SetStatusBarTexture(Theme.barTexture)
	b:SetMinMaxValues(0, 1)
	b.back = b:CreateTexture(nil, "BACKGROUND")
	b.back:SetAllPoints()
	b.back:SetColorTexture(0.06, 0.06, 0.07, 0.85)
	b.right = Theme.Text(b, font or "GameFontHighlightSmallOutline")
	b.right:SetPoint("RIGHT", -5, 0)
	b.right:SetJustifyH("RIGHT")
	b.left = Theme.Text(b, font or "GameFontHighlightSmallOutline")
	b.left:SetPoint("LEFT", 5, 0)
	b.left:SetPoint("RIGHT", b.right, "LEFT", -4, 0)
	return b
end

-- Bordo sottile attorno a una barra.
function Theme.Edge(frame)
	local e = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	e:SetPoint("TOPLEFT", -1, 1)
	e:SetPoint("BOTTOMRIGHT", 1, -1)
	e:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	e:SetBackdropBorderColor(0, 0, 0, 0.9)
	return e
end

-- Colore di una classe; grigio se il gioco non la dice.
function Theme.Class(classFile)
	local c = not ns.Safe.IsSecret(classFile) and classFile and RAID_CLASS_COLORS[classFile]
	if c then return c.r, c.g, c.b end
	return 0.6, 0.6, 0.6
end
