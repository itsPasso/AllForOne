--------------------------------------------------------------------------------
-- All For One: barra dell'esperienza
--   Una barra piatta ben visibile con il testo sopra: livello, XP attuale,
--   percentuale, riposo e quanto manca. Il riposo si vede come una seconda
--   barra più chiara. Al livello massimo mostra la reputazione che segui.
--   Sostituisce la barra blu di Blizzard in basso (che resta disponibile
--   spegnendo l'opzione). Shift + trascina per spostarla.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local XP = {}
ns.XPBar = XP

local frame

local BLIZZARD = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer", "StatusTrackingBarManager" }

local function hideBlizzard()
	if not ns.db.xp.enabled then return end
	for _, name in ipairs(BLIZZARD) do
		local f = _G[name]
		if f and f.SetAlpha then
			f:SetAlpha(0)
			if not f.afoAlphaHook then
				f.afoAlphaHook = true
				hooksecurefunc(f, "SetAlpha", function(self, a)
					if ns.db.xp.enabled and a ~= 0 then self:SetAlpha(0) end
				end)
			end
			if not (InCombatLockdown() and f:IsProtected()) then pcall(f.EnableMouse, f, false) end
		end
	end
end

local function shortNumber(n)
	if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
	if n >= 10000 then return string.format("%.1fk", n / 1000) end
	return tostring(n)
end

local function watchedReputation()
	if C_Reputation and C_Reputation.GetWatchedFactionData then
		local d = Safe.Call(C_Reputation.GetWatchedFactionData)
		if type(d) == "table" and d.name then
			return d.name, d.currentStandingThreshold or 0, d.nextReactionThreshold or 1, d.currentStanding or 0, d.reaction
		end
	end
	if GetWatchedFactionInfo then
		local name, reaction, minV, maxV, value = Safe.Call(GetWatchedFactionInfo)
		if name then return name, minV, maxV, value, reaction end
	end
end

function XP.Update()
	if not frame then return end
	local level = UnitLevel("player") or 1
	local maxLevel = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()) or 60
	local xp, xpMax = Safe.Value(UnitXP("player")), Safe.Value(UnitXPMax("player"))
	local muted = Theme.Hex(Theme.colors.muted)

	if level < maxLevel and xp and xpMax and xpMax > 0 then
		local rested = (GetXPExhaustion and GetXPExhaustion()) or 0
		frame.bar:SetMinMaxValues(0, xpMax)
		frame.bar:SetValue(xp)
		-- Tema oro: il blu della barra XP originale di WoW.
		if Theme.style == "oro" then frame.bar:SetStatusBarColor(0.0, 0.39, 0.88)
		else frame.bar:SetStatusBarColor(0.42, 0.28, 0.78) end
		frame.rested:SetMinMaxValues(0, xpMax)
		frame.rested:SetValue(math.min(xpMax, xp + rested))
		frame.rested:Show()
		local text = string.format("%sLv|r %d   %s / %s   %s%.1f%%|r", muted, level,
			shortNumber(xp), shortNumber(xpMax), "|cffffffff", xp / xpMax * 100)
		if rested > 0 then
			text = text .. string.format("   |cff7fb2ffriposo %.0f%%|r", rested / xpMax * 100)
		end
		text = text .. string.format("   %smancano %s|r", muted, shortNumber(xpMax - xp))
		frame.text:SetText(text)
		frame:Show()
		return
	end

	frame.rested:Hide()
	local name, minV, maxV, value, reaction = watchedReputation()
	if name and Safe.Numbers(minV, maxV, value) and maxV > minV then
		frame.bar:SetMinMaxValues(0, maxV - minV)
		frame.bar:SetValue(value - minV)
		local c = reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
		if c then frame.bar:SetStatusBarColor(c.r, c.g, c.b) else frame.bar:SetStatusBarColor(0.3, 0.8, 0.4) end
		frame.text:SetText(string.format("%s   %s / %s", name, shortNumber(value - minV), shortNumber(maxV - minV)))
		frame:Show()
	else
		frame:Hide()
	end
end

local function build()
	frame = CreateFrame("Frame", "AFOExperienceBar", UIParent)
	-- A tutta larghezza, attaccata al fondo dello schermo, con le info dentro.
	local width = ns.db.xp.fullWidth ~= false and UIParent:GetWidth() or (ns.db.xp.width or 560)
	frame:SetSize(width, 18)
	frame:SetFrameStrata("LOW")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	ns.RestorePoint(frame, ns.db.xp.point, { "BOTTOM", UIParent, "BOTTOM", 0, 0 })
	frame:SetScript("OnDragStart", function(self)
		if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.xp.point = ns.SavePoint(self)
	end)

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture(Theme.white)
	bg:SetVertexColor(0.06, 0.065, 0.08, 0.9)
	bg:SetAllPoints()
	Theme.Border(frame, 0, 0, 0, 1, "OVERLAY")
	Theme.Shadow(frame)

	local rested = CreateFrame("StatusBar", nil, frame)
	rested:SetStatusBarTexture(Theme.white)
	rested:SetStatusBarColor(0.3, 0.55, 1, 0.45)
	rested:SetPoint("TOPLEFT", 1, -1)
	rested:SetPoint("BOTTOMRIGHT", -1, 1)
	frame.rested = rested

	local bar = CreateFrame("StatusBar", nil, frame)
	bar:SetStatusBarTexture(Theme.white)
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("BOTTOMRIGHT", -1, 1)
	bar:SetFrameLevel(rested:GetFrameLevel() + 1)
	frame.bar = bar

	-- Tacche ogni 10%.
	for i = 1, 9 do
		local t = bar:CreateTexture(nil, "OVERLAY")
		t:SetTexture(Theme.white)
		t:SetVertexColor(0, 0, 0, 0.45)
		t:SetWidth(1)
		t:SetPoint("TOP", frame, "TOPLEFT", width * i / 10, -1)
		t:SetPoint("BOTTOM", frame, "BOTTOMLEFT", width * i / 10, 1)
	end

	-- Testo dentro la barra, sempre visibile, sopra le tacche.
	local textLayer = CreateFrame("Frame", nil, frame)
	textLayer:SetAllPoints()
	textLayer:SetFrameLevel(bar:GetFrameLevel() + 2)
	local text = textLayer:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(text, 11, "", true)
	text:SetShadowOffset(1, -1)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetPoint("CENTER", frame, "CENTER", 0, 0)
	text:SetJustifyH("CENTER")
	text:SetWordWrap(false)
	frame.text = text

	ns.RegisterMover(frame, "Barra XP")
	ns.Listen("POSITIONS_RESET", function()
		ns.db.xp.point = nil
		ns.RestorePoint(frame, nil, { "BOTTOM", UIParent, "BOTTOM", 0, 0 })
	end)
	frame:SetShown(ns.db.xp.enabled)
	XP.Update()
end

ns.OnLogin(function()
	if not ns.db.xp.enabled then return end
	build()
	hideBlizzard()
	C_Timer.After(2, hideBlizzard)
end)

for _, e in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }) do
	ns.On(e, function() XP.Update() end)
end

ns.Toggle("Barra XP", "Barra XP di All For One (al posto di quella di Blizzard)", "xp", "enabled", function()
	ns.Print("Serve /reload per applicare.")
end, "Serve /reload.")
