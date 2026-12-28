-- NegotiableCityStateQuests_QuestLogic

CQR = CQR or {}

function CQR.ReplyKey(playerID)
	return "CCB_CQR_Reply_" .. tostring(playerID)
end

local m_SettingsCache = nil
local m_QuestWeightsCache = nil

local GAME_SPEED = GameConfiguration.GetGameSpeedType()
local GAME_SPEED_MULTIPLIER = GameInfo.GameSpeeds[GAME_SPEED] and GameInfo.GameSpeeds[GAME_SPEED].CostMultiplier / 100 or 1


-- ===========================================================================
function CQR.GetSetting(settingType, defaultValue)
	if m_SettingsCache == nil then
		m_SettingsCache = {
			CQR_CHOICE_COUNT = GlobalParameters.CQR_CHOICE_COUNT or 3,
			CQR_CHOICE_COUNT_SUZERAIN = GlobalParameters.CQR_CHOICE_COUNT_SUZERAIN or 4,
			CQR_RENEGOTIATE_FAVOR_COST = GlobalParameters.CQR_RENEGOTIATE_FAVOR_COST or 5,
			CQR_REROLL_FAVOR_COST = GlobalParameters.CQR_REROLL_FAVOR_COST or 2,
			CQR_INQUIRE_QUEST_FAVOR_COST = GlobalParameters.CQR_INQUIRE_QUEST_FAVOR_COST or 25,
			CQR_REROLL_LIMIT_PER_ERA = GlobalParameters.CQR_REROLL_LIMIT_PER_ERA or 1,
			CQR_DEFAULT_QUEST_WEIGHT = GlobalParameters.CQR_DEFAULT_QUEST_WEIGHT or 1,
			CQR_PREFER_QUEST_WEIGHT = GlobalParameters.CQR_PREFER_QUEST_WEIGHT or 4,
		}
	end
	local v = m_SettingsCache[settingType]
	if v == nil then
		return defaultValue
	end
	return tonumber(v) or defaultValue
end

-- ===========================================================================
function CQR.GetMinorCivBonusType(minorPlayerID)
	local leader = PlayerConfigurations[minorPlayerID]:GetLeaderTypeName()
	local subLeader = string.sub(leader, 18)
	if GameInfo.CSE_Master and GameInfo.CSE_Master[subLeader] then
		return GameInfo.CSE_Master[subLeader].MinorCivBonus
	end
	local leaderInfo = GameInfo.Leaders_XP2[leader]
	if leaderInfo then
		return leaderInfo.MinorCivBonusType
	end
	return 'MINOR_CIV_BONUS_SCIENTIFIC'
end

-- ===========================================================================
function CQR.GetWeight(minorCivBonusType, questType, param2Type)
	if m_QuestWeightsCache == nil then
		m_QuestWeightsCache = {}
		if GameInfo.CQR_QuestWeights ~= nil then
			for row in GameInfo.CQR_QuestWeights() do
				if m_QuestWeightsCache[row.MinorCivBonusType] == nil then
					m_QuestWeightsCache[row.MinorCivBonusType] = {}
				end
				if m_QuestWeightsCache[row.MinorCivBonusType][row.QuestType] == nil then
					m_QuestWeightsCache[row.MinorCivBonusType][row.QuestType] = {}
				end
				m_QuestWeightsCache[row.MinorCivBonusType][row.QuestType][row.Param2Type] = row.Weight
			end
		end
	end

	if m_QuestWeightsCache[minorCivBonusType] == nil then
		return CQR.GetSetting('CQR_DEFAULT_QUEST_WEIGHT', 1), false
	end

	if m_QuestWeightsCache[minorCivBonusType][questType] == nil then
		return CQR.GetSetting('CQR_DEFAULT_QUEST_WEIGHT', 1), false
	end

	if m_QuestWeightsCache[minorCivBonusType][questType][param2Type] == nil then
		return CQR.GetSetting('CQR_DEFAULT_QUEST_WEIGHT', 1), false
	end


	return m_QuestWeightsCache[minorCivBonusType][questType][param2Type], true
end

-- ===========================================================================
function CQR.HasOutgoingTradeRoute(pLocalPlayer, minorPlayerID)
	for _, city in pLocalPlayer:GetCities():Members() do
		for _, route in ipairs(city:GetTrade():GetOutgoingRoutes()) do
			if route.DestinationCityPlayer == minorPlayerID then
				return true
			end
		end
	end
	return false
end

