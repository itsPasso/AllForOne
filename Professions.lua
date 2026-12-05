--------------------------------------------------------------------------------
-- All For One: assistente professioni
--   * Quando apri una professione di crafting compare un pannello a fianco:
--     le ricette che ti fanno salire di livello (arancioni sicure, poi
--     gialle), quante ne puoi fare con quello che hai, e la lista della spesa
--     dei materiali che mancano per la prima. Click su una ricetta: la
--     seleziona nella finestra del gioco.
--     I dati sono quelli del gioco (le ricette che conosci e il loro
--     colore), quindi sono sempre giusti anche se Forever cambia qualcosa.
--   * /afo professioni: riepilogo di tutte le tue professioni. Per miniera ed
--     erboristeria dice cosa puoi raccogliere ora, cosa si sblocca dopo e in
--     quali zone andare, con il pulsante per il giro dei nodi.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Prof = {}
ns.Professions = Prof

--------------------------------------------------------------------------------
-- Dati di raccolta (classici, 1-300)
--------------------------------------------------------------------------------

local GATHER = {
	mining = {
		label = "Estrazione",
		nodes = {
			{ 1, "Copper Vein" }, { 65, "Tin Vein" }, { 75, "Silver Vein" }, { 125, "Iron Deposit" },
			{ 155, "Gold Vein" }, { 175, "Mithril Deposit" }, { 230, "Truesilver Deposit" },
			{ 230, "Dark Iron Deposit" }, { 245, "Small Thorium Vein" }, { 275, "Rich Thorium Vein" },
		},
		zones = {
			{ 1, 65, "Durotar, Mulgore, Elwynn, Dun Morogh, Tirisfal, Darkshore" },
			{ 65, 125, "The Barrens, Westfall, Redridge, Silverpine, Hillsbrad, Ashenvale" },
			{ 125, 175, "Desolace, Thousand Needles, Arathi, Stranglethorn, Badlands" },
			{ 175, 245, "Tanaris, The Hinterlands, Searing Gorge, Feralas, Azshara" },
			{ 245, 300, "Un'Goro, Winterspring, Burning Steppes, Eastern Plaguelands, Silithus" },
		},
		kind = "miniera",
	},
	herb = {
		label = "Erboristeria",
		nodes = {
			{ 1, "Peacebloom / Silverleaf" }, { 15, "Earthroot" }, { 50, "Mageroyal" }, { 70, "Briarthorn" },
			{ 85, "Stranglekelp" }, { 100, "Bruiseweed" }, { 115, "Wild Steelbloom" }, { 120, "Grave Moss" },
			{ 125, "Kingsblood" }, { 150, "Liferoot" }, { 160, "Fadeleaf" }, { 170, "Goldthorn" },
			{ 185, "Khadgar's Whisker" }, { 195, "Wintersbite" }, { 205, "Firebloom" }, { 210, "Purple Lotus" },
			{ 220, "Arthas' Tears" }, { 230, "Sungrass" }, { 235, "Blindweed" }, { 245, "Ghost Mushroom" },
			{ 250, "Gromsblood" }, { 260, "Golden Sansam" }, { 270, "Dreamfoil" }, { 280, "Mountain Silversage" },
			{ 285, "Plaguebloom" }, { 290, "Icecap" }, { 300, "Black Lotus" },
		},
		zones = {
			{ 1, 70, "Zone iniziali, Darkshore, Silverpine, The Barrens" },
			{ 70, 125, "The Barrens, Wetlands, Hillsbrad, Ashenvale, Stonetalon" },
			{ 125, 205, "Arathi, Stranglethorn, Desolace, Swamp of Sorrows, Dustwallow" },
			{ 205, 270, "Feralas, Tanaris, The Hinterlands, Un'Goro, Felwood" },
			{ 270, 300, "Felwood, Winterspring, Western/Eastern Plaguelands, Silithus" },
		},
		kind = "erba",
	},
}

local function gatherKey(name, skillLine)
	name = (name or ""):lower()
	if skillLine == 186 or name == "mining" or name == "estrazione" then return "mining" end
	if skillLine == 182 or name == "herbalism" or name == "erboristeria" then return "herb" end
