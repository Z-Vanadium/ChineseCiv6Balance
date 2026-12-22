-- 2026-12-21 CCB 1.9 P32。只有 gameplay 写属性和能力。T 蓄力，T+1 首次对单位远射，T+2 失效。
local GDR = GameInfo.Units["UNIT_GIANT_DEATH_ROBOT"]
local PROJECT = GameInfo.Projects["PROJECT_CCB_PARTICLE_CANNON"]
local RANGE_OP = GameInfo.UnitOperations["UNITOPERATION_RANGE_ATTACK"]
local CHARGED, BREACHED = "ABILITY_CCB_GDR_CHARGED", "ABILITY_CCB_GDR_BREACHED"
local READY, START, HIT = "CCB_GDR_CHARGED", "CCB_GDR_CHARGED_TURN", "CCB_GDR_BREACHED_TURN"
if not GDR or not PROJECT or not GameInfo.UnitAbilities[CHARGED] or not GameInfo.UnitAbilities[BREACHED] then
    print("[CCB-GDR] P32 未载入，检查 XP2 和 Database.log")
    return
end

local function robot(owner, id)
    local player = owner and Players[owner]
    local unit = player and id and id >= 0 and player:GetUnits():FindID(id)
    if unit and unit:GetOwner() == owner and unit:GetType() == GDR.Index then return unit end
end

-- 存档属性记录时间，能力计数只取 0/1。重复结算、重载都不会叠加。
local function setAbility(unit, key, enable)
    local ability = unit:GetAbility()
    if not ability then return false end
    local wanted = enable and 1 or 0
    local count = ability:GetAbilityCount(key) or 0
    if count == wanted then return true end
    ability:ChangeAbilityCount(key, wanted - count)
    if (ability:GetAbilityCount(key) or 0) == wanted then return true end
    print("[CCB-GDR] 能力切换失败", unit:GetOwner(), unit:GetID(), key, wanted)
    return false
end

local function clearCharge(unit)
    if not setAbility(unit, CHARGED, false) then return end
    if unit:GetProperty(READY) then unit:SetProperty(READY, nil) end
    if unit:GetProperty(START) then unit:SetProperty(START, nil) end
end

-- 2026-12-22 P32 v2。通知只负责本地表现，界面不存在也不能影响联机结算。
local function notify(action, unit, shooter)
    local fn = ExposedMembers and ExposedMembers.CCB_GdrFeedback
    if not fn then return end
    local ok, err = pcall(fn, action, unit:GetOwner(), unit:GetID(), unit:GetX(), unit:GetY(), shooter)
    if not ok then print("[CCB-GDR] UI", err) end
end

local function onCommand(owner, id)
    print("[CCB-GDR] 蓄力请求", owner, id)
    local unit = robot(owner, id)
    if not unit or unit:GetProperty(READY) == 1 then return end
    local player = Players[owner]
    if player:GetProperty("CCB_PARTICLE_CANNON_PAID") ~= 1 then return end
    -- 完工修正器给已有和新造的机甲授予资格，不依赖 UI 的预检结果。
    local ability = unit:GetAbility()
    if not ability or (ability:GetAbilityCount("ABILITY_CCB_GDR_CANNON") or 0) < 1 then return end
    local moves = unit:GetMovesRemaining()
    if not moves or moves < 3 then return end
    local turn = Game.GetCurrentGameTurn()
    unit:SetProperty(START, turn)
    unit:SetProperty(READY, 1)
    unit:ChangeMovesRemaining(-moves)
    print("[CCB-GDR] 蓄力成功", owner, id, turn)
    notify("charge", unit)
end

local ranged = {}
local function refresh()
    ranged = {}
    local turn = Game.GetCurrentGameTurn()
    for _, owner in ipairs(PlayerManager.GetAliveIDs()) do
        for _, unit in Players[owner]:GetUnits():Members() do
            if unit:GetType() == GDR.Index then
                local start, hit = unit:GetProperty(START), unit:GetProperty(HIT)
                if start and unit:GetProperty(READY) == 1 and (turn == start or turn == start + 1) then
                    local armed = turn == start + 1
                    local ok = setAbility(unit, CHARGED, armed)
                    if armed then print("[CCB-GDR] 待发", owner, unit:GetID(), turn, ok) end
                else
                    clearCharge(unit)
                end
                if setAbility(unit, BREACHED, hit == turn) and hit and hit ~= turn then
                    unit:SetProperty(HIT, nil)
                end
            end
        end
    end
end

-- 2026-12-22。T105 → T106 实测有 OnCombatOccurred，旧版却没有消耗记录。
-- 按进攻方所属玩家和单位 ID 隔离。操作事件只辅助辨认贴身射击，绝不单独扣除。
local function armedUnit(owner, id)
    local unit = robot(owner, id)
    if unit and unit:GetProperty(READY) == 1 and unit:GetProperty(START) == Game.GetCurrentGameTurn() - 1 then
        return unit
    end
end

local function forget(owner, id)
    if ranged[owner] and id then ranged[owner][id] = nil end
end

