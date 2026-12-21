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
                    setAbility(unit, CHARGED, turn == start + 1)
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

-- 必须在伤害结算后消费。击杀仍消耗，只有存活的敌方机甲会获得破损。
local function resolve(owner, id, enemy, targetID, damage)
    if not owner or not enemy or enemy < 0 or owner == enemy or not targetID or targetID < 0 then return end
    local turn = Game.GetCurrentGameTurn()
    local unit = robot(owner, id)
    if not unit or unit:GetProperty(READY) ~= 1 or unit:GetProperty(START) ~= turn - 1 then return end
    if (unit:GetAbility():GetAbilityCount(CHARGED) or 0) <= 0 then return end
    clearCharge(unit)
    print("[CCB-GDR] 远射消耗", owner, id, enemy, targetID, turn)
    local target = robot(enemy, targetID)
    if target and (damage == nil or damage > 0) and setAbility(target, BREACHED, true) then
        target:SetProperty(HIT, turn)
        print("[CCB-GDR] 破损", enemy, targetID, turn)
    end
end

local function onCombat(result)
    local p = CombatResultParameters
    if not result or result[p.COMBAT_TYPE] ~= CombatTypes.RANGED then return end
    local a, d = result[p.ATTACKER], result[p.DEFENDER]
    local src, dst = a and a[p.ID], d and d[p.ID]
    if not src or not dst or src.type ~= ComponentType.UNIT or dst.type ~= ComponentType.UNIT then return end
    resolve(src.player, src.id, dst.player, dst.id, d[p.DAMAGE_TO])
end

-- 部分 gameplay 上下文只派发六参数 OnCombatOccurred。该事件不含攻击类型，
-- 只接受同一台已蓄力机甲明确的远程操作，绝不把任意交战当作远射。
local function onOperation(owner, id, operation)
    if ranged[owner] then ranged[owner][id] = nil end
    if operation ~= RANGE_OP.Hash then return end
    local unit = robot(owner, id)
    if unit and unit:GetProperty(READY) == 1 then
        ranged[owner] = ranged[owner] or {}
        ranged[owner][id] = true
    end
end

local function onOccurred(owner, id, enemy, targetID, attackerDistrict, defenderDistrict)
    if not ranged[owner] or not ranged[owner][id] then return end
    ranged[owner][id] = nil
    if (defenderDistrict or -1) >= 0 then return end
    resolve(owner, id, enemy, targetID)
end

GameEvents.CCB_Command_GdrCharge.Add(onCommand)
GameEvents.OnGameTurnStarted.Add(refresh)
if Events and Events.LoadGameViewStateDone then Events.LoadGameViewStateDone.Add(refresh) end
if Events and Events.Combat and CombatResultParameters and CombatResultParameters.COMBAT_TYPE and ComponentType and CombatTypes and CombatTypes.RANGED then
    Events.Combat.Add(onCombat)
end
if RANGE_OP and Events and Events.UnitOperationStarted and GameEvents.OnCombatOccurred then
    Events.UnitOperationStarted.Add(onOperation)
    GameEvents.OnCombatOccurred.Add(onOccurred)
end
print("[CCB-GDR] P32 v1 已加载")
