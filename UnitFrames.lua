--------------------------------------------------------------------------------
-- All For One: frame delle unità
--   Frame nuovi e piatti per giocatore, bersaglio, bersaglio del bersaglio,
--   focus e famiglio: barra della vita col colore della classe, risorsa,
--   nome, livello, vita in numeri e percentuale, barra di lancio, debuff sul
--   bersaglio.
--
--   Regole di Forever (motore di Midnight) rispettate:
--     * i pulsanti sono "sicuri" (SecureUnitButtonTemplate): click sinistro
--       seleziona, click destro apre il menu, esattamente come quelli di Blizzard;
--     * in combattimento vita e aure possono arrivare "segrete": le passiamo
--       direttamente a barre e testi (permesso) e non facciamo calcoli su di
--       esse. Se un valore non si può mostrare, la riga resta vuota.
--   I frame di Blizzard vengono resi invisibili solo dopo che i nostri sono
--   pronti. Gruppo e raid restano quelli di Blizzard (con i colori di classe).
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local UF = {}
ns.UnitFrames = UF

local floor = math.floor
local frames = {}

--------------------------------------------------------------------------------
-- Valori e colori
--------------------------------------------------------------------------------

local REACTION = {
	[1] = { 0.85, 0.2, 0.2 }, [2] = { 0.85, 0.2, 0.2 }, [3] = { 0.9, 0.45, 0.2 },
	[4] = { 0.95, 0.85, 0.25 },
	[5] = { 0.3, 0.8, 0.35 }, [6] = { 0.3, 0.8, 0.35 }, [7] = { 0.3, 0.8, 0.35 }, [8] = { 0.3, 0.8, 0.35 },
}

local function bool(fn, ...)
	return Safe.Value(Safe.Call(fn, ...)) and true or false
end

-- Un valore c'è? (anche se segreto: su un valore segreto non si possono
-- fare test, quindi lo controlliamo prima).
local function present(v)
	if Safe.IsSecret(v) then return true end
	return v ~= nil and v ~= false
end

local function classColor(unit)
	local _, class = Safe.Call(UnitClass, unit)
	class = Safe.Value(class)
	if not class then return end
	local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
		or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
	if c then return c.r, c.g, c.b end
end

local function healthColor(unit)
	if bool(UnitIsDeadOrGhost, unit) or not bool(UnitIsConnected, unit) then return 0.35, 0.35, 0.38 end
	if UnitIsTapDenied and bool(UnitIsTapDenied, unit) then return 0.5, 0.5, 0.5 end
	local isPlayer = bool(UnitIsPlayer, unit) or unit == "player"
	if isPlayer and ns.db.frames.classHealth then
		local r, g, b = classColor(unit)
		if r then return r, g, b end
	end
	-- Stile del tema: vita rossa per te, il gruppo e gli altri giocatori.
	if isPlayer then
		local c = Theme.colors.health
		return c[1] / 0.72, c[2] / 0.72, c[3] / 0.72
	end
	if unit == "pet" then return 0.45, 0.7, 0.32 end
	local reaction = Safe.Value(Safe.Call(UnitReaction, unit, "player"))
	local c = reaction and REACTION[reaction]
	if c then return c[1], c[2], c[3] end
	return 0.3, 0.8, 0.35
end

local function powerColor(unit)
	local _, token = Safe.Call(UnitPowerType, unit)
	token = Safe.Value(token)
	if token == "MANA" then
		local m = Theme.colors.mana
		return m[1] / 0.85, m[2] / 0.85, m[3] / 0.85
	end
	local c = token and (Theme.power[token] or (PowerBarColor and PowerBarColor[token]))
	if c then
		if c.r then return c.r, c.g, c.b end
		return c[1], c[2], c[3]
	end
	return 0.25, 0.55, 1
end

local function short(v)
	if Safe.IsSecret(v) then
		if AbbreviateLargeNumbers then
			local ok, s = pcall(AbbreviateLargeNumbers, v)
			if ok then return s end
		end
		return v
	end
	if type(v) ~= "number" then return "" end
	if v >= 1e6 then return string.format("%.1fm", v / 1e6) end
	if v >= 1e4 then return string.format("%.1fk", v / 1e3) end
	return tostring(v)
end

-- Testo che può contenere valori segreti: se il gioco non lo accetta, vuoto.
local function setText(fs, value)
	if not pcall(fs.SetText, fs, value) then pcall(fs.SetText, fs, "") end
end

local function setBar(bar, value, max)
	if not pcall(bar.SetMinMaxValues, bar, 0, max or 1) then return end
	pcall(bar.SetValue, bar, value or 0)
end

--------------------------------------------------------------------------------
-- Aggiornamenti
--------------------------------------------------------------------------------

-- Colori più tenui, in linea con il resto dell'interfaccia.
local function soften(amount, r, g, b)
	if not r then return 0.3, 0.3, 0.3 end
	local d = 0.08
	return r * amount + d * (1 - amount), g * amount + d * (1 - amount), b * amount + d * (1 - amount)
end

local function updateHealth(f)
	local unit = f.unit
	local hp, maxhp = Safe.Call(UnitHealth, unit), Safe.Call(UnitHealthMax, unit)
	setBar(f.health, hp, maxhp)
	-- Scia del danno: dietro la vita, la raggiunge con calma. Se curi resta
	-- nascosta sotto la vita; se prendi danno si vede per un attimo.
	if f.health.SetTrail then
		local health = f.health
		C_Timer.After(0.35, function()
			local ease = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
			health:SetTrail(0, maxhp or 1, hp or 0, ease)
		end)
	end
	f.health:SetStatusBarColor(soften(0.72, healthColor(unit)))

	if bool(UnitIsDeadOrGhost, unit) then
		f.healthText:SetText(bool(UnitIsGhost, unit) and "Fantasma" or "Morto")
		return
	end
	if not bool(UnitIsConnected, unit) then
		f.healthText:SetText("Offline")
		return
	end
	if Safe.Numbers(hp, maxhp) then
		if maxhp > 0 then
			local pct = floor(hp / maxhp * 100 + 0.5)
			if f.compact then
				f.healthText:SetText(pct .. "%")
			else
				f.healthText:SetText(short(hp) .. "  " .. Theme.Hex(Theme.colors.muted) .. pct .. "%|r")
			end
		else
			f.healthText:SetText("")
		end
		return
	end
	-- Valori segreti: mostriamo il numero così com'è, senza calcoli.
	if not f.compact then
		setText(f.healthText, short(hp))
	else
		f.healthText:SetText("")
	end
end

local function updatePower(f)
	if not f.power then return end
	local unit = f.unit
	local pw, maxpw = Safe.Call(UnitPower, unit), Safe.Call(UnitPowerMax, unit)
	setBar(f.power, pw, maxpw)
	f.power:SetStatusBarColor(soften(0.85, powerColor(unit)))
	if f.powerText then
		if Safe.Numbers(pw, maxpw) then
			f.powerText:SetText(maxpw > 0 and short(pw) or "")
		else
			setText(f.powerText, short(pw))
		end
	end
end

local CLASSIFICATION = { elite = "Élite", rareelite = "Raro élite", rare = "Raro", worldboss = "Boss" }

local function updateName(f)
	local unit = f.unit
	local name = Safe.Call(UnitName, unit)
	if not present(name) then name = "" end
	setText(f.name, name)
	if f.level then
		local level = Safe.Value(Safe.Call(UnitLevel, unit))
		local text = ""
		if level then
			text = (level < 0) and "??" or tostring(level)
			local c = Safe.Value(Safe.Call(UnitClassification, unit))
			if c and CLASSIFICATION[c] then text = text .. " " .. CLASSIFICATION[c] end
			if level > 0 and unit ~= "player" then
				local col = Theme.QuestLevelColor(level)
				f.level:SetTextColor(col[1], col[2], col[3])
			else
				local m = Theme.colors.muted
				f.level:SetTextColor(m[1], m[2], m[3])
			end
		end
		f.level:SetText(text)
	end
end

