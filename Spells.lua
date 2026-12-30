--------------------------------------------------------------------------------
-- All For One: Retail: riempi le barre
--   Mette le magie nelle barre in base a classe, specializzazione e livello.
--   L'ordine è quello della rotazione assistita di Blizzard, dalla magia più
--   urgente; potenti, difese, controllo e preparazione vanno nelle altre barre.
--   Quando impari qualcosa propone di aggiungerlo.
--
--   Regole: si usano solo le barre visibili; macro, oggetti, cavalcature e
--   tutto ciò che non è una magia di classe resta dov'è; prima di cambiare si
--   salva com'era, così si può annullare. Mai in combattimento.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Fill = {}
ns.Fill = Fill

local BANK = Enum.SpellBookSpellBank.Player
local TYPE = Enum.SpellBookItemType

-- Barre di Blizzard: pagina delle azioni, pulsanti, nome dei tasti.
local BARS = {
	{ page = 1, name = "Barra 1", frame = "MainActionBar", key = "ACTIONBUTTON" },
	{ page = 6, name = "Barra 2", frame = "MultiBarBottomLeft", key = "MULTIACTIONBAR1BUTTON" },
	{ page = 5, name = "Barra 3", frame = "MultiBarBottomRight", key = "MULTIACTIONBAR2BUTTON" },
	{ page = 3, name = "Barra 4", frame = "MultiBarRight", key = "MULTIACTIONBAR3BUTTON" },
	{ page = 4, name = "Barra 5", frame = "MultiBarLeft", key = "MULTIACTIONBAR4BUTTON" },
	{ page = 13, name = "Barra 6", frame = "MultiBar5", key = "MULTIACTIONBAR5BUTTON" },
	{ page = 14, name = "Barra 7", frame = "MultiBar6", key = "MULTIACTIONBAR6BUTTON" },
	{ page = 15, name = "Barra 8", frame = "MultiBar7", key = "MULTIACTIONBAR7BUTTON" },
}
local OTHERS = { "Bartender4", "Dominos", "ElvUI" }
local ROWS = { "rotazione", "potenti e difese", "controllo e movimento", "preparazione" }

-- In forma il druido vede un'altra barra 1; lo stesso il ladro in Furtività.
local CAT, BEAR, OWL, STEALTH = 7, 9, 10, 7
local FORMS = {
	{ page = CAT, name = "Felino", needs = { 768 }, spells = { 1822, 5221, 1079, 22568, 106785, 106830, 5217, 1850, 5215 } },
	{ page = BEAR, name = "Orso", needs = { 5487 }, spells = { 33917, 77758, 213764, 6807, 192081, 22842, 6795, 99, 106839 } },
	{ page = OWL, name = "Lunagufo", needs = { 24858, 197625 }, spells = { 93402, 8921, 197626, 197628, 5176 } },
}
local NO_FORM = { 8936, 774, 18562, 48438, 8921, 93402, 5176 }
local HOME = { [102] = OWL, [103] = CAT, [104] = BEAR }
local OPENERS = { 1833, 6770 } -- Colpo Basso e Tramortimento

local win, popup

local function cfg() return ns.db.fill end

--------------------------------------------------------------------------------
-- Dati: tipo di ogni magia e rotazioni
--------------------------------------------------------------------------------

local lists = {}
local function numbers(text)
	if not text then return {} end
	if not lists[text] then
		local t = {}
		for id in text:gmatch("%d+") do t[#t + 1] = tonumber(id) end
		lists[text] = t
	end
	return lists[text]
end

local kinds, rank
local function kindOf(id)
	if not kinds then
		kinds, rank = {}, {}
		for kind, text in pairs(ns.SpellKinds) do
			for i, spell in ipairs(numbers(text)) do kinds[spell], rank[spell] = kind, i end
		end
	end
	return kinds[id]
end

local anywhere
local function inSomeRotation(id)
	if not anywhere then
		anywhere = {}
		for _, text in pairs(ns.Rotation) do for _, spell in ipairs(numbers(text)) do anywhere[spell] = true end end
	end
	return anywhere[id]
end

local function me()
	local index = Safe.Call(C_SpecializationInfo.GetSpecialization)
	local spec, name, _, _, role = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, index or 0)
	local className, class, classID = UnitClass("player")
	return spec, name ~= "" and name or className, role, class, classID
end

