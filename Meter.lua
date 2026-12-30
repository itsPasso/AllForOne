--------------------------------------------------------------------------------
-- All For One: Retail: contatore danni
--   Chi fa più danni nello scontro in corso (boss o gruppi di nemici), con il
--   totale di ognuno. I conti li fa il gioco (C_DamageMeter), qui si mostrano,
--   sempre senza virgole. La tua riga c'è sempre, anche se sei fuori elenco.
--
--   Durante lo scontro i numeri sono "segreti": si possono scrivere ma non
--   dividere, quindi classifica e danni sono dal vivo e la percentuale arriva alla fine.
--   Click sul titolo: danni, cure, interruzioni... e gli scontri precedenti.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local ROW, HEAD, WIDTH = 19, 22, 250
local TYPE, SESSION = Enum.DamageMeterType, Enum.DamageMeterSessionType
local KINDS = {
	{ TYPE.DamageDone, "Danni", true }, { TYPE.HealingDone, "Cure", true }, { TYPE.DamageTaken, "Danni subiti", true },
	{ TYPE.AvoidableDamageTaken, "Danni evitabili" }, { TYPE.Interrupts, "Interruzioni" }, { TYPE.Dispels, "Dissoluzioni" },
}

local frame
local rows = {}
local kind, session = KINDS[1], "current" -- session: "current", "overall" o l'id di uno scontro
local sessionName

local function fetch()
	if type(session) == "number" then return Safe.Call(C_DamageMeter.GetCombatSessionFromID, session, kind[1]) end
	return Safe.Call(C_DamageMeter.GetCombatSessionFromType, session == "overall" and SESSION.Overall or SESSION.Current, kind[1])
end

local function duration(data)
	local s
	if type(session) == "number" then
		s = Safe.Value(data and data.durationSeconds)
	else
		s = Safe.Value(Safe.Call(C_DamageMeter.GetSessionDurationSeconds, session == "overall" and SESSION.Overall or SESSION.Current))
	end
	return s and string.format("%d:%02d", s / 60, s % 60) or ""
end

-- Le abilità di una persona; il gioco lo permette solo a scontro finito.
local function details(row)
	local src = row.source
	if not src then return end
	GameTooltip:SetOwner(row, "ANCHOR_LEFT")
	GameTooltip:SetText(Safe.Value(src.name) or kind[2])
	local guid = Safe.Value(src.sourceGUID)
	local data
	if guid and not InCombatLockdown() then
		if type(session) == "number" then
			data = Safe.Call(C_DamageMeter.GetCombatSessionSourceFromID, session, kind[1], guid)
		else
			data = Safe.Call(C_DamageMeter.GetCombatSessionSourceFromType, session == "overall" and SESSION.Overall or SESSION.Current, kind[1], guid)
		end
	end
	local total = data and data.totalAmount
	if total and Safe.Numbers(total) and total > 0 then
		for i, spell in ipairs(data.combatSpells) do
			if i > 8 then break end
			if Safe.Numbers(spell.spellID, spell.totalAmount) then
				GameTooltip:AddDoubleLine(Safe.Call(C_Spell.GetSpellName, spell.spellID) or "?",
					string.format("%s  %d%%", ns.Short(spell.totalAmount), spell.totalAmount / total * 100 + 0.5), 1, 1, 1, 1, 0.82, 0)
			end
		end
	else
		GameTooltip:AddLine("Le abilità si vedono a scontro finito.", 0.7, 0.7, 0.7)
	end
	GameTooltip:Show()
end

local function rowAt(i)
	local r = rows[i]
	if r then return r end
	r = Theme.Bar(frame)
	r:SetHeight(ROW - 2)
	r:SetPoint("TOPLEFT", 6, -HEAD - (i - 1) * ROW)
	r:SetPoint("RIGHT", -6, 0)
	r:SetScript("OnEnter", details)
	r:SetScript("OnLeave", GameTooltip_Hide)
	frame.mover.handle(r)
	rows[i] = r
	return r
end

local function drawRow(r, src, rank, data)
	r.source = src
	r:SetMinMaxValues(0, data.maxAmount)
	r:SetValue(src.totalAmount)
	r:SetStatusBarColor(Theme.Class(src.classFilename))
	local name = src.name
	if not Safe.IsSecret(name) then name = name:match("^[^%-]+") or name end
	r.left:SetFormattedText("%d. %s", rank, name)
	r.left:SetTextColor(1, src.isLocalPlayer and 0.82 or 1, src.isLocalPlayer and 0 or 1)
	local percent = ""
	if ns.db.meter.percent and Safe.Numbers(src.totalAmount, data.totalAmount) and data.totalAmount > 0 then
		percent = string.format("  %d%%", src.totalAmount / data.totalAmount * 100 + 0.5)
	end
	if kind[3] and ns.db.meter.perSecond then
		r.right:SetFormattedText("%s  |cffb0b0b0%s/s|r%s", ns.Short(src.totalAmount), ns.Short(src.amountPerSecond), percent)
	else
		r.right:SetFormattedText("%s%s", ns.Short(src.totalAmount), percent)
	end
	r:Show()
end

local function visible()
	if not ns.Enabled("meter") then return false end
	if not ns.db.locked then return true end
	local when = ns.db.meter.when
	return when == "always" or (when == "group" and IsInGroup()) or (when == "instance" and (IsInInstance())) or false
end

