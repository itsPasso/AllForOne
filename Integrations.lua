--------------------------------------------------------------------------------
-- All For One: integrazione con gli altri add-on
--   Gli altri add-on restano installati e lavorano per All For One, ma la
--   loro interfaccia doppia sparisce:
--   * Questie: resta il database (quest, PNG, nodi) e restano le sue icone
--     su mappa e minimappa; il suo tracker viene nascosto (c'è il nostro).
--   * Pulsanti attorno alla minimappa (Questie, BugSack, OneForAll,
--     OpenMap...): nascosti e raccolti nel pulsante "Add-on" della barra dei
--     menu, con lo stesso click e lo stesso tooltip di prima.
--   * Journey fa cose che All For One fa già (guide con freccia): se l'opzione è accesa vengono disattivati per questo
--     personaggio dal prossimo /reload. Si riattivano dalla lista AddOns.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe, Theme = ns.Safe, ns.Theme

local Int = {}
ns.Integrations = Int

-- OpenMap resta: la sua mappa grande si sposta, si ingrandisce e si trascina.
local DUPLICATES = { "Journey" }
local EXTRA_BUTTONS = { "OpenMapMinimapButton", "QuestITMinimapButton" }
-- Nomi leggibili per chi nel menu si presenta col nome della cartella.
local NAMES = { ForeverDungeonJournal = "Dungeon Journal" }

--------------------------------------------------------------------------------
-- QuestIT con OpenMap: la traduzione dell'interfaccia sulla mappa del mondo
-- sposta il segnalino che metti. Resta accesa ovunque, tranne che sulla mappa.
--------------------------------------------------------------------------------

ns.On("ADDON_LOADED", function(_, name)
	if name ~= "QuestIT" or not ns.db then return end
	local interface = QuestIT and QuestIT.Interface
	if interface and interface.AddWindow and C_AddOns and C_AddOns.IsAddOnLoaded("OpenMap") then
		pcall(interface.AddWindow, "WorldMapFrame", nil, { exclude = { "WorldMapFrame" } })
	end
	-- Le versioni 0.42.1 - 0.43.1 spegnevano tutta l'interfaccia in italiano:
	-- la riaccendiamo, una volta sola.
	if ns.db.questITMapFix then
		ns.db.questITMapFix = nil
		if QuestITDB then QuestITDB.noInterface = nil end
	end
end)

--------------------------------------------------------------------------------
-- La vocina di BugSack ("fatality") a ogni errore: la spegniamo una volta
-- sola. Gli errori restano registrati; il suono si riaccende da BugSack.
--------------------------------------------------------------------------------

ns.OnLogin(function()
	if ns.db.bugSackMuted or type(BugSackDB) ~= "table" then return end
	ns.db.bugSackMuted = true
	BugSackDB.mute = true
end)

--------------------------------------------------------------------------------
-- Tracker di Questie
--------------------------------------------------------------------------------

local function keepHidden(f)
	if not f or f.afoHidden then
		if f then f:Hide() end
		return
	end
	f.afoHidden = true
	f:Hide()
	f:HookScript("OnShow", function(self)
		if ns.db.integration.hideQuestieTracker then self:Hide() end
	end)
end

local function hideQuestieTracker()
	if not ns.db.integration.hideQuestieTracker then return end
	for _, name in ipairs({ "Questie_BaseFrame", "Questie_HeaderFrame" }) do
		local f = _G[name]
		if f then pcall(keepHidden, f) end
	end
end

--------------------------------------------------------------------------------
-- Pulsanti della minimappa
--------------------------------------------------------------------------------

local collected = {}

local function hideButton(b)
	if not b or collected[b] then return end
	collected[b] = true
	b:SetAlpha(0)
	pcall(b.EnableMouse, b, false)
	b:HookScript("OnShow", function(self)
		if ns.db.integration.collectButtons then self:SetAlpha(0) end
	end)
end

local function scanMinimapButtons()
	if not ns.db.integration.collectButtons then return end
	for _, parent in ipairs({ Minimap, MinimapCluster, MinimapBackdrop }) do
		if parent and parent.GetChildren then
			for _, child in ipairs({ parent:GetChildren() }) do
				local name = child.GetName and child:GetName()
				if name and name:match("^LibDBIcon10_") then hideButton(child) end
			end
		end
	end
	for _, name in ipairs(EXTRA_BUTTONS) do
		if _G[name] then hideButton(_G[name]) end
	end
end

-- Le voci del menu: tutti i "lanciatori" registrati dagli add-on
-- (LibDataBroker) più i pulsanti fatti a mano che conosciamo.
local function launchers()
	local list = {}
	local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
	if ldb and ldb.DataObjectIterator then
		for name, obj in ldb:DataObjectIterator() do
			if type(obj) == "table" and (obj.type == "launcher" or obj.OnClick) and name ~= "AllForOne" then
				list[#list + 1] = { name = obj.label or NAMES[name] or name, icon = obj.icon, obj = obj }
			end
		end
	end
	for _, bname in ipairs(EXTRA_BUTTONS) do
		local b = _G[bname]
		if b then
			local icon
			for _, r in ipairs({ b:GetRegions() }) do
				if r:GetObjectType() == "Texture" and r:GetDrawLayer() == "ARTWORK" then icon = r:GetTexture() break end
			end
			list[#list + 1] = { name = (bname:gsub("MinimapButton", "")), icon = icon, button = b }
		end
	end
	table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
	return list
end

local flyout
local rows = {}

local function rowFor(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, flyout)
	r:SetHeight(24)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetTexture(Theme.white)
	r.hl:SetVertexColor(1, 1, 1, 0.06)
	r.hl:SetAllPoints()
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 6, 0)
	r.text = r:CreateFontString(nil, "OVERLAY")
	r.text:SetFont(Theme.font, 12, "")
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.text:SetPoint("RIGHT", -6, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		local e = self.entry
		if not e then return end
		if e.obj and e.obj.OnTooltipShow then
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			pcall(e.obj.OnTooltipShow, GameTooltip)
			GameTooltip:Show()
		elseif e.obj and e.obj.OnEnter then
			pcall(e.obj.OnEnter, self)
		else
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:AddLine(e.name, 1, 1, 1)
			GameTooltip:Show()
		end
	end)
	r:SetScript("OnLeave", function(self)
		self.hl:Hide()
		local e = self.entry
		if e and e.obj and e.obj.OnLeave then pcall(e.obj.OnLeave, self) end
		GameTooltip:Hide()
	end)
	r:SetScript("OnClick", function(self, button)
		local e = self.entry
		if not e then return end
		if e.obj and e.obj.OnClick then
			pcall(e.obj.OnClick, self, button)
		elseif e.button then
			-- Pulsante di un altro add-on (non di Blizzard): click diretto.
			pcall(e.button.Click, e.button, button)
		end
		flyout:Hide()
	end)
	rows[i] = r
	return r
end

local function buildFlyout()
	flyout = CreateFrame("Frame", "AFOAddonMenu", UIParent)
	flyout:SetFrameStrata("DIALOG")
	flyout:SetClampedToScreen(true)
	flyout:EnableMouse(true)
	Theme.Window(flyout, 24)
	tinsert(UISpecialFrames, "AFOAddonMenu")
	local title = flyout:CreateFontString(nil, "OVERLAY")
	Theme.TitleFont(title, 14)
	title:SetPoint("TOPLEFT", 12, -7)
	title:SetText("Add-on")
	flyout:Hide()
end

function Int.ToggleFlyout(anchor)
	if not flyout then buildFlyout() end
	if flyout:IsShown() then flyout:Hide() return end
	local list = launchers()
	local y = 28
	for i, e in ipairs(list) do
		local r = rowFor(i)
		r.entry = e
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 4, -y)
		r:SetPoint("TOPRIGHT", -4, -y)
		r.icon:SetTexture(e.icon or 134400)
		r.text:SetText(e.name)
		r:Show()
		y = y + 24
	end
	for i = #list + 1, #rows do rows[i]:Hide() end
	if #list == 0 then
		local r = rowFor(1)
		r.entry = nil
		r.icon:SetTexture(nil)
		r.text:SetText("Nessun add-on con un pulsante")
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 4, -y)
		r:SetPoint("TOPRIGHT", -4, -y)
		r:Show()
		y = y + 24
	end
	flyout:SetSize(220, y + 6)
	flyout:ClearAllPoints()
	if anchor then
		local _, ay = anchor:GetCenter()
		if ay and ay < UIParent:GetHeight() / 2 then
			flyout:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6)
		else
			flyout:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
		end
	else
		flyout:SetPoint("CENTER")
	end
	flyout:Show()
