--------------------------------------------------------------------------------
-- All For One: Retail: barre del giocatore e del bersaglio
--   Barre dritte e sottili: vita, potere, risorse della classe, lancio del
--   bersaglio, i tuoi malefici. Più famiglio e bersaglio del bersaglio, piccoli.
--   Vita e potere sono valori segreti: si passano alle barre del gioco senza
--   mai confrontarli o sommarli.
--   I riquadri di Blizzard sostituiti si mettono da parte e tornano spegnendo
--   il modulo. Tutto il resto dell'interfaccia rimane com'è.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local W, HEALTH, POWER = 240, 26, 9
local bars = {}
local pips

local function cfg() return ns.db.frames end
local function has(v) return Safe.IsSecret(v) or v ~= nil end

--------------------------------------------------------------------------------
-- Icone dei benefici e malefici: le disegna il gioco (AuraContainer), perché in
-- combattimento gli add-on non possono leggerle.
--   o = { filter, max, size, point = {...}, corner, right, up, width, tips }
--------------------------------------------------------------------------------

function ns.AuraIcons(parent, o)
	local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
	if not ok or not c then return nil end
	c:SetSize(o.width or o.size, o.size)
	c:SetPoint(unpack(o.point))
	Safe.Run(function()
		local dir = AnchorUtil.FlowDirection
		c:SetFlowLayoutAnchorPoint(o.corner)
		c:SetFlowLayoutGrowthDirection(o.left and dir.Left or dir.Right, o.up and dir.Up or dir.Down)
		if o.width then c:SetFlowLayoutMaximumLineSize(o.width) end
		c:AddAuraGroup("icons", o.filter, {
			maxFrameCount = o.max,
			layout = { elementWidth = o.size, elementHeight = o.size, elementSpacing = 2, lineSpacing = 2 },
			initializeFrame = function(b)
				b:SetSize(o.size, o.size)
				if o.tips then Safe.Call(b.SetMouseClickEnabled, b, false) else Safe.Call(b.EnableMouse, b, false) end
				local edge = b:CreateTexture(nil, "BACKGROUND")
				edge:SetPoint("TOPLEFT", -1, 1)
				edge:SetPoint("BOTTOMRIGHT", 1, -1)
				edge:SetColorTexture(0, 0, 0, 1)
				local icon = b:CreateTexture(nil, "ARTWORK")
				icon:SetAllPoints()
				icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
				local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
				cd:SetAllPoints()
				cd:SetReverse(true)
				cd:SetDrawEdge(false)
				cd:SetHideCountdownNumbers(o.size < 20)
				local top = CreateFrame("Frame", nil, b)
				top:SetAllPoints()
				top:SetFrameLevel(cd:GetFrameLevel() + 1)
				local count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
				count:SetPoint("BOTTOMRIGHT", 1, 0)
				b:SetIcon(icon)
				b:SetDurationCooldown(cd)
				b:SetApplicationCount(count)
			end,
		})
	end)
	return c
end

--------------------------------------------------------------------------------
-- Aggiornamento
--------------------------------------------------------------------------------

-- Il colore della vita: classe per i giocatori, reazione per gli altri.
local function healthColor(unit)
	if Safe.Value(UnitIsPlayer(unit)) then
		if cfg().classColor then
			local _, class = UnitClass(unit)
			return Theme.Class(class)
		end
		return 0.2, 0.72, 0.28
	end
	if Safe.Value(UnitIsTapDenied(unit)) then return 0.5, 0.5, 0.5 end
	if unit == "pet" or unit == "vehicle" then return 0.2, 0.72, 0.28 end
	local r, g, b = UnitSelectionColor(unit)
	if r then return r, g, b end
	return 0.8, 0.2, 0.2
end

