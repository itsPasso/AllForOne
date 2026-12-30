--------------------------------------------------------------------------------
-- All For One: Retail: guida ai talenti
--   Per chi torna dopo anni: che cosa scegliere per la tua specializzazione,
--   talenti eroici compresi.
--     mentre sali     i prossimi talenti da prendere, in ordine
--     al massimo      le build più usate in dungeon e raid, da applicare
--   I dati sono di ZugZug Specs (Raider.IO e Icy Veins), che applica le build
--   in una configurazione a parte, "ZugZug": le tue non vengono toccate. Senza
--   ZugZug resta la build iniziale di Blizzard. I punti che avanzano salendo li
--   mette All For One: Retail, quando dici di sì.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Talents = {}
ns.Talents = Talents

local ROLES = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local WIDTH, ROW = 470, 38
local win
local rows = {}

local function me()
	local index = Safe.Call(C_SpecializationInfo.GetSpecialization)
	if not index then return end
	local id, name, _, _, role = Safe.Call(C_SpecializationInfo.GetSpecializationInfo, index)
	local _, class = UnitClass("player")
	return class, id, name, ROLES[role] or "dps"
end

local function atMax() return UnitLevel("player") >= (GetMaxLevelForPlayerExpansion() or 0) end

-- La specializzazione scritta dentro una stringa di talenti (16 bit dopo gli 8
-- della versione): serve perché i dati di crescita hanno solo il nome inglese.
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function Talents.SpecOf(text)
	local value, unit = 0, 1
	for i = 1, 4 do
		local at = ALPHABET:find(text:sub(i, i), 1, true)
		if not at then return end
		value, unit = value + (at - 1) * unit, unit * 64
	end
	return math.floor(value / 256) % 65536
end

local function leveling(class, spec)
	for _, e in ipairs(ZugZugLevelingData and ZugZugLevelingData[class] or {}) do
		if Talents.SpecOf(e.importString) == spec then return e end
	end
end

-- Nome italiano e icona di un talento, dal gioco.
local function nodeSpell(config, node, fallback)
	local entry = node.activeEntry and node.activeEntry.entryID or node.entryIDs and node.entryIDs[1]
	local info = entry and Safe.Call(C_Traits.GetEntryInfo, config, entry)
	local def = info and info.definitionID and Safe.Call(C_Traits.GetDefinitionInfo, info.definitionID)
	local spell = def and (def.overriddenSpellID or def.spellID)
	return spell and Safe.Call(C_Spell.GetSpellName, spell) or fallback, spell and Safe.Call(C_Spell.GetSpellTexture, spell), spell
end

local function percent(n) return type(n) == "number" and string.format(", usata dal %d%%", n + 0.5) or "" end