end

--------------------------------------------------------------------------------
-- Add-on doppioni
--------------------------------------------------------------------------------

local function disableDuplicates()
	if not ns.db.integration.disableDuplicates then return end
	if not (C_AddOns and C_AddOns.DisableAddOn and C_AddOns.IsAddOnLoaded) then return end
	local turnedOff = {}
	-- Questo client vuole il GUID del personaggio (col nome non spegne niente).
	local me = UnitGUID("player")
	for _, name in ipairs(DUPLICATES) do
		local loaded = Safe.Call(C_AddOns.IsAddOnLoaded, name)
		local state = C_AddOns.GetAddOnEnableState and Safe.Call(C_AddOns.GetAddOnEnableState, name, me)
		if loaded or (state and state > 0) then
			Safe.Call(C_AddOns.DisableAddOn, name, me)
			local after = C_AddOns.GetAddOnEnableState and Safe.Call(C_AddOns.GetAddOnEnableState, name, me)
			-- Solo se si è spento davvero: altrimenti la finestra tornerebbe a ogni avvio.
			if after == 0 or after == false then turnedOff[#turnedOff + 1] = name end
		end
	end
	if #turnedOff > 0 then
		C_Timer.After(5, function()
			ns.Print(table.concat(turnedOff, " e ") .. " fanno cose che All For One fa già: li ho disattivati per questo personaggio, dal prossimo /reload spariscono. Per riaverli: /afo opzioni, sezione Add-on.")
			-- Un pulsante per ricaricare subito: il click del giocatore può farlo,
			-- un timer no.
			if StaticPopupDialogs and StaticPopup_Show and not InCombatLockdown() then
				StaticPopupDialogs.AFO_RELOAD_DUPLICATES = StaticPopupDialogs.AFO_RELOAD_DUPLICATES or {
					text = "All For One ha spento %s, che fa cose che fa già lui (guide con bussola).\n\nRicarica l'interfaccia per toglierlo dallo schermo.",
					button1 = "Ricarica ora",
					button2 = "Dopo",
					OnAccept = function() ReloadUI() end,
					timeout = 0, whileDead = true, hideOnEscape = true,
				}
				StaticPopup_Show("AFO_RELOAD_DUPLICATES", table.concat(turnedOff, " e "))
			end
		end)
	end
end

--------------------------------------------------------------------------------
-- Avvio
--------------------------------------------------------------------------------

-- Le versioni 0.37.3-0.37.4 spegnevano anche OpenMap: lo riaccendiamo una volta.
local function restoreOpenMap()
	if ns.char.openMapRestored then return end
	ns.char.openMapRestored = true
	if not (C_AddOns and C_AddOns.EnableAddOn and C_AddOns.GetAddOnEnableState) then return end
	local me = UnitGUID("player")
	local state = Safe.Call(C_AddOns.GetAddOnEnableState, "OpenMap", me)
	if state == 0 then
		Safe.Call(C_AddOns.EnableAddOn, "OpenMap", me)
		C_Timer.After(6, function()
			ns.Print("ho riacceso OpenMap (mappa grande che si sposta e si ingrandisce): torna dal prossimo /reload.")
		end)
	end
end

ns.OnLogin(function()
	pcall(restoreOpenMap)
	hideQuestieTracker()
	scanMinimapButtons()
	disableDuplicates()
	for _, delay in ipairs({ 2, 6, 15 }) do
		C_Timer.After(delay, function()
			pcall(hideQuestieTracker)
			pcall(scanMinimapButtons)
		end)
	end
end)
ns.On("ADDON_LOADED", function()
	C_Timer.After(1, function()
		pcall(hideQuestieTracker)
		pcall(scanMinimapButtons)
	end)
end)

ns.Toggle("Add-on", "Nascondi il tracker di Questie (c'è quello di All For One)", "integration", "hideQuestieTracker",
	function(v)
		if v then hideQuestieTracker() else ns.Print("Serve /reload per rivederlo.") end
	end)
ns.Toggle("Add-on", "Raccogli i pulsanti della minimappa nel menu Add-on", "integration", "collectButtons",
	function(v)
		if v then scanMinimapButtons() else ns.Print("Serve /reload per rivederli sulla minimappa.") end
	end)
ns.Option({
	section = "Add-on", label = "Disattiva gli add-on doppioni (Journey)",
	get = function() return ns.db.integration.disableDuplicates end,
	set = function(v)
		ns.db.integration.disableDuplicates = v
		if not v and C_AddOns and C_AddOns.EnableAddOn then
			for _, name in ipairs(DUPLICATES) do Safe.Call(C_AddOns.EnableAddOn, name, UnitGUID("player")) end
			ns.Print("riattivati: tornano dal prossimo /reload.")
		end
	end,
	note = "Vale dal prossimo /reload.",
})
ns.Command("addon", "apre il menu con i pulsanti degli altri add-on", function() Int.ToggleFlyout() end)
