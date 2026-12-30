--------------------------------------------------------------------------------
-- All For One: Retail: pronti al pull
--   Quando il capogruppo chiede se siete pronti, un riquadro dice che cosa ti
--   manca (cibo, tonico, arma, riparazione), a chi manca il potenziamento della
--   tua classe e chi è morto, scollegato o lontano. Si chiude da solo quando
--   parte lo scontro. Dove il gioco tiene segreti gli effetti, lo dice.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local ICON = { ok = "UI-LFG-ReadyMark", no = "UI-LFG-DeclineMark", unknown = "UI-LFG-PendingMark" }
local FOOD_SPELL, FOOD_ICON = 19705, 136000 -- "Ben Nutrito"
-- Tonici di The War Within e di Midnight.
local FLASKS = { [431971] = true, [431972] = true, [431973] = true, [431974] = true, [432021] = true, [432473] = true,
	[432403] = true, [432430] = true, [432452] = true, [432497] = true, [1235057] = true, [1235108] = true,
	[1235110] = true, [1235111] = true, [1239355] = true }
-- Il potenziamento di gruppo di ogni classe che ne ha uno.
local BUFFS = { MAGE = 1459, PRIEST = 21562, WARRIOR = 6673, DRUID = 1126, EVOKER = 364342, SHAMAN = 462854 }
local SOON = 600 -- secondi: sotto i dieci minuti conviene rinnovare

local frame, ticker
local rows = {}

local function cfg() return ns.db.pull end

local function secretAuras() return Safe.Call(C_Secrets and C_Secrets.ShouldAurasBeSecret) and true or false end

-- Tempo rimasto: nil se non scade o non si sa.
local function left(aura)
	local ends = Safe.Value(aura.expirationTime)
	return ends and ends > 0 and ends - GetTime() or nil
end

local function describe(name, aura)
	if not aura then return "no", name .. ": manca" end
	local time = left(aura)
	if time and time < SOON then return "no", name .. ": scade tra " .. (Theme.Duration(math.max(0, time)) or "poco") end
	return "ok", name
end

local function myAuras()
	local food, flask
	local fed = Safe.Call(C_Spell.GetSpellName, FOOD_SPELL)
	for _, a in ipairs(Safe.Call(C_UnitAuras.GetUnitAuras, "player", "HELPFUL") or {}) do
		local name, icon, id = Safe.Value(a.name), Safe.Value(a.icon), Safe.Value(a.spellId)
		if icon == FOOD_ICON or (fed and name and name:find(fed, 1, true)) then food = a end
		if id and FLASKS[id] then flask = a end
	end
	return food, flask
end

local function weapon()
	for _, e in ipairs(Safe.Call(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot.MainHand) or {}) do
		if e.hasEnchant then return "ok", "Arma" end
	end
	return "no", "Arma: né olio né pietra"
end

local function durability()
	local lowest = 1
	for slot = 1, 18 do
		local now, max = Safe.Call(GetInventoryItemDurability, slot)
		if Safe.Numbers(now, max) and max > 0 then lowest = math.min(lowest, now / max) end
	end
	local percent = math.floor(lowest * 100 + 0.5)
	return percent >= 30 and "ok" or "no", "Equipaggiamento al " .. percent .. "%"
end