-- Le build consigliate: prima quella segnalata, poi le più usate.
local function builds(list, spec, where, limit)
	local found = {}
	for i, b in ipairs(list or {}) do
		if b.specId == spec and b.importString then found[#found + 1] = { b = b, i = i } end
	end
	table.sort(found, function(x, y)
		local a, b = x.b.recommended and 1 or 0, y.b.recommended and 1 or 0
		if a ~= b then return a > b end
		if (x.b.popularity or 0) ~= (y.b.popularity or 0) then return (x.b.popularity or 0) > (y.b.popularity or 0) end
		return x.i < y.i
	end)
	local out = {}
	for i = 1, math.min(limit, #found) do
		local b = found[i].b
		out[i] = {
			title = where .. ": " .. (b.hero or b.label or "?"), build = b, icon = i == 1 and 135975 or 134400,
			note = (b.recommended and "Consigliata" or "Alternativa") .. (b.label and " - " .. b.label or "") .. percent(b.popularity),
		}
	end
	return out
end

function Talents.Builds()
	local class, spec, _, role = me()
	local data = spec and ZugZugDataRIO and ZugZugDataRIO.classes and ZugZugDataRIO.classes[class]
	data = data and data[role]
	if not data then return {} end
	local raid, keys = data.raid or {}, data.mythicPlus or {}
	local list = builds(keys.all, spec, "Dungeon", 2)
	local r = builds(raid.heroic, spec, "Raid", 2)
	if #r == 0 then r = builds(raid.mythic, spec, "Raid", 2) end
	for _, b in ipairs(r) do list[#list + 1] = b end
	return list
end

--------------------------------------------------------------------------------
-- Punti liberi
--   ZugZug mette una build tutta o niente: mentre sali qualche talento non è
--   ancora alla tua portata, e annulla anche quelli possibili. E salva nella
--   configurazione attiva invece che in quella scelta: dopo un reset tornano i
--   punti di prima. Qui si mette ciò che il livello permette, e si salva come fa
--   la finestra di Blizzard.
--------------------------------------------------------------------------------

local TIERED, SUBTREE = 1, 3 -- Enum.TraitNodeType
local busy, sync, popup

local VALUE = {}
for i = 1, #ALPHABET do VALUE[ALPHABET:byte(i)] = i - 1 end

-- Punti da spendere: classe, specializzazione ed eroici.
function Talents.Points()
	local _, class, spec = Safe.Call(C_ClassTalents.HasUnspentTalentPoints)
	local _, hero = Safe.Call(C_ClassTalents.HasUnspentHeroTalentPoints)
	return (class or 0) + (spec or 0) + (hero or 0)
end

-- L'albero com'è adesso, talenti scelti compresi.
local function snapshot()
	local _, spec = me()
	local config = spec and Safe.Call(C_ClassTalents.GetActiveConfigID)
	local id = config and Safe.Call(C_ClassTalents.GetTraitTreeForSpec, spec)
	local ids = id and Safe.Call(C_Traits.GetTreeNodes, id)
	if not ids or #ids == 0 then return end
	local t = { spec = spec, config = config, id = id, ids = ids, node = {} }
	for _, n in ipairs(ids) do t.node[n] = Safe.Call(C_Traits.GetNodeInfo, config, n) end
	return t
end

-- Una stringa di talenti diventa: nodo = { ranks, entry }. Niente se è di
-- un'altra specializzazione o di un albero vecchio.
local function decode(text, t)
	if Talents.SpecOf(text) ~= t.spec then return end
	local pos, size, wish = 152, #text * 6, {} -- 8 versione, 16 specializzazione, 128 impronta
	local function read(bits)
		local v = 0
		for i = 0, bits - 1 do
			local c = VALUE[text:byte(math.floor(pos / 6) + 1) or 0] or 0
			v = v + math.floor(c / 2 ^ (pos % 6)) % 2 * 2 ^ i
			pos = pos + 1
		end
		return v
	end
	for _, id in ipairs(t.ids) do
		if read(1) == 1 and read(1) == 1 then
			local node = t.node[id]
			if not (node and node.ID == id and (node.isVisible or node.subTreeID)) then return end
			local w = { id = id, ranks = node.maxRanks or 1 }
			if node.type == TIERED then w.ranks = math.max(w.ranks, node.totalMaxRanks or 0) end
			if read(1) == 1 then w.ranks = read(6) end
			if read(1) == 1 then
				local choice = read(2)
				local prefs = ZugZug and ZugZug.ChoicePrefs
				choice = prefs and Safe.Call(prefs.resolve, t.config, id, choice) or choice
				w.entry = node.entryIDs and node.entryIDs[choice + 1]
				if not w.entry then return end
			end
			wish[id] = w
		end
	end
	if pos - size > 6 then return end
	return wish
end

-- Lo stesso dalla guida per salire, che elenca i talenti uno per uno: vale anche
-- quando la sua stringa è di un albero vecchio.
local function fromGuide(guide, t)
	local wish = {}
	for _, pick in ipairs(guide.order) do
		local node, w = t.node[pick.nodeID], wish[pick.nodeID]
		if w then w.ranks = w.ranks + 1
		elseif node and node.ID == pick.nodeID and (node.isVisible or node.subTreeID) then
			local entry = pick.choiceIndex and node.entryIDs and node.entryIDs[pick.choiceIndex + 1]
			if entry or not node.type or node.type <= TIERED then wish[pick.nodeID] = { id = pick.nodeID, ranks = 1, entry = entry or nil } end
		end
	end
	return next(wish) and wish
end

local function chosen(node) return node.activeEntry and node.activeEntry.entryID end

-- Quanti ranghi hai già in comune con una build, e quanti ne hai fuori.
local function compare(t, wish)
	local same, wrong = 0, 0
	for _, id in ipairs(t.ids) do
		local node, w = t.node[id], wish[id]
		local have = node and node.ranksPurchased or 0
		if have > 0 then
			local ok = w and (not w.entry or chosen(node) == w.entry) and math.min(have, w.ranks) or 0
			same, wrong = same + ok, wrong + have - ok
		end
	end
	return same, wrong
end

-- Tutte le build di ZugZug per una specializzazione, in qualunque elenco siano.
local function collect(where, spec, list)
	for _, b in pairs(where) do
		if type(b) == "table" then
			if b.importString then
				if b.specId == spec then
					list[#list + 1] = { text = b.importString, label = b.label, bonus = (b.recommended and 0.1 or 0) + math.min(b.popularity or 0, 100) / 2000 }
				end
			else
				collect(b, spec, list)
			end
		end
	end
	return list
end

-- La build da seguire: quella che hai scelto tu, oppure quella che somiglia di
-- più ai talenti che hai. Partendo da zero, la guida per salire.
local function goalFor(t, text, label, used)
	local class, _, _, role = me()
	local list = {}
	if text then
		list[1] = { text = text, label = label, bonus = 0 }
	else
		local data = ZugZugDataRIO and ZugZugDataRIO.classes and ZugZugDataRIO.classes[class]
		collect(data and data[role] or {}, t.spec, list)
		local guide, mine = leveling(class, t.spec), ns.char.talents[t.spec]
		if guide then list[#list + 1] = { guide = guide, label = "guida per salire", bonus = atMax() and 0 or 0.2 } end
		if mine then list[#list + 1] = { text = mine.text, label = mine.label, bonus = 0.5 } end
	end
	local best
	for _, b in ipairs(list) do
		local wish = not (used and used[b.guide or b.text]) and (b.guide and fromGuide(b.guide, t) or b.text and decode(b.text, t))
		if wish then
			local same, wrong = compare(t, wish)
			local score = same - wrong + b.bonus
			if not best or score > best.score then best = { score = score, wish = wish, wrong = wrong, label = b.label or "build", key = b.guide or b.text } end
		end
	end
	return best
end

-- Che cosa manca, nell'ordine della guida per salire e poi dall'alto in basso.
local function missing(t, wish)
	local at, list = {}, {}
	local guide = leveling((me()), t.spec)
	for i, pick in ipairs(guide and guide.order or {}) do at[pick.nodeID] = at[pick.nodeID] or i end
	for id, w in pairs(wish) do
		local node = t.node[id]
		local need = w.ranks - (node.ranksPurchased or 0)
		if node.type == SUBTREE then need = chosen(node) == w.entry and 0 or 1 end
		if need > 0 then
			w.need = need
			w.order = node.type == SUBTREE and 0 or at[id] or 1000 + (node.posY or 0)
			list[#list + 1] = w
		end
	end
	table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.id < b.id end)
	return list
end

-- Mette quello che si può, un rango alla volta: ogni talento ne apre altri.
local function buy(t, list)
	local names, seen, count = {}, {}, 0
	for _ = 1, 40 do
		local moved = false
		for _, w in ipairs(list) do
			local node = Safe.Call(C_Traits.GetNodeInfo, t.config, w.id)
			local have = node and node.ranksPurchased or 0
			if node and node.type == SUBTREE then
				if chosen(node) ~= w.entry and Safe.Call(C_Traits.SetSelection, t.config, w.id, w.entry) then moved = true end
			elseif node and node.canPurchaseRank and have < w.ranks then
				if w.entry and chosen(node) ~= w.entry then Safe.Call(C_Traits.SetSelection, t.config, w.id, w.entry) end
				local now = Safe.Call(C_Traits.GetNodeInfo, t.config, w.id)
				if now and (now.ranksPurchased or 0) <= have then
					Safe.Call(C_Traits.PurchaseRank, t.config, w.id)
					now = Safe.Call(C_Traits.GetNodeInfo, t.config, w.id)
				end
				local got = (now and now.ranksPurchased or 0) - have
				if got > 0 then
					moved, count = true, count + got
					local name = nodeSpell(t.config, now)
					if name and not seen[name] then seen[name] = true names[#names + 1] = name end
				end
			end
		end
		if not moved then break end
	end
	return count, names
end

-- La build iniziale di Blizzard dice da sola qual è il prossimo.
local function buyStarter(t)
	local names, count = {}, 0
	for _ = 1, 100 do
		local id, entry = Safe.Call(C_ClassTalents.GetNextStarterBuildPurchase)
		local node = id and Safe.Call(C_Traits.GetNodeInfo, t.config, id)
		if not node then break end
		local choice = node.type and node.type > TIERED
		if not Safe.Call(choice and C_Traits.SetSelection or C_Traits.PurchaseRank, t.config, id, choice and entry or nil) then break end
		count = count + 1
		names[#names + 1] = nodeSpell(t.config, node)
	end
	return count, names
end

local function join(names, limit)
	local text = table.concat(names, ", ", 1, math.min(limit, #names))
	local more = #names - limit
	return more > 0 and text .. (more == 1 and " e un altro" or " e altri " .. more) or text
end

local function many(n, one, more) return n == 1 and one or string.format(more, n) end

-- Certe guide di ZugZug sono di un albero vecchio e non bastano per tutti i punti.
local function byHand(n)
	return many(n, "resta un punto", "restano %d punti") .. " da scegliere a mano: per la tua specializzazione la guida di ZugZug è vecchia."
end

-- Mette i punti liberi. Con una build scelta da te, se i talenti di adesso sono
-- diversi li rifà secondo quella; altrimenti aggiunge soltanto.
function Talents.Fill(text, label, auto)
	if busy then return end
	if not ns.Enabled("talents") then ns.Print("la guida ai talenti è spenta.") return end
	if InCombatLockdown() then ns.Print("i talenti si cambiano fuori dal combattimento.") return end
	local can, why = Safe.Call(C_ClassTalents.CanEditTalents)
	if can == false then ns.Print(why and why ~= "" and why or "adesso i talenti non si possono cambiare.") return end
	local t = snapshot()
	if not t then ns.Print("scegli prima una specializzazione.") return end
	if Safe.Call(C_Traits.ConfigHasStagedChanges, t.config) then
		ns.Print("hai dei talenti scelti ma non confermati: conferma o annulla quelli, poi riprova.")
		return
	end
	local starter = not text and Safe.Call(C_ClassTalents.GetStarterBuildActive)
	local goal, rest, count, names = nil, 0, 0, nil
	local before, short = 0, false
	if starter then
		count, names = buyStarter(t)
	else
		goal = goalFor(t, text, label)
		if not goal and auto then return end
		if not goal then ns.Print("non ho una build adatta alla tua specializzazione: serve ZugZug Specs aggiornato.") return end
		if text and goal.wrong > 0 then
			-- Il ramo eroico scelto conta come un rango comprato, ma non costa punti.
			for _, node in pairs(t.node) do
				if node.type ~= SUBTREE then before = before + (node.ranksPurchased or 0) end
			end
			if not Safe.Call(C_Traits.ResetTree, t.config, t.id) then ns.Print("il gioco non lascia rifare i talenti adesso.") return end
			t = snapshot()
		end
		local list = missing(t, goal.wish)
		for _, w in ipairs(list) do if t.node[w.id].type ~= SUBTREE then rest = rest + w.need end end
		count, names = buy(t, list)
		rest = rest - count
		-- La build è finita ma avanzano punti: si continua con la più simile.
		local used = {}
		for _ = 1, 3 do
			t = snapshot()
			local open = false
			for _, node in pairs(t.node) do open = open or node.canPurchaseRank end
			if not open then break end
			used[goal.key] = true
			local other = goalFor(t, nil, nil, used)
			if not other then break end
			used[other.key] = true
			local more, extra = buy(t, missing(t, other.wish))
			count = count + more
			for _, name in ipairs(extra) do names[#names + 1] = name end
		end
		short = count < before -- rifatti con meno punti di prima: meglio non toccare
	end
	local saved = starter and Constants.TraitConsts.STARTER_BUILD_TRAIT_CONFIG_ID or Safe.Call(C_ClassTalents.GetLastSelectedSavedConfigID, t.spec)
	local staged = Safe.Call(C_Traits.ConfigHasStagedChanges, t.config)
	if short or not staged then
		if staged then Safe.Call(C_Traits.RollbackConfig, t.config) end
		if short then ns.Print("non riesco a mettere tutti i tuoi punti con questa build, quindi non ho cambiato niente: hai ancora i talenti di prima.")
		elseif not auto and Talents.Points() > 0 then ns.Print(byHand(Talents.Points()))
		elseif not auto then
			ns.Print("hai già tutti i talenti che il tuo livello permette." .. (rest > 0 and " " .. many(rest, "L'ultimo arriva", "Altri %d arrivano") .. " salendo." or ""))
		end
		return
	end
	if not Safe.Call(C_ClassTalents.CommitConfig, saved) then
		Safe.Call(C_Traits.RollbackConfig, t.config)
		ns.Print("il gioco non ha accettato i talenti: riprova tra un attimo.")
		return
	end
	busy = { config = t.config, count = count, names = names, redone = text ~= nil and goal.wrong > 0, label = goal and goal.label or "build di Blizzard", rest = rest, auto = auto }
	local mine = busy
	C_Timer.After(20, function() if busy == mine then busy = nil end end)
	if popup then popup:Hide() end
	return true
end

--------------------------------------------------------------------------------
-- Finestra
--------------------------------------------------------------------------------

-- I prossimi talenti da prendere, secondo la build che stai seguendo.
function Talents.Next(limit)
	local t = snapshot()
	local goal = t and goalFor(t)
	local list = {}
	for _, w in ipairs(goal and missing(t, goal.wish) or {}) do
		local node = t.node[w.id]
		if node.type ~= SUBTREE then
			local name, icon, spell = nodeSpell(t.config, node)
			list[#list + 1] = { title = (name or "?") .. (w.need > 1 and " (" .. w.need .. " punti)" or ""), icon = icon, spell = spell, note = node.canPurchaseRank and "Puoi prenderlo ora" or nil }
			if #list == limit then break end
		end
	end
	return list, goal and goal.label
end

local function openTree()
	if InCombatLockdown() then ns.Print("i talenti si aprono fuori dal combattimento.") return end
	PlayerSpellsUtil.OpenToClassTalentsTab()
end

local function applyBuild(b)
	if InCombatLockdown() then ns.Print("i talenti si cambiano fuori dal combattimento.") return end
	if not (ZugZug and ZugZug.ApplyBuild) then return end
	if Safe.Run(ZugZug.ApplyBuild, ZugZug, b.importString, b.label) then
		ns.Print("per tornare indietro: /zz undo")
	end
end

local function rowAt(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Frame", nil, win)
	r:SetSize(WIDTH - 36, ROW - 4)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(28, 28)
	r.icon:SetPoint("LEFT", 2, 0)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.use = Theme.Button(r, "Applica", 90, function() applyBuild(r.item.build) end)
	r.use:SetPoint("RIGHT", 0, 0)
	r.title = Theme.Text(r, "GameFontNormal")
	r.title:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 9, -1)
	r.title:SetPoint("RIGHT", r.use, "LEFT", -8, 0)
	r.note = Theme.Text(r)
	r.note:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 9, 1)
	r.note:SetPoint("RIGHT", r.use, "LEFT", -8, 0)
	r:EnableMouse(true)
	r:SetScript("OnEnter", function(self)
		if not self.item.spell then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetSpellByID(self.item.spell)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", GameTooltip_Hide)
	rows[i] = r
	return r
end

local function heroName()
	local config = Safe.Call(C_ClassTalents.GetActiveConfigID)
	local id = Safe.Call(C_ClassTalents.GetActiveHeroTalentSpec)
	local info = config and id and Safe.Call(C_Traits.GetSubTreeInfo, config, id)
	return info and info.name
end

local function draw()
	if not (win and win:IsShown()) then return end
	local _, spec, name = me()
	local max = atMax()
	win.spec:SetText(name or "Scegli prima una specializzazione")
	win.hero:SetText(heroName() and "Talenti eroici: " .. heroName() or Theme.Muted("Talenti eroici: non ancora scelti"))
	local list, intro
	if not spec then
		list, intro = {}, "La specializzazione si sceglie dalla finestra dei talenti."
	elseif not ZugZugDataRIO then
		list, intro = {}, "Per le build consigliate serve l'add-on ZugZug Specs, acceso nell'elenco AddOn. Intanto puoi seguire la build iniziale di Blizzard, che ti guida talento per talento."
	elseif max then
		list = Talents.Builds()
		intro = #list > 0 and "Le build più usate adesso. Il nome accanto a Dungeon o Raid è il ramo eroico da scegliere. Applica le mette in una configurazione a parte: le tue restano."
			or "Per la tua specializzazione non ci sono ancora build. Puoi usare quella iniziale di Blizzard."
	else
		local label
		list, label = Talents.Next(6)
		intro = #list > 0 and "I prossimi talenti da prendere mentre sali di livello, nell'ordine (" .. label .. "). I talenti eroici sono un terzo ramo, che si apre salendo: ne scegli uno solo."
			or "Hai già preso tutti i talenti della guida per il tuo livello."
	end
	win.intro:SetText(intro)
	local y = 92 + math.ceil(win.intro:GetStringHeight())
	for i, item in ipairs(list) do
		local r = rowAt(i)
		r.item = item
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 18, -y)
		r.icon:SetTexture(item.icon or 134400)
		r.title:SetText((item.build and "" or i .. ". ") .. item.title)
		r.note:SetText(Theme.Muted(item.note or ""))
		r.use:SetShown(item.build ~= nil)
		r:Show()
		y = y + ROW
	end
	for i = #list + 1, #rows do rows[i]:Hide() end
	local free = spec and Talents.Points() or 0
	win.fill:SetShown(free > 0)
	win.fill:SetText("Metti i punti liberi (" .. free .. ")")
	win.starter:SetShown(free == 0 and Safe.Call(C_ClassTalents.GetHasStarterBuild) and (not ZugZugDataRIO or #list == 0) or false)
	win:SetHeight(y + 48)
end

local function build()
	win = Theme.Window("RetailBetaTalents", "Guida ai talenti")
	win:SetSize(WIDTH, 300)
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	tinsert(UISpecialFrames, "RetailBetaTalents")
	win.spec = Theme.Text(win, "GameFontNormalLarge")
	win.spec:SetPoint("TOPLEFT", 18, -34)
	win.hero = Theme.Text(win, "GameFontHighlight")
	win.hero:SetPoint("TOPLEFT", 18, -56)
	win.intro = Theme.Text(win, "GameFontHighlight")
	win.intro:SetWordWrap(true)
	win.intro:SetWidth(WIDTH - 40)
	win.intro:SetPoint("TOPLEFT", 18, -78)
	Theme.Button(win, "Apri i talenti", 140, openTree):SetPoint("BOTTOMLEFT", 16, 14)
	win.starter = Theme.Button(win, "Usa la build di Blizzard", 180, function()
		if InCombatLockdown() then ns.Print("i talenti si cambiano fuori dal combattimento.") return end
		Safe.Call(C_ClassTalents.SetStarterBuildActive, true)
		openTree()
	end)
	win.starter:SetPoint("BOTTOMRIGHT", -16, 14)
	win.fill = Theme.Button(win, "", 180, function() Talents.Fill() end)
	win.fill:SetPoint("BOTTOMRIGHT", -16, 14)
	win:SetScript("OnShow", draw)
	win:Hide()
	ns.Movable(win, "talents", "", { "CENTER", UIParent, "CENTER", 0, 80 }, nil, true)
end

function Talents.Toggle()
	if not ns.Enabled("talents") then ns.Print("la guida ai talenti è spenta.") return end
	if not win then build() end
	win:SetShown(not win:IsShown())
end
ns.Command("punti", "mette i punti talento liberi", function() Talents.Fill() end)
ns.Command("talenti", "che talenti scegliere per la tua specializzazione", Talents.Toggle)

local later = ns.Throttle(0.5, draw)
for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_LEVEL_UP" }) do ns.On(e, later) end

--------------------------------------------------------------------------------
-- Quando avanzano punti
--------------------------------------------------------------------------------

local waiting = false

local function ask(count)
	local _, spec = me()
	if not popup then
		popup = Theme.Window("RetailBetaTalentsAsk", "Talenti")
		popup:SetSize(340, 110)
		popup:SetFrameStrata("DIALOG")
		popup.text = Theme.Text(popup, "GameFontHighlight")
		popup.text:SetWordWrap(true)
		popup.text:SetWidth(304)
		popup.text:SetPoint("TOPLEFT", 18, -34)
		local function no()
			ns.char.talents.no[popup.spec] = popup.count
			popup:Hide()
		end
		popup.close:SetScript("OnClick", no)
		local yes = Theme.Button(popup, "Sì, mettili", 110, function() Talents.Fill() end)
		yes:SetPoint("BOTTOMLEFT", 16, 12)
		local look = Theme.Button(popup, "Fammi vedere", 110, function()
			no()
			if not win then build() end
			win:Show()
		end)
		look:SetPoint("LEFT", yes, "RIGHT", 4, 0)
		Theme.Button(popup, "No", 80, no):SetPoint("LEFT", look, "RIGHT", 4, 0)
		popup:Hide()
		ns.Movable(popup, "talentsask", "", { "CENTER", UIParent, "CENTER", 0, 0 }, nil, true)
	end
	local t = snapshot()
	local goal = t and not Safe.Call(C_ClassTalents.GetStarterBuildActive) and goalFor(t)
	if not goal and not Safe.Call(C_ClassTalents.GetStarterBuildActive) then return end -- niente da proporre
	popup.count, popup.spec = count, spec
	popup.text:SetText("Hai " .. many(count, "un punto talento", "%d punti talento") .. " da mettere. Ci penso io" .. (goal and ", seguendo " .. goal.label or "") .. "?")
	popup:SetHeight(84 + math.ceil(popup.text:GetStringHeight()))
	popup:Show()
end

local function check()
	waiting = InCombatLockdown()
	if waiting or busy or not ns.Enabled("talents") then return end
	local _, spec = me()
	local count, s = Talents.Points(), ns.char.talents
	if not spec or count == 0 then
		if spec then s.no[spec] = nil end
		if popup then popup:Hide() end
		return
	end
	local when = ns.db.talents.when
	if when == "off" then return end
	if Safe.Call(C_ClassTalents.CanEditTalents) == false then waiting = true return end
	if when == "auto" then Talents.Fill(nil, nil, true)
	elseif count > (s.no[spec] or 0) then ask(count) end
end
local soon = ns.Throttle(3, check)

ns.On("PLAYER_LEVEL_UP", soon)
ns.On("PLAYER_SPECIALIZATION_CHANGED", function(_, unit) if unit == "player" then soon() end end)
ns.On("PLAYER_REGEN_DISABLED", function() if popup and popup:IsShown() then popup:Hide() waiting = true end end)
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "ZONE_CHANGED_NEW_AREA", "PLAYER_UPDATE_RESTING" }) do
	ns.On(e, function() if waiting then soon() end end)
end

ns.On("TRAIT_CONFIG_UPDATED", function(_, config)
	if config ~= Safe.Call(C_ClassTalents.GetActiveConfigID) then return end
	if sync then
		local s = sync
		sync = nil
		if GetTime() - s.at < 15 and Safe.Call(C_ClassTalents.GetLastSelectedSavedConfigID, s.spec) == s.id then Safe.Call(C_ClassTalents.SaveConfig, s.id) end
	end
	if busy and busy.config == config then
		local b = busy
		busy = nil
		local rest = b.rest > 0 and " " .. many(b.rest, "L'ultimo arriva", "Altri %d arrivano") .. " salendo." or ""
		local left, _, spec = Talents.Points(), me()
		if left > 0 then
			rest = " Però " .. byHand(left)
			if spec then ns.char.talents.no[spec] = left end -- già detto: si richiede al prossimo punto
		end
		if b.redone then ns.Print("talenti rifatti secondo " .. b.label .. ": " .. many(b.count, "un punto messo", "%d punti messi") .. "." .. rest)
		elseif b.count > 0 then ns.Print(many(b.count, "messo un punto talento", "messi %d punti talento") .. " (" .. b.label .. "): " .. join(b.names, 5) .. "." .. rest)
		else ns.Print("ramo eroico scelto (" .. b.label .. ").") end
	end
	if Talents.Points() == 0 then
		local _, spec = me()
		if spec then ns.char.talents.no[spec] = nil end
		if popup then popup:Hide() end
	end
end)

-- Il gioco ci mette qualche secondo, e se ti muovi annulla.
ns.On("CONFIG_COMMIT_FAILED", function()
	sync = nil
	if not busy then return end
	local b = busy
	busy = nil
	Safe.Call(C_Traits.RollbackConfig, b.config)
	ns.Print("talenti non messi: resta fermo un attimo e riprova.")
	if b.auto and not InCombatLockdown() then ask(Talents.Points()) end
end)

-- Dopo un "Applica" di ZugZug, dalla sua barra o da qui.
local function afterZugZug(text, label)
	local t = ns.Enabled("talents") and snapshot()
	if not t or Talents.SpecOf(text) ~= t.spec then return end -- sta ancora cambiando specializzazione
	local wish = decode(text, t)
	if not wish then return end
	ns.char.talents[t.spec] = { text = text, label = label }
	local id = Safe.Call(C_ClassTalents.GetLastSelectedSavedConfigID, t.spec)
	local info = id and Safe.Call(C_Traits.GetConfigInfo, id)
	if not (ZugZugDB and ZugZugDB.useDedicatedLoadout == false or info and info.name == "ZugZug") then
		C_Timer.After(5, check) -- ne sta creando una nuova
		return
	end
	local left, wrong = #missing(t, wish), select(2, compare(t, wish))
	if left > 0 or wrong > 0 then Talents.Fill(text, label)
	elseif id and Safe.Call(C_Traits.ConfigHasStagedChanges, t.config) then sync = { id = id, spec = t.spec, at = GetTime() }
	elseif id then Safe.Call(C_ClassTalents.SaveConfig, id) end
end

ns.OnLogin(function()
	if ZugZug and ZugZug.ApplyBuild then
		hooksecurefunc(ZugZug, "ApplyBuild", function(_, text, label)
			if type(text) == "string" and not InCombatLockdown() then Safe.Run(afterZugZug, text, label) end
		end)
	end
	C_Timer.After(6, function() Safe.Run(check) end)
end)

ns.Module({
	key = "talents", group = "Combattimento", name = "Guida ai talenti", icon = "Interface\\Icons\\INV_Misc_Book_11",
	desc = "Che talenti scegliere per la tua specializzazione, eroici compresi: passo per passo mentre sali, build pronte da applicare al livello massimo. E quando avanzano punti li mette al posto giusto.",
	status = function() return ZugZugDataRIO and "dati di ZugZug Specs" or "manca ZugZug Specs" end,
	onChange = function(on)
		if on then soon() return end
		if win then win:Hide() end
		if popup then popup:Hide() end
	end,
	options = {
		{ type = "button", label = "Apri la guida", click = Talents.Toggle },
		{ type = "button", label = "Metti i punti liberi", click = function() Talents.Fill() end },
		{ type = "choice", key = "when", label = "Quando avanzano punti", values = { { "ask", "Chiedi" }, { "auto", "Mettili" }, { "off", "Niente" } },
			note = "Segue la build che hai scelto da ZugZug, o quella più simile ai tuoi talenti." },
	},
})
