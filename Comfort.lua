--------------------------------------------------------------------------------
-- All For One: Retail: riparazione e missioni automatiche
--   Ripara appena apri un mercante che sa riparare.
--   Missioni automatiche, spente di base: accetta e consegna da sole. Se c'è
--   una ricompensa da scegliere, scegli tu. Shift sospende entrambe.
--------------------------------------------------------------------------------

local _, ns = ...
local Safe = ns.Safe

local function money(copper) return C_CurrencyInfo.GetCoinTextureString(copper) end

ns.On("MERCHANT_SHOW", function()
	if IsShiftKeyDown() or not ns.Enabled("repair") or not CanMerchantRepair() then return end
	local cost, can = GetRepairAllCost()
	if not can or cost <= 0 then return end
	if ns.db.repair.guild and IsInGuild() and Safe.Call(CanGuildBankRepair) then
		local limit = Safe.Call(GetGuildBankWithdrawMoney) or 0
		if limit < 0 or limit >= cost then -- -1: nessun limite
			RepairAllItems(true)
			ns.Print("riparato con la banca di gilda: " .. money(cost) .. ".")
			return
		end
	end
	if GetMoney() >= cost then
		RepairAllItems()
		ns.Print("riparato tutto per " .. money(cost) .. ".")
	else
		ns.Print("oro insufficiente per riparare: servono " .. money(cost) .. ".")
	end
end)

ns.Module({
	key = "repair", group = "Oggetti", name = "Riparazione", icon = "Interface\\Icons\\INV_Hammer_20",
	desc = "Ripara tutto appena parli con chi può farlo.",
	options = { { type = "check", key = "guild", label = "Usa prima l'oro della gilda", note = "Se la gilda te lo permette." } },
})

--------------------------------------------------------------------------------

local function auto() return ns.Enabled("quests") and not IsShiftKeyDown() end

ns.On("QUEST_DETAIL", function() if auto() then Safe.Call(AcceptQuest) end end)
ns.On("QUEST_PROGRESS", function()
	if auto() and Safe.Call(IsQuestCompletable) then Safe.Call(CompleteQuest) end
end)
ns.On("QUEST_COMPLETE", function()
	if not auto() then return end
	local choices = Safe.Call(GetNumQuestChoices) or 0
	if choices <= 1 then Safe.Call(GetQuestReward, choices) else ns.Print("scegli tu la ricompensa.") end
end)
ns.On("GOSSIP_SHOW", function()
	if not auto() then return end
	for _, q in ipairs(Safe.Call(C_GossipInfo.GetActiveQuests) or {}) do
		if q.isComplete then return Safe.Call(C_GossipInfo.SelectActiveQuest, q.questID) end
	end
	local new = Safe.Call(C_GossipInfo.GetAvailableQuests)
	if new and new[1] then Safe.Call(C_GossipInfo.SelectAvailableQuest, new[1].questID) end
end)

ns.Module({
	key = "quests", group = "Mondo", name = "Missioni automatiche", icon = "Interface\\Icons\\INV_Letter_15",
	desc = "Accetta e consegna le missioni da solo. Se c'è una ricompensa da scegliere, scegli tu. Shift mentre parli col PNG: sospeso.",
})

--------------------------------------------------------------------------------
-- Piccole comodità
--------------------------------------------------------------------------------

-- Bottino rapido: prende tutto subito, se la raccolta automatica è attiva.
local lastLoot = 0
ns.On("LOOT_READY", function()
	if not (ns.Enabled("comfort") and ns.db.comfort.loot) or GetTime() - lastLoot < 0.3 then return end
	if GetCVarBool("autoLootDefault") == (IsModifiedClick("AUTOLOOTTOGGLE") and true or false) then return end
	lastLoot = GetTime()
	for slot = GetNumLootItems(), 1, -1 do Safe.Call(LootSlot, slot) end
end)

-- La parola da scrivere per distruggere un oggetto raro è già scritta: resta
-- da premere il pulsante.
hooksecurefunc("StaticPopup_Show", function(which)
	if not (ns.db and ns.Enabled("comfort") and ns.db.comfort.delete) then return end
	if which ~= "DELETE_GOOD_ITEM" and which ~= "DELETE_GOOD_QUEST_ITEM" then return end
	local dialog = StaticPopup_FindVisible(which)
	local box = dialog and dialog.GetEditBox and dialog:GetEditBox()
	if box then box:SetText(DELETE_ITEM_CONFIRM_STRING) end
end)

-- Inviti di amici e gilda accettati da soli.
ns.On("PARTY_INVITE_REQUEST", function(_, _, _, _, _, _, _, _, guid)
	if not (ns.Enabled("comfort") and ns.db.comfort.invites) or not Safe.Value(guid) then return end
	local friend = Safe.Call(C_FriendList.IsFriend, guid) or Safe.Call(IsGuildMember, guid)
	if not friend then
		local account = Safe.Call(C_BattleNet.GetAccountInfoByGUID, guid)
		friend = account and account.isFriend
	end
	if friend then Safe.Call(AcceptGroup) end
end)

ns.Module({
	key = "comfort", group = "Interfaccia", name = "Comodità", icon = "Interface\\Icons\\INV_Misc_Gear_01",
	desc = "Piccole cose che fanno risparmiare tempo.",
	options = {
		{ type = "check", key = "loot", label = "Bottino rapido", note = "Se nel gioco è attiva la raccolta automatica." },
		{ type = "check", key = "invites", label = "Accetta gli inviti di amici e gilda" },
		{ type = "check", key = "delete", label = "Parola per distruggere già scritta", note = "Per gli oggetti rari: devi comunque premere tu il pulsante." },
	},
})
