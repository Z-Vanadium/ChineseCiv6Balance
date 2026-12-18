-- Negotiable City-State Quests by Konomi and PhantomJ_M.
-- 2026-12-19 CCB 1.9 WIP。独立事件名，统一从引擎回传的 playerID 核对宗主权。
include("NegotiableCityStateQuests_QuestLogic.lua")

local function Reject(reason, playerID, id)
	print("[CCB-CQR] rejected", reason, playerID, id)
end

local function Save(player, key, id, value)
	local state = player:GetProperty(key) or {}
	state[id] = value
	player:SetProperty(key, state)
end

local function Contains(ids, id)
	for _, candidate in ipairs(ids) do
		if candidate == id then return true end
	end
	return false
end

-- 不用界面提交的玩家、外交支持金额、已刷新次数或已完成标志。
-- 初始化和真正接收命令时都检查扩展，避免把加载中的状态永久缓存下来。
local function QuestExtensionReady()
	local qm = Game.GetQuestsManager()
	return qm ~= nil and qm.GetActiveQuests ~= nil and qm.SetNewQuest ~= nil and qm.CancelQuest ~= nil
end

local function Check(playerID, args)
	if type(args) ~= 'table' then return end
	local id = args.CityStateID
	local player = Players[playerID]
	if not player or not Contains(PlayerManager.GetAliveMajorIDs(), playerID)
		or not Contains(PlayerManager.GetAliveMinorIDs(), id)
		or not CQR.IsSuzerain(playerID, id) then
		return Reject("suzerain", playerID, id)
	end
	local diplomacy = player:GetDiplomacy()
	if not QuestExtensionReady() or not Players[id]:GetCities():GetCapitalCity()
		or diplomacy:IsAtWarWith(id) or (diplomacy.HasMet and not diplomacy:HasMet(id))
		or args.Turn ~= Game.GetCurrentGameTurn() or args.WorldEra ~= Game.GetEras():GetCurrentEra() then
		return Reject("unavailable", playerID, id)
	end
	local active, questID = CQR.ActiveQuest(playerID, id)
	if args.ActiveKey ~= CQR.OfferKey(active) or CQR.GetQuestCompleted(playerID, id)
		or (active and CQR.GetChooseCount(playerID, id) > 0) then
		return Reject("quest changed or used", playerID, id)
	end
	return player, id, active, questID
end

-- 由原版界面调用扩展接口抽取候选。存档只接受已知类型与合法索引，不接受自定义文本。
local function Normalize(offer)
	if type(offer) ~= 'table' or type(offer.QuestIndex) ~= 'number' then return end
	local info = GameInfo.Quests[offer.QuestIndex]
	if not info or info.Index ~= offer.QuestIndex then return end
	if CQR.QuestOfferUsesParam2(info.QuestType) then
		local target = CQR.GetOfferTarget(offer)
		if not target or target.Index ~= offer.Param2 then return end
		return {QuestIndex = info.Index, Param2 = target.Index}
	elseif info.QuestType == 'QUEST_SEND_TRADE_ROUTE' or info.QuestType == 'QUEST_CLEAR_BARBARIAN_CAMP'
		or info.QuestType == 'QUEST_CONVERT_CAPITAL_TO_RELIGION' then
		return {QuestIndex = info.Index}
	end
end

local function CommitOffers(playerID, args)
	local player, id, active = Check(playerID, args)
	if not player then return end
	local slots, seen = CQR.GetCachedOffers(playerID, id)
	-- 初次发牌免费。后续只能补齐与当前任务相同而移除的候选，重开面板不能免费换牌。
	local keep = {}
	for _, old in ipairs(slots) do
		if not CQR.OffersEqual(old, active) then table.insert(keep, old) end
	end
	if #slots > 0 and #slots == #keep then return end
	if type(args.Slots) ~= 'table' or #args.Slots < math.max(1, #keep)
		or #args.Slots > CQR.GetChoiceCount(playerID, id) then return end
	local offers = {}
	for i = 1, #args.Slots do
		local offer = Normalize(args.Slots[i])
		if not offer or CQR.OffersEqual(offer, active) or CQR.IsOfferExcluded(offer, seen)
			or CQR.IsOfferExcluded(offer, offers) or (keep[i] and not CQR.OffersEqual(keep[i], offer)) then return end
		offers[i] = offer
	end
	Save(player, 'CQR_SAMPLES', id, offers)
end

local function CanPay(player, cost)
	-- GS 的 Player:GetFavor() 通常只在 UI 可用。若玩法上下文也提供余额则再次检查。
	if cost < 0 then return false end
	local diplomacy = player:GetDiplomacy()
	if not diplomacy.ChangeFavor then return false end
	if player.GetFavor then return player:GetFavor() >= cost end
	if diplomacy.GetFavor then return diplomacy:GetFavor() >= cost end
	return true
end