local function updateStatus(f)
	if not f.status then return end
	local parts = {}
	if f.unit == "player" then
		if Safe.Value(Safe.Call(UnitAffectingCombat, "player")) then
			parts[#parts + 1] = "|cffff5555Combattimento|r"
		elseif IsResting and Safe.Value(Safe.Call(IsResting)) then
			parts[#parts + 1] = "|cff66ccffRiposo|r"
		end
		if UnitIsGroupLeader and Safe.Value(Safe.Call(UnitIsGroupLeader, "player")) then
			parts[#parts + 1] = "Capo"
		end
	end
	f.status:SetText(table.concat(parts, "  "))
end

--------------------------------------------------------------------------------
-- Debuff sul bersaglio
--------------------------------------------------------------------------------

local MAX_AURAS = 8

local function updateAuras(f)
	if not f.auras then return end
	local getAura = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	local shown = 0
	if getAura then
		for i = 1, 40 do
			if shown >= #f.auras then break end
			local data = Safe.Call(getAura, f.unit, i, "HARMFUL")
			if not data then break end
			shown = shown + 1
			local a = f.auras[shown]
			if not pcall(a.icon.SetTexture, a.icon, data.icon) then a.icon:SetTexture(134400) end
			a.count:SetText("")
			pcall(function()
				if data.applications and data.applications > 1 then a.count:SetText(data.applications) end
			end)
			a.cd:Clear()
			local okDuration = false
			if C_UnitAuras.GetAuraDuration and a.cd.SetCooldownFromDurationObject then
				okDuration = pcall(function()
					a.cd:SetCooldownFromDurationObject(C_UnitAuras.GetAuraDuration(f.unit, data.auraInstanceID))
				end)
			end
			if not okDuration then
				pcall(function()
					if data.duration and data.duration > 0 then
						a.cd:SetCooldown(data.expirationTime - data.duration, data.duration)
					end
				end)
			end
			local mine = false
			pcall(function() mine = data.isFromPlayerOrPlayerPet == true end)
			a:SetAlpha(mine and 1 or 0.75)
			a:Show()
		end
	end
	for i = shown + 1, #f.auras do f.auras[i]:Hide() end
end

--------------------------------------------------------------------------------
-- Barra di lancio
--------------------------------------------------------------------------------

local function castStop(cb)
	cb.casting = nil
	cb.finishToken = nil
	cb:SetScript("OnUpdate", nil)
	cb:Hide()
	if cb.fade then cb.fade:Stop() end
	cb:SetAlpha(1)
end

-- Fine del lancio con effetto: lampo chiaro se riuscito, rosso se
-- interrotto o fallito; poi la barra sparisce.
local function castFinish(cb, ok)
	if not (cb and cb:IsShown()) then return end
	cb:SetScript("OnUpdate", nil)
	if ok then
		local a = Theme.colors.accent
		cb:SetStatusBarColor(a[1] * 1.2, a[2] * 1.2, a[3] * 1.2)
		local mn, mx = cb:GetMinMaxValues()
		pcall(cb.SetValue, cb, mx)
		if cb.flashShape then cb.flashShape.Color(cb.flashShape, 1, 0.92, 1, 1) end
	else
		cb:SetStatusBarColor(0.85, 0.2, 0.2)
		if cb.flashShape then cb.flashShape.Color(cb.flashShape, 1, 0.25, 0.2, 1) end
		if cb.shake then cb.shake:Stop() cb.shake:Play() end
	end
	if cb.flashAnim then cb.flashAnim:Stop() cb.flashAnim:Play() end
	if cb.fade then cb.fade:Stop() cb.fade:Play() end
	local token = {}
	cb.finishToken = token
	C_Timer.After(0.4, function() if cb.finishToken == token then castStop(cb) end end)
end

local function castOnUpdate(cb)
	local now = GetTime() * 1000
	if now >= cb.endMS then castStop(cb) return end
	if cb.channel then
		cb:SetValue(cb.endMS - (now - cb.startMS))
	else
		cb:SetValue(now)
	end
	cb.time:SetText(string.format("%.1f", (cb.endMS - now) / 1000))
end

local function castStart(f, channel)
	local cb = f.castbar
	if not cb then return end
	cb.channel = channel
	local fn = channel and UnitChannelInfo or UnitCastingInfo
	if not fn then return end
	local name, _, texture, startMS, endMS, _, _, notInterruptible = Safe.Call(fn, f.unit)
	if not present(name) then castStop(cb) return end
	setText(cb.text, name)
	if not pcall(cb.icon.SetTexture, cb.icon, texture) then cb.icon:SetTexture(nil) end
	local locked = false
	pcall(function() locked = notInterruptible == true end)
	local ac = Theme.colors.accent
	if locked then cb:SetStatusBarColor(0.6, 0.6, 0.65) else cb:SetStatusBarColor(ac[1], ac[2], ac[3]) end
	if cb.fade then cb.fade:Stop() end
	cb:SetAlpha(1)
	if Safe.Numbers(startMS, endMS) then
		cb.startMS, cb.endMS, cb.channel = startMS, endMS, channel
		cb:SetMinMaxValues(startMS, endMS)
		cb:SetScript("OnUpdate", castOnUpdate)
		cb:Show()
		if cb.intro then cb.intro:Stop() cb.intro:Play() end
		return
	end
	-- Tempi segreti (bersaglio in combattimento): usiamo, se c'è, il timer
	-- fornito dal gioco, altrimenti mostriamo solo nome e icona.
	cb:SetScript("OnUpdate", nil)
	cb.time:SetText("")
	local durationFn = channel and UnitChannelDuration or UnitCastingDuration
	local ok = durationFn and cb.SetTimerDuration and pcall(function()
		cb:SetTimerDuration(durationFn(f.unit))
	end)
	if not ok then setBar(cb, 1, 1) end
	cb:Show()
	if cb.intro then cb.intro:Stop() cb.intro:Play() end
end

local CAST_EVENTS = {
	UNIT_SPELLCAST_START = "start", UNIT_SPELLCAST_DELAYED = "start",
	UNIT_SPELLCAST_CHANNEL_START = "channel", UNIT_SPELLCAST_CHANNEL_UPDATE = "channel",
	UNIT_SPELLCAST_STOP = "stop", UNIT_SPELLCAST_FAILED = "fail", UNIT_SPELLCAST_INTERRUPTED = "fail",
	UNIT_SPELLCAST_CHANNEL_STOP = "chanstop", UNIT_SPELLCAST_SUCCEEDED = "success",
}

--------------------------------------------------------------------------------
-- Costruzione di un frame
--------------------------------------------------------------------------------

-- Ritratto: modello 3D del volto quando l'unità è visibile, altrimenti
-- l'immagine 2D del gioco.
-- Ritratto rotondo: l'immagine 2D del gioco è già tonda; sopra un anello
-- colorato (rosso per i nemici, verde per gli amici, neutro per te).
local function updatePortrait(f)
	local p = f.portrait
	if not p then return end
	if SetPortraitTexture then pcall(SetPortraitTexture, p.tex, f.unit) end
	if p.ring then
		local acc = Theme.colors.accent
		local r, g, b = acc[1], acc[2], acc[3]
		if f.unit ~= "player" and not f.unit:find("^party") then
			local reaction = Safe.Value(Safe.Call(UnitReaction, f.unit, "player"))
			if reaction and reaction <= 3 then r, g, b = 0.75, 0.22, 0.2
			elseif reaction and reaction == 4 then r, g, b = 0.85, 0.7, 0.3
			elseif reaction then r, g, b = 0.45, 0.65, 0.3 end
		end
		p.ring:SetVertexColor(r, g, b, 1)
	end
	if p.level then
		local lvl = Safe.Value(Safe.Call(UnitLevel, f.unit))
		p.level:SetText((lvl and lvl > 0) and lvl or "??")
	end
end

local function fullUpdate(f)
	if not bool(UnitExists, f.unit) then return end
	updatePortrait(f)
	updateName(f)
	updateHealth(f)
	updatePower(f)
	updateStatus(f)
	updateAuras(f)
	if f.castbar then
		if UnitCastingInfo and present((Safe.Call(UnitCastingInfo, f.unit))) then castStart(f, false)
		elseif UnitChannelInfo and present((Safe.Call(UnitChannelInfo, f.unit))) then castStart(f, true)
		else castStop(f.castbar) end
	end
end

local UNIT_EVENTS = {
	UNIT_HEALTH = updateHealth, UNIT_MAXHEALTH = updateHealth, UNIT_CONNECTION = updateHealth,
	UNIT_FACTION = function(f) updateHealth(f) updateName(f) end,
	UNIT_POWER_UPDATE = updatePower, UNIT_MAXPOWER = updatePower, UNIT_DISPLAYPOWER = updatePower,
	UNIT_NAME_UPDATE = updateName, UNIT_LEVEL = updateName, UNIT_CLASSIFICATION_CHANGED = updateName,
	UNIT_AURA = updateAuras,
	UNIT_PORTRAIT_UPDATE = updatePortrait, UNIT_MODEL_CHANGED = updatePortrait,
}

local function onEvent(f, event, unit)
	local handler = UNIT_EVENTS[event]
	if handler then handler(f) return end
	local cast = CAST_EVENTS[event]
	if cast then
		-- Nei canalizzati "riuscito" arriva all'inizio del canale: la barra
		-- resta finché il canale non finisce davvero.
		if cast == "success" and f.castbar and f.castbar.channel and f.castbar:IsShown() then return end
		if cast == "success" or cast == "chanstop" then castFinish(f.castbar, true)
		elseif cast == "fail" then castFinish(f.castbar, false)
		elseif cast == "stop" then
			-- STOP arriva anche dopo SUCCEEDED: lasciamo finire l'effetto.
			if f.castbar and not f.castbar.finishToken then castStop(f.castbar) end
		else
			if f.castbar then f.castbar.finishToken = nil end
			castStart(f, cast == "channel")
		end
		return
	end
	fullUpdate(f)
end

local function savePosition(f)
	ns.db.uf.points[f.key] = ns.SavePoint(f)
end

local function createAuraRow(f, def)
	f.auras = {}
	local side = def and def.auraSide
	local size = side == "right" and math.min(def.height, 22) or 22
	for i = 1, (def and def.maxAuras or MAX_AURAS) do
		local a = CreateFrame("Frame", nil, f)
		a:SetSize(size, size)
		if i == 1 and side == "right" then
			a:SetPoint("LEFT", f, "RIGHT", 4, 0)
		elseif i == 1 then
			a:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -(f.castbar and 26 or 6))
		else
			a:SetPoint("LEFT", f.auras[i - 1], "RIGHT", 3, 0)
		end
		a.icon = a:CreateTexture(nil, "ARTWORK")
		;(Theme.UseHex() and Theme.HexFrame or Theme.IconFrame)(a, a.icon)
		a.cd = CreateFrame("Cooldown", nil, a, "CooldownFrameTemplate")
		a.cd:SetAllPoints()
		a.cd:SetReverse(true)
		a.count = a:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(a.count, 11, "OUTLINE", true)
		a.count:SetPoint("BOTTOMRIGHT", 1, 0)
		a:Hide()
		f.auras[i] = a
	end
end

local function createCastbar(f, leftPad, rightPad)
	local cb = Theme.Bar(f)
	cb:SetHeight(14)
	cb:SetPoint("TOPLEFT", f, "BOTTOMLEFT", (leftPad or 0) + 18, -6)
	cb:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -(rightPad or 0), -6)
	local ac = Theme.colors.accent
	cb:SetStatusBarColor(ac[1], ac[2], ac[3])
	-- Scia di luce dentro la barra, dietro la punta che avanza.
	local sheen = cb:CreateTexture(nil, "OVERLAY", nil, 1)
	sheen:SetColorTexture(1, 1, 1, 1)
	sheen:SetBlendMode("ADD")
	if CreateColor and sheen.SetGradient then
		pcall(sheen.SetGradient, sheen, "HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 0.9, 1, 0.4))
	end
	sheen:SetPoint("TOPRIGHT", cb:GetFillEnd(), "TOPRIGHT", 0, -2)
	sheen:SetPoint("BOTTOMRIGHT", cb:GetFillEnd(), "BOTTOMRIGHT", 0, 2)
	sheen:SetWidth(46)
	cb.sheen = sheen
	-- Punta luminosa alta quanto la barra (non sporge).
	local spark = cb:CreateTexture(nil, "OVERLAY", nil, 2)
	spark:SetTexture(Theme.media .. "Spark.tga")
	spark:SetBlendMode("ADD")
	spark:SetVertexColor(1, 0.95, 1, 0.8)
	spark:SetSize(5, 12)
	spark:SetPoint("CENTER", cb:GetFillEnd(), "RIGHT", -1, 0)
	cb.spark = spark
	-- Lampo con la stessa forma obliqua della barra (fine lancio).
	local fx = CreateFrame("Frame", nil, cb)
	fx:SetAllPoints(cb)
	fx:SetFrameLevel(cb:GetFrameLevel() + 3)
	fx:SetAlpha(0)
	local flash = Theme.BarShape(cb, "OVERLAY", 3, fx)
	for _, tex in pairs({ flash.l, flash.m, flash.r }) do tex:SetBlendMode("ADD") end
	local fg = fx:CreateAnimationGroup()
	local fa1 = fg:CreateAnimation("Alpha")
	fa1:SetFromAlpha(0.85)
	fa1:SetToAlpha(0)
	fa1:SetDuration(0.4)
	fa1:SetSmoothing("OUT")
	fg:SetToFinalAlpha(true)
	cb.flashShape, cb.flashAnim = flash, fg
	-- Scossa breve quando il lancio viene interrotto.
	local shake = cb:CreateAnimationGroup()
	for i, dx in ipairs({ 3, -6, 5, -2 }) do
		local mv = shake:CreateAnimation("Translation")
		mv:SetOffset(dx, 0)
		mv:SetDuration(0.04)
		mv:SetOrder(i)
	end
	cb.shake = shake
	-- Entrata morbida.
	local intro = cb:CreateAnimationGroup()
	local ia = intro:CreateAnimation("Alpha")
	ia:SetFromAlpha(0)
	ia:SetToAlpha(1)
	ia:SetDuration(0.12)
	cb.intro = intro
	-- A fine lancio la barra sfuma via (niente lampi).
	local fade = cb:CreateAnimationGroup()
	local fa = fade:CreateAnimation("Alpha")
	fa:SetFromAlpha(1)
	fa:SetToAlpha(0)
	fa:SetDuration(0.35)
	fade:SetToFinalAlpha(true)
	cb.fade = fade
	cb.icon = cb:CreateTexture(nil, "ARTWORK")
	cb.icon:SetSize(14, 14)
	cb.icon:SetPoint("RIGHT", cb, "LEFT", -4, 0)
	cb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	cb.text = cb:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(cb.text, 11, "", true)
	cb.text:SetPoint("LEFT", 4, 0)
	cb.text:SetPoint("RIGHT", -36, 0)
	cb.text:SetJustifyH("LEFT")
	cb.text:SetWordWrap(false)
	cb.text:SetShadowOffset(1, -1)
	cb.time = cb:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(cb.time, 11, "")
	cb.time:SetPoint("RIGHT", -4, 0)
	cb.time:SetShadowOffset(1, -1)
	cb:Hide()
	f.castbar = cb
end

local function createFrame(def)
	-- Versione B: tu e il bersaglio dalla minimappa fino al bordo dello schermo.
	if ns.db.variant == "B" and (def.key == "Player" or def.key == "Target") and ns.Console and ns.Console.UnitWidthB then
		local copy = {}
		for k, v in pairs(def) do copy[k] = v end
		copy.width = ns.Console.UnitWidthB()
		copy.height = 44
		if def.key == "Target" then copy.maxAuras = 16 end
		def = copy
	end
	local f = CreateFrame("Button", "AFO" .. def.key .. "Frame", UIParent, "SecureUnitButtonTemplate")
	f.key, f.unit, f.compact = def.key, def.unit, def.compact
	f:SetSize(def.width, def.height)
	f:SetFrameStrata("LOW")
	f:SetAttribute("unit", def.unit)
	f:SetAttribute("*type1", "target")
	f:SetAttribute("*type2", "togglemenu")
	f:RegisterForClicks("AnyUp")
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if InCombatLockdown() then return end
		if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition(self)
	end)
	f.afoDefPoint = def.point
	ns.RestorePoint(f, ns.db.uf.points[def.key], def.point)

	-- Disposizione: il ritratto a esagono si appoggia sopra l'inizio delle
	-- barre; vita e risorsa formano un unico blocco obliquo (la risorsa
	-- continua la stessa diagonale della vita).
	local SL = Theme.SLANT
	local side = def.portrait
	local P = side and (def.height + 14) or 0
	local inset = side and floor(P * 0.5) or 0
	local leftPad, rightPad = 1, 1
	if side == "left" then leftPad = inset elseif side == "right" then rightPad = inset end
	local powerHeight = def.compact and 0 or math.max(4, floor(def.height * 0.18))
	local gap = 2
	local healthHeight = def.height - 2 - (powerHeight > 0 and powerHeight + gap or 0)

	-- Vita con la scia del danno dentro la barra stessa.
	local health = Theme.Bar(f, true)
	health:SetPoint("TOPLEFT", leftPad, -1)
	health:SetPoint("TOPRIGHT", -rightPad, -1)
	health:SetHeight(healthHeight)
	health:SetBackColor(0, 0, 0, 0.45)
	f.health = health
	if powerHeight > 0 then
		local power = Theme.Bar(f)
		local dl = floor((gap + powerHeight) * SL + 0.5)
		local dr = floor((healthHeight + gap) * SL + 0.5)
		power:SetPoint("TOPLEFT", health, "BOTTOMLEFT", -dl, -gap)
		power:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", -dr, -gap)
		power:SetHeight(powerHeight)
		power:SetBackColor(0, 0, 0, 0.45)
		f.power = power
	end

	-- Tema oro: vita e risorsa in un unico riquadro con il bordo dorato
	-- dell'interfaccia, barre piatte.
	if Theme.style == "oro" then
		local box = CreateFrame("Frame", nil, f)
		box:SetPoint("TOPLEFT", health, "TOPLEFT", -3, 3)
		box:SetPoint("BOTTOMRIGHT", f.power or health, "BOTTOMRIGHT", 3, -3)
		box:SetFrameLevel(math.max(health:GetFrameLevel() - 1, 0))
		local bg = box:CreateTexture(nil, "BACKGROUND", nil, -8)
		bg:SetColorTexture(0.05, 0.04, 0.03, 0.85)
		bg:SetAllPoints()
		Theme.WowEdge(box)
		f.afoBox = box
	end

	local overlay = CreateFrame("Frame", nil, f)
	overlay:SetAllPoints(health)
	overlay:SetFrameLevel(health:GetFrameLevel() + 2)

	local cap = floor(healthHeight * SL + 0.5)
	local underPortrait = side and (P - 6 - inset + 4) or 0
	f.name = overlay:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.name, def.compact and 11 or 12, "", true)
	f.name:SetShadowOffset(1, -1)
	f.name:SetJustifyH("LEFT")
	f.name:SetWordWrap(false)

	f.healthText = overlay:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.healthText, def.compact and 10 or 12, "")
	f.healthText:SetShadowOffset(1, -1)
	f.healthText:SetJustifyH("RIGHT")
	f.name:SetPoint("LEFT", cap + 3 + (side == "left" and underPortrait or 0), 0)
	f.healthText:SetPoint("RIGHT", -(cap + 3 + (side == "right" and underPortrait or 0)), 0)
	f.name:SetPoint("RIGHT", f.healthText, "LEFT", -6, 0)

	if not def.compact then
		f.level = f:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(f.level, 11, "", true)
		f.level:SetShadowOffset(1, -1)
		f.level:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 1, 3)

		f.status = f:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(f.status, 11, "")
		f.status:SetShadowOffset(1, -1)
		if side == "left" then
			f.status:SetPoint("BOTTOMLEFT", health, "TOPLEFT", underPortrait, 3)
		else
			f.status:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -1, 3)
		end
	end

	if side then
		local MEDIA = ns.mediaPath
		local p = CreateFrame("Frame", nil, f)
		p:SetSize(P, P)
		p:SetFrameLevel(health:GetFrameLevel() + 4)
		if side == "right" then p:SetPoint("RIGHT", f, "RIGHT", 6, 0)
		else p:SetPoint("LEFT", f, "LEFT", -6, 0) end
		-- Ombra morbida dietro l'esagono: lo stacca dalle barre.
		-- Tema oro: ritratto rotondo con anello dorato sottile, niente esagono.
		local oro = Theme.style == "oro"
		local FILL = oro and "Circle.tga" or "HexFill.tga"
		local RING = oro and "CircleRing.tga" or "HexRing.tga"
		local shadow = p:CreateTexture(nil, "BACKGROUND", nil, -2)
		shadow:SetTexture(MEDIA .. FILL)
		shadow:SetVertexColor(0, 0, 0, oro and 0.35 or 0.55)
		shadow:SetPoint("TOPLEFT", oro and -1 or -3, oro and 1 or 3)
		shadow:SetPoint("BOTTOMRIGHT", oro and 1 or 3, oro and -1 or -3)
		local back = p:CreateTexture(nil, "BACKGROUND")
		back:SetTexture(MEDIA .. FILL)
		if oro then back:SetVertexColor(0.09, 0.07, 0.05, 1) else back:SetVertexColor(0.11, 0.1, 0.15, 1) end
		back:SetAllPoints()
		p.tex = p:CreateTexture(nil, "ARTWORK")
		local ti = oro and 3 or 7
		p.tex:SetPoint("TOPLEFT", ti, -ti)
		p.tex:SetPoint("BOTTOMRIGHT", -ti, ti)
		p.ring = p:CreateTexture(nil, "OVERLAY")
		p.ring:SetTexture(MEDIA .. RING)
		p.ring:SetAllPoints()
		-- Livello in un esagono piccolo, in basso verso le barre.
		local badge = CreateFrame("Frame", nil, p)
		badge:SetSize(20, 20)
		badge:SetFrameLevel(p:GetFrameLevel() + 2)
		badge:SetPoint("CENTER", p, "BOTTOM", side == "right" and -P * 0.3 or P * 0.3, 4)
		local bb = badge:CreateTexture(nil, "BACKGROUND")
		bb:SetTexture(MEDIA .. FILL)
		if oro then bb:SetVertexColor(0.09, 0.07, 0.05, 1) else bb:SetVertexColor(0.14, 0.12, 0.2, 1) end
		bb:SetAllPoints()
		local br = badge:CreateTexture(nil, "BORDER")
		br:SetTexture(MEDIA .. RING)
		local acc = Theme.colors.accent
		br:SetVertexColor(acc[1], acc[2], acc[3], 1)
		br:SetAllPoints()
		p.level = badge:CreateFontString(nil, "OVERLAY")
		p.level:SetFont(Theme.fontBold, 10, "")
		p.level:SetPoint("CENTER", 0, 0)
		f.portrait = p
		if f.level then f.level:SetAlpha(0) end
	end
	if def.castbar then createCastbar(f, leftPad, rightPad) end
	if def.auras then createAuraRow(f, def) end

	-- Eventi del frame
	for event in pairs(UNIT_EVENTS) do pcall(f.RegisterUnitEvent, f, event, def.unit) end
	if f.castbar then
		for event in pairs(CAST_EVENTS) do pcall(f.RegisterUnitEvent, f, event, def.unit) end
	end
	for _, event in ipairs(def.events or {}) do pcall(f.RegisterEvent, f, event) end
	pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", onEvent)
	f:HookScript("OnShow", fullUpdate)

	-- Il bersaglio del bersaglio non ha eventi propri: aggiornamento leggero.
	if def.poll then
		local elapsed = 0
		f:SetScript("OnUpdate", function(self, e)
			elapsed = elapsed + e
			if elapsed < 0.25 then return end
			elapsed = 0
			fullUpdate(self)
		end)
	end

	ns.RegisterMover(f, def.label)
	if def.unit ~= "player" then
		RegisterUnitWatch(f)
	end
	frames[def.key] = f
	fullUpdate(f)
	return f
