-- 2026-12-20 CCB 人工林。只认实际植树操作或已经确认的人工林来源。
-- 林火、地图脚本也会触发 FeatureAddedToMap。该事件和巡检只同步身份，不能推断植树。
local function feature(name)
    local row = GameInfo.Features[name]
    return row and row.Index
end
local forest = feature("FEATURE_FOREST")
local planted = feature("FEATURE_CCB_PLANTED_FOREST")
local burning = feature("FEATURE_BURNING_FOREST")
local burnt = feature("FEATURE_BURNT_FOREST")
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

local function sync(plot, sweep)
    if not plot then return end
    local index = plot:GetIndex()
    if changing[index] then return end
    local f = plot:GetFeatureType()
    local old = plot:GetProperty(marker)
    if f == burning or f == burnt then
        -- 火灾跨回合、跨存档。旧档中没有人工林标志的火场按天然林保留。
        pending[index] = nil
        if old ~= 1 then setMarker(plot, old, 0) end
        tracked[index] = true
    elseif f == forest or f == planted then
        local byBuilder = pending[index] ~= nil
        local artificial = byBuilder or old == 1 or (f == planted and old ~= 0)
        local target = artificial and planted or forest
        if f ~= target then
            local reason = byBuilder and "plant" or (artificial and "regrow-planted" or "regrow-natural")
            if not replace(plot, index, target, reason) then return end
        end
        pending[index] = nil
        setMarker(plot, old, artificial and 1 or nil)
        tracked[index] = artificial or nil
    elseif sweep then
        -- 砍伐、清除或建区后清理旧标志。忽略事件中暂时被移除的中间态。
        setMarker(plot, old, nil)
        tracked[index] = nil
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
        tracked[i] = nil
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
            if first or tracked[i] or pending[i] or f == planted or f == burning or f == burnt then
                sync(plot, true)
            end
        end
    end
    -- 失败或取消的指令不能影响往后同格自然生长的森林。
    pending, lastPlots = {}, {}
    first = false
end)
print("[CCB-Planted] v2 植树操作识别与灾后来源恢复已加载")
