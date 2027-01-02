--------------------------------------------------------------------------------
-- All For One: Retail: impostazioni in un codice
--   Trasforma le impostazioni in un testo da copiare e lo rilegge. Dal testo si
--   prendono solo voci che l'add-on conosce, del tipo giusto e, per le scelte,
--   tra quelle possibili: un codice sbagliato non può rovinare niente.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local PREFIX = "RB1:"
local POINTS = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 1, CENTER = 1, RIGHT = 1, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }

local Share = {}
ns.Share = Share

local function number(v) return type(v) == "number" and v == v and math.abs(v) < 100000 end

-- Copia da data le voci che esistono anche nei valori di base.
local function take(target, defaults, data, m)
	for key, default in pairs(defaults) do
		local v = data[key]
		if type(v) == type(default) then
			if type(default) == "table" then
				take(target[key], default, v, ns.modules[key])
			elseif type(v) ~= "number" or number(v) then
				local choice
				for _, o in ipairs(m and m.options or {}) do if o.key == key and o.type == "choice" then choice = o end end
				if not choice then
					target[key] = v
				else
					for _, c in ipairs(choice.values) do
						if c[1] == v or (number(v) and number(c[1]) and math.abs(c[1] - v) < 0.001) then target[key] = c[1] end
					end
				end
			end
		end
	end
end

function Share.Export()
	local data = {}
	for key in pairs(ns.defaults.global) do data[key] = ns.db[key] end
	data.points = ns.CurrentPoints()
	local packed = C_EncodingUtil.CompressString(C_EncodingUtil.SerializeCBOR(data))
	return PREFIX .. C_EncodingUtil.EncodeBase64(packed)
end

function Share.Import(text)
	text = (text or ""):gsub("%s", "")
	if text:sub(1, #PREFIX) ~= PREFIX then return false end
	local packed = Safe.Call(C_EncodingUtil.DecodeBase64, text:sub(#PREFIX + 1))
	local plain = packed and Safe.Call(C_EncodingUtil.DecompressString, packed)
	local data = plain and Safe.Call(C_EncodingUtil.DeserializeCBOR, plain)
	if type(data) ~= "table" then return false end
	take(ns.db, ns.defaults.global, data)
	if type(data.points) == "table" then
		wipe(ns.db.points)
		wipe(ns.db.specPoints)
		for key, p in pairs(data.points) do
			if type(key) == "string" and type(p) == "table" and POINTS[p[1]] and POINTS[p[2]] and number(p[3]) and number(p[4]) then
				ns.db.points[key] = { p[1], p[2], p[3], p[4] }
			end
		end
	end
	return true
end

--------------------------------------------------------------------------------
-- Finestra
--------------------------------------------------------------------------------

local win

local function build()
	win = Theme.Window("RetailBetaShare", "Impostazioni in un codice")
	win:SetSize(440, 250)
	win:SetFrameStrata("DIALOG")
	tinsert(UISpecialFrames, "RetailBetaShare")
	local help = Theme.Text(win, "GameFontHighlight")
	help:SetPoint("TOPLEFT", 18, -36)
	help:SetWidth(404)
	help:SetWordWrap(true)
	help:SetText("Queste sono le tue impostazioni: Ctrl+C per copiarle e darle a un amico. Per usare le sue, incolla qui il suo codice con Ctrl+V.")
	local box = CreateFrame("ScrollFrame", nil, win, "InputScrollFrameTemplate")
	box:SetSize(396, 110)
	box:SetPoint("TOPLEFT", 22, -80)
	box.CharCount:Hide()
	win.edit = box.EditBox
	win.edit:SetWidth(378)
	win.edit:SetFontObject("GameFontHighlightSmall")
	win.edit:SetScript("OnEscapePressed", function() win:Hide() end)
	win.message = Theme.Text(win, "GameFontHighlightSmall", { 1, 0.45, 0.4 })
	win.message:SetPoint("BOTTOMLEFT", 20, 20)
	Theme.Button(win, "Usa questo codice", 160, function()
		if InCombatLockdown() then win.message:SetText("Aspetta la fine del combattimento.") return end
		if Share.Import(win.edit:GetText()) then C_UI.Reload() else win.message:SetText("Il codice non è valido o è incompleto.") end
	end):SetPoint("BOTTOMRIGHT", -16, 14)
	win:SetScript("OnShow", function()
		win.message:SetText("")
		win.edit:SetText(Share.Export())
		win.edit:HighlightText()
		win.edit:SetFocus()
	end)
	win:Hide()
	ns.Movable(win, "share", "", { "CENTER", UIParent, "CENTER", 0, 60 }, nil, true)
end

function Share.Toggle()
	if not win then build() end
	win:SetShown(not win:IsShown())
end
ns.Command("codice", "copia o incolla le impostazioni", Share.Toggle)