end

local DEFS = {
	{ key = "Player", label = "Giocatore", unit = "player", width = 250, height = 42, castbar = true, portrait = "left",
	  point = { "CENTER", UIParent, "CENTER", -280, -190 },
	  events = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING", "GROUP_ROSTER_UPDATE" } },
	{ key = "Target", label = "Bersaglio", unit = "target", width = 250, height = 42, castbar = true, auras = true, portrait = "right",
	  point = { "CENTER", UIParent, "CENTER", 280, -190 }, events = { "PLAYER_TARGET_CHANGED" } },
	{ key = "TargetTarget", label = "Bers. del bers.", unit = "targettarget", width = 120, height = 22, compact = true, poll = true,
	  point = { "CENTER", UIParent, "CENTER", 470, -180 } },
	{ key = "Focus", label = "Focus", unit = "focus", width = 190, height = 32, castbar = true, portrait = "left",
	  point = { "CENTER", UIParent, "CENTER", 280, -80 }, events = { "PLAYER_FOCUS_CHANGED" } },
	{ key = "Party1", label = "Gruppo 1", unit = "party1", width = 200, height = 34, auras = true, auraSide = "right", maxAuras = 4, portrait = "left",
	  point = { "TOPLEFT", UIParent, "TOPLEFT", 64, -170 }, events = { "GROUP_ROSTER_UPDATE" } },
	{ key = "Party2", label = "Gruppo 2", unit = "party2", width = 200, height = 34, auras = true, auraSide = "right", maxAuras = 4, portrait = "left",
	  point = { "TOPLEFT", UIParent, "TOPLEFT", 64, -226 }, events = { "GROUP_ROSTER_UPDATE" } },
	{ key = "Party3", label = "Gruppo 3", unit = "party3", width = 200, height = 34, auras = true, auraSide = "right", maxAuras = 4, portrait = "left",
	  point = { "TOPLEFT", UIParent, "TOPLEFT", 64, -282 }, events = { "GROUP_ROSTER_UPDATE" } },
	{ key = "Party4", label = "Gruppo 4", unit = "party4", width = 200, height = 34, auras = true, auraSide = "right", maxAuras = 4, portrait = "left",
	  point = { "TOPLEFT", UIParent, "TOPLEFT", 64, -338 }, events = { "GROUP_ROSTER_UPDATE" } },
	{ key = "Pet", label = "Famiglio", unit = "pet", width = 140, height = 24, compact = true,
	  point = { "CENTER", UIParent, "CENTER", -325, -235 }, events = { "UNIT_PET" } },
}

--------------------------------------------------------------------------------
-- Frame di Blizzard
--------------------------------------------------------------------------------

local hiddenBlizzard = {}

local function hideBlizzard(frame)
	if not frame or hiddenBlizzard[frame] then return end
	hiddenBlizzard[frame] = true
	frame:SetAlpha(0)
	if frame.EnableMouse then frame:EnableMouse(false) end
	hooksecurefunc(frame, "SetAlpha", function(self, a)
		if hiddenBlizzard[self] and a and a > 0 then self:SetAlpha(0) end
	end)
end

-- Colori di classe sulle barre di Blizzard rimaste (gruppo, oppure tutte se
-- i frame di All For One sono spenti).
local styled, painting = {}, false

local function paint(bar)
	local unit = styled[bar]
	if not unit or painting or not ns.db.frames.classColors then return end
	if not bool(UnitExists, unit) then return end
	local r, g, b = healthColor(unit)
	painting = true
	if ns.db.frames.flatBars then bar:SetStatusBarTexture(Theme.white) end
	bar:SetStatusBarColor(r, g, b)
	painting = false
end

local function healthBarOf(frame)
	if not frame then return end
	if frame.healthbar then return frame.healthbar end
	if frame.HealthBar then return frame.HealthBar end
	local ok, bar = pcall(function()
		local content = frame.PlayerFrameContent or frame.TargetFrameContent
		local main = content and (content.PlayerFrameContentMain or content.TargetFrameContentMain)
		return main and main.HealthBarsContainer and main.HealthBarsContainer.HealthBar
	end)
	return ok and bar or nil
end

local function attach(frame, unit)
	local bar = healthBarOf(frame)
	if not bar or styled[bar] then return end
	styled[bar] = unit
	hooksecurefunc(bar, "SetStatusBarColor", function(self) if not painting then paint(self) end end)
	paint(bar)
end

local function attachBlizzard()
	if not ns.db.frames.classColors then return end
	if not ns.db.uf.enabled then
		attach(PlayerFrame, "player")
		attach(TargetFrame, "target")
		attach(FocusFrame, "focus")
	end
	for i = 1, 4 do
		attach(_G["PartyMemberFrame" .. i], "party" .. i)
		local pf = PartyFrame and PartyFrame["MemberFrame" .. i]
		if pf then attach(pf, "party" .. i) end
	end
	for bar in pairs(styled) do paint(bar) end
end

--------------------------------------------------------------------------------
-- Avvio
--------------------------------------------------------------------------------

local built = false

function UF.Reposition()
	if InCombatLockdown() then ns.AfterCombat(UF.Reposition) return end
	for key, f in pairs(frames) do
		if f.afoDefPoint then ns.RestorePoint(f, ns.db.uf.points[key], f.afoDefPoint) end
	end
end

function UF.Build()
	if built or not ns.db.uf.enabled then return end
	if InCombatLockdown() then ns.AfterCombat(UF.Build) return end
	built = true
	local okAll = true
	for _, def in ipairs(DEFS) do
		local skip = def.key:find("^Party") and not ns.db.uf.party
		local ok, err = true, nil
		if not skip then ok, err = pcall(createFrame, def) end
		if not ok then
			okAll = false
			geterrorhandler()(err)
		end
	end
	-- Nascondiamo quelli di Blizzard solo se i nostri sono nati bene.
	if okAll and frames.Player and frames.Target then
		hideBlizzard(PlayerFrame)
		hideBlizzard(TargetFrame)
		hideBlizzard(FocusFrame)
		hideBlizzard(PetFrame)
		-- Barra di lancio: resta solo la nostra (viola), non quella di Blizzard.
		if frames.Player.castbar then
			hideBlizzard(PlayerCastingBarFrame)
			hideBlizzard(CastingBarFrame)
			hideBlizzard(PetCastingBarFrame)
		end
		if ns.db.uf.party then
			hideBlizzard(PartyFrame)
			hideBlizzard(CompactPartyFrame)
			for i = 1, 4 do hideBlizzard(_G["PartyMemberFrame" .. i]) end
		end
	else
		ns.Print("i frame di All For One non sono partiti: restano quelli di Blizzard.")
	end
end

ns.OnLogin(function()
	C_Timer.After(0.5, function()
		UF.Build()
		attachBlizzard()
	end)
end)
ns.On("GROUP_ROSTER_UPDATE", function() attachBlizzard() end)
ns.On("PLAYER_TARGET_CHANGED", function() for bar in pairs(styled) do paint(bar) end end)

ns.Listen("POSITIONS_RESET", function()
	if InCombatLockdown() then return end
	for _, def in ipairs(DEFS) do
		local f = frames[def.key]
		ns.db.uf.points[def.key] = nil
		if f then ns.RestorePoint(f, nil, def.point) end
	end
end)

local reloadNote = "Serve /reload per applicare."
ns.Toggle("Frame di giocatore e bersaglio", "Frame nuovi di All For One (giocatore, bersaglio, focus, famiglio)", "uf", "enabled",
	function() ns.Print(reloadNote) end, reloadNote .. " Shift + trascina per spostarli.")
ns.Toggle("Frame di giocatore e bersaglio", "Colore della classe sulle barre di Blizzard rimaste", "frames", "classColors",
	function(v) if v then attachBlizzard() else ns.Print(reloadNote) end end)
ns.Toggle("Frame di giocatore e bersaglio", "Barre di Blizzard piatte", "frames", "flatBars",
	function() attachBlizzard() end)
ns.Toggle("Frame di giocatore e bersaglio", "Frame del gruppo nello stesso stile (al posto di quelli di Blizzard)", "uf", "party",
	function() ns.Print(reloadNote) end, reloadNote)
ns.Toggle("Frame di giocatore e bersaglio", "Barra della vita col colore della classe (invece del rosso del tema)", "frames", "classHealth",
	function() for _, f in pairs(frames) do pcall(fullUpdate, f) end end)


--------------------------------------------------------------------------------
-- Versione B: archi attorno al personaggio
--   A sinistra "(" la tua vita con il mana all'interno, a destra ")" quella
--   del bersaglio. Archi semitrasparenti in rilievo, valori vicino alla
--   punta bassa, nome del bersaglio sopra. Il lancio va sotto il
--   personaggio, le aure del bersaglio sotto l'arco destro.
--   I riquadri rettangolari di te e del bersaglio restano (invisibili) solo
--   per fare i calcoli.
--------------------------------------------------------------------------------

local Arcs = {}
UF.Arcs = Arcs
local ARC_TEX = { L = Theme.media .. "ArcL.tga", R = Theme.media .. "ArcR.tga", P = Theme.media .. "BarSlant.tga", Q = Theme.media .. "Shadow.tga" }
-- Geometria delle immagini (64x256): centro del cerchio a R+6 px dal bordo.
local ARC_R, ARC_PET_OFF = 186, 16
local ARC_W, ARC_H = 70, 280
local arcs = {}

local function arcBar(parent, side, w, h)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetSize(w, h)
	bar:SetOrientation("VERTICAL")
	bar:SetStatusBarTexture(ARC_TEX[side])
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(1)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture(ARC_TEX[side])
	bg:SetAllPoints()
	bg:SetVertexColor(0, 0, 0, 0.45)
	return bar
end

-- Testo minimal: font normale, niente contorno, niente ombra.
local function arcText(parent, size, bold)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(fs, size, "", bold)
	fs:SetShadowColor(0, 0, 0, 0)
	local c = Theme.colors.text
	fs:SetTextColor(c[1], c[2], c[3], 0.95)
	return fs
end

local function buildArc(side, unit)
	local f = CreateFrame("Frame", "AFOArc" .. side, UIParent)
	f.unit, f.side = unit, side
	f:SetSize(ARC_W + 20, ARC_H)
	f:SetFrameStrata("LOW")
	-- Trasparenza: in combattimento ben visibili, fuori quasi invisibili.
	-- Passaggio morbido; da sbloccato (per spostarli) sempre visibili.
	f:SetAlpha(0.12)
	f:SetScript("OnUpdate", function(self, e)
		local want = (not ns.db.locked and 1) or (self.noUnit and 0) or (InCombatLockdown() and 0.7) or 0.12
		local a = self:GetAlpha()
		if math.abs(a - want) < 0.01 then return end
		local step = e * 2.5
		self:SetAlpha(a < want and math.min(want, a + step) or math.max(want, a - step))
	end)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.uf.points["Arc" .. side] = ns.SavePoint(self)
	end)
	f:EnableMouse(not ns.db.locked)
	local left = side == "L"
	f.health = arcBar(f, side, ARC_W, ARC_H)
	f.health:SetPoint(left and "LEFT" or "RIGHT", f, left and "LEFT" or "RIGHT", 0, 0)
	-- Mana: arco più corto e più vicino al personaggio.
	-- Mana: stesso centro della vita, raggio un po' più piccolo (archi concentrici).
	local s, k = ARC_H / 256, 0.92
	local off = s * (ARC_R + 6) * (1 - k)
	f.power = arcBar(f, side, ARC_W * k, ARC_H * k)
	f.power:SetPoint(left and "LEFT" or "RIGHT", f.health, left and "LEFT" or "RIGHT", left and off or -off, 0)
	-- Arco esterno, più sottile e corto: a sinistra il famiglio, a destra
	-- il bersaglio del bersaglio (chi sta colpendo il tuo bersaglio).
	f.petUnit = left and "pet" or "targettarget"
	f.pet = arcBar(f, left and "P" or "Q", ARC_W, ARC_H)
	f.pet:SetPoint(left and "LEFT" or "RIGHT", f.health, left and "LEFT" or "RIGHT", left and -ARC_PET_OFF * s or ARC_PET_OFF * s, 0)
	f.pet:SetStatusBarColor(0.45, 0.75, 0.35)
	f.pet:Hide()
	-- Valori vicino alla punta bassa dell'arco (verso il personaggio).
	-- Numeri a metà arco, dalla parte del personaggio: vita, percentuale
	-- accanto più tenue, risorsa sotto nel suo colore.
	local p = left and "LEFT" or "RIGHT"
	f.hpText = arcText(f, 15, true)
	f.hpText:SetPoint("BOTTOM" .. p, f.health, p, left and 48 or -48, 2)
	f.pctText = arcText(f, 11)
	local m = Theme.colors.muted
	f.pctText:SetTextColor(m[1], m[2], m[3], 0.9)
	if left then f.pctText:SetPoint("BOTTOMLEFT", f.hpText, "BOTTOMRIGHT", 5, 1)
	else f.pctText:SetPoint("BOTTOMRIGHT", f.hpText, "BOTTOMLEFT", -5, 1) end
	f.pwText = arcText(f, 12)
	f.pwText:SetPoint("TOP" .. p, f.hpText, "BOTTOM" .. p, 0, -2)
	-- Nome (bersaglio) vicino alla punta alta.
	-- Nome sopra i numeri, stesso stile.
	f.name = arcText(f, 12)
	f.name:SetPoint("BOTTOM" .. p, f.hpText, "TOP" .. p, 0, 3)
	-- Click sull'arco: sinistro seleziona, destro apre il menu dell'unità
	-- (segui, ispeziona, commercio...). Pulsante sicuro di Blizzard; area
	-- stretta sulla parte centrale dell'arco, per non coprire il mondo né la
	-- rotazione della telecamera.
	local click = CreateFrame("Button", "AFOArcClick" .. side, f, "SecureUnitButtonTemplate")
	click:SetAllPoints(f.health)
	click:SetAttribute("unit", unit)
	click:SetAttribute("*type1", "target")
	click:SetAttribute("*type2", "togglemenu")
	click:RegisterForClicks("AnyUp")
	local band = 26
	if left then click:SetHitRectInsets(0, ARC_W - band, ARC_H * 0.18, ARC_H * 0.18)
	else click:SetHitRectInsets(ARC_W - band, 0, ARC_H * 0.18, ARC_H * 0.18) end
	click:SetFrameLevel(f:GetFrameLevel() + 5)
	click:EnableMouse(ns.db.locked)
	f.click = click
	ns.RegisterMover(f, left and "Arco vita" or "Arco bersaglio")
	arcs[side] = f
	return f