-- Prima di scegliere una specializzazione valgono le rotazioni di tutta la classe.
local function rotationOf(spec, class, classID)
	if ns.Rotation[spec] then
		local list, seen = {}, {}
		for _, id in ipairs(numbers(ns.Rotation[spec])) do list[#list + 1], seen[id] = id, true end
		-- Magie di una patch più nuova dei nostri dati: le dice il gioco.
		for _, id in ipairs(Safe.Call(C_AssistedCombat and C_AssistedCombat.GetRotationSpells) or {}) do
			if not seen[id] then list[#list + 1] = id end
		end
		return list
	end
	if class == "DRUID" then return NO_FORM end
	local list = {}
	for i = 1, 4 do
		for _, id in ipairs(numbers(ns.Rotation[Safe.Call(GetSpecializationInfoForClassID, classID, i) or 0])) do list[#list + 1] = id end
	end
	return list
end

--------------------------------------------------------------------------------
-- Il libro degli incantesimi: solo le magie attive della specializzazione in uso
--------------------------------------------------------------------------------

local function readBook()
	local book = { list = {}, byID = {}, byName = {}, flyouts = {} }
	for line = 1, Safe.Call(C_SpellBook.GetNumSpellBookSkillLines) or 0 do
		local info = Safe.Call(C_SpellBook.GetSpellBookSkillLineInfo, line)
		if info and not info.offSpecID and not info.isGuild and not info.shouldHide then
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local s = Safe.Call(C_SpellBook.GetSpellBookItemInfo, slot, BANK)
				if s and not s.isPassive and not s.isOffSpec then
					if s.itemType == TYPE.Spell then
						local e = { id = s.actionID, now = s.spellID or s.actionID, name = s.name, icon = s.iconID, general = line == 1 }
						book.list[#book.list + 1] = e
						book.byID[e.id], book.byID[e.now] = e, e
						if e.name then book.byName[e.name] = book.byName[e.name] or e end
					elseif s.itemType == TYPE.Flyout and line > 1 then
						local e = { id = "f" .. s.actionID, flyout = s.actionID, slot = slot, name = s.name, icon = s.iconID }
						book.list[#book.list + 1], book.flyouts[s.actionID] = e, e
					elseif s.itemType == TYPE.FutureSpell and line > 1 then
						local level = Safe.Call(C_SpellBook.GetSpellBookItemLevelLearned, slot, BANK) or 0
						if level > UnitLevel("player") and (not book.next or level < book.next.level) then
							book.next = { name = s.name, level = level }
						end
					end
				end
			end
		end
	end
	return book
end

-- Un talento può sostituire una magia: si cerca per numero, per magia di base e
-- infine per nome.
local function find(book, id)
	if not id then return end
	return book.byID[id] or book.byID[Safe.Call(C_Spell.GetBaseSpell, id) or 0] or book.byName[Safe.Call(C_Spell.GetSpellName, id) or 0]
end

-- Assegna a ogni magia la fila (1-4) e il posto nella fila.
local function sortBook(book, spec, role, class, classID)
	local order = 0
	local function put(e, row, kind)
		if not e or e.row or e.general and kind ~= "r" then return end
		order = order + 1
		e.row, e.order, e.kind = row, order, kind
	end
	local rotation = rotationOf(spec, class, classID)
	-- "Mai nelle barre" vale anche per una magia sostituita da un talento.
	for _, e in ipairs(book.list) do
		local kind = kindOf(e.id) or kindOf(e.now)
		if kind == "x" then e.skip = true end
		-- Il gioco elenca anche una per una le magie dei pulsanti a ventaglio
		-- (famigli, demoni, veleni): basta il ventaglio.
		if not e.flyout and (not kind or kind == "p") then
			for id, f in pairs(book.flyouts) do
				if Safe.Call(C_Flyout.FlyoutHasSpell, id, e.id) then
					e.skip = true
					if kind then f.useful = true end
				end
			end
		end
	end
	if role == "HEALER" then
		for _, id in ipairs(numbers(ns.Heals[spec])) do put(find(book, id), 1, "h") end
	end
	local home = HOME[spec]
	for _, id in ipairs(rotation) do
		local kind = kindOf(id)
		local e = find(book, id)
		if kind ~= "p" and kind ~= "b" then put(e, 1, "rot") elseif e then e.hint = kind end
	end
	-- Il resto, tipo per tipo.
	local left = {}
	for _, e in ipairs(book.list) do
		if not e.row and not e.skip and not e.flyout then
			local id = kindOf(e.now) and e.now or e.id
			e.kind, e.rank = kindOf(id) or e.hint, rank[id] or 0
			if not e.kind and not e.general then e.kind = (inSomeRotation(e.now) or inSomeRotation(e.id)) and "o" or "n" end
			if e.kind and (not e.general or e.kind == "r") then left[#left + 1] = e end
		end
	end
	table.sort(left, function(a, b) return a.rank ~= b.rank and a.rank < b.rank or a.rank == b.rank and tostring(a.id) < tostring(b.id) end)
	local function all(kind, row) for _, e in ipairs(left) do if e.kind == kind then put(e, row, kind) end end end
	if role == "TANK" then all("a", 1) end
	for _, kind in ipairs({ "b", "i", "d", "a", "r" }) do all(kind, 2) end
	for _, kind in ipairs({ "c", "m", "u" }) do all(kind, 3) end
	-- I ventagli di portali, aspetti e simili restano nel libro.
	for _, e in ipairs(book.list) do if e.useful then put(e, 4, "p") end end
	all("p", 4)
	-- In fondo, se resta posto: magie che i nostri dati non conoscono e danni che
	-- la rotazione di questa specializzazione non usa.
	all("n", 1)
	all("o", 4)
	return home
end

--------------------------------------------------------------------------------
-- Le barre
--------------------------------------------------------------------------------

local function visibleBars()
	local shown = { Safe.Call(GetActionBarToggles) }
	for _, name in ipairs(OTHERS) do
		if C_AddOns.IsAddOnLoaded(name) then shown = { true, true, true, true } end
	end
	local list = {}
	for i, b in ipairs(BARS) do
		if i == 1 or shown[i - 1] then
			local frame, keys = _G[b.frame], 0
			local count = frame and Safe.Value(frame.numButtonsShowable) or 12
			for n = 1, 12 do if Safe.Call(GetBindingKey, b.key .. n) then keys = keys + 1 end end
			list[#list + 1] = { page = b.page, name = b.name, key = b.key, count = math.min(12, count), keys = i == 1 and 99 or keys, index = i }
		end
	end
	-- Le magie importanti vanno dove ci sono già dei tasti.
	table.sort(list, function(a, b) if a.keys ~= b.keys then return a.keys > b.keys end return a.index < b.index end)
	return list
end

-- Che cosa c'è in una casella: vuota, magia nostra (e), magia dimenticata, altro.
local function readSlot(book, slot)
	local kind, id, sub = Safe.Call(GetActionInfo, slot)
	kind, id, sub = Safe.Value(kind), Safe.Value(id), Safe.Value(sub)
	if not kind then return { empty = true } end
	if kind == "spell" and sub ~= "assistedcombat" then
		local e = find(book, id)
		if e then return { spell = e, ours = e.row ~= nil } end
		return { ours = not Safe.Call(C_SpellBook.IsSpellKnownOrInSpellBook, id) }
	end
	if kind == "flyout" then
		local e = book.flyouts[id]
		return { spell = e, ours = e ~= nil and e.row ~= nil }
	end
	-- Una macro che lancia una magia: quella magia c'è già.
	return { spell = kind == "macro" and sub == "spell" and find(book, id) or nil }
end

local function slotOf(page, i) return (page - 1) * 12 + i end

-- Il piano: slot -> magia da mettere, oppure false per svuotare. onlyNew riempie
-- solo le caselle vuote e non sposta niente.
function Fill.Plan(onlyNew, only)
	local spec, name, role, class, classID = me()
	local book = readBook()
	local home = sortBook(book, spec, role, class, classID)
	local out = ns.char.fill[spec or 0] and ns.char.fill[spec or 0].out or {}
	local plan = { set = {}, now = {}, lines = {}, left = {}, missing = {}, book = book, name = name, spec = spec, role = role, out = 0 }
	local bars = visibleBars()
	local free = {}

	-- La barra 1 di chi combatte in forma è quella della forma.
	local mainPage = bars[1].page
	local forms = {}
	if class == "DRUID" then
		for _, f in ipairs(FORMS) do
			for _, need in ipairs(f.needs) do
				if find(book, need) and forms[#forms] ~= f then forms[#forms + 1] = f end
			end
		end
		for _, f in ipairs(forms) do if f.page == home then mainPage = f.page end end
	end

	local placed = {}
	local function open(page, count)
		local list = {}
		for i = 1, count do
			local slot = slotOf(page, i)
			local s = readSlot(book, slot)
			plan.now[slot] = s
			if s.empty or (s.ours and not onlyNew) then list[#list + 1] = slot
			elseif s.spell then placed[s.spell] = true end
		end
		return list
	end
	for k, b in ipairs(bars) do
		local page = k == 1 and mainPage or b.page
		plan.lines[k] = { page = page, name = b.name, note = k == 1 and page ~= b.page and "rotazione, in forma" or k == 1 and role == "HEALER" and "cure e rotazione" or ROWS[k], key = b.key, count = b.count }
		free[k] = open(page, b.count)
	end

	local rows = { {}, {}, {}, {} }
	for _, e in ipairs(book.list) do
		if e.row then
			if out[e.id] then plan.out = plan.out + 1
			elseif not placed[e] and (not only or only[e.id]) then table.insert(rows[e.row], e) end
		end
	end
	for _, row in ipairs(rows) do table.sort(row, function(a, b) return a.order < b.order end) end

	-- Le altre forme del druido: le loro magie non servono nelle barre comuni.
	local extra = {}
	if class == "DRUID" then
		if mainPage ~= 1 then extra[1] = { page = 1, name = "Senza forma", spells = NO_FORM } end
		for _, f in ipairs(forms) do if f.page ~= mainPage then extra[#extra + 1] = f end end
	end
	local inForm, listed = {}, {}
	local function miss(e)
		if not listed[e] then listed[e] = true plan.missing[#plan.missing + 1] = e end
	end
	for _, f in ipairs(extra) do
		plan.lines[#plan.lines + 1] = { page = f.page, name = f.name, note = "barra 1", key = "ACTIONBUTTON", count = bars[1].count }
		local before = placed
		placed = {}
		local slots, n = open(f.page, bars[1].count), 0
		for _, id in ipairs(f.spells) do
			local e = find(book, id)
			if e and not out[e.id] and not e.skip then
				inForm[e] = true
				if not placed[e] and (not only or only[e.id]) and slots[n + 1] then
					n = n + 1
					placed[e], plan.set[slots[n]] = true, e
					miss(e)
				end
			end
		end
		placed = before
	end

	-- Prima ogni fila nella sua barra, poi chi avanza dove c'è posto.
	local waiting, last = {}, {}
	for r, row in ipairs(rows) do
		for _, e in ipairs(row) do
			if not (inForm[e] and (e.kind == "o" or e.kind == "a")) then
				miss(e)
				local rare = e.kind == "n" or e.kind == "o"
				local slot = not rare and free[r] and table.remove(free[r], 1)
				if slot then plan.set[slot] = e else table.insert(rare and last or waiting, e) end
			end
		end
	end
	for _, e in ipairs(last) do waiting[#waiting + 1] = e end
	for _, e in ipairs(waiting) do
		local slot
		for step = 0, #bars - 1 do
			local k = (math.min(e.row, #bars) - 1 + step) % #bars + 1
			slot = slot or table.remove(free[k], 1)
		end
		if slot then plan.set[slot] = e else plan.left[#plan.left + 1] = e end
	end

	-- Il ladro in Furtività: la stessa barra, più quello che si usa solo lì.
	if class == "ROGUE" and find(book, 1784) then
		plan.lines[#plan.lines + 1] = { page = STEALTH, name = "Furtività", note = "barra 1", key = "ACTIONBUTTON", count = bars[1].count }
		placed = {}
		local isFree = {}
		for _, slot in ipairs(open(STEALTH, bars[1].count)) do isFree[slot] = true end
		for i = 1, bars[1].count do
			local slot, from = slotOf(STEALTH, i), slotOf(1, i)
			local e = plan.set[from]
			if e and isFree[slot] and not placed[e] then plan.set[slot], placed[e], isFree[slot] = e, true, nil end
		end
		for _, id in ipairs(OPENERS) do
			local e = find(book, id)
			if e and not placed[e] and not out[e.id] and (not only or only[e.id]) then
				for i = 1, bars[1].count do
					local slot = slotOf(STEALTH, i)
					if isFree[slot] then plan.set[slot], placed[e], isFree[slot] = e, true, nil break end
				end
			end
		end
	end

	-- Resta solo ciò che cambia davvero.
	plan.changes = 0
	for slot, s in pairs(plan.now) do
		if plan.set[slot] and plan.set[slot] == s.spell and s.ours then plan.set[slot] = nil
		elseif plan.set[slot] == nil and s.ours and not onlyNew then plan.set[slot] = false end
		if plan.set[slot] ~= nil then plan.changes = plan.changes + 1 end
	end
	return plan
end

--------------------------------------------------------------------------------
-- Mettere, svuotare, annullare
--------------------------------------------------------------------------------

local function state(spec)
	spec = spec or 0
	ns.char.fill[spec] = ns.char.fill[spec] or { out = {} }
	return ns.char.fill[spec]
end

local function ready()
	if InCombatLockdown() then ns.Print("le barre si cambiano fuori dal combattimento.") return false end
	if Safe.Call(GetCursorInfo) then ns.Print("prima posa quello che tieni sul cursore.") return false end
	return true
end

local function place(slot, spell, flyoutSlot)
	if spell == nil and not flyoutSlot then
		PickupAction(slot)
	else
		if flyoutSlot then C_SpellBook.PickupSpellBookItem(flyoutSlot, BANK) else C_Spell.PickupSpell(spell) end
		if Safe.Call(GetCursorInfo) then PlaceAction(slot) end
	end
	ClearCursor() -- quello che c'era prima finisce sul cursore
end

-- Restituisce quante magie ha messo, oppure nil se non è il momento.
function Fill.Apply(plan)
	if not ready() then return end
	local s, before, count = state(plan.spec), {}, 0
	for slot, e in pairs(plan.set) do
		local kind, id = Safe.Call(GetActionInfo, slot)
		if kind == "spell" then id = Safe.Call(C_Spell.GetBaseSpell, id) or id end
		before[slot] = kind and { kind, id } or { "empty" }
		if e then
			place(slot, e.id, e.slot)
			if Safe.Call(GetActionInfo, slot) then count = count + 1 end
		else
			place(slot)
		end
	end
	if next(before) then s.before = before end
	return count
end

function Fill.CanUndo()
	return state((me())).before ~= nil
end

function Fill.Undo()
	local s = state((me()))
	if not s.before or not ready() then return end
	local book = readBook()
	for slot, old in pairs(s.before) do
		local kind = Safe.Call(GetActionInfo, slot)
		-- Se nel frattempo ci hai messo un oggetto o una macro, resta lì.
		if not kind or kind == "spell" or kind == "flyout" then
			if kind then place(slot) end -- se la magia di prima non la conosci più, resta vuota
			if old[1] == "spell" then place(slot, old[2])
			elseif old[1] == "flyout" and book.flyouts[old[2]] then place(slot, nil, book.flyouts[old[2]].slot) end
		end
	end
	s.before = nil
	ns.Print("barre rimesse com'erano.")
end

--------------------------------------------------------------------------------
-- Finestra con l'anteprima
--------------------------------------------------------------------------------

local CELL, GAP, LEFT, WIDTH = 32, 4, 128, 590
local onlyNew = false
local lines = {}
local draw

local function cellAt(line, i)
	local c = line.cells[i]
	if c then return c end
	c = CreateFrame("Button", nil, line)
	c:SetSize(CELL, CELL)
	c:SetPoint("LEFT", LEFT + (i - 1) * (CELL + GAP), 0)
	local back = c:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.06)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetAllPoints()
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	c.ring = c:CreateTexture(nil, "OVERLAY")
	c.ring:SetPoint("TOPLEFT", -1, 1)
	c.ring:SetPoint("BOTTOMRIGHT", 1, -1)
	c.ring:SetTexture(ns.mediaPath .. "SquareRing.tga")
	c.ring:SetVertexColor(1, 0.82, 0)
	c.key = c:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
	c.key:SetPoint("TOPRIGHT", -1, -2)
	c:RegisterForClicks("RightButtonUp")
	c:SetScript("OnClick", function(self)
		if not self.entry then return end
		state((me())).out[self.entry.id] = true
		draw()
	end)
	c:SetScript("OnEnter", function(self)
		if self.entry then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if self.entry.flyout then GameTooltip:AddLine(self.entry.name, 1, 1, 1) else GameTooltip:SetSpellByID(self.entry.now) end
			GameTooltip:AddLine("Tasto destro: non metterla nelle barre", 0.62, 0.62, 0.62)
			GameTooltip:Show()
		elseif self.kept then
			Theme.Tooltip(self, "ANCHOR_RIGHT", "Resta dov'è", "Macro, oggetti, cavalcature e le altre magie non si toccano.")
		end
	end)
	c:SetScript("OnLeave", GameTooltip_Hide)
	line.cells[i] = c
	return c
end

local function lineAt(k)
	local line = lines[k]
	if line then return line end
	line = CreateFrame("Frame", nil, win)
	line:SetSize(WIDTH - 36, CELL)
	line.cells = {}
	line.name = Theme.Text(line, "GameFontNormal")
	line.name:SetPoint("TOPLEFT", 0, -3)
	line.note = Theme.Text(line, nil, Theme.colors.muted)
	line.note:SetPoint("BOTTOMLEFT", 0, 3)
	lines[k] = line
	return line
end

local function plural(n, one, many) return n == 1 and one or n .. " " .. many end

local function names(list, limit)
	local t = {}
	for i = 1, math.min(limit, #list) do t[i] = list[i].name end
	return table.concat(t, ", ") .. (#list > limit and " e altre " .. (#list - limit) or "")
end

function draw()
	if not (win and win:IsShown()) then return end
	local plan = Fill.Plan(onlyNew)
	win.spec:SetText(plan.name .. ", livello " .. UnitLevel("player"))
	win.intro:SetText((plan.role == "HEALER" and "Prima le cure, dalla più usata; poi la rotazione ufficiale di Blizzard per i danni."
		or "L'ordine è quello della rotazione ufficiale di Blizzard: più a sinistra, più è urgente.")
		.. " Col bordo d'oro ciò che cambia.")
	win.all:SetChecked(not onlyNew)
	win.new:SetChecked(onlyNew)
	local y = 116
	for k, l in ipairs(plan.lines) do
		local line = lineAt(k)
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", 18, -y)
		line.name:SetText(l.name)
		line.note:SetText(l.note or "")
		for i = 1, 12 do
			local c, slot = cellAt(line, i), slotOf(l.page, i)
			local new, now = plan.set[slot], plan.now[slot]
			c:SetShown(i <= l.count)
			c.entry = new or (new == nil and now and now.ours and now.spell) or nil
			c.kept = now and not now.empty and not now.ours
			local texture = c.entry and c.entry.icon or (new == nil and now and not now.empty and Safe.Call(C_ActionBar.GetActionTexture, slot)) or nil
			c.icon:SetTexture(texture)
			c.icon:SetShown(texture ~= nil)
			c.icon:SetDesaturated(c.kept and true or false)
			c.icon:SetAlpha(c.kept and 0.5 or 1)
			c.ring:SetShown(new and true or false)
			c.key:SetText(ns.ShortKey(l.key .. i) or "")
		end
		line:Show()
		y = y + CELL + 8
	end
	for k = #plan.lines + 1, #lines do lines[k]:Hide() end

	local notes = {}
	if #plan.left > 0 then
		notes[#notes + 1] = "|cffff7359Non ci stanno: " .. names(plan.left, 4) .. ".|r Accendi un'altra barra da Esc > Opzioni > " .. (ACTIONBARS_LABEL or "Barre delle azioni") .. "."
	end
	if plan.changes == 0 then notes[#notes + 1] = onlyNew and "Nessuna magia nuova da aggiungere." or "Le barre sono già così." end
	if plan.book.next then notes[#notes + 1] = "La prossima magia: " .. plan.book.next.name .. ", al livello " .. plan.book.next.level .. "." end
	win.notes:SetText(table.concat(notes, "\n"))
	win.notes:ClearAllPoints()
	win.notes:SetPoint("TOPLEFT", 18, -y - 4)
	y = y + 12 + math.ceil(win.notes:GetStringHeight())
	win.glow:SetShown(Safe.Call(C_AssistedCombat and C_AssistedCombat.IsAvailable) and true or false)
	win.glow:SetChecked(Safe.Call(C_CVar.GetCVar, "assistedCombatHighlight") == "1")
	win.put:SetEnabled(plan.changes > 0)
	win.undo:SetShown(Fill.CanUndo())
	win.back:SetShown(plan.out > 0)
	win.back:SetText("Rimetti le escluse (" .. plan.out .. ")")
	win:SetHeight(y + 74)
end

local function radio(label, x, value)
	local b = CreateFrame("CheckButton", nil, win, "UIRadioButtonTemplate")
	b:SetPoint("TOPLEFT", x, -88)
	local text = Theme.Text(win, "GameFontHighlight")
	text:SetPoint("LEFT", b, "RIGHT", 4, 0)
	text:SetText(label)
	b:SetHitRectInsets(0, -text:GetStringWidth() - 8, 0, 0)
	b:SetScript("OnClick", function() onlyNew = value draw() end)
	return b
end

local remember

local function build()
	win = Theme.Window("RetailBetaFill", "Riempi le barre")
	win:SetSize(WIDTH, 400)
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	tinsert(UISpecialFrames, "RetailBetaFill")
	win.spec = Theme.Text(win, "GameFontNormalLarge")
	win.spec:SetPoint("TOPLEFT", 18, -34)
	win.intro = Theme.Text(win, "GameFontHighlight")
	win.intro:SetWordWrap(true)
	win.intro:SetWidth(WIDTH - 40)
	win.intro:SetPoint("TOPLEFT", 18, -56)
	win.all = radio("Riordina tutto", 18, false)
	win.new = radio("Aggiungi solo quelle che mancano", 160, true)
	win.notes = Theme.Text(win, "GameFontHighlight")
	win.notes:SetWordWrap(true)
	win.notes:SetWidth(WIDTH - 40)

	win.glow = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
	win.glow:SetSize(24, 24)
	win.glow:SetPoint("BOTTOMLEFT", 14, 40)
	local text = Theme.Text(win.glow, "GameFontHighlight")
	text:SetPoint("LEFT", win.glow, "RIGHT", 4, 0)
	text:SetText("In combattimento il gioco illumina la prossima magia da usare")
	win.glow:SetScript("OnClick", function(self)
		local on = self:GetChecked()
		ns.AfterCombat(function() Safe.Call(C_CVar.SetCVar, "assistedCombatHighlight", on and "1" or "0") end)
	end)

	win.put = Theme.Button(win, "Metti nelle barre", 150, function()
		local plan = Fill.Plan(onlyNew)
		local count = Fill.Apply(plan)
		if not count then return end
		remember(plan)
		ns.Print(plural(count, "una magia messa", "magie messe") .. " nelle barre. Con Annulla torni a com'erano.")
		draw()
	end)
	win.put:SetPoint("BOTTOMLEFT", 16, 14)
	win.undo = Theme.Button(win, "Annulla", 100, function() Fill.Undo() draw() end)
	win.undo:SetPoint("LEFT", win.put, "RIGHT", 6, 0)
	win.back = Theme.Button(win, "", 180, function() state((me())).out = {} draw() end)
	win.back:SetPoint("BOTTOMRIGHT", -16, 14)
	win:SetScript("OnShow", draw)
	win:Hide()
	ns.Movable(win, "fill", "", { "CENTER", UIParent, "CENTER", 0, 60 }, nil, true)
end

function Fill.Toggle(mode)
	if not ns.Enabled("fill") then ns.Print("Riempi le barre è spento nel menu.") return end
	if not win then build() end
	if type(mode) == "boolean" then
		onlyNew = mode
		if win:IsShown() then draw() else win:Show() end
	else
		win:SetShown(not win:IsShown())
	end
end
ns.Command("barre", "mette le magie nelle barre", Fill.Toggle)

--------------------------------------------------------------------------------
-- Magie nuove: chiede una volta sola per ognuna
--------------------------------------------------------------------------------

-- Segna come già viste tutte le magie di adesso.
function remember(plan)
	local s = state(plan.spec)
	s.asked = s.asked or {}
	for _, e in ipairs(plan.book.list) do s.asked[e.id] = true end
	s.step = math.floor(UnitLevel("player") / 5)
	if popup then popup:Hide() end
end

local function buildPopup()
	popup = Theme.Window("RetailBetaFillAsk", "Magie nuove")
	popup:SetSize(340, 138)
	popup:SetFrameStrata("DIALOG")
	popup.text = Theme.Text(popup, "GameFontHighlight")
	popup.text:SetWordWrap(true)
	popup.text:SetWidth(304)
	popup.text:SetPoint("TOPLEFT", 18, -34)
	popup.icons = {}
	for i = 1, 8 do
		local t = popup:CreateTexture(nil, "ARTWORK")
		t:SetSize(28, 28)
		t:SetPoint("TOPLEFT", popup.text, "BOTTOMLEFT", (i - 1) * 33, -8)
		t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		popup.icons[i] = t
	end
	local function later() remember(popup.plan) end
	popup.close:SetScript("OnClick", later)
	popup.yes = Theme.Button(popup, "", 110, function() popup.accept() end)
	popup.yes:SetPoint("BOTTOMLEFT", 16, 12)
	popup.look = Theme.Button(popup, "Fammi vedere", 110, function()
		local mode = popup.mode
		remember(popup.plan)
		Fill.Toggle(mode)
	end)
	popup.look:SetPoint("LEFT", popup.yes, "RIGHT", 4, 0)
	Theme.Button(popup, "No", 80, later):SetPoint("LEFT", popup.look, "RIGHT", 4, 0)
	popup:Hide()
	ns.Movable(popup, "fillask", "", { "CENTER", UIParent, "CENTER", 0, -160 }, nil, true)
end

local function ask(plan, list, text, yes, mode, accept)
	if not popup then buildPopup() end
	popup.plan, popup.mode, popup.accept = plan, mode, accept
	popup.text:SetText(text)
	popup.yes:SetText(yes)
	for i, t in ipairs(popup.icons) do
		t:SetShown(list[i] ~= nil)
		if list[i] then t:SetTexture(list[i].icon) end
	end
	popup:SetHeight(122 + math.ceil(popup.text:GetStringHeight()))
	popup:Show()
end

local function add(list)
	local only = {}
	for _, e in ipairs(list) do only[e.id] = true end
	local plan = Fill.Plan(true, only)
	local count = Fill.Apply(plan)
	if not count then return end
	remember(plan)
	if #plan.left > 0 then ns.Print("non c'è posto per " .. names(plan.left, 4) .. ": " .. ns.slash .. " barre per riordinare.")
	elseif count > 0 then ns.Print("aggiunte alle barre: " .. names(list, 6) .. ".") end
	draw()
end

local started, changed = false, false
local function check()
	if not started or InCombatLockdown() or not ns.Enabled("fill") then return end
	changed = false
	local plan = Fill.Plan(true)
	if #plan.book.list == 0 then return end
	local s = state(plan.spec)
	if not s.asked then
		-- Prima volta con questa specializzazione: si parte da quello che c'è.
		local main, total = 0, 0
		for _, e in ipairs(plan.book.list) do if e.row == 1 then total = total + 1 end end
		for _, e in ipairs(plan.missing) do if e.row == 1 then main = main + 1 end end
		remember(plan)
		if cfg().when ~= "off" and total >= 3 and main * 3 > total * 2 then
			local full = Fill.Plan(false)
			local list = {}
			for _, e in ipairs(full.missing) do list[#list + 1] = e end
			ask(full, list, plan.name .. ": quasi tutte le magie principali mancano dalle barre. Le preparo io?", "Sì, prepara", false, function()
				local again = Fill.Plan(false)
				if Fill.Apply(again) then remember(again) draw() end
			end)
		end
		return
	end
	local new = {}
	for _, e in ipairs(plan.missing) do if not s.asked[e.id] then new[#new + 1] = e end end
	if #new == 0 then
		if popup and popup.mode then popup:Hide() end
		return
	end
	local when = cfg().when
	if when == "off" then return end
	if when == "auto" then add(new) return end
	if when == "five" then
		local max = Safe.Call(GetMaxLevelForPlayerExpansion) or 90
		if UnitLevel("player") < max and math.floor(UnitLevel("player") / 5) == s.step then return end
	end
	ask(plan, new, plural(#new, "Hai una magia nuova", "magie nuove") .. ": " .. names(new, 3) .. ". " .. (#new == 1 and "La aggiungo" or "Le aggiungo") .. " alle barre?",
		"Sì, aggiungi", true, function() add(new) end)
end

-- Dopo un livello o un cambio di talenti il gioco manda molti eventi: si aspetta
-- che finisca, e che abbia messo lui quelle che mette da solo.
local later = ns.Throttle(2.5, check)
ns.OnLogin(function() C_Timer.After(8, function() started = true check() end) end)
for _, e in ipairs({ "SPELLS_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED", "TRAIT_CONFIG_UPDATED" }) do
	ns.On(e, function() changed = true later() end)
end
ns.On("PLAYER_REGEN_ENABLED", function() if changed then later() end end)
ns.On("PLAYER_REGEN_DISABLED", function() if popup then popup:Hide() end end)
local redraw = ns.Throttle(0.3, function() if not InCombatLockdown() then draw() end end)
for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "SPELLS_CHANGED", "UPDATE_BINDINGS", "PLAYER_LEVEL_UP" }) do ns.On(e, redraw) end

ns.Module({
	key = "fill", group = "Combattimento", name = "Riempi le barre", icon = "Interface\\Icons\\INV_Misc_Book_09",
	desc = "Mette le magie nelle barre per la tua classe, specializzazione e livello, nell'ordine della rotazione ufficiale di Blizzard. Prima vedi l'anteprima, e puoi sempre annullare.",
	onChange = function(on)
		if on then later() return end
		if win then win:Hide() end
		if popup then popup:Hide() end
	end,
	options = {
		{ type = "button", label = "Riordina le barre", click = function() Fill.Toggle(false) end },
		{ type = "choice", key = "when", label = "Quando imparo una magia", values = { { "ask", "Chiedi subito" }, { "five", "Ogni 5 livelli" }, { "auto", "Aggiungila" }, { "off", "Niente" } },
			note = "Quelle nuove vanno nelle caselle vuote: niente si sposta. Per rimettere tutto in ordine usa Riordina le barre." },
	},
})