local function onOperation(owner, id, op)
    forget(owner, id)
    if op == nil then return end
    if (UnitOperationTypes and op == UnitOperationTypes.RANGE_ATTACK)
        or (RANGE_OP and (op == RANGE_OP.Hash or op == RANGE_OP.Index)) then
        if not armedUnit(owner, id) then return end
        ranged[owner] = ranged[owner] or {}
        ranged[owner][id] = true
    end
end

-- 两种战报共用一处结算。首个有效战报清掉 READY，重复派发不会再次扣除或播放。
local function resolve(unit, enemy, targetID, damage, source)
    local owner, id, turn = unit:GetOwner(), unit:GetID(), Game.GetCurrentGameTurn()
    if not enemy or enemy < 0 or owner == enemy or not targetID or targetID < 0 then return end
    forget(owner, id)
    clearCharge(unit)
    print("[CCB-GDR] 远射消耗", owner, id, enemy, targetID, turn, source)
    notify("spent", unit)

    local target = robot(enemy, targetID)
    if not target or (damage ~= nil and damage <= 0) then return end
    if target.IsDelayedDeath and target:IsDelayedDeath() then return end
    if target.GetDamage and target.GetMaxDamage and target:GetDamage() >= target:GetMaxDamage() then return end
    if target:GetProperty(HIT) == turn then return end
    if setAbility(target, BREACHED, true) then
        target:SetProperty(HIT, turn)
        print("[CCB-GDR] 破损", enemy, targetID, turn, "-10")
        notify("breach", target, owner)
    end
end

local rangedHash = DB and DB.MakeHash and DB.MakeHash("COMBAT_RANGED")
local function onCombat(result)
    local p = CombatResultParameters
    if not p or not result then return end
    local a, d = result[p.ATTACKER], result[p.DEFENDER]
    local src, dst = a and a[p.ID], d and d[p.ID]
    if not src or not dst then return end
    if not src.player or src.player < 0 or not src.id or src.id < 0 then return end
    local unit = armedUnit(src.player, src.id)
    if not unit then return end
    local kind = result[p.COMBAT_TYPE]
    if not kind then return end
    if kind ~= "COMBAT_RANGED" and kind ~= rangedHash and not (CombatTypes and kind == CombatTypes.RANGED) then
        forget(src.player, src.id)
        print("[CCB-GDR] 保留，战斗类型", src.id, kind)
        return
    end
    -- 不凭数字相同将城市、区域当成单位。缺少类别的上下文交给 OnCombatOccurred。
    if not ComponentType or not ComponentType.UNIT or src.type == nil or dst.type == nil then return end
    if src.type ~= ComponentType.UNIT or dst.type ~= ComponentType.UNIT then
        forget(src.player, src.id)
        return
    end
    resolve(unit, dst.player, dst.id, d[p.DAMAGE_TO], "Combat")
end

-- 玩法层六参数事件没有战斗类型。机甲对非相邻单位的直接进攻可由距离确认；
-- 相邻格既能射击也能近战，只认确切的远射操作或上面的远程战报。
local function onOccurred(owner, id, enemy, targetID, attackerDistrict, defenderDistrict)
    local shot = ranged[owner] and ranged[owner][id]
    forget(owner, id)
    if not owner or owner < 0 or not id or id < 0 or not enemy or enemy < 0 or enemy == owner or not targetID or targetID < 0 then return end
    if (attackerDistrict or -1) >= 0 or (defenderDistrict or -1) >= 0 then return end
    local unit = armedUnit(owner, id)
    if not unit then return end
    if shot then
        resolve(unit, enemy, targetID, nil, "RangeOperation")
        return
    end
    local target = Players[enemy] and Players[enemy]:GetUnits():FindID(targetID)
    if target and Map and Map.GetPlotDistance then
        local x, y = target:GetX(), target:GetY()
        if x >= 0 and y >= 0 then
            local distance = Map.GetPlotDistance(unit:GetX(), unit:GetY(), x, y)
            if distance > 1 then
                resolve(unit, enemy, targetID, nil, "Distance")
                return
            end
        end
    end
    print("[CCB-GDR] 等待远射战报", owner, id, enemy, targetID)
end

GameEvents.CCB_Command_GdrCharge.Add(onCommand)
GameEvents.OnGameTurnStarted.Add(refresh)
if Events and Events.LoadGameViewStateDone then Events.LoadGameViewStateDone.Add(refresh) end
if Events and Events.Combat and CombatResultParameters then Events.Combat.Add(onCombat) end
if Events and Events.UnitOperationStarted then Events.UnitOperationStarted.Add(onOperation) end
if Events and Events.UnitOperationDeactivated then Events.UnitOperationDeactivated.Add(forget) end
if Events and Events.UnitOperationsCleared then Events.UnitOperationsCleared.Add(forget) end
if GameEvents.OnCombatOccurred then GameEvents.OnCombatOccurred.Add(onOccurred) end
print("[CCB-GDR] P32 v2 已加载", "战报", Events and Events.Combat ~= nil and CombatResultParameters ~= nil,
    "远射", CombatTypes and CombatTypes.RANGED or rangedHash, "交战", GameEvents.OnCombatOccurred ~= nil)