end

local function updateArc(f)
	local unit = f.unit
	-- Senza bersaglio l'arco diventa invisibile (non nascosto: contiene un
	-- pulsante sicuro, e nasconderlo in combattimento darebbe errore).
	f.noUnit = unit == "target" and not bool(UnitExists, "target")
	if f.noUnit then return end
	local hp, maxhp = Safe.Call(UnitHealth, unit), Safe.Call(UnitHealthMax, unit)
	setBar(f.health, hp, maxhp)
	f.health:SetStatusBarColor(soften(0.85, healthColor(unit)))
	local pw, maxpw = Safe.Call(UnitPower, unit), Safe.Call(UnitPowerMax, unit)
	setBar(f.power, pw, maxpw)
	f.power:SetStatusBarColor(soften(0.9, powerColor(unit)))
	if bool(UnitIsDeadOrGhost, unit) then
		f.hpText:SetText(bool(UnitIsGhost, unit) and "Fantasma" or "Morto")
		f.pctText:SetText("")
	elseif Safe.Numbers(hp, maxhp) and maxhp > 0 then
		f.hpText:SetText(short(hp) .. " / " .. short(maxhp))
		f.pctText:SetText(math.floor(hp / maxhp * 100 + 0.5) .. "%")
	else
		setText(f.hpText, short(hp))
		f.pctText:SetText("")
	end
	if Safe.Numbers(pw, maxpw) then
		f.pwText:SetText(maxpw > 0 and (short(pw) .. " / " .. short(maxpw)) or "")
	else
		setText(f.pwText, short(pw))
	end
	f.pwText:SetTextColor(soften(0.9, powerColor(unit)))
	if f.pet then
		local pu = f.petUnit
		if bool(UnitExists, pu) then
			local php, pmax = Safe.Call(UnitHealth, pu), Safe.Call(UnitHealthMax, pu)
			setBar(f.pet, php, pmax)
			if pu ~= "pet" then f.pet:SetStatusBarColor(soften(0.85, healthColor(pu))) end
			f.pet:Show()
		else
			f.pet:Hide()
		end
	end
	local name = Safe.Call(UnitName, unit)
	setText(f.name, present(name) and name or "")
	if unit == "target" then
		-- Colore della reazione, schiarito: si legge senza ombra.
		local r, g, b = healthColor(unit)
		f.name:SetTextColor(0.55 + 0.45 * r, 0.55 + 0.45 * g, 0.55 + 0.45 * b, 0.95)
	end