end

-- Tutte le professioni del personaggio: { name, level, max, skillLine, icon }.
local function myProfessions()
	local list = {}
	if GetProfessions and GetProfessionInfo then
		local indices = { Safe.Call(GetProfessions) }
		for i = 1, 6 do
			local idx = indices[i]
			if idx then
				local name, icon, level, max, _, _, skillLine = Safe.Call(GetProfessionInfo, idx)
				if name then
					list[#list + 1] = { name = name, icon = icon, level = level or 0, max = max or 0, skillLine = skillLine }
				end
			end
		end
	end
	if #list == 0 and C_SkillInfo and C_SkillInfo.GetNumSkillLines then
		for i = 1, (Safe.Call(C_SkillInfo.GetNumSkillLines) or 0) do
			local line = Safe.Call(C_SkillInfo.GetSkillLineInfo, i)
			if line and line.isProfession then
				list[#list + 1] = {
					name = line.name, level = line.skillRank or line.skillLevel or 0,
					max = line.skillMaxRank or line.maxSkillLevel or 0, skillLine = line.skillID,
				}
			end
		end
	end
	return list
end

--------------------------------------------------------------------------------
-- Pannello a fianco della finestra della professione
--------------------------------------------------------------------------------

local panel, rowsFrame
local rows, shopRows = {}, {}

local DIFF = { [0] = { 1, 0.5, 0.25, "sicura" }, [1] = { 1, 0.85, 0.25, "probabile" }, [2] = { 0.35, 0.8, 0.35, "rara" } }

local function tradeWindow()
	local f = _G.ProfessionsFrame
	if f and f:IsShown() then return f end
	f = _G.TradeSkillFrame
	if f and f:IsShown() then return f end
end

local function itemCount(itemID)
	if C_Item and C_Item.GetItemCount then return Safe.Call(C_Item.GetItemCount, itemID, true) or 0 end
	if GetItemCount then return Safe.Call(GetItemCount, itemID, true) or 0 end
	return 0
end

local function itemNameOf(itemID)
	if C_Item and C_Item.GetItemNameByID then
		local n = Safe.Call(C_Item.GetItemNameByID, itemID)
		if n then return n end
	end
	return "Oggetto " .. itemID
end

local function reagentsOf(recipeID)
	local list = {}
	local schematic = Safe.Call(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
	for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
		local first = slot.reagents and slot.reagents[1]
		local basic = slot.reagentType == nil or slot.reagentType == 1
			or (Enum and Enum.CraftingReagentType and slot.reagentType == Enum.CraftingReagentType.Basic)
		if first and first.itemID and basic then
			list[#list + 1] = { itemID = first.itemID, need = slot.quantityRequired or 1 }
		end
	end
	return list
end

local function suggestions()
	local out = {}
	if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs) then return out end
	for _, id in ipairs(Safe.Call(C_TradeSkillUI.GetAllRecipeIDs) or {}) do
		local info = Safe.Call(C_TradeSkillUI.GetRecipeInfo, id)
		if info and info.learned and not info.isRecraft then
			local d = info.relativeDifficulty
			if d == 0 or d == 1 then
				out[#out + 1] = { id = id, name = info.name, diff = d, available = info.numAvailable or 0, icon = info.icon }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.diff ~= b.diff then return a.diff < b.diff end
		if (a.available > 0) ~= (b.available > 0) then return a.available > 0 end
		return (a.name or "") < (b.name or "")
	end)
	return out
end

local function getRow(list, parent, i, height)
	local r = list[i]
	if r then return r end
	r = CreateFrame("Button", nil, parent)
	r:SetHeight(height)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetTexture(Theme.white)
	r.hl:SetVertexColor(1, 1, 1, 0.06)
	r.hl:SetAllPoints()
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(height - 4, height - 4)
	r.icon:SetPoint("LEFT", 2, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.text = r:CreateFontString(nil, "OVERLAY")
	r.text:SetFont(Theme.font, 12, "")
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.text:SetPoint("RIGHT", -60, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.right = r:CreateFontString(nil, "OVERLAY")
	r.right:SetFont(Theme.fontBold, 11, "")
	r.right:SetPoint("RIGHT", -4, 0)
	r:SetScript("OnEnter", function(self) self.hl:Show() end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() end)
	list[i] = r
	return r
end

local MAX_SUGGEST, CRAFTS = 8, 5

function Prof.Update()
	if not panel then return end
	local win = tradeWindow()
	if not (win and ns.db.prof.assistant) then panel:Hide() return end
	-- SkillUp Forever fa già da assistente dentro la finestra: niente doppioni.
	if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("SkillUpForever") then panel:Hide() return end
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", win, "TOPRIGHT", 6, 0)
	panel:Show()

	-- Livello della professione aperta.
	local info = C_TradeSkillUI.GetChildProfessionInfo and Safe.Call(C_TradeSkillUI.GetChildProfessionInfo)
	if not (info and info.professionName) then
		info = C_TradeSkillUI.GetBaseProfessionInfo and Safe.Call(C_TradeSkillUI.GetBaseProfessionInfo)
	end
	if info and info.professionName then
		panel.title:SetText(string.format("%s  %s%d / %d|r", info.professionName,
			Theme.Hex(Theme.colors.muted), info.skillLevel or 0, info.maxSkillLevel or 0))
	else
		panel.title:SetText("Professione")
	end

	local list = suggestions()
	local y = 0
	for i = 1, MAX_SUGGEST do
		local s = list[i]
		local r = getRow(rows, rowsFrame, i, 22)
		if s then
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 0, -y)
			r:SetPoint("TOPRIGHT", rowsFrame, "TOPRIGHT", 0, -y)
			r.icon:SetTexture(s.icon or 134400)
			local c = DIFF[s.diff]
			r.text:SetText(s.name or "")
			r.text:SetTextColor(c[1], c[2], c[3])
			if s.available > 0 then
				r.right:SetText("|cff7be08fpuoi " .. s.available .. "|r")
			else
				r.right:SetText(Theme.Hex(Theme.colors.muted) .. "mancano mat.|r")
			end
			r:SetScript("OnClick", function()
				if C_TradeSkillUI.OpenRecipe then pcall(C_TradeSkillUI.OpenRecipe, s.id) end
				Prof.selected = s.id
				Prof.Update()
			end)
			r:Show()
			y = y + 24
		else
			r:Hide()
		end
	end
	if #list == 0 then
		panel.empty:SetText("Nessuna ricetta arancione o gialla:\nvai dall'istruttore a imparare\nricette nuove.")
		panel.empty:Show()
		y = 50
	else
		panel.empty:Hide()
	end
	rowsFrame:SetHeight(math.max(y, 1))

	-- Lista della spesa per la ricetta scelta (o la prima).
	local chosen
	for _, s in ipairs(list) do if s.id == Prof.selected then chosen = s break end end
	chosen = chosen or list[1]
	local sy = 0
	if chosen then
		panel.shopTitle:SetText(string.format("Per %d x %s:", CRAFTS, chosen.name or ""))
		panel.shopTitle:Show()
		local reagents = reagentsOf(chosen.id)
		for i, rg in ipairs(reagents) do
			local r = getRow(shopRows, panel.shop, i, 18)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", panel.shop, "TOPLEFT", 0, -sy)
			r:SetPoint("TOPRIGHT", panel.shop, "TOPRIGHT", 0, -sy)
			local icon = C_Item and C_Item.GetItemIconByID and Safe.Call(C_Item.GetItemIconByID, rg.itemID)
			r.icon:SetTexture(icon or 134400)
			r.text:SetText(itemNameOf(rg.itemID))
			r.text:SetTextColor(0.9, 0.9, 0.9)
			local have, need = itemCount(rg.itemID), rg.need * CRAFTS
			local col = have >= need and "|cff7be08f" or "|cffff7766"
			r.right:SetText(string.format("%s%d|r/%d", col, have, need))
			r:SetScript("OnClick", nil)
			r:Show()
			sy = sy + 19
		end
		for i = #reagents + 1, #shopRows do shopRows[i]:Hide() end
	else
		panel.shopTitle:Hide()
		for _, r in ipairs(shopRows) do r:Hide() end
	end
	panel.shop:SetHeight(math.max(sy, 1))
	panel:SetHeight(40 + rowsFrame:GetHeight() + 30 + sy + 14)
end

local function build()
	panel = CreateFrame("Frame", "AFOProfessionAssistant", UIParent)
	panel:SetSize(280, 300)
	panel:SetFrameStrata("HIGH")
	panel:SetClampedToScreen(true)
	Theme.Window(panel, 26)
	panel.title = panel:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(panel.title, 14)
	panel.title:SetPoint("TOPLEFT", 12, -7)

	local sub = panel:CreateFontString(nil, "OVERLAY")
	sub:SetFont(Theme.fontBold, 11, "")
	local m = Theme.colors.muted
	sub:SetTextColor(m[1], m[2], m[3])
	sub:SetPoint("TOPLEFT", 10, -32)
	sub:SetText("Per salire di livello")

	rowsFrame = CreateFrame("Frame", nil, panel)
	rowsFrame:SetPoint("TOPLEFT", 8, -48)
	rowsFrame:SetPoint("TOPRIGHT", -8, -48)
	rowsFrame:SetHeight(1)

	panel.empty = panel:CreateFontString(nil, "OVERLAY")
	panel.empty:SetFont(Theme.font, 12, "")
	panel.empty:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 2, -2)
	panel.empty:SetJustifyH("LEFT")

	panel.shopTitle = panel:CreateFontString(nil, "OVERLAY")
	panel.shopTitle:SetFont(Theme.fontBold, 11, "")
	panel.shopTitle:SetTextColor(m[1], m[2], m[3])
	panel.shopTitle:SetPoint("TOPLEFT", rowsFrame, "BOTTOMLEFT", 2, -12)
	panel.shopTitle:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
	panel.shopTitle:SetJustifyH("LEFT")
	panel.shopTitle:SetWordWrap(false)

	panel.shop = CreateFrame("Frame", nil, panel)
	panel.shop:SetPoint("TOPLEFT", panel.shopTitle, "BOTTOMLEFT", -2, -4)
	panel.shop:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
	panel.shop:SetHeight(1)
	panel:Hide()
end

local pending = false
local function requestUpdate()
	if pending then return end
	pending = true
	C_Timer.After(0.1, function()
		pending = false
		local ok, err = pcall(Prof.Update)
		if not ok then geterrorhandler()(err) end
	end)
end

ns.OnLogin(function()
	if not C_TradeSkillUI then return end
	build()
end)
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
	"BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED" }) do
	ns.On(e, function() requestUpdate() end)
