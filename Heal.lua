--------------------------------------------------------------------------------
-- All For One: Retail: griglia delle cure
--   Il gruppo in caselle: ci clicchi sopra e lanci la cura su quella persona,
--   senza cambiare bersaglio (come HealBot e VuhDo). Ogni specializzazione ha
--   le sue combinazioni di tasto del mouse e Shift, Ctrl, Alt.
--   Le caselle sono pulsanti sicuri del gioco: in combattimento funzionano, ma
--   le combinazioni si cambiano solo fuori.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Heal = {}
ns.Heal = Heal

local SIZES = { { 66, 32 }, { 82, 40 }, { 100, 50 } }
local MODS = { { "", "Nessuno" }, { "shift-", "Shift" }, { "ctrl-", "Ctrl" }, { "alt-", "Alt" } }
local BUTTONS = { "Sinistro", "Destro", "Centrale", "Tasto 4", "Tasto 5" }
local GAP = 3

local holder, header, editor
local cells = {}

local function specInfo()
	local index = Safe.Call(C_SpecializationInfo.GetSpecialization)
	if not index then return end
	local id, name, _, _, role = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, index)
	return id, name, role
end

--------------------------------------------------------------------------------
-- Combinazioni: consigliate per ogni guaritore, poi le cambi come vuoi.
-- Una magia che non hai ancora imparato lascia la casella libera.
--------------------------------------------------------------------------------

local SUGGESTED = {
	[105] = { ["1"] = 774, ["2"] = 8936, ["3"] = 88423, ["shift-1"] = 48438, ["shift-2"] = 18562, ["ctrl-1"] = 33763, ["ctrl-2"] = 102342 }, -- Druido Rigenerazione
	[65] = { ["1"] = 19750, ["2"] = 20473, ["3"] = 4987, ["shift-1"] = 82326, ["shift-2"] = 85673, ["ctrl-1"] = 6940, ["ctrl-2"] = 633 }, -- Paladino Sacro
	[256] = { ["1"] = 2061, ["2"] = 17, ["3"] = 527, ["shift-1"] = 47540, ["shift-2"] = 194509, ["ctrl-2"] = 33206 }, -- Sacerdote Disciplina
	[257] = { ["1"] = 2061, ["2"] = 2050, ["3"] = 527, ["shift-1"] = 139, ["shift-2"] = 33076, ["ctrl-1"] = 2060, ["ctrl-2"] = 47788 }, -- Sacerdote Sacro
	[264] = { ["1"] = 77472, ["2"] = 61295, ["3"] = 77130, ["shift-1"] = 1064, ["shift-2"] = 8004, ["ctrl-1"] = 974 }, -- Sciamano Rigenerazione
	[270] = { ["1"] = 116670, ["2"] = 115151, ["3"] = 115450, ["shift-1"] = 124682, ["shift-2"] = 115175, ["ctrl-2"] = 116849 }, -- Monaco Misticismo
	[1468] = { ["1"] = 361469, ["2"] = 366155, ["3"] = 360823, ["shift-1"] = 364343, ["shift-2"] = 360995, ["ctrl-2"] = 357170 }, -- Evocatore Conservazione
}

local function known(spell) return Safe.Call(C_SpellBook.IsSpellKnownOrInSpellBook, spell) and true or false end

-- La magia di una combinazione, oppure nil.
function Heal.Bind(combo)
	local spec = specInfo()
	if not spec then return end
	local mine = ns.char.binds[spec]
	local spell = mine and mine[combo]
	if spell == nil then spell = SUGGESTED[spec] and SUGGESTED[spec][combo] end
	return spell and known(spell) and spell or nil
end

local function setBind(combo, spell)
	local spec = specInfo()
	if not spec then return end
	ns.char.binds[spec] = ns.char.binds[spec] or {}
	ns.char.binds[spec][combo] = spell
	Heal.Apply()
end

-- Senza magia: sinistro = bersaglio, destro = menu. Alt li tiene sempre a
-- portata di mano, se non ci metti altro.
local function plain(button)
	if button == 1 then return "target" end
	if button == 2 then return "togglemenu" end
end

