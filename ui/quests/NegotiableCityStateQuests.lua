-- NegotiableCityStateQuests
-- Author: Konomi
-- DateCreated: 5/25/2025 13:18:13
--------------------------------------------------------------

include("InstanceManager");
include("ModalScreen_PlayerYieldsHelper");
include("SupportFunctions");
include("NegotiableCityStateQuests_QuestLogic.lua");


local COLOR_ICON_BONUS_OFF				:number = UI.GetColorValueFromHexLiteral(0xff606060);
local COLOR_ICON_BONUS_ON				:number = UI.GetColorValueFromHexLiteral(0xff999900);
local COLOR_TEXT_BONUS_OFF				:number = UI.GetColorValueFromHexLiteral(0xff606060);
local COLOR_TEXT_BONUS_ON				:number = UI.GetColorValueFromHexLiteral(0xffb0b0b0);

local MIN_ENVOY_TOKENS_SUZERAIN = GlobalParameters.INFLUENCE_TOKENS_MINIMUM_FOR_SUZERAIN or 3

local DIPLO_PIP_INFO = {
	DIPLO_STATE_PROTECTOR = { IconName="ICON_RELATIONSHIP_SUZERAIN",	Tooltip="LOC_CITY_STATES_DIPLO_SUZERAIN"},
	DIPLO_STATE_PATRON = { IconName="ICON_RELATIONSHIP_GOOD",		Tooltip="LOC_CITY_STATES_DIPLO_GOOD"},
	DIPLO_STATE_AWARE = { IconName="ICON_RELATIONSHIP_NEUTRAL",	Tooltip="LOC_CITY_STATES_DIPLO_AWARE"},
	DIPLO_STATE_WAR_WITH_MAJOR = { IconName="ICON_RELATIONSHIP_WAR",		Tooltip="LOC_CITY_STATES_DIPLO_WAR"},
	DIPLO_STATE_WAR_WITH_MINOR = { IconName="ICON_RELATIONSHIP_WAR",		Tooltip="LOC_CITY_STATES_DIPLO_WAR"},
	DIPLO_STATE_MINOR_MINOR_WAR = { IconName="ICON_RELATIONSHIP_WAR",		Tooltip="LOC_CITY_STATES_DIPLO_WAR"},
};

local MINOR_BONUS_ICON = {
	MINOR_CIV_BONUS_SCIENTIFIC = 'ICON_ENVOY_BONUS_SCIENCE',
	MINOR_CIV_BONUS_RELIGIOUS = 'ICON_ENVOY_BONUS_FAITH',
	MINOR_CIV_BONUS_TRADE = 'ICON_ENVOY_BONUS_GOLD',
	MINOR_CIV_BONUS_CULTURAL = 'ICON_ENVOY_BONUS_CULTURE',
	MINOR_CIV_BONUS_MILITARISTIC = 'ICON_ENVOY_BONUS_MILITARY',
	MINOR_CIV_BONUS_INDUSTRIAL = 'ICON_ENVOY_BONUS_PRODUCTION',
	MINOR_CIV_BONUS_CSE_AGRICULTURAL = 'ICON_ENVOY_BONUS_CSE_AGRICULTURAL',
	MINOR_CIV_BONUS_CSE_CONSULAR = 'ICON_ENVOY_BONUS_CSE_CONSULAR',
	MINOR_CIV_BONUS_CSE_ENTERTAINMENT = 'ICON_ENVOY_BONUS_CSE_ENTERTAINMENT',
	MINOR_CIV_BONUS_CSE_MARITIME = 'ICON_ENVOY_BONUS_CSE_MARITIME',
}

local m_TopPanelConsideredHeight:number = 0;

local cityStateListIM:table = InstanceManager:new("CityStateListInstance", "Container", Controls.CityStateListStack);
local questChoiceIM:table = InstanceManager:new("QuestChoiceInstance", "Top", Controls.ChooseStack);
local totalLabelIM:table = InstanceManager:new("SuzerainLabelInstance", "Top", Controls.SuzerainStack);
local bonusTypeFilterIM:table = InstanceManager:new("BonusTypeFilterOption", "Root", Controls.BonusTypeFilterStack);
local questStatusFilterIM:table = InstanceManager:new("BonusTypeFilterOption", "Root", Controls.QuestStatusFilterStack);
local relationFilterIM:table = InstanceManager:new("BonusTypeFilterOption", "Root", Controls.RelationFilterStack);

local FAVORITE_PROP = 'CQR_FAVORITE_ORDER'

local m_MeetIndicators = {}

local QUEST_STATUS_IN_PROGRESS = 'IN_PROGRESS'
local QUEST_STATUS_CANCELLED = 'CANCELLED'
local QUEST_STATUS_COMPLETED = 'COMPLETED'

local QUEST_STATUS_OPTIONS = {
	{ Key = QUEST_STATUS_IN_PROGRESS, Loc = 'LOC_KNM_QUESTS_FILTER_IN_PROGRESS' },
	{ Key = QUEST_STATUS_CANCELLED, Loc = 'LOC_KNM_QUESTS_LABEL_CANCEL' },
	{ Key = QUEST_STATUS_COMPLETED, Loc = 'LOC_KNM_QUESTS_LABEL_COMPLETED' },
}

local m_FilterState = {
	BonusTypeChecked = {},
	QuestStatusChecked = {},
	RelationChecked = {},
}

local m_BonusFilterPanelOpen = false
local m_QuestStatusFilterPanelOpen = false
local m_RelationFilterPanelOpen = false

local BONUS_FILTER_PANEL_WIDTH = 220
local BONUS_FILTER_PANEL_MAX_HEIGHT = 280
local BONUS_FILTER_PANEL_PADDING = 12
local BONUS_FILTER_ROW_HEIGHT = 22
local BONUS_FILTER_ROW_INNER_W = BONUS_FILTER_PANEL_WIDTH - BONUS_FILTER_PANEL_PADDING
local FILTER_STACK_PADDING = 12

local m_kCityStateGovernors:table = {}

local m_FavoriteOrder = {}
local m_FavoriteSet = {}
local m_SelectedCityStateID = nil
local m_CityStateByID = {}
local m_ListInstances = {}
local m_AllCityStates = {}
local m_BonusTypeInfo = {}
local m_BonusTypeFilterRows = {}
local m_QuestStatusFilterRows = {}
local m_RelationFilterRows = {}

local RELATION_MY_SUZERAIN = 'MY_SUZERAIN'
local RELATION_PEACE = 'PEACE'
local RELATION_WAR = 'WAR'
local RELATION_RETIRED = 'RETIRED'

local RELATION_FILTER_OPTIONS = {
	{ Key = RELATION_MY_SUZERAIN, Loc = 'LOC_KNM_QUESTS_FILTER_MY_SUZERAIN' },
	{ Key = RELATION_PEACE, Loc = 'LOC_KNM_QUESTS_FILTER_PEACE' },
	{ Key = RELATION_WAR, Loc = 'LOC_KNM_QUESTS_FILTER_IN_WAR' },
	{ Key = RELATION_RETIRED, Loc = 'LOC_KNM_QUESTS_FILTER_RETIRED' },
}

local m_isLocalPlayerTurn = false
local m_BarbarianCampIndex = GameInfo.Improvements['IMPROVEMENT_BARBARIAN_CAMP'] and GameInfo.Improvements['IMPROVEMENT_BARBARIAN_CAMP'].Index or -1
local m_ChooseSession = {
	CityStateID = nil,
	Slots = {},
	SeenOffers = {},
	RerolledSlots = {},
	CardInstances = {},
	SelectedSlotIndex = nil,
}

