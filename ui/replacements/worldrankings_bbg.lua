-- Copyright 2018, Firaxis Games

-- ===========================================================================
-- Includes
-- ===========================================================================



if Modding.IsModActive("4873eb62-8ccc-4574-b784-dda455e74e68") == true then
	include("WorldRankings_Expansion2")
	print("WorldRankings for BBG XP2")
	else
	include("WorldRankings");
	print("WorldRankings for BBG")	
end



-- ===========================================================================
-- Constants
-- ===========================================================================
local PADDING_GENERIC_ITEM_BG:number = 25;
local SIZE_GENERIC_ITEM_MIN_Y:number = 54;
local DATA_FIELD_SELECTION:string = "Selection";
local PADDING_TAB_BUTTON_TEXT:number = 27;
local PADDING_VICTORY_LABEL_UNDERLINE:number = 90;
local SIZE_VICTORY_ICON_SMALL:number = 64;
local DATA_FIELD_OVERALL_PLAYERS_IM:string = "OverallPlayersIM";
local TEAM_RIBBON_PREFIX:string = "ICON_TEAM_RIBBON_";
local TEAM_RIBBON_SIZE_TOP_TEAM:number = 53;
local TEAM_RIBBON_SIZE:number = 44;
local TEAM_ICON_PREFIX:string = "Team";
local TEAM_ICON_SIZE_TOP_TEAM:number = 38;
local TEAM_ICON_SIZE:number = 28;
local SIZE_OVERALL_TOP_PLAYER_ICON:number = 48;
local SIZE_OVERALL_PLAYER_ICON:number = 36;
local SIZE_OVERALL_BG_HEIGHT:number = 100;
local SIZE_OVERALL_INSTANCE:number = 40;



-- ===========================================================================
-- Cached Functions
-- ===========================================================================
BASE_PopulateTabs = PopulateTabs;
BASE_PopulateOverallInstance = PopulateOverallInstance;
BASE_AddTab = AddTab;

-- Count land once per view. Use the same alive-major ownership rule as
-- Check_DominationVictory in gameplay, including unowned land in the divisor.
local function CountLand()
	local totals = { land = 0, players = {}, teams = {} };
	for i = 0, Map.GetPlotCount() - 1 do
		local plot = Map.GetPlotByIndex(i);
		if not plot:IsWater() then
			totals.land = totals.land + 1;
			local owner = plot:GetOwner();
			if owner and owner >= 0 then
				totals.players[owner] = (totals.players[owner] or 0) + 1;
			end
		end
	end
	for _, id in ipairs(PlayerManager.GetAliveMajorIDs()) do
		local team = Players[id]:GetTeam();
		totals.teams[team] = (totals.teams[team] or 0) + (totals.players[id] or 0);
	end
	return totals;
end

local overallLand;
g_victoryData.VICTORY_TRADITIONAL_DOMINATION = {
	GetText = function(p)
		local counts = overallLand or CountLand();
		local owned = p:IsAlive() and counts.players[p:GetID()] or 0;
		return Locale.Lookup("LOC_WORLD_RANKINGS_TRADITIONAL_DOMINATION_TT")
			.. "[NEWLINE]" .. tostring(owned) .. " / " .. tostring(counts.land);
	end,
	GetScore = function(p)
		if not p:IsAlive() then return 0; end
		-- The base overview averages its per-player tiebreak scores. Return
		-- the same team total for each member, keeping individual tooltips.
		local counts = overallLand or CountLand();
		return counts.teams[p:GetTeam()] or 0;
	end
};

function PopulateOverallInstance(instance:table, victoryType:string, typeText:string)
	if victoryType ~= "VICTORY_TRADITIONAL_DOMINATION" then
		return BASE_PopulateOverallInstance(instance, victoryType, typeText);
	end
	overallLand = CountLand();
	BASE_PopulateOverallInstance(instance, victoryType, "DOMINATION");
	overallLand = nil;
end

