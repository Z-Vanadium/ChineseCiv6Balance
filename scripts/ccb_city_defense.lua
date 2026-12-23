-- 2026-12-22 P33。城防 +20 由 SQL 逐城挂载。这里只处理完工记录和两条血量。
local PROJECT = GameInfo.Projects["PROJECT_CCB_CITY_DEFENSE"]
if not PROJECT then return end
local DONE = "CCB_CITY_DEFENSE_DONE"
local BODY, WALL = DefenseTypes.DISTRICT_GARRISON, DefenseTypes.DISTRICT_OUTER
local pools = {BODY, WALL}
local tag = {[BODY]="city", [WALL]="wall"}
local strike = GameInfo.UnitOperations["UNITOPERATION_WMD_STRIKE"]
local function log(s) print("[CCB-CityDef] "..s) end
local function protected(player) return player and player:GetProperty(DONE)==1 end

-- 只缓存数字，避免读档后持有失效的城市/区域对象。一个攻击动作内两池独立结算。
local records, writing, lastBlast = {}, false, nil
local hasPending, hasChanges = false, false
local function slot(owner, id, kind)
    return owner..":"..id..":"..kind
end
local function eachCity(player, fn)
    for _,city in player:GetCities():Members() do
        local d
        if CityManager.GetDistrictAt then d=CityManager.GetDistrictAt(city:GetX(),city:GetY()) end
        if not d then
            local plot=Map.GetPlot(city:GetX(),city:GetY())
            local id=plot:GetDistrictID()
            if id and id>=0 then d=player:GetDistricts():FindID(id) end
        end
        if d and city:GetOwner()==player:GetID() then fn(city,d) end
    end
end
local function eachProtected(fn)
    for _,player in ipairs(PlayerManager.GetWasEverAliveMajors()) do
        if protected(player) then eachCity(player,fn) end
    end
end
local function remember(city,d)
    for _,kind in ipairs(pools) do
        local k=slot(city:GetOwner(),d:GetID(),kind)
        records[k]={owner=city:GetOwner(),id=d:GetID(),kind=kind,damage=d:GetDamage(kind), plot=Map.GetPlot(city:GetX(),city:GetY()):GetIndex()}
    end
end
local function snapshot()
    records, lastBlast, hasPending, hasChanges = {}, nil, false, false
    eachProtected(remember)
end

-- 发射井和投送单位均在指令起点记录两条血量，拦截 / 取消命令本身不造成损伤。
local function launch()
    snapshot()
    for _,r in pairs(records) do r.atLaunch=r.damage end
end

local function complete(owner, cityID, projectID, cancelled)
    if cancelled==true then return end
    local row=GameInfo.Projects[projectID]
    if not row or row.ProjectType~=PROJECT.ProjectType then return end
    local p=Players[owner]
    if not p or protected(p) then return end
    p:SetProperty(DONE,1)
    eachCity(p,remember)
    log("complete player="..owner.." city="..cityID)
end

-- 例：当前 120/200、230/300，核爆后应为 20/200、80/300。无墙或已归零的池不回补。
-- 原版对两个池的写入可能在引爆通知前，也可能在通知后。只在看到原版损伤后写一次。
local function settle(k, r, d, kind, before, phase)
    local cap=d:GetMaxDamage(kind)
    local actual=d:GetDamage(kind)
    local target=math.min(cap,before+math.floor((cap+1)/2))
    r.pending=nil
    r.atLaunch=nil
    r.previous=nil
    r.damage=target
    if actual~=target then
        writing=true
        local ok,err=pcall(function() d:SetDamage(kind,target) end)
        writing=false
        if not ok then r.damage=actual; log("SetDamage failed "..k.." "..tostring(err)); return end
    end
    log(string.format("%s %s %s damage %d -> %d -> %d max=%d",phase,k,tag[kind],before,actual,target,cap))
end

local function changed(owner,id,kind,now,old)
    if writing or not tag[kind] or not protected(Players[owner]) then return end
    local k=slot(owner,id,kind)
    local r=records[k]
    if not r then return end
    local d=Players[owner]:GetDistricts():FindID(id)
    if not d or d:GetDamage(kind)~=now or now==r.damage then return end
    if r.pending and now>r.pending then
        settle(k,r,d,kind,r.pending,"damage-event")
    else
        -- 炮击、修复、城墙升级都要更新基线。保留本次伤害的前值直至本批事件结束。
        hasChanges=true
        r.previous=old or r.damage
        r.damage=now
    end
end