local ROMAN_NUMERALS = { 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X' }


local COLOR_REROLL_COST_ON	:number = UI.GetColorValueFromHexLiteral(0xffbec8d2)
local COLOR_REROLL_COST_OFF	:number = UI.GetColorValueFromHexLiteral(0xff6a7280)
local COLOR_REROLL_ICON_ON	:number = UI.GetColorValueFromHexLiteral(0xffffffff)
local COLOR_REROLL_ICON_OFF	:number = UI.GetColorValueFromHexLiteral(0xff707880)

local COLOR_CARD_BG_NORMAL		:number = UI.GetColorValueFromHexLiteral(0xFF291F10)
local COLOR_CARD_BG_SELECTED	:number = UI.GetColorValueFromHexLiteral(0xd2122034)
local COLOR_CARD_SHINE_NORMAL	:number = UI.GetColorValueFromHexLiteral(0x40283850)
local COLOR_CARD_SHINE_SELECTED	:number = UI.GetColorValueFromHexLiteral(0xe03c5a82)
local COLOR_DETAIL_NORMAL		:number = UI.GetColorValueFromHexLiteral(0xffafb9c3)
local COLOR_DETAIL_SELECTED	:number = UI.GetColorValueFromHexLiteral(0xffe8dcc0)
local COLOR_ROW_SELECTED		:number = UI.GetColorValueFromHexLiteral(0xff4a6a9e)
local COLOR_ROW_NORMAL		:number = UI.GetColorValueFromHexLiteral(0xff36383c)
local COLOR_NAME_BUTTON_NORMAL	:number = UI.GetColorValueFromHexLiteral(0xff323232)
local COLOR_NAME_BUTTON_SELECTED:number = UI.GetColorValueFromHexLiteral(0xff5a4a32)
local COLOR_FAVORITE_ON		:number = UI.GetColorValueFromHexLiteral(0xFFFFFFFF)
local COLOR_FAVORITE_OFF		:number = UI.GetColorValueFromHexLiteral(0x7f9098a0)

-- ===========================================================================
function ToUInt32(n)
    if n < 0 then
        return n + 4294967296  -- 2^32
    end
    return n
end
-- ===========================================================================
function UnpackPlayerColor(colorValue)
    local u = ToUInt32(colorValue)
    local a = math.floor(u / 16777216) % 256   -- AA
    local b = math.floor(u / 65536) % 256    -- BB
    local g = math.floor(u / 256) % 256      -- GG
    local r = u % 256                        -- RR
    return r, g, b, a
end
-- ===========================================================================
function GetColoredName(playerID, name)
	local _, secondaryColor = UI.GetPlayerColors(playerID)
	local r, g, b, a = UnpackPlayerColor(secondaryColor)
	return string.format("[COLOR:%d,%d,%d,%d]%s[ENDCOLOR]", r, g, b, a, name)
end
-- ===========================================================================
function GetPlayerFavor(playerID)
	local favor = Players[playerID]:GetFavor()
	return favor
end
-- ===========================================================================
function LoadFavorites(localPlayerID)
	m_FavoriteOrder = {}
	m_FavoriteSet = {}
	local pPlayer = Players[localPlayerID]
	if pPlayer == nil then
		return
	end
	local prop = pPlayer:GetProperty(FAVORITE_PROP)
	if prop ~= nil then
		m_FavoriteOrder = prop
		for _, id in ipairs(m_FavoriteOrder) do
			m_FavoriteSet[id] = true
		end
	end
end
-- ===========================================================================
function ToggleFavorite(playerID)
	if m_FavoriteSet[playerID] then
		m_FavoriteSet[playerID] = nil
		for i, id in ipairs(m_FavoriteOrder) do
			if id == playerID then
				table.remove(m_FavoriteOrder, i)
				break
			end
		end
	else
		m_FavoriteSet[playerID] = true
		table.insert(m_FavoriteOrder, playerID)
	end
	UI.RequestPlayerOperation(Game.GetLocalPlayer(), PlayerOperations.EXECUTE_SCRIPT, {
		OnStart = 'CCB_CQRSaveFavorites',
		Value = m_FavoriteOrder,
	})
	RefreshListOnly()
end
-- ===========================================================================
function IsFavorite(playerID)
	return m_FavoriteSet[playerID] == true
end
-- ===========================================================================
function GetMinorCivBonusType(minorPlayerID)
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
-- 2026-12-19 CCB。UI 和 Gameplay 的任务接口各自注册。浏览不依赖扩展，写操作必须两端可用。
local function CanNegotiate()
	local qm = Game.GetQuestsManager()
	local api = ExposedMembers.CQR
	return api and api.IsReady and api.IsReady() and qm and qm.GetActiveQuests ~= nil
		and qm.IsUnitValid ~= nil and qm.IsDistrictValid ~= nil and qm.IsTechBoostValid ~= nil
		and qm.IsCivicBoostValid ~= nil and qm.IsGreatPersonClassValid ~= nil
end

function CanChooseQuest(localPlayerID, kCityState)
	local pPlayer = Players[localPlayerID]
	if pPlayer == nil or not pPlayer:IsMajor() then
		local name = GetColoredName(kCityState.playerID, Locale.Lookup(kCityState.Name))
		return false, nil, Locale.Lookup('LOC_KNM_QUESTS_DETAIL_UNAVAILABLE', name)
	end
	if not kCityState.isHasMet then
		return false, nil, 'LOC_KNM_QUESTS_DETAIL_NOT_MET'
	end
	if not kCityState.isAlive then
		local name = GetColoredName(kCityState.playerID, Locale.Lookup(kCityState.Name))
		return false, nil, Locale.Lookup('LOC_NOTIFICATION_PLAYER_DEFEATED_SUMMARY', name)
	end
	if pPlayer:GetDiplomacy():IsAtWarWith(kCityState.playerID) then
		local name = GetColoredName(kCityState.playerID, Locale.Lookup(kCityState.Name))
		return false, nil, Locale.Lookup('LOC_KNM_QUESTS_DETAIL_AT_WAR', name)
	end
	if not CQR.IsSuzerain(localPlayerID, kCityState.playerID) then
		return false, nil, 'LOC_CCB_CQR_SUZERAIN_ONLY'
	end
	if not pPlayer:IsTurnActive() then
		return false, nil, 'LOC_KNM_QUESTS_DETAIL_WAIT_TURN'
	end
	if kCityState.Quests.ReadOnly or not CanNegotiate() then
		return false, nil, 'LOC_CCB_CQR_EXTENSION_MISSING'
	end
	if CQR.GetQuestCompleted(localPlayerID, kCityState.playerID) then
		local name = GetColoredName(kCityState.playerID, Locale.Lookup(kCityState.Name))
		return false, nil, Locale.Lookup('LOC_KNM_QUESTS_DETAIL_COMPLETED', name)
	end
	local questType = kCityState.Quests.Type
	local chooseCount = CQR.GetChooseCount(localPlayerID, kCityState.playerID)
	if questType and chooseCount > 0 then
		return false, questType, 'LOC_KNM_QUESTS_DETAIL_ALREADY_USED'
	end
	return true, questType, nil
end
-- ===========================================================================
function GetCityStateQuestStatus(localPlayerID, kCityState)
	if CQR.GetQuestCompleted(localPlayerID, kCityState.playerID) then
		return QUEST_STATUS_COMPLETED
	elseif kCityState.Quests.Type then
		return QUEST_STATUS_IN_PROGRESS
	end
	return QUEST_STATUS_CANCELLED
end
-- ===========================================================================
function PassesQuestStatusFilter(kCityState)
	local checked = m_FilterState.QuestStatusChecked
	local onCount = 0
	local total = 0
	for _, isOn in pairs(checked) do
		total = total + 1
		if isOn then
			onCount = onCount + 1
		end
	end
	if total == 0 or onCount == 0 or onCount == total then
		return true
	end
	local localPlayerID = Game.GetLocalPlayer()
	if localPlayerID == -1 then
		return true
	end
	local status = GetCityStateQuestStatus(localPlayerID, kCityState)
	return checked[status] == true
end
-- ===========================================================================
function PassesBaseFilters(kCityState)
	return kCityState.isHasMet == true
end
-- ===========================================================================
function PassesFiltersExceptBonusType(kCityState)
	if not PassesBaseFilters(kCityState) then
		return false
	end
	return PassesQuestStatusFilter(kCityState) and PassesRelationFilter(kCityState)
end
-- ===========================================================================
function PassesFiltersExceptQuestStatus(kCityState)
	if not PassesBaseFilters(kCityState) then
		return false
	end
	return PassesBonusTypeFilter(kCityState.MinorCivBonusType) and PassesRelationFilter(kCityState)
end
-- ===========================================================================
function PassesFiltersExceptRelation(kCityState)
	if not PassesBaseFilters(kCityState) then
		return false
	end
	return PassesBonusTypeFilter(kCityState.MinorCivBonusType) and PassesQuestStatusFilter(kCityState)
end
-- ===========================================================================
function GetCityStateRelationStatus(kCityState)
	if not kCityState.isAlive then
		return RELATION_RETIRED
	end
	if kCityState.isAtWar then
		return RELATION_WAR
	end
	if kCityState.isBonusSuzerain then
		return RELATION_MY_SUZERAIN
	end
	return RELATION_PEACE
end
-- ===========================================================================
function PassesRelationFilter(kCityState)
	local checked = m_FilterState.RelationChecked
	local onCount = 0
	local total = 0
	for _, isOn in pairs(checked) do
		total = total + 1
		if isOn then
			onCount = onCount + 1
		end
	end
	if total == 0 or onCount == 0 or onCount == total then
		return true
	end
	local status = GetCityStateRelationStatus(kCityState)
	return checked[status] == true
end
-- ===========================================================================
function PassesFilters(kCityState)
	if not PassesBaseFilters(kCityState) then
		return false
	end
	if not PassesBonusTypeFilter(kCityState.MinorCivBonusType) then
		return false
	end
	if not PassesQuestStatusFilter(kCityState) then
		return false
	end
	if not PassesRelationFilter(kCityState) then
		return false
	end
	return true
end
-- ===========================================================================
function SortCityStates(a, b)
	local fa = IsFavorite(a.playerID) and 1 or 0
	local fb = IsFavorite(b.playerID) and 1 or 0
	if fa ~= fb then
		return fa > fb
	end
	if fa == 1 then
		local ia, ib = 9999, 9999
		for i, id in ipairs(m_FavoriteOrder) do
			if id == a.playerID then ia = i end
			if id == b.playerID then ib = i end
		end
		if ia ~= ib then
			return ia < ib
		end
	end
	local bonusA = m_BonusTypeInfo[a.MinorCivBonusType]
	local bonusB = m_BonusTypeInfo[b.MinorCivBonusType]
	local nameA = bonusA and bonusA.BonusName or a.MinorCivBonusType
	local nameB = bonusB and bonusB.BonusName or b.MinorCivBonusType
	if nameA ~= nameB then
		return nameA < nameB
	end
	return Locale.Lookup(a.Name) < Locale.Lookup(b.Name)
end
-- ===========================================================================
function GetData()
	local localPlayerID = Game.GetLocalPlayer();
	local kAllCityStates = {}
	m_BonusTypeInfo = {}
	m_kCityStateGovernors = {};

	for row in GameInfo.MinorCivBonuses() do
		m_BonusTypeInfo[row.MinorCivBonusType] = {
			BonusName = Locale.Lookup(row.Name),
			Icon = MINOR_BONUS_ICON[row.MinorCivBonusType] or '',
			Color = '',
			SuzerainCount = 0,
		}
	end

	local pLocalPlayer = Players[localPlayerID];

	for playerIndex = 0, PlayerManager.GetWasEverAliveCount() - 1 do
		local minorPlayer = Players[playerIndex]
		if minorPlayer and minorPlayer:WasEverAlive() and minorPlayer:IsMinor() then

			local minorPlayerID = minorPlayer:GetID()
			local minorPlayerInfluence = minorPlayer:GetInfluence()
			local suzerainID = minorPlayerInfluence:GetSuzerain()
			local suzerainName = Locale.Lookup("LOC_CITY_STATES_NONE")
			local suzerainPortrait = "ICON_LEADER_DEFAULT"
			local minorCivBonusType = GetMinorCivBonusType(minorPlayerID)
			local envoyTokensMostReceived = minorPlayerInfluence:GetMostTokensReceived()
			local pPlayerGovernors:table = pLocalPlayer:GetGovernors();
			local hasAmbassador = false

			for i, pCityStateCity in minorPlayer:GetCities():Members() do
				local pAssignedGovernor:table = pPlayerGovernors ~= nil and pPlayerGovernors:GetAssignedGovernor(pCityStateCity) or nil;
				if pAssignedGovernor ~= nil then
					hasAmbassador = true
				end
			end

			if suzerainID ~= -1 then
				if suzerainID == localPlayerID then
					local pPlayerConfig = PlayerConfigurations[suzerainID]
					suzerainName = Locale.Lookup("LOC_CITY_STATES_YOU")
					suzerainPortrait = "ICON_" .. pPlayerConfig:GetLeaderTypeName()
					if m_BonusTypeInfo[minorCivBonusType] then
						m_BonusTypeInfo[minorCivBonusType].SuzerainCount = m_BonusTypeInfo[minorCivBonusType].SuzerainCount + 1
					end
				elseif pLocalPlayer:GetDiplomacy():HasMet(suzerainID) then
					local pPlayerConfig = PlayerConfigurations[suzerainID]
					suzerainName = Locale.Lookup(pPlayerConfig:GetPlayerName())
					suzerainPortrait = "ICON_" .. pPlayerConfig:GetLeaderTypeName()
				else
					suzerainName = Locale.Lookup("LOCAL_CITY_STATES_UNKNOWN")
				end
			end

			if minorPlayerID ~= localPlayerID then
				local primaryColor, secondaryColor = UI.GetPlayerColors(minorPlayerID)
				local minorPlayerConfig = PlayerConfigurations[minorPlayerID]
				local iPlayerDiploState = minorPlayer:GetDiplomaticAI():GetDiplomaticStateIndex(localPlayerID)
				local diplomaticState = nil
				if iPlayerDiploState ~= -1 then
					diplomaticState = GameInfo.DiplomaticStates[iPlayerDiploState].StateType
				end
				local isAtWar = pLocalPlayer:GetDiplomacy():IsAtWarWith(minorPlayerID)
				local kCityState = {
					playerID = minorPlayerID,
					ColorPrimary = primaryColor,
					ColorSecondary = secondaryColor,
					CivType = minorPlayerConfig:GetCivilizationTypeName(),
					Name = minorPlayerConfig:GetCivilizationShortDescription(),
					isAlive = minorPlayer:IsAlive(),
					isHasMet = pLocalPlayer:GetDiplomacy():HasMet(minorPlayerID),
					isAtWar = isAtWar,
					isBonusSuzerain = suzerainID == localPlayerID,
					Quests = GetQuests(minorPlayerID),
					EnvoyTokens = minorPlayerInfluence:GetTokensReceived(localPlayerID),
					SuzerainID = suzerainID,
					SuzerainName = suzerainName,
					SuzerainTokensNeeded = envoyTokensMostReceived,
					SuzerainPortrait = suzerainPortrait,
					DiplomaticState = diplomaticState,
					MinorCivBonusType = minorCivBonusType,
					HasAmbassador = hasAmbassador
				}
				if kCityState.SuzerainTokensNeeded < MIN_ENVOY_TOKENS_SUZERAIN then
					kCityState.SuzerainTokensNeeded = MIN_ENVOY_TOKENS_SUZERAIN
				elseif not kCityState.isBonusSuzerain then
					kCityState.SuzerainTokensNeeded = kCityState.SuzerainTokensNeeded + 1;
				end
				if m_BonusTypeInfo[minorCivBonusType] then
					m_BonusTypeInfo[minorCivBonusType].Color = secondaryColor
				end
				table.insert(kAllCityStates, kCityState)
			end
		end
	end

	return kAllCityStates
end
-- ===========================================================================
function GetRelationshipPipAtlasPieces( diplomaticState )
	local pipInfo = DIPLO_PIP_INFO[diplomaticState]
	if pipInfo == nil then
		pipInfo = DIPLO_PIP_INFO.DIPLO_STATE_AWARE
	end
	local iconName	:string = pipInfo.IconName;
	local tooltip	:string = Locale.Lookup( pipInfo.Tooltip );
	if iconName == nil or iconName == "" then
		--print("WARNING: Unexpected DiplomaticState when obtain PIP art. value:"..diplomaticState);
		iconName = "ICON_RELATIONSHIP_NEUTRAL";
	end
	local textureOffsetX:number, textureOffsetY:number, textureSheet:string = IconManager:FindIconAtlas(iconName, 23);
	return textureOffsetX, textureOffsetY, textureSheet, tooltip;
end
-- ===========================================================================
function LayoutSplitPane()
	LayoutBonusFilterPanel()
	LayoutQuestStatusFilterPanel()
	LayoutFilterPanelsDismiss()
end
-- ===========================================================================
function UpdateDetailWrapWidths()
	LayoutDetailContent()
end
-- ===========================================================================
function SetCurrentQuestVisible(isVisible)
	Controls.CurrentQuest:SetHide(not isVisible)
	if not isVisible then
		Controls.CurrentQuest:SetText('')
	end
end
-- ===========================================================================
function GetSuzerainBonusText(cityStateID, detailed)
	local leader = PlayerConfigurations[cityStateID]:GetLeaderTypeName()
	local text = ""
	for leaderTraitPairInfo in GameInfo.LeaderTraits() do
		if leader ~= nil and leader == leaderTraitPairInfo.LeaderType then
			local traitInfo = GameInfo.Traits[leaderTraitPairInfo.TraitType]
			if traitInfo ~= nil then
				local name = PlayerConfigurations[cityStateID]:GetCivilizationShortDescription()
				text = text .. "" .. Locale.Lookup("LOC_CITY_STATES_SUZERAIN_UNIQUE_BONUS", name) .. " "
				if traitInfo.Description ~= nil then
					text = text .. Locale.Lookup(traitInfo.Description)
				end
			end
		end
	end

	if detailed then
		-- Diplomatic Bonus
		text = text .. "[NEWLINE][NEWLINE]" .. Locale.Lookup("LOC_CITY_STATES_SUZERAIN_DIPLOMATIC_BONUS");

		local comma_separator = Locale.Lookup("LOC_GRAMMAR_COMMA_SEPARATOR");

		-- Resources Available
		local resourceIcons	:string = "";
		local player = Players[cityStateID];
		if player ~= nil then
			for resourceInfo in GameInfo.Resources() do
				local resource = resourceInfo.Index;
				-- Include exports, so we see what another player is getting if suzerain
				if player:GetResources():HasResource(resource) or player:GetResources():HasExportedResource(resource) then
					local amount = player:GetResources():GetResourceAmount(resource) + player:GetResources():GetExportedResourceAmount(resource);
					if (resourceIcons ~= "") then
						resourceIcons = resourceIcons .. comma_separator;
					end
					resourceIcons = resourceIcons .. amount .. " [ICON_" .. resourceInfo.ResourceType .. "] " .. Locale.Lookup(resourceInfo.Name);
				end
			end
		end
		if resourceIcons ~= "" then
			text = text .. " " .. resourceIcons;
		else
			text = text .. " " .. Locale.Lookup("LOC_CITY_STATES_SUZERAIN_NO_RESOURCES_AVAILABLE");
		end
	end

	return text
end
-- ===========================================================================
function SyncCityStateQuests(cityStateID)
	local kCityState = m_CityStateByID[cityStateID]
	if kCityState ~= nil then
		kCityState.Quests = GetQuests(cityStateID)
	end
	return kCityState
end
-- ===========================================================================
function UpdateDetailHeader(kCityState)
	if kCityState == nil then
		return
	end
	local cityStateID = kCityState.playerID
	local localPlayerID = Game.GetLocalPlayer()

	Controls.SuzerainBonus:SetText(GetSuzerainBonusText(cityStateID, false))

	if kCityState.Quests.Type then
		local text = Locale.Lookup('LOC_CITY_STATES_QUESTS') .. ' ' .. kCityState.Quests.DescriptionWithBoost
		Controls.CurrentQuest:SetText(text)

		local canComplete, reason = CQR.CanQuestCompleted(localPlayerID, cityStateID, kCityState.Quests.Type, kCityState.Quests.Param2)
		if canComplete then
			Controls.CurrentQuestCanComplete:SetHide(true)
		else
			Controls.CurrentQuestCanComplete:SetHide(false)
			Controls.CurrentQuestCanComplete:SetToolTipString(Locale.Lookup(reason))
		end
		SetCurrentQuestVisible(true)
	else
		SetCurrentQuestVisible(false)
	end
end
-- ===========================================================================
function MeasureDetailHeaderContentHeight(wrapW)
	local contentH = 0
	local stackPad = 12
	if Controls.SuzerainBonus and not Controls.SuzerainBonus:IsHidden() then
		Controls.SuzerainBonus:SetWrapWidth(wrapW)
		if Controls.SuzerainBonus.ReprocessAnchoring then
			Controls.SuzerainBonus:ReprocessAnchoring()
		end
		local labelH = Controls.SuzerainBonus:GetSizeY()
		if labelH <= 0 then
			labelH = 18
		end
		contentH = contentH + labelH
	end
	if Controls.CurrentQuest and not Controls.CurrentQuest:IsHidden() then
		if contentH > 0 then
			contentH = contentH + stackPad
		end
		Controls.CurrentQuest:SetWrapWidth(wrapW - 30)
		if Controls.CurrentQuest.ReprocessAnchoring then
			Controls.CurrentQuest:ReprocessAnchoring()
		end
		local labelH = Controls.CurrentQuest:GetSizeY()
		if labelH <= 0 then
			labelH = 18
		end
		contentH = contentH + labelH
	end
	return contentH
end
-- ===========================================================================
function LayoutDetailHeader(wrapW)
	local contentH = MeasureDetailHeaderContentHeight(wrapW)
	local gridPadY = 0
	local headerW = wrapW
	Controls.DetailHeaderStack:CalculateSize()
	return contentH + gridPadY
end
-- ===========================================================================
function LayoutDetailContent()
	local wrapW = math.max(400, Controls.DetailPane:GetSizeX() - 48)
	local headerH = LayoutDetailHeader(wrapW)
	Controls.DetailContent:CalculateSize()
	-- Stack 末项占满剩余高度；headerH 用 Label 实测，不用 Grid:GetSizeY（Deco 有最小高度）
	local paneH = Controls.DetailPane:GetSizeY()
	local btnReserve = 88
	local descH = 0
	if not Controls.ChooseDesc:IsHidden() then
		descH = Controls.ChooseDesc:GetSizeY() + 12
	end
	local mainH = paneH - headerH - descH - btnReserve - 16
	if mainH < 100 then
		mainH = 100
	end
	Controls.ChooseScroll:CalculateSize()
end
-- ===========================================================================

function Open()
    local localPlayer = Game.GetLocalPlayer();
    if localPlayer == -1 then return; end

	local qm = Game.GetQuestsManager()
	print("[CCB-CQR] open", "list", qm and qm.GetActiveQuests ~= nil, "negotiate", CanNegotiate() == true)
	Refresh();
	CloseOtherPanels();

    -- Queue the screen as a popup, but we want it to render at a desired location in the hierarchy, not on top of everything.
    if not UIManager:IsInPopupQueue(ContextPtr) then
        local kParameters = {};
        kParameters.RenderAtCurrentParent = true;
        kParameters.InputAtCurrentParent = true;
        kParameters.AlwaysVisibleInQueue = true;
        UIManager:QueuePopup(ContextPtr, PopupPriority.Low, kParameters);
        -- Change our parent to be 'Screens' so the navigational hooks draw on top of it.
        ContextPtr:ChangeParent(ContextPtr:LookUpControl("/InGame/Screens"));
        UI.PlaySound("UI_Screen_Open");
    end

    print("[CCB-CQR] popup queued", UIManager:IsInPopupQueue(ContextPtr), "city states", #m_AllCityStates)
    -- From ModalScreen_PlayerYieldsHelper
    if not RefreshYields() then
        Controls.Vignette:SetSizeY(m_TopPanelConsideredHeight);
    end

	LayoutSplitPane()

    -- From Civ6_styles: FullScreenVignetteConsumer
    Controls.ScreenAnimIn:SetToBeginning();
    Controls.ScreenAnimIn:Play();
end
-- ===========================================================================
function Close()
	CloseAllFilterPanels()
    if UIManager:DequeuePopup(ContextPtr) then
        UI.PlaySound("UI_Screen_Close");
    end
end
-- ===========================================================================
function ShowDetailEmptyState()
	Controls.DetailEmpty:LocalizeAndSetText(CanNegotiate() and 'LOC_KNM_QUESTS_DETAIL_EMPTY' or 'LOC_CCB_CQR_EXTENSION_MISSING')
	Controls.DetailEmpty:SetHide(false)
	Controls.DetailContent:SetHide(true)
	Controls.ChooseContainer:SetHide(true)
	Controls.ButtonStack:SetHide(true)
end
-- ===========================================================================
function ClearDetailPanel()
	ClearChooseSession()
	m_ChooseSession.CityStateID = nil
	m_SelectedCityStateID = nil
	ShowDetailEmptyState()
	UpdateListSelection()
end
-- ===========================================================================
function CloseChoosePanelOrMainPanel()
	if CloseAllFilterPanels() then
		return
	end
	Close()
end
-- ===========================================================================
function CloseOtherPanels()
    LuaEvents.LaunchBar_CloseTechTree();
    LuaEvents.LaunchBar_CloseCivicsTree();
    LuaEvents.LaunchBar_CloseGovernmentPanel();
    LuaEvents.LaunchBar_CloseReligionPanel();
    LuaEvents.LaunchBar_CloseGreatPeoplePopup();
    LuaEvents.LaunchBar_CloseGreatWorksOverview();
    LuaEvents.GovernorPanel_Close();
    LuaEvents.HistoricMoments_Close();
    LuaEvents.Launchbar_Expansion2_ClimateScreen_Close();
end
-- ===========================================================================
function MoveToCityState( playerID )
	local pCity = Players[playerID]:GetCities():GetCapitalCity()
	if pCity then
		Close()
		UI.LookAtPlot(pCity:GetX(), pCity:GetY())
	elseif not Players[playerID]:IsAlive() then
		local x = Players[playerID]:GetProperty('CQR_CAPITAL_X', iX)
		local y = Players[playerID]:GetProperty('CQR_CAPITAL_Y', iY)
		if x ~= nil and y ~= nil then
			Close()
			UI.LookAtPlot(x, y)
		end
	end
end
-- ===========================================================================
function OpenCivilopedia( playerID )
	LuaEvents.OpenCivilopedia(PlayerConfigurations[playerID]:GetCivilizationTypeName());
end
-- ===========================================================================

function PopulateListRow(kCityState)
	local localPlayerID = Game.GetLocalPlayer()
	local kInst = cityStateListIM:GetInstance()
	m_ListInstances[kCityState.playerID] = kInst

	local cityStateName = Locale.ToUpper(Locale.Lookup(kCityState.Name))
	kInst.NameLabel:SetText(cityStateName)
	kInst.NameLabel:SetColor(kCityState.ColorSecondary)
	TruncateStringWithTooltip(kInst.NameLabel, 180, cityStateName)

	local textureOffsetX, textureOffsetY, textureSheet, tooltip = GetRelationshipPipAtlasPieces(kCityState.DiplomaticState)
	kInst.DiplomacyPip:SetTexture(textureOffsetX, textureOffsetY, textureSheet)
	kInst.DiplomacyPip:SetHide(not Players[kCityState.playerID]:IsAlive())
	if GameCapabilities.HasCapability("CAPABILITY_MILITARY") then
		kInst.DiplomacyPip:SetToolTipString(tooltip)
	end

	kInst.Icon:SetIcon("ICON_" .. kCityState.CivType)
	kInst.Icon:SetColor(kCityState.ColorSecondary)

	local bonusInfo = m_BonusTypeInfo[kCityState.MinorCivBonusType]
	if bonusInfo and bonusInfo.Icon ~= '' then
		kInst.BonusIcon:SetTexture(IconManager:FindIconAtlas(bonusInfo.Icon, 26))
		kInst.BonusIcon:SetToolTipString(bonusInfo.BonusName)
		kInst.BonusIcon:SetHide(false)
	else
		kInst.BonusIcon:SetHide(true)
	end

	kInst.EnvoyCount:SetText(kCityState.EnvoyTokens)
	kInst.EnvoyCount:SetColor(kCityState.isBonusSuzerain and kCityState.ColorSecondary or COLOR_TEXT_BONUS_OFF)

	kInst.Suzerain:SetColor( kCityState.isBonusSuzerain and kCityState.ColorSecondary or COLOR_ICON_BONUS_OFF );
	kInst.Suzerain:SetText(kCityState.SuzerainName)
	kInst.SuzerainLabel:SetColor( kCityState.isBonusSuzerain and kCityState.ColorSecondary or COLOR_ICON_BONUS_OFF );
	kInst.BonusTextSuzerain:SetColor( kCityState.isBonusSuzerain and kCityState.ColorSecondary or COLOR_TEXT_BONUS_OFF );
	kInst.BonusTextSuzerain:SetText( kCityState.SuzerainTokensNeeded );

	kInst.AmbassadorButton:SetHide( not kCityState.HasAmbassador );

	kInst.Container:SetToolTipString(GetSuzerainBonusText(kCityState.playerID, true))

	local questToolTip = ''
	if kCityState.Quests.Type then
		questToolTip = kCityState.Quests.Callout .. kCityState.Quests.NameWithBoost
		if CQR.GetChooseCount(localPlayerID, kCityState.playerID) > 0 then
			questToolTip = Locale.Lookup('LOC_KNM_QUESTS_LABEL_ALREADY_USED', questToolTip)
		end
		local canComplete, reason = CQR.CanQuestCompleted(localPlayerID, kCityState.playerID, kCityState.Quests.Type, kCityState.Quests.Param2)
		if canComplete then
			kInst.CurrentQuestCanComplete:SetHide(true)
		else
			kInst.CurrentQuestCanComplete:SetHide(false)
			kInst.CurrentQuestCanComplete:SetToolTipString(Locale.Lookup(reason))
		end
	else
		kInst.CurrentQuestCanComplete:SetHide(true)
	end
	if questToolTip == '' then
		if CQR.GetQuestCompleted(localPlayerID, kCityState.playerID) then
			kInst.QuestLabel:LocalizeAndSetText('LOC_KNM_QUESTS_LABEL_COMPLETED')
		else
			kInst.QuestLabel:LocalizeAndSetText('LOC_KNM_QUESTS_LABEL_CANCEL')
		end
		kInst.QuestLabel:SetColor(COLOR_TEXT_BONUS_OFF)
	else
		kInst.QuestLabel:SetText(questToolTip)
		kInst.QuestLabel:SetColor(kCityState.ColorSecondary)
	end

	local alpha = 1
	-- if kCityState.isAtWar then
		-- alpha = 0.55
	if not kCityState.isAlive then
		alpha = 0.45
	end
	kInst.Container:SetAlpha(alpha)

	if IsFavorite(kCityState.playerID) then
		-- kInst.FavoriteIcon:SetText('★')
		kInst.FavoriteIcon:SetColor(COLOR_FAVORITE_ON)
	else
		-- kInst.FavoriteIcon:SetText('☆')
		kInst.FavoriteIcon:SetColor(COLOR_FAVORITE_OFF)
	end

	kInst.AlertIndicator:SetHide(m_MeetIndicators[kCityState.playerID] == nil)

	local playerID = kCityState.playerID
	kInst.IconButton:RegisterCallback(Mouse.eLClick, function()
		MoveToCityState(playerID)
	end)
	kInst.IconButton:RegisterCallback(Mouse.eRClick, function()
		OpenCivilopedia(playerID)
	end)
	kInst.NameButton:RegisterCallback(Mouse.eLClick, function()
		MoveToCityState(playerID)
	end)
	kInst.NameButton:RegisterCallback(Mouse.eRClick, function()
		OpenCivilopedia(playerID)
	end)
	kInst.Container:RegisterCallback(Mouse.eRClick, function()
		OpenCivilopedia(playerID)
	end)
	kInst.FavoriteButton:RegisterCallback(Mouse.eLClick, function()
		ToggleFavorite(playerID)
	end)
	kInst.FavoriteButton:RegisterCallback(Mouse.eRClick, function()
		ToggleFavorite(playerID)
	end)
	kInst.Container:RegisterCallback(Mouse.eLClick, function()
		SelectCityState(playerID)
	end)

	ApplyListRowSelection(kInst, m_SelectedCityStateID == playerID)

	kInst.OuterStack:CalculateSize()
	LayoutListRowHighlight(kInst)
	return kInst
end
-- ===========================================================================
function LayoutListRowHighlight(kInst)
	if kInst == nil or kInst.Container == nil or kInst.OuterStack == nil then
		return
	end
	kInst.OuterStack:CalculateSize()
	kInst.Container:ReprocessAnchoring()
	local containerW = kInst.Container:GetSizeX()
	local containerH = kInst.Container:GetSizeY()
	if containerH <= 0 then
		local stackH = kInst.OuterStack:GetSizeY()
		containerH = stackH + 10
	end
	if containerW <= 0 then
		containerW = kInst.OuterStack:GetSizeX() + 88
	end
	local columnReserve = 88
	local highlightW = math.max(120, containerW - columnReserve)
	local highlightH = math.max(44, containerH)
end
-- ===========================================================================
function ApplyListRowSelection(kInst, isSelected)
	if kInst == nil or kInst.Container == nil then
		return
	end
	LayoutListRowHighlight(kInst)
	if isSelected then
		kInst.Container:SetColor(COLOR_ROW_SELECTED)
		kInst.NameButton:SetColor(COLOR_NAME_BUTTON_SELECTED)
	else
		kInst.Container:SetColor(COLOR_ROW_NORMAL)
		kInst.NameButton:SetColor(COLOR_NAME_BUTTON_NORMAL)
	end
end
-- ===========================================================================
function UpdateListSelection()
	for playerID, inst in pairs(m_ListInstances) do
		ApplyListRowSelection(inst, playerID == m_SelectedCityStateID)
	end
end
-- ===========================================================================
function GetFilteredCityStates()
	local filtered = {}
	for _, kCityState in ipairs(m_AllCityStates or {}) do
		if PassesFilters(kCityState) then
			table.insert(filtered, kCityState)
		end
	end
	table.sort(filtered, SortCityStates)
	return filtered
end
-- ===========================================================================
function GetCityStateRowTopY(playerID)
	local padding = 5
	local y = 0
	for _, kCityState in ipairs(GetFilteredCityStates()) do
		if kCityState.playerID == playerID then
			return y
		end
		local inst = m_ListInstances[kCityState.playerID]
		local rowH = 60
		if inst ~= nil and inst.Container ~= nil then
			rowH = inst.Container:GetSizeY()
			if rowH <= 0 then
				rowH = 60
			end
		end
		y = y + rowH + padding
	end
	return 0
end
-- ===========================================================================
function GetListKeyboardPageStep()
	if Controls.CityStateListScroll == nil then
		return 4
	end
	local viewH = Controls.CityStateListScroll:GetSizeY()
	local rowH = 60
	for _, inst in pairs(m_ListInstances) do
		if inst.Container ~= nil then
			local h = inst.Container:GetSizeY()
			if h > 0 then
				rowH = h
				break
			end
		end
	end
	return math.max(1, math.floor(viewH / rowH))
end
-- ===========================================================================
function ScrollListToSelectedCityState()
	if Controls.CityStateListScroll == nil or m_SelectedCityStateID == nil then
		return
	end
	local inst = m_ListInstances[m_SelectedCityStateID]
	if inst == nil or inst.Container == nil then
		return
	end
	Controls.CityStateListStack:CalculateSize()
	Controls.CityStateListScroll:CalculateSize()
	local stackH = Controls.CityStateListStack:GetSizeY()
	local viewH = Controls.CityStateListScroll:GetSizeY()
	if stackH <= 0 or viewH <= 0 then
		return
	end
	if stackH <= viewH then
		Controls.CityStateListScroll:SetScrollValue(0)
		return
	end
	local rowTop = GetCityStateRowTopY(m_SelectedCityStateID)
	local rowH = inst.Container:GetSizeY()
	if rowH <= 0 then
		rowH = 60
	end
	local maxScroll = stackH - viewH
	local scrollValue = Controls.CityStateListScroll:GetScrollValue()
	if scrollValue == nil then
		scrollValue = 0
	end
	local scrollY = scrollValue * maxScroll
	local rowBottom = rowTop + rowH
	local viewBottom = scrollY + viewH
	local targetY = scrollY

	if rowTop < scrollY then
		targetY = rowTop
	elseif rowBottom > viewBottom then
		targetY = rowBottom - viewH
	else
		return
	end

	if targetY < 0 then
		targetY = 0
	elseif targetY > maxScroll then
		targetY = maxScroll
	end
	scrollValue = targetY / maxScroll
	if scrollValue < 0 then
		scrollValue = 0
	elseif scrollValue > 1 then
		scrollValue = 1
	end
	Controls.CityStateListScroll:SetScrollValue(scrollValue)
end
-- ===========================================================================
function SelectAdjacentCityState(delta)
	local filtered = GetFilteredCityStates()
	if #filtered == 0 then
		return
	end
	local currentIndex = 1
	if m_SelectedCityStateID ~= nil then
		for i, kCityState in ipairs(filtered) do
			if kCityState.playerID == m_SelectedCityStateID then
				currentIndex = i
				break
			end
		end
	end
	local nextIndex = currentIndex + delta
	if nextIndex < 1 then
		nextIndex = 1
	elseif nextIndex > #filtered then
		nextIndex = #filtered
	end
	local nextID = filtered[nextIndex].playerID
	if nextID ~= m_SelectedCityStateID then
		SelectCityState(nextID)
	else
		ScrollListToSelectedCityState()
	end
end
-- ===========================================================================
function SelectCityState(cityStateID)
	m_MeetIndicators[cityStateID] = nil
	local kInst = m_ListInstances[cityStateID]
	kInst.AlertIndicator:SetHide(true)

	if m_SelectedCityStateID == cityStateID then
		return
	end
	m_SelectedCityStateID = cityStateID
	UpdateListSelection()
	local kCityState = m_CityStateByID[cityStateID]
	if kCityState == nil then
		return
	end
	local localPlayerID = Game.GetLocalPlayer()

	kCityState.Quests = GetQuests(cityStateID)
	UpdateDetailHeader(kCityState)

	local canChoose, questType, statusTag = CanChooseQuest(localPlayerID, kCityState)
	if canChoose then
		OpenChoosePanel(kCityState, questType)
	else
		ShowDetailStatus(kCityState, statusTag)
	end
	LayoutDetailContent()
	ScrollListToSelectedCityState()
end
-- ===========================================================================
function ShowDetailStatus(kCityState, statusTag)
	ClearChooseSession()
	m_ChooseSession.CityStateID = kCityState.playerID
	Controls.DetailEmpty:SetHide(true)
	Controls.DetailContent:SetHide(false)
	Controls.ChooseDesc:SetHide(false)

	if statusTag == 'LOC_KNM_QUESTS_DETAIL_ALREADY_USED' then
		local inst = questChoiceIM:GetInstance()
		inst.SlotLabel:SetHide(true)
		local questInfo = GameInfo.Quests[kCityState.Quests.Type]
		local iconStr = questInfo.IconString or ''
		local title = iconStr .. Locale.Lookup(questInfo.Name)
		local detail = kCityState.Quests.Param2Name
		local boostTarget = kCityState.Quests.BoostTarget

		inst.QuestTitle:SetText(title)

		if detail ~= nil and detail ~= '' then
			inst.QuestDetail:SetText(detail)
			inst.QuestDetail:SetHide(false)
		else
			inst.QuestDetail:SetHide(true)
		end

		if boostTarget ~= nil and boostTarget ~= '' then
			inst.QuestBoostTarget:SetText(boostTarget)
			inst.QuestBoostTarget:SetHide(false)
		else
			inst.QuestBoostTarget:SetHide(true)
		end
		local canComplete, reason = CQR.CanQuestCompleted(Game.GetLocalPlayer(), kCityState.playerID, kCityState.Quests.Type, kCityState.Quests.Param2)
		if canComplete then
			inst.QuestCanComplete:SetHide(true)
		else
			inst.QuestCanComplete:SetHide(false)
			inst.QuestCanComplete:SetToolTipString(Locale.Lookup(reason))
		end
		inst.RerollRow:SetHide(true)

		-- inst.CardButton:RegisterCallback(Mouse.eLClick, function()
			-- SelectQuestCard(slotIndex)

			local isSelected = true
			inst.SelectionOutline:SetHide(not isSelected)
			inst.CardBG:SetColor(isSelected and COLOR_CARD_BG_SELECTED or COLOR_CARD_BG_NORMAL)
			inst.CardBGShine:SetColor(isSelected and COLOR_CARD_SHINE_SELECTED or COLOR_CARD_SHINE_NORMAL)
			inst.QuestTitle:SetColor(isSelected and COLOR_DETAIL_SELECTED or COLOR_DETAIL_NORMAL)
			inst.QuestDetail:SetColor(isSelected and COLOR_DETAIL_SELECTED or COLOR_DETAIL_NORMAL)
			if inst.QuestBoostTarget then
				inst.QuestBoostTarget:SetColor(isSelected and COLOR_DETAIL_SELECTED or COLOR_DETAIL_NORMAL)
			end
		-- end)

		Controls.ChooseStack:CalculateSize()
		Controls.ChooseScroll:CalculateSize()

		Controls.ChooseContainer:SetHide(false)
	else
		Controls.ChooseContainer:SetHide(true)
	end

	kCityState = SyncCityStateQuests(kCityState.playerID) or kCityState
	UpdateDetailHeader(kCityState)

	local name = GetColoredName(kCityState.playerID, Locale.Lookup(kCityState.Name))

	local statusText = Locale.Lookup(statusTag or Locale.Lookup('LOC_KNM_QUESTS_DETAIL_UNAVAILABLE', name))
	Controls.ChooseDesc:SetText(statusText)
	Controls.ConfirmButton:SetHide(true)
	LayoutDetailContent()
end
-- ===========================================================================
function ClearChooseSession()
	m_ChooseSession.Slots = {}
	m_ChooseSession.SeenOffers = {}
	m_ChooseSession.RerolledSlots = {}
	m_ChooseSession.CardInstances = {}
	m_ChooseSession.SelectedSlotIndex = nil
	m_ChooseSession.CurrentQuestType = nil
	questChoiceIM:ResetInstances()
end
-- ===========================================================================
local pendingAction
local nextToken = 0
local function SendQuestAction(action, args)
	args.OnStart = action
	args.CityStateID = m_ChooseSession.CityStateID
	args.WorldEra = m_ChooseSession.WorldEra
	args.ActiveKey = m_ChooseSession.ActiveKey
	args.Turn = m_ChooseSession.Turn
	local playerID = Game.GetLocalPlayer()
	if action == 'CCB_CQRCommitOffers' then
		UI.RequestPlayerOperation(playerID, PlayerOperations.EXECUTE_SCRIPT, args)
		return
	end
	local previous = ExposedMembers[CQR.ReplyKey(playerID)]
	nextToken = math.max(nextToken, previous and previous.Token or 0) + 1
	args.Token = nextToken
	pendingAction = {playerID = playerID, token = nextToken, city = args.CityStateID, turn = args.Turn, frames = 0}
	Controls.ConfirmButton:SetDisabled(true)
	local ok, sent = pcall(UI.RequestPlayerOperation, playerID, PlayerOperations.EXECUTE_SCRIPT, args)
	if not ok or sent == false then
		pendingAction = nil
		UI.PlaySound('Confirm_Error')
		Refresh()
	end
end

-- 只有收到玩法层回执才显示新牌或播放成功音效。超时后只重读，不重发操作。
local function PollQuestReply()
	local pending = pendingAction
	if not pending then return end
	pending.frames = pending.frames + 1
	local reply = ExposedMembers[CQR.ReplyKey(pending.playerID)]
	local matched = reply and reply.Token == pending.token and reply.CityStateID == pending.city and reply.Turn == pending.turn
	local samePlayer = pending.playerID == Game.GetLocalPlayer()
	if not matched and samePlayer and pending.frames < 300 and pending.turn == Game.GetCurrentGameTurn() then return end
	pendingAction = nil
	if not samePlayer or ContextPtr:IsHidden() then return end
	if m_ChooseSession.CityStateID ~= pending.city or m_SelectedCityStateID ~= pending.city then
		-- 切换城邦后只解除确认按钮的等待状态，保留新城邦的选牌。
		if m_ChooseSession.SelectedSlotIndex then ApplyQuestCardSelection() end
		return
	end
	UI.PlaySound(matched and reply.Success and 'ALERT_POSITIVE' or 'Confirm_Error')
	Refresh()
end

local function CanSubmit(cost)
	if pendingAction then return false end
	local playerID = Game.GetLocalPlayer()
	local id = m_ChooseSession.CityStateID
	local cs = m_CityStateByID[id]
	if not cs or id ~= m_SelectedCityStateID or not CanChooseQuest(playerID, cs)
		or m_ChooseSession.WorldEra ~= Game.GetEras():GetCurrentEra()
		or m_ChooseSession.Turn ~= Game.GetCurrentGameTurn()
		or m_ChooseSession.ActiveKey ~= CQR.OfferKey(CQR.ActiveQuest(playerID, id)) then
		Refresh()
		return false
	end
	return GetPlayerFavor(playerID) >= cost
end

function RemoveOffersMatching(slots, targetOffer)
	if targetOffer == nil or slots == nil then
		return 0
	end
	local removed = 0
	for i = #slots, 1, -1 do
		if CQR.OffersEqual(slots[i], targetOffer) then
			table.remove(slots, i)
			removed = removed + 1
		end
	end
	return removed
end
-- ===========================================================================
function BuildInitialSampleExclude(localPlayerID, cityStateID, extraSlots)
	local exclude = {}
	local function addOffer(offer)
		if offer == nil then
			return
		end
		for _, e in ipairs(exclude) do
			if CQR.OffersEqual(e, offer) then
				return
			end
		end
		table.insert(exclude, offer)
	end
	addOffer(CQR.ActiveQuest(localPlayerID, cityStateID))
	if extraSlots ~= nil then
		for _, offer in ipairs(extraSlots) do
			addOffer(offer)
		end
	end
	return exclude
end
-- ===========================================================================
function BuildRerollExcludeList()
	local excludeList = {}
	local keys = {}
	local function addOffer(offer)
		if offer == nil then
			return
		end
		local key = CQR.OfferKey(offer)
		if keys[key] then
			return
		end
		keys[key] = true
		table.insert(excludeList, offer)
	end
	if m_ChooseSession.SeenOffers ~= nil then
		for _, offer in ipairs(m_ChooseSession.SeenOffers) do
			addOffer(offer)
		end
	end
	for _, slot in ipairs(m_ChooseSession.Slots) do
		addOffer(slot)
	end
	local localPlayerID = Game.GetLocalPlayer()
	if localPlayerID ~= -1 and m_ChooseSession.CityStateID ~= nil then
		addOffer(CQR.ActiveQuest(localPlayerID, m_ChooseSession.CityStateID))
	end
	return excludeList
end
-- ===========================================================================
function ShowDetailPanel()
	Controls.DetailEmpty:SetHide(true)
	Controls.DetailContent:SetHide(false)
	Controls.ChooseDesc:SetHide(false)
	Controls.ChooseContainer:SetHide(false)
	Controls.ButtonStack:SetHide(false)

end
-- ===========================================================================
function OpenChoosePanel(kCityState, questType)
	local cityStateID = kCityState.playerID
	local localPlayerID = Game.GetLocalPlayer()
	local allowed, _, reason = CanChooseQuest(localPlayerID, kCityState)
	if not allowed then
		ShowDetailStatus(kCityState, reason)
		return
	end
	m_ChooseSession.CityStateID = cityStateID
	m_ChooseSession.WorldEra = Game.GetEras():GetCurrentEra()
	m_ChooseSession.Turn = Game.GetCurrentGameTurn()
	m_ChooseSession.Slots = {}
	m_ChooseSession.CardInstances = {}
	m_ChooseSession.SelectedSlotIndex = nil
	m_ChooseSession.CurrentQuestType = questType
	Controls.ConfirmButton:SetDisabled(true)

	local choiceCount = CQR.GetChoiceCount(localPlayerID, cityStateID)

	m_ChooseSession.Slots, m_ChooseSession.SeenOffers, m_ChooseSession.RerolledSlots = CQR.GetCachedOffers(localPlayerID, cityStateID)

	local activeOffer = CQR.ActiveQuest(localPlayerID, cityStateID)
	local removedFromCache = RemoveOffersMatching(m_ChooseSession.Slots, activeOffer)

	m_ChooseSession.ActiveKey = CQR.OfferKey(activeOffer)
	if #m_ChooseSession.Slots == 0 or removedFromCache > 0 then
		local slots = m_ChooseSession.Slots
		local exclude = BuildInitialSampleExclude(localPlayerID, cityStateID, slots)
		for _, seen in ipairs(m_ChooseSession.SeenOffers) do table.insert(exclude, seen) end
		local draws = CQR.WeightedSampleOffers(localPlayerID, cityStateID, choiceCount - #slots, exclude)
		for _, offer in ipairs(draws) do table.insert(slots, offer) end
		if #slots > 0 then SendQuestAction('CCB_CQRCommitOffers', {Slots = slots}) end
	end
	for index in ipairs(m_ChooseSession.Slots) do
		m_ChooseSession.RerolledSlots[index] = m_ChooseSession.RerolledSlots[index] or 0
	end

	local cityName = GetColoredName(cityStateID, Locale.Lookup(PlayerConfigurations[cityStateID]:GetCivilizationShortDescription()))
	if questType then
		Controls.ChooseDesc:SetText(Locale.Lookup('LOC_KNM_QUESTS_RENEGOTIATE_DESC', cityName))
	else
		Controls.ChooseDesc:SetText(Locale.Lookup('LOC_KNM_QUESTS_INQUIRE_DESC', cityName))
	end

	if #m_ChooseSession.Slots == 0 then
		Controls.EventDescription:SetHide(false)
		Controls.ChooseScroll:SetHide(true)
		-- Controls.ChooseHint:SetHide(true)
		Controls.ConfirmButton:SetHide(true)
		Controls.EventDescription:SetText(Locale.Lookup('LOC_KNM_QUESTS_CANNOT_CHOOSE'))
	else
		Controls.EventDescription:SetHide(true)
		Controls.ChooseScroll:SetHide(false)
		-- Controls.ChooseHint:SetHide(false)
		Controls.ConfirmButton:SetHide(false)
	end

	RefreshChoosePanel()
	ShowDetailPanel()
end
-- ===========================================================================
function RefreshChoosePanel()
	questChoiceIM:ResetInstances()
	m_ChooseSession.CardInstances = {}
	local prevSelected = m_ChooseSession.SelectedSlotIndex

	local localPlayerID = Game.GetLocalPlayer()
	local cityStateID = m_ChooseSession.CityStateID
	if cityStateID == nil then
		return
	end

	-- 提前判断是否存在供reroll的选项
	local replacements = CQR.WeightedSampleOffers(localPlayerID, cityStateID, 1, BuildRerollExcludeList())
	local hasReplacement = false
	if replacements ~= nil and #replacements > 0 then
		hasReplacement = true
	end

	for slotIndex, offer in ipairs(m_ChooseSession.Slots) do
		local inst = questChoiceIM:GetInstance()
		table.insert(m_ChooseSession.CardInstances, inst)

		inst.SlotLabel:SetHide(false)
		inst.SlotLabel:SetText(ROMAN_NUMERALS[slotIndex] or tostring(slotIndex))

		local questInfo = GameInfo.Quests[offer.QuestIndex]
		local iconStr = questInfo.IconString or ''
		local title = iconStr .. Locale.Lookup(questInfo.Name)
		local target = CQR.GetOfferTarget(offer)
		local detail = target and Locale.Lookup(target.Name)
		local boostTarget = nil

		if questInfo.QuestType == 'QUEST_TRIGGER_TECH_BOOST' then
			local techInfo = GameInfo.Technologies[offer.Param2]
			for row in GameInfo.Boosts() do
				if row.TechnologyType == techInfo.TechnologyType then
					boostTarget = Locale.Lookup(row.TriggerDescription)
					break
				end
			end
		elseif questInfo.QuestType == 'QUEST_TRIGGER_CIVIC_BOOST' then
			local civicInfo = GameInfo.Civics[offer.Param2]
			for row in GameInfo.Boosts() do
				if row.CivicType == civicInfo.CivicType then
					boostTarget = Locale.Lookup(row.TriggerDescription)
					break
				end
			end
		end

		inst.QuestTitle:SetText(title)

		if detail ~= nil and detail ~= '' then
			inst.QuestDetail:SetText(detail)
			inst.QuestDetail:SetHide(false)
		else
			inst.QuestDetail:SetHide(true)
		end

		if boostTarget ~= nil and boostTarget ~= '' then
			inst.QuestBoostTarget:SetText(boostTarget)
			inst.QuestBoostTarget:SetHide(false)
		else
			inst.QuestBoostTarget:SetHide(true)
		end

		local playerFavor = GetPlayerFavor(localPlayerID)
		local rerollCost = CQR.GetRerollFavor()
		local rerolledCount = m_ChooseSession.RerolledSlots[slotIndex]
		local rerollLimit = CQR.GetRerollLimit()
		local rerollsLeft = math.max(0, rerollLimit - rerolledCount)
		if rerollCost > 0 then
			inst.RerollCost:SetText('[ICON_Favor] ' .. tostring(rerollCost) .. '[NewLine]' .. Locale.Lookup('LOC_KNM_QUESTS_REROLL_COST', rerollsLeft))
		else
			inst.RerollCost:SetText(Locale.Lookup('LOC_KNM_QUESTS_REROLL_COST', rerollsLeft))
		end
		if rerolledCount >= rerollLimit then
			inst.RerollRow:SetHide(true)
		elseif playerFavor < rerollCost then
			inst.RerollRow:SetHide(false)
			inst.RerollButton:SetDisabled(true)
			inst.RerollIcon:SetColor(COLOR_REROLL_ICON_OFF)
			inst.RerollCost:SetColor(COLOR_REROLL_COST_OFF)
			inst.RerollButton:SetToolTipString(Locale.Lookup('LOC_KNM_QUESTS_REROLL_NO_FAVOR'))
		elseif not hasReplacement then
			inst.RerollRow:SetHide(false)
			inst.RerollButton:SetDisabled(true)
			inst.RerollIcon:SetColor(COLOR_REROLL_ICON_OFF)
			inst.RerollCost:SetColor(COLOR_REROLL_COST_OFF)
			inst.RerollButton:SetToolTipString(Locale.Lookup('LOC_KNM_QUESTS_REROLL_EXHAUSTED'))
		else
			inst.RerollRow:SetHide(false)
			inst.RerollButton:SetDisabled(false)
			inst.RerollIcon:SetColor(COLOR_REROLL_ICON_ON)
			inst.RerollCost:SetColor(COLOR_REROLL_COST_ON)
			inst.RerollButton:SetToolTipString(Locale.Lookup('LOC_KNM_QUESTS_REROLL_TOOLTIP'))
		end

		local canComplete, reason = CQR.CanQuestCompleted(localPlayerID, cityStateID, offer.QuestIndex, offer.Param2)
		if canComplete then
			inst.QuestCanComplete:SetHide(true)
		else
			inst.QuestCanComplete:SetHide(false)
			inst.QuestCanComplete:SetToolTipString(Locale.Lookup(reason))
		end

		inst.CardButton:RegisterCallback(Mouse.eLClick, function()
			SelectQuestCard(slotIndex)
		end)
		inst.RerollButton:RegisterCallback(Mouse.eLClick, function()
			RequestRerollSlot(slotIndex)
		end)
	end

	if prevSelected ~= nil and m_ChooseSession.Slots[prevSelected] ~= nil then
		m_ChooseSession.SelectedSlotIndex = prevSelected
	else
		m_ChooseSession.SelectedSlotIndex = nil
	end

	Controls.ChooseStack:CalculateSize()
	if Controls.ChooseScroll then
		Controls.ChooseScroll:CalculateSize()
	end
	LayoutDetailContent()

	ApplyQuestCardSelection()
end
-- ===========================================================================
function ApplyQuestCardSelection()
	local selected = m_ChooseSession.SelectedSlotIndex
	for slotIndex, inst in ipairs(m_ChooseSession.CardInstances) do
		local isSelected = (selected == slotIndex)
		inst.SelectionOutline:SetHide(not isSelected)
		inst.CardBG:SetColor(isSelected and COLOR_CARD_BG_SELECTED or COLOR_CARD_BG_NORMAL)
		inst.CardBGShine:SetColor(isSelected and COLOR_CARD_SHINE_SELECTED or COLOR_CARD_SHINE_NORMAL)
		inst.QuestTitle:SetColor(isSelected and COLOR_DETAIL_SELECTED or COLOR_DETAIL_NORMAL)
		inst.QuestDetail:SetColor(isSelected and COLOR_DETAIL_SELECTED or COLOR_DETAIL_NORMAL)
		if inst.QuestBoostTarget then
			inst.QuestBoostTarget:SetColor(isSelected and COLOR_DETAIL_SELECTED or COLOR_DETAIL_NORMAL)
		end
	end

	local localPlayerID = Game.GetLocalPlayer()
	local chooseFavor = CQR.GetRenegotiateFavor()
	if m_ChooseSession.CurrentQuestType == nil then
		chooseFavor = CQR.GetInquireFavor()
	end
	local playerFavor = GetPlayerFavor(localPlayerID)
	Controls.ConfirmButton:SetText(Locale.Lookup('LOC_OK') .. ' [ICON_Favor] ' .. tostring(chooseFavor))
	Controls.ConfirmButton:SetDisabled(pendingAction ~= nil or playerFavor < chooseFavor or not selected
		or not CQR.CanAcceptOffer(localPlayerID, m_ChooseSession.CityStateID, m_ChooseSession.Slots[selected]))
end
-- ===========================================================================
function SelectQuestCard(slotIndex)
	m_ChooseSession.SelectedSlotIndex = slotIndex
	ApplyQuestCardSelection()
	UI.PlaySound("UI_Multi_Select")
end
-- ===========================================================================
function RequestRerollSlot(slotIndex)
	local localPlayerID = Game.GetLocalPlayer()
	local cityStateID = m_ChooseSession.CityStateID

	local slot = m_ChooseSession.Slots[slotIndex]
	if slot == nil then
		return
	end

	local cost = CQR.GetRerollFavor()
	if not CanSubmit(cost) or m_ChooseSession.RerolledSlots[slotIndex] >= CQR.GetRerollLimit() then
		UI.PlaySound('Confirm_Error')
		return
	end
	local excludeList = BuildRerollExcludeList()
	local rerolledCount = m_ChooseSession.RerolledSlots[slotIndex]
	local rollSalt = 500000 + slotIndex * 10000 + rerolledCount * 1000 + 1
	local replacements = CQR.WeightedSampleOffers(localPlayerID, cityStateID, 1, excludeList, rollSalt)
	if replacements == nil or #replacements == 0 then
		-- 可选项已变更。保留当前选项且不扣费。
		UI.PlaySound('Confirm_Error')
		return
	end

	SendQuestAction('CCB_CQRReroll', {
		SlotIndex = slotIndex, OldKey = CQR.OfferKey(slot), Replacement = replacements[1],
	})
end

function OnConfirmButton()
	local index = m_ChooseSession.SelectedSlotIndex
	local offer = m_ChooseSession.Slots[index]
	if not offer then return end
	local cost = m_ChooseSession.CurrentQuestType and CQR.GetRenegotiateFavor() or CQR.GetInquireFavor()
	if not CanSubmit(cost) or not CQR.CanAcceptOffer(Game.GetLocalPlayer(), m_ChooseSession.CityStateID, offer) then
		UI.PlaySound('Confirm_Error')
		return
	end
	SendQuestAction('CCB_CQRChooseQuest', {SlotIndex = index, OfferKey = CQR.OfferKey(offer)})
end

function RefreshListOnly()
	cityStateListIM:ResetInstances()
	m_ListInstances = {}

	for _, kCityState in ipairs(GetFilteredCityStates()) do
		PopulateListRow(kCityState)
	end
	if m_SelectedCityStateID and not m_ListInstances[m_SelectedCityStateID] then
		ClearDetailPanel()
	end

	Controls.CityStateListStack:CalculateSize()
	if Controls.CityStateListScroll then
		Controls.CityStateListScroll:CalculateSize()
	end
	UpdateFilterOptionCounts()
end
-- ===========================================================================
function Refresh()
	LayoutSplitPane()

	cityStateListIM:ResetInstances()
	totalLabelIM:ResetInstances()
	m_ListInstances = {}

	local localPlayerID = Game.GetLocalPlayer()
	if localPlayerID ~= -1 then
		LoadFavorites(localPlayerID)
	end

	m_AllCityStates = GetData()
	m_CityStateByID = {}
	local envoys = 0
	local totalCityStates = 0

	for _, kCityState in ipairs(m_AllCityStates) do
		m_CityStateByID[kCityState.playerID] = kCityState
		if kCityState.isHasMet and kCityState.isAlive then
			envoys = envoys + kCityState.EnvoyTokens
			if kCityState.isBonusSuzerain then
				totalCityStates = totalCityStates + 1
			end
		end
	end

	for _, info in pairs(m_BonusTypeInfo) do
		local totalInstance = totalLabelIM:GetInstance()
		totalInstance.SuzerainImage:SetTexture(IconManager:FindIconAtlas(info.Icon, 26))
		totalInstance.SuzerainImage:SetColor(info.SuzerainCount > 0 and info.Color or COLOR_ICON_BONUS_OFF)
		totalInstance.SuzerainImage:SetToolTipString(info.BonusName)
		totalInstance.SuzerainNumber:SetText(info.SuzerainCount)
		totalInstance.SuzerainNumber:SetColor(info.SuzerainCount > 0 and info.Color or COLOR_ICON_BONUS_OFF)
	end

	Controls.SuzerainStack:CalculateSize()
	RefreshListOnly()
	Controls.Total:SetText(Locale.Lookup("LOC_KNM_QUESTS_TOTAL", envoys, totalCityStates))

	if m_SelectedCityStateID == nil then
		ShowDetailEmptyState()
	elseif localPlayerID ~= -1 then
		local kCityState = m_CityStateByID[m_SelectedCityStateID]
		if kCityState == nil or not PassesFilters(kCityState) then
			ClearDetailPanel()
		elseif m_ChooseSession.CityStateID == m_SelectedCityStateID then
			UpdateListSelection()
			local kCityState = m_CityStateByID[m_SelectedCityStateID]
			if kCityState == nil then
				return
			end
			local localPlayerID = Game.GetLocalPlayer()

			kCityState.Quests = GetQuests(m_SelectedCityStateID)
			UpdateDetailHeader(kCityState)

			local canChoose, questType, statusTag = CanChooseQuest(localPlayerID, kCityState)
			if canChoose then
				OpenChoosePanel(kCityState, questType)
			else
				ShowDetailStatus(kCityState, statusTag)
			end
			LayoutDetailContent()
			ScrollListToSelectedCityState()
		end
	end

	LayoutDetailContent()
	if m_SelectedCityStateID ~= nil then
		ScrollListToSelectedCityState()
	end
end
-- ===========================================================================
-- 原版 CityStates.lua 通过 HasActiveQuestFromPlayer 查任务，不需要 C6SE。
-- 缺少扩展或数据读取异常时保留浏览能力，禁止将读取失败当作“无任务”付费重领。
local function GetBaseQuest(qm, localID, minorID)
	local quest = { ReadOnly = true }
	if not qm or not qm.HasActiveQuestFromPlayer then return quest end
	for info in GameInfo.Quests() do
		if qm:HasActiveQuestFromPlayer(localID, minorID, info.Index) then
			quest.Type = info.QuestType
			quest.Callout = info.IconString or ''
			quest.Name = qm:GetActiveQuestName(localID, minorID, info.Index) or ''
			quest.Description = qm:GetActiveQuestDescription(localID, minorID, info.Index) or ''
			quest.NameWithBoost = quest.Name
			quest.DescriptionWithBoost = quest.Description
			break
		end
	end
	return quest
end

local function GetExtendedQuest(playerID)
	local kQuests		:table  = {};
	local questsManager	:table = Game.GetQuestsManager();
	local localPlayerID :number = Game.GetLocalPlayer();
	if questsManager ~= nil then
		for _, questData in pairs(Game.GetQuestsManager():GetActiveQuests(playerID, localPlayerID)) do
			-- State
			-- PrimaryParameter
			-- Actor
			-- Client
			-- ID
			-- Type
			-- TurnCompleted
			-- SecondaryParameter
			-- TurnStarted
			local questInfo = GameInfo.Quests[questData.Type]
			local questNameWithBoost = questsManager:GetActiveQuestName( localPlayerID, playerID, questData.Type)
			local questDescWithBoost = questsManager:GetActiveQuestDescription( localPlayerID, playerID, questData.Type)
			local param2Name

			local boostTarget = nil
			if questInfo.QuestType == 'QUEST_TRIGGER_TECH_BOOST' then
				local techInfo = GameInfo.Technologies[questData.PrimaryParameter]
				param2Name = Locale.Lookup(techInfo.Name)
				for row in GameInfo.Boosts() do
					if row.TechnologyType == techInfo.TechnologyType then
						boostTarget = Locale.Lookup(row.TriggerDescription)
						break
					end
				end
				if boostTarget ~= nil then
					questNameWithBoost = Locale.Lookup('LOC_KNM_QUESTS_CONTENT_WITH_BOOST', questNameWithBoost, boostTarget)
					questDescWithBoost = Locale.Lookup('LOC_KNM_QUESTS_CONTENT_WITH_BOOST', questDescWithBoost, boostTarget)
				end
			elseif questInfo.QuestType == 'QUEST_TRIGGER_CIVIC_BOOST' then
				local civicInfo = GameInfo.Civics[questData.PrimaryParameter]
				param2Name = Locale.Lookup(civicInfo.Name)
				for row in GameInfo.Boosts() do
					if row.CivicType == civicInfo.CivicType then
						boostTarget = Locale.Lookup(row.TriggerDescription)
						break
					end
				end
				if boostTarget ~= nil then
					questNameWithBoost = Locale.Lookup('LOC_KNM_QUESTS_CONTENT_WITH_BOOST', questNameWithBoost, boostTarget)
					questDescWithBoost = Locale.Lookup('LOC_KNM_QUESTS_CONTENT_WITH_BOOST', questDescWithBoost, boostTarget)
				end
			elseif questInfo.QuestType == 'QUEST_TRAIN_UNIT_TYPE' then
				param2Name = Locale.Lookup(GameInfo.Units[questData.PrimaryParameter].Name)
			elseif questInfo.QuestType == 'QUEST_ZONE_DISTRICT_TYPE' then
				param2Name = Locale.Lookup(GameInfo.Districts[questData.PrimaryParameter].Name)
			elseif questInfo.QuestType == 'QUEST_RECRUIT_GREAT_PERSON_CLASS' then
				param2Name = Locale.Lookup(GameInfo.GreatPersonClasses[questData.PrimaryParameter].Name)
			end

			kQuests = {
				Description = questsManager:GetActiveQuestDescription( localPlayerID, playerID, questData.Type),
				Name		= questsManager:GetActiveQuestName( localPlayerID, playerID, questData.Type),
				Type		= questInfo.QuestType,
				Callout		= questInfo.IconString or '',
				NameWithBoost = questNameWithBoost,
				DescriptionWithBoost = questDescWithBoost,
				BoostTarget = boostTarget,
				Param2 = questData.PrimaryParameter,
				Param2Name = param2Name,
			};
			break
		end
	else
		UI.DataError("City-States were unable to obtain the QuestManager.");
	end
	return kQuests;
end
-- ===========================================================================
function GetQuests(playerID)
	local qm = Game.GetQuestsManager()
	if qm and qm.GetActiveQuests then
		local ok, quest = pcall(GetExtendedQuest, playerID)
		if ok then return quest end
		print("[CCB-CQR] read-only quest", playerID, tostring(quest))
	end
	return GetBaseQuest(qm, Game.GetLocalPlayer(), playerID)
end
-- ===========================================================================
function CountCityStatesMatching(predicate)
	local count = 0
	for _, kCityState in ipairs(m_AllCityStates) do
		if predicate(kCityState) then
			count = count + 1
		end
	end
	return count
end
-- ===========================================================================
function UpdateBonusTypeFilterOptionLabels()
	for bonusType, row in pairs(m_BonusTypeFilterRows) do
		local n = CountCityStatesMatching(function(kCityState)
			return PassesFiltersExceptBonusType(kCityState) and kCityState.MinorCivBonusType == bonusType
		end)
		row.Label:SetText(Locale.Lookup(row.Name) .. " (" .. n .. ")")
	end
end
-- ===========================================================================
function UpdateQuestStatusFilterOptionLabels()
	local localPlayerID = Game.GetLocalPlayer()
	if localPlayerID == -1 then
		return
	end
	for statusKey, row in pairs(m_QuestStatusFilterRows) do
		local n = CountCityStatesMatching(function(kCityState)
			return PassesFiltersExceptQuestStatus(kCityState)
				and GetCityStateQuestStatus(localPlayerID, kCityState) == statusKey
		end)
		row.Label:SetText(Locale.Lookup(row.Loc) .. " (" .. n .. ")")
	end
end
-- ===========================================================================
function UpdateRelationFilterOptionLabels()
	for relKey, row in pairs(m_RelationFilterRows) do
		local n = CountCityStatesMatching(function(kCityState)
			return PassesFiltersExceptRelation(kCityState)
				and GetCityStateRelationStatus(kCityState) == relKey
		end)
		row.Label:SetText(Locale.Lookup(row.Loc) .. " (" .. n .. ")")
	end
end
-- ===========================================================================
function UpdateFilterOptionCounts()
	if m_AllCityStates == nil or #m_AllCityStates == 0 then
		return
	end
	UpdateBonusTypeFilterLabel()
	UpdateQuestStatusFilterLabel()
	UpdateRelationFilterLabel()
	UpdateBonusTypeFilterOptionLabels()
	UpdateQuestStatusFilterOptionLabels()
	UpdateRelationFilterOptionLabels()
	if m_BonusFilterPanelOpen then
		ResizeBonusFilterPanel()
	end
	if m_QuestStatusFilterPanelOpen then
		ResizeQuestStatusFilterPanel()
	end
	if m_RelationFilterPanelOpen then
		ResizeRelationFilterPanel()
	end
end
-- ===========================================================================
function PassesBonusTypeFilter(minorCivBonusType)
	local checked = m_FilterState.BonusTypeChecked
	local onCount = 0
	local total = 0
	for bonusType, isOn in pairs(checked) do
		total = total + 1
		if isOn then
			onCount = onCount + 1
		end
	end
	if total == 0 or onCount == 0 or onCount == total then
		return true
	end
	return checked[minorCivBonusType] == true
end
-- ===========================================================================
function UpdateBonusTypeFilterLabel()
	local onCount = 0
	local total = 0
	for _, isOn in pairs(m_FilterState.BonusTypeChecked) do
		total = total + 1
		if isOn then
			onCount = onCount + 1
		end
	end
	if total == 0 or onCount == 0 or onCount == total then
		Controls.BonusTypeFilterLabel:SetText(Locale.Lookup('LOC_KNM_QUESTS_FILTER_ALL_TYPES'))
	else
		local cityCount = CountCityStatesMatching(function(kCityState)
			return PassesFilters(kCityState)
		end)
		Controls.BonusTypeFilterLabel:SetText(Locale.Lookup('LOC_KNM_QUESTS_FILTER_BONUS_TYPES_COUNT', cityCount))
	end
end
-- ===========================================================================
function ResizeBonusFilterPanel()
	Controls.BonusTypeFilterStack:CalculateSize()
	local stackH = Controls.BonusTypeFilterStack:GetSizeY()
	local stackW = Controls.BonusTypeFilterStack:GetSizeX()
	local innerH = math.max(BONUS_FILTER_ROW_HEIGHT, stackH)
	local panelH = math.min(innerH + BONUS_FILTER_PANEL_PADDING, BONUS_FILTER_PANEL_MAX_HEIGHT)
	local panelW = math.max(BONUS_FILTER_PANEL_WIDTH, stackW + BONUS_FILTER_PANEL_PADDING)
	Controls.BonusTypeFilterPanel:SetSizeVal(panelW, panelH)
	Controls.BonusTypeFilterPanel:ReprocessAnchoring()
	Controls.BonusTypeFilterScroll:CalculateSize()
end
-- ===========================================================================
function GetFilterPanelOffsetY()
	return Controls.FilterBar:GetSizeY() + 2
end
-- ===========================================================================
function GetFilterPanelOffsetX(wrapControl)
	local offsetX = 0
	if Controls.FilterStack then
		offsetX = offsetX + Controls.FilterStack:GetOffsetX()
	end
	if wrapControl == Controls.QuestStatusFilterWrap then
		offsetX = offsetX + Controls.BonusTypeFilterWrap:GetOffsetX() + Controls.BonusTypeFilterWrap:GetSizeX() + FILTER_STACK_PADDING
	end
	if wrapControl == Controls.RelationFilterWrap then
		offsetX = offsetX + Controls.BonusTypeFilterWrap:GetOffsetX() + Controls.BonusTypeFilterWrap:GetSizeX() + FILTER_STACK_PADDING
		offsetX = offsetX + Controls.QuestStatusFilterWrap:GetOffsetX() + Controls.QuestStatusFilterWrap:GetSizeX() + FILTER_STACK_PADDING
	end
	if wrapControl ~= Controls.QuestStatusFilterWrap and wrapControl ~= Controls.RelationFilterWrap then
		offsetX = offsetX + wrapControl:GetOffsetX()
	end
	return offsetX
end
-- ===========================================================================
function LayoutBonusFilterPanel()
	if Controls.BonusTypeFilterPanel:GetParent() ~= Controls.MainContent then
		Controls.BonusTypeFilterPanel:ChangeParent(Controls.MainContent)
	end
	Controls.BonusTypeFilterPanel:SetOffsetVal(GetFilterPanelOffsetX(Controls.BonusTypeFilterWrap), GetFilterPanelOffsetY())
	Controls.BonusTypeFilterPanel:ReprocessAnchoring()
end
-- ===========================================================================
function LayoutFilterPanelsDismiss()
	if Controls.BonusTypeFilterDismiss:GetParent() ~= Controls.MainContent then
		Controls.BonusTypeFilterDismiss:ChangeParent(Controls.MainContent)
	end
	Controls.BonusTypeFilterDismiss:SetOffsetVal(0, 0)
	Controls.BonusTypeFilterDismiss:SetSizeVal(Controls.MainContent:GetSizeX(), Controls.MainContent:GetSizeY())
	Controls.BonusTypeFilterDismiss:ReprocessAnchoring()
end
-- ===========================================================================
function RaiseFilterChrome()
	if not Controls.BonusTypeFilterDismiss:IsHidden() then
		Controls.BonusTypeFilterDismiss:SetToFront()
	end
	if m_BonusFilterPanelOpen then
		Controls.BonusTypeFilterPanel:SetToFront()
	end
	if m_QuestStatusFilterPanelOpen then
		Controls.QuestStatusFilterPanel:SetToFront()
	end
	if m_RelationFilterPanelOpen then
		Controls.RelationFilterPanel:SetToFront()
	end
	Controls.FilterBar:SetToFront()
end
-- ===========================================================================
function CloseAllFilterPanels()
	local closed = false
	if m_BonusFilterPanelOpen then
		m_BonusFilterPanelOpen = false
		Controls.BonusTypeFilterPanel:SetHide(true)
		closed = true
	end
	if m_QuestStatusFilterPanelOpen then
		m_QuestStatusFilterPanelOpen = false
		Controls.QuestStatusFilterPanel:SetHide(true)
		closed = true
	end
	if m_RelationFilterPanelOpen then
		m_RelationFilterPanelOpen = false
		Controls.RelationFilterPanel:SetHide(true)
		closed = true
	end
	if closed then
		Controls.BonusTypeFilterDismiss:SetHide(true)
	end
	return closed
end
-- ===========================================================================
function OpenBonusFilterPanel()
	if m_BonusFilterPanelOpen then
		return
	end
	CloseAllFilterPanels()
	m_BonusFilterPanelOpen = true
	UpdateFilterOptionCounts()
	LayoutBonusFilterPanel()
	LayoutFilterPanelsDismiss()
	Controls.BonusTypeFilterDismiss:SetHide(false)
	Controls.BonusTypeFilterPanel:SetHide(false)
	RaiseFilterChrome()
end
-- ===========================================================================
function ToggleBonusFilterPanel()
	if m_BonusFilterPanelOpen then
		CloseAllFilterPanels()
	else
		OpenBonusFilterPanel()
	end
end
-- ===========================================================================
function InitBonusTypeFilterControls()
	m_FilterState.BonusTypeChecked = {}
	m_BonusTypeFilterRows = {}
	bonusTypeFilterIM:ResetInstances()

	for row in GameInfo.MinorCivBonuses() do
		m_FilterState.BonusTypeChecked[row.MinorCivBonusType] = true
		local inst = bonusTypeFilterIM:GetInstance()
		inst.Root:SetSizeVal(BONUS_FILTER_ROW_INNER_W, BONUS_FILTER_ROW_HEIGHT)
		-- inst.Label:SetWrapWidth(BONUS_FILTER_ROW_INNER_W - 24)
		inst.Check:SetCheck(true)
		-- inst.Check:GetButton():SetWrapWidth(BONUS_FILTER_ROW_INNER_W - 24)

		local bonusType = row.MinorCivBonusType
		m_BonusTypeFilterRows[bonusType] = {
			Label = inst.Check:GetTextButton(),
			Name = row.Name,
		}
		inst.Check:RegisterCheckHandler(function(isOn)
			m_FilterState.BonusTypeChecked[bonusType] = isOn
			UpdateBonusTypeFilterLabel()
			RefreshListOnly()
		end)
	end

	ResizeBonusFilterPanel()
	UpdateBonusTypeFilterLabel()

	Controls.BonusTypeFilterButton:RegisterCallback(Mouse.eLClick, ToggleBonusFilterPanel)
	Controls.BonusTypeFilterPanel:SetHide(true)
	LayoutBonusFilterPanel()
end
-- ===========================================================================
function UpdateQuestStatusFilterLabel()
	local onCount = 0
	local total = 0
	for _, isOn in pairs(m_FilterState.QuestStatusChecked) do
		total = total + 1
		if isOn then
			onCount = onCount + 1
		end
	end
	if total == 0 or onCount == 0 or onCount == total then
		Controls.QuestStatusFilterLabel:SetText(Locale.Lookup('LOC_KNM_QUESTS_FILTER_ALL_STATUS'))
	else
		local cityCount = CountCityStatesMatching(function(kCityState)
			return PassesFilters(kCityState)
		end)
		Controls.QuestStatusFilterLabel:SetText(Locale.Lookup('LOC_KNM_QUESTS_FILTER_STATUS_COUNT', cityCount))
	end
end
-- ===========================================================================
function ResizeQuestStatusFilterPanel()
	Controls.QuestStatusFilterStack:CalculateSize()
	local stackH = Controls.QuestStatusFilterStack:GetSizeY()
	local stackW = Controls.QuestStatusFilterStack:GetSizeX()
	local innerH = math.max(BONUS_FILTER_ROW_HEIGHT, stackH)
	local panelH = math.min(innerH + BONUS_FILTER_PANEL_PADDING, BONUS_FILTER_PANEL_MAX_HEIGHT)
	local panelW = math.max(BONUS_FILTER_PANEL_WIDTH, stackW + BONUS_FILTER_PANEL_PADDING)
	Controls.QuestStatusFilterPanel:SetSizeVal(panelW, panelH)
	Controls.QuestStatusFilterPanel:ReprocessAnchoring()
	Controls.QuestStatusFilterScroll:CalculateSize()
end
-- ===========================================================================
function LayoutQuestStatusFilterPanel()
	if Controls.QuestStatusFilterPanel:GetParent() ~= Controls.MainContent then
		Controls.QuestStatusFilterPanel:ChangeParent(Controls.MainContent)
	end
	Controls.QuestStatusFilterPanel:SetOffsetVal(GetFilterPanelOffsetX(Controls.QuestStatusFilterWrap), GetFilterPanelOffsetY())
	Controls.QuestStatusFilterPanel:ReprocessAnchoring()
end
-- ===========================================================================
function UpdateRelationFilterLabel()
	local onCount = 0
	local total = 0
	for _, isOn in pairs(m_FilterState.RelationChecked) do
		total = total + 1
		if isOn then
			onCount = onCount + 1
		end
	end
	if total == 0 or onCount == 0 or onCount == total then
		Controls.RelationFilterLabel:SetText(Locale.Lookup('LOC_KNM_QUESTS_FILTER_ALL_RELATIONS'))
	else
		local cityCount = CountCityStatesMatching(function(kCityState)
			return PassesFilters(kCityState)
		end)
		Controls.RelationFilterLabel:SetText(Locale.Lookup('LOC_KNM_QUESTS_FILTER_RELATIONS_COUNT', cityCount))
	end
end
-- ===========================================================================
function ResizeRelationFilterPanel()
	Controls.RelationFilterStack:CalculateSize()
	local stackH = Controls.RelationFilterStack:GetSizeY()
	local stackW = Controls.RelationFilterStack:GetSizeX()
	local innerH = math.max(BONUS_FILTER_ROW_HEIGHT, stackH)
	local panelH = math.min(innerH + BONUS_FILTER_PANEL_PADDING, BONUS_FILTER_PANEL_MAX_HEIGHT)
	local panelW = math.max(BONUS_FILTER_PANEL_WIDTH, stackW + BONUS_FILTER_PANEL_PADDING)
	Controls.RelationFilterPanel:SetSizeVal(panelW, panelH)
	Controls.RelationFilterPanel:ReprocessAnchoring()
	Controls.RelationFilterScroll:CalculateSize()
end
-- ===========================================================================
function LayoutRelationFilterPanel()
	if Controls.RelationFilterPanel:GetParent() ~= Controls.MainContent then
		Controls.RelationFilterPanel:ChangeParent(Controls.MainContent)
	end
	Controls.RelationFilterPanel:SetOffsetVal(GetFilterPanelOffsetX(Controls.RelationFilterWrap), GetFilterPanelOffsetY())
	Controls.RelationFilterPanel:ReprocessAnchoring()
end
-- ===========================================================================
function OpenRelationFilterPanel()
	if m_RelationFilterPanelOpen then
		return
	end
	CloseAllFilterPanels()
	m_RelationFilterPanelOpen = true
	UpdateFilterOptionCounts()
	LayoutRelationFilterPanel()
	LayoutFilterPanelsDismiss()
	Controls.BonusTypeFilterDismiss:SetHide(false)
	Controls.RelationFilterPanel:SetHide(false)
	RaiseFilterChrome()
end
-- ===========================================================================
function ToggleRelationFilterPanel()
	if m_RelationFilterPanelOpen then
		CloseAllFilterPanels()
	else
		OpenRelationFilterPanel()
	end
end
-- ===========================================================================
function InitRelationFilterControls()
	m_FilterState.RelationChecked = {}
	m_RelationFilterRows = {}
	relationFilterIM:ResetInstances()

	for _, opt in ipairs(RELATION_FILTER_OPTIONS) do
		m_FilterState.RelationChecked[opt.Key] = true

		local inst = relationFilterIM:GetInstance()
		inst.Root:SetSizeVal(BONUS_FILTER_ROW_INNER_W, BONUS_FILTER_ROW_HEIGHT)
		-- inst.Label:SetWrapWidth(BONUS_FILTER_ROW_INNER_W - 24)
		inst.Check:SetCheck(true)

		m_RelationFilterRows[opt.Key] = {
			Label = inst.Check:GetTextButton(),
			Loc = opt.Loc,
		}

		inst.Check:RegisterCheckHandler(function(isOn)
			m_FilterState.RelationChecked[opt.Key] = isOn
			UpdateRelationFilterLabel()
			RefreshListOnly()
		end)
	end

	ResizeRelationFilterPanel()
	UpdateRelationFilterLabel()

	Controls.RelationFilterButton:RegisterCallback(Mouse.eLClick, ToggleRelationFilterPanel)
	Controls.RelationFilterPanel:SetHide(true)
	LayoutRelationFilterPanel()
end
-- ===========================================================================
function OpenQuestStatusFilterPanel()
	if m_QuestStatusFilterPanelOpen then
		return
	end
	CloseAllFilterPanels()
	m_QuestStatusFilterPanelOpen = true
	UpdateFilterOptionCounts()
	LayoutQuestStatusFilterPanel()
	LayoutFilterPanelsDismiss()
	Controls.BonusTypeFilterDismiss:SetHide(false)
	Controls.QuestStatusFilterPanel:SetHide(false)
	RaiseFilterChrome()
end
-- ===========================================================================
function ToggleQuestStatusFilterPanel()
	if m_QuestStatusFilterPanelOpen then
		CloseAllFilterPanels()
	else
		OpenQuestStatusFilterPanel()
	end
end
-- ===========================================================================
function InitQuestStatusFilterControls()
	m_FilterState.QuestStatusChecked = {}
	m_QuestStatusFilterRows = {}
	questStatusFilterIM:ResetInstances()

	for _, opt in ipairs(QUEST_STATUS_OPTIONS) do
		m_FilterState.QuestStatusChecked[opt.Key] = true
		local inst = questStatusFilterIM:GetInstance()
		inst.Root:SetSizeVal(BONUS_FILTER_ROW_INNER_W, BONUS_FILTER_ROW_HEIGHT)
		-- inst.Label:SetWrapWidth(BONUS_FILTER_ROW_INNER_W - 24)
		inst.Check:SetCheck(true)
		local statusKey = opt.Key
		m_QuestStatusFilterRows[statusKey] = {
			Label = inst.Check:GetTextButton(),
			Loc = opt.Loc,
		}
		inst.Check:RegisterCheckHandler(function(isOn)
			m_FilterState.QuestStatusChecked[statusKey] = isOn
			UpdateQuestStatusFilterLabel()
			RefreshListOnly()
		end)
	end

	ResizeQuestStatusFilterPanel()
	UpdateQuestStatusFilterLabel()

	Controls.QuestStatusFilterButton:RegisterCallback(Mouse.eLClick, ToggleQuestStatusFilterPanel)
	Controls.QuestStatusFilterPanel:SetHide(true)
	LayoutQuestStatusFilterPanel()
end
-- ===========================================================================
function InitFilterControls()
	InitBonusTypeFilterControls()
	InitQuestStatusFilterControls()
	InitRelationFilterControls()

	Controls.BonusTypeFilterDismiss:RegisterCallback(Mouse.eLClick, CloseAllFilterPanels)
	Controls.BonusTypeFilterDismiss:SetHide(true)
	LayoutFilterPanelsDismiss()
end
-- ===========================================================================
function OnInit(isReload)
    if isReload and not ContextPtr:IsHidden() then
        Open();
    end
end
-- ===========================================================================
function OnInputHandler(pInputStruct:table)
	if ContextPtr:IsHidden() then
		return false
	end
	if pInputStruct:GetMessageType() == KeyEvents.KeyUp then
		local key = pInputStruct:GetKey()
		if key == Keys.VK_ESCAPE then
			CloseChoosePanelOrMainPanel()
			return true
		end
		if m_SelectedCityStateID ~= nil then
			if key == Keys.VK_UP then
				SelectAdjacentCityState(-1)
				return true
			elseif key == Keys.VK_DOWN then
				SelectAdjacentCityState(1)
				return true
			elseif key == Keys.VK_PRIOR then
				SelectAdjacentCityState(-GetListKeyboardPageStep())
				return true
			elseif key == Keys.VK_NEXT then
				SelectAdjacentCityState(GetListKeyboardPageStep())
				return true
			end
		end
	end
	return true
end
-- ===========================================================================
-- 2026-12-19 CCB。界面热重载会销毁旧上下文，卸载时成对解除所有订阅。
local subscriptions = {}
local function Listen(event, callback)
	event.Add(callback)
	table.insert(subscriptions, {event = event, callback = callback})
end

function OnShutdown()
	for _, sub in ipairs(subscriptions) do
		sub.event.Remove(sub.callback)
	end
	subscriptions = {}
end
-- ===========================================================================
function OnTogglePanel()
	if UIManager:IsInPopupQueue(ContextPtr) and not ContextPtr:IsHidden() then
		Close()
		return
	end
	-- LuaEvents 经由独立按钮上下文分发，保留打开失败时的文件名和行号。
	local ok, err = pcall(Open)
	if not ok then print("[CCB-CQR] open failed", tostring(err)) end
end
-- ===========================================================================
function ToRefresh(playerID:number, cityID:number)
	if not Game or not ContextPtr then return end
	local localPlayerID = Game.GetLocalPlayer();
	if localPlayerID == -1 then
		return;
	end
	if not ContextPtr:IsHidden() then
		Refresh();
	end
end
-- ===========================================================================
function OnLocalPlayerTurnBegin()
	m_isLocalPlayerTurn = true;
	ToRefresh()
end
-- ===========================================================================
function OnLocalPlayerTurnEnd()
	m_isLocalPlayerTurn = false;
	ToRefresh()
end
-- ===========================================================================
function OnDiplomacyMeet(player1ID, player2ID)
	local localPlayerID = Game.GetLocalPlayer()
	if localPlayerID == -1 then
		return
	end
	if player1ID ~= localPlayerID and player2ID ~= localPlayerID then
		return
	end
	local otherID = player1ID == localPlayerID and player2ID or player1ID
	if Players[otherID] == nil or not Players[otherID]:IsMinor() then
		return
	end
	m_MeetIndicators[otherID] = 1
	RefreshListOnly()
	LuaEvents.CQR_UpdateLaunchIndicator(true)
end
-- ===========================================================================
function Initialize()
	ContextPtr:SetUpdate(PollQuestReply)
    ContextPtr:SetInitHandler(OnInit);
    ContextPtr:SetInputHandler(OnInputHandler, true);
    ContextPtr:SetShutdown(OnShutdown);

	Listen(LuaEvents.ChoosableQuestsButton_TogglePopup, OnTogglePanel)
	Listen(LuaEvents.ChoosableQuests_Opened, Open)
	Listen(LuaEvents.DiplomacyActionView_HideIngameUI, Close)
	Listen(LuaEvents.EndGameMenu_Shown, Close)
	Listen(LuaEvents.FullscreenMap_Shown, Close)
	Listen(LuaEvents.NaturalWonderPopup_Shown, Close)
	Listen(LuaEvents.ProjectBuiltPopup_Shown, Close)
	Listen(LuaEvents.Tutorial_ToggleInGameOptionsMenu, Close)
	Listen(LuaEvents.WonderBuiltPopup_Shown, Close)
	Listen(LuaEvents.NaturalDisasterPopup_Shown, Close)
	Listen(LuaEvents.RockBandMoviePopup_Shown, Close)
	Listen(LuaEvents.CivicsTree_OpenCivicsTree, Close)
	Listen(LuaEvents.Government_OpenGovernment, Close)
	Listen(LuaEvents.GovernorPanel_Opened, Close)
	Listen(LuaEvents.GreatPeople_OpenGreatPeople, Close)
	Listen(LuaEvents.GreatWorks_OpenGreatWorks, Close)
	Listen(LuaEvents.HistoricMoments_Opened, Close)
	Listen(LuaEvents.Religion_OpenReligion, Close)
	Listen(LuaEvents.PantheonChooser_OpenReligion, Close)
	Listen(LuaEvents.TechTree_OpenTechTree, Close)
	Listen(LuaEvents.ClimateScreen_Opened, Close)

    m_TopPanelConsideredHeight = Controls.Vignette:GetSizeY() - TOP_PANEL_OFFSET;

	Listen(Events.DiplomacyMeet, OnDiplomacyMeet)
	Listen(Events.CityLiberated, ToRefresh)
	Listen(Events.DiplomacyDeclareWar, ToRefresh)
	Listen(Events.DiplomacyMakePeace, ToRefresh)
	Listen(Events.InfluenceChanged, ToRefresh)
	Listen(Events.InfluenceGiven, ToRefresh)
	Listen(Events.QuestChanged, ToRefresh)
	Listen(Events.LocalPlayerTurnBegin, OnLocalPlayerTurnBegin)
	Listen(Events.LocalPlayerTurnEnd, OnLocalPlayerTurnEnd)
	Listen(Events.LocalPlayerChanged, Close)

	Controls.ModalScreenClose:RegisterCallback(Mouse.eLClick, Close);
	-- Controls.ScreenConsumer:RegisterCallback(Mouse.eLClick, Close);
	Controls.ScreenConsumer:RegisterCallback(Mouse.eRClick, CloseChoosePanelOrMainPanel);
	Controls.ConfirmButton:RegisterCallback(Mouse.eLClick, OnConfirmButton)
	-- Controls.ContinueButton:RegisterCallback(Mouse.eLClick, OnContinueButton)

	InitFilterControls()
	ShowDetailEmptyState()
	-- Controls.ScreenConsumer:RegisterCallback( Mouse.eRClick, Close )

	for i = CQR.GetSetting('CQR_CHOICE_COUNT', 3) + 1, CQR.GetSetting('CQR_CHOICE_COUNT_SUZERAIN', 4) do
		if ROMAN_NUMERALS[i] ~= nil then
			ROMAN_NUMERALS[i] = ROMAN_NUMERALS[i] .. ' ' .. Locale.Lookup('LOC_KNM_QUESTS_SUZERAIN_EXTRA')
		end
	end
end

Initialize();
