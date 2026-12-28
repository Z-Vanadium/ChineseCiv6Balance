-- Lime_Thule_Functions
-- Author: Lime
-- DateCreated: 11/1/2017 16:54:54
--------------------------------------------------------------
--============================================================
-- INCLUDES
--============================================================
include("InstanceManager.lua");
include("SupportFunctions.lua");

--============================================================
-- Functions =================================================
--============================================================

----------------------------------------------------------------------------------------------------------------------------
-- Is Thule Civilization
----------------------------------------------------------------------------------------------------------------------------

function HasCivilizationTrait(civilizationType, traitType)
	for row in GameInfo.CivilizationTraits() do
		if (row.CivilizationType == civilizationType and row.TraitType == traitType) then return true end
	end
	return false
end

function getCityPopulation(PlotX, PlotY)
	local cityOfInterest = Map.GetCityPlot.GetWorkingCity(PlotX, PlotY)
	return cityOfInterest.GetCitizens()
end

-------------------------------------------------------------------------
-- Whale-Spawning
----------------------------------------------------------------------------------------------------------------------------
-- creates a Dummy "whalesperm" improvement, which is immediately replaced with the whales luxury
----------------------------------------------------------------------------------------------------------------------------

local whaleSperm = GameInfo.Improvements.IMPROVEMENT_LIME_THULE_WHALESPERM
local whaleResource = GameInfo.Resources.RESOURCE_WHALES

local function LimeThule_SpawnWhale(x, y, improvementID)
    if improvementID ~= whaleSperm.Index then return end
    local plot = Map.GetPlot(x, y)
    if not plot then return end
    local city = Cities.GetPlotPurchaseCity(plot)
    local canSpawn = city and city:GetPopulation() >= 2
    if canSpawn then city:ChangePopulation(-1) end
    ImprovementBuilder.SetImprovementType(plot, -1, 0)
    if canSpawn then ResourceBuilder.SetResourceType(plot, whaleResource.Index, 1) end
end

if whaleSperm and whaleResource then
    Events.ImprovementAddedToMap.Add(LimeThule_SpawnWhale)
end
