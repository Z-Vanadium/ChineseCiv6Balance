-- 2026-12-22 P32 v2。只在本地 UI 处理确认消息，不改变姿势、驻防、移动或战斗状态。
include("InstanceManager")
local markers = InstanceManager:new("CCB_GdrMarker", "Anchor", Controls.Markers)
local ready, instances, elapsed = {}, {}, 0
local owner, pending, mounted = -1, {}, false
local robot = GameInfo.Units["UNIT_GIANT_DEATH_ROBOT"]

-- 此函数由玩法上下文回调。等 UI 下一帧再取玩家、播音和显示地图文本。
local function receive(action, player, id, x, y, shooter)
    pending[#pending + 1] = { action=action, player=player, id=id, x=x, y=y, shooter=shooter }
end

local function reset()
    markers:ResetInstances()
    ready, instances = {}, {}
    owner = Game.GetLocalPlayer()
    if not owner or owner < 0 then return end
    local player = Players[owner]
    if not player or not robot then return end
    if GameConfiguration and GameConfiguration.IsHotseat() and not player:IsTurnActive() then return end
    for _, unit in player:GetUnits():Members() do
        if unit:GetUnitType() == robot.Index and unit:GetProperty("CCB_GDR_CHARGED") == 1 then
            ready[unit:GetID()] = true
        end
    end
    elapsed = 1
end

local function draw()
    if not mounted then
        local world = ContextPtr:LookUpControl("/InGame/WorldViewControls")
        if world then
            Controls.Markers:ChangeParent(world)
            mounted = true
        end
    end
    local turn = Game.GetCurrentGameTurn()
    for id, grace in pairs(ready) do
        local unit = UnitManager.GetUnit(owner, id)
        local start = unit and unit:GetProperty("CCB_GDR_CHARGED_TURN")
        local show = start and (start == turn or start + 1 == turn)
            and unit:GetProperty("CCB_GDR_CHARGED") == 1 and unit:GetX() >= 0 and unit:GetY() >= 0
        if show then
            local marker = instances[id] or markers:GetInstance()
            instances[id] = marker
            ready[id] = true
            local x, y, z = UI.GridToWorld(unit:GetX(), unit:GetY())
            marker.Anchor:SetWorldPositionVal(x, y, z or 0)
        elseif unit and grace == "sync" then
            -- 玩法确认可能比本地属性缓存快一帧。
            ready[id] = true
        else
            if instances[id] then markers:ReleaseInstance(instances[id]) end
            ready[id], instances[id] = nil, nil
        end
    end
end

local function feedback(e)
    if owner == nil or owner < 0 then return end
    if e.action == "breach" then
        if e.player ~= owner and e.shooter ~= owner then return end
        local vision = PlayersVisibility and PlayersVisibility[owner]
        if e.player ~= owner and (not vision or not vision:IsVisible(e.x, e.y)) then return end
        UI.AddWorldViewText(EventSubTypes.PLOT, Locale.Lookup("LOC_CCB_GDR_BREACHED_FLOAT"), e.x, e.y, 0)
    elseif e.player == owner and e.action == "charge" then
        ready[e.id] = "sync"
        elapsed = 1
        -- XP2 Units.artdef → GiantDeathRobot，Unit_Bank_Common → Unit_Selected。
        local ok, err = pcall(UI.AddWorldViewText, EventSubTypes.PLOT, Locale.Lookup("LOC_CCB_GDR_CHARGED_FLOAT"), e.x, e.y, 0)
        if not ok then print("[CCB-GDRUI] 浮字异常", err) end
        if UI.SetSoundSwitchValue then
            local switched, reason = pcall(UI.SetSoundSwitchValue, "Unit", "GiantDeathRobot")
            if not switched then print("[CCB-GDRUI] 选中音切换异常", reason) end
        end
        UI.PlaySound("Unit_Selected")
    elseif e.player == owner and e.action == "spent" then
        if instances[e.id] then markers:ReleaseInstance(instances[e.id]) end
        ready[e.id], instances[e.id] = nil, nil
    end
end

local function update(delta)
    if #pending > 0 then
        if owner ~= Game.GetLocalPlayer() then reset() end
        local queue = pending
        pending = {}
        for _, e in ipairs(queue) do
            local ok, err = pcall(feedback, e)
            if not ok then print("[CCB-GDRUI] 反馈异常", err) end
        end
    end
    -- 仅有本地已蓄能机甲时更新坐标。移动、阵亡和过期都以同步后的属性为准。
    if next(ready) == nil then return end
    elapsed = elapsed + delta
    if elapsed >= 0.2 then
        elapsed = 0
        if owner ~= Game.GetLocalPlayer() then reset() end
        local ok, err = pcall(draw)
        if not ok then
            print("[CCB-GDRUI] 标记异常", err)
            markers:ResetInstances()
            ready, instances = {}, {}
        end
    end
end

local function onPlayerChanged()
    pending = {}
    reset()
end

local function onTurnEnd()
    if GameConfiguration and GameConfiguration.IsHotseat() then
        markers:ResetInstances()
        ready, instances, pending = {}, {}, {}
    end
end

Events.LoadGameViewStateDone.Add(reset)
Events.LocalPlayerTurnEnd.Add(onTurnEnd)
Events.LocalPlayerTurnBegin.Add(reset)
Events.LocalPlayerChanged.Add(onPlayerChanged)
ExposedMembers.CCB_GdrFeedback = receive
ContextPtr:SetShutdown(function()
    Events.LoadGameViewStateDone.Remove(reset)
    Events.LocalPlayerTurnEnd.Remove(onTurnEnd)
    Controls.Markers:SetHide(true)
    Events.LocalPlayerTurnBegin.Remove(reset)
    Events.LocalPlayerChanged.Remove(onPlayerChanged)
    if ExposedMembers.CCB_GdrFeedback == receive then ExposedMembers.CCB_GdrFeedback = nil end
end)
ContextPtr:SetHide(false)
ContextPtr:SetUpdate(update)
print("[CCB-GDRUI] P32 v2 已就绪")