local function units()
	local list = {}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do list[i] = "raid" .. i end
	else
		list[1] = "player"
		for i = 1, GetNumSubgroupMembers() do list[#list + 1] = "party" .. i end
	end
	return list
end

-- "Anna, Bruno e altri 3"
local function names(list)
	if #list <= 3 then return table.concat(list, ", ") end
	return list[1] .. ", " .. list[2] .. " e altri " .. (#list - 2)
end

local function nameOf(unit) return Safe.Value(Safe.Call(UnitName, unit)) or "?" end

local function groupBuff(list)
	local spell = BUFFS[select(2, UnitClass("player"))]
	local name = spell and Safe.Call(C_Spell.GetSpellName, spell)
	if not name or not Safe.Call(C_SpellBook.IsSpellKnown, spell) then return end
	if secretAuras() then return "unknown", name end
	local missing = {}
	for _, unit in ipairs(list) do
		if UnitIsConnected(unit) and UnitIsVisible(unit) and not UnitIsDeadOrGhost(unit)
			and not Safe.Call(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL") then
			missing[#missing + 1] = nameOf(unit)
		end
	end
	if #missing == 0 then return "ok", name end
	return "no", name .. ": manca a " .. names(missing)
end

local function group(list)
	local off, dead, far = {}, {}, {}
	for _, unit in ipairs(list) do
		if not UnitIsConnected(unit) then off[#off + 1] = nameOf(unit)
		elseif Safe.Value(UnitIsDeadOrGhost(unit)) then dead[#dead + 1] = nameOf(unit)
		elseif not UnitIsVisible(unit) then far[#far + 1] = nameOf(unit) end
	end
	local text = {}
	if #dead > 0 then text[#text + 1] = "Morti: " .. names(dead) end
	if #off > 0 then text[#text + 1] = "Scollegati: " .. names(off) end
	if #far > 0 then text[#text + 1] = "Lontani: " .. names(far) end
	return text
end

-- Elenco di { stato, testo }.
local function check()
	local out = {}
	local function add(state, text) if state then out[#out + 1] = { state, text } end end
	local hidden = secretAuras()
	local food, flask
	if not hidden then food, flask = myAuras() end
	if cfg().food then if hidden then add("unknown", "Cibo") else add(describe("Cibo", food)) end end
	if cfg().flask then if hidden then add("unknown", "Tonico") else add(describe("Tonico", flask)) end end
	if cfg().weapon then add(weapon()) end
	add(durability())
	local list = units()
	if cfg().buff then add(groupBuff(list)) end
	local problems = group(list)
	for _, text in ipairs(problems) do add("no", text) end
	if #problems == 0 and #list > 1 then add("ok", "Gruppo al completo") end
	return out, hidden
end
ns.Pull = { Check = check }

--------------------------------------------------------------------------------
-- Riquadro
--------------------------------------------------------------------------------

local WIDTH, ROW = 270, 20

local function rowAt(i)
	local r = rows[i]
	if r then return r end
	r = { icon = frame:CreateTexture(nil, "ARTWORK"), text = Theme.Text(frame, "GameFontHighlight") }
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("TOPLEFT", 12, -30 - (i - 1) * ROW)
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.text:SetWidth(WIDTH - 48)
	rows[i] = r
	return r
end

local function hide()
	if ticker then ticker:Cancel() ticker = nil end
	if frame then frame:Hide() end
end

-- quiet: si mostra solo se c'è qualcosa da sistemare.
local function draw(quiet)
	local list, hidden = check()
	local missing = 0
	for _, e in ipairs(list) do if e[1] == "no" then missing = missing + 1 end end
	for i, e in ipairs(list) do
		local r = rowAt(i)
		r.icon:SetAtlas(ICON[e[1]])
		r.text:SetText(e[2])
		r.text:SetTextColor(1, e[1] == "no" and 0.45 or 1, e[1] == "no" and 0.4 or 1)
		r.icon:Show()
		r.text:Show()
	end
	for i = #list + 1, #rows do
		rows[i].icon:Hide()
		rows[i].text:Hide()
	end
	frame.title:SetText(missing == 0 and "Tutto pronto" or missing == 1 and "Manca una cosa" or "Mancano " .. missing .. " cose")
	frame.note:SetShown(hidden)
	frame:SetHeight(38 + #list * ROW + (hidden and 18 or 0))
	frame:SetShown(missing > 0 or not quiet)
end

local function build()
	frame = Theme.Panel("RetailBetaPull", UIParent, 0.9)
	frame:SetWidth(WIDTH)
	frame:SetFrameStrata("DIALOG")
	frame.title = Theme.Text(frame, "GameFontNormal")
	frame.title:SetPoint("TOPLEFT", 12, -10)
	frame.note = Theme.Text(frame, "GameFontHighlightSmall", Theme.colors.muted)
	frame.note:SetPoint("BOTTOMLEFT", 12, 9)
	frame.note:SetText("Qui il gioco nasconde gli effetti attivi.")
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonNoScripts")
	close:SetSize(20, 20)
	close:SetPoint("TOPRIGHT", -4, -4)
	close:SetScript("OnClick", hide)
	frame:Hide()
	ns.Movable(frame, "pull", "Pronti al pull", { "CENTER", UIParent, "CENTER", 0, 170 }, "TOPLEFT", true)
end

local function show(seconds, quiet)
	if InCombatLockdown() then return end
	if not frame then build() end
	hide()
	local ends = GetTime() + seconds
	draw(quiet)
	-- Si aggiorna da solo: mangi, e la riga diventa verde.
	ticker = C_Timer.NewTicker(1, function()
		if GetTime() >= ends then hide() else draw(quiet) end
	end)
end

ns.On("READY_CHECK", function(_, _, time)
	if ns.Enabled("pull") then show((Safe.Value(time) or 35) + 10, cfg().quiet) end
end)
ns.On("PLAYER_REGEN_DISABLED", hide)
ns.Command("pull", "controlla se sei pronto per il pull", function() show(60) end)

ns.Module({
	key = "pull", group = "Combattimento", name = "Pronti al pull", icon = "Interface\\Icons\\INV_Potion_54",
	desc = "Alla richiesta di pronti ti dice che cosa manca a te e chi del gruppo è morto, scollegato o lontano.",
	onChange = function(on) if not on then hide() end end,
	options = {
		{ type = "button", label = "Controlla adesso", click = function() show(60) end },
		{ type = "check", key = "quiet", label = "Mostralo solo se manca qualcosa" },
		{ type = "check", key = "food", label = "Cibo" },
		{ type = "check", key = "flask", label = "Tonico" },
		{ type = "check", key = "weapon", label = "Olio o pietra sull'arma" },
		{ type = "check", key = "buff", label = "Potenziamento della mia classe" },
	},
})
