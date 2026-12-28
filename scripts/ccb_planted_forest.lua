-- 2026-12-20 CCB 人工林。只认实际植树操作或已经确认的人工林来源。
-- 林火、地图脚本也会触发 FeatureAddedToMap。该事件和巡检只同步身份，不能推断植树。
local function feature(name)
    local row = GameInfo.Features[name]
    return row and row.Index
end
local forest = feature("FEATURE_FOREST")
local planted = feature("FEATURE_CCB_PLANTED_FOREST")
-- 2026-12-27 林火奖励只由数据库结算。缓存上次看到的健康树种，火场期间把来源写进存档。
local fireKey = "CCB_FIRE_ORIGIN"
local species, previous = {}, {}
for _, name in ipairs({"FEATURE_FOREST", "FEATURE_CCB_PLANTED_FOREST", "FEATURE_CCB_POPLAR", "FEATURE_JUNGLE"}) do
    local id = feature(name)
    if id then species[id] = name end
end
local burning = feature("FEATURE_BURNING_FOREST")
local burnt = feature("FEATURE_BURNT_FOREST")
local jungleFire = feature("FEATURE_BURNING_JUNGLE")
local jungleAsh = feature("FEATURE_BURNT_JUNGLE")
local function isFire(f)
    return f ~= nil and (f == burning or f == burnt or f == jungleFire or f == jungleAsh)
end
local plantOp = GameInfo.UnitOperations["UNITOPERATION_PLANT_FOREST"]
local removeOp = GameInfo.UnitOperations["UNITOPERATION_REMOVE_FEATURE"]
local marker = "CCB_PLANTED_FOREST"  -- 兼容旧档的 1。0 仅用于记住正在燃烧的天然林。
local pending, changing, tracked = {}, {}, {}
if not forest or not planted or not plantOp then
    print("[CCB-Planted] 缺少人工林、树林或植树操作，停止替换")
    return
end

local function setMarker(plot, old, value)
    if old ~= value then plot:SetProperty(marker, value) end
end

local function replace(plot, index, target, reason)
    changing[index] = true
    local ok, err = pcall(TerrainBuilder.SetFeatureType, plot, target)
    changing[index] = nil
    if not ok or plot:GetFeatureType() ~= target then
        print("[CCB-Planted] 转换失败", index, reason, tostring(err))
        return false
    end
    print("[CCB-Planted]", plot:GetX(), plot:GetY(), reason)
    return true
end

local function poplarSite(plot)
    if not plot.GetTerrainType or not GameInfo.Terrains then return false end
    local terrain = GameInfo.Terrains[plot:GetTerrainType()]
    if not terrain or (terrain.TerrainType ~= "TERRAIN_DESERT" and terrain.TerrainType ~= "TERRAIN_DESERT_HILLS") then
        return false
    end
    -- 与 ccb_poplar_mapgen.lua 使用相同的无资源判断。
    local ok, resource = pcall(function() return plot:GetResourceType() end)
    return ok and (resource == nil or resource == -1)
end

local function originAtFire(plot, index, f, old)
    if previous[index] then return previous[index] end
    if old == 1 then return "FEATURE_CCB_PLANTED_FOREST" end
    if f == jungleFire or f == jungleAsh then return "FEATURE_JUNGLE" end
    -- 旧档在火场中首次加载，没有火前快照。CCB 三种树林里只有胡杨能长在无资源沙漠。
    if feature("FEATURE_CCB_POPLAR") and poplarSite(plot) then return "FEATURE_CCB_POPLAR" end
    return "FEATURE_FOREST"
end

