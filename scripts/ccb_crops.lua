-- 2026-12-18 地图脚本按 Frequency 分配份数，开局一次性校正纬度，兼容原版和 BBS。
-- 最南与最北一行对应两极，|纬度| >= 30° 为中高纬。沿用旧标记，已处理的存档不再调整。
local DONE = "CCB_Crops_InitialPlacement_v1"
local MIN_LATITUDE = 30
local WHEAT_HIGH, WHEAT_LOW = 3, 7

local function isFree(plot)
    return plot:GetImprovementType() == -1 and plot:GetDistrictType() == -1 and not plot:IsCity()
end

-- 按地块索引顺序建池，同步随机抽取，不放回。
local function draw(pool)
    local j = TerrainBuilder.GetRandomNumber(#pool, "CCB Crop relocation") + 1
    local plot = pool[j]
    pool[j] = pool[#pool]
    pool[#pool] = nil
    return plot
end

local function placeOne(pool, id)
    while #pool > 0 do
        local dst = draw(pool)
        if dst:GetResourceType() == -1 and isFree(dst)
            and (not ResourceBuilder.CanHaveResource or ResourceBuilder.CanHaveResource(dst, id)) then
            ResourceBuilder.SetResourceType(dst, id, 1)
            if dst:GetResourceType() == id then return dst end
        end
    end
end

-- 往目标带移动小麦，成功后才清除来源。地块不足时保留原有小麦。
local function moveWheat(id, count, sources, destinations)
    local moved = 0
    for _, pool in ipairs(sources) do
        while #pool > 0 and moved < count do
            local src = draw(pool)
            if src:GetResourceType() == id and isFree(src) then
                local dst
                for _, slots in ipairs(destinations) do
                    dst = placeOne(slots, id)
                    if dst then break end
                end
                if not dst then return moved end
                ResourceBuilder.SetResourceType(src, -1)
                if src:GetResourceType() == -1 then
                    moved = moved + 1
                else
                    ResourceBuilder.SetResourceType(dst, -1)
                end
            end
        end
    end
    return moved
end

local function relocate()
    local pumpkin = GameInfo.Resources.RESOURCE_CCB_PUMPKIN
    local potato = GameInfo.Resources.RESOURCE_CCB_POTATO
    local wheat = GameInfo.Resources.RESOURCE_WHEAT
    if not pumpkin or not potato then return false end
    local width, height = Map.GetGridSize()
    if not height or height < 2 or Map.GetPlotCount() ~= width * height then return false end
    local plains = GameInfo.Terrains.TERRAIN_PLAINS.Index
    local hills = {}
    -- 2026-12-22 用户定案：南瓜不再在冻土丘陵出生（与 sql/Base/CCB_Crops.sql 的 Resource_ValidTerrains 保持一致）。
    for _, name in ipairs({"TERRAIN_PLAINS_HILLS","TERRAIN_GRASS_HILLS"}) do
        hills[GameInfo.Terrains[name].Index] = true
    end
    local rules = {
        {id=pumpkin.Index, label="Pumpkin", allowed=hills, total=0, pending=0, vacant={}},
        {id=potato.Index, label="Potato", allowed={[plains]=true}, total=0, pending=0, vacant={}}
    }
    local function high(p)
        return math.abs(2 * p:GetY() - (height - 1)) * 90 >= MIN_LATITUDE * (height - 1)
    end
    local function eligible(p, rule)
        return p:GetFeatureType() == -1 and rule.allowed[p:GetTerrainType()]
    end
    local wheatTotal, wheatHigh = 0, 0
    local highPlain, highOther, low = {}, {}, {}
    local misplaced = {}
    -- 在整张地图就绪之前不写入。受保护的小麦计入总量但不迁移。
    for i=0, width * height - 1 do
        local p = Map.GetPlotByIndex(i)
        if not p then return false end
        local id = p:GetResourceType()
        if wheat and id == wheat.Index then
            local isHigh = high(p)
            wheatTotal = wheatTotal + 1
            if isHigh then wheatHigh = wheatHigh + 1 end
            if isFree(p) then
                local pool = low
                if isHigh then pool = eligible(p, rules[2]) and highPlain or highOther end
                pool[#pool+1] = p
            end
        elseif id == pumpkin.Index or id == potato.Index then
            local rule = id == pumpkin.Index and rules[1] or rules[2]
            rule.total = rule.total + 1
            if isFree(p) and not (high(p) and eligible(p, rule)) then
                misplaced[#misplaced+1] = {plot=p, rule=rule}
            end
        end
    end

    -- 小麦原有合法位置为平原平地、沙漠泛滥平原和平原泛滥平原。落位时再过引擎检查。
    local flood = GameInfo.Features and GameInfo.Features.FEATURE_FLOODPLAINS
    local floodPlains = GameInfo.Features and GameInfo.Features.FEATURE_FLOODPLAINS_PLAINS
    local function wheatSlots(wantHigh)
        local regular, preferred = {}, {}
        for i=0, width * height - 1 do
            local p = Map.GetPlotByIndex(i)
            if p:GetResourceType() == -1 and high(p) == wantHigh and isFree(p) then
                local feature = p:GetFeatureType()
                if eligible(p, rules[2]) then
                    regular[#regular+1] = p
                elseif (flood and feature == flood.Index) or (floodPlains and feature == floodPlains.Index) then
                    local pool = wantHigh and preferred or regular
                    pool[#pool+1] = p
                end
            end
        end
        return {preferred, regular}
    end
    -- 先腾出越界作物占用的格子。即使两带都没有空地，也能让低纬土豆与中高纬小麦互换。
    for _, entry in ipairs(misplaced) do
        local src, rule = entry.plot, entry.rule
        if src:GetResourceType() == rule.id and isFree(src) then
            ResourceBuilder.SetResourceType(src, -1)
            if src:GetResourceType() == -1 then rule.pending = rule.pending + 1 end
        end
    end
    local target = math.floor(wheatTotal * WHEAT_HIGH / (WHEAT_HIGH + WHEAT_LOW) + 0.5)
    local initialHigh = wheatHigh
    if wheatHigh > target then
        -- 优先迁走会与土豆竞争裸平原的小麦。
        wheatHigh = wheatHigh - moveWheat(wheat.Index, wheatHigh - target, {highPlain, highOther}, wheatSlots(false))
    end
    for i=0, width * height - 1 do
        local p = Map.GetPlotByIndex(i)
        if p:GetResourceType() == -1 and high(p) and isFree(p) then
            for _, rule in ipairs(rules) do
                if rule.pending > 0 and eligible(p, rule) then rule.vacant[#rule.vacant+1] = p end
            end
        end
    end
    for _, rule in ipairs(rules) do
        local moved = 0
        while moved < rule.pending and placeOne(rule.vacant, rule.id) do moved = moved + 1 end
        local noRoom = rule.pending - moved
        print("[CCB-Crops] " .. rule.label .. " moved=" .. moved .. " noRoom=" .. noRoom ..
            " total=" .. (rule.total - noRoom))
    end
    if wheatHigh < target then
        -- 反向补足时让土豆先落位，小麦优先使用泛滥平原。
        wheatHigh = wheatHigh + moveWheat(wheat.Index, target - wheatHigh, {low}, wheatSlots(true))
    end
    print("[CCB-Crops] Wheat initialHigh=" .. initialHigh .. " targetHigh=" .. target ..
        " high=" .. wheatHigh .. " low=" .. (wheatTotal - wheatHigh) .. " total=" .. wheatTotal)
    return true
end

local function initialize()
    if Game:GetProperty(DONE) then return true end
    local turn, start = Game.GetCurrentGameTurn(), GameConfiguration.GetStartTurn()
    if not turn or not start or turn < start then return false end
    -- 不给旧档补种，收获后读档也不恢复资源。
    if turn > start then return true end
    if not Map or not ResourceBuilder or not ResourceBuilder.SetResourceType
        or not TerrainBuilder or not TerrainBuilder.GetRandomNumber or not relocate() then return false end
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