local function draw()
	if not frame then return end
	frame:SetShown(visible())
	if not frame:IsShown() then return end
	local data = fetch()
	local list, max = data and data.combatSources or {}, ns.db.meter.rows
	local mine
	for i, src in ipairs(list) do if src.isLocalPlayer then mine = i break end end
	local shown = math.min(#list, max)
	for i = 1, shown do
		local index = i
		if i == shown and mine and mine > max then index = mine end
		drawRow(rowAt(i), list[index], index, data)
	end
	for i = shown + 1, #rows do rows[i]:Hide() end
	frame.title:SetText(kind[2] .. "  " .. Theme.Muted(session == "overall" and "totale" or sessionName or "scontro attuale"))
	frame.time:SetText(duration(data))
	frame.empty:SetShown(shown == 0)
	frame:SetHeight(HEAD + math.max(1, shown) * ROW + 6)
end
local request = ns.Throttle(0.4, draw)

local function pick(value, name)
	session, sessionName = value, name
	draw()
end

local function openMenu(owner)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle("Che cosa contare")
		for _, k in ipairs(KINDS) do
			root:CreateRadio(k[2], function() return kind == k end, function() kind = k draw() end)
		end
		root:CreateTitle("Quale scontro")
		root:CreateRadio("Attuale o ultimo", function() return session == "current" end, function() pick("current") end)
		root:CreateRadio("Totale", function() return session == "overall" end, function() pick("overall") end)
		local all = Safe.Call(C_DamageMeter.GetAvailableCombatSessions) or {}
		for i = #all, math.max(1, #all - 9), -1 do
			local s = all[i]
			local id, name = Safe.Value(s.sessionID), Safe.Value(s.name)
			if id and name and name ~= "" then
				root:CreateRadio(name, function() return session == id end, function() pick(id, name) end)
			end
		end
		root:CreateDivider()
		root:CreateButton("Azzera i dati", function() Safe.Call(C_DamageMeter.ResetAllCombatSessions) end)
	end)
end

local function build()
	frame = Theme.Panel("RetailBetaMeter", UIParent, 0.55)
	frame:SetSize(WIDTH, HEAD + ROW + 6)
	frame:SetFrameStrata("LOW")
	local head = CreateFrame("Button", nil, frame)
	head:SetPoint("TOPLEFT", 4, -2)
	head:SetPoint("TOPRIGHT", -4, -2)
	head:SetHeight(HEAD - 2)
	head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	head:SetScript("OnClick", openMenu)
	head:SetScript("OnEnter", function(self)
		Theme.Tooltip(self, "ANCHOR_TOP", "Contatore danni", "Click: cosa contare e quale scontro", "Shift + trascina: sposta")
	end)
	head:SetScript("OnLeave", GameTooltip_Hide)
	frame.time = Theme.Text(head, nil, Theme.colors.muted)
	frame.time:SetPoint("RIGHT", -4, 0)
	frame.title = Theme.Text(head, "GameFontNormalSmall")
	frame.title:SetPoint("LEFT", 4, 0)
	frame.title:SetPoint("RIGHT", frame.time, "LEFT", -6, 0)
	frame.empty = Theme.Text(frame, nil, Theme.colors.muted)
	frame.empty:SetPoint("TOPLEFT", 9, -HEAD - 3)
	frame.empty:SetText("In attesa del prossimo scontro")
	frame.mover = ns.Movable(frame, "meter", "Contatore danni", { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 150 }, "BOTTOMRIGHT")
	frame.mover.handle(head)
end

-- Il conteggio del gioco va acceso. Spegnendo il modulo torna com'era prima.
local function apply()
	local on = ns.Enabled("meter")
	if on and not frame then build() end
	ns.AfterCombat(function()
		if on then
			if ns.db.meter.cvar == nil then ns.db.meter.cvar = C_CVar.GetCVar("damageMeterEnabled") or "0" end
			C_CVar.SetCVar("damageMeterEnabled", "1")
		elseif ns.db.meter.cvar ~= nil then
			C_CVar.SetCVar("damageMeterEnabled", ns.db.meter.cvar)
			ns.db.meter.cvar = nil
		end
	end)
	ns.HideBlizzard(DamageMeter, on and ns.db.meter.hideBlizzard)
	draw()
end

ns.OnLogin(apply)
ns.Listen("LOCK_CHANGED", draw)
for _, e in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
	ns.On(e, request)
end
ns.On("DAMAGE_METER_RESET", function() pick("current") end)
-- Nuovo scontro: si torna a quello attuale.
ns.On("PLAYER_REGEN_DISABLED", function() if type(session) == "number" then pick("current") end end)
-- A scontro finito i numeri tornano leggibili: si ridisegna con le percentuali.
ns.On("PLAYER_REGEN_ENABLED", function() C_Timer.After(1, draw) end)

ns.Module({
	key = "meter", where = true, group = "Combattimento", name = "Contatore danni", icon = "Interface\\Icons\\Ability_Warrior_Rampage",
	desc = "Dal vivo, chi fa più danni nello scontro: boss singolo o gruppi grandi. Numeri tondi, senza virgole. Click sul suo titolo per cure, interruzioni e scontri passati.",
	status = function()
		local ok, why = Safe.Call(C_DamageMeter.IsDamageMeterAvailable)
		if ok == false then return why or "il gioco non lo permette ora" end
	end,
	onChange = apply,
	options = {
		{ type = "choice", key = "when", label = "Quando mostrarlo", values = { { "always", "Sempre" }, { "group", "In gruppo" }, { "instance", "In istanza" } } },
		{ type = "choice", key = "rows", label = "Quante persone", values = { { 4, "4" }, { 6, "6" }, { 8, "8" }, { 10, "10" }, { 15, "15" }, { 20, "20" } } },
		{ type = "check", key = "perSecond", label = "Anche i danni al secondo" },
		{ type = "check", key = "percent", label = "Percentuale sul totale", note = "Classifica e danni sono dal vivo; la percentuale arriva a scontro finito." },
		{ type = "check", key = "hideBlizzard", label = "Nascondi quello di Blizzard" },
	},
})