local function drawHealth(bar)
	local unit = bar.unit
	local max = UnitHealthMax(unit)
	bar.health:SetMinMaxValues(0, max)
	bar.health:SetValue(UnitHealth(unit))
	if bar.absorb then
		bar.absorb:SetMinMaxValues(0, max)
		bar.absorb:SetValue(UnitGetTotalAbsorbs(unit))
	end
	local text = bar.health.right
	if Safe.Value(UnitIsConnected(unit)) == false then
		text:SetText("Offline")
	elseif Safe.Value(UnitIsDeadOrGhost(unit)) then
		text:SetText(Safe.Value(UnitIsGhost(unit)) and "Fantasma" or "Morto")
	elseif bar.small then
		text:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
	elseif cfg().percent then
		text:SetFormattedText("%s  %.0f%%", ns.Short(UnitHealth(unit)), UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
	else
		text:SetText(ns.Short(UnitHealth(unit)))
	end
end

local function drawPower(bar)
	if not bar.power then return end
	local unit = bar.unit
	local id, token = UnitPowerType(unit)
	bar.power:SetMinMaxValues(0, UnitPowerMax(unit, id))
	bar.power:SetValue(UnitPower(unit, id))
	local c = not Safe.IsSecret(token) and token and PowerBarColor[token]
	if c and c.r then bar.power:SetStatusBarColor(c.r, c.g, c.b) else bar.power:SetStatusBarColor(0.3, 0.45, 0.9) end
	-- Mai "a and b or c" con un valore segreto: sarebbe un confronto.
	if unit ~= "target" then bar.power.right:SetText(ns.Short(UnitPower(unit, id))) end
end

local ELITE = { elite = "+", rareelite = "+ raro", rare = " raro", worldboss = " boss" }

local function drawInfo(bar)
	local unit = bar.unit
	bar.health:SetStatusBarColor(healthColor(unit))
	local name = UnitName(unit)
	local level = not bar.small and Safe.Value(UnitLevel(unit))
	local note = ""
	if level and unit == "target" then
		local c = level > 0 and GetCreatureDifficultyColor(level) or { r = 1, g = 0.2, b = 0.2 }
		note = Theme.Hex({ c.r, c.g, c.b }) .. (level > 0 and level or "??") .. (ELITE[Safe.Value(UnitClassification(unit)) or ""] or "") .. "|r  "
	elseif level and level < (GetMaxLevelForPlayerExpansion() or 0) then
		note = Theme.Hex(Theme.colors.accent) .. level .. "|r  "
	end
	bar.health.left:SetFormattedText("%s%s", note, name)
	if bar.mark then
		local index = GetRaidTargetIndex(unit)
		if has(index) then bar.mark:SetSpriteSheetCell(index, 4, 4) end
		bar.mark:SetShown(has(index))
	end
	if bar.combat then bar.combat:SetShown(Safe.Value(UnitAffectingCombat(unit)) or false) end
end

local function drawAll(bar)
	if not bar:IsShown() or not UnitExists(bar.unit) then return end
	-- Una parte che il gioco nega (es. nemici in arena) non ferma le altre.
	Safe.Call(drawInfo, bar)
	Safe.Call(drawHealth, bar)
	Safe.Call(drawPower, bar)
end

--------------------------------------------------------------------------------
-- Lancio del bersaglio. Grigio: non si può interrompere.
--------------------------------------------------------------------------------

local function drawCast(bar)
	local c, unit = bar.cast, bar.unit
	local name, _, icon, _, _, _, _, locked, _, id = UnitCastingInfo(unit)
	local time, direction = nil, Enum.StatusBarTimerDirection.ElapsedTime
	if id ~= nil then
		time = UnitCastingDuration(unit)
	else
		local empowered
		name, _, icon, _, _, _, locked, _, empowered, _, id = UnitChannelInfo(unit)
		if id == nil then c:Hide() return end
		if empowered then
			time = UnitEmpoweredChannelDuration(unit)
		else
			time, direction = UnitChannelDuration(unit), Enum.StatusBarTimerDirection.RemainingTime
		end
	end
	c:SetTimerDuration(time, Enum.StatusBarInterpolation.Immediate, direction)
	c.left:SetText(name)
	c.icon:SetTexture(icon)
	if has(locked) then
		c:GetStatusBarTexture():SetVertexColorFromBoolean(locked, c.grey, c.gold)
	else
		c:GetStatusBarTexture():SetVertexColor(c.gold:GetRGBA())
	end
	c:Show()
end

local function addCast(bar)
	local c = Theme.Bar(bar)
	c:SetHeight(16)
	c:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 18, -4)
	c:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -4)
	Theme.Edge(c)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(16, 16)
	c.icon:SetPoint("RIGHT", c, "LEFT", -2, 0)
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	c.gold, c.grey = CreateColor(1, 0.7, 0.1, 1), CreateColor(0.55, 0.55, 0.55, 1)
	c:Hide()
	bar.cast = c
	local e = CreateFrame("Frame")
	for _, name in ipairs({ "START", "STOP", "FAILED", "INTERRUPTED", "DELAYED", "CHANNEL_START", "CHANNEL_STOP", "CHANNEL_UPDATE",
		"EMPOWER_START", "EMPOWER_STOP", "EMPOWER_UPDATE", "INTERRUPTIBLE", "NOT_INTERRUPTIBLE" }) do
		e:RegisterUnitEvent("UNIT_SPELLCAST_" .. name, bar.unit)
	end
	e:SetScript("OnEvent", function()
		if not ns.Enabled("frames") or not pcall(drawCast, bar) then c:Hide() end
	end)
