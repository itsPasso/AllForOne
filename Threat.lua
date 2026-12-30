--------------------------------------------------------------------------------
-- All For One: Retail: barra della minaccia
--   Poche righe sul bersaglio: i primi per minaccia e poi tu, con la tua
--   posizione, se sei più in basso. Niente avvisi, suoni o lampeggi: solo il
--   tuo numero cambia colore. 100% = il nemico passa a te.
--   Con alcuni boss il gioco nasconde i valori: restano le barre, ma l'ordine
--   segue solo chi ha il nemico addosso.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local ROW, WIDTH = 17, 190
local frame
local rows = {}

-- Il nemico da guardare: il tuo bersaglio, o quello di chi stai curando.
local function enemy()
	for _, unit in ipairs({ "target", "targettarget" }) do
		if UnitExists(unit) and Safe.Value(UnitCanAttack("player", unit)) and not Safe.Value(UnitIsDeadOrGhost(unit)) then return unit end
	end
end

local function units()
	local list = { "player" }
	if IsInRaid() then
		local me = Safe.Value(UnitInRaid("player"))
		for i = 1, GetNumGroupMembers() do if i ~= me then list[#list + 1] = "raid" .. i end end
	else
		if UnitExists("pet") then list[2] = "pet" end
		for i = 1, GetNumSubgroupMembers() do
			list[#list + 1] = "party" .. i
			if UnitExists("partypet" .. i) then list[#list + 1] = "partypet" .. i end
		end
	end
	return list
end

local function collect(mob)
	local list = {}
	for i, unit in ipairs(units()) do
		local _, status, scaled, _, raw = Safe.Call(UnitDetailedThreatSituation, unit, mob)
		if Safe.IsSecret(scaled) or scaled then
			local state = Safe.Value(status) or Safe.Value(Safe.Call(UnitThreatSituation, unit, mob)) or 0
			list[#list + 1] = { unit = unit, scaled = scaled, raw = Safe.Value(raw), state = state, index = i, me = unit == "player" }
		end
	end
	local known = true
	for _, e in ipairs(list) do known = known and e.raw ~= nil end
	table.sort(list, function(a, b)
		if known and a.raw ~= b.raw then return a.raw > b.raw end
		if a.state ~= b.state then return a.state > b.state end
		return a.index < b.index
	end)
	return list, known
end

local function rowAt(i)
	local r = rows[i]
	if r then return r end
	r = Theme.Bar(frame)
	r:SetMinMaxValues(0, 100)
	r:SetHeight(ROW - 2)
	r:SetPoint("TOPLEFT", 5, -5 - (i - 1) * ROW)
	r:SetPoint("RIGHT", -5, 0)
	rows[i] = r
	return r
end

local function drawRow(r, e, rank)
	r:SetValue(e.scaled)
	local _, class = UnitClass(e.unit)
	r:SetStatusBarColor(Theme.Class(class))
	if rank then r.left:SetFormattedText("%d. %s", rank, (UnitName(e.unit))) else r.left:SetText((UnitName(e.unit))) end
	r.left:SetTextColor(1, e.me and 0.82 or 1, e.me and 0 or 1)
	r.right:SetFormattedText("%.0f%%", e.scaled)
	-- Solo la tua riga si colora, e solo se non sei tu il tank.
	local red, green, blue = 1, 1, 1
	local p = Safe.Value(e.scaled)
	if e.me and p and Safe.Value(UnitGroupRolesAssigned("player")) ~= "TANK" then
		if p >= 90 then red, green, blue = 1, 0.35, 0.3 elseif p >= 70 then red, green, blue = 1, 0.75, 0.2 end
	end
	r.right:SetTextColor(red, green, blue)
	r:Show()
end

local function draw()
	if not frame then return end
	local unlocked = not ns.db.locked
	local mob = ns.Enabled("threat") and (ns.db.threat.solo or IsInGroup()) and enemy()
	local list, known = {}, false
	if mob then list, known = collect(mob) end
	if not ns.Enabled("threat") or (#list == 0 and not unlocked) then frame:Hide() return end
	local top = ns.db.threat.rows
	local shown = math.min(#list, top + 1)
	local mine
	for i, e in ipairs(list) do if e.me then mine = i end end
	for i = 1, shown do
		local index = i
		if i == shown and mine and mine > shown then index = mine end
		drawRow(rowAt(i), list[index], known and index)
	end
	for i = shown + 1, #rows do rows[i]:Hide() end
	frame:SetHeight(10 + math.max(shown, 1) * ROW - 2)
	frame:Show()
end
local request = ns.Throttle(0.3, draw)

local function apply()
	if ns.Enabled("threat") and not frame then
		frame = Theme.Panel("RetailBetaThreat", UIParent, 0.5)
		frame:SetSize(WIDTH, 10 + ROW)
		frame:SetFrameStrata("LOW")
		ns.Movable(frame, "threat", "Minaccia", { "BOTTOM", UIParent, "BOTTOM", 0, 330 }, "BOTTOMLEFT")
		frame:EnableMouse(false)
		frame:Hide()
	end
	draw()
end

ns.OnLogin(apply)
ns.Listen("LOCK_CHANGED", function(locked)
	if frame then frame:EnableMouse(not locked) end
	draw()
end)
for _, e in ipairs({ "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do
	ns.On(e, request)
end

ns.Module({
	key = "threat", where = true, group = "Combattimento", name = "Minaccia", icon = "Interface\\Icons\\Ability_Physical_Taunt",
	desc = "Una barretta con i primi per minaccia sul bersaglio. Se sei più in basso, l'ultima riga sei tu con la tua posizione. Nessun avviso.",
	onChange = apply,
	options = {
		{ type = "choice", key = "rows", label = "Quanti mostrarne", values = { { 2, "2 + io" }, { 3, "3 + io" }, { 4, "4 + io" } } },
		{ type = "check", key = "solo", label = "Anche da solo", note = "Utile se hai un famiglio che tiene i nemici." },
	},
})