local function bindCell(cell)
	cell.bound = cell.bound or {}
	for _, m in ipairs(MODS) do
		for b = 1, #BUTTONS do
			local spell = Heal.Bind(m[1] .. b)
			if cell.bound[m[1] .. b] ~= (spell or 0) then
				cell.bound[m[1] .. b] = spell or 0
				cell:SetAttribute(m[1] .. "type" .. b, spell and "spell" or plain(b))
				cell:SetAttribute(m[1] .. "spell" .. b, spell)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Una casella
--------------------------------------------------------------------------------

local function drawHealth(c)
	local unit = c.unit
	local max = UnitHealthMax(unit)
	c.health:SetMinMaxValues(0, max)
	c.health:SetValue(UnitHealth(unit))
	c.incoming:SetMinMaxValues(0, max)
	local heal = UnitGetIncomingHeals(unit)
	if Safe.IsSecret(heal) or heal then c.incoming:SetValue(heal) else c.incoming:SetValue(0) end
	if Safe.Value(UnitIsConnected(unit)) == false then
		c.state:SetText("Offline")
	elseif Safe.Value(UnitIsDeadOrGhost(unit)) then
		c.state:SetText("|cffff5555Morto|r")
	else
		c.state:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
	end
end

local function drawPower(c)
	-- La barra del mana serve solo per i guaritori.
	local show = ns.db.heal.power and Safe.Value(UnitGroupRolesAssigned(c.unit)) == "HEALER"
	c.power:SetShown(show or false)
	if not show then return end
	c.power:SetMinMaxValues(0, UnitPowerMax(c.unit, Enum.PowerType.Mana))
	c.power:SetValue(UnitPower(c.unit, Enum.PowerType.Mana))
end

local ROLE = { TANK = "|cff5fa8ff", HEALER = "|cff55dd77" }

local function drawInfo(c)
	local _, class = UnitClass(c.unit)
	c.health:SetStatusBarColor(Theme.Class(class))
	local role = Safe.Value(UnitGroupRolesAssigned(c.unit))
	c.name:SetFormattedText("%s%s", ROLE[role] or "|cffffffff", (UnitName(c.unit)))
end

local function drawThreat(c)
	local state = Safe.Value(UnitThreatSituation(c.unit))
	if state and state >= 2 then c.edge:SetBackdropBorderColor(0.95, 0.25, 0.2, 1)
	elseif Safe.Value(UnitIsUnit(c.unit, "target")) then c.edge:SetBackdropBorderColor(1, 0.82, 0, 1)
	else c.edge:SetBackdropBorderColor(0, 0, 0, 0.9) end
end

local function drawCell(c)
	if not c.unit or not UnitExists(c.unit) then return end
	Safe.Call(drawInfo, c)
	Safe.Call(drawHealth, c)
	Safe.Call(drawPower, c)
	Safe.Call(drawThreat, c)
end

local EVENTS = {
	UNIT_HEALTH = drawHealth, UNIT_MAXHEALTH = drawHealth, UNIT_HEAL_PREDICTION = drawHealth, UNIT_CONNECTION = drawCell,
	UNIT_POWER_UPDATE = drawPower, UNIT_MAXPOWER = drawPower, UNIT_NAME_UPDATE = drawInfo, UNIT_THREAT_SITUATION_UPDATE = drawThreat,
}

-- Le icone: a destra le tue cure nel tempo, al centro il maleficio dissolvibile.
local function addAuras(c)
	if c.hots then return end
	c.hots = ns.AuraIcons(c.art, { filter = "HELPFUL|PLAYER|RAID_IN_COMBAT", max = 4, size = 13, width = 62, corner = "TOPRIGHT", left = true,
		point = { "TOPRIGHT", c.art, "TOPRIGHT", -2, -2 } })
	c.dispel = ns.AuraIcons(c.art, { filter = "HARMFUL|RAID_PLAYER_DISPELLABLE", max = 1, size = 18, corner = "CENTER",
		point = { "CENTER", c.art, "CENTER", 0, 0 } })
end

