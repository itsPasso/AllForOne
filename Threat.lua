--------------------------------------------------------------------------------
-- All For One: threat meter
--   Una piccola finestra con la minaccia sul tuo bersaglio: la tua e quella
--   del gruppo (fino a 5 righe). Diventa gialla quando ti avvicini
--   all'aggro e rossa quando il mostro punta te. Si vede solo quando hai un
--   bersaglio ostile e sei in combattimento (o sempre, da sbloccato).
--
--   Su Forever alcuni valori in combattimento possono essere "segreti": in
--   quel caso la barra si aggiorna lo stesso (il gioco lo permette) ma
--   l'ordinamento e l'avviso di aggro si basano solo su quello che si può
--   leggere.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local frame
local rows = {}
local MAX_ROWS = 5
local ROW_H = 16
local warned = false

local function units()
	local list = { "player" }
	if IsInRaid and IsInRaid() then
		for i = 1, 40 do list[#list + 1] = "raid" .. i end
	elseif IsInGroup and IsInGroup() then
		for i = 1, 4 do list[#list + 1] = "party" .. i end
	end
	list[#list + 1] = "pet"
	return list
end

local function classColor(unit)
	local _, class = Safe.Call(UnitClass, unit)
	class = Safe.Value(class)
	local c = class and C_ClassColor and C_ClassColor.GetClassColor(class)
	if c then return c.r, c.g, c.b end
	return 0.6, 0.6, 0.6
end

local function row(i)
	local r = rows[i]
	if r then return r end
	r = Theme.Bar(frame)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 4, -22 - (i - 1) * (ROW_H + 2))
	r:SetPoint("TOPRIGHT", -4, -22 - (i - 1) * (ROW_H + 2))
	r:SetMinMaxValues(0, 100)
	r.name = r:CreateFontString(nil, "OVERLAY")
	r.name:SetFont(Theme.font, 11, "")
	r.name:SetShadowOffset(1, -1)
	r.name:SetPoint("LEFT", 4, 0)
	r.value = r:CreateFontString(nil, "OVERLAY")
	r.value:SetFont(Theme.fontBold, 11, "")
	r.value:SetShadowOffset(1, -1)
	r.value:SetPoint("RIGHT", -4, 0)
	rows[i] = r
	return r
end

local function hostileTarget()
	if not Safe.Value(Safe.Call(UnitExists, "target")) then return false end
	if Safe.Value(Safe.Call(UnitIsDeadOrGhost, "target")) then return false end
	local canAttack = Safe.Value(Safe.Call(UnitCanAttack, "player", "target"))
	return canAttack and true or false
end

local function update()
	if not frame then return end
	local show = hostileTarget() and (InCombatLockdown() or not ns.db.threat.onlyCombat)
	if not ns.db.locked then show = true end
	if not ns.db.threat.enabled then show = false end
	frame:SetShown(show)
	if not show then warned = false return end

	local entries = {}
	for _, unit in ipairs(units()) do
		if Safe.Value(Safe.Call(UnitExists, unit)) then
			local isTanking, status, scaled = Safe.Call(UnitDetailedThreatSituation, unit, "target")
			if scaled ~= nil then
				entries[#entries + 1] = { unit = unit, tanking = isTanking, status = status, pct = scaled }
			end
		end
	end
	-- Ordina solo se i valori sono leggibili.
	local sortable = true
	for _, e in ipairs(entries) do if Safe.IsSecret(e.pct) then sortable = false break end end
	if sortable then table.sort(entries, function(a, b) return (a.pct or 0) > (b.pct or 0) end) end

	local shown = 0
	for _, e in ipairs(entries) do
		if shown >= MAX_ROWS then break end
		shown = shown + 1
		local r = row(shown)
		pcall(r.SetValue, r, e.pct)
		local cr, cg, cb = classColor(e.unit)
		local tanking = Safe.Value(e.tanking)
		local status = Safe.Value(e.status)
		if tanking then
			r:SetStatusBarColor(0.9, 0.25, 0.25)
		elseif status and status >= 1 then
			r:SetStatusBarColor(0.95, 0.75, 0.25)
		else
			r:SetStatusBarColor(cr * 0.8, cg * 0.8, cb * 0.8)
		end
		local name = Safe.Value(Safe.Call(UnitName, e.unit))
		r.name:SetText(e.unit == "player" and "Tu" or name or "")
		if not pcall(r.value.SetFormattedText, r.value, "%d%%", e.pct) then r.value:SetText("") end
		r:Show()

		-- Avviso quando il mostro sta per passare a te.
		if e.unit == "player" and not Safe.IsSecret(e.pct) and ns.db.threat.warn then
			local pct = e.pct or 0
			if pct >= 90 and not tanking and not warned then
				warned = true
				if RaidNotice_AddMessage and RaidWarningFrame then
					RaidNotice_AddMessage(RaidWarningFrame, "Minaccia alta: rallenta!", { r = 1, g = 0.8, b = 0.2 })
				end
				if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
			elseif pct < 75 then
				warned = false
			end
		end
	end
	for i = shown + 1, #rows do rows[i]:Hide() end
	if shown == 0 and ns.db.locked then frame:Hide() end
	frame:SetHeight(26 + math.max(shown, 1) * (ROW_H + 2))
end

local function build()
	frame = CreateFrame("Frame", "AFOThreat", UIParent)
	frame:SetSize(190, 44)
	frame:SetFrameStrata("LOW")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		if not ns.db.locked or IsShiftKeyDown() then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.db.threat.point = ns.SavePoint(self)
	end)
	ns.RestorePoint(frame, ns.db.threat.point, { "CENTER", UIParent, "CENTER", 280, -290 })
	Theme.Panel(frame)
	Theme.Shadow(frame)
	local title = frame:CreateFontString(nil, "OVERLAY")
	title:SetFont(Theme.fontBold, 11, "")
	title:SetPoint("TOPLEFT", 6, -5)
	local m = Theme.colors.muted
	title:SetTextColor(m[1], m[2], m[3])
	title:SetText("Minaccia")
	ns.RegisterMover(frame, "Minaccia")
	ns.Listen("POSITIONS_RESET", function()
		ns.db.threat.point = nil
		ns.RestorePoint(frame, nil, { "CENTER", UIParent, "CENTER", 280, -290 })
	end)
	frame:Hide()
	local elapsed = 0
	local ticker = CreateFrame("Frame")
	ticker:SetScript("OnUpdate", function(_, e)
		elapsed = elapsed + e
		if elapsed < 0.3 then return end
		elapsed = 0
		-- Fuori dal combattimento e senza bersaglio non c'è minaccia da calcolare.
		if not InCombatLockdown() and not UnitExists("target") then
			if frame and frame:IsShown() and ns.db.locked then frame:Hide() end
			return
		end
		local ok, err = pcall(update)
		if not ok then geterrorhandler()(err) end
	end)
end

ns.OnLogin(function()
	if not UnitDetailedThreatSituation then return end
	build()
end)
ns.Listen("LOCK_CHANGED", function() if frame then pcall(update) end end)

ns.Toggle("Combattimento", "Threat meter (minaccia sul bersaglio)", "threat", "enabled", function() if frame then pcall(update) end end)
ns.Toggle("Combattimento", "Mostralo solo in combattimento", "threat", "onlyCombat")
ns.Toggle("Combattimento", "Avviso a schermo quando stai per prendere aggro", "threat", "warn")