local function sync(plot, sweep)
    if not plot then return end
    local index = plot:GetIndex()
    if changing[index] then return end
    local f = plot:GetFeatureType()
    local old = plot:GetProperty(marker)
    local origin = plot:GetProperty(fireKey)
    if isFire(f) then
        pending[index] = nil
        if not origin then
            origin = originAtFire(plot, index, f, old)
            plot:SetProperty(fireKey, origin)
        end
        -- 同一场火的燃烧、焦木与重复事件共用首个来源。
        previous[index] = origin
        tracked[index] = true
        if origin == "FEATURE_FOREST" then setMarker(plot, old, 0) end
        return
    end

    local current = species[f]
    if current then
        local byBuilder = pending[index] ~= nil and (f == forest or f == planted)
        local target, reason = f, nil
        if origin then
            local saved = feature(origin)
            if saved and species[saved] and (origin ~= "FEATURE_CCB_POPLAR" or poplarSite(plot)) then
                target = saved
                reason = "regrow-" .. origin
            end
        elseif f == forest or f == planted then
            -- 兼容旧档人工林属性，以及植树指令与 FeatureAddedToMap 两种先后次序。
            local artificial = byBuilder or old == 1 or (f == planted and old ~= 0)
            target = artificial and planted or forest
            reason = byBuilder and "plant" or (artificial and "regrow-planted" or "regrow-natural")
        end
        if f ~= target and not replace(plot, index, target, reason) then
            -- 已确认植树且树林已落地。即使重试跨回合或读档，也保留来源。
            if byBuilder and target == planted and plot:GetFeatureType() == forest then
                previous[index] = species[planted]
                setMarker(plot, old, 1)
            end
            tracked[index] = true
            return
        end
        pending[index], tracked[index] = nil, nil
        previous[index] = species[target]
        setMarker(plot, old, target == planted and 1 or nil)
        if origin then plot:SetProperty(fireKey, nil) end
    elseif sweep then
        -- 砍伐、清除或建区后清理来源。事件里暂时移除的中间态等回合巡检确认。
        previous[index], tracked[index] = nil, nil
        setMarker(plot, old, nil)
        if origin then plot:SetProperty(fireKey, nil) end
    end
end

-- 末次劳动力耗尽时，Started 回调里单位可能已从 UnitManager 移除。
-- 只缓存同一回合该单位的坐标。入队或扣次数本身绝不触发植树。
local lastPlots = {}
local function remember(playerID, unitID)
    local unit = UnitManager.GetUnit(playerID, unitID)
    if not unit then return end
    local plot = Map.GetPlot(unit:GetX(), unit:GetY())
    if plot then
        lastPlots[playerID] = lastPlots[playerID] or {}
        lastPlots[playerID][unitID] = plot:GetIndex()
    end
end

local function onOperation(playerID, unitID, operation)
    local plant = operation == plantOp.Hash
    if not plant and (not removeOp or operation ~= removeOp.Hash) then return end
    remember(playerID, unitID)
    local positions = lastPlots[playerID]
    local plot = positions and positions[unitID] and Map.GetPlotByIndex(positions[unitID])
    if positions then positions[unitID] = nil end
    if not plot then
        print("[CCB-Planted] 操作时单位坐标不可用", playerID, unitID, operation)
        return
    end
    local i = plot:GetIndex()
    if plant then
        -- 兼容两种时序。先有森林就立即转换，否则仅等本格的落地事件或下一次巡检。
        pending[i] = true
        sync(plot, false)
    else
        pending[i] = nil
        previous[i], tracked[i] = nil, nil
        if plot:GetProperty(fireKey) then plot:SetProperty(fireKey, nil) end
        setMarker(plot, plot:GetProperty(marker), nil)
    end
end

if Events and Events.UnitOperationStarted then
    Events.UnitOperationStarted.Add(onOperation)
    if Events.UnitChargesChanged then
        Events.UnitChargesChanged.Add(function(playerID, unitID, charges)
            if charges == 0 then remember(playerID, unitID) end
        end)
    end
    if Events.UnitOperationAdded then
        Events.UnitOperationAdded.Add(function(playerID, unitID, operation)
            if operation == plantOp.Hash then remember(playerID, unitID) end
        end)
    end
else
    print("[CCB-Planted] 缺少 UnitOperationStarted，无法确认新种植")
end
if Events and Events.FeatureAddedToMap then
    Events.FeatureAddedToMap.Add(function(x,y) sync(Map.GetPlot(x,y), false) end)
end

local first = true
GameEvents.OnGameTurnStarted.Add(function()
    for i = 0, Map.GetPlotCount()-1 do
        local plot = Map.GetPlotByIndex(i)
        if plot then
            local f = plot:GetFeatureType()
            -- 同步未收到 FeatureAddedToMap 的变化，不给每格每回合写属性。
            if first or tracked[i] or pending[i] or isFire(f) or previous[i] ~= species[f] then
                sync(plot, true)
            end
        end
    end
    -- 失败或取消的指令不能影响往后同格自然生长的森林。
    pending, lastPlots = {}, {}
    first = false
end)
print("[CCB-Planted] v3 林火单次奖励与树种恢复已加载")