end

--------------------------------------------------------------------------------
-- Risorse della classe: punti combo, potere sacro, rune...
--------------------------------------------------------------------------------

local PT = Enum.PowerType
local RESOURCES = {
	ROGUE = { PT.ComboPoints, 1, 0.75, 0.2 }, DRUID = { PT.ComboPoints, 1, 0.75, 0.2, when = function() return UnitPowerType("player") == PT.Energy end },
	PALADIN = { PT.HolyPower, 1, 0.85, 0.35 }, WARLOCK = { PT.SoulShards, 0.6, 0.4, 0.9 }, EVOKER = { PT.Essence, 0.3, 0.8, 0.85 },
	MONK = { PT.Chi, 0.3, 0.9, 0.7, spec = 269 }, MAGE = { PT.ArcaneCharges, 0.45, 0.6, 1, spec = 62 },
	DEATHKNIGHT = { PT.Runes, 0.75, 0.2, 0.25, runes = true },
}

local function specID()
	local index = Safe.Call(C_SpecializationInfo.GetSpecialization)
	return index and (Safe.Call(C_SpecializationInfo.GetSpecializationInfo, index))
end

local function drawPips()
	if not pips then return end
	local _, class = UnitClass("player")
	local r = RESOURCES[class]
	local spec = specID()
	local on = r and ns.Enabled("frames") and cfg().player and (not r.spec or r.spec == spec) and (not r.when or r.when())
	local count = on and (r.runes and 6 or Safe.Value(UnitPowerMax("player", r[1]))) or 0
	pips.charging = false
	for i = 1, math.max(count, #pips) do
		local p = pips[i]
		if i <= count and not p then
			p = Theme.Bar(pips)
			Theme.Edge(p)
			p:SetHeight(7)
			pips[i] = p
		end
		if i > count then
			p:Hide()
		else
			local w = (W - (count - 1) * 3) / count
			p:SetWidth(w)
			p:ClearAllPoints()
			p:SetPoint("BOTTOMLEFT", (i - 1) * (w + 3), 0)
			p:SetStatusBarColor(r[2], r[3], r[4])
			if r.runes then
				local start, length, ready = Safe.Call(GetRuneCooldown, i)
				if not Safe.Numbers(start, length) or ready or length == 0 then
					p:SetMinMaxValues(0, 1)
					p:SetValue(1)
				else
					p:SetMinMaxValues(start, start + length)
					p:SetValue(GetTime())
					pips.charging = true
				end
			elseif spec == 267 then -- Distruzione: i frammenti si riempiono a decimi
				p:SetMinMaxValues((i - 1) * 10, i * 10)
				p:SetValue(UnitPower("player", r[1], true))
			else
				p:SetMinMaxValues(i - 1, i)
				p:SetValue(UnitPower("player", r[1]))
			end
			p:Show()
		end
	end
end

--------------------------------------------------------------------------------
-- Costruzione
--------------------------------------------------------------------------------

local EVENTS = {
	UNIT_HEALTH = drawHealth, UNIT_MAXHEALTH = drawHealth, UNIT_ABSORB_AMOUNT_CHANGED = drawHealth,
	UNIT_POWER_FREQUENT = drawPower, UNIT_MAXPOWER = drawPower, UNIT_DISPLAYPOWER = drawPower,
	UNIT_NAME_UPDATE = drawInfo, UNIT_LEVEL = drawInfo, UNIT_FACTION = drawInfo, UNIT_FLAGS = drawInfo,
	UNIT_CONNECTION = drawAll,
}

local function create(unit, name, small)
	local bar = CreateFrame("Button", name, UIParent, "SecureUnitButtonTemplate")
	bar.unit, bar.small = unit, small
	bar:SetSize(small and 104 or W, small and 20 or HEALTH + POWER + 1)
	bar:SetFrameStrata("LOW")
	bar:SetAttribute("unit", unit)
	bar:SetAttribute("*type1", "target")
	bar:SetAttribute("*type2", "togglemenu")
	bar:RegisterForClicks("AnyUp")
	if unit == "player" then bar:SetAttribute("toggleForVehicle", true) end
	Theme.Edge(bar)
	bar.health = Theme.Bar(bar, small and "GameFontHighlightSmallOutline" or "GameFontHighlightOutline")
	bar.health:SetPoint("TOPLEFT")
	bar.health:SetPoint("TOPRIGHT")
	bar.health:SetHeight(small and 20 or HEALTH)
	if not small then
		-- Scudi: una fascia chiara che parte da dove finisce la vita.
		bar.health:SetClipsChildren(true)
		bar.absorb = CreateFrame("StatusBar", nil, bar.health)
		bar.absorb:SetStatusBarTexture(Theme.barTexture)
		bar.absorb:SetStatusBarColor(0.75, 0.9, 1, 0.45)
		bar.absorb:SetPoint("TOPLEFT", bar.health:GetStatusBarTexture(), "TOPRIGHT")
		bar.absorb:SetPoint("BOTTOMLEFT", bar.health:GetStatusBarTexture(), "BOTTOMRIGHT")
		bar.absorb:SetWidth(W)
		bar.power = Theme.Bar(bar, "GameFontHighlightSmallOutline")
		bar.power:SetPoint("BOTTOMLEFT")
		bar.power:SetPoint("BOTTOMRIGHT")
		bar.power:SetHeight(POWER)
		local top = CreateFrame("Frame", nil, bar)
		top:SetAllPoints()
		top:SetFrameLevel(bar:GetFrameLevel() + 8)
		bar.mark = top:CreateTexture(nil, "OVERLAY")
		bar.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
		bar.mark:SetSize(18, 18)
		bar.mark:SetPoint("CENTER", bar, "TOP", 0, 2)
		bar.combat = top:CreateTexture(nil, "OVERLAY")
		bar.combat:SetAtlas("UI-HUD-UnitFrame-Player-CombatIcon")
		bar.combat:SetSize(14, 14)
		bar.combat:SetPoint("CENTER", bar, unit == "player" and "TOPLEFT" or "TOPRIGHT", 0, 0)
	end
	local hl = bar.health:CreateTexture(nil, "OVERLAY")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	hl:Hide()
	bar:SetScript("OnEnter", function(self)
		hl:Show()
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
		GameTooltip:SetUnit(self.unit)
		GameTooltip:Show()
	end)
	bar:SetScript("OnLeave", function() hl:Hide() GameTooltip:Hide() end)
	bar:HookScript("OnShow", drawAll)

	local e = CreateFrame("Frame")
	function bar.Listen()
		for event in pairs(EVENTS) do e:RegisterUnitEvent(event, bar.unit) end
	end
	bar.Listen()
	e:SetScript("OnEvent", function(_, event)
		if bar:IsShown() then Safe.Call(EVENTS[event], bar) end
	end)
	bars[unit] = bar
	return bar
end

local function build()
	local p = create("player", "RetailBetaPlayer")
	local t = create("target", "RetailBetaTarget")
	local pet = create("pet", "RetailBetaPet", true)
	local tot = create("targettarget", "RetailBetaTargetTarget", true)
	ns.Movable(p, "player", "Giocatore", { "BOTTOMRIGHT", UIParent, "BOTTOM", -150, 270 }).handle(p)
	ns.Movable(t, "target", "Bersaglio", { "BOTTOMLEFT", UIParent, "BOTTOM", 150, 270 }).handle(t)
	pet:SetPoint("TOPRIGHT", p, "TOPLEFT", -8, 0)
	tot:SetPoint("TOPLEFT", t, "TOPRIGHT", 8, 0)
	-- Il bersaglio del bersaglio non manda eventi: si rilegge ogni tanto.
	local wait = 0
	tot:SetScript("OnUpdate", function(self, dt)
		wait = wait + dt
		if wait < 0.25 then return end
		wait = 0
		drawAll(self)
	end)

	addCast(t)
	t.debuffs = ns.AuraIcons(t, { filter = "HARMFUL|PLAYER", max = 8, size = 24, width = W, corner = "BOTTOMLEFT", up = true, tips = true,
		point = { "BOTTOMLEFT", t, "TOPLEFT", 0, 8 } })
	t.buffs = ns.AuraIcons(t, { filter = "HELPFUL", max = 8, size = 18, width = W, corner = "TOPLEFT", tips = true,
		point = { "TOPLEFT", t, "BOTTOMLEFT", 0, -26 } })
	for _, c in pairs({ t.debuffs, t.buffs }) do Safe.Call(c.SetUnit, c, "target") end

	pips = CreateFrame("Frame", nil, p)
	pips:SetSize(W, 7)
	pips:SetPoint("BOTTOMLEFT", p, "TOPLEFT", 0, 5)
	local tick = 0
	pips:SetScript("OnUpdate", function(self, dt)
		if not self.charging then return end
		tick = tick + dt
		if tick > 0.1 then tick = 0 drawPips() end
	end)
	local e = CreateFrame("Frame")
	for _, event in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do e:RegisterUnitEvent(event, "player") end
	e:SetScript("OnEvent", function() Safe.Run(drawPips) end)
end

-- Visibilità: la decide il gioco, così funziona anche in combattimento.
local function watch(bar, on)
	UnregisterUnitWatch(bar)
	if on and not ns.db.locked and not bar.small then bar:Show()
	elseif on then RegisterUnitWatch(bar)
	else bar:Hide() end
end

local function apply()
	ns.AfterCombat(function()
		local on = ns.Enabled("frames")
		local player, target = on and cfg().player, on and cfg().target
		if on and not bars.player then build() end
		ns.HideBlizzard(PlayerFrame, player)
		ns.HideBlizzard(TargetFrame, target)
		if not bars.player then return end
		watch(bars.player, player)
		watch(bars.pet, player)
		watch(bars.target, target)
		watch(bars.targettarget, target)
		for _, bar in pairs(bars) do
			bar:SetScale(cfg().scale)
			drawAll(bar)
		end
		for _, c in pairs({ bars.target.debuffs, bars.target.buffs }) do c:SetShown(cfg().auras) end
		drawPips()
	end)
end

ns.OnLogin(apply)
ns.Listen("LOCK_CHANGED", apply)

ns.On("PLAYER_TARGET_CHANGED", function()
	local t = bars.target
	if not t or not ns.Enabled("frames") then return end
	drawAll(t)
	drawAll(bars.targettarget)
	if not pcall(drawCast, t) then t.cast:Hide() end
	for _, c in pairs({ t.debuffs, t.buffs }) do Safe.Call(c.UpdateAllAuras, c) end
end)

local function all() for _, bar in pairs(bars) do drawAll(bar) end Safe.Run(drawPips) end
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "RAID_TARGET_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UPDATE_SHAPESHIFT_FORM",
	"PLAYER_SPECIALIZATION_CHANGED", "UNIT_PET" }) do ns.On(event, all) end