end

-- Lancio sotto il personaggio, aure del bersaglio sotto l'arco destro.
local function moveExtras()
	local P, T = frames.Player, frames.Target
	if P and P.castbar then
		local cb = P.castbar
		cb:SetParent(UIParent)
		cb:ClearAllPoints()
		cb:SetPoint("TOP", UIParent, "CENTER", 9, -190)
		cb:SetSize(240, 14)
	end
	if T and T.castbar then
		local cb = T.castbar
		cb:SetParent(UIParent)
		cb:ClearAllPoints()
		cb:SetPoint("BOTTOM", UIParent, "CENTER", 9, 170)
		cb:SetSize(240, 14)
	end
	if T and T.auras and arcs.R then
		for i, a in ipairs(T.auras) do
			a:SetParent(arcs.R)
			if i == 1 then
				a:ClearAllPoints()
				a:SetPoint("TOPLEFT", arcs.R, "BOTTOMLEFT", 0, -50)
			end
		end
	end
	-- I riquadri rettangolari spariscono (restano solo per i calcoli).
	-- Il famiglio ha il suo arco: il riquadro sparisce.
	-- Famiglio e bersaglio del bersaglio hanno il loro arco: via i riquadri.
	if frames.Pet then hideBlizzard(frames.Pet) end
	if frames.TargetTarget then hideBlizzard(frames.TargetTarget) end
	for _, f in ipairs({ P, T }) do
		if f then
			f:SetAlpha(0)
			if not InCombatLockdown() then pcall(f.EnableMouse, f, false) end
		end
	end