-- ===========================================================================
function CQR.CountBarbarianCampsNearCapital(pMinorPlayer)
	local pCity = pMinorPlayer:GetCities():GetCapitalCity()
	if pCity == nil then
		return 0
	end
	local campIndex = GameInfo.Improvements['IMPROVEMENT_BARBARIAN_CAMP']
	if campIndex == nil then
		return 0
	end
	local count = 0
	for _, adjPlot in ipairs(Map.GetNeighborPlots(pCity:GetX(), pCity:GetY(), 5)) do
		if adjPlot and adjPlot:GetImprovementType() == campIndex.Index then
			count = count + 1
		end
	end
	return count
end

-- ===========================================================================
function CQR.QuestOfferUsesParam2(questType)
	return questType == 'QUEST_TRAIN_UNIT_TYPE'
		or questType == 'QUEST_ZONE_DISTRICT_TYPE'
		or questType == 'QUEST_TRIGGER_TECH_BOOST'
		or questType == 'QUEST_TRIGGER_CIVIC_BOOST'
		or questType == 'QUEST_RECRUIT_GREAT_PERSON_CLASS'
end
-- ===========================================================================
function CQR.OfferKey(offer)
	if offer == nil then
		return 'NONE'
	end
	return tostring(offer.QuestIndex) .. ':' .. tostring(offer.Param2 or -1)
end
-- ===========================================================================
function CQR.OffersEqual(a, b)
	if a == nil or b == nil then
		return false
	end
	if a.QuestIndex ~= b.QuestIndex then
		return false
	end
	local questInfo = GameInfo.Quests[a.QuestIndex]
	if questInfo == nil or not CQR.QuestOfferUsesParam2(questInfo.QuestType) then
		return true
	end
	return (a.Param2 or -1) == (b.Param2 or -1)
end
-- ===========================================================================
function CQR.IsOfferExcluded(offer, exclude)
	if offer == nil or exclude == nil then
		return false
	end
	for _, e in ipairs(exclude) do
		if CQR.OffersEqual(offer, e) then
			return true
		end
	end
	return false
end
-- ===========================================================================
-- 基于 Game.GetRandomSeed() 派生 [1, n]，不调用 Game.GetRandNum / math.random
function CQR.SeedRoll(gameSeed, salt, n)
	if n <= 0 then
		return 1
	end
	local x = (gameSeed + salt * 1000003) % 2147483647
	if x <= 0 then
		x = x + 2147483646
	end
	x = (x * 1103515245 + 12345) % 2147483647
	return (x % n) + 1
end
-- ===========================================================================
function CQR.GetCachedOffers(localPlayerID, minorPlayerID)
	local pLocal = Players[localPlayerID]
	local samples = pLocal:GetProperty('CQR_SAMPLES')
	if samples == nil or samples[minorPlayerID] == nil then
		samples = {}
		samples[minorPlayerID] = {}
	end
	local seenOffers = pLocal:GetProperty('CQR_SEEN_OFFERS')
	if seenOffers == nil or seenOffers[minorPlayerID] == nil then
		seenOffers = {}
		seenOffers[minorPlayerID] = {}
	end

	local rerolledSlots = pLocal:GetProperty('CQR_REROLLED_COUNT')
	if rerolledSlots == nil or rerolledSlots[minorPlayerID] == nil then
		rerolledSlots = {}
		rerolledSlots[minorPlayerID] = {}
		for slotIndex in ipairs(samples[minorPlayerID]) do
			rerolledSlots[minorPlayerID][slotIndex] = 0
		end
	end

	return samples[minorPlayerID], seenOffers[minorPlayerID], rerolledSlots[minorPlayerID]
