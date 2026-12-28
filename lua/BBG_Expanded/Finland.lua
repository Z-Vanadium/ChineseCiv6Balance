--==========================================================================================================================
-- Finland Functions - CCB
-- Legacy capital plot counter. CCB does not define a yield or combat bonus for it.
--==========================================================================================================================
-- INCLUDES
--==========================================================================================================================
include("Civ6Common.lua")
--==========================================================================================================================
-- UTILITY FUNCTIONS
--==========================================================================================================================
--==========================================================================================================================
-- CORE FUNCTIONS
--==========================================================================================================================
local iMaxLostCityBonus = 4
local sLostCityCountKey = "CCB_FINLAND_LOST_CITY_COUNT"

local function OnCityConquered(newPlayerID, oldPlayerID, newCityID, cityX, cityY)
    local pOldOwner = Players[oldPlayerID];

    local config = PlayerConfigurations[oldPlayerID]
    if not pOldOwner or not config or not pOldOwner:IsMajor() then return end
    if config:GetLeaderTypeName() ~= "LEADER_MER_MANNERHEIM" then return end
    local capital = pOldOwner:GetCities():GetCapitalCity()
    if not capital then return end
    local pPlot = Map.GetPlot(capital:GetX(), capital:GetY())
    if not pPlot then return end
    local iCount = pPlot:GetProperty(sLostCityCountKey) or 0;
    if iCount >= iMaxLostCityBonus then return end;
    iCount = iCount + 1;
    pPlot:SetProperty(sLostCityCountKey, iCount);
end

GameEvents.CityConquered.Add(OnCityConquered)

print("Finland.lua loaded")