end

function Arcs.Build()
	if ns.db.variant ~= "B" or arcs.L then return end
	if InCombatLockdown() then ns.AfterCombat(Arcs.Build) return end
	-- Tema oro: archi piatti, senza la sfumatura a rilievo né le punte sfumate.
	if Theme.style == "oro" then
		ARC_TEX.L = Theme.media .. "ArcLFlat.tga"
		ARC_TEX.R = Theme.media .. "ArcRFlat.tga"
		ARC_TEX.P = Theme.media .. "BarSlantFlat.tga"
		ARC_TEX.Q = Theme.media .. "ShadowFlat.tga"
	end
	local L = buildArc("L", "player")
	local R = buildArc("R", "target")
	ns.RestorePoint(L, ns.db.uf.points.ArcL, { "RIGHT", UIParent, "CENTER", -150, -40 })
	ns.RestorePoint(R, ns.db.uf.points.ArcR, { "LEFT", UIParent, "CENTER", 150, -40 })
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
		pcall(ev.RegisterUnitEvent, ev, e, "player", "target")
	end
	for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do
		local pe = CreateFrame("Frame")
		pcall(pe.RegisterUnitEvent, pe, e, "pet")
		pe:SetScript("OnEvent", function() pcall(updateArc, L) end)
	end
	ev:RegisterEvent("UNIT_PET")
	ev:RegisterEvent("PLAYER_TARGET_CHANGED")
	ev:RegisterEvent("PLAYER_ENTERING_WORLD")
	ev:SetScript("OnEvent", function(_, event, unit)
		if unit == "player" or event == "PLAYER_ENTERING_WORLD" or event == "UNIT_PET" then pcall(updateArc, L) end
		if unit == "target" or event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_ENTERING_WORLD" then pcall(updateArc, R) end
	end)
	ns.Listen("LOCK_CHANGED", function(locked)
		L:EnableMouse(not locked) R:EnableMouse(not locked)
		-- Da sbloccato si trascina l'arco; il click per il menu torna dopo.
		if not InCombatLockdown() then
			L.click:EnableMouse(locked) R.click:EnableMouse(locked)
		end
	end)
	-- Il bersaglio del bersaglio non ha eventi: controllo leggero 4 volte al secondo.
	C_Timer.NewTicker(0.25, function() if R:IsShown() then pcall(updateArc, R) end end)
	pcall(updateArc, L)
	pcall(updateArc, R)
	pcall(moveExtras)
