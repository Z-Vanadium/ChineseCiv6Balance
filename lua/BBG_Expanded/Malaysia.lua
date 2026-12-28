-----------------------------------------------
-- MALAYSIA FUNCTIONS
-----------------------------------------------
-----------------------------------------------
-- UTILITIES
-----------------------------------------------

local function C15_ValidTrait(sTrait) -- Chrisy
    local tValid = {}
    for k, v in ipairs(PlayerManager.GetWasEverAliveIDs()) do
        local leaderType = PlayerConfigurations[v]:GetLeaderTypeName()
        for trait in GameInfo.LeaderTraits() do
            if trait.LeaderType == leaderType and trait.TraitType == sTrait then 
                tValid[v] = true 
            end;
        end
        if not tValid[v] then
            local civType = PlayerConfigurations[v]:GetCivilizationTypeName()
            for trait in GameInfo.CivilizationTraits() do
                if trait.CivilizationType == civType and trait.TraitType == sTrait then 
                    tValid[v] = true 
                end;
            end
        end
    end
    return tValid
end

-----------------------------------------------
-- CONSTANTS
-----------------------------------------------

	local sTrait = "TRAIT_CIVILIZATION_CVS_MALAYSIA_UA"
	local tTraitPlayers = C15_ValidTrait(sTrait)

-----------------------------------------------
-- FUNCTION CPG_Malaysia_QuestEnvoy
-- Authors: ChimpanG
-----------------------------------------------

-- QuestChanged also fires for changes such as renegotiation. Use the
-- completion notification, as in scripts/ccb_cs_quests.lua.
local function CPG_Malaysia_QuestEnvoy(playerID, notificationID)
    if not tTraitPlayers[playerID] then return end
    local notice = NotificationManager.Find(playerID, notificationID)
    local completed = GameInfo.Notifications.NOTIFICATION_CITYSTATE_QUEST_COMPLETED
    if not notice or not completed or notice:GetType() ~= completed.Hash then return end
    local cityStateID, majorID = notice:GetTarget()
    local player, cityState = Players[playerID], Players[cityStateID]
    if majorID ~= playerID or not player or not cityState or cityState:IsMajor() then return end

    local key = "CCB_MALAYSIA_QUEST_" .. tostring(cityStateID)
    local stamp = tostring(Game.GetCurrentGameTurn()) .. "_" .. tostring(notificationID)
    if player:GetProperty(key) == stamp then return end
    player:SetProperty(key, stamp)
    local suzerainID = cityState:GetInfluence():GetSuzerain()
    if suzerainID and suzerainID >= 0 and suzerainID ~= playerID then
        player:GetInfluence():GiveFreeTokenToPlayer(cityStateID)
    end
end

Events.NotificationAdded.Add(CPG_Malaysia_QuestEnvoy)
