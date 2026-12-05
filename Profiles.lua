--------------------------------------------------------------------------------
-- All For One: profili
--   Una disposizione completa (posizioni, misure, versione A/B, opzioni
--   dell'interfaccia) salvata con un nome. Si ricarica quando vuoi e si
--   condivide come testo: l'amico lo incolla e ha la tua interfaccia.
--   /afo profilo                 elenco e aiuto
--   /afo profilo salva <nome>    salva la disposizione di adesso
--   /afo profilo carica <nome>   la rimette (poi /reload)
--   /afo profilo elimina <nome>
--   /afo profilo esporta <nome>  testo da copiare
--   /afo profilo importa         incolla il testo di un amico
--   Il testo importato viene solo letto come dati (numeri, testi, tabelle):
--   non viene mai eseguito come codice.
--------------------------------------------------------------------------------

local _, ns = ...
local Theme = ns.Theme

local Profiles = {}
ns.Profiles = Profiles

-- Cosa fa parte di un profilo (niente dati personali: nodi, missioni ecc.).
local KEYS = {
	"actionbars", "bars", "uf", "frames", "micro", "info", "bags", "tracker", "arrow",
	"xp", "console", "variant", "style", "skins", "chat", "threat", "combatText",
	"map", "dock", "grid", "guide",
}

local function copy(v)
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = copy(x) end
	return t
end

--------------------------------------------------------------------------------
-- Testo <-> tabella (formato semplice, letto da un parser che accetta solo
-- dati: niente funzioni, niente codice)
--------------------------------------------------------------------------------

local function serialize(v, out)
	local t = type(v)
	if t == "table" then
		out[#out + 1] = "{"
		for k, x in pairs(v) do
			local kt, xt = type(k), type(x)
			if (kt == "string" or kt == "number") and (xt == "string" or xt == "number" or xt == "boolean" or xt == "table") then
				serialize(k, out)
				out[#out + 1] = "="
				serialize(x, out)
				out[#out + 1] = ","
			end
		end
		out[#out + 1] = "}"
	elseif t == "string" then
		out[#out + 1] = string.format("%q", v):gsub("\n", "n")
	elseif t == "number" then
		out[#out + 1] = (v == math.floor(v)) and string.format("%d", v) or string.format("%.4f", v)
	elseif t == "boolean" then
		out[#out + 1] = v and "T" or "F"
	end
end

local function parse(s)
	local pos = 1
	local function skip() pos = s:find("[^%s]", pos) or (#s + 1) end
	local value
	local function str()
		local i, buf = pos + 1, {}
		while i <= #s do
			local c = s:sub(i, i)
			if c == "\\" then
				local n = s:sub(i + 1, i + 1)
				buf[#buf + 1] = (n == "n") and "\n" or n
				i = i + 2
			elseif c == '"' then
				pos = i + 1
				return table.concat(buf)
			else
				buf[#buf + 1] = c
				i = i + 1
			end
		end
		error("testo non chiuso")
	end
	function value(depth)
		if depth > 20 then error("troppo annidato") end
		skip()
		local c = s:sub(pos, pos)
		if c == "{" then
			pos = pos + 1
			local t = {}
			while true do
				skip()
				if s:sub(pos, pos) == "}" then pos = pos + 1 return t end
				local k = value(depth + 1)
				skip()
				if s:sub(pos, pos) ~= "=" then error("manca =") end
				pos = pos + 1
				t[k] = value(depth + 1)
				skip()
				if s:sub(pos, pos) == "," then pos = pos + 1 end
			end
		elseif c == '"' then
			return str()
		elseif c == "T" then pos = pos + 1 return true
		elseif c == "F" then pos = pos + 1 return false
		else
			local num = s:match("^%-?%d+%.?%d*", pos)
			if not num then error("carattere inatteso") end
			pos = pos + #num
			return tonumber(num)
		end
	end
	local ok, result = pcall(value, 0)
	if not ok or type(result) ~= "table" then return nil end
	return result
end

local PREFIX = "AFO1:"

function Profiles.Export(name)
	local p = ns.db.profiles and ns.db.profiles[name]
	if not p then return nil end
	local out = {}
	serialize({ name = name, data = p }, out)
	return PREFIX .. table.concat(out)
end

function Profiles.Import(text)
	text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if text:sub(1, #PREFIX) ~= PREFIX then return nil, "non è un profilo di All For One" end
	local t = parse(text:sub(#PREFIX + 1))
	if not (t and type(t.name) == "string" and type(t.data) == "table") then return nil, "testo rovinato o incompleto" end
	-- Solo le chiavi note.
	local clean = {}
	for _, k in ipairs(KEYS) do clean[k] = t.data[k] end
	local name = t.name:sub(1, 40)
	ns.db.profiles = ns.db.profiles or {}
	ns.db.profiles[name] = clean
	return name
end

function Profiles.Save(name)
	local p = {}
	for _, k in ipairs(KEYS) do p[k] = copy(ns.db[k]) end
	ns.db.profiles = ns.db.profiles or {}
	ns.db.profiles[name] = p
end

function Profiles.Load(name)
	local p = ns.db.profiles and ns.db.profiles[name]
	if not p then return false end
	for _, k in ipairs(KEYS) do
		if p[k] ~= nil then ns.db[k] = copy(p[k]) end
	end
	return true
end

--------------------------------------------------------------------------------
-- Finestra per copiare / incollare il testo
--------------------------------------------------------------------------------

local box

local function textWindow(title, text, onOk)
	if not box then
		box = CreateFrame("Frame", "AFOProfileText", UIParent)
		box:SetSize(460, 240)
		box:SetPoint("CENTER")
		box:SetFrameStrata("DIALOG")
		box:EnableMouse(true)
		box:SetMovable(true)
		box:RegisterForDrag("LeftButton")
		box:SetScript("OnDragStart", box.StartMoving)
		box:SetScript("OnDragStop", box.StopMovingOrSizing)
		Theme.Window(box, 26)
		tinsert(UISpecialFrames, "AFOProfileText")
		box.title = box:CreateFontString(nil, "OVERLAY")
		Theme.TitleFont(box.title, 14)
		box.title:SetPoint("TOPLEFT", 12, -7)
		box.hint = Theme.Text(box, 11, Theme.colors.muted)
		box.hint:SetPoint("TOPLEFT", 10, -32)
		box.hint:SetPoint("RIGHT", -10, 0)
		local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
		sf:SetPoint("TOPLEFT", 10, -52)
		sf:SetPoint("BOTTOMRIGHT", -30, 40)
		local eb = CreateFrame("EditBox", nil, sf)
		eb:SetMultiLine(true)
		eb:SetAutoFocus(false)
		eb:SetFontObject(ChatFontNormal)
		eb:SetWidth(410)
		eb:SetScript("OnEscapePressed", function() box:Hide() end)
		sf:SetScrollChild(eb)
		box.edit = eb
		local ok = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
		ok:SetSize(110, 24)
		ok:SetPoint("BOTTOMRIGHT", -10, 10)
		box.ok = ok
		local close = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
		close:SetSize(90, 24)
		close:SetPoint("RIGHT", ok, "LEFT", -6, 0)
		close:SetText("Chiudi")
		close:SetScript("OnClick", function() box:Hide() end)
	end
	box.title:SetText(title)
	box.edit:SetText(text or "")
	box.ok:SetShown(onOk ~= nil)
	box.ok:SetText("Importa")
	box.ok:SetScript("OnClick", function() if onOk then onOk(box.edit:GetText()) end end)
	if onOk then
		box.hint:SetText("Incolla qui sotto il testo del profilo (Ctrl+V) e premi Importa.")
	else
		box.hint:SetText("Seleziona tutto (Ctrl+A), copia (Ctrl+C) e mandalo a chi vuoi.")
	end
	box:Show()
	box.edit:SetFocus()
	if not onOk then box.edit:HighlightText() end
end

--------------------------------------------------------------------------------
-- Comando
--------------------------------------------------------------------------------

local function list()
	local names = {}
	for n in pairs(ns.db.profiles or {}) do names[#names + 1] = n end
	table.sort(names)
	return names
end

ns.Command("profilo", "salva, carica e condividi la disposizione dell'interfaccia", function(arg)
	local cmd, name = (arg or ""):match("^(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "salva" and name ~= "" then
		Profiles.Save(name)
		ns.Print("profilo \"" .. name .. "\" salvato.")
	elseif cmd == "carica" and name ~= "" then
		if Profiles.Load(name) then ns.Print("profilo \"" .. name .. "\" caricato: scrivi /reload per vederlo.")
		else ns.Print("non trovo il profilo \"" .. name .. "\".") end
	elseif cmd == "elimina" and name ~= "" then
		if ns.db.profiles then ns.db.profiles[name] = nil end
		ns.Print("profilo \"" .. name .. "\" eliminato.")
	elseif cmd == "esporta" and name ~= "" then
		local text = Profiles.Export(name)
		if text then textWindow("Esporta \"" .. name .. "\"", text)
		else ns.Print("non trovo il profilo \"" .. name .. "\".") end
	elseif cmd == "importa" then
		textWindow("Importa un profilo", "", function(text)
			local n, err = Profiles.Import(text)
			if n then
				box:Hide()
				ns.Print("profilo \"" .. n .. "\" importato. Per usarlo: /afo profilo carica " .. n .. " e poi /reload.")
			else
				ns.Print("non riesco a importarlo: " .. err .. ".")
			end
		end)
	else
		local names = list()
		ns.Print("profili: " .. (#names > 0 and table.concat(names, ", ") or "nessuno"))
		print("  /afo profilo salva <nome>  |  carica <nome>  |  elimina <nome>")
		print("  /afo profilo esporta <nome>  (testo da condividere)  |  importa")
	end
end)