end
-- ===========================================================================
function CQR.WeightedSampleOffers(localPlayerID, minorPlayerID, count, exclude, rollSalt)
	local pLocal = Players[localPlayerID]
	local pMinor = Players[minorPlayerID]
	if pLocal == nil or pMinor == nil then
		return false
	end

	rollSalt = rollSalt or 0

	local qm = Game.GetQuestsManager()

	local bonusType = CQR.GetMinorCivBonusType(minorPlayerID)
	local pool = {}

	for questInfo in GameInfo.Quests() do
		if questInfo.QuestType == 'QUEST_CONVERT_CAPITAL_TO_RELIGION' then
			local religion1 = pLocal:GetReligion():GetReligionTypeCreated()
			local pCity = pMinor:GetCities():GetCapitalCity()
			if religion1 > -1 and pCity ~= nil and pCity:GetReligion():GetMajorityReligion() ~= religion1 then
				table.insert(pool, { QuestIndex = questInfo.Index, Weight = CQR.GetWeight(bonusType, questInfo.QuestType, 'NONE') })
			end
		elseif questInfo.QuestType == 'QUEST_SEND_TRADE_ROUTE' then
			-- 不需要建立城市
			if not CQR.HasOutgoingTradeRoute(pLocal, minorPlayerID) then
				table.insert(pool, { QuestIndex = questInfo.Index, Weight = CQR.GetWeight(bonusType, questInfo.QuestType, 'NONE') })
			end
		elseif questInfo.QuestType == 'QUEST_CLEAR_BARBARIAN_CAMP' then
			if CQR.CountBarbarianCampsNearCapital(pMinor) == 1 then
				table.insert(pool, { QuestIndex = questInfo.Index, Weight = CQR.GetWeight(bonusType, questInfo.QuestType, 'NONE') })
			end
		elseif questInfo.QuestType == 'QUEST_TRAIN_UNIT_TYPE' then
			local any_weight, _ = CQR.GetWeight(bonusType, questInfo.QuestType, 'ANY')
			for row in GameInfo.Units() do
				if qm:IsUnitValid(localPlayerID, row.Index) then
					local weight, found = CQR.GetWeight(bonusType, questInfo.QuestType, row.UnitType)
					table.insert(pool, { QuestIndex = questInfo.Index, Param2 = row.Index, Weight = found and weight or any_weight })
				end
			end
		elseif questInfo.QuestType == 'QUEST_ZONE_DISTRICT_TYPE' then
			local any_weight, _ = CQR.GetWeight(bonusType, questInfo.QuestType, 'ANY')
			for row in GameInfo.Districts() do
				if qm:IsDistrictValid(localPlayerID, row.Index) then
					local weight, found = CQR.GetWeight(bonusType, questInfo.QuestType, row.DistrictType)
					table.insert(pool, { QuestIndex = questInfo.Index, Param2 = row.Index, Weight = found and weight or any_weight })
				end
			end
		elseif questInfo.QuestType == 'QUEST_TRIGGER_TECH_BOOST' then
			local any_weight, _ = CQR.GetWeight(bonusType, questInfo.QuestType, 'ANY')
			for row in GameInfo.Technologies() do
				if qm:IsTechBoostValid(localPlayerID, row.Index) then
					local weight, found = CQR.GetWeight(bonusType, questInfo.QuestType, row.TechnologyType)
					table.insert(pool, { QuestIndex = questInfo.Index, Param2 = row.Index, Weight = found and weight or any_weight })
				end
			end
		elseif questInfo.QuestType == 'QUEST_TRIGGER_CIVIC_BOOST' then
			local any_weight, _ = CQR.GetWeight(bonusType, questInfo.QuestType, 'ANY')
			for row in GameInfo.Civics() do
				if qm:IsCivicBoostValid(localPlayerID, row.Index) then
					local weight, found = CQR.GetWeight(bonusType, questInfo.QuestType, row.CivicType)
					table.insert(pool, { QuestIndex = questInfo.Index, Param2 = row.Index, Weight = found and weight or any_weight })
				end
			end
		elseif questInfo.QuestType == 'QUEST_RECRUIT_GREAT_PERSON_CLASS' then
			local any_weight, _ = CQR.GetWeight(bonusType, questInfo.QuestType, 'ANY')
			for row in GameInfo.GreatPersonClasses() do
				if qm:IsGreatPersonClassValid(localPlayerID, row.Index) then
					local weight, found = CQR.GetWeight(bonusType, questInfo.QuestType, row.GreatPersonClassType)
					table.insert(pool, { QuestIndex = questInfo.Index, Param2 = row.Index, Weight = found and weight or any_weight })
				end
			end
		end
	end

	if exclude ~= nil and #exclude > 0 then
		local filtered = {}
		for _, p in ipairs(pool) do
			if not CQR.IsOfferExcluded(p, exclude) then
				table.insert(filtered, p)
			end
		end
		pool = filtered
	end

	local results = {}
	local want = count
	local ret = {}
	local gameSeed = 0
	if ExposedMembers.CQR and ExposedMembers.CQR.KnmCQRGetRandomSeed then
		ExposedMembers.CQR.KnmCQRGetRandomSeed(ret)
		gameSeed = ret.Value
	end
	local baseSalt = localPlayerID * 100000 + minorPlayerID * 1000 + rollSalt
	local pickIndex = 0
	while want > 0 and #pool > 0 do
		local total = 0
		for _, e in ipairs(pool) do
			total = total + e.Weight
		end
		pickIndex = pickIndex + 1
		local roll = CQR.SeedRoll(gameSeed, baseSalt + pickIndex * 7919, total)
		local chosenIdx = 1
		for i, e in ipairs(pool) do
			roll = roll - e.Weight
			if roll <= 0 then
				chosenIdx = i
				break
			end
		end
		local chosen = table.remove(pool, chosenIdx)

		table.insert(results, chosen)
		want = want - 1
		-- end
	end
	return results
