-- 2026-12-17 新增。保留地图脚本按 Frequency 算出的份数，只校正 CCB 两种新资源。
-- 对称地把最南与最北一行当作两极，|纬度| >= 30°。不覆盖 ResourceGenerator.lua。
local DONE = "CCB_Crops_InitialPlacement_v1"
local MIN_LATITUDE = 30
local function isFree(plot)
    return plot:GetImprovementType() == -1 and plot:GetDistrictType() == -1 and not plot:IsCity()
end

local function relocate()
    local pumpkin = GameInfo.Resources.RESOURCE_CCB_PUMPKIN
    local potato = GameInfo.Resources.RESOURCE_CCB_POTATO
    if not pumpkin or not potato then return false end
    local width, height = Map.GetGridSize()
    if not height or height < 2 or Map.GetPlotCount() ~= width * height then return false end
    local rules = {
        {id=pumpkin.Index, label="Pumpkin", allowed={}, bad={}, vacant={}},
        {id=potato.Index,  label="Potato",  allowed={}, bad={}, vacant={}}
    }
    for _, name in ipairs({"TERRAIN_PLAINS_HILLS","TERRAIN_GRASS_HILLS","TERRAIN_TUNDRA_HILLS","TERRAIN_DESERT_HILLS"}) do
        rules[1].allowed[GameInfo.Terrains[name].Index] = true
    end
    rules[2].allowed[GameInfo.Terrains.TERRAIN_PLAINS.Index] = true
    for i=0, width * height - 1 do
        local p = Map.GetPlotByIndex(i)
        if not p then return false end
        local resource = p:GetResourceType()
        if resource == -1 or resource == pumpkin.Index or resource == potato.Index then
            local latOK = math.abs(2 * p:GetY() - (height - 1)) * 90 >= MIN_LATITUDE * (height - 1)
            local bare = latOK and p:GetFeatureType() == -1 and isFree(p)
            for _, rule in ipairs(rules) do
                local valid = bare and rule.allowed[p:GetTerrainType()]
                if resource == rule.id and not valid and isFree(p) then
                    rule.bad[#rule.bad+1] = p
                elseif resource == -1 and valid and (not ResourceBuilder.CanHaveResource or ResourceBuilder.CanHaveResource(p, rule.id)) then
                    rule.vacant[#rule.vacant+1] = p
                end
            end
        end
    end
    for _, rule in ipairs(rules) do
        local moved, removed = 0, 0
        -- 固定地块扫描顺序，使用同步随机数。候选不放回，仅处理不合规的本模组作物。
        for _, src in ipairs(rule.bad) do
            if src:GetResourceType() == rule.id then
                local found = false
                local pool = rule.vacant
                while #pool > 0 and not found do
                    local j = TerrainBuilder.GetRandomNumber(#pool, "CCB Crop relocation") + 1
                    local dst = pool[j]
                    pool[j] = pool[#pool]
                    pool[#pool] = nil
                    if dst:GetResourceType() == -1 and isFree(dst) then
                        ResourceBuilder.SetResourceType(dst, rule.id, 1)
                        found = dst:GetResourceType() == rule.id
                    end
                end
                -- 合法地块不足时舍弃越界份数，不覆盖其它资源和改良。
                ResourceBuilder.SetResourceType(src, -1)
                if found then moved = moved + 1 else removed = removed + 1 end
            end
        end
        print("[CCB-Crops] " .. rule.label .. " moved=" .. moved .. " noRoom=" .. removed)
    end
    return true
end

local function initialize()
    if Game:GetProperty(DONE) then return true end
    local turn, start = Game.GetCurrentGameTurn(), GameConfiguration.GetStartTurn()
    if not turn or not start or turn < start then return false end
    -- 不给旧档补种，收获后读档也不恢复资源。
    if turn > start then return true end
    if not Map or not ResourceBuilder or not TerrainBuilder or not relocate() then return false end
    Game:SetProperty(DONE, true)
    return true
end

local function tryStart()
    local ok, done = pcall(initialize)
    if not ok then print("[CCB-Crops] init failed: " .. tostring(done)) end
    return ok and done
end

if not tryStart() and GameEvents and GameEvents.OnGameTurnStarted then
    local function retry()
        if tryStart() then GameEvents.OnGameTurnStarted.Remove(retry) end
    end
    GameEvents.OnGameTurnStarted.Add(retry)
end
