--------------------------------------------------------------------------------
-- All For One: comodità
--   * dal mercante: ripara tutto e vende gli oggetti grigi (tieni premuto
--     Shift mentre apri il mercante per saltare)
--   * quest automatiche (spente di default): accetta e consegna da sole;
--     Shift le sospende; se c'è una ricompensa da scegliere scegli tu
--   * pannello info: ora sta in InfoPanel.lua
--   * numeri sui cooldown (impostazione del gioco)
--   * font di All For One in tutta l'interfaccia
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local function money(copper)
	if GetCoinTextureString then
		local ok, s = pcall(GetCoinTextureString, copper)
		if ok and s then return s end
	end
	local g = math.floor(copper / 10000)
	local s = math.floor((copper % 10000) / 100)
	local c = copper % 100
	return string.format("%dg %ds %dc", g, s, c)
end

--------------------------------------------------------------------------------
-- Mercante
--------------------------------------------------------------------------------

local NUM_BAGS = NUM_BAG_SLOTS or 4
local selling = false

local function bagItem(bag, slot)
	if C_Container and C_Container.GetContainerItemInfo then
		return Safe.Call(C_Container.GetContainerItemInfo, bag, slot)
	end
end

local function sellJunk()
	if selling or not (C_Container and C_Container.UseContainerItem) then return end
	local queue, total = {}, 0
	for bag = 0, NUM_BAGS do
		local slots = Safe.Call(C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, slots do
			local info = bagItem(bag, slot)
			if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
				local price = 0
				if C_Item and C_Item.GetItemInfo and info.itemID then
					price = select(11, Safe.Call(C_Item.GetItemInfo, info.itemID)) or 0
				end
				total = total + price * (info.stackCount or 1)
				queue[#queue + 1] = { bag, slot }
			end
		end
	end
	if #queue == 0 then return end
	selling = true
	local i = 0
	local function step()
		i = i + 1
		if i > #queue or not (MerchantFrame and MerchantFrame:IsShown()) then
			selling = false
			if total > 0 then ns.Print("venduti " .. #queue .. " oggetti grigi per " .. money(total) .. ".") end
			return
		end
		Safe.Call(C_Container.UseContainerItem, queue[i][1], queue[i][2])
		C_Timer.After(0.2, step)
	end
	step()
end

local function repair()
	if not (CanMerchantRepair and Safe.Call(CanMerchantRepair)) then return end
	local cost, canRepair = Safe.Call(GetRepairAllCost)
	if not (canRepair and cost and cost > 0) then return end
	if GetMoney() < cost then
		ns.Print("non hai abbastanza oro per riparare tutto (" .. money(cost) .. ").")
		return
	end
	Safe.Call(RepairAllItems, false)
	ns.Print("riparato tutto per " .. money(cost) .. ".")
end

ns.On("MERCHANT_SHOW", function()
	if IsShiftKeyDown() then return end
	if ns.db.qol.autoRepair then repair() end
	if ns.db.qol.sellJunk then C_Timer.After(0.3, sellJunk) end
end)

--------------------------------------------------------------------------------
-- Quest automatiche
--------------------------------------------------------------------------------

local function questAutomationOn()
	return ns.db.qol.autoQuest and not IsShiftKeyDown()
end

ns.On("QUEST_DETAIL", function()
	if questAutomationOn() and AcceptQuest then Safe.Call(AcceptQuest) end
end)

ns.On("QUEST_ACCEPT_CONFIRM", function()
	if questAutomationOn() and ConfirmAcceptQuest then Safe.Call(ConfirmAcceptQuest) end
end)

ns.On("QUEST_PROGRESS", function()
	if questAutomationOn() and IsQuestCompletable and Safe.Call(IsQuestCompletable) then
		Safe.Call(CompleteQuest)
	end
end)

ns.On("QUEST_COMPLETE", function()
	if not questAutomationOn() then return end
	local choices = Safe.Call(GetNumQuestChoices) or 0
	if choices <= 1 then
		Safe.Call(GetQuestReward, choices)
	else
		ns.Print("scegli tu la ricompensa.")
	end
end)

ns.On("GOSSIP_SHOW", function()
	if not (questAutomationOn() and C_GossipInfo) then return end
	local active = Safe.Call(C_GossipInfo.GetActiveQuests) or {}
	for _, q in ipairs(active) do
		if q.isComplete and q.questID then
			Safe.Call(C_GossipInfo.SelectActiveQuest, q.questID)
			return
		end
	end
	local available = Safe.Call(C_GossipInfo.GetAvailableQuests) or {}
	if available[1] and available[1].questID then
		Safe.Call(C_GossipInfo.SelectAvailableQuest, available[1].questID)
	end
end)

ns.On("QUEST_GREETING", function()
	if not questAutomationOn() then return end
	for i = 1, (Safe.Call(GetNumActiveQuests) or 0) do
		local _, complete = Safe.Call(GetActiveTitle, i)
		if complete then Safe.Call(SelectActiveQuest, i) return end
	end
	if (Safe.Call(GetNumAvailableQuests) or 0) > 0 then Safe.Call(SelectAvailableQuest, 1) end
end)

--------------------------------------------------------------------------------
-- Font di All For One in tutta l'interfaccia
--------------------------------------------------------------------------------

local function applyUIFont()
	if not ns.db.qol.uiFont or Theme.font == Theme.gameFont then return end
	if not GetFonts then return end
	local names = Safe.Call(GetFonts)
	if type(names) ~= "table" then return end
	for _, name in ipairs(names) do
		local obj = _G[name]
		-- Nomi sopra i personaggi e targhette: li gestisce styleNames.
		if type(name) == "string" and (name:find("NamePlate") or name:find("World")) then obj = nil end
		if type(obj) == "table" and obj.GetFont and obj.SetFont then
			local ok, file, size, flags = pcall(obj.GetFont, obj)
			if ok and file and size then
				pcall(obj.SetFont, obj, Theme.font, size, flags or "")
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Nomi sopra i personaggi
--   Nome e gilda, niente titoli e niente nomi dei famigli/guardiani degli
--   altri (in città erano un muro di testo). Targhette nel font dell'add-on,
--   più piccole e con contorno.
--------------------------------------------------------------------------------

local NAME_CVARS = {
	UnitNameGuildTitle = "0", UnitNamePlayerPVPTitle = "0",
	UnitNameFriendlyPetName = "0", UnitNameFriendlyGuardianName = "0", UnitNameFriendlyTotemName = "0",
	UnitNameEnemyPetName = "0", UnitNameEnemyGuardianName = "0", UnitNameEnemyTotemName = "0",
	UnitNamePlayerGuild = "1",
}

local NAMEPLATE_FONTS = {
	SystemFont_NamePlate = 10, SystemFont_NamePlateFixed = 10,
	SystemFont_LargeNamePlate = 12, SystemFont_LargeNamePlateFixed = 12,
	SystemFont_NamePlateCastBar = 9,
}

local function styleNames()
	if not ns.db.qol.cleanNames then return end
	if C_CVar and C_CVar.SetCVar and not InCombatLockdown() then
		for k, v in pairs(NAME_CVARS) do Safe.Call(C_CVar.SetCVar, k, v) end
	end
	for name, size in pairs(NAMEPLATE_FONTS) do
		local obj = _G[name]
		if obj and obj.SetFont then pcall(obj.SetFont, obj, Theme.fontBold, size, "OUTLINE") end
	end
end
-- Font dei nomi nel mondo (vale dal prossimo accesso).
if Theme.fontBold then UNIT_NAME_FONT = Theme.fontBold end

--------------------------------------------------------------------------------
-- Avvio e opzioni
--------------------------------------------------------------------------------

ns.OnInit(function()
	applyUIFont()
end)

ns.OnLogin(function()
	applyUIFont()
	styleNames()
	-- Numeri sui cooldown: lo accendiamo una volta sola, poi decidi tu.
	if not ns.db.qol.cooldownNumbersSet and C_CVar and C_CVar.SetCVar then
		ns.db.qol.cooldownNumbersSet = true
		Safe.Call(C_CVar.SetCVar, "countdownForCooldowns", "1")
	end
end)

ns.Toggle("Comodità", "Nomi puliti sopra i personaggi (nome e gilda, niente titoli e famigli altrui)", "qol", "cleanNames",
	function(v) if v then styleNames() else ns.Print("Per riavere tutti i nomi: Opzioni di gioco > Interfaccia > Nomi.") end end)
ns.Toggle("Comodità", "Ripara tutto dal mercante", "qol", "autoRepair")
ns.Toggle("Comodità", "Vendi gli oggetti grigi dal mercante", "qol", "sellJunk", nil,
	"Tieni premuto Shift mentre apri il mercante per non vendere niente.")
ns.Toggle("Comodità", "Accetta e consegna le quest da solo", "qol", "autoQuest", nil,
	"Shift sospende. Se c'è una ricompensa da scegliere, scegli tu.")
ns.Toggle("Comodità", "Font di All For One in tutta l'interfaccia", "qol", "uiFont",
	function(v) if v then applyUIFont() else ns.Print("Per tornare al font di Blizzard serve /reload.") end end,
	"Per tornare al font di Blizzard serve /reload.")
ns.Option({
	section = "Comodità", label = "Numeri sui cooldown (impostazione del gioco)",
	get = function() return C_CVar and C_CVar.GetCVarBool and Safe.Call(C_CVar.GetCVarBool, "countdownForCooldowns") or false end,
	set = function(v) if C_CVar then Safe.Call(C_CVar.SetCVar, "countdownForCooldowns", v and "1" or "0") end end,
})