ns.On("RUNE_POWER_UPDATE", function() drawPips() end)

-- Su un veicolo la barra del giocatore mostra il veicolo.
local function vehicle(_, unit)
	local p = bars.player
	if not p or unit ~= "player" then return end
	p.unit = Safe.Value(UnitHasVehicleUI("player")) and "vehicle" or "player"
	p.Listen()
	drawAll(p)
end
ns.On("UNIT_ENTERED_VEHICLE", vehicle)
ns.On("UNIT_EXITED_VEHICLE", vehicle)

ns.Module({
	key = "frames", where = true, group = "Combattimento", name = "Barre mie e del bersaglio", icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",
	desc = "Vita, potere, risorse della classe e lancio del bersaglio in barre dritte e sottili. Spente, tornano quelle di Blizzard.",
	onChange = apply,
	options = {
		{ type = "check", key = "player", label = "La mia" },
		{ type = "check", key = "target", label = "Quella del bersaglio" },
		{ type = "choice", key = "scale", label = "Grandezza", values = { { 0.85, "Piccola" }, { 1, "Normale" }, { 1.2, "Grande" }, { 1.4, "Molto grande" } } },
		{ type = "check", key = "classColor", label = "Vita col colore della classe" },
		{ type = "check", key = "percent", label = "Anche la percentuale" },
		{ type = "check", key = "auras", label = "Benefici e malefici del bersaglio" },
	},
})
