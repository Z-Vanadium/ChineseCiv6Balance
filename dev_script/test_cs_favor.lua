-- 2026-12-22 仅离线运行。主仓根目录执行 lua dev_script/test_cs_favor.lua。
-- 读取实际价表，与共享规则在所有世界时代、科技时代组合下的报价和余额门槛比对。
local file = assert(io.open("sql/CCB_CityStateIntervention.sql", "r"))
local sql = file:read("*a")
file:close()
GlobalParameters = {}
local count = 0
for key, value in sql:gmatch("%('([%w_]+)',%s*(%d+)%)") do
    if key:match("^CCB_CS_FAVOR_") then
        assert(not GlobalParameters[key], key)
        GlobalParameters[key] = tonumber(value)
        count = count + 1
    end
end
assert(count == 27, "Expected three prices for each of nine eras")

local eras = { "ANCIENT", "CLASSICAL", "MEDIEVAL", "RENAISSANCE", "INDUSTRIAL",
               "MODERN", "ATOMIC", "INFORMATION", "FUTURE" }
local world, known, balance
local techs = {}
GameInfo = {
    Eras = {}, Buildings = {BUILDING_WALLS = {Index = 1}},
    Districts = {DISTRICT_CAMPUS = {Index = 1}},
    Leaders = { TEST = {InheritFrom = "LEADER_MINOR_CIV_SCIENTIFIC"} },
    Technologies = function()
        local i = 0
        return function() i = i + 1; return techs[i] end
    end
}
for n, suffix in ipairs(eras) do
    local key = "ERA_" .. suffix
    local row = { EraType = key, ChronologyIndex = n, Index = n - 1 }
    GameInfo.Eras[key], GameInfo.Eras[n-1] = row, row
    techs[n] = { EraType = key, Index = n - 1 }
end
GameConfiguration = { GetStartEra = function() return "ERA_ANCIENT" end }
Game = {
    GetCurrentGameTurn = function() return 100 end,
    GetEras = function() return { GetCurrentEra = function() return world end } end
}
local city = {
    GetDistricts = function() return { HasDistrict = function() return false end } end,
    GetBuildings = function() return { HasBuilding = function() return false end } end
}
PlayerConfigurations = { [10] = {GetLeaderTypeName = function() return "TEST" end} }
Players = {
    [0] = {
        GetEra = function() return 8 end,  -- 故意让市政领先
        GetTechs = function() return {HasTech = function(_, n) return n <= known end} end,
        GetFavor = function() return balance end
    },
    [10] = {
        IsMajor = function() return false end,
        GetInfluence = function() return { GetSuzerain = function() return 0 end } end,
        GetCities = function() return { GetCapitalCity = function() return city end } end,
        GetProperty = function() return nil end
    }
}
dofile("scripts/CCB_CS_Rules.lua")
local check = CCB_CS_Rules.Check
for w, worldName in ipairs(eras) do
    world = w - 1
    for t, techName in ipairs(eras) do
        known = t - 1
        for _, cmd in ipairs({"DEFENSE", "DISTRICT", "ARMY"}) do
            local expected = "ERA_" .. (cmd == "ARMY" and techName or worldName)
            local key = "CCB_CS_FAVOR_" .. cmd .. "_" .. expected
            local cost = assert(GlobalParameters[key], key)
            assert(cost > 0)
            balance = cost - 1
            assert(check(0, 10, cmd) == "FAVOR", key)
            balance = cost
            local reason, plan = check(0, 10, cmd)
            assert(not reason and plan.cost == cost and plan.priceEra == expected, key)
        end
    end
end
GlobalParameters.CCB_CS_FAVOR_ARMY_ERA_FUTURE = nil
assert(check(0, 10, "ARMY") == "PRICE")
print("PASS 27 prices, 243 era/action combinations, exact and insufficient balances, missing price")