end

-- ===========================================================================
-- 2026-12-19 CCB。界面显示与玩法执行均读取当前宗主，不使用列表缓存。
function CQR.IsSuzerain(playerID, cityStateID)
	if type(playerID) ~= 'number' or playerID < 0 or type(cityStateID) ~= 'number'
		or cityStateID < 0 or playerID == cityStateID then return false end
	local minor = Players[cityStateID]
	local influence = minor and minor:GetInfluence()
	return influence ~= nil and influence:GetSuzerain() == playerID
end

function CQR.ActiveQuest(playerID, cityStateID)
	for _, q in pairs(Game.GetQuestsManager():GetActiveQuests(cityStateID, playerID)) do
		local info = GameInfo.Quests[q.Type]
		local param = CQR.QuestOfferUsesParam2(info.QuestType) and q.PrimaryParameter or nil
		return {QuestIndex = info.Index, Param2 = param}, q.ID
	end
	return nil, nil
end

-- 传输与存档只保留索引，各端按本地语言查名称。
local targetTables = {
	QUEST_TRAIN_UNIT_TYPE = 'Units',
	QUEST_ZONE_DISTRICT_TYPE = 'Districts',
	QUEST_TRIGGER_TECH_BOOST = 'Technologies',
	QUEST_TRIGGER_CIVIC_BOOST = 'Civics',
	QUEST_RECRUIT_GREAT_PERSON_CLASS = 'GreatPersonClasses',
}

function CQR.GetOfferTarget(offer)
	local info = GameInfo.Quests[offer.QuestIndex]
	local kind = info and targetTables[info.QuestType]
	if kind and type(offer.Param2) == 'number' then
		return GameInfo[kind][offer.Param2]
	end
end

function CQR.GetChoiceCount(playerID, cityStateID)
	if not CQR.IsSuzerain(playerID, cityStateID) then return 0 end
	return CQR.GetSetting('CQR_CHOICE_COUNT_SUZERAIN', 4)
end

function CQR.GetChooseCount(localPlayerID, minorPlayerID)
	local pPlayer = Players[localPlayerID]
	if pPlayer == nil then
		return 0
	end
	local property = pPlayer:GetProperty('CQR_CHOOSE_COUNT')
	if ExposedMembers.CQR and ExposedMembers.CQR.KnmCQRGetProperty then
		local ret = {}
		ExposedMembers.CQR.KnmCQRGetProperty(localPlayerID, 'CQR_CHOOSE_COUNT', ret)
		property = ret.Value
	end
	if property == nil or property[minorPlayerID] == nil then
		return 0
	end
	return property[minorPlayerID]
end
-- ===========================================================================
function CQR.GetRerollLimit()
	return CQR.GetSetting('CQR_REROLL_LIMIT_PER_ERA', 1)
end
-- ===========================================================================
function CQR.GetQuestCompleted(localPlayerID, minorPlayerID)
	local pPlayer = Players[localPlayerID]
	if pPlayer == nil then
		return false
	end
	local property = pPlayer:GetProperty('CQR_QUEST_COMPLETED')
	-- print('CQR_QUEST_COMPLETED 1', property)
	if ExposedMembers.CQR and ExposedMembers.CQR.KnmCQRGetProperty then
		local ret = {}
		ExposedMembers.CQR.KnmCQRGetProperty(localPlayerID, 'CQR_QUEST_COMPLETED', ret)
		property = ret.Value
		-- print('CQR_QUEST_COMPLETED 2', property)
	end
	if property == nil or property[minorPlayerID] == nil then
		return false
	end
	return true
end
-- ===========================================================================
function CQR.GetRerollFavor()
	local pGameEras :table = Game.GetEras()
	return math.floor((pGameEras:GetCurrentEra() + 1) * CQR.GetSetting('CQR_REROLL_FAVOR_COST', 2) * GAME_SPEED_MULTIPLIER)
end

-- ===========================================================================
function CQR.GetRenegotiateFavor()
	local pGameEras :table = Game.GetEras()
	return math.floor((pGameEras:GetCurrentEra() + 1) * CQR.GetSetting('CQR_RENEGOTIATE_FAVOR_COST', 5) * GAME_SPEED_MULTIPLIER)
end

-- ===========================================================================
function CQR.GetInquireFavor()
	local pGameEras :table = Game.GetEras()
	return math.floor((pGameEras:GetCurrentEra() + 1) * CQR.GetSetting('CQR_INQUIRE_QUEST_FAVOR_COST', 25) * GAME_SPEED_MULTIPLIER)