end

ns.OnLogin(function() C_Timer.After(1, function() pcall(Arcs.Build) end) end)

--------------------------------------------------------------------------------
-- Cure al click (come VuhDo/Clique): una spell per ogni combinazione di
-- tasto del mouse e Shift/Ctrl/Alt, lanciata sul compagno che clicchi.
--   * Vale sui riquadri del gruppo e su di te (riquadro e arco della vita).
--   * Click sinistro e destro semplici restano "bersaglio" e "menu" finché
--     non ci metti una spell.
--   * Si accende e si spegne quando vuoi: /afo cure on|off, finestra,
--     menu rapido. Spento, i riquadri tornano normali.
--   * Le impostazioni sono per personaggio (ogni classe ha le sue cure).
--------------------------------------------------------------------------------

local Cure = {}
ns.ClickCast = Cure

local CC_MODS = { { "", "Nessuno" }, { "shift-", "Shift" }, { "ctrl-", "Ctrl" }, { "alt-", "Alt" } }
local CC_BUTTONS = { { 1, "Sinistro" }, { 2, "Destro" }, { 3, "Centrale" }, { 4, "Tasto 4" }, { 5, "Tasto 5" } }

local function ccDB()
	ns.char.clickcast = ns.char.clickcast or { enabled = true, binds = {} }
	local db = ns.char.clickcast
	db.binds = db.binds or {}
	return db
end