local function detonate(attacker,x,y,weapon)
    local wmd=GameInfo.WMDs[weapon]
    if not wmd or not Map.GetPlot(x,y) then return end
    log(string.format("blast source=%s x=%d y=%d radius=%d",tostring(attacker),x,y,wmd.BlastRadius))
    eachProtected(function(city,d)
        if Map.GetPlotDistance(x,y,city:GetX(),city:GetY())>wmd.BlastRadius then return end
        local plot=Map.GetPlot(city:GetX(),city:GetY()):GetIndex()
        for _,kind in ipairs(pools) do
            local k=slot(city:GetOwner(),d:GetID(),kind)
            local cap=d:GetMaxDamage(kind)
            local now=d:GetDamage(kind)
            local r=records[k]
            if not r or r.plot~=plot then
                r={owner=city:GetOwner(),id=d:GetID(),kind=kind,damage=now,plot=plot}
                records[k]=r
            end
            -- 先伤害后引爆时，即使原版没有打空该池，仍按发射前的伤势扣除固定值。
            -- 无发射通知时，优先使用本批次打空该池之前的值，避免回补先前的炮击。
            local before=r.atLaunch or r.damage
            if not r.atLaunch and now==before and now==cap and r.previous and r.previous<now then
                before=r.previous
            end
            r.atLaunch,r.previous=nil,nil
            if cap>0 and before<cap then
                if now>before then
                    settle(k,r,d,kind,before,"blast-event")
                else
                    r.pending=now
                    r.damage=now
                    hasPending=true
                end
            end
        end
    end)
    for _,r in pairs(records) do r.atLaunch=nil end
end

-- 只处理已有核爆通知对应的池。普通作战不能触发减伤，第二枚核弹可在同回合重新结算。
local function flush()
    if not hasPending and not hasChanges then return end
    hasPending,hasChanges=false,false
    for k,r in pairs(records) do
        if r.pending then
            local p=Players[r.owner]
            local d=protected(p) and p:GetDistricts():FindID(r.id)
            -- 批末兜底处理原版未产生损伤通知的池。重新核对城市位置与所有权。
            if d and d:GetOwner()==r.owner and Map.GetPlot(d:GetX(),d:GetY()):GetIndex()==r.plot then
                settle(k,r,d,r.kind,r.pending,"batch")
            end
            r.pending=nil
        end
        r.previous=nil
    end
end

local function hook(e,name,fn)
    if not e then log("missing "..name); return end
    e.Add(function(...)
        local ok,err=pcall(fn,...)
        if not ok then log(name.." error "..tostring(err)) end
    end)
end
hook(Events.CityProjectCompleted,"project",complete)
-- 2026-12-23 同一发的两路通知只结算一次，不把整局锁在首个事件源上。
-- 一旦收到新发射命令或相同来源的下一次实际引爆，同回合、同地点也能再次受击。
local function blast(kind,attacker,x,y,weapon)
    local wmd=GameInfo.WMDs[weapon]
    if not wmd then return end
    local key=table.concat({attacker,x,y,wmd.Index or weapon},":")
    if lastBlast and lastBlast.key==key and lastBlast.kind~=kind then
        lastBlast=nil
        return
    end
    log("blast channel="..kind)
    detonate(attacker,x,y,weapon)
    lastBlast={key=key,kind=kind}
end
hook(GameEvents.OnNuclearWeaponDetonated,"blast",function(...) blast("game",...) end)
hook(Events.WMDDetonated,"wmd",function(x,y,owner,wmd) blast("event",owner,x,y,wmd) end)
hook(Events.DistrictDamageChanged,"district",changed)
hook(Events.GameCoreEventPublishComplete,"batch",flush)
if not Events.GameCoreEventPublishComplete then
    hook(Events.UnitOperationDeactivated,"end-operation",flush)
    hook(Events.PlayerTurnDeactivated,"end-turn",flush)
end
hook(Events.UnitOperationStarted,"unit",function(_,_,op)
    if (UnitOperationTypes and op==UnitOperationTypes.WMD_STRIKE) or
       (strike and (op==strike.Index or op==strike.Hash)) then launch() end
end)
hook(Events.CityCommandStarted,"silo",function(_,_,_,_,op)
    if CityCommandTypes and op==CityCommandTypes.WMD_STRIKE then launch() end
end)
hook(GameEvents.OnGameTurnStarted,"turn",snapshot)
hook(Events.LoadGameViewStateDone,"load",snapshot)
hook(Events.CityAddedToMap,"city",function(id)
    if protected(Players[id]) then eachCity(Players[id],remember) end
end)
hook(Events.CityTransfered,"transfer",snapshot)
hook(GameEvents.CityConquered,"capture",snapshot)
local ready,err=pcall(snapshot)
if not ready then log("awaiting world "..tostring(err)) end
log("P33 v1.1 loaded damage="..tostring(Events.DistrictDamageChanged~=nil).." batch="..tostring(Events.GameCoreEventPublishComplete~=nil))