end
-- ===========================================================================
function CQR.CanStartTradeRoute(localPlayerID, minorPlayerID)
	local pLocalPlayer = Players[localPlayerID]
	local pMinorPlayer = Players[minorPlayerID]
	for _, pCity1 in pLocalPlayer:GetCities():Members() do
		for _, pCity2 in pMinorPlayer:GetCities():Members() do
			if Game.GetTradeManager():CanStartRoute(localPlayerID, pCity1:GetID(), minorPlayerID, pCity2:GetID(), true) then
				return true;
			end
		end
	end
	return false
end
-- ===========================================================================
-- 缓存候选的尤里卡、鼓舞可能已经失效。暂时没有贸易路线等情况只保留提示。
function CQR.CanAcceptOffer(playerID, cityStateID, offer)
	local info = offer and GameInfo.Quests[offer.QuestIndex]
	if not info then return false end
	if info.QuestType == 'QUEST_TRIGGER_TECH_BOOST' or info.QuestType == 'QUEST_TRIGGER_CIVIC_BOOST' then
		if not CQR.GetOfferTarget(offer) then return false end
		return CQR.CanQuestCompleted(playerID, cityStateID, offer.QuestIndex, offer.Param2)
	end
	return true
end

function CQR.CanQuestCompleted(localPlayerID, minorPlayerID, questIndex, param2)
	-- print('CQR.CanQuestCompleted', localPlayerID, minorPlayerID, questIndex, param2)
	local pLocalPlayer = Players[localPlayerID]
	local pMinorPlayer = Players[minorPlayerID]
	local questInfo = GameInfo.Quests[questIndex]
	if questInfo.QuestType == 'QUEST_CONVERT_CAPITAL_TO_RELIGION' then
		return true
	elseif questInfo.QuestType == 'QUEST_SEND_TRADE_ROUTE' then
		if CQR.CanStartTradeRoute(localPlayerID, minorPlayerID) then
			return true
		else
			return false, 'LOC_KNM_QUESTS_SEND_TRADE_ROUTE_CANNOT_COMPLETED'
		end
	elseif questInfo.QuestType == 'QUEST_CLEAR_BARBARIAN_CAMP' then
		if CQR.CountBarbarianCampsNearCapital(pMinorPlayer) == 0 then
			return false, 'LOC_KNM_QUESTS_CLEAR_BARBARIAN_CAMP_CANNOT_COMPLETED'
		else
			return true
		end
	elseif questInfo.QuestType == 'QUEST_TRAIN_UNIT_TYPE' then
		return true
	elseif questInfo.QuestType == 'QUEST_ZONE_DISTRICT_TYPE' then
		-- TODO: 已建造市政广场、外交区后给予提醒
		return true
	elseif questInfo.QuestType == 'QUEST_TRIGGER_TECH_BOOST' then
		if param2 == nil then
			return true
		end
		if pLocalPlayer:GetTechs():HasTech(param2) then
			return false, 'LOC_KNM_QUESTS_TRIGGER_TECH_BOOST_CANNOT_COMPLETED_2'
		elseif pLocalPlayer:GetTechs():HasBoostBeenTriggered(param2) then
			return false, 'LOC_KNM_QUESTS_TRIGGER_TECH_BOOST_CANNOT_COMPLETED_1'
		else
			return true
		end
	elseif questInfo.QuestType == 'QUEST_TRIGGER_CIVIC_BOOST' then
		if param2 == nil then
			return true
		end
		if pLocalPlayer:GetCulture():HasCivic(param2) then
			return false, 'LOC_KNM_QUESTS_TRIGGER_CIVIC_BOOST_CANNOT_COMPLETED_2'
		elseif pLocalPlayer:GetCulture():HasBoostBeenTriggered(param2) then
			return false, 'LOC_KNM_QUESTS_TRIGGER_CIVIC_BOOST_CANNOT_COMPLETED_1'
		else
			return true
		end
	elseif questInfo.QuestType == 'QUEST_RECRUIT_GREAT_PERSON_CLASS' then
		-- TODO:伟人招完或达到招募上限后给予提醒
		return true
		-- local earnConditions = Game.GetGreatPeople():GetEarnConditionsText(localPlayerID, param2)
		-- print('earnConditions', earnConditions)
		-- if param2 == nil then
		-- 	return true
		-- end
		-- if earnConditions ~= nil and earnConditions ~= '' then
		-- 	return false, earnConditions
		-- else
		-- 	return true
		-- end
	end
end