function PopulateTabs()

	-- Clean up previous data
	m_ExtraTabs = {};
	m_TotalTabSize = 0;
	m_MaxExtraTabSize = 0;
	g_ExtraTabsIM:ResetInstances();
	g_TabSupportIM:ResetInstances();
	
	-- Deselect previously selected tab
	if g_TabSupport then
		g_TabSupport.SelectTab(nil);
		DeselectPreviousTab();
		DeselectExtraTabs();
	end

	-- Create TabSupport object
	g_TabSupport = CreateTabs(Controls.TabContainer, 42, 44, UI.GetColorValueFromHexLiteral(0xFF331D05));

	local defaultTab = AddTab(TAB_OVERALL, ViewOverall);

	-- Add default victory types in a pre-determined order
	if(GameConfiguration.IsAnyMultiplayer() or Game.IsVictoryEnabled("VICTORY_SCORE")) then
		AddTab(TAB_SCORE, ViewScore);
	end
	if(Game.IsVictoryEnabled("VICTORY_TECHNOLOGY")) then
		AddTab(TAB_SCIENCE, ViewScience);
	end
	if(Game.IsVictoryEnabled("VICTORY_CULTURE")) then
		g_CultureInst = AddTab(TAB_CULTURE, ViewCulture);
	end
	if(Game.IsVictoryEnabled("VICTORY_CONQUEST")) then
		AddTab(TAB_DOMINATION, ViewDomination);
	end
	if(Game.IsVictoryEnabled("VICTORY_RELIGIOUS")) then
		AddTab(TAB_RELIGION, ViewReligion);
	end

	-- Add custom (modded) victory types
	for row in GameInfo.Victories() do
   	local victoryType:string = row.VictoryType;
		if IsCustomVictoryType(victoryType) and Game.IsVictoryEnabled(victoryType) then
            if (victoryType == "VICTORY_DIPLOMATIC") then
                AddTab(Locale.Lookup("LOC_TOOLTIP_DIPLOMACY_CONGRESS_BUTTON"), function() ViewDiplomatic(victoryType); end);
            elseif (victoryType == "VICTORY_TRADITIONAL_DOMINATION") then
				AddTab(Locale.Lookup("LOC_TOOLTIP_TRADITIONAL_DOMINATION_BUTTON"), function() ViewTraditionalDomination(victoryType); end);
			else
                AddTab(Locale.Lookup(row.Name), function() ViewGeneric(victoryType); end);
            end
		end
	end

	-- The base script and Expansion 2 keep different width variables.
	-- Measure the actual overflow buttons instead of hiding them unconditionally.
	Controls.ExpandExtraTabs:SetHide(#m_ExtraTabs == 0);
	local widest = 0;
	for _, tabInst in ipairs(m_ExtraTabs) do
		widest = math.max(widest, tabInst.Button:GetSizeX());
	end
	for _, tabInst in ipairs(m_ExtraTabs) do
		tabInst.Button:SetSizeX(widest);
	end

	g_TabSupport.SelectTab(defaultTab);
	g_TabSupport.CenterAlignTabs(0, 450, 32);
end

function AddTab(label:string, onClickCallback:ifunction)

	local tabInst:table = g_TabSupportIM:GetInstance();
	tabInst.Button[DATA_FIELD_SELECTION] = tabInst.Selection;

	tabInst.Button:SetText(label);
	local textControl = tabInst.Button:GetTextControl();
	textControl:SetHide(false);

	local textSize:number = textControl:GetSizeX();
	tabInst.Button:SetSizeX(textSize + PADDING_TAB_BUTTON_TEXT);
	tabInst.Button:RegisterCallback(Mouse.eMouseEnter,	function() UI.PlaySound("Main_Menu_Mouse_Over"); end);
	tabInst.Selection:SetSizeX(textSize + PADDING_TAB_BUTTON_TEXT + 4);

	m_TotalTabSize = m_TotalTabSize + tabInst.Button:GetSizeX();
	if m_TotalTabSize > (Controls.TabContainer:GetSizeX() * 2) then
		g_TabSupportIM:ReleaseInstance(tabInst);
		AddExtraTab(label, onClickCallback);
	else
		g_TabSupport.AddTab(tabInst.Button, OnTabClicked(tabInst, onClickCallback));
	end

	return tabInst.Button;
end

function ViewTraditionalDomination(victoryType:string)
	ResetState(function() ViewTraditionalDomination(victoryType); end);
	Controls.GenericView:SetHide(false);

	ChangeActiveHeader("GENERIC", m_GenericHeaderIM, Controls.GenericViewHeader);

	local victoryInfo:table = GameInfo.Victories[victoryType];
	local str:string = ""
	str = Locale.Lookup(victoryInfo.Description)..Locale.Lookup("LOC_WORLD_RANKINGS_TRADITIONAL_DOMINATION_DESC_LAST").."[COLOR_RED] "..tostring(GameConfiguration.GetValue("TRADITIONAL_DOMINATION_LEVEL")).." %[ENDCOLOR]"

    PopulateGenericHeader(RealizeGenericStackSize, victoryInfo.Name, nil, str, "ICON_VICTORY_DOMINATION");


	local genericData:table = GatherGenericData();

	g_GenericIM:ResetInstances();
	g_GenericTeamIM:ResetInstances();

	local ourData:table = {};
	local counts = CountLand();

	for i, teamData in ipairs(genericData) do
		local ourTeamData:table = {};

		ourTeamData.teamData = teamData;
		ourTeamData.score = counts.teams[teamData.TeamID] or 0;

		table.insert(ourData, ourTeamData);
	end

	table.sort(ourData, function(a, b)
		return a.score > b.score;
	end);

	for i, theData in ipairs(ourData) do
		if #theData.teamData.PlayerData > 1 then
			PopulateTradDomTeamInstance(g_GenericTeamIM:GetInstance(), theData.teamData, victoryType, counts);
		else
			local uiGenericInstance:table = g_GenericIM:GetInstance();
			local pPlayer:table = Players[theData.teamData.PlayerData[1].PlayerID];
			if pPlayer ~= nil then
				local pStats:table = pPlayer:GetStats();
				if pStats == nil then
					UI.DataError("Stats not found for PlayerID:" .. theData.teamData.PlayerData[1].PlayerID .. "! WorldRankings XP2");
					return;
				end
				uiGenericInstance.ButtonBG:SetToolTipString(Locale.Lookup("LOC_WORLD_RANKINGS_TRADITIONAL_DOMINATION_TT").."[NEWLINE]"..tostring(counts.players[pPlayer:GetID()] or 0).." / "..tostring(counts.land));
			end
			PopulateTradDomInstance(uiGenericInstance, theData.teamData.PlayerData[1], victoryType, true, counts);
		end
	end

	RealizeGenericStackSize();
end

function PopulateTradDomTeamInstance(instance:table, teamData:table, victoryType:string, counts)
	PopulateTeamInstanceShared(instance, teamData.TeamID);

	-- Add team members to player stack
	if instance.PlayerStackIM == nil then
		instance.PlayerStackIM = InstanceManager:new("GenericInstance", "ButtonBG", instance.PlayerInstanceStack);
	end

	instance.PlayerStackIM:ResetInstances();

	for i, playerData in ipairs(teamData.PlayerData) do
		PopulateTradDomInstance(instance.PlayerStackIM:GetInstance(), playerData, victoryType, true, counts);
	end

	local requirementSetID:number = Game.GetVictoryRequirements(teamData.TeamID, victoryType);
	if requirementSetID ~= nil and requirementSetID ~= -1 then
		local detailsText:string = tostring(Check_Progress_DominationVictory(teamData.TeamID, nil, counts));
		local innerRequirements:table = GameEffects.GetRequirementSetInnerRequirements(requirementSetID);
	
		for _, requirementID in ipairs(innerRequirements or {}) do

			if detailsText ~= "" then
				detailsText = detailsText .. "[NEWLINE]";
			end

			local requirementKey:string = GameEffects.GetRequirementTextKey(requirementID, "VictoryProgress");
			local requirementText:string = GameEffects.GetRequirementText(requirementID, requirementKey);

			if requirementText ~= nil then
				detailsText = detailsText .. requirementText;
			else
				local requirementState:string = GameEffects.GetRequirementState(requirementID);
				local requirementDetails:table = GameEffects.GetRequirementDefinition(requirementID);
				if requirementState == "Met" or requirementState == "AlwaysMet" then
					detailsText = detailsText .. "[ICON_CheckmarkBlue] ";
				else
					detailsText = detailsText .. "[ICON_Bolt]";
				end
				detailsText = detailsText .. requirementDetails.ID;
			end
		end
		instance.Details:SetText(detailsText);
	else
		instance.Details:LocalizeAndSetText("LOC_OPTIONS_DISABLED");
	end

	local itemSize:number = instance.Details:GetSizeY() + PADDING_GENERIC_ITEM_BG;
	if itemSize < SIZE_GENERIC_ITEM_MIN_Y then
		itemSize = SIZE_GENERIC_ITEM_MIN_Y;
	end
	
	instance.ButtonFrame:SetSizeY(itemSize);
end

function PopulateTradDomInstance(instance:table, playerData:table, victoryType:string, showTeamDetails:boolean, counts )
	PopulatePlayerInstanceShared(instance, playerData.PlayerID);
	
	if showTeamDetails then
		local requirementSetID:number = Game.GetVictoryRequirements(Players[playerData.PlayerID]:GetTeam(), victoryType);
		if requirementSetID ~= nil and requirementSetID ~= -1 then

			local detailsText:string = tostring(Check_Progress_DominationVictory(Players[playerData.PlayerID]:GetTeam(), playerData.PlayerID, counts));
			local innerRequirements:table = GameEffects.GetRequirementSetInnerRequirements(requirementSetID);
	
			if innerRequirements ~= nil then
				for _, requirementID in ipairs(innerRequirements) do

					if detailsText ~= "" then
						detailsText = detailsText .. " ";
					end
					local requirementKey:string = GameEffects.GetRequirementTextKey(requirementID, "VictoryProgress");
					local requirementText:string = GameEffects.GetRequirementText(requirementID, requirementKey);
					if requirementText ~= nil then
						detailsText = detailsText .. requirementText;
						local civIconClass = CivilizationIcon:AttachInstance(instance.CivilizationIcon or instance);
						civIconClass:SetLeaderTooltip(playerData.PlayerID, detailsText, requirementText);
					end
				end
			end
			instance.Details:SetText(detailsText);
		else
			instance.Details:LocalizeAndSetText("LOC_OPTIONS_DISABLED");
		end
	else
		instance.Details:SetText("");
	end

	local itemSize:number = instance.Details:GetSizeY() + PADDING_GENERIC_ITEM_BG;
	if itemSize < SIZE_GENERIC_ITEM_MIN_Y then
		itemSize = SIZE_GENERIC_ITEM_MIN_Y;
	end
	
	instance.ButtonBG:SetSizeY(itemSize);
end



function GetAliveMajorTeamIDs()
	local ti = 1;
	local result = {};
	local duplicate_team = {};
	for i,v in ipairs(PlayerManager.GetAliveMajors()) do
		local teamId = v:GetTeam();
		if(duplicate_team[teamId] == nil) then
			duplicate_team[teamId] = true;
			result[ti] = teamId;
			ti = ti + 1;
		end
	end

	return result;
end

function Check_Progress_DominationVictory(teamID, playerID, counts)
	counts = counts or CountLand();
	if counts.land == 0 then return 0; end
	local owned = counts.teams[teamID] or 0;
	if playerID ~= nil then
		local player = Players[playerID];
		if not player or not player:IsAlive() or player:GetTeam() ~= teamID then return 0; end
		owned = counts.players[playerID] or 0;
	end
	-- Round down once after summing the team's tiles.
	return math.floor(owned * 1000 / counts.land) / 10;
end