local function ccFrames()
	local list = {}
	for _, name in ipairs({ "AFOPlayerFrame", "AFOArcClickL", "AFOParty1Frame", "AFOParty2Frame", "AFOParty3Frame", "AFOParty4Frame",
		"PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" }) do
		local f = _G[name]
		if f and f.SetAttribute then list[#list + 1] = f end
	end
	if PartyFrame then
		for i = 1, 4 do
			local f = PartyFrame["MemberFrame" .. i]
			if f and f.SetAttribute then list[#list + 1] = f end
		end
	end
	return list
end

function Cure.Apply()
	if InCombatLockdown() then ns.AfterCombat(Cure.Apply) return end
	local db = ccDB()
	for _, f in ipairs(ccFrames()) do
		for _, m in ipairs(CC_MODS) do
			for _, b in ipairs(CC_BUTTONS) do
				local n = b[1]
				-- Casella vuota: il riquadro torna a fare quello che faceva prima
				-- (di solito bersaglio col sinistro e menu col destro).
				local tKey, sKey = m[1] .. "type" .. n, m[1] .. "spell" .. n
				local bind = db.enabled and db.binds[m[1] .. n]
				pcall(function()
					f.afoCCOrig = f.afoCCOrig or {}
					local orig = f.afoCCOrig
					if orig[tKey] == nil then orig[tKey] = f:GetAttribute(tKey) or false end
					if orig[sKey] == nil then orig[sKey] = f:GetAttribute(sKey) or false end
					if bind and bind.name then
						f:SetAttribute(tKey, "spell")
						f:SetAttribute(sKey, bind.name)
					else
						f:SetAttribute(tKey, orig[tKey] or nil)
						f:SetAttribute(sKey, orig[sKey] or nil)
					end
				end)
			end
		end
	end
	if Cure.Refresh then Cure.Refresh() end
end

function Cure.SetEnabled(v)
	ccDB().enabled = v and true or false
	Cure.Apply()
	ns.Print("cure al click " .. (v and "accese" or "spente") .. (InCombatLockdown() and " (dopo il combattimento)" or "") .. ".")
end

local function spellName(id)
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, id)
		if ok and type(info) == "table" then return info.name, info.iconID end
	end
	if GetSpellInfo then
		local name, _, icon = GetSpellInfo(id)
		return name, icon
	end
end

-- Finestra: righe = Shift/Ctrl/Alt, colonne = tasti del mouse.
local ccWin, ccCells = nil, {}

local function cellDrop(cell)
	if InCombatLockdown() then ns.Print("le cure al click si cambiano fuori dal combattimento.") return end
	local kind, _, _, id = GetCursorInfo()
	if kind ~= "spell" or not id then return end
	local name, icon = spellName(id)
	if not name then return end
	ccDB().binds[cell.key] = { id = id, name = name, icon = icon }
	ClearCursor()
	Cure.Apply()
end

function Cure.Refresh()
	if not (ccWin and ccWin:IsShown()) then return end
	local db = ccDB()
	ccWin.toggle:SetChecked(db.enabled)
	ccWin.toggleText:SetText(db.enabled and "Attive" or "Spente (i riquadri funzionano come sempre)")
	for _, cell in ipairs(ccCells) do
		local bind = db.binds[cell.key]
		if bind then
			cell.icon:SetTexture(bind.icon or 134400)
			cell.label:SetText(bind.name)
		else
			cell.icon:SetTexture(nil)
			cell.label:SetText(cell.key == "1" and "|cff8c8c8cBersaglio|r" or cell.key == "2" and "|cff8c8c8cMenu|r" or "")
		end
		cell:SetAlpha(db.enabled and 1 or 0.45)
	end
end

local function buildCure()
	local W, CW, CH, LW = 0, 96, 58, 70
	W = LW + #CC_BUTTONS * (CW + 6) + 20
	local f = CreateFrame("Frame", "AFOClickCast", UIParent)
	f:SetSize(W, 118 + #CC_MODS * (CH + 6))
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	Theme.Window(f, 26)
	tinsert(UISpecialFrames, "AFOClickCast")

	local title = f:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 12, -7)
	title:SetText("Cure al click")

	local close = CreateFrame("Button", nil, f)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -4, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(x, 14, "")
	x:SetPoint("CENTER")
	x:SetText("x")
	close:SetScript("OnClick", function() f:Hide() end)

	-- Interruttore.
	local t = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
	t:SetSize(24, 24)
	t:SetPoint("TOPLEFT", 10, -32)
	t:SetScript("OnClick", function(self) Cure.SetEnabled(self:GetChecked()) end)
	f.toggle = t
	f.toggleText = f:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(f.toggleText, 12, "")
	f.toggleText:SetPoint("LEFT", t, "RIGHT", 4, 0)

	local help = f:CreateFontString(nil, "OVERLAY")
	Theme.SetFont(help, 11, "")
	help:SetPoint("TOPLEFT", 14, -60)
	help:SetPoint("TOPRIGHT", -14, -60)
	help:SetJustifyH("LEFT")
	local m = Theme.colors.muted
	help:SetTextColor(m[1], m[2], m[3])
	help:SetText("Trascina una spell dal libro su una casella. Tasto destro sulla casella per svuotarla. Vale sui compagni di gruppo e su di te.")

	local top = 86
	for i, b in ipairs(CC_BUTTONS) do
		local h = f:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(h, 11, "", true)
		local a = Theme.colors.accent
		h:SetTextColor(a[1], a[2], a[3])
		h:SetPoint("TOP", f, "TOPLEFT", LW + (i - 1) * (CW + 6) + CW / 2 + 10, -top)
		h:SetText(b[2])
	end
	for r, mod in ipairs(CC_MODS) do
		local y = top + 16 + (r - 1) * (CH + 6)
		local l = f:CreateFontString(nil, "OVERLAY")
		Theme.SetFont(l, 11, "", true)
		l:SetPoint("TOPLEFT", 12, -(y + CH / 2 - 6))
		l:SetText(mod[2])
		for c, b in ipairs(CC_BUTTONS) do
			local cell = CreateFrame("Button", nil, f)
			cell:SetSize(CW, CH)
			cell:SetPoint("TOPLEFT", LW + (c - 1) * (CW + 6) + 10, -y)
			cell.key = mod[1] .. b[1]
			local bg = cell:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints()
			bg:SetColorTexture(0, 0, 0, 0.35)
			Theme.Border(cell, Theme.colors.muted[1], Theme.colors.muted[2], Theme.colors.muted[3], 0.6, "OVERLAY")
			cell.icon = cell:CreateTexture(nil, "ARTWORK")
			cell.icon:SetSize(28, 28)
			cell.icon:SetPoint("TOP", 0, -5)
			cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			cell.label = cell:CreateFontString(nil, "OVERLAY")
			Theme.SetFont(cell.label, 10, "")
			cell.label:SetPoint("BOTTOMLEFT", 3, 4)
			cell.label:SetPoint("BOTTOMRIGHT", -3, 4)
			cell.label:SetWordWrap(false)
			cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			do
				cell:SetScript("OnReceiveDrag", cellDrop)
				cell:SetScript("OnClick", function(self, button)
					if InCombatLockdown() then ns.Print("le cure al click si cambiano fuori dal combattimento.") return end
					if GetCursorInfo() then cellDrop(self) return end
					if button == "RightButton" then
						ccDB().binds[self.key] = nil
						Cure.Apply()
					end
				end)
			end
			cell:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				local combo = (mod[1] == "" and "" or mod[2] .. " + ") .. "click " .. b[2]:lower()
				GameTooltip:AddLine(combo, 1, 1, 1)
				local bind = ccDB().binds[self.key]
				if bind then GameTooltip:AddLine(bind.name, 0.4, 0.9, 0.4) GameTooltip:AddLine("Tasto destro: svuota", 0.7, 0.7, 0.7)
				else
					if self.key == "1" then GameTooltip:AddLine("Ora: prende il compagno come bersaglio.", 0.8, 0.8, 0.8)
					elseif self.key == "2" then GameTooltip:AddLine("Ora: apre il menu del compagno.", 0.8, 0.8, 0.8) end
					GameTooltip:AddLine("Trascina qui una spell", 0.7, 0.7, 0.7)
				end
				GameTooltip:Show()
			end)
			cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
			ccCells[#ccCells + 1] = cell
		end
	end
	f:Hide()
	f:SetScript("OnShow", Cure.Refresh)
	ccWin = f
end

function Cure.Toggle()
	if not ccWin then buildCure() end
	ccWin:SetShown(not ccWin:IsShown())
	Cure.Refresh()
end

function Cure.IsEnabled() return ccDB().enabled end

ns.OnLogin(function() C_Timer.After(2, function() pcall(Cure.Apply) end) end)
ns.On("GROUP_ROSTER_UPDATE", function() C_Timer.After(0.5, function() pcall(Cure.Apply) end) end)
ns.Command("cure", "cure al click sui compagni: /afo cure (finestra), /afo cure on | off", function(arg)
	arg = (arg or ""):lower()
	if arg == "on" then Cure.SetEnabled(true)
	elseif arg == "off" then Cure.SetEnabled(false)
	else Cure.Toggle() end
end)