local function Reroll(playerID, args)
	local player, id, active = Check(playerID, args)
	if not player then return end
	local slots, seen, counts = CQR.GetCachedOffers(playerID, id)
	local index = args.SlotIndex
	local old = slots[index]
	local replacement = Normalize(args.Replacement)
	if not old or CQR.OfferKey(old) ~= args.OldKey or (counts[index] or 0) >= CQR.GetRerollLimit()
		or not replacement or CQR.OffersEqual(replacement, active)
		or CQR.IsOfferExcluded(replacement, slots) or CQR.IsOfferExcluded(replacement, seen) then return end
	local cost = CQR.GetRerollFavor()
	if not CanPay(player, cost) then return end
	player:GetDiplomacy():ChangeFavor(-cost)
	table.insert(seen, old)
	slots[index] = replacement
	counts[index] = (counts[index] or 0) + 1
	Save(player, 'CQR_SAMPLES', id, slots)
	Save(player, 'CQR_SEEN_OFFERS', id, seen)
	Save(player, 'CQR_REROLLED_COUNT', id, counts)
	print("[CCB-CQR] reroll", playerID, id, index, cost)
end

local function ChooseQuest(playerID, args)
	local player, id, active, questID = Check(playerID, args)
	if not player then return end
	local slots = CQR.GetCachedOffers(playerID, id)
	local offer = slots[args.SlotIndex]
	if not offer or CQR.OfferKey(offer) ~= args.OfferKey or CQR.OffersEqual(offer, active) then return end
	local cost = active and CQR.GetRenegotiateFavor() or CQR.GetInquireFavor()
	if not CanPay(player, cost) then return end
	local param = offer.Param2
	if GameInfo.Quests[offer.QuestIndex].QuestType == 'QUEST_CONVERT_CAPITAL_TO_RELIGION' then
		param = player:GetReligion():GetReligionTypeCreated()
		if not param or param < 0 then return end
	end
	local qm = Game.GetQuestsManager()
	if active and qm:CancelQuest(questID) == false then return end
	if qm:SetNewQuest(playerID, id, offer.QuestIndex, param) == false then
		-- 扩展明确报告失败时不扣费。尝试恢复已取消的原任务。
		if active then
			local previous = active.Param2
			if GameInfo.Quests[active.QuestIndex].QuestType == 'QUEST_CONVERT_CAPITAL_TO_RELIGION' then
				previous = player:GetReligion():GetReligionTypeCreated()
			end
			qm:SetNewQuest(playerID, id, active.QuestIndex, previous)
		end
		return Reject("assignment failed", playerID, id)
	end
	player:GetDiplomacy():ChangeFavor(-cost)
	Save(player, 'CQR_CHOOSE_COUNT', id, CQR.GetChooseCount(playerID, id) + 1)
	print("[CCB-CQR] choose", playerID, id, offer.QuestIndex, cost)
end

local function SaveFavorites(playerID, args)
	if Players[playerID] and type(args) == 'table' and type(args.Value) == 'table' then
		local ids, seen = {}, {}
		for _, id in ipairs(args.Value) do
			if type(id) == 'number' and Players[id] and not seen[id] then
				table.insert(ids, id)
				seen[id] = true
			end
		end
		Players[playerID]:SetProperty('CQR_FAVORITE_ORDER', ids)
	end
end

Events.GameEraChanged.Add(function()
	for _, player in ipairs(PlayerManager.GetWasEverAliveMajors()) do
		for _, key in ipairs({'CQR_CHOOSE_COUNT', 'CQR_REROLLED_COUNT', 'CQR_SAMPLES',
			'CQR_QUEST_COMPLETED', 'CQR_SEEN_OFFERS'}) do
			player:SetProperty(key, nil)
		end
	end
end)

Events.NotificationAdded.Add(function(playerID, notificationID)
	local notification = NotificationManager.Find(playerID, notificationID)
	if notification and GameInfo.Notifications['NOTIFICATION_CITYSTATE_QUEST_COMPLETED'].Hash == notification:GetType() then
		local cityStateID, majorID = notification:GetTarget()
		if Players[majorID] and Players[cityStateID] then
			Save(Players[majorID], 'CQR_QUEST_COMPLETED', cityStateID, 1)
		end
	end
end)

Events.CityAddedToMap.Add(function(playerID, cityID, x, y)
	local player = Players[playerID]
	if player and not player:IsMajor() then
		player:SetProperty('CQR_CAPITAL_X', x)
		player:SetProperty('CQR_CAPITAL_Y', y)
	end
end)

local initialized = false
local function Initialize()
	if initialized then return end
	initialized = true
	GameEvents.CCB_CQRCommitOffers.Add(CommitOffers)
	GameEvents.CCB_CQRReroll.Add(Reroll)
	GameEvents.CCB_CQRChooseQuest.Add(ChooseQuest)
	GameEvents.CCB_CQRSaveFavorites.Add(SaveFavorites)
	local qm = Game.GetQuestsManager()
	ExposedMembers.CQR = {
		IsReady = QuestExtensionReady,
		KnmCQRGetProperty = function(playerID, key, ret)
			if key == 'CQR_CHOOSE_COUNT' or key == 'CQR_QUEST_COMPLETED' then
				ret.Value = Players[playerID]:GetProperty(key)
			end
		end,
		KnmCQRGetRandomSeed = function(ret) ret.Value = Game.GetRandomSeed() end,
	}
	print("[CCB-CQR] GS quest extension ready", QuestExtensionReady(),
		"list", qm and qm.GetActiveQuests ~= nil, "set", qm and qm.SetNewQuest ~= nil,
		"cancel", qm and qm.CancelQuest ~= nil)
end
Events.LoadGameViewStateDone.Add(Initialize)