end
ns.On("TRADE_SKILL_CLOSE", function() if panel then panel:Hide() end end)

--------------------------------------------------------------------------------
-- /afo professioni: riepilogo e consigli di raccolta
--------------------------------------------------------------------------------

local summary

local function gatherAdvice(key, level)
	local g = GATHER[key]
	local now, nextNode = {}, nil
	for _, n in ipairs(g.nodes) do
		if n[1] <= level then now[#now + 1] = n[2]
		elseif not nextNode then nextNode = n end
	end
	local zone
	for _, z in ipairs(g.zones) do
		if level >= z[1] and level < z[2] then zone = z[3] break end
	end
	zone = zone or g.zones[#g.zones][3]
	local lines = {}
	-- I nodi più utili sono gli ultimi sbloccati (danno ancora punti).
	local best = {}
	for i = math.max(1, #now - 1), #now do best[#best + 1] = now[i] end
	lines[#lines + 1] = "Raccogli ora: |cffffffff" .. table.concat(best, ", ") .. "|r"
	if nextNode then
		lines[#lines + 1] = string.format("Prossimo: |cffffffff%s|r a %d", nextNode[2], nextNode[1])
	end
	lines[#lines + 1] = "Dove andare: |cffffffff" .. zone .. "|r"
	return table.concat(lines, "\n"), g.kind
end

local function buildSummary()
	summary = CreateFrame("Frame", "AFOProfessionSummary", UIParent)
	summary:SetSize(380, 100)
	summary:SetPoint("CENTER", 0, 80)
	summary:SetFrameStrata("DIALOG")
	summary:SetClampedToScreen(true)
	summary:SetMovable(true)
	summary:EnableMouse(true)
	summary:RegisterForDrag("LeftButton")
	summary:SetScript("OnDragStart", summary.StartMoving)
	summary:SetScript("OnDragStop", summary.StopMovingOrSizing)
	Theme.Window(summary, 26)
	tinsert(UISpecialFrames, "AFOProfessionSummary")
	local title = summary:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 12, -7)
	title:SetText("Professioni")
	local close = CreateFrame("Button", nil, summary)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -3, -2)
	local x = close:CreateFontString(nil, "OVERLAY")
	x:SetFont(Theme.fontBold, 16, "")
	x:SetPoint("CENTER")
	x:SetText("×")
	close:SetScript("OnClick", function() summary:Hide() end)
	summary.blocks = {}
	summary:Hide()
end

function Prof.ShowSummary()
	if not summary then buildSummary() end
	for _, b in ipairs(summary.blocks) do b:Hide() end
	local y = 34
	local profs = myProfessions()
	for i, p in ipairs(profs) do
		local b = summary.blocks[i]
		if not b then
			b = CreateFrame("Frame", nil, summary)
			b.name = b:CreateFontString(nil, "OVERLAY")
			b.name:SetFont(Theme.fontBold, 13, "")
			b.name:SetPoint("TOPLEFT", 0, 0)
			b.bar = Theme.Bar(b)
			b.bar:SetHeight(6)
			b.bar:SetPoint("TOPLEFT", 0, -18)
			b.bar:SetPoint("TOPRIGHT", 0, -18)
			local a = Theme.colors.accent
			b.bar:SetStatusBarColor(a[1], a[2], a[3])
			b.text = b:CreateFontString(nil, "OVERLAY")
			b.text:SetFont(Theme.font, 12, "")
			b.text:SetPoint("TOPLEFT", 0, -30)
			b.text:SetPoint("RIGHT", 0, 0)
			b.text:SetJustifyH("LEFT")
			local m = Theme.colors.muted
			b.text:SetTextColor(m[1], m[2], m[3])
			b.go = CreateFrame("Button", nil, b)
			b.go:SetSize(90, 20)
			b.go:SetPoint("TOPRIGHT", 0, 2)
			local gbg = b.go:CreateTexture(nil, "BACKGROUND")
			gbg:SetTexture(Theme.white)
			local c = Theme.colors.button
			gbg:SetVertexColor(c[1], c[2], c[3], c[4])
			gbg:SetAllPoints()
			b.go.text = b.go:CreateFontString(nil, "OVERLAY")
			b.go.text:SetFont(Theme.fontBold, 11, "")
			b.go.text:SetPoint("CENTER")
			b.go.text:SetText("Giro dei nodi")
			summary.blocks[i] = b
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", summary, "TOPLEFT", 12, -y)
		b:SetPoint("RIGHT", summary, "RIGHT", -12, 0)
		b.name:SetText(string.format("%s  %s%d / %d|r", p.name, Theme.Hex(Theme.colors.muted), p.level, p.max))
		b.bar:SetMinMaxValues(0, math.max(p.max, 1))
		b.bar:SetValue(p.level)
		local key = gatherKey(p.name, p.skillLine)
		local h = 32
		if key then
			local advice, kind = gatherAdvice(key, p.level)
			b.text:SetText(advice)
			b.text:Show()
			b.go:Show()
			b.go:SetScript("OnClick", function()
				local fn = ns.commands and ns.commands["giro"]
				if fn then fn(kind) end
				summary:Hide()
			end)
			h = 32 + b.text:GetStringHeight() + 6
		else
			b.text:SetText("Apri la professione: a fianco trovi le ricette che ti fanno salire.")
			b.text:Show()
			b.go:Hide()
			h = 32 + 18
		end
		b:SetHeight(h)
		b:Show()
		y = y + h + 12
	end
	if #profs == 0 then y = y + 20 end
	summary:SetHeight(y + 8)
	summary:Show()
end

ns.Command("professioni", "riepilogo delle professioni e dove raccogliere", function() Prof.ShowSummary() end)

ns.Toggle("Professioni", "Assistente a fianco della finestra della professione", "prof", "assistant", function() requestUpdate() end)