local function setUnit(c, unit)
	if c.unit == unit then return end
	c.unit = unit
	c.events:UnregisterAllEvents()
	if not unit then return end
	for event in pairs(EVENTS) do c.events:RegisterUnitEvent(event, unit) end
	addAuras(c)
	for _, a in pairs({ c.hots, c.dispel }) do Safe.Call(a.SetUnit, a, unit) end
	drawCell(c)
end

local function dress(c)
	c.art = CreateFrame("Frame", nil, c)
	c.art:SetAllPoints()
	c.health = Theme.Bar(c.art)
	c.health:SetAllPoints()
	c.health:SetClipsChildren(true)
	c.incoming = CreateFrame("StatusBar", nil, c.health)
	c.incoming:SetStatusBarTexture(Theme.barTexture)
	c.incoming:SetStatusBarColor(0.4, 1, 0.5, 0.4)
	c.incoming:SetPoint("TOPLEFT", c.health:GetStatusBarTexture(), "TOPRIGHT")
	c.incoming:SetPoint("BOTTOMLEFT", c.health:GetStatusBarTexture(), "BOTTOMRIGHT")
	c.power = CreateFrame("StatusBar", nil, c.art)
	c.power:SetStatusBarTexture(Theme.barTexture)
	c.power:SetStatusBarColor(0.25, 0.5, 1)
	c.power:SetHeight(4)
	c.power:SetPoint("BOTTOMLEFT")
	c.power:SetPoint("BOTTOMRIGHT")
	c.power:SetFrameLevel(c.health:GetFrameLevel() + 3)
	c.edge = Theme.Edge(c.art)
	c.name = Theme.Text(c.edge, "GameFontHighlightSmallOutline")
	c.name:SetPoint("TOPLEFT", 5, -5)
	c.name:SetPoint("RIGHT", -4, 0)
	c.state = Theme.Text(c.edge, "GameFontHighlightSmallOutline")
	c.state:SetPoint("BOTTOMLEFT", 5, 6)
	local hl = c:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.12)
	c.events = CreateFrame("Frame")
	c.events:SetScript("OnEvent", function(_, event) if c.unit then Safe.Call(EVENTS[event], c) end end)
	c:HookScript("OnAttributeChanged", function(_, key, value) if key == "unit" then setUnit(c, value) end end)
	c:HookScript("OnShow", drawCell)
	c:SetScript("OnEnter", function(self)
		if InCombatLockdown() or not self.unit then return end
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
		GameTooltip:SetUnit(self.unit)
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", GameTooltip_Hide)
	holder.mover.handle(c)
	setUnit(c, c:GetAttribute("unit"))
end

local function resize()
	local size = SIZES[ns.db.heal.size] or SIZES[2]
	header:SetAttribute("cellW", size[1])
	header:SetAttribute("cellH", size[2])
	for _, c in ipairs(cells) do
		c:SetSize(size[1], size[2])
		c.incoming:SetWidth(size[1])
	end
	holder:SetSize(size[1], 5 * size[2] + 4 * GAP)
	header:SetAttribute("xOffset", 0) -- fa ricalcolare la griglia
end

local function build()
	holder = CreateFrame("Frame", "RetailBetaHealAnchor", UIParent)
	holder:SetSize(82, 212)
	holder:SetFrameStrata("LOW")
	holder.mover = ns.Movable(holder, "heal", "Griglia cure", { "BOTTOMLEFT", UIParent, "BOTTOM", -640, 270 }, "TOPLEFT")
	holder:EnableMouse(false)

	header = CreateFrame("Frame", "RetailBetaHeal", holder, "SecureGroupHeaderTemplate")
	header:SetPoint("TOPLEFT")
	for key, value in pairs({
		template = "SecureActionButtonTemplate", showParty = true, showRaid = true, showPlayer = true, showSolo = true,
		groupBy = "GROUP", groupingOrder = "1,2,3,4,5,6,7,8", groupFilter = "1,2,3,4,5,6,7,8", sortMethod = "INDEX",
		point = "TOP", yOffset = -GAP, unitsPerColumn = 5, maxColumns = 8, columnSpacing = GAP, columnAnchorPoint = "LEFT",
		cellW = SIZES[2][1], cellH = SIZES[2][2],
		initialConfigFunction = [[
			local header = self:GetParent()
			self:SetWidth(header:GetAttribute("cellW"))
			self:SetHeight(header:GetAttribute("cellH"))
		]],
	}) do header:SetAttribute(key, value) end
	-- Tutte e 40 le caselle subito: in combattimento non se ne possono preparare altre.
	header:SetAttribute("startingIndex", -39)
	header:Show()
	header:SetAttribute("startingIndex", 1)
	for i = 1, 40 do
		local c = header:GetAttribute("child" .. i)
		if c then
			cells[#cells + 1] = c
			c:SetAttribute("type", "target")
			c:SetAttribute("useOnKeyDown", false)
			c:RegisterForClicks("AnyUp")
			dress(c)
		end
	end
	-- Fuori portata: più trasparente. Il controllo lo fa il gioco.
	C_Timer.NewTicker(0.3, function()
		if not header:IsVisible() then return end
		for _, c in ipairs(cells) do
			if c.unit and c:IsVisible() then
				if c.unit == "player" or Safe.Value(UnitIsUnit(c.unit, "player")) then c.art:SetAlpha(1)
				else c.art:SetAlphaFromBoolean((UnitInRange(c.unit)), 1, 0.4) end
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- Acceso o spento
--------------------------------------------------------------------------------

function Heal.Active()
	if not ns.Enabled("heal") then return false end
	if ns.db.heal.when == "always" then return true end
	local _, _, role = specInfo()
	return role == "HEALER"
end

function Heal.Apply()
	ns.AfterCombat(function()
		local on = Heal.Active()
		if on and not header then build() end
		local hide = on and ns.db.heal.hideBlizzard
		ns.HideBlizzard(PartyFrame, hide)
		ns.HideBlizzard(CompactRaidFrameContainer, hide)
		if header then
			holder:SetShown(on)
			if on then
				resize()
				for _, c in ipairs(cells) do bindCell(c) drawCell(c) end
				RegisterStateDriver(header, "visibility", ns.db.heal.solo and "[petbattle] hide; show" or "[petbattle] hide; [group] show; hide")
			else
				UnregisterStateDriver(header, "visibility")
			end
		end
		if editor and editor:IsShown() then editor.Draw() end
	end)
end

ns.OnLogin(Heal.Apply)
local later = ns.Throttle(0.5, function() Heal.Apply() end)
for _, e in ipairs({ "PLAYER_SPECIALIZATION_CHANGED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" }) do ns.On(e, later) end
local function all() for _, c in ipairs(cells) do drawCell(c) end end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED" }) do ns.On(e, ns.Throttle(0.2, all)) end
ns.On("PLAYER_TARGET_CHANGED", function() for _, c in ipairs(cells) do if c.unit then Safe.Call(drawThreat, c) end end end)
ns.Listen("LOCK_CHANGED", function(locked) if holder and not InCombatLockdown() then holder:EnableMouse(not locked) end end)

--------------------------------------------------------------------------------
-- Finestra delle combinazioni: trascini una magia dal libro in una casella.
--------------------------------------------------------------------------------

local CW, CH, LW = 92, 54, 66

local function drop(slot)
	if InCombatLockdown() then ns.Print("le cure al click si cambiano fuori dal combattimento.") return end
	local kind, _, _, spell, base = GetCursorInfo()
	if kind ~= "spell" or not spell then return end
	ClearCursor()
	setBind(slot.combo, base or spell)
end

local function buildEditor()
	editor = Theme.Window("RetailBetaHealEditor", "Cure al click")
	editor:SetSize(LW + #BUTTONS * (CW + 5) + 30, 118 + #MODS * (CH + 5))
	editor:SetFrameStrata("DIALOG")
	tinsert(UISpecialFrames, "RetailBetaHealEditor")
	local help = Theme.Text(editor, "GameFontHighlight")
	help:SetPoint("TOPLEFT", 18, -34)
	help:SetText("Apri il libro degli incantesimi e trascina una magia in una casella. Tasto destro: svuota.")
	local slots = {}
	for col, name in ipairs(BUTTONS) do
		local t = Theme.Text(editor, "GameFontNormalSmall")
		t:SetPoint("TOPLEFT", 18 + LW + (col - 1) * (CW + 5), -58)
		t:SetText(name)
	end
	for row, m in ipairs(MODS) do
		local y = -74 - (row - 1) * (CH + 5)
		local t = Theme.Text(editor, "GameFontNormalSmall")
		t:SetPoint("TOPLEFT", 18, y - CH / 2 + 6)
		t:SetText(m[2])
		for col = 1, #BUTTONS do
			local s = CreateFrame("Button", nil, editor)
			s.combo, s.plain = m[1] .. col, plain(col)
			s:SetSize(CW, CH)
			s:SetPoint("TOPLEFT", 18 + LW + (col - 1) * (CW + 5), y)
			local back = s:CreateTexture(nil, "BACKGROUND")
			back:SetAllPoints()
			back:SetColorTexture(1, 1, 1, 0.06)
			local hl = s:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.82, 0, 0.12)
			s.icon = s:CreateTexture(nil, "ARTWORK")
			s.icon:SetSize(26, 26)
			s.icon:SetPoint("TOP", 0, -5)
			s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			s.label = Theme.Text(s)
			s.label:SetJustifyH("CENTER")
			s.label:SetPoint("BOTTOMLEFT", 3, 6)
			s.label:SetPoint("BOTTOMRIGHT", -3, 6)
			s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			s:SetScript("OnReceiveDrag", drop)
			s:SetScript("OnClick", function(self, button)
				if button == "RightButton" then setBind(self.combo, false) else drop(self) end
			end)
			slots[#slots + 1] = s
		end
	end
	editor.title = Theme.Text(editor, nil, Theme.colors.muted)
	editor.title:SetPoint("BOTTOMLEFT", 18, 19)
	Theme.Button(editor, "Rimetti le consigliate", 170, function()
		local spec = specInfo()
		if spec then ns.char.binds[spec] = nil end
		Heal.Apply()
	end):SetPoint("BOTTOMRIGHT", -16, 14)
	function editor.Draw()
		local _, name = specInfo()
		editor.title:SetText("Valgono per: " .. (name or "?"))
		for _, s in ipairs(slots) do
			local spell = Heal.Bind(s.combo)
			s.icon:SetShown(spell ~= nil)
			if spell then
				s.icon:SetTexture((Safe.Call(C_Spell.GetSpellTexture, spell)))
				s.label:SetText(Safe.Call(C_Spell.GetSpellName, spell) or "")
			else
				s.label:SetText(Theme.Muted(s.plain == "target" and "Bersaglio" or s.plain and "Menu" or ""))
			end
		end
	end
	editor:SetScript("OnShow", editor.Draw)
	editor:Hide()
	ns.Movable(editor, "healeditor", "", { "CENTER", UIParent, "CENTER", 0, 60 }, nil, true)
end

function Heal.Edit()
	if not editor then buildEditor() end
	editor:SetShown(not editor:IsShown())
end
ns.Command("cure", "scegli che cosa lancia ogni click sulla griglia", Heal.Edit)

ns.Module({
	key = "heal", where = true, group = "Combattimento", name = "Griglia cure al click", icon = "Interface\\Icons\\Spell_Holy_FlashHeal",
	desc = "Il gruppo in caselle: clicchi su una persona e le lanci la cura. Ogni combinazione di tasto e Shift, Ctrl o Alt è una magia.",
	status = function() return not Heal.Active() and "in attesa: non sei guaritore" or nil end,
	onChange = Heal.Apply,
	options = {
		{ type = "button", label = "Scegli le cure", click = Heal.Edit },
		{ type = "choice", key = "when", label = "Quando mostrarla", values = { { "healer", "Da guaritore" }, { "always", "Sempre" } } },
		{ type = "check", key = "solo", label = "Anche quando sono da solo" },
		{ type = "choice", key = "size", label = "Grandezza", values = { { 1, "Piccola" }, { 2, "Normale" }, { 3, "Grande" } } },
		{ type = "check", key = "power", label = "Mana dei guaritori" },
		{ type = "check", key = "hideBlizzard", label = "Nascondi i riquadri gruppo di Blizzard" },
	},
})
